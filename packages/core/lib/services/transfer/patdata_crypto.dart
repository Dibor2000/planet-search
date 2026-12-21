import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import 'patdata_exceptions.dart';

/// Authenticated symmetric encryption for `.patdata` archives.
///
/// Binary layout:
/// - `[0..7]`   8-byte ASCII magic header (`PATDATA1`)
/// - `[8..23]`  16-byte random PBKDF2 salt
/// - `[24..35]` 12-byte random AES-GCM nonce
/// - `[36..N-17]` AES-256-GCM ciphertext
/// - `[N-16..N-1]` 16-byte AES-GCM authentication tag (MAC)
///
/// The 24-byte header (`magic + salt`) is bound as Additional Authenticated
/// Data (AAD) during AES-GCM encryption and verification.
class PatdataCrypto {
  PatdataCrypto({
    int iterations = pbkdf2Iterations,
    Random? random,
  })  : _iterations = iterations,
        _random = random ?? Random.secure(),
        _pbkdf2 = Pbkdf2(
          macAlgorithm: Hmac.sha256(),
          iterations: iterations,
          bits: keyBits,
        ),
        _aesGcm = AesGcm.with256bits();

  static const String magicHeader = 'PATDATA1';
  static const String magicPrefix = 'PATDATA';
  static const int magicLength = 8;
  static const int saltLength = 16;
  static const int nonceLength = 12;
  static const int macLength = 16;
  static const int minPayloadLength =
      magicLength + saltLength + nonceLength + macLength;

  static const int pbkdf2Iterations = 100000;
  static const int keyBits = 256;

  static final Uint8List _magicBytes =
      Uint8List.fromList(ascii.encode(magicHeader));
  static final Uint8List _magicPrefixBytes =
      Uint8List.fromList(ascii.encode(magicPrefix));

  final int _iterations;
  final Random _random;
  final Pbkdf2 _pbkdf2;
  final AesGcm _aesGcm;

  int get iterations => _iterations;

  /// Encrypts [plaintext] using PBKDF2-HMAC-SHA256 and AES-256-GCM.
  Future<Uint8List> encrypt(
    List<int> plaintext, {
    required String password,
  }) async {
    if (password.isEmpty) {
      throw ArgumentError.value(password, 'password', 'Must not be empty.');
    }

    final salt = _randomBytes(saltLength);
    final nonce = _randomBytes(nonceLength);
    final secretKey = await _pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );

    final aad = Uint8List(magicLength + saltLength)
      ..setRange(0, magicLength, _magicBytes)
      ..setRange(magicLength, magicLength + saltLength, salt);

    final secretBox = await _aesGcm.encrypt(
      plaintext,
      secretKey: secretKey,
      nonce: nonce,
      aad: aad,
    );

    final cipherText = secretBox.cipherText;
    final macBytes = secretBox.mac.bytes;
    final out = Uint8List(
      magicLength +
          saltLength +
          nonceLength +
          cipherText.length +
          macBytes.length,
    );

    var offset = 0;
    out.setRange(offset, offset + magicLength, _magicBytes);
    offset += magicLength;
    out.setRange(offset, offset + saltLength, salt);
    offset += saltLength;
    out.setRange(offset, offset + nonceLength, secretBox.nonce);
    offset += nonceLength;
    out.setRange(offset, offset + cipherText.length, cipherText);
    offset += cipherText.length;
    out.setRange(offset, offset + macBytes.length, macBytes);

    return out;
  }

  /// Verifies the `.patdata` header, derives the key, checks the AES-GCM MAC,
  /// and returns the decrypted plaintext bytes.
  Future<Uint8List> decrypt(
    Uint8List encryptedBytes, {
    required String password,
  }) async {
    if (encryptedBytes.length < magicLength) {
      throw const PatdataCorruptedException(
        'Encrypted .patdata archive is too short.',
      );
    }

    final header = encryptedBytes.sublist(0, magicLength);
    if (!_bytesEqual(header, _magicBytes)) {
      if (_bytesEqual(
        header.sublist(0, _magicPrefixBytes.length),
        _magicPrefixBytes,
      )) {
        throw PatdataUnsupportedVersionException(
          'Unsupported .patdata container header: '
          '${ascii.decode(header, allowInvalid: true)}.',
        );
      }
      throw const PatdataCorruptedException(
        'Invalid .patdata magic header.',
      );
    }

    if (encryptedBytes.length < minPayloadLength) {
      throw const PatdataCorruptedException(
        'Truncated .patdata archive payload.',
      );
    }

    if (password.isEmpty) {
      throw const PatdataInvalidPasswordException(
        'Password must not be empty.',
      );
    }

    final saltStart = magicLength;
    final nonceStart = saltStart + saltLength;
    final cipherStart = nonceStart + nonceLength;
    final macStart = encryptedBytes.length - macLength;

    final salt = encryptedBytes.sublist(saltStart, nonceStart);
    final nonce = encryptedBytes.sublist(nonceStart, cipherStart);
    final cipherText = encryptedBytes.sublist(cipherStart, macStart);
    final macBytes = encryptedBytes.sublist(macStart);
    final aad = encryptedBytes.sublist(0, nonceStart);

    final secretKey = await _pbkdf2.deriveKeyFromPassword(
      password: password,
      nonce: salt,
    );

    final secretBox = SecretBox(
      cipherText,
      nonce: nonce,
      mac: Mac(macBytes),
    );

    try {
      final clearText = await _aesGcm.decrypt(
        secretBox,
        secretKey: secretKey,
        aad: aad,
      );
      return Uint8List.fromList(clearText);
    } on SecretBoxAuthenticationError catch (error) {
      throw PatdataInvalidPasswordException.withCause(
        'Decryption failed: invalid password or tampered archive.',
        cause: error,
      );
    } on Object catch (error) {
      throw PatdataCorruptedException.withCause(
        'Failed to decrypt .patdata archive.',
        cause: error,
      );
    }
  }

  Uint8List _randomBytes(int length) {
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return bytes;
  }

  static bool _bytesEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

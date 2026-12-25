import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:win32/win32.dart';

/// Function signature for running OS CLI helpers (injectable for tests).
typedef ProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

Future<ProcessResult> _defaultProcessRunner(
  String executable,
  List<String> arguments,
) =>
    Process.run(executable, arguments);

/// Creates the appropriate [DbKeyStorage] for the current host OS.
DbKeyStorage createPlatformDbKeyStorage() {
  if (Platform.isMacOS) {
    return MacOsSecureKeyStorage();
  }
  if (Platform.isWindows) {
    return WindowsSecureKeyStorage();
  }
  return FileFallbackKeyStorage();
}

/// Abstraction for storing and retrieving the local SQLite encryption key.
abstract interface class DbKeyStorage {
  Future<String> getOrCreateKey();
}

/// Windows Credential Manager-backed [DbKeyStorage] implemented via `win32` FFI.
class WindowsSecureKeyStorage implements DbKeyStorage {
  WindowsSecureKeyStorage({
    this.targetName = defaultTargetName,
  });

  static const String defaultTargetName = 'PatentSearch.DbEncryptionKey';
  static const int _keyByteLength = 32;

  final String targetName;
  Future<String>? _pending;

  @override
  Future<String> getOrCreateKey() {
    return _pending ??= _loadOrGenerateKey().whenComplete(() {
      _pending = null;
    });
  }

  Future<String> _loadOrGenerateKey() async {
    final existing = _readKey();
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }

    final generated = generateHexKey();
    _writeKey(generated);
    return generated;
  }

  String? _readKey() {
    final targetPtr = targetName.toNativeUtf16();
    final credPtrPtr = calloc<Pointer<CREDENTIAL>>();
    try {
      // Ensure win32's lazy _GetLastError lookup runs before CredRead sets LastError.
      GetLastError();
      final ok = CredRead(targetPtr, CRED_TYPE_GENERIC, 0, credPtrPtr);
      if (ok == 0) {
        final error = GetLastError();
        if (error == ERROR_NOT_FOUND) {
          return null;
        }
        throw WindowsException(HRESULT_FROM_WIN32(error));
      }

      final credPtr = credPtrPtr.value;
      if (credPtr == nullptr) {
        return null;
      }

      final cred = credPtr.ref;
      if (cred.CredentialBlob == nullptr || cred.CredentialBlobSize == 0) {
        return null;
      }

      final bytes = cred.CredentialBlob.asTypedList(cred.CredentialBlobSize);
      final decoded = utf8.decode(bytes);
      return decoded.isEmpty ? null : decoded;
    } finally {
      if (credPtrPtr.value != nullptr) {
        CredFree(credPtrPtr.value);
      }
      calloc.free(credPtrPtr);
      calloc.free(targetPtr);
    }
  }

  void _writeKey(String key) {
    final keyBytes = utf8.encode(key);
    final targetPtr = targetName.toNativeUtf16();
    final userNamePtr = 'local'.toNativeUtf16();
    final blobPtr = calloc<Uint8>(keyBytes.length);
    final credPtr = calloc<CREDENTIAL>();

    try {
      blobPtr.asTypedList(keyBytes.length).setAll(0, keyBytes);

      credPtr.ref
        ..Type = CRED_TYPE_GENERIC
        ..TargetName = targetPtr
        ..UserName = userNamePtr
        ..CredentialBlobSize = keyBytes.length
        ..CredentialBlob = blobPtr
        ..Persist = CRED_PERSIST_LOCAL_MACHINE;

      final ok = CredWrite(credPtr, 0);
      if (ok == 0) {
        final error = GetLastError();
        throw WindowsException(HRESULT_FROM_WIN32(error));
      }
    } finally {
      blobPtr.asTypedList(keyBytes.length).fillRange(0, keyBytes.length, 0);
      calloc.free(credPtr);
      calloc.free(blobPtr);
      calloc.free(userNamePtr);
      calloc.free(targetPtr);
    }
  }

  /// Removes the stored credential for [targetName]; intended for test cleanup.
  @visibleForTesting
  void deleteKeyForTesting() {
    final targetPtr = targetName.toNativeUtf16();
    try {
      final ok = CredDelete(targetPtr, CRED_TYPE_GENERIC, 0);
      if (ok == 0) {
        final error = GetLastError();
        if (error != ERROR_NOT_FOUND) {
          throw WindowsException(HRESULT_FROM_WIN32(error));
        }
      }
    } finally {
      calloc.free(targetPtr);
    }
  }

  /// Generates a cryptographically secure 32-byte (256-bit) hex key.
  static String generateHexKey() {
    final random = Random.secure();
    final bytes = List<int>.generate(_keyByteLength, (_) => random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }
}

/// macOS Keychain-backed [DbKeyStorage] implemented via `/usr/bin/security`,
/// with a `chmod 600` file fallback in `<appSupportDir>` if Keychain is locked.
class MacOsSecureKeyStorage implements DbKeyStorage {
  MacOsSecureKeyStorage({
    this.serviceName = defaultServiceName,
    this.accountName = defaultAccountName,
    ProcessRunner? processRunner,
    Future<Directory> Function()? supportDirProvider,
  })  : _processRunner = processRunner ?? _defaultProcessRunner,
        _supportDirProvider =
            supportDirProvider ?? getApplicationSupportDirectory;

  static const String defaultServiceName = 'com.patentsearch.desktop';
  static const String defaultAccountName = 'PatentSearch.DbEncryptionKey';
  static const String fallbackKeyFileName = '.patent_search_db.key';

  final String serviceName;
  final String accountName;
  final ProcessRunner _processRunner;
  final Future<Directory> Function() _supportDirProvider;
  Future<String>? _pending;

  @override
  Future<String> getOrCreateKey() {
    return _pending ??= _loadOrGenerateKey().whenComplete(() {
      _pending = null;
    });
  }

  Future<String> _loadOrGenerateKey() async {
    final existing = await _readKey();
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }

    final generated = WindowsSecureKeyStorage.generateHexKey();
    await _writeKey(generated);
    return generated;
  }

  Future<String?> _readKey() async {
    try {
      final result = await _processRunner(
        '/usr/bin/security',
        <String>[
          'find-generic-password',
          '-s',
          serviceName,
          '-a',
          accountName,
          '-w',
        ],
      );
      if (result.exitCode == 0) {
        final value = result.stdout.toString().trim();
        if (value.isNotEmpty) {
          return value;
        }
      }
    } catch (_) {
      // Fall through to local fallback file if `security` is unavailable.
    }

    return _readFallbackFile();
  }

  Future<void> _writeKey(String key) async {
    var keychainWritten = false;
    try {
      final result = await _processRunner(
        '/usr/bin/security',
        <String>[
          'add-generic-password',
          '-U',
          '-s',
          serviceName,
          '-a',
          accountName,
          '-w',
          key,
        ],
      );
      keychainWritten = result.exitCode == 0;
    } catch (_) {
      // Fall through to local fallback file if Keychain is locked/unavailable.
    }

    // Always mirror the key to the chmod-600 app support file so an ad-hoc
    // app update or locked Keychain never causes a new random key to lock the
    // user out of their existing encrypted SQLite database.
    if (keychainWritten) {
      try {
        await _writeFallbackFile(key);
      } catch (_) {}
      return;
    }

    await _writeFallbackFile(key);
  }

  Future<File> _fallbackFile() async {
    final dir = await _supportDirProvider();
    await dir.create(recursive: true);
    return File(p.join(dir.path, fallbackKeyFileName));
  }

  Future<String?> _readFallbackFile() async {
    try {
      final file = await _fallbackFile();
      if (await file.exists()) {
        final value = (await file.readAsString()).trim();
        if (value.isNotEmpty) {
          return value;
        }
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  Future<void> _writeFallbackFile(String key) async {
    final file = await _fallbackFile();
    await file.writeAsString(key, flush: true);
    try {
      await _processRunner('chmod', <String>['600', file.path]);
    } catch (_) {
      // Best-effort POSIX permission hardening.
    }
  }
}

/// File-backed [DbKeyStorage] fallback for platforms without Keychain/Credential Manager.
class FileFallbackKeyStorage implements DbKeyStorage {
  FileFallbackKeyStorage({
    Future<Directory> Function()? supportDirProvider,
    ProcessRunner? processRunner,
  })  : _supportDirProvider =
            supportDirProvider ?? getApplicationSupportDirectory,
        _processRunner = processRunner ?? _defaultProcessRunner;

  static const String keyFileName = '.patent_search_db.key';

  final Future<Directory> Function() _supportDirProvider;
  final ProcessRunner _processRunner;
  Future<String>? _pending;

  @override
  Future<String> getOrCreateKey() {
    return _pending ??= _loadOrGenerateKey().whenComplete(() {
      _pending = null;
    });
  }

  Future<String> _loadOrGenerateKey() async {
    final dir = await _supportDirProvider();
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, keyFileName));
    if (await file.exists()) {
      final existing = (await file.readAsString()).trim();
      if (existing.isNotEmpty) {
        return existing;
      }
    }

    final generated = WindowsSecureKeyStorage.generateHexKey();
    await file.writeAsString(generated, flush: true);
    if (!Platform.isWindows) {
      try {
        await _processRunner('chmod', <String>['600', file.path]);
      } catch (_) {}
    }
    return generated;
  }
}

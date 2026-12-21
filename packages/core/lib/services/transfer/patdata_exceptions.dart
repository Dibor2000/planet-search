/// Base exception for `.patdata` encrypted transfer operations.
class PatdataException implements Exception {
  const PatdataException(this.message, {this.cause});

  final String message;
  final Object? cause;

  @override
  String toString() {
    if (cause == null) {
      return '$runtimeType: $message';
    }
    return '$runtimeType: $message ($cause)';
  }
}

/// Thrown when `.patdata` decryption fails authentication (wrong password or
/// tampered ciphertext/MAC/salt/nonce).
class PatdataInvalidPasswordException extends PatdataException {
  const PatdataInvalidPasswordException([
    super.message = 'Invalid password or tampered archive authentication tag.',
  ]) : super();

  const PatdataInvalidPasswordException.withCause(
    super.message, {
    super.cause,
  });
}

/// Thrown when `.patdata` container framing, ZIP structure, or JSON payload is
/// malformed.
class PatdataCorruptedException extends PatdataException {
  const PatdataCorruptedException([
    super.message = 'Corrupted .patdata archive.',
  ]) : super();

  const PatdataCorruptedException.withCause(
    super.message, {
    super.cause,
  });
}

/// Thrown when `.patdata` format version or database schema version is not
/// supported by this client.
class PatdataUnsupportedVersionException extends PatdataException {
  const PatdataUnsupportedVersionException(
    super.message, {
    this.foundVersion,
    this.maxSupportedVersion,
    super.cause,
  });

  final int? foundVersion;
  final int? maxSupportedVersion;
}

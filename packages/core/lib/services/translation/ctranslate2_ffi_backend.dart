import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

import '../../domain/interfaces/patent_provider.dart';
import 'language_pack.dart';
import 'language_pack_manager.dart';
import 'translation_backend.dart';

/// Opaque native handle for a loaded CTranslate2 translation pack (`PtHandle`).
final class PtHandle extends Opaque {}

typedef _PtInitNative = Pointer<PtHandle> Function(
  Pointer<Utf8> packDirUtf8,
  Pointer<Utf8> computeTypeUtf8,
  Int32 intraThreads,
  Int32 interThreads,
);
typedef _PtInitDart = Pointer<PtHandle> Function(
  Pointer<Utf8> packDirUtf8,
  Pointer<Utf8> computeTypeUtf8,
  int intraThreads,
  int interThreads,
);

typedef _PtTranslateBatchNative = Pointer<Utf8> Function(
  Pointer<PtHandle> handle,
  Pointer<Utf8> sentencesJsonUtf8,
  Int32 beamSize,
  Int32 maxDecodingLength,
);
typedef _PtTranslateBatchDart = Pointer<Utf8> Function(
  Pointer<PtHandle> handle,
  Pointer<Utf8> sentencesJsonUtf8,
  int beamSize,
  int maxDecodingLength,
);

typedef _PtFreeStringNative = Void Function(Pointer<Utf8> ptr);
typedef _PtFreeStringDart = void Function(Pointer<Utf8> ptr);

typedef _PtLastErrorNative = Pointer<Utf8> Function(Pointer<PtHandle> handle);
typedef _PtLastErrorDart = Pointer<Utf8> Function(Pointer<PtHandle> handle);

typedef _PtUnloadNative = Void Function(Pointer<PtHandle> handle);
typedef _PtUnloadDart = void Function(Pointer<PtHandle> handle);

class _PtBindings {
  _PtBindings(DynamicLibrary library)
      : ptInit = library.lookupFunction<_PtInitNative, _PtInitDart>('pt_init'),
        ptTranslateBatch =
            library.lookupFunction<_PtTranslateBatchNative, _PtTranslateBatchDart>(
          'pt_translate_batch',
        ),
        ptFreeString =
            library.lookupFunction<_PtFreeStringNative, _PtFreeStringDart>(
          'pt_free_string',
        ),
        ptLastError =
            library.lookupFunction<_PtLastErrorNative, _PtLastErrorDart>(
          'pt_last_error',
        ),
        ptUnload =
            library.lookupFunction<_PtUnloadNative, _PtUnloadDart>('pt_unload');

  final _PtInitDart ptInit;
  final _PtTranslateBatchDart ptTranslateBatch;
  final _PtFreeStringDart ptFreeString;
  final _PtLastErrorDart ptLastError;
  final _PtUnloadDart ptUnload;
}

/// Synchronous in-isolate FFI session holding the dynamic library bindings and
/// active `PtHandle*` pointers.
class _FfiSession {
  _FfiSession({
    this.libraryPath,
    this.libraryLoader,
    required this.computeType,
    required this.intraThreads,
    required this.interThreads,
  });

  final String? libraryPath;
  final DynamicLibrary Function()? libraryLoader;
  final String computeType;
  final int intraThreads;
  final int interThreads;

  bool _probeAttempted = false;
  _PtBindings? _bindings;
  final Map<String, Pointer<PtHandle>> _handles = <String, Pointer<PtHandle>>{};

  bool ensureLoaded() {
    if (_probeAttempted) {
      return _bindings != null;
    }
    _probeAttempted = true;
    try {
      final lib = _openLibrary();
      _bindings = _PtBindings(lib);
      return true;
    } catch (_) {
      _bindings = null;
      return false;
    }
  }

  DynamicLibrary _openLibrary() {
    if (libraryLoader != null) {
      return libraryLoader!();
    }
    if (libraryPath != null && libraryPath!.trim().isNotEmpty) {
      return DynamicLibrary.open(libraryPath!.trim());
    }

    final fileName = CTranslate2FfiBackend.defaultLibraryName();
    try {
      return DynamicLibrary.open(fileName);
    } catch (_) {
      final exeDir = File(Platform.resolvedExecutable).parent.path;
      final candidate = '$exeDir${Platform.pathSeparator}$fileName';
      if (File(candidate).existsSync()) {
        return DynamicLibrary.open(candidate);
      }
      rethrow;
    }
  }

  String? _readAndFreeError(_PtBindings bindings, Pointer<PtHandle> handle) {
    final errPtr = bindings.ptLastError(handle);
    if (errPtr == nullptr) return null;
    try {
      return errPtr.toDartString();
    } finally {
      bindings.ptFreeString(errPtr);
    }
  }

  Pointer<PtHandle> _getOrInitHandle(_PtBindings bindings, String packDir) {
    final existing = _handles[packDir];
    if (existing != null && existing != nullptr) {
      return existing;
    }

    final dirPtr = packDir.toNativeUtf8();
    final computePtr = computeType.toNativeUtf8();
    try {
      final handle = bindings.ptInit(
        dirPtr,
        computePtr,
        intraThreads,
        interThreads,
      );
      if (handle == nullptr) {
        final err = _readAndFreeError(bindings, nullptr);
        throw StateError(
          'pt_init failed for $packDir: ${err ?? 'unknown native error'}',
        );
      }
      _handles[packDir] = handle;
      return handle;
    } finally {
      calloc.free(dirPtr);
      calloc.free(computePtr);
    }
  }

  List<String> translateBatch({
    required String packDir,
    required List<String> texts,
    required int beamSize,
    required int maxDecodingLength,
  }) {
    if (!ensureLoaded()) {
      throw StateError('Native CTranslate2 FFI library is unavailable.');
    }
    final bindings = _bindings!;
    final handle = _getOrInitHandle(bindings, packDir);

    final jsonPayload = jsonEncode(texts);
    final jsonPtr = jsonPayload.toNativeUtf8();
    Pointer<Utf8> resultPtr = nullptr;
    try {
      resultPtr = bindings.ptTranslateBatch(
        handle,
        jsonPtr,
        beamSize,
        maxDecodingLength,
      );
      if (resultPtr == nullptr) {
        final err = _readAndFreeError(bindings, handle);
        throw StateError(
          'pt_translate_batch failed: ${err ?? 'null response'}',
        );
      }

      final rawJson = resultPtr.toDartString();
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) {
        throw FormatException(
          'Invalid pt_translate_batch JSON payload: $rawJson',
        );
      }
      if (decoded['ok'] != true) {
        throw StateError(
          'pt_translate_batch error: ${decoded['error'] ?? rawJson}',
        );
      }

      final rawTranslations = decoded['translations'] as List<dynamic>?;
      if (rawTranslations == null) {
        throw const FormatException(
          'Missing "translations" field in pt_translate_batch response.',
        );
      }
      return rawTranslations
          .map((e) => e.toString())
          .toList(growable: false);
    } finally {
      calloc.free(jsonPtr);
      if (resultPtr != nullptr) {
        bindings.ptFreeString(resultPtr);
      }
    }
  }

  void unloadAll() {
    final bindings = _bindings;
    if (bindings != null) {
      for (final handle in _handles.values) {
        if (handle != nullptr) {
          bindings.ptUnload(handle);
        }
      }
    }
    _handles.clear();
  }
}

void _ffiWorkerEntry(SendPort mainPort) {
  final workerInbox = ReceivePort();
  mainPort.send(workerInbox.sendPort);

  _FfiSession? session;

  workerInbox.listen((dynamic message) {
    if (message is! Map<String, dynamic>) return;
    final op = message['op'] as String?;
    final replyPort = message['reply'] as SendPort?;

    if (op == 'configure') {
      session = _FfiSession(
        libraryPath: message['libraryPath'] as String?,
        computeType: message['computeType'] as String? ?? 'int8',
        intraThreads: message['intraThreads'] as int? ?? 4,
        interThreads: message['interThreads'] as int? ?? 1,
      );
      replyPort?.send(<String, dynamic>{'ok': true});
      return;
    }

    if (op == 'probe') {
      final loaded = session?.ensureLoaded() ?? false;
      replyPort?.send(<String, dynamic>{'ok': true, 'loaded': loaded});
      return;
    }

    if (op == 'translate') {
      try {
        final s = session;
        if (s == null) {
          throw StateError('FFI worker session not configured.');
        }
        final result = s.translateBatch(
          packDir: message['packDir'] as String,
          texts: (message['texts'] as List<dynamic>).cast<String>(),
          beamSize: message['beamSize'] as int,
          maxDecodingLength: message['maxDecodingLength'] as int,
        );
        replyPort?.send(<String, dynamic>{
          'ok': true,
          'translations': result,
        });
      } catch (error) {
        replyPort?.send(<String, dynamic>{
          'ok': false,
          'error': error.toString(),
        });
      }
      return;
    }

    if (op == 'dispose') {
      session?.unloadAll();
      session = null;
      replyPort?.send(<String, dynamic>{'ok': true});
      workerInbox.close();
      return;
    }
  });
}

/// CTranslate2 + SentencePiece offline NMT backend communicating with
/// `patent_translator_ffi.dll` (or `.so` / `.dylib`) via `dart:ffi`.
class CTranslate2FfiBackend implements TranslationBackend {
  CTranslate2FfiBackend({
    required LanguagePackManager packManager,
    String? libraryPath,
    DynamicLibrary Function()? libraryLoader,
    this.computeType = 'int8',
    this.intraThreads = 4,
    this.interThreads = 1,
    this.defaultBeamSize = 4,
    this.defaultMaxDecodingLength = 256,
    bool useIsolate = true,
  })  : _packManager = packManager,
        _libraryPath = libraryPath,
        _libraryLoader = libraryLoader,
        _useIsolate = useIsolate && libraryLoader == null {
    if (!_useIsolate) {
      _directSession = _FfiSession(
        libraryPath: _libraryPath,
        libraryLoader: _libraryLoader,
        computeType: computeType,
        intraThreads: intraThreads,
        interThreads: interThreads,
      );
    }
  }

  static const String ctranslate2BackendId = 'ctranslate2_ffi';

  final LanguagePackManager _packManager;
  final String? _libraryPath;
  final DynamicLibrary Function()? _libraryLoader;
  final String computeType;
  final int intraThreads;
  final int interThreads;
  final int defaultBeamSize;
  final int defaultMaxDecodingLength;
  final bool _useIsolate;

  _FfiSession? _directSession;
  Isolate? _workerIsolate;
  SendPort? _workerSendPort;
  Future<SendPort?>? _workerStartupFuture;
  bool _disposed = false;
  bool? _cachedLibraryAvailable;

  @override
  String get backendId => ctranslate2BackendId;

  static String defaultLibraryName() {
    if (Platform.isWindows) return 'patent_translator_ffi.dll';
    if (Platform.isMacOS) return 'libpatent_translator_ffi.dylib';
    return 'libpatent_translator_ffi.so';
  }

  Future<bool> _ensureLibraryLoaded() async {
    if (_disposed) return false;
    final cached = _cachedLibraryAvailable;
    if (cached != null) return cached;

    if (!_useIsolate) {
      final loaded = _directSession!.ensureLoaded();
      _cachedLibraryAvailable = loaded;
      return loaded;
    }

    final port = await _ensureWorker();
    if (port == null) {
      _cachedLibraryAvailable = false;
      return false;
    }
    final response = await _sendCommand(port, <String, dynamic>{'op': 'probe'});
    final loaded = response['loaded'] == true;
    _cachedLibraryAvailable = loaded;
    return loaded;
  }

  Future<SendPort?> _ensureWorker() {
    if (_disposed) return Future<SendPort?>.value(null);
    if (_workerSendPort != null) {
      return Future<SendPort?>.value(_workerSendPort);
    }
    final inFlight = _workerStartupFuture;
    if (inFlight != null) return inFlight;

    final future = _spawnWorker();
    _workerStartupFuture = future;
    return future;
  }

  Future<SendPort?> _spawnWorker() async {
    final handshake = ReceivePort();
    try {
      _workerIsolate = await Isolate.spawn(_ffiWorkerEntry, handshake.sendPort);
      final sendPort = await handshake.first as SendPort;
      await _sendCommand(sendPort, <String, dynamic>{
        'op': 'configure',
        'libraryPath': _libraryPath,
        'computeType': computeType,
        'intraThreads': intraThreads,
        'interThreads': interThreads,
      });
      _workerSendPort = sendPort;
      return sendPort;
    } catch (_) {
      _workerIsolate?.kill(priority: Isolate.immediate);
      _workerIsolate = null;
      return null;
    } finally {
      handshake.close();
      _workerStartupFuture = null;
    }
  }

  Future<Map<String, dynamic>> _sendCommand(
    SendPort port,
    Map<String, dynamic> payload,
  ) async {
    final replyPort = ReceivePort();
    try {
      port.send(<String, dynamic>{
        ...payload,
        'reply': replyPort.sendPort,
      });
      final response = await replyPort.first;
      return (response as Map<dynamic, dynamic>).cast<String, dynamic>();
    } finally {
      replyPort.close();
    }
  }

  Future<List<InstalledLanguagePack>?> _resolvePackChain({
    required String sourceLang,
    required String targetLang,
  }) async {
    final src = sourceLang.trim().toLowerCase();
    final dst = targetLang.trim().toLowerCase();
    if (src.isEmpty || dst.isEmpty || src == dst) {
      return null;
    }

    final direct = await _packManager.getInstalledPack(
      sourceLang: src,
      targetLang: dst,
    );
    if (direct != null) {
      return <InstalledLanguagePack>[direct];
    }

    if (src != 'en' && dst != 'en') {
      final toEn = await _packManager.getInstalledPack(
        sourceLang: src,
        targetLang: 'en',
      );
      if (toEn == null) {
        return null;
      }
      final fromEn = await _packManager.getInstalledPack(
        sourceLang: 'en',
        targetLang: dst,
      );
      if (fromEn == null) {
        return null;
      }
      return <InstalledLanguagePack>[toEn, fromEn];
    }

    return null;
  }

  @override
  Future<bool> isAvailable({
    required String sourceLang,
    required String targetLang,
  }) async {
    if (_disposed) return false;
    try {
      final chain = await _resolvePackChain(
        sourceLang: sourceLang,
        targetLang: targetLang,
      );
      if (chain == null || chain.isEmpty) {
        return false;
      }
      return await _ensureLibraryLoaded();
    } catch (_) {
      return false;
    }
  }

  Future<List<String>> _translateSingleHop(
    List<String> texts,
    InstalledLanguagePack pack, {
    int? beamSize,
    int? maxDecodingLength,
    CancellationToken? cancellationToken,
  }) async {
    final verified = await _packManager.verifyPackIntegrity(pack.manifest.packId);
    if (!verified) {
      throw StateError(
        'Language pack ${pack.manifest.packId} failed SHA-256 verification.',
      );
    }

    cancellationToken?.throwIfCancelled();

    final effectiveBeamSize = beamSize ??
        (pack.manifest.beamSize > 0 ? pack.manifest.beamSize : defaultBeamSize);
    final effectiveMaxLen = maxDecodingLength ??
        (pack.manifest.maxDecodingLength > 0
            ? pack.manifest.maxDecodingLength
            : defaultMaxDecodingLength);

    if (!_useIsolate) {
      return _directSession!.translateBatch(
        packDir: pack.directoryPath,
        texts: texts,
        beamSize: effectiveBeamSize,
        maxDecodingLength: effectiveMaxLen,
      );
    }

    final port = await _ensureWorker();
    if (port == null) {
      throw StateError('Failed to start CTranslate2 FFI worker isolate.');
    }
    final response = await _sendCommand(port, <String, dynamic>{
      'op': 'translate',
      'packDir': pack.directoryPath,
      'texts': texts,
      'beamSize': effectiveBeamSize,
      'maxDecodingLength': effectiveMaxLen,
    });
    if (response['ok'] != true) {
      throw StateError(
        response['error']?.toString() ?? 'Unknown CTranslate2 FFI error.',
      );
    }
    cancellationToken?.throwIfCancelled();
    return (response['translations'] as List<dynamic>)
        .map((e) => e.toString())
        .toList(growable: false);
  }

  @override
  Future<List<String>> translateBatch(
    List<String> texts, {
    required String sourceLang,
    required String targetLang,
    int? beamSize,
    int? maxDecodingLength,
    CancellationToken? cancellationToken,
  }) async {
    if (_disposed) {
      throw StateError('CTranslate2FfiBackend has been disposed.');
    }
    cancellationToken?.throwIfCancelled();

    if (texts.isEmpty) {
      return const <String>[];
    }

    final chain = await _resolvePackChain(
      sourceLang: sourceLang,
      targetLang: targetLang,
    );
    if (chain == null || chain.isEmpty) {
      throw StateError(
        'No verified language pack installed for $sourceLang->$targetLang.',
      );
    }

    final libReady = await _ensureLibraryLoaded();
    if (!libReady) {
      throw StateError(
        'Native library ${defaultLibraryName()} is unavailable.',
      );
    }

    var current = texts;
    for (final pack in chain) {
      cancellationToken?.throwIfCancelled();
      current = await _translateSingleHop(
        current,
        pack,
        beamSize: beamSize,
        maxDecodingLength: maxDecodingLength,
        cancellationToken: cancellationToken,
      );
    }
    return current;
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _directSession?.unloadAll();
    _directSession = null;

    final port = _workerSendPort;
    _workerSendPort = null;
    if (port != null) {
      try {
        await _sendCommand(port, <String, dynamic>{'op': 'dispose'})
            .timeout(const Duration(seconds: 2));
      } catch (_) {}
    }
    _workerIsolate?.kill(priority: Isolate.immediate);
    _workerIsolate = null;
  }
}

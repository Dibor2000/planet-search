import '../models/copyright_work.dart';
import 'patent_provider.dart';

/// Unified contract for copyright, publication, and software/database registry providers.
abstract interface class CopyrightProvider {
  String get id;

  Future<List<CopyrightWork>> search(
    String query, {
    int limit = 20,
    CancellationToken? cancelToken,
  });
}

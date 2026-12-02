import '../core/network/api_client.dart';
import '../core/network/json_reader.dart';
import '../models/fleet/page_result.dart';

/// Shared plumbing for the repositories that talk to paged list endpoints.

/// Builds a query string map, leaving out anything unset.
Map<String, String> queryOf(Map<String, Object?> params) => {
  for (final e in params.entries)
    if (e.value != null && '${e.value}'.isNotEmpty) e.key: '${e.value}',
};

PageResult<T> readPage<T>(Object? json, T Function(JsonObject) parse) {
  final page = JsonObject.of(json);
  return PageResult<T>(
    items: [for (final o in page.objects('content')) parse(o)],
    page: page.integer('page'),
    size: page.integer('size'),
    totalElements: page.integer('totalElements'),
    totalPages: page.integer('totalPages'),
  );
}

/// Reads every page of a list (the server caps a page at 100).
Future<List<T>> readAllPages<T>(
  ApiClient api,
  String path,
  Map<String, String> query,
  T Function(JsonObject) parse,
) async {
  const size = 100;
  final all = <T>[];
  var page = 0;
  while (true) {
    final result = readPage(
      await api.get(path, query: {...query, 'page': '$page', 'size': '$size'}),
      parse,
    );
    all.addAll(result.items);
    page++;
    if (result.items.isEmpty || !result.hasNext) return all;
  }
}

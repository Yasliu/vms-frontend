/// One page of a server-side list.
class PageResult<T> {
  const PageResult({
    required this.items,
    required this.page,
    required this.size,
    required this.totalElements,
    required this.totalPages,
  });

  const PageResult.empty()
    : items = const [],
      page = 0,
      size = 0,
      totalElements = 0,
      totalPages = 0;

  final List<T> items;
  final int page;
  final int size;
  final int totalElements;
  final int totalPages;

  bool get hasNext => page + 1 < totalPages;
  bool get hasPrevious => page > 0;
}

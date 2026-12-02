import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/network/api_exception.dart';
import '../../models/fleet/page_result.dart';

enum LoadPhase { loading, ready, failed }

/// Holds one page of a server-side list plus its loading and error state.
///
/// Filters live in the screen; it passes a [fetch] that reads them, and calls
/// [reload] after they change. Responses that arrive after a newer request was
/// started (for example while typing in a search box) are ignored, so the list
/// can never show results for an older search.
class PagedController<T> extends ChangeNotifier {
  PagedController(this._fetch, {this.pageSize = 20});

  final Future<PageResult<T>> Function(int page, int size) _fetch;
  final int pageSize;

  LoadPhase _phase = LoadPhase.loading;
  PageResult<T> _result = PageResult<T>.empty();
  String? _error;
  bool _refreshing = false;
  int _requestId = 0;
  int _page = 0;
  bool _disposed = false;

  LoadPhase get phase => _phase;
  List<T> get items => _result.items;
  int get page => _page;
  int get totalPages => _result.totalPages;
  int get totalElements => _result.totalElements;
  bool get hasNext => _result.hasNext;
  bool get hasPrevious => _page > 0;

  /// Why the last load failed. While [phase] is ready this means a refresh
  /// failed and the previous data is still being shown.
  String? get error => _error;
  bool get isRefreshing => _refreshing;

  /// Loads [page] (the current page when null). The first load shows a loading
  /// state; later loads keep the old rows on screen until new ones arrive.
  Future<void> load({int? page}) async {
    final id = ++_requestId;
    final target = page ?? _page;
    final hadData = _phase == LoadPhase.ready;
    _refreshing = true;
    if (!hadData) _phase = LoadPhase.loading;
    _error = null;
    notifyListeners();

    try {
      final result = await _fetch(target, pageSize);
      if (id != _requestId) return;
      // The last page can disappear after a delete; step back instead of showing nothing.
      if (result.items.isEmpty && target > 0 && result.totalPages > 0) {
        _refreshing = false;
        await load(page: result.totalPages - 1);
        return;
      }
      _result = result;
      _page = target;
      _phase = LoadPhase.ready;
    } on ApiException catch (e) {
      if (id != _requestId) return;
      _error = e.message;
      _phase = hadData ? LoadPhase.ready : LoadPhase.failed;
    }
    if (id == _requestId) {
      _refreshing = false;
      notifyListeners();
    }
  }

  /// Back to the first page, for when filters or the search text changed.
  Future<void> reload() => load(page: 0);

  Future<void> next() => hasNext ? load(page: _page + 1) : Future.value();

  Future<void> previous() =>
      hasPrevious ? load(page: _page - 1) : Future.value();

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

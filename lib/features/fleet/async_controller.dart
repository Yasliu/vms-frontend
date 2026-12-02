import 'package:flutter/foundation.dart';

import '../../core/network/api_exception.dart';
import 'paged_controller.dart';

/// Loads one value (such as the dashboard) with loading, ready and failed
/// states. A failed refresh keeps showing the last good value.
class AsyncController<T> extends ChangeNotifier {
  AsyncController(this._fetch);

  final Future<T> Function() _fetch;

  LoadPhase _phase = LoadPhase.loading;
  T? _data;
  String? _error;
  bool _refreshing = false;
  int _requestId = 0;
  bool _disposed = false;

  LoadPhase get phase => _phase;
  T? get data => _data;
  String? get error => _error;
  bool get isRefreshing => _refreshing;

  Future<void> load() async {
    final id = ++_requestId;
    final hadData = _data != null;
    _refreshing = true;
    if (!hadData) _phase = LoadPhase.loading;
    _error = null;
    notifyListeners();

    try {
      final value = await _fetch();
      if (id != _requestId) return;
      _data = value;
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

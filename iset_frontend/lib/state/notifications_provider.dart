import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/app_notification.dart';
import '../services/api_client.dart';
import 'auth_provider.dart';

/// Loads the notification inbox from the backend, keeps the unread badge fresh
/// with a periodic refresh, and receives live `notification:new` events from
/// the Socket.IO connection.
class NotificationsProvider extends ChangeNotifier {
  NotificationsProvider(this._api);

  final ApiClient _api;

  String? _token;
  List<AppNotification> _items = const [];
  int _unread = 0;
  bool _loading = false;
  String? _error;
  Timer? _poller;

  List<AppNotification> get items => _items;
  int get unread => _unread;
  bool get loading => _loading;
  String? get error => _error;
  bool get hasToken => _token != null;

  void update(AuthProvider auth) {
    final token = auth.status == AuthStatus.authenticated ? auth.token : null;
    if (token == _token) return;
    _token = token;

    if (token == null) {
      _poller?.cancel();
      _poller = null;
      _items = const [];
      _unread = 0;
      _error = null;
      _loading = false;
      notifyListeners();
      return;
    }

    unawaited(refresh());
    _poller?.cancel();
    _poller = Timer.periodic(
      const Duration(seconds: 15),
      (_) => unawaited(refresh(silent: true)),
    );
  }

  Future<void> refresh({bool silent = false}) async {
    final token = _token;
    if (token == null) return;
    if (!silent) {
      _loading = true;
      _error = null;
      notifyListeners();
    }
    try {
      final (items, unread) = await _api.fetchNotifications(token);
      _items = items;
      _unread = unread;
      _error = null;
    } on ApiException catch (error) {
      if (!silent) _error = error.message;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> markRead(AppNotification notification) async {
    if (notification.read) return;
    final token = _token;
    _items = _items
        .map((item) =>
            item.id == notification.id ? item.copyWith(read: true) : item)
        .toList(growable: false);
    _unread = _unread > 0 ? _unread - 1 : 0;
    notifyListeners();

    if (token == null) return;
    try {
      await _api.markNotificationRead(token, notification.id);
    } on ApiException {
      // Keep the optimistic state; the next refresh reconciles it.
    }
  }

  Future<void> markAllRead() async {
    if (_unread == 0) return;
    final token = _token;
    _items = _items
        .map((item) => item.read ? item : item.copyWith(read: true))
        .toList(growable: false);
    _unread = 0;
    notifyListeners();

    if (token == null) return;
    try {
      await _api.markAllNotificationsRead(token);
    } on ApiException {
      // The periodic refresh will restore the real state if this failed.
    }
  }

  /// Prepends a live notification received over Socket.IO without waiting for
  /// the next poll interval.
  void receiveLive(Map<String, dynamic> payload) {
    if (_token == null) return;
    final incoming = AppNotification.fromJson(payload);
    if (incoming.id <= 0) return;
    if (_items.any((item) => item.id == incoming.id)) return;
    _items = [incoming, ..._items];
    if (!incoming.read) _unread += 1;
    notifyListeners();
  }

  Future<void> dismiss(AppNotification notification) async {
    final token = _token;
    final previous = _items;
    final previousUnread = _unread;
    _items = _items
        .where((item) => item.id != notification.id)
        .toList(growable: false);
    if (!notification.read && _unread > 0) _unread -= 1;
    notifyListeners();

    if (token == null) return;
    try {
      await _api.deleteNotification(token, notification.id);
    } on ApiException {
      _items = previous;
      _unread = previousUnread;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _poller?.cancel();
    super.dispose();
  }
}

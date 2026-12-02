import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/study_group.dart';
import '../services/api_client.dart';
import 'auth_provider.dart';

class GroupsProvider extends ChangeNotifier {
  GroupsProvider(this._api, this._prefs);

  static const _cacheKey = 'cached_groups';

  final ApiClient _api;
  final SharedPreferences _prefs;

  String? _token;
  List<StudyGroup> _groups = const [];
  final Map<int, List<GroupMember>> _members = {};
  final Map<int, List<GroupMessage>> _messages = {};
  final Set<int> _loadingMessages = {};
  bool _loading = false;
  bool _creating = false;
  bool _sending = false;
  String? _error;

  List<StudyGroup> get groups => _groups;
  List<StudyGroup> get myGroups =>
      _groups.where((g) => g.isMember).toList(growable: false);
  List<StudyGroup> get discoverGroups =>
      _groups.where((g) => !g.isMember).toList(growable: false);
  bool get loading => _loading;
  bool get creating => _creating;
  bool get sending => _sending;
  String? get error => _error;
  bool get hasToken => _token != null;

  List<GroupMember> members(int groupId) => _members[groupId] ?? const [];
  List<GroupMessage> messages(int groupId) => _messages[groupId] ?? const [];
  bool isLoadingMessages(int groupId) => _loadingMessages.contains(groupId);

  StudyGroup? byId(int groupId) {
    for (final g in _groups) {
      if (g.id == groupId) return g;
    }
    return null;
  }

  void update(AuthProvider auth) {
    final token = auth.status == AuthStatus.authenticated ? auth.token : null;
    if (token == _token) return;
    _token = token;

    if (token == null) {
      _groups = const [];
      _members.clear();
      _messages.clear();
      _loadingMessages.clear();
      _loading = false;
      _error = null;
      _prefs.remove(_cacheKey);
      notifyListeners();
      return;
    }

    _loadCached();
    unawaited(refresh());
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
      _groups = await _api.fetchGroups(token);
      _error = null;
      await _cacheGroups();
    } on ApiException catch (e) {
      if (!silent) _error = e.message;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<StudyGroup?> createGroup({
    required String name,
    String description = '',
    String category = 'study',
    String icon = 'groups',
    bool isPrivate = false,
    List<int> memberIds = const [],
  }) async {
    final token = _token;
    if (token == null) return null;
    _creating = true;
    _error = null;
    notifyListeners();
    try {
      final created = await _api.createGroup(
        token,
        name: name,
        description: description,
        category: category,
        icon: icon,
        isPrivate: isPrivate,
        memberIds: memberIds,
      );
      _groups = [created, ..._groups.where((g) => g.id != created.id)];
      await _cacheGroups();
      return created;
    } on ApiException catch (e) {
      _error = e.message;
      return null;
    } finally {
      _creating = false;
      notifyListeners();
    }
  }

  Future<StudyGroup?> joinByCode(String code) async {
    final token = _token;
    if (token == null) return null;
    _error = null;
    try {
      final joined = await _api.joinGroupByCode(token, code);
      _upsertGroup(joined);
      await _cacheGroups();
      notifyListeners();
      unawaited(loadDetails(joined.id));
      unawaited(loadMessages(joined.id));
      return joined;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return null;
    }
  }

  Future<String?> regenerateInviteCode(int groupId) async {
    final token = _token;
    if (token == null) return null;
    _error = null;
    try {
      final updated = await _api.regenerateGroupInviteCode(token, groupId);
      _upsertGroup(updated);
      await _cacheGroups();
      notifyListeners();
      return updated.inviteCode;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return null;
    }
  }

  Future<void> loadDetails(int groupId) async {
    final token = _token;
    if (token == null) return;
    try {
      final (group, members) = await _api.fetchGroupDetails(token, groupId);
      _upsertGroup(group);
      _members[groupId] = members;
      notifyListeners();
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
    }
  }

  Future<bool> joinGroup(int groupId) async {
    final token = _token;
    if (token == null) return false;
    _error = null;
    try {
      final updated = await _api.joinGroup(token, groupId);
      _upsertGroup(updated);
      await _cacheGroups();
      notifyListeners();
      unawaited(loadDetails(groupId));
      unawaited(loadMessages(groupId));
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return false;
    }
  }

  Future<bool> leaveGroup(int groupId) async {
    final token = _token;
    if (token == null) return false;
    _error = null;
    try {
      final updated = await _api.leaveGroup(token, groupId);
      _upsertGroup(updated);
      await _cacheGroups();
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return false;
    }
  }

  Future<bool> addMember(int groupId, int userId) async {
    final token = _token;
    if (token == null) return false;
    _error = null;
    try {
      final (group, members) =
          await _api.addGroupMember(token, groupId, userId);
      _upsertGroup(group);
      _members[groupId] = members;
      await _cacheGroups();
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteGroup(int groupId) async {
    final token = _token;
    if (token == null) return false;
    _error = null;
    try {
      await _api.deleteGroup(token, groupId);
      receiveDeletedGroup(groupId);
      await _cacheGroups();
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return false;
    }
  }

  Future<void> loadMessages(int groupId) async {
    final token = _token;
    if (token == null || _loadingMessages.contains(groupId)) return;
    _loadingMessages.add(groupId);
    notifyListeners();
    try {
      final loaded = await _api.fetchGroupMessages(token, groupId);
      _messages[groupId] = _mergeMessages(_messages[groupId] ?? const [], loaded);
    } on ApiException {
      _messages.putIfAbsent(groupId, () => <GroupMessage>[]);
    } finally {
      _loadingMessages.remove(groupId);
      notifyListeners();
    }
  }

  Future<bool> sendMessage(int groupId, String content) async {
    final token = _token;
    final text = content.trim();
    if (token == null || text.isEmpty) return false;
    _sending = true;
    _error = null;
    notifyListeners();
    try {
      final sent = await _api.sendGroupMessage(token, groupId, text);
      _appendMessage(sent);
      return true;
    } on ApiException catch (e) {
      _error = e.message;
      return false;
    } finally {
      _sending = false;
      notifyListeners();
    }
  }

  void receiveLiveMessage(Map<String, dynamic> payload) {
    if (_token == null) return;
    final message = GroupMessage.fromJson(payload);
    if (message.id <= 0 || message.groupId <= 0) return;
    _appendMessage(message);
    notifyListeners();
  }

  void receiveDeletedGroup(int groupId) {
    _groups = _groups.where((g) => g.id != groupId).toList(growable: false);
    _members.remove(groupId);
    _messages.remove(groupId);
    notifyListeners();
  }

  void _appendMessage(GroupMessage message) {
    _messages[message.groupId] =
        _mergeMessages(_messages[message.groupId] ?? const [], [message]);
    final existing = byId(message.groupId);
    if (existing != null) {
      _upsertGroup(
        existing.copyWith(
          lastMessage: message.content,
          lastMessageAt: message.createdAt,
        ),
      );
    }
  }

  void _upsertGroup(StudyGroup updated) {
    final index = _groups.indexWhere((g) => g.id == updated.id);
    if (index == -1) {
      _groups = [updated, ..._groups];
    } else {
      final copy = List<StudyGroup>.from(_groups);
      copy[index] = updated;
      _groups = copy;
    }
  }

  static List<GroupMessage> _mergeMessages(
    Iterable<GroupMessage> current,
    Iterable<GroupMessage> incoming,
  ) {
    final byId = <int, GroupMessage>{};
    for (final m in current) {
      byId[m.id] = m;
    }
    for (final m in incoming) {
      byId[m.id] = m;
    }
    final merged = byId.values.toList();
    merged.sort((a, b) {
      final at = a.sentAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final bt = b.sentAt ?? DateTime.fromMillisecondsSinceEpoch(0);
      final cmp = at.compareTo(bt);
      return cmp != 0 ? cmp : a.id.compareTo(b.id);
    });
    return merged;
  }

  void _loadCached() {
    final raw = _prefs.getString(_cacheKey);
    if (raw == null) return;
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      _groups = list
          .map((e) => StudyGroup.fromJson(e as Map<String, dynamic>))
          .toList(growable: false);
    } catch (_) {}
  }

  Future<void> _cacheGroups() async {
    try {
      await _prefs.setString(
        _cacheKey,
        jsonEncode(_groups.map((g) => g.toJson()).toList()),
      );
    } catch (_) {}
  }
}

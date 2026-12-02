import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/app_notification.dart';
import '../models/chat_message.dart';
import '../models/study_group.dart';
import '../models/user.dart';

class ApiException implements Exception {
  final String message;

  /// True when the request failed because the device has no usable network path
  /// to the server. The UI shows the friendly offline message for these.
  final bool isNetworkError;

  const ApiException(this.message, {this.isNetworkError = false});
  @override
  String toString() => message;
}

class AuthResult {
  final String token;
  final AppUser user;
  const AuthResult({required this.token, required this.user});
}

class ApiClient {
  ApiClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _timeout = Duration(seconds: 10);

  Future<dynamic> _send(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    String? token,
  }) async {
    final uri = Uri.parse(apiUrl(path));
    final headers = <String, String>{'Content-Type': 'application/json'};
    if (token != null) headers['Authorization'] = 'Bearer $token';

    late http.Response response;
    try {
      final Future<http.Response> request;
      if (method == 'POST') {
        request = _client.post(uri,
            headers: headers, body: jsonEncode(body ?? const {}));
      } else if (method == 'DELETE') {
        request = _client.delete(uri, headers: headers);
      } else {
        request = _client.get(uri, headers: headers);
      }
      response = await request.timeout(_timeout);
    } on TimeoutException {
      throw const ApiException(
        "You're in offline mode. Check your connection.",
        isNetworkError: true,
      );
    } on http.ClientException {
      throw const ApiException(
        "You're in offline mode. Check your connection.",
        isNetworkError: true,
      );
    }

    dynamic data;
    try {
      data = jsonDecode(response.body);
    } catch (_) {
      throw ApiException('Unexpected server response (${response.statusCode})');
    }

    if (response.statusCode >= 200 && response.statusCode < 300) return data;

    final serverMessage =
        data is Map<String, dynamic> ? data['error']?.toString() : null;
    throw ApiException(
        serverMessage ?? 'Request failed (${response.statusCode})');
  }

  /// Most endpoints return a JSON object. Decode defensively so a wrong shape
  /// becomes a readable error instead of a cast exception.
  Map<String, dynamic> _object(dynamic data, String path) {
    if (data is Map<String, dynamic>) return data;
    throw ApiException('Unexpected server response for $path');
  }

  Future<void> register({
    required String studentId,
    required String name,
    required String password,
  }) async {
    await _send('/api/auth/register',
        method: 'POST',
        body: {'student_id': studentId, 'name': name, 'password': password});
  }

  Future<AuthResult> login({
    required String studentId,
    required String password,
  }) async {
    final data = _object(
      await _send('/api/auth/login',
          method: 'POST',
          body: {'student_id': studentId, 'password': password}),
      'login',
    );
    return AuthResult(
      token: data['token'] as String,
      user: AppUser.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  Future<AppUser> fetchMe(String token) async {
    final data = _object(await _send('/api/auth/me', token: token), 'me');
    return AppUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<List<AppUser>> fetchUsers(String token) async {
    final data = _object(await _send('/api/auth/users', token: token), 'users');
    final list = data['users'] as List<dynamic>;
    return list
        .map((u) => AppUser.fromJson(u as Map<String, dynamic>))
        .toList(growable: false);
  }

  /// Server-side student search. Kept separate from [fetchUsers] so test fakes
  /// and existing callers do not need to implement an optional parameter.
  Future<List<AppUser>> searchUsers(String token, String query) async {
    final suffix = '?q=${Uri.encodeQueryComponent(query.trim())}';
    final data =
        _object(await _send('/api/auth/users$suffix', token: token), 'users');
    final list = data['users'] as List<dynamic>;
    return list
        .map((u) => AppUser.fromJson(u as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<(List<AppNotification>, int)> fetchNotifications(String token) async {
    final data = _object(
        await _send('/api/notifications', token: token), 'notifications');
    final list = data['notifications'];
    final unread = data['unread'];
    return (
      list is List<dynamic>
          ? list
              .map((n) => AppNotification.fromJson(n as Map<String, dynamic>))
              .toList(growable: false)
          : <AppNotification>[],
      unread is int ? unread : int.tryParse(unread?.toString() ?? '') ?? 0,
    );
  }

  Future<void> markNotificationRead(String token, int id) async {
    await _send('/api/notifications/$id/read', method: 'POST', token: token);
  }

  Future<void> markAllNotificationsRead(String token) async {
    await _send('/api/notifications/read-all', method: 'POST', token: token);
  }

  Future<void> deleteNotification(String token, int id) async {
    await _send('/api/notifications/$id', method: 'DELETE', token: token);
  }

  Future<List<ChatMessage>> fetchConversation(String token, int otherId) async {
    final data = await _send('/api/messages/$otherId', token: token);
    final list = _conversationList(data);
    return list
        .map((m) => ChatMessage.fromJson(m as Map<String, dynamic>))
        .toList(growable: false);
  }

  /// The backend currently returns a bare JSON array. A small wrapper object
  /// is also accepted so older/newer API shapes can both be read without
  /// losing messages.
  static List<dynamic> _conversationList(dynamic data) {
    if (data is List<dynamic>) return data;
    if (data is Map<String, dynamic>) {
      for (final key in const ['messages', 'conversation', 'history']) {
        final value = data[key];
        if (value is List<dynamic>) return value;
      }
    }
    throw const ApiException('Unexpected conversation response');
  }

  Future<ChatMessage> sendMessage(
    String token,
    int receiverId,
    String content,
  ) async {
    final data = _object(
      await _send(
        '/api/messages/send',
        method: 'POST',
        token: token,
        body: {'receiver_id': receiverId, 'content': content.trim()},
      ),
      'send message',
    );
    return ChatMessage.fromJson(data);
  }

  Future<List<StudyGroup>> fetchGroups(String token, {String? query}) async {
    final q = query?.trim() ?? '';
    final suffix = q.isEmpty ? '' : '?q=${Uri.encodeQueryComponent(q)}';
    final data =
        _object(await _send('/api/groups$suffix', token: token), 'groups');
    final list = data['groups'];
    if (list is! List<dynamic>) return const [];
    return list
        .map((g) => StudyGroup.fromJson(g as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<StudyGroup> createGroup(
    String token, {
    required String name,
    String description = '',
    String category = 'study',
    String icon = 'groups',
    bool isPrivate = false,
    List<int> memberIds = const [],
  }) async {
    final data = _object(
      await _send(
        '/api/groups',
        method: 'POST',
        token: token,
        body: {
          'name': name.trim(),
          'description': description.trim(),
          'category': category,
          'icon': icon,
          'is_private': isPrivate,
          'member_ids': memberIds,
        },
      ),
      'create group',
    );
    return StudyGroup.fromJson(data['group'] as Map<String, dynamic>);
  }

  Future<StudyGroup> joinGroupByCode(String token, String code) async {
    final data = _object(
      await _send(
        '/api/groups/join-by-code',
        method: 'POST',
        token: token,
        body: {'code': code.trim().toUpperCase()},
      ),
      'join group by code',
    );
    return StudyGroup.fromJson(data['group'] as Map<String, dynamic>);
  }

  Future<StudyGroup> regenerateGroupInviteCode(
      String token, int groupId) async {
    final data = _object(
      await _send(
        '/api/groups/$groupId/invite-code',
        method: 'POST',
        token: token,
      ),
      'regenerate invite code',
    );
    return StudyGroup.fromJson(data['group'] as Map<String, dynamic>);
  }

  Future<(StudyGroup, List<GroupMember>)> fetchGroupDetails(
    String token,
    int groupId,
  ) async {
    final data = _object(
        await _send('/api/groups/$groupId', token: token), 'group details');
    final group = StudyGroup.fromJson(data['group'] as Map<String, dynamic>);
    final rawMembers = data['members'];
    final members = rawMembers is List<dynamic>
        ? rawMembers
            .map((m) => GroupMember.fromJson(m as Map<String, dynamic>))
            .toList(growable: false)
        : const <GroupMember>[];
    return (group, members);
  }

  Future<StudyGroup> joinGroup(String token, int groupId) async {
    final data = _object(
      await _send('/api/groups/$groupId/join', method: 'POST', token: token),
      'join group',
    );
    return StudyGroup.fromJson(data['group'] as Map<String, dynamic>);
  }

  Future<StudyGroup> leaveGroup(String token, int groupId) async {
    final data = _object(
      await _send('/api/groups/$groupId/leave', method: 'POST', token: token),
      'leave group',
    );
    return StudyGroup.fromJson(data['group'] as Map<String, dynamic>);
  }

  Future<(StudyGroup, List<GroupMember>)> addGroupMember(
    String token,
    int groupId,
    int userId,
  ) async {
    final data = _object(
      await _send(
        '/api/groups/$groupId/members',
        method: 'POST',
        token: token,
        body: {'user_id': userId},
      ),
      'add group member',
    );
    final group = StudyGroup.fromJson(data['group'] as Map<String, dynamic>);
    final rawMembers = data['members'];
    final members = rawMembers is List<dynamic>
        ? rawMembers
            .map((m) => GroupMember.fromJson(m as Map<String, dynamic>))
            .toList(growable: false)
        : const <GroupMember>[];
    return (group, members);
  }

  Future<void> deleteGroup(String token, int groupId) async {
    await _send('/api/groups/$groupId', method: 'DELETE', token: token);
  }

  Future<List<GroupMessage>> fetchGroupMessages(
    String token,
    int groupId,
  ) async {
    final data = _object(
      await _send('/api/groups/$groupId/messages', token: token),
      'group messages',
    );
    final list = data['messages'];
    if (list is! List<dynamic>) return const [];
    return list
        .map((m) => GroupMessage.fromJson(m as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<GroupMessage> sendGroupMessage(
    String token,
    int groupId,
    String content,
  ) async {
    final data = _object(
      await _send(
        '/api/groups/$groupId/messages',
        method: 'POST',
        token: token,
        body: {'content': content.trim()},
      ),
      'send group message',
    );
    return GroupMessage.fromJson(data['message'] as Map<String, dynamic>);
  }
}

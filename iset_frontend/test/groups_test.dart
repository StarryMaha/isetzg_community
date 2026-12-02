import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:iset_community/models/study_group.dart';
import 'package:iset_community/models/user.dart';
import 'package:iset_community/screens/groups_screen.dart';
import 'package:iset_community/services/api_client.dart';
import 'package:iset_community/state/auth_provider.dart';
import 'package:iset_community/state/chat_provider.dart';
import 'package:iset_community/state/groups_provider.dart';

class _NoopClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    return http.StreamedResponse(const Stream.empty(), 200);
  }
}

class _FakeGroupsApi extends ApiClient {
  _FakeGroupsApi() : super(client: _NoopClient());

  final List<StudyGroup> _groups = [
    const StudyGroup(
      id: 1,
      name: 'Algorithms',
      description: 'Exam prep',
      category: 'study',
      icon: 'code',
      memberCount: 3,
      isMember: true,
      role: 'member',
    ),
    const StudyGroup(
      id: 2,
      name: 'Networks',
      description: 'Cisco lab',
      category: 'study',
      icon: 'router',
      memberCount: 2,
      isMember: false,
    ),
  ];

  int _nextId = 3;

  @override
  Future<AppUser> fetchMe(String token) async =>
      const AppUser(id: 1, studentId: 'S001', name: 'Hassan');

  @override
  Future<List<AppUser>> fetchUsers(String token) async => const [
        AppUser(id: 2, studentId: 'S002', name: 'Amira'),
      ];

  @override
  Future<List<StudyGroup>> fetchGroups(String token, {String? query}) async =>
      List<StudyGroup>.from(_groups);

  @override
  Future<StudyGroup> createGroup(
    String token, {
    required String name,
    String description = '',
    String category = 'study',
    String icon = 'groups',
    bool isPrivate = false,
    List<int> memberIds = const [],
  }) async {
    final created = StudyGroup(
      id: _nextId++,
      name: name,
      description: description,
      category: category,
      icon: icon,
      creatorId: 1,
      isPrivate: isPrivate,
      inviteCode: 'CODE${_nextId - 1}9',
      memberCount: 1 + memberIds.length,
      isMember: true,
      role: 'admin',
    );
    _groups.insert(0, created);
    return created;
  }

  @override
  Future<StudyGroup> joinGroupByCode(String token, String code) async {
    final normalized = code.trim().toUpperCase();
    if (normalized == 'FRIEND9') {
      final joined = StudyGroup(
        id: 99,
        name: 'Friends PFE',
        description: 'Private group',
        category: 'project',
        icon: 'code',
        isPrivate: true,
        inviteCode: 'FRIEND9',
        memberCount: 2,
        isMember: true,
        role: 'member',
      );
      _groups.insert(0, joined);
      return joined;
    }
    throw const ApiException('No group found with that code');
  }

  @override
  Future<StudyGroup> regenerateGroupInviteCode(
      String token, int groupId) async {
    final idx = _groups.indexWhere((e) => e.id == groupId);
    final updated = _groups[idx].copyWith(inviteCode: 'NEW777');
    _groups[idx] = updated;
    return updated;
  }

  @override
  Future<(StudyGroup, List<GroupMember>)> fetchGroupDetails(
      String token, int groupId) async {
    final g = _groups.firstWhere((e) => e.id == groupId);
    return (
      g,
      const [GroupMember(id: 1, studentId: 'S001', name: 'Hassan', role: 'admin')],
    );
  }

  @override
  Future<StudyGroup> joinGroup(String token, int groupId) async {
    final idx = _groups.indexWhere((e) => e.id == groupId);
    final updated = _groups[idx].copyWith(
      isMember: true,
      role: 'member',
      memberCount: _groups[idx].memberCount + 1,
    );
    _groups[idx] = updated;
    return updated;
  }

  @override
  Future<StudyGroup> leaveGroup(String token, int groupId) async {
    final idx = _groups.indexWhere((e) => e.id == groupId);
    final updated = _groups[idx].copyWith(
      isMember: false,
      role: null,
      memberCount: _groups[idx].memberCount - 1,
    );
    _groups[idx] = updated;
    return updated;
  }

  @override
  Future<List<GroupMessage>> fetchGroupMessages(
      String token, int groupId) async {
    return const [];
  }

  @override
  Future<GroupMessage> sendGroupMessage(
      String token, int groupId, String content) async {
    return GroupMessage(
      id: 100,
      groupId: groupId,
      senderId: 1,
      senderName: 'Hassan',
      senderStudentId: 'S001',
      content: content,
      createdAt: '2026-12-02T18:00:00Z',
    );
  }

  @override
  Future<void> deleteGroup(String token, int groupId) async {
    _groups.removeWhere((e) => e.id == groupId);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('GroupsProvider create, join, live message and delete', () async {
    SharedPreferences.setMockInitialValues({
      'auth_token': 'tok',
      'user_id': 1,
      'student_id': 'S001',
      'user_name': 'Hassan',
    });
    final prefs = await SharedPreferences.getInstance();
    final api = _FakeGroupsApi();
    final auth = AuthProvider(api, prefs);
    await auth.restore();

    final provider = GroupsProvider(api, prefs)..update(auth);
    await Future<void>.delayed(Duration.zero);

    expect(provider.groups.length, 2);
    expect(provider.myGroups.length, 1);
    expect(provider.discoverGroups.length, 1);

    final created = await provider.createGroup(
      name: 'Flutter PFE',
      description: 'Final year project',
      category: 'project',
      icon: 'code',
      isPrivate: true,
      memberIds: [2],
    );
    expect(created, isNotNull);
    expect(created!.isAdmin, isTrue);
    expect(created.isPrivate, isTrue);
    expect(created.inviteCode, isNotNull);
    expect(created.memberCount, 2);

    final regenerated = await provider.regenerateInviteCode(created.id);
    expect(regenerated, 'NEW777');
    expect(provider.byId(created.id)?.inviteCode, 'NEW777');

    final joinedByCode = await provider.joinByCode('friend9');
    expect(joinedByCode, isNotNull);
    expect(joinedByCode!.name, 'Friends PFE');

    provider.receiveLiveMessage({
      'id': 55,
      'group_id': created.id,
      'sender_id': 2,
      'sender_name': 'Amira',
      'sender_student_id': 'S002',
      'content': 'Hello team!',
      'created_at': '2026-12-02T18:05:00Z',
    });
    expect(provider.messages(created.id).single.content, 'Hello team!');
    expect(provider.byId(created.id)?.lastMessage, 'Hello team!');

    final deleted = await provider.deleteGroup(created.id);
    expect(deleted, isTrue);
    expect(provider.byId(created.id), isNull);
  });

  testWidgets('GroupsScreen filters and creates a new group',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'auth_token': 'tok',
      'user_id': 1,
      'student_id': 'S001',
      'user_name': 'Hassan',
    });
    final prefs = await SharedPreferences.getInstance();
    final api = _FakeGroupsApi();
    final auth = AuthProvider(api, prefs);
    await auth.restore();

    final groups = GroupsProvider(api, prefs)..update(auth);
    final chat = ChatProvider(api, prefs, connectSocket: false)..update(auth);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<ApiClient>.value(value: api),
          ChangeNotifierProvider<AuthProvider>.value(value: auth),
          ChangeNotifierProvider<GroupsProvider>.value(value: groups),
          ChangeNotifierProvider<ChatProvider>.value(value: chat),
        ],
        child: const MaterialApp(home: GroupsScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Algorithms'), findsOneWidget);
    expect(find.text('Networks'), findsOneWidget);

    await tester.tap(find.text('My groups (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Algorithms'), findsOneWidget);
    expect(find.text('Networks'), findsNothing);

    await tester.tap(find.text('New group'));
    await tester.pumpAndSettle();
    expect(find.text('Create study group'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Group name (e.g. TI2 Algorithms)'),
      'Robotics ISET',
    );
    final createBtn = find.widgetWithText(FilledButton, 'Create group');
    await tester.ensureVisible(createBtn);
    await tester.tap(createBtn);
    await tester.pumpAndSettle();

    expect(find.text('Robotics ISET'), findsOneWidget);
    expect(find.textContaining('Invite code:'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Join code'));
    await tester.pumpAndSettle();
    expect(find.text('Join group with code'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'FRIEND9');
    await tester.tap(find.widgetWithText(FilledButton, 'Join'));
    await tester.pumpAndSettle();
    expect(find.text('Friends PFE'), findsOneWidget);
  });
}

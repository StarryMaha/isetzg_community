class StudyGroup {
  final int id;
  final String name;
  final String description;
  final String category;
  final String icon;
  final int? creatorId;
  final bool isPrivate;
  final String? inviteCode;
  final int memberCount;
  final bool isMember;
  final String? role;
  final String? lastMessage;
  final String? lastMessageAt;

  const StudyGroup({
    required this.id,
    required this.name,
    required this.description,
    required this.category,
    required this.icon,
    this.creatorId,
    this.isPrivate = false,
    this.inviteCode,
    required this.memberCount,
    required this.isMember,
    this.role,
    this.lastMessage,
    this.lastMessageAt,
  });

  bool get isAdmin => role == 'admin';

  factory StudyGroup.fromJson(Map<String, dynamic> json) {
    return StudyGroup(
      id: _asInt(json['id']),
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      category: json['category']?.toString() ?? 'study',
      icon: json['icon']?.toString() ?? 'groups',
      creatorId:
          json['creator_id'] == null ? null : _asInt(json['creator_id']),
      isPrivate:
          json['is_private'] == true || _asInt(json['is_private']) == 1,
      inviteCode: json['invite_code']?.toString(),
      memberCount: _asInt(json['member_count']),
      isMember: json['is_member'] == true || _asInt(json['is_member']) == 1,
      role: json['role']?.toString(),
      lastMessage: json['last_message']?.toString(),
      lastMessageAt: json['last_message_at']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'category': category,
        'icon': icon,
        'creator_id': creatorId,
        'is_private': isPrivate,
        'invite_code': inviteCode,
        'member_count': memberCount,
        'is_member': isMember,
        'role': role,
        'last_message': lastMessage,
        'last_message_at': lastMessageAt,
      };

  StudyGroup copyWith({
    bool? isPrivate,
    String? inviteCode,
    int? memberCount,
    bool? isMember,
    String? role,
    String? lastMessage,
    String? lastMessageAt,
  }) {
    return StudyGroup(
      id: id,
      name: name,
      description: description,
      category: category,
      icon: icon,
      creatorId: creatorId,
      isPrivate: isPrivate ?? this.isPrivate,
      inviteCode: inviteCode ?? this.inviteCode,
      memberCount: memberCount ?? this.memberCount,
      isMember: isMember ?? this.isMember,
      role: role ?? this.role,
      lastMessage: lastMessage ?? this.lastMessage,
      lastMessageAt: lastMessageAt ?? this.lastMessageAt,
    );
  }

  static int _asInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}

class GroupMember {
  final int id;
  final String studentId;
  final String name;
  final String role;

  const GroupMember({
    required this.id,
    required this.studentId,
    required this.name,
    required this.role,
  });

  bool get isAdmin => role == 'admin';

  factory GroupMember.fromJson(Map<String, dynamic> json) {
    return GroupMember(
      id: json['id'] is int
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '') ?? 0,
      studentId: json['student_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      role: json['role']?.toString() ?? 'member',
    );
  }
}

class GroupMessage {
  final int id;
  final int groupId;
  final int senderId;
  final String senderName;
  final String senderStudentId;
  final String content;
  final String createdAt;

  const GroupMessage({
    required this.id,
    required this.groupId,
    required this.senderId,
    required this.senderName,
    required this.senderStudentId,
    required this.content,
    required this.createdAt,
  });

  factory GroupMessage.fromJson(Map<String, dynamic> json) {
    return GroupMessage(
      id: _asInt(json['id']),
      groupId: _asInt(json['group_id']),
      senderId: _asInt(json['sender_id']),
      senderName: json['sender_name']?.toString() ?? 'Student',
      senderStudentId: json['sender_student_id']?.toString() ?? '',
      content: json['content']?.toString() ?? '',
      createdAt: json['created_at']?.toString() ?? '',
    );
  }

  DateTime? get sentAt {
    if (createdAt.isEmpty) return null;
    try {
      final text = createdAt.contains('T')
          ? createdAt
          : createdAt.replaceFirst(' ', 'T');
      final utc = text.endsWith('Z') ? text : '${text}Z';
      return DateTime.parse(utc).toLocal();
    } catch (_) {
      return null;
    }
  }

  String get timeLabel {
    final time = sentAt;
    if (time == null) return '';
    final h = time.hour.toString().padLeft(2, '0');
    final m = time.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static int _asInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}

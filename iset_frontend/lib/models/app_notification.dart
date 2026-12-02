class AppNotification {
  final int id;
  final String type;
  final String title;
  final String body;
  final Map<String, dynamic>? data;
  final bool read;
  final String createdAt;

  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.read,
    required this.createdAt,
    this.data,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    return AppNotification(
      id: _asInt(json['id']),
      type: json['type']?.toString() ?? 'system',
      title: json['title']?.toString() ?? '',
      body: json['body']?.toString() ?? '',
      data: rawData is Map<String, dynamic>
          ? rawData
          : rawData is Map
              ? Map<String, dynamic>.from(rawData)
              : null,
      read: json['read'] == true || _asInt(json['read'] ?? 0) == 1,
      createdAt: json['created_at']?.toString() ?? '',
    );
  }

  AppNotification copyWith({bool? read}) {
    return AppNotification(
      id: id,
      type: type,
      title: title,
      body: body,
      data: data,
      read: read ?? this.read,
      createdAt: createdAt,
    );
  }

  int? get senderId {
    final value = data?['sender_id'];
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '');
  }

  String? get senderName => data?['sender_name']?.toString();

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
    final now = DateTime.now();
    final sameDay =
        now.year == time.year && now.month == time.month && now.day == time.day;
    if (sameDay) {
      final h = time.hour.toString().padLeft(2, '0');
      final m = time.minute.toString().padLeft(2, '0');
      return '$h:$m';
    }
    final d = time.day.toString().padLeft(2, '0');
    final mo = time.month.toString().padLeft(2, '0');
    return '$d/$mo';
  }

  static int _asInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }
}

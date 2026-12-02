import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_notification.dart';
import '../models/user.dart';
import '../state/notifications_provider.dart';
import '../theme.dart';
import 'chat_screen.dart';
import 'group_detail_screen.dart';
import 'iset_info_screen.dart';
import 'wifi_dashboard_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) context.read<NotificationsProvider>().refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<NotificationsProvider>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (provider.unread > 0)
            TextButton(
              onPressed: provider.markAllRead,
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: provider.refresh,
        child: _body(provider),
      ),
    );
  }

  Widget _body(NotificationsProvider provider) {
    if (!provider.hasToken) {
      return ListView(
        padding: const EdgeInsets.all(28),
        children: const [
          SizedBox(height: 60),
          Icon(Icons.notifications_off_outlined,
              size: 52, color: AppColors.muted),
          SizedBox(height: 14),
          Text('Sign in to receive notifications.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted)),
        ],
      );
    }

    if (provider.loading && provider.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.error != null && provider.items.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(28),
        children: [
          const SizedBox(height: 60),
          const Icon(Icons.cloud_off, size: 52, color: AppColors.muted),
          const SizedBox(height: 14),
          Text(provider.error!, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          Center(
            child: FilledButton(
              onPressed: provider.refresh,
              child: const Text('Try again'),
            ),
          ),
        ],
      );
    }

    if (provider.items.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(28),
        children: const [
          SizedBox(height: 60),
          Icon(Icons.notifications_none, size: 52, color: AppColors.muted),
          SizedBox(height: 14),
          Text('No notifications yet.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted)),
          Text('Messages and campus announcements will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 13)),
        ],
      );
    }

    return Column(
      children: [
        if (provider.error != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.redAccent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(Icons.cloud_off, size: 16, color: Colors.redAccent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    provider.error!,
                    style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                  ),
                ),
                TextButton(
                  onPressed: provider.refresh,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: provider.items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, index) {
              final item = provider.items[index];
              return Dismissible(
                key: ValueKey('notif_${item.id}'),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.delete_outline, color: Colors.redAccent),
                ),
                onDismissed: (_) => provider.dismiss(item),
                child: _NotificationTile(
                  notification: item,
                  onTap: () => _openNotification(provider, item),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _openNotification(
    NotificationsProvider provider,
    AppNotification notification,
  ) async {
    await provider.markRead(notification);
    if (!mounted) return;

    final senderId = notification.senderId;
    if (notification.type == 'message' && senderId != null) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            peer: AppUser(
              id: senderId,
              studentId:
                  notification.data?['sender_student_id']?.toString() ?? '',
              name: notification.senderName ?? 'Student',
            ),
          ),
        ),
      );
      return;
    }

    if (notification.data?['screen'] == 'iset_info') {
      final section = notification.data?['section']?.toString() ?? 'about';
      Navigator.of(context).push(
        MaterialPageRoute(
            builder: (_) => IsetInfoScreen(initialSection: section)),
      );
      return;
    }

    if (notification.data?['screen'] == 'wifi') {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const WifiDashboardScreen()),
      );
      return;
    }

    if (notification.data?['screen'] == 'group') {
      final rawId = notification.data?['group_id'];
      final groupId =
          rawId is int ? rawId : int.tryParse(rawId?.toString() ?? '');
      if (groupId != null) {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => GroupDetailScreen(groupId: groupId)),
        );
        return;
      }
    }

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(notification.title,
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              Text(notification.body, style: const TextStyle(height: 1.5)),
              const SizedBox(height: 14),
              Text(
                _fullDate(notification),
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  final AppNotification notification;
  final VoidCallback onTap;

  const _NotificationTile({required this.notification, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final unread = !notification.read;
    return Material(
      color: unread
          ? AppColors.primary.withValues(alpha: 0.08)
          : AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(_iconFor(notification.type),
                    size: 20,
                    color: unread ? AppColors.primary : AppColors.muted),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            notification.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight:
                                  unread ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(notification.timeLabel,
                            style: const TextStyle(
                                color: AppColors.muted, fontSize: 11)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      notification.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.muted, fontSize: 13, height: 1.35),
                    ),
                  ],
                ),
              ),
              if (unread) ...[
                const SizedBox(width: 8),
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(top: 6),
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static IconData _iconFor(String type) {
    switch (type) {
      case 'message':
        return Icons.chat_bubble_outline;
      case 'announcement':
        return Icons.campaign_outlined;
      case 'group':
        return Icons.groups_outlined;
      default:
        return Icons.notifications_none;
    }
  }
}

String _fullDate(AppNotification notification) {
  final time = notification.sentAt;
  if (time == null) return '';
  final d = time.day.toString().padLeft(2, '0');
  final m = time.month.toString().padLeft(2, '0');
  final h = time.hour.toString().padLeft(2, '0');
  final min = time.minute.toString().padLeft(2, '0');
  return '$d/$m/${time.year} at $h:$min';
}

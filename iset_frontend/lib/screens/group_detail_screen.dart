import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/study_group.dart';
import '../state/auth_provider.dart';
import '../state/chat_provider.dart';
import '../state/groups_provider.dart';
import '../theme.dart';

IconData groupIconFor(String iconName) {
  switch (iconName) {
    case 'code':
      return Icons.code;
    case 'router':
      return Icons.router_outlined;
    case 'storage':
      return Icons.storage_outlined;
    case 'translate':
      return Icons.translate;
    case 'school':
      return Icons.school_outlined;
    case 'science':
      return Icons.science_outlined;
    default:
      return Icons.groups_outlined;
  }
}

String groupCategoryLabel(String category) {
  switch (category) {
    case 'club':
      return 'Club';
    case 'department':
      return 'Department';
    case 'project':
      return 'Project';
    default:
      return 'Study';
  }
}

class GroupDetailScreen extends StatefulWidget {
  final int groupId;
  final StudyGroup? initialGroup;

  const GroupDetailScreen({
    super.key,
    required this.groupId,
    this.initialGroup,
  });

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen> {
  final _messageController = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      final groups = context.read<GroupsProvider>();
      unawaited(groups.loadDetails(widget.groupId));
      final g = groups.byId(widget.groupId) ?? widget.initialGroup;
      if (g?.isMember == true) {
        unawaited(groups.loadMessages(widget.groupId));
      }
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;
    final groups = context.read<GroupsProvider>();
    final ok = await groups.sendMessage(widget.groupId, text);
    if (!mounted) return;
    if (ok) {
      _messageController.clear();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(groups.error ?? 'Could not send message')),
      );
    }
  }

  Future<void> _join() async {
    final ok = await context.read<GroupsProvider>().joinGroup(widget.groupId);
    if (!mounted) return;
    if (!ok) {
      final err = context.read<GroupsProvider>().error;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(err ?? 'Could not join group')),
      );
    }
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Invite code $code copied')),
    );
  }

  Future<void> _openInviteCodeDialog(StudyGroup group) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => Consumer<GroupsProvider>(
        builder: (_, groups, __) {
          final current = groups.byId(group.id) ?? group;
          final code = current.inviteCode;
          return AlertDialog(
            backgroundColor: AppColors.surface,
            title: const Text('Group invite code'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Share this code with your friends so they can join the group.',
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: SelectableText(
                    code ?? '——',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 6,
                      color: AppColors.primary,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (code != null)
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => _copyCode(code),
                          style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 44)),
                          icon: const Icon(Icons.copy, size: 17),
                          label: const Text('Copy code'),
                        ),
                      ),
                    if (current.isAdmin) ...[
                      if (code != null) const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final newCode =
                                await groups.regenerateInviteCode(current.id);
                            if (!mounted || newCode == null) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text('New code generated: $newCode')),
                            );
                          },
                          style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 44)),
                          icon: const Icon(Icons.refresh, size: 17),
                          label: const Text('New code'),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Done'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openMembersSheet(StudyGroup group) async {
    unawaited(context.read<GroupsProvider>().loadDetails(group.id));
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Consumer2<GroupsProvider, ChatProvider>(
        builder: (_, groups, chat, __) {
          final current = groups.byId(group.id) ?? group;
          final members = groups.members(group.id);
          final memberIds = members.map((m) => m.id).toSet();
          final available = chat.contacts
              .where((c) => !memberIds.contains(c.id))
              .toList(growable: false);

          return SafeArea(
            child: DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.6,
              minChildSize: 0.4,
              maxChildSize: 0.88,
              builder: (_, scrollController) => ListView(
                controller: scrollController,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.surface2,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(groupIconFor(current.icon),
                            color: AppColors.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(current.name,
                                style: const TextStyle(
                                    fontSize: 18, fontWeight: FontWeight.w700)),
                            Text(
                              '${groupCategoryLabel(current.category)} · ${current.memberCount} member${current.memberCount == 1 ? '' : 's'}',
                              style: const TextStyle(
                                  color: AppColors.muted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (current.description.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(current.description,
                        style: const TextStyle(
                            color: AppColors.muted, height: 1.4)),
                  ],
                  if (current.isMember && current.inviteCode != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface2,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.vpn_key_outlined,
                              color: AppColors.primary, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Invite code',
                                    style: TextStyle(
                                        color: AppColors.muted, fontSize: 11)),
                                SelectableText(
                                  current.inviteCode!,
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Copy invite code',
                            onPressed: () => _copyCode(current.inviteCode!),
                            icon: const Icon(Icons.copy, size: 18),
                          ),
                          if (current.isAdmin)
                            IconButton(
                              tooltip: 'Generate new code',
                              onPressed: () async {
                                final newCode = await groups
                                    .regenerateInviteCode(current.id);
                                if (!mounted || newCode == null) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                      content: Text(
                                          'New code generated: $newCode')),
                                );
                              },
                              icon: const Icon(Icons.refresh,
                                  size: 18, color: AppColors.primary),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  if (current.isMember && available.isNotEmpty) ...[
                    OutlinedButton.icon(
                      onPressed: () =>
                          _pickMemberToAdd(ctx, current.id, available),
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('Add classmate'),
                    ),
                    const SizedBox(height: 16),
                  ],
                  const Text('Members',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  if (members.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text('No members yet.',
                          style: TextStyle(color: AppColors.muted)),
                    )
                  else
                    for (final m in members)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: AppColors.surface2,
                          child: Text(
                            m.name.isNotEmpty ? m.name[0].toUpperCase() : '?',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        title: Text(m.name),
                        subtitle: Text(m.studentId,
                            style: const TextStyle(
                                color: AppColors.muted, fontSize: 12)),
                        trailing: m.isAdmin
                            ? Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color:
                                      AppColors.primary.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Text('Admin',
                                    style: TextStyle(
                                        color: AppColors.primary,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700)),
                              )
                            : null,
                      ),
                  const SizedBox(height: 16),
                  if (current.isMember)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.redAccent),
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        await groups.leaveGroup(current.id);
                      },
                      icon: const Icon(Icons.exit_to_app),
                      label: const Text('Leave group'),
                    ),
                  if (current.isAdmin) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                          foregroundColor: Colors.redAccent),
                      onPressed: () async {
                        final confirmed = await showDialog<bool>(
                          context: ctx,
                          builder: (dCtx) => AlertDialog(
                            title: const Text('Delete group?'),
                            content: Text(
                                'Delete "${current.name}" and all its messages?'),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.of(dCtx).pop(false),
                                child: const Text('Cancel'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.of(dCtx).pop(true),
                                child: const Text('Delete',
                                    style: TextStyle(color: Colors.redAccent)),
                              ),
                            ],
                          ),
                        );
                        if (confirmed != true || !ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        final deleted = await groups.deleteGroup(current.id);
                        if (deleted && mounted) {
                          Navigator.of(context).pop();
                        }
                      },
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete group'),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _pickMemberToAdd(
    BuildContext sheetContext,
    int groupId,
    List<dynamic> available,
  ) async {
    await showModalBottomSheet<void>(
      context: sheetContext,
      showDragHandle: true,
      builder: (pickCtx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          children: [
            const Text('Add classmate to group',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            for (final user in available)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: AppColors.surface2,
                  child: Text(user.name.isNotEmpty
                      ? user.name[0].toUpperCase()
                      : '?'),
                ),
                title: Text(user.name),
                subtitle: Text(user.studentId,
                    style: const TextStyle(color: AppColors.muted)),
                trailing: const Icon(Icons.add, color: AppColors.primary),
                onTap: () async {
                  Navigator.of(pickCtx).pop();
                  final ok = await context
                      .read<GroupsProvider>()
                      .addMember(groupId, user.id);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(ok
                          ? 'Added ${user.name}'
                          : 'Could not add ${user.name}'),
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final groups = context.watch<GroupsProvider>();
    final group = groups.byId(widget.groupId) ?? widget.initialGroup;
    final myId = context.read<AuthProvider>().user?.id;

    if (group == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Study group')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final messages = groups.messages(group.id);
    final loading = groups.isLoadingMessages(group.id);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(group.name,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            Text(
              '${group.memberCount} member${group.memberCount == 1 ? '' : 's'} · ${groupCategoryLabel(group.category)}',
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
        ),
        actions: [
          if (group.isMember)
            IconButton(
              tooltip: 'Invite code',
              onPressed: () => _openInviteCodeDialog(group),
              icon: const Icon(Icons.vpn_key_outlined),
            ),
          IconButton(
            tooltip: 'Group info & members',
            onPressed: () => _openMembersSheet(group),
            icon: const Icon(Icons.info_outline),
          ),
        ],
      ),
      body: Column(
        children: [
          if (!group.isMember)
            Expanded(
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 68,
                        height: 68,
                        decoration: BoxDecoration(
                          color: AppColors.surface2,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Icon(groupIconFor(group.icon),
                            size: 34, color: AppColors.primary),
                      ),
                      const SizedBox(height: 16),
                      Text(group.name,
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w800)),
                      if (group.description.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(group.description,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: AppColors.muted, height: 1.45)),
                      ],
                      const SizedBox(height: 20),
                      FilledButton.icon(
                        onPressed: _join,
                        icon: const Icon(Icons.group_add_outlined),
                        label: const Text('Join study group'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else ...[
            if (group.inviteCode != null)
              Container(
                width: double.infinity,
                color: AppColors.surface2,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.vpn_key_outlined,
                        size: 16, color: AppColors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Invite code: ${group.inviteCode}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1.2,
                        ),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _copyCode(group.inviteCode!),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 28),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      icon: const Icon(Icons.copy, size: 14),
                      label: const Text('Copy', style: TextStyle(fontSize: 12)),
                    ),
                    if (group.isAdmin)
                      TextButton.icon(
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final newCode =
                              await groups.regenerateInviteCode(group.id);
                          if (!mounted || newCode == null) return;
                          messenger.showSnackBar(
                            SnackBar(
                                content: Text('New code generated: $newCode')),
                          );
                        },
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 28),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.refresh, size: 14),
                        label: const Text('New', style: TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: loading && messages.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : messages.isEmpty
                      ? const Center(
                          child: Text(
                            'No messages yet. Start the group discussion!',
                            style: TextStyle(color: AppColors.muted),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: messages.length,
                          itemBuilder: (context, index) {
                            final msg = messages[index];
                            final mine = msg.senderId == myId;
                            return Align(
                              alignment: mine
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.of(context).size.width * 0.78,
                                ),
                                decoration: BoxDecoration(
                                  color: mine
                                      ? AppColors.primary
                                      : AppColors.surface2,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (!mine) ...[
                                      Text(
                                        msg.senderName,
                                        style: const TextStyle(
                                          color: AppColors.primary,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                    ],
                                    Text(
                                      msg.content,
                                      style: TextStyle(
                                        color:
                                            mine ? Colors.black : Colors.white,
                                        fontSize: 15,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      msg.timeLabel,
                                      style: TextStyle(
                                        color: mine
                                            ? Colors.black54
                                            : AppColors.muted,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _messageController,
                        decoration: const InputDecoration(
                          hintText: 'Message the group…',
                          prefixIcon: Icon(Icons.forum_outlined),
                        ),
                        onSubmitted: (_) => _send(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: groups.sending ? null : _send,
                      icon: groups.sending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send, color: AppColors.primary),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

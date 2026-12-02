import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/study_group.dart';
import '../state/chat_provider.dart';
import '../state/groups_provider.dart';
import '../theme.dart';
import 'group_detail_screen.dart';

enum _GroupFilter { all, joined, discover }

class GroupsScreen extends StatefulWidget {
  const GroupsScreen({super.key});

  @override
  State<GroupsScreen> createState() => _GroupsScreenState();
}

class _GroupsScreenState extends State<GroupsScreen> {
  final _searchController = TextEditingController();
  String _query = '';
  _GroupFilter _filter = _GroupFilter.all;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) context.read<GroupsProvider>().refresh(silent: true);
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<StudyGroup> _filtered(GroupsProvider provider) {
    final base = switch (_filter) {
      _GroupFilter.all => provider.groups,
      _GroupFilter.joined => provider.myGroups,
      _GroupFilter.discover => provider.discoverGroups,
    };
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return base;
    return base
        .where((g) =>
            g.name.toLowerCase().contains(q) ||
            g.description.toLowerCase().contains(q) ||
            g.category.toLowerCase().contains(q))
        .toList(growable: false);
  }

  void _openGroup(StudyGroup group) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => GroupDetailScreen(
          groupId: group.id,
          initialGroup: group,
        ),
      ),
    );
  }

  Future<void> _openCreateGroupSheet() async {
    final created = await showModalBottomSheet<StudyGroup>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _CreateGroupSheet(),
    );

    if (created != null && mounted) {
      _openGroup(created);
    }
  }

  Future<void> _openJoinByCodeDialog() async {
    final joined = await showDialog<StudyGroup>(
      context: context,
      builder: (_) => const _JoinByCodeDialog(),
    );

    if (joined != null && mounted) {
      _openGroup(joined);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<GroupsProvider>();
    final items = _filtered(provider);

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.black,
        onPressed: _openCreateGroupSheet,
        icon: const Icon(Icons.add),
        label: const Text('New group',
            style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 12, 8),
            child: Row(
              children: [
                const Expanded(
                  child: Text('Study groups',
                      style:
                          TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                ),
                OutlinedButton.icon(
                  onPressed: _openJoinByCodeDialog,
                  icon: const Icon(Icons.vpn_key_outlined, size: 16),
                  label: const Text('Join code'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh groups',
                  onPressed: () => provider.refresh(),
                  icon: const Icon(Icons.refresh, color: AppColors.primary),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              controller: _searchController,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Search groups…',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _query = '');
                        },
                        icon: const Icon(Icons.close),
                      ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                ChoiceChip(
                  label: Text('All (${provider.groups.length})'),
                  selected: _filter == _GroupFilter.all,
                  onSelected: (_) => setState(() => _filter = _GroupFilter.all),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text('My groups (${provider.myGroups.length})'),
                  selected: _filter == _GroupFilter.joined,
                  onSelected: (_) =>
                      setState(() => _filter = _GroupFilter.joined),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text('Discover (${provider.discoverGroups.length})'),
                  selected: _filter == _GroupFilter.discover,
                  onSelected: (_) =>
                      setState(() => _filter = _GroupFilter.discover),
                ),
              ],
            ),
          ),
          if (provider.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Text(
                provider.error!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 12),
              ),
            ),
          const SizedBox(height: 10),
          Expanded(
            child: RefreshIndicator(
              onRefresh: provider.refresh,
              child: provider.loading && provider.groups.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                      ? ListView(
                          padding: const EdgeInsets.all(28),
                          children: [
                            const SizedBox(height: 40),
                            const Icon(Icons.groups_outlined,
                                size: 48, color: AppColors.muted),
                            const SizedBox(height: 12),
                            Text(
                              _query.trim().isNotEmpty
                                  ? 'No groups match “${_query.trim()}”.'
                                  : 'No groups here yet. Tap "New group" to create one!',
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: AppColors.muted),
                            ),
                          ],
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(20, 4, 20, 90),
                          itemCount: items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, index) {
                            final group = items[index];
                            return _GroupCard(
                              group: group,
                              onTap: () => _openGroup(group),
                              onJoin: () => provider.joinGroup(group.id),
                            );
                          },
                        ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  final StudyGroup group;
  final VoidCallback onTap;
  final VoidCallback onJoin;

  const _GroupCard({
    required this.group,
    required this.onTap,
    required this.onJoin,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(groupIconFor(group.icon), color: AppColors.primary),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (group.isPrivate) ...[
                          const Icon(Icons.lock_outline,
                              size: 15, color: AppColors.accent),
                          const SizedBox(width: 5),
                        ],
                        Expanded(
                          child: Text(
                            group.name,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.surface2,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            groupCategoryLabel(group.category),
                            style: const TextStyle(
                                color: AppColors.muted, fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      group.lastMessage ??
                          (group.description.isNotEmpty
                              ? group.description
                              : 'Tap to open group discussion'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.people_outline,
                            size: 15, color: AppColors.muted),
                        const SizedBox(width: 4),
                        Text(
                          '${group.memberCount} member${group.memberCount == 1 ? '' : 's'}',
                          style: const TextStyle(
                              color: AppColors.muted, fontSize: 12),
                        ),
                        const Spacer(),
                        if (!group.isMember)
                          TextButton(
                            onPressed: onJoin,
                            style: TextButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              minimumSize: const Size(0, 30),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            child: const Text('Join'),
                          )
                        else
                          const Row(
                            children: [
                              Text('Open',
                                  style: TextStyle(
                                      color: AppColors.primary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600)),
                              Icon(Icons.chevron_right,
                                  size: 16, color: AppColors.primary),
                            ],
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CreateGroupSheet extends StatefulWidget {
  const _CreateGroupSheet();

  @override
  State<_CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends State<_CreateGroupSheet> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  String _category = 'study';
  String _icon = 'groups';
  bool _isPrivate = false;
  final Set<int> _selectedMemberIds = {};

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final groups = context.read<GroupsProvider>();
    final result = await groups.createGroup(
      name: _nameCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      category: _category,
      icon: _icon,
      isPrivate: _isPrivate,
      memberIds: _selectedMemberIds.toList(),
    );
    if (!mounted) return;
    if (result != null) {
      Navigator.of(context).pop(result);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(groups.error ?? 'Could not create group')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final creating = context.watch<GroupsProvider>().creating;
    final contacts = context.read<ChatProvider>().contacts;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Create study group',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _nameCtrl,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Group name (e.g. TI2 Algorithms)',
                    prefixIcon: Icon(Icons.groups_outlined),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().length < 2) {
                      return 'Enter at least 2 characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    hintText: 'Description (optional)',
                    prefixIcon: Icon(Icons.notes_outlined),
                  ),
                ),
                const SizedBox(height: 14),
                const Text('Category',
                    style:
                        TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final cat in const [
                      ('study', 'Study'),
                      ('club', 'Club'),
                      ('department', 'Department'),
                      ('project', 'Project'),
                    ])
                      ChoiceChip(
                        label: Text(cat.$2),
                        selected: _category == cat.$1,
                        onSelected: (_) => setState(() => _category = cat.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('Icon',
                    style:
                        TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final item in const [
                      ('groups', Icons.groups_outlined),
                      ('code', Icons.code),
                      ('router', Icons.router_outlined),
                      ('storage', Icons.storage_outlined),
                      ('translate', Icons.translate),
                      ('school', Icons.school_outlined),
                      ('science', Icons.science_outlined),
                    ])
                      ChoiceChip(
                        label: Icon(item.$2, size: 18),
                        selected: _icon == item.$1,
                        onSelected: (_) => setState(() => _icon = item.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Private (invite code only)',
                      style:
                          TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  subtitle: const Text(
                    'Hidden from Discover — friends join with the generated code.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                  value: _isPrivate,
                  onChanged: (v) => setState(() => _isPrivate = v),
                ),
                if (contacts.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text('Invite classmates (optional)',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final user in contacts.take(12))
                        FilterChip(
                          label: Text(user.name),
                          selected: _selectedMemberIds.contains(user.id),
                          onSelected: (selected) {
                            setState(() {
                              if (selected) {
                                _selectedMemberIds.add(user.id);
                              } else {
                                _selectedMemberIds.remove(user.id);
                              }
                            });
                          },
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: creating ? null : _submit,
                  icon: creating
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add),
                  label: Text(creating ? 'Creating…' : 'Create group'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _JoinByCodeDialog extends StatefulWidget {
  const _JoinByCodeDialog();

  @override
  State<_JoinByCodeDialog> createState() => _JoinByCodeDialogState();
}

class _JoinByCodeDialogState extends State<_JoinByCodeDialog> {
  final _codeCtrl = TextEditingController();
  bool _joining = false;
  String? _error;

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    if (code.length < 4) {
      setState(() => _error = 'Enter a valid group invite code');
      return;
    }
    setState(() {
      _joining = true;
      _error = null;
    });
    final groups = context.read<GroupsProvider>();
    final joined = await groups.joinByCode(code);
    if (!mounted) return;
    if (joined != null) {
      Navigator.of(context).pop(joined);
    } else {
      setState(() {
        _joining = false;
        _error = groups.error ?? 'Could not join group with that code';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.surface,
      title: const Text('Join group with code'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Enter the invite code shared by your classmate to join their group.',
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _codeCtrl,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              letterSpacing: 3,
              fontSize: 18,
            ),
            decoration: const InputDecoration(
              hintText: 'e.g. K7M9P2',
              prefixIcon: Icon(Icons.vpn_key_outlined),
            ),
            onSubmitted: (_) => _joining ? null : _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(
              _error!,
              style: const TextStyle(color: Colors.redAccent, fontSize: 12),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _joining ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _joining ? null : _submit,
          style: FilledButton.styleFrom(minimumSize: const Size(96, 42)),
          child: _joining
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Join'),
        ),
      ],
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/user.dart';
import '../services/api_client.dart';
import '../services/wifi/wifi_info.dart';
import '../state/auth_provider.dart';
import '../state/groups_provider.dart';
import '../state/notifications_provider.dart';
import '../theme.dart';
import 'chat_screen.dart';
import 'group_detail_screen.dart';
import 'iset_info_screen.dart';
import 'notifications_screen.dart';
import 'wifi_dashboard_screen.dart';

class HomeScreen extends StatefulWidget {
  final bool isGuest;
  const HomeScreen({super.key, required this.isGuest});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _infoTopics = <_InfoTopic>[
    _InfoTopic(
      'About ISET Zaghouan',
      'History, status and quick facts about the institute',
      Icons.info_outline,
      'about',
      'iset zaghouan 2002 dget public higher education institute history',
    ),
    _InfoTopic(
      'Departments & streams',
      'TI, SEG and GPR: specialisations offered at ISET Zaghouan',
      Icons.account_tree_outlined,
      'departments',
      'ti dsi rsi networks software cybersecurity seg finance accounting business gpr chimie agroalimentaire process environmental',
    ),
    _InfoTopic(
      'Campus & student life',
      'Library, clubs, housing and transport',
      Icons.groups_outlined,
      'campus',
      'library clubs housing residence mgrane bus transport tunis nabeul sousse',
    ),
    _InfoTopic(
      'Contact ISET Zaghouan',
      'Address, phone, email and official website',
      Icons.contact_phone_outlined,
      'contact',
      'address mgrane 1121 phone 72 660 700 fax email contact@isetzg.rnu.tn maps',
    ),
    _InfoTopic(
      'Student guides & links',
      'Registration, housing, scholarships, transport and internships',
      Icons.menu_book_outlined,
      'resources',
      'guideisetzg isetzg.rnu.tn inscription registration bourse scholarships stages internships faq online',
    ),
  ];

  static const _events = <_CampusEvent>[
    _CampusEvent('14', 'Nov', 'Robotics club meeting', 'Room B12',
        'The robotics club meets to prepare the next national competition. New members are welcome.'),
    _CampusEvent('18', 'Nov', 'Career day', 'Main hall',
        'Companies and alumni present internships, apprenticeships and graduate opportunities.'),
    _CampusEvent('22', 'Nov', 'Programming contest', 'Computer lab 2',
        'A friendly algorithms contest open to all students. Bring your laptop and student card.'),
  ];

  final WifiInfoService _wifiService = WifiInfoService();
  final TextEditingController _searchController = TextEditingController();

  List<AppUser> _students = const [];
  List<AppUser> _remoteHits = const [];
  bool _loading = true;
  String? _error;
  String _query = '';
  WifiInfo? _wifi;
  Timer? _wifiTimer;
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _loadStudents();
    _refreshWifi();
    _wifiTimer =
        Timer.periodic(const Duration(seconds: 15), (_) => _refreshWifi());
  }

  @override
  void dispose() {
    _wifiTimer?.cancel();
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() => _query = value);
    _searchDebounce?.cancel();
    final q = value.trim();
    if (q.isEmpty || widget.isGuest) {
      if (_remoteHits.isNotEmpty) setState(() => _remoteHits = const []);
      return;
    }
    final token = context.read<AuthProvider>().token;
    if (token == null) return;
    _searchDebounce = Timer(const Duration(milliseconds: 280), () async {
      try {
        final users = await context.read<ApiClient>().searchUsers(token, q);
        if (mounted && _query.trim() == q) {
          setState(() => _remoteHits = users);
        }
      } catch (_) {
        // Offline/error: keep local cached results.
      }
    });
  }

  Future<void> _refreshWifi() async {
    try {
      final info = await _wifiService.read();
      if (mounted) setState(() => _wifi = info);
    } catch (_) {
      // The Wi-Fi card stays on its generic label; the dashboard shows details.
    }
  }

  Future<void> _loadStudents() async {
    if (widget.isGuest) {
      setState(() => _loading = false);
      return;
    }
    final token = context.read<AuthProvider>().token;
    if (token == null) {
      setState(() {
        _loading = false;
        _error = 'Session expired. Please sign in again.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final users = await context.read<ApiClient>().fetchUsers(token);
      if (mounted) {
        setState(() {
          _students = users;
          _loading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    }
  }

  void _push(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  void _openInfo([String? section]) {
    _push(IsetInfoScreen(initialSection: section));
  }

  void _openWifi() {
    _push(const WifiDashboardScreen());
  }

  void _openNotifications() {
    if (widget.isGuest) {
      _locked('Notifications');
      return;
    }
    _push(const NotificationsScreen());
  }

  void _locked(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Sign in to use $feature.')),
    );
  }

  void _openEvent(_CampusEvent event) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 52,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.surface2,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      children: [
                        Text(event.day,
                            style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppColors.accent)),
                        Text(event.month,
                            style: const TextStyle(
                                fontSize: 12, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(event.title,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.w700)),
                        Text(event.place,
                            style: const TextStyle(color: AppColors.muted)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(event.description, style: const TextStyle(height: 1.5)),
              const SizedBox(height: 10),
              const Text(
                'This event is shown by the app as campus information. '
                'Check the official channels for changes.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<_SearchHit> _searchHits(NotificationsProvider notifications) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final hits = <_SearchHit>[];

    void add(_SearchHit hit) {
      if (hit.title.toLowerCase().contains(q) ||
          hit.subtitle.toLowerCase().contains(q) ||
          hit.keywords.contains(q)) {
        hits.add(hit);
      }
    }

    add(_SearchHit(
      'Campus Wi-Fi',
      'Speed test, IP, SSID, signal and link speed',
      Icons.wifi,
      _openWifi,
      keywords: 'wifi network download upload ping latency gateway bssid subnet',
    ));
    add(_SearchHit(
      'ISET info',
      'Offline guide to ISET Zaghouan',
      Icons.info_outline,
      () => _openInfo('about'),
      keywords: 'zaghouan guide departments campus contact online links',
    ));
    add(_SearchHit(
      'Notifications',
      'Messages and campus announcements',
      Icons.notifications_none,
      _openNotifications,
      keywords: 'alerts inbox unread',
    ));
    add(_SearchHit(
      'All students',
      'Student directory and classmate search',
      Icons.people_outline,
      () {
        FocusScope.of(context).unfocus();
        _searchController.clear();
        setState(() {
          _query = '';
          _remoteHits = const [];
        });
      },
      keywords: 'directory classmates users',
    ));

    for (final topic in _infoTopics) {
      add(_SearchHit(
        topic.title,
        topic.subtitle,
        topic.icon,
        () => _openInfo(topic.section),
        keywords: topic.keywords,
      ));
    }

    for (final event in _events) {
      add(_SearchHit(
        event.title,
        '${event.place} · ${event.day} ${event.month}',
        Icons.event_outlined,
        () => _openEvent(event),
        keywords: event.description.toLowerCase(),
      ));
    }

    for (final notif in notifications.items) {
      add(_SearchHit(
        notif.title,
        notif.body,
        Icons.notifications_active_outlined,
        _openNotifications,
        keywords: notif.type.toLowerCase(),
      ));
    }

    GroupsProvider? groupsProvider;
    try {
      groupsProvider = context.read<GroupsProvider>();
    } catch (_) {}
    if (groupsProvider != null) {
      for (final group in groupsProvider.groups) {
        add(_SearchHit(
          group.name,
          'Study group · ${group.memberCount} member${group.memberCount == 1 ? '' : 's'}',
          groupIconFor(group.icon),
          () => _push(
              GroupDetailScreen(groupId: group.id, initialGroup: group)),
          keywords: '${group.description} ${group.category} group'.toLowerCase(),
        ));
      }
    }

    final seenIds = <int>{};
    for (final student in [..._students, ..._remoteHits]) {
      if (!seenIds.add(student.id)) continue;
      add(_SearchHit(
        student.name,
        'Student ID ${student.studentId}',
        Icons.person_outline,
        () {
          _searchController.clear();
          setState(() {
            _query = '';
            _remoteHits = const [];
          });
          _push(ChatScreen(peer: student));
        },
        keywords: '${student.name} ${student.studentId}'.toLowerCase(),
      ));
    }

    return hits.take(30).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final notifications = context.watch<NotificationsProvider>();
    final hits = _searchHits(notifications);
    final unread = notifications.unread;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _header(unread),
        const SizedBox(height: 20),
        TextField(
          controller: _searchController,
          onChanged: _onSearchChanged,
          onSubmitted: (value) {
            _onSearchChanged(value);
            if (hits.length == 1) hits.first.onTap();
          },
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Search guides, events, students…',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      _searchController.clear();
                      setState(() {
                        _query = '';
                        _remoteHits = const [];
                      });
                    },
                    icon: const Icon(Icons.close),
                  ),
          ),
        ),
        const SizedBox(height: 16),
        if (_query.trim().isNotEmpty)
          _searchResults(hits)
        else ...[
          _wifiCard(),
          const SizedBox(height: 14),
          _isetInfoCard(),
          const SizedBox(height: 20),
          _studentsSection(),
          const SizedBox(height: 20),
          _shortcuts(),
          const SizedBox(height: 18),
          _announcementCard(),
          const SizedBox(height: 24),
          const Text('Upcoming events',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          ..._events.map(
            (event) => _EventTile(event: event, onTap: () => _openEvent(event)),
          ),
        ],
      ],
    );
  }

  Widget _header(int unread) {
    return Row(
      children: [
        const AppLogo(size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  widget.isGuest
                      ? 'Welcome'
                      : "Hello, ${context.watch<AuthProvider>().user?.name ?? 'Student'}",
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w700)),
              Text(widget.isGuest ? 'Public mode' : 'Student mode',
                  style: const TextStyle(color: AppColors.muted)),
            ],
          ),
        ),
        Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              tooltip: 'Notifications',
              onPressed: _openNotifications,
              icon: const Icon(Icons.notifications_none),
            ),
            if (unread > 0)
              Positioned(
                right: 4,
                top: 2,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  constraints: const BoxConstraints(minWidth: 17),
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    unread > 99 ? '99+' : '$unread',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.black,
                        fontSize: 10,
                        fontWeight: FontWeight.w800),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _searchResults(List<_SearchHit> hits) {
    if (hits.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: [
            const Icon(Icons.search_off, size: 36, color: AppColors.muted),
            const SizedBox(height: 10),
            Text('No results for “${_query.trim()}”',
                style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            const Text(
              'Try a student name, a department, Wi-Fi, events or a guide topic.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${hits.length} result${hits.length == 1 ? '' : 's'}',
            style: const TextStyle(color: AppColors.muted, fontSize: 13)),
        const SizedBox(height: 8),
        ...hits.map(
          (hit) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Material(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(hit.icon, size: 20, color: AppColors.primary),
                ),
                title: Text(hit.title,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(hit.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(color: AppColors.muted, fontSize: 12)),
                trailing:
                    const Icon(Icons.chevron_right, color: AppColors.muted),
                onTap: hit.onTap,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _wifiCard() {
    final info = _wifi;
    final ssid = info?.ssid;
    final ip = info?.ip;
    final desktopWebNote = ssid == null
        ? (info?.browserLimited == true
            ? 'Browser session — open for speed test and network estimate'
            : 'Tap to check speed, IP, SSID and signal')
        : '$ip${ip == null ? '' : ' · '}${info?.linkSpeedMbps == null ? '' : '${info!.linkSpeedMbps} Mbps link'}';

    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: _openWifi,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: AppColors.surface2,
                child: Icon(
                  ssid != null ? Icons.wifi : Icons.wifi_find,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Campus Wi-Fi',
                        style: TextStyle(fontWeight: FontWeight.w600)),
                    Text(
                      ssid ?? desktopWebNote,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          const TextStyle(color: AppColors.muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Text('Details',
                  style: TextStyle(
                      color: AppColors.primary, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _isetInfoCard() {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openInfo('about'),
        child: SizedBox(
          height: 150,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                'assets/iset/banner.webp',
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    const ColoredBox(color: AppColors.surface2),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      AppColors.bg.withValues(alpha: 0.92),
                      AppColors.bg.withValues(alpha: 0.35),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Text('ISET info',
                              style: TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w800)),
                          SizedBox(height: 6),
                          Text(
                            'Offline guide: history, departments, campus life and contact.',
                            style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 13,
                                height: 1.35),
                          ),
                          SizedBox(height: 10),
                          Row(
                            children: [
                              Text('Explore the institute',
                                  style: TextStyle(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13)),
                              SizedBox(width: 4),
                              Icon(Icons.arrow_forward,
                                  size: 15, color: AppColors.primary),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 58,
                      height: 58,
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Image.asset(
                        'assets/iset/official_logo.webp',
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.school, color: Colors.black),
                      ),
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

  Widget _studentsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Students',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            if (!widget.isGuest)
              IconButton(
                onPressed: _loadStudents,
                icon: const Icon(Icons.refresh, color: AppColors.primary),
                tooltip: 'Refresh',
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (widget.isGuest)
          const Text('Sign in to discover other students.',
              style: TextStyle(color: AppColors.muted))
        else if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          Text(_error!,
              style: const TextStyle(color: Colors.redAccent, fontSize: 13))
        else if (_students.isEmpty)
          const Text('No other students registered yet.',
              style: TextStyle(color: AppColors.muted))
        else
          ..._students.map(
            (s) => Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: AppColors.surface2,
                    child: Text(
                        s.name.isNotEmpty ? s.name[0].toUpperCase() : '?',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(s.name,
                            style:
                                const TextStyle(fontWeight: FontWeight.w600)),
                        Text(s.studentId,
                            style: const TextStyle(
                                color: AppColors.muted, fontSize: 13)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chat_bubble_outline,
                        size: 18, color: AppColors.muted),
                    tooltip: 'Message',
                    onPressed: () => _push(ChatScreen(peer: s)),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _shortcuts() {
    final shortcuts = <_Shortcut>[
      _Shortcut(Icons.info_outline, 'ISET info', () => _openInfo('about')),
      _Shortcut(Icons.campaign_outlined, 'Announce.',
          widget.isGuest ? () => _locked('announcements') : _openNotifications),
      _Shortcut(
          Icons.event_outlined, 'Events', () => _openEvent(_events.first)),
      _Shortcut(
          Icons.menu_book_outlined, 'Guides', () => _openInfo('resources')),
      _Shortcut(
          Icons.contacts_outlined, 'Contacts', () => _openInfo('contact')),
      _Shortcut(Icons.sports_esports_outlined, 'Games', () => _soon('Games')),
      _Shortcut(Icons.smart_toy_outlined, 'AI help', () => _soon('AI help')),
    ];

    return SizedBox(
      height: 92,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: shortcuts.length,
        separatorBuilder: (_, __) => const SizedBox(width: 14),
        itemBuilder: (_, i) {
          final shortcut = shortcuts[i];
          return InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: shortcut.onTap,
            child: Column(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Icon(shortcut.icon, color: AppColors.primary),
                ),
                const SizedBox(height: 6),
                Text(shortcut.label,
                    style:
                        const TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
            ),
          );
        },
      ),
    );
  }

  void _soon(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$feature is coming soon.')),
    );
  }

  Widget _announcementCard() {
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => _openInfo('resources'),
        child: const Padding(
          padding: EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Campus announcement',
                  style: TextStyle(
                      color: Colors.black54, fontWeight: FontWeight.w600)),
              SizedBox(height: 6),
              Text('ISET Zaghouan student guide is now in the app',
                  style: TextStyle(
                      color: Colors.black,
                      fontSize: 20,
                      fontWeight: FontWeight.w800)),
              SizedBox(height: 6),
              Text(
                  'Registration, housing, transport, scholarships and internships.',
                  style: TextStyle(color: Colors.black87)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SearchHit {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final String keywords;

  const _SearchHit(
    this.title,
    this.subtitle,
    this.icon,
    this.onTap, {
    this.keywords = '',
  });
}

class _InfoTopic {
  final String title;
  final String subtitle;
  final IconData icon;
  final String section;
  final String keywords;

  const _InfoTopic(
    this.title,
    this.subtitle,
    this.icon,
    this.section,
    this.keywords,
  );
}

class _Shortcut {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _Shortcut(this.icon, this.label, this.onTap);
}

class _CampusEvent {
  final String day;
  final String month;
  final String title;
  final String place;
  final String description;

  const _CampusEvent(
      this.day, this.month, this.title, this.place, this.description);
}

class _EventTile extends StatelessWidget {
  final _CampusEvent event;
  final VoidCallback onTap;

  const _EventTile({required this.event, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 52,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text(event.day,
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.accent)),
                    Text(event.month,
                        style: const TextStyle(
                            fontSize: 12, color: AppColors.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(event.title,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text(event.place,
                        style: const TextStyle(
                            color: AppColors.muted, fontSize: 13)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

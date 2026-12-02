import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';

class IsetInfoScreen extends StatefulWidget {
  /// One of: about, departments, campus, contact, resources.
  final String? initialSection;

  const IsetInfoScreen({super.key, this.initialSection});

  @override
  State<IsetInfoScreen> createState() => _IsetInfoScreenState();
}

class _IsetInfoScreenState extends State<IsetInfoScreen> {
  final Map<String, GlobalKey> _keys = {
    'about': GlobalKey(),
    'departments': GlobalKey(),
    'campus': GlobalKey(),
    'contact': GlobalKey(),
    'resources': GlobalKey(),
  };

  @override
  void initState() {
    super.initState();
    final section = widget.initialSection;
    if (section == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _keys[section]?.currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        alignment: 0.05,
      );
    });
  }

  Future<void> _open(String url) async {
    final uri = Uri.parse(url);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open $url')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ISET Zaghouan')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 28),
        children: [
          _hero(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 18),
                const Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _FactChip(
                        icon: Icons.calendar_month, label: 'Founded 2002'),
                    _FactChip(
                        icon: Icons.account_balance,
                        label: 'Public institution'),
                    _FactChip(icon: Icons.school, label: '3 departments'),
                    _FactChip(
                        icon: Icons.workspace_premium, label: '20+ years'),
                  ],
                ),
                const SizedBox(height: 24),
                _section(
                  'about',
                  title: 'About the institute',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'The Institut Supérieur des Études Technologiques de Zaghouan '
                        '(ISET Zaghouan) is a public higher-education institution founded in 2002. '
                        'It is part of the Ministère de l\'Enseignement Supérieur et de la Recherche '
                        'Scientifique and operates under the Direction Générale des Études '
                        'Technologiques (DGET).',
                        style: TextStyle(height: 1.55),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'For more than 20 years the institute has offered applied, career-oriented '
                        'training that combines academic study with practical work, internships and '
                        'close links to the labour market. Studies start with a common first year in '
                        'most departments, followed by a specialisation.',
                        style: TextStyle(height: 1.55),
                      ),
                      const SizedBox(height: 16),
                      _imageCard(
                        asset: 'assets/iset/banner.webp',
                        caption: 'ISET Zaghouan campus',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                _section(
                  'departments',
                  title: 'Departments & streams',
                  child: Column(
                    children: const [
                      _DepartmentCard(
                        code: 'TI',
                        name: 'Information & Communication Technologies',
                        streams: 'DSI — Information Systems Development\n'
                            'RSI — Networks & Information Systems',
                        description:
                            'Programming, software engineering, networks and cybersecurity. '
                            'One of the most in-demand departments at the institute.',
                        color: Color(0xFF3DDC97),
                      ),
                      SizedBox(height: 10),
                      _DepartmentCard(
                        code: 'SEG',
                        name: 'Economic Sciences & Management',
                        streams: 'Accounting & Finance\n'
                            'Business Administration (quality control / industrial management)',
                        description:
                            'Finance, accounting and business management, preparing students '
                            'for roles in companies, factories and quality control.',
                        color: Color(0xFFFFB84D),
                      ),
                      SizedBox(height: 10),
                      _DepartmentCard(
                        code: 'GPR',
                        name: 'Process & Environmental Engineering',
                        streams: 'Chemical methods (Chimie)\n'
                            'Food methods (Agroalimentaire)',
                        description:
                            'Trains senior technicians in control and laboratory analysis of '
                            'chemical and food products.',
                        color: Color(0xFF6EB7FF),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                _section(
                  'campus',
                  title: 'Campus & student life',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _imageCard(
                        asset: 'assets/iset/campus_sunset.webp',
                        caption: 'Sunset over the ISET Zaghouan campus',
                      ),
                      const SizedBox(height: 12),
                      const _Bullet(
                        icon: Icons.menu_book_outlined,
                        title: 'Library',
                        text:
                            'References, past exams and study space for students.',
                      ),
                      const _Bullet(
                        icon: Icons.groups_outlined,
                        title: 'Clubs',
                        text:
                            'Scientific, cultural and sports clubs organise activities all year.',
                      ),
                      const _Bullet(
                        icon: Icons.apartment_outlined,
                        title: 'Student housing',
                        text:
                            'University residence in M\'Grane, a short distance from the institute.',
                      ),
                      const _Bullet(
                        icon: Icons.directions_bus_outlined,
                        title: 'Transport',
                        text:
                            'Buses connect Zaghouan with Tunis, Nabeul and Sousse.',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                _section(
                  'contact',
                  title: 'Contact & location',
                  child: Column(
                    children: [
                      _ContactTile(
                        icon: Icons.location_on_outlined,
                        label: 'Address',
                        value: 'M\'Grane, 1121 Zaghouan, Tunisia',
                        onTap: () => _open(
                          'https://www.google.com/maps/search/?api=1&query=ISET+Zaghouan',
                        ),
                      ),
                      _ContactTile(
                        icon: Icons.phone_outlined,
                        label: 'Phone',
                        value: '+216 72 660 700',
                        onTap: () => _open('tel:+21672660700'),
                      ),
                      _ContactTile(
                        icon: Icons.print_outlined,
                        label: 'Fax',
                        value: '+216 72 660 400',
                        onTap: () => _open('tel:+21672660400'),
                      ),
                      _ContactTile(
                        icon: Icons.mail_outline,
                        label: 'Email',
                        value: 'contact@isetzg.rnu.tn',
                        onTap: () => _open('mailto:contact@isetzg.rnu.tn'),
                      ),
                      _ContactTile(
                        icon: Icons.language_outlined,
                        label: 'Official website',
                        value: 'isetzg.rnu.tn',
                        onTap: () => _open('https://isetzg.rnu.tn/'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                _section(
                  'resources',
                  title: 'Online resources',
                  child: Column(
                    children: [
                      _LinkTile(
                        icon: Icons.language,
                        title: 'Official ISET Zaghouan website',
                        subtitle:
                            'News, administration and official information',
                        onTap: () => _open('https://isetzg.rnu.tn/'),
                      ),
                      _LinkTile(
                        icon: Icons.menu_book,
                        imageAsset: 'assets/iset/logo.webp',
                        title: 'ISET Zaghouan student guide',
                        subtitle:
                            'Independent guide: registration, housing, transport, internships',
                        onTap: () => _open('https://guideisetzg.tn/'),
                      ),
                      _LinkTile(
                        icon: Icons.app_registration,
                        title: 'Registration guide',
                        subtitle: 'Steps, documents and deadlines',
                        onTap: () =>
                            _open('https://guideisetzg.tn/inscription'),
                      ),
                      _LinkTile(
                        icon: Icons.apartment,
                        title: 'Housing guide',
                        subtitle: 'University residence and practical advice',
                        onTap: () => _open('https://guideisetzg.tn/housing'),
                      ),
                      _LinkTile(
                        icon: Icons.savings_outlined,
                        title: 'Scholarships',
                        subtitle: 'Documents, amounts and deadlines',
                        onTap: () => _open('https://guideisetzg.tn/bourse'),
                      ),
                      _LinkTile(
                        icon: Icons.directions_bus,
                        title: 'Transport & timetables',
                        subtitle:
                            'Buses between Zaghouan, Tunis, Nabeul and Sousse',
                        onTap: () => _open('https://guideisetzg.tn/transport'),
                      ),
                      _LinkTile(
                        icon: Icons.work_outline,
                        title: 'Internships (stages)',
                        subtitle: 'Procedures, documents and tips',
                        onTap: () => _open('https://guideisetzg.tn/stages'),
                      ),
                      _LinkTile(
                        icon: Icons.help_outline,
                        title: 'Frequently asked questions',
                        subtitle:
                            'Answers about registration, housing, exams and more',
                        onTap: () => _open('https://guideisetzg.tn/faq'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),
                const Text(
                  'This information is provided by the ISET Community app for convenience. '
                  'Opening times, deadlines and procedures can change: always confirm critical '
                  'information with the official ISET Zaghouan administration.',
                  style: TextStyle(
                      color: AppColors.muted, fontSize: 12, height: 1.45),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Sources: isetzg.rnu.tn and guideisetzg.tn (independent student guide).',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _hero() {
    return SizedBox(
      height: 230,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/iset/og-image.jpg',
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(
              color: AppColors.surface2,
              child:
                  const Icon(Icons.school, size: 64, color: AppColors.primary),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  AppColors.bg.withValues(alpha: 0.55),
                  AppColors.bg,
                ],
              ),
            ),
          ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 18,
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Image.asset(
                    'assets/iset/official_logo.webp',
                    fit: BoxFit.contain,
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.school, color: Colors.black),
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'ISET Zaghouan',
                        style: TextStyle(
                            fontSize: 22, fontWeight: FontWeight.w800),
                      ),
                      Text(
                        'Institut Supérieur des Études Technologiques',
                        style: TextStyle(color: AppColors.muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _section(String key, {required String title, required Widget child}) {
    return KeyedSubtree(
      key: _keys[key],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style:
                  const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _imageCard({required String asset, required String caption}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Image.asset(
            asset,
            width: double.infinity,
            height: 170,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => Container(
              height: 170,
              color: AppColors.surface2,
              child: const Icon(Icons.image_not_supported_outlined,
                  color: AppColors.muted),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(caption,
            style: const TextStyle(color: AppColors.muted, fontSize: 12)),
      ],
    );
  }
}

class _FactChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _FactChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.primary),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}

class _DepartmentCard extends StatelessWidget {
  final String code;
  final String name;
  final String streams;
  final String description;
  final Color color;

  const _DepartmentCard({
    required this.code,
    required this.name,
    required this.streams,
    required this.description,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(code,
                style: TextStyle(
                    color: color, fontWeight: FontWeight.w800, fontSize: 15)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Text(streams,
                    style: const TextStyle(
                        color: AppColors.muted, fontSize: 12.5)),
                const SizedBox(height: 6),
                Text(description,
                    style: const TextStyle(fontSize: 13, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _Bullet({required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: Theme.of(context).textTheme.bodyMedium,
                children: [
                  TextSpan(
                    text: '$title — ',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: text),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  const _ContactTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: AppColors.primary),
      title: Text(label,
          style: const TextStyle(fontSize: 13, color: AppColors.muted)),
      subtitle: Text(value,
          style: const TextStyle(fontSize: 15, color: Colors.white)),
      trailing: const Icon(Icons.open_in_new, size: 16, color: AppColors.muted),
      onTap: onTap,
    );
  }
}

class _LinkTile extends StatelessWidget {
  final IconData icon;
  final String? imageAsset;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _LinkTile({
    required this.icon,
    this.imageAsset,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Container(
            width: 40,
            height: 40,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(12),
            ),
            child: imageAsset != null
                ? Image.asset(
                    imageAsset!,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) =>
                        Icon(icon, size: 20, color: AppColors.primary),
                  )
                : Icon(icon, size: 20, color: AppColors.primary),
          ),
          title:
              Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(subtitle,
              style: const TextStyle(color: AppColors.muted, fontSize: 12)),
          trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
          onTap: onTap,
        ),
      ),
    );
  }
}

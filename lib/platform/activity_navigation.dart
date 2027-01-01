import 'dart:convert';
import 'package:flutter/material.dart';

class ActivityNavigation<T> extends StatelessWidget {
  const ActivityNavigation({
    super.key,
    required this.current,
    required this.primary,
    required this.secondary,
    required this.label,
    required this.icon,
    required this.onSelect,
  });

  final T current;
  final List<T> primary, secondary;
  final String Function(T) label;
  final IconData Function(T) icon;
  final ValueChanged<T> onSelect;

  @override
  Widget build(BuildContext context) {
    final index = primary.indexOf(current);
    return NavigationBar(
      height: 64,
      backgroundColor: Theme.of(context).colorScheme.surface,
      selectedIndex: index < 0 ? primary.length : index,
      destinations: [
        for (final page in primary)
          NavigationDestination(icon: Icon(icon(page)), label: label(page)),
        if (secondary.isNotEmpty)
          const NavigationDestination(
            icon: Icon(Icons.more_horiz),
            label: 'المزيد',
          ),
      ],
      onDestinationSelected: (index) async {
        if (index < primary.length) {
          onSelect(primary[index]);
          return;
        }
        final select = await showModalBottomSheet<T>(
          context: context,
          useSafeArea: true,
          showDragHandle: true,
          builder: (context) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final page in secondary)
                  ListTile(
                    leading: Icon(icon(page)),
                    title: Text(label(page)),
                    selected: page == current,
                    onTap: () => Navigator.of(context).pop(page),
                  ),
              ],
            ),
          ),
        );
        if (context.mounted && select != null) onSelect(select);
      },
    );
  }
}

class ActivityMobileHeader extends StatelessWidget {
  const ActivityMobileHeader({
    super.key,
    required this.name,
    required this.role,
    this.userName = "",
    this.avatarUrl,
    this.onProfile,
    required this.brand,
    required this.icon,
    required this.night,
    required this.onTheme,
    required this.onChooseStore,
    required this.onLogout,
  });

  final String name, role, userName;
  final String? avatarUrl;
  final VoidCallback? onProfile;
  final Color brand;
  final IconData icon;
  final bool night;
  final VoidCallback onTheme, onChooseStore, onLogout;

  Widget _avatar() => CircleAvatar(
      backgroundColor: Colors.white24,
      child: avatarUrl != null && avatarUrl!.isNotEmpty
          ? ClipOval(
              child: Image.memory(base64Decode(avatarUrl!),
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.person_outline)))
          : const Icon(Icons.person_outline, color: Colors.white));

  Future<void> _account(BuildContext context) async {
    final action = await showModalBottomSheet<int>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        builder: (sheet) => Directionality(
            textDirection: TextDirection.rtl,
            child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  _avatar(),
                  const SizedBox(height: 8),
                  Text(userName,
                      style: const TextStyle(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  Text('$role · $name'),
                  const SizedBox(height: 16),
                  if (onProfile != null)
                    ListTile(
                        leading: const Icon(Icons.person_outline),
                        title: const Text('الملف الشخصي'),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: () => Navigator.pop(sheet, 0)),
                  ListTile(
                      leading: const Icon(Icons.storefront_outlined),
                      title: const Text('تبديل المحل'),
                      onTap: () => Navigator.pop(sheet, 1)),
                  SwitchListTile(
                      secondary: const Icon(Icons.dark_mode_outlined),
                      title: const Text('الوضع الليلي'),
                      value: night,
                      onChanged: (_) => Navigator.pop(sheet, 2)),
                  ListTile(
                      leading: const Icon(Icons.logout, color: Colors.red),
                      title: const Text('تسجيل الخروج',
                          style: TextStyle(color: Colors.red)),
                      onTap: () => Navigator.pop(sheet, 3)),
                ]))));
    if (!context.mounted) return;
    switch (action) {
      case 0:
        onProfile?.call();
      case 1:
        onChooseStore();
      case 2:
        onTheme();
      case 3:
        onLogout();
    }
  }

  @override
  Widget build(BuildContext context) => Material(
        color: brand,
        child: Padding(
          padding: const EdgeInsetsDirectional.only(
              start: 16, end: 10, top: 10, bottom: 10),
          child: Row(children: [
            Icon(icon, color: Colors.white),
            const SizedBox(width: 8),
            Expanded(
                child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
              ],
            )),
            InkWell(
                onTap: () => _account(context),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Row(children: [
                      const Icon(Icons.expand_more, color: Colors.white),
                      Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ConstrainedBox(
                                constraints: BoxConstraints(
                                    maxWidth:
                                        MediaQuery.sizeOf(context).width * .28),
                                child: Text(userName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold))),
                            Text(role,
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 11)),
                          ]),
                      const SizedBox(width: 8),
                      _avatar(),
                    ]))),
          ]),
        ),
      );
}

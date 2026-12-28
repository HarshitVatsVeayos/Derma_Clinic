// File: lib/core/widgets/veayos_sidebar.dart
// Purpose: Dental-styled left sidebar & mobile drawer content with role-filtered
// navigation, System/Light/Dark theme switcher, and Doctor-only MY SETTINGS block.
// Used by: state_views.dart (VeayosShell).
// Security note: MY SETTINGS is strictly Doctor-only; no unbuilt menu items shown.

import 'package:flutter/material.dart';
import '../../features/auth/domain/auth_user.dart';
import '../theme/app_theme.dart';
import 'state_views.dart';

/// Shared sidebar and mobile drawer body matching design/dental/.
class VeayosSidebar extends StatelessWidget {
  const VeayosSidebar({
    super.key,
    required this.user,
    this.clinicName = '',
    this.displayName = '',
    required this.items,
    required this.currentRoute,
    required this.themeMode,
    required this.onToggleTheme,
    required this.onNavigate,
    required this.onSignOut,
  });

  final AuthUser? user;
  final String clinicName;
  final String displayName;
  final List<NavDestination> items;
  final String currentRoute;
  final ThemeMode themeMode;
  final VoidCallback onToggleTheme;
  final ValueChanged<String> onNavigate;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? VeayosColors.darkSidebar : VeayosColors.lightSurface;
    final border = isDark ? VeayosColors.darkBorder : VeayosColors.lightBorder;
    final text = isDark ? VeayosColors.darkText : VeayosColors.lightText;
    final muted = isDark
        ? VeayosColors.darkTextMuted
        : VeayosColors.lightTextMuted;
    final settingsBg = isDark
        ? VeayosColors.sidebarNavy
        : VeayosColors.lightSurfaceMuted;

    final themeIcon = switch (themeMode) {
      ThemeMode.system => Icons.brightness_auto_outlined,
      ThemeMode.light => Icons.light_mode_outlined,
      ThemeMode.dark => Icons.dark_mode_outlined,
    };
    final themeLabel = switch (themeMode) {
      ThemeMode.system => 'Theme: System',
      ThemeMode.light => 'Theme: Light',
      ThemeMode.dark => 'Theme: Dark',
    };

    return Material(
      color: bg,
      child: Container(
        decoration: BoxDecoration(
          border: Border(right: BorderSide(color: border)),
        ),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 10, 10),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: border),
                    ),
                    child: Image.asset(
                      'design/veayos-logo.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'VEAYOS',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: text,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: themeLabel,
                    onPressed: onToggleTheme,
                    icon: Icon(themeIcon, color: muted, size: 20),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                children: items.map((item) {
                  final selected = item.route == currentRoute;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Material(
                      color: selected
                          ? VeayosColors.headerBlue
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      child: ListTile(
                        dense: true,
                        selected: selected,
                        selectedColor: Colors.white,
                        textColor: text,
                        iconColor: muted,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        leading: Icon(item.icon, size: 20),
                        title: Text(
                          item.label,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        onTap: () => onNavigate(item.route),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            // MY SETTINGS block: strictly Doctor-only, pinned just above the footer.
            if (user?.role == StaffRole.doctor)
              Container(
                width: double.infinity,
                color: settingsBg,
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MY SETTINGS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                        color: VeayosColors.accentText(context),
                      ),
                    ),
                    const SizedBox(height: 4),
                    ListTile(
                      dense: true,
                      minTileHeight: 28,
                      visualDensity: const VisualDensity(vertical: -4),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      leading: Icon(Icons.tune_outlined, size: 18, color: text),
                      title: Text(
                        'Clinic & GST Settings',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: text,
                        ),
                      ),
                      onTap: () => onNavigate('/records'),
                    ),
                    ListTile(
                      dense: true,
                      minTileHeight: 28,
                      visualDensity: const VisualDensity(vertical: -4),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      leading: Icon(
                        Icons.article_outlined,
                        size: 18,
                        color: text,
                      ),
                      title: Text(
                        'Letterhead & A4',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: text,
                        ),
                      ),
                      onTap: () => onNavigate('/my-settings/letterhead'),
                    ),
                    ListTile(
                      dense: true,
                      minTileHeight: 28,
                      visualDensity: const VisualDensity(vertical: -4),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      leading: Icon(
                        Icons.person_outline_rounded,
                        size: 18,
                        color: text,
                      ),
                      title: Text(
                        'Profile & Clinic',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: text,
                        ),
                      ),
                      onTap: () => onNavigate('/my-settings/profile'),
                    ),
                    ListTile(
                      dense: true,
                      minTileHeight: 28,
                      visualDensity: const VisualDensity(vertical: -4),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      leading: Icon(
                        Icons.verified_user_outlined,
                        size: 18,
                        color: text,
                      ),
                      title: Text(
                        'Permits',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: text,
                        ),
                      ),
                      onTap: () => onNavigate('/my-settings/permits'),
                    ),
                    ListTile(
                      dense: true,
                      minTileHeight: 28,
                      visualDensity: const VisualDensity(vertical: -4),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      leading: Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: text,
                      ),
                      title: Text(
                        'Login & Security',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: text,
                        ),
                      ),
                      onTap: () => onNavigate('/my-settings/security'),
                    ),
                  ],
                ),
              ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
              decoration: BoxDecoration(
                color: user?.role == StaffRole.doctor ? settingsBg : bg,
                border: Border(top: BorderSide(color: border)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    displayName.trim().isNotEmpty
                        ? displayName.trim()
                        : (user?.readableName ?? 'Clinic Staff'),
                    style: TextStyle(fontWeight: FontWeight.w800, color: text),
                  ),
                  Text(
                    user != null
                        ? '${user!.role.label} • ${clinicName.isNotEmpty ? clinicName : 'VEAYOS Clinic'}'
                        : '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: muted, fontSize: 11),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: onSignOut,
                      icon: const Icon(Icons.logout_rounded, size: 16),
                      label: const Text('Sign out'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

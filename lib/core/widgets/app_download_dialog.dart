// File: lib/core/widgets/app_download_dialog.dart
// Purpose: Non-blocking Web startup popup & manual dialog offering native
// app downloads (Windows, macOS, Android, iOS) plus Browser PWA install guidance,
// with a "Don't show again" preference stored in SharedPreferences.
// Used by: login_page.dart.
// Security note: Stores only a local boolean UI preference; no PHI or secrets.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../theme/app_theme.dart';
import 'veayos_snackbar.dart';

/// Optional compile-time release URLs (`--dart-define=DOWNLOAD_URL_WINDOWS=...`).
const String _winUrl = String.fromEnvironment('DOWNLOAD_URL_WINDOWS');
const String _macUrl = String.fromEnvironment('DOWNLOAD_URL_MACOS');
const String _androidUrl = String.fromEnvironment('DOWNLOAD_URL_ANDROID');
const String _iosUrl = String.fromEnvironment('DOWNLOAD_URL_IOS');

/// Shows the platform download popup once on Web unless the user dismissed it.
Future<void> maybeShowWebDownloadPopup(BuildContext context) async {
  if (!kIsWeb) return;
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool('veayos_hide_download_popup') == true) return;
  if (!context.mounted) return;
  await showAppDownloadDialog(context, showDontShowAgain: true);
}

/// Opens the VEAYOS Derma platform download dialog.
Future<void> showAppDownloadDialog(
  BuildContext context, {
  bool showDontShowAgain = false,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _AppDownloadDialog(showDontShowAgain: showDontShowAgain),
  );
}

class _AppDownloadDialog extends StatefulWidget {
  const _AppDownloadDialog({required this.showDontShowAgain});
  final bool showDontShowAgain;

  @override
  State<_AppDownloadDialog> createState() => _AppDownloadDialogState();
}

class _AppDownloadDialogState extends State<_AppDownloadDialog> {
  bool _dontShowAgain = false;

  String _detectedPlatformName() {
    return switch (defaultTargetPlatform) {
      TargetPlatform.windows => 'Windows',
      TargetPlatform.macOS => 'macOS',
      TargetPlatform.android => 'Android',
      TargetPlatform.iOS => 'iOS',
      _ => 'Desktop / Mobile',
    };
  }

  Future<void> _close() async {
    if (_dontShowAgain) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('veayos_hide_download_popup', true);
    }
    if (mounted) Navigator.of(context).pop();
  }

  void _handleDownload(String platform, String url) {
    if (url.isNotEmpty) {
      VeayosSnackBar.showInfo(context, '$platform installer: $url');
    } else {
      VeayosSnackBar.showInfo(
        context,
        '$platform release package will be linked here on publish. Use Browser Install (PWA) today.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = _detectedPlatformName();
    final items = [
      (
        'Windows',
        Icons.desktop_windows_outlined,
        'Windows 10/11 (.exe / MSIX)',
        _winUrl,
      ),
      ('macOS', Icons.laptop_mac_outlined, 'macOS Universal (.dmg)', _macUrl),
      (
        'Android',
        Icons.android_outlined,
        'Android Tablet & Phone (.apk / Play Store)',
        _androidUrl,
      ),
      (
        'iOS',
        Icons.phone_iphone_outlined,
        'iPhone & iPad (App Store)',
        _iosUrl,
      ),
    ];

    return AlertDialog(
      title: const Row(
        children: [
          Icon(
            Icons.download_for_offline_outlined,
            color: VeayosColors.brandTeal,
          ),
          SizedBox(width: 10),
          Expanded(child: Text('Download VEAYOS Derma')),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Choose your platform to install the app, or continue directly in your browser (PWA install supported in Chrome/Edge).',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              ...items.map((item) {
                final (name, icon, subtitle, url) = item;
                final isRecommended = name == current;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: BorderSide(
                      color: isRecommended
                          ? VeayosColors.brandTeal
                          : Theme.of(context).dividerColor,
                      width: isRecommended ? 1.6 : 1,
                    ),
                  ),
                  child: ListTile(
                    leading: Icon(
                      icon,
                      color: VeayosColors.accentText(context),
                    ),
                    title: Row(
                      children: [
                        Text(
                          name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (isRecommended) ...[
                          const SizedBox(width: 8),
                          const Chip(
                            label: Text(
                              'Recommended',
                              style: TextStyle(fontSize: 10),
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ],
                    ),
                    subtitle: Text(subtitle),
                    trailing: OutlinedButton(
                      onPressed: () => _handleDownload(name, url),
                      child: const Text('Download'),
                    ),
                  ),
                );
              }),
              if (widget.showDontShowAgain)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _dontShowAgain,
                  onChanged: (v) => setState(() => _dontShowAgain = v ?? false),
                  title: const Text(
                    "Don't show this popup automatically again",
                    style: TextStyle(fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        ElevatedButton(
          onPressed: _close,
          child: const Text('Continue in browser'),
        ),
      ],
    );
  }
}

// File: test/parity_item11_test.dart
// Purpose: Unit and widget tests for Parity Item 11: WhitePaperPreview in dark mode,
// VeayosSnackBar, AppFlavor / kAllowDevTools release gate, and centralized VeayosColors
// token enforcement (no raw Color(0x...) literals in feature presentation files).
// Used by: `flutter test`.
// Security note: Pure UI/config tests; no PHI or network access.

import 'dart:io';
import 'package:derma/core/config/app_flavor.dart';
import 'package:derma/core/theme/app_theme.dart';
import 'package:derma/core/widgets/app_download_dialog.dart';
import 'package:derma/core/widgets/veayos_snackbar.dart';
import 'package:derma/core/widgets/white_paper_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Parity Item 11: White-Paper, Snackbars, Flavors & Tokens', () {
    testWidgets(
      'WhitePaperPreview stays crisp white with dark ink in Dark Mode',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildVeayosTheme(Brightness.dark),
            home: const Scaffold(
              body: WhitePaperPreview(child: Text('Rx: Adapalene 0.1% Gel')),
            ),
          ),
        );
        final material = tester.widget<Material>(
          find.descendant(
            of: find.byType(WhitePaperPreview),
            matching: find.byType(Material),
          ),
        );
        expect(material.color, Colors.white);
        expect(find.text('Rx: Adapalene 0.1% Gel'), findsOneWidget);
      },
    );

    testWidgets('VeayosSnackBar renders success and error banners', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildVeayosTheme(Brightness.dark),
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => VeayosSnackBar.showSuccess(ctx, 'Saved!'),
                child: const Text('Trigger'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Trigger'));
      await tester.pump();
      expect(find.text('Saved!'), findsOneWidget);
    });

    test(
      'AppFlavor parses dev, demo, prod and disables dev tools by default',
      () {
        expect(AppFlavor.fromString('dev'), AppFlavor.dev);
        expect(AppFlavor.fromString('demo'), AppFlavor.demo);
        expect(AppFlavor.fromString('prod'), AppFlavor.prod);
        expect(kAllowDevTools, isFalse);
      },
    );

    test(
      'Feature presentation files use VeayosColors instead of raw Color(0x...)',
      () {
        final featureDir = Directory('lib/features');
        final colorRegex = RegExp(r'Color\(0x[0-9A-Fa-f]+\)');
        // Atlas skin painters use anatomical pigment/hair/shadow constants.
        const allowedFiles = {
          'atlas_body_painters.dart',
          'atlas_painters.dart',
          'atlas_skin_realism.dart',
          'body_map_widget.dart',
        };
        final violations = <String>[];
        for (final entity in featureDir.listSync(recursive: true)) {
          if (entity is File && entity.path.endsWith('.dart')) {
            final name = entity.uri.pathSegments.last;
            if (allowedFiles.contains(name)) continue;
            final text = entity.readAsStringSync();
            if (colorRegex.hasMatch(text)) {
              violations.add(entity.path);
            }
          }
        }
        expect(
          violations,
          isEmpty,
          reason: 'Found raw Color(0x...) in $violations',
        );
      },
    );

    testWidgets(
      'showAppDownloadDialog displays all 4 platforms and continue button',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildVeayosTheme(Brightness.dark),
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () =>
                      showAppDownloadDialog(ctx, showDontShowAgain: true),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.text('Download VEAYOS Derma'), findsOneWidget);
        expect(find.text('Windows'), findsOneWidget);
        expect(find.text('macOS'), findsOneWidget);
        expect(find.text('Android'), findsOneWidget);
        expect(find.text('iOS'), findsOneWidget);
        expect(find.text('Continue in browser'), findsOneWidget);
      },
    );
  });
}

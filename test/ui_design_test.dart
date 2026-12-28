// File: test/ui_design_test.dart
// Purpose: Verifies WCAG >= 4.5:1 contrast ratios in Light and Dark themes,
// System/Light/Dark persistence, Doctor-only MY SETTINGS sidebar visibility,
// ShimmerList reduced-motion behavior, and one-shot AnimatedPageEntry.
// Used by: `flutter test`.
// Security note: Uses synthetic StaffRole test users only.

import 'package:derma/core/theme/app_theme.dart';
import 'package:derma/core/widgets/motion.dart';
import 'package:derma/core/widgets/shimmer_loader.dart';
import 'package:derma/core/widgets/state_views.dart';
import 'package:derma/core/widgets/veayos_sidebar.dart';
import 'package:derma/features/auth/domain/auth_user.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('WCAG AA (>= 4.5:1) Contrast & Theme Tokens', () {
    test('light and dark text & button pairs meet 4.5:1 contrast', () {
      expect(
        VeayosColors.contrastRatio(
          VeayosColors.brandTealDeep,
          VeayosColors.lightSurface,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        VeayosColors.contrastRatio(
          VeayosColors.brandTealDeep,
          VeayosColors.lightCanvas,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        VeayosColors.contrastRatio(
          VeayosColors.lightText,
          VeayosColors.lightSurface,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        VeayosColors.contrastRatio(
          VeayosColors.darkText,
          VeayosColors.darkSurface,
        ),
        greaterThanOrEqualTo(4.5),
      );
      // Dark mode primary button: bright teal background with dark text
      expect(
        VeayosColors.contrastRatio(
          VeayosColors.darkCanvas,
          VeayosColors.brandTealBright,
        ),
        greaterThanOrEqualTo(4.5),
      );
      // Light mode primary button & active sidebar item: bright blue + white text
      expect(
        VeayosColors.contrastRatio(Colors.white, VeayosColors.headerBlue),
        greaterThanOrEqualTo(4.5),
      );
    });

    test(
      'ThemeModeNotifier cycles System -> Light -> Dark and persists',
      () async {
        SharedPreferences.setMockInitialValues({});
        final notifier = ThemeModeNotifier();
        expect(notifier.state, ThemeMode.system);

        await notifier.toggle();
        expect(notifier.state, ThemeMode.light);

        await notifier.toggle();
        expect(notifier.state, ThemeMode.dark);

        await notifier.toggle();
        expect(notifier.state, ThemeMode.system);
      },
    );
  });

  group('Sidebar MY SETTINGS & Reduced Motion', () {
    testWidgets('MY SETTINGS is visible only to Doctor', (tester) async {
      Widget buildFor(StaffRole role) {
        return MaterialApp(
          theme: buildVeayosTheme(Brightness.dark),
          home: Scaffold(
            body: SizedBox(
              width: 250,
              child: VeayosSidebar(
                user: AuthUser(
                  sub: 'u1',
                  email: 'doc@veayos.test',
                  clinicId: 'c1',
                  role: role,
                ),
                items: destinationsForRole(role),
                currentRoute: '/queue',
                themeMode: ThemeMode.dark,
                onToggleTheme: () {},
                onNavigate: (_) {},
                onSignOut: () {},
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildFor(StaffRole.doctor));
      expect(find.text('MY SETTINGS'), findsOneWidget);
      expect(find.text('Clinic & GST Settings'), findsOneWidget);

      await tester.pumpWidget(buildFor(StaffRole.reception));
      expect(find.text('MY SETTINGS'), findsNothing);
      expect(find.text('Clinic & GST Settings'), findsNothing);
    });

    testWidgets(
      'Selected sidebar item renders bright blue pill in Light Mode',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildVeayosTheme(Brightness.light),
            home: Scaffold(
              body: SizedBox(
                width: 250,
                child: VeayosSidebar(
                  user: const AuthUser(
                    sub: 'u1',
                    email: 'doc@veayos.test',
                    clinicId: 'c1',
                    role: StaffRole.doctor,
                  ),
                  items: destinationsForRole(StaffRole.doctor),
                  currentRoute: '/consultation',
                  themeMode: ThemeMode.light,
                  onToggleTheme: () {},
                  onNavigate: (_) {},
                  onSignOut: () {},
                ),
              ),
            ),
          ),
        );
        final selectedMaterial = tester.widget<Material>(
          find.ancestor(
            of: find.text('Consultation'),
            matching: find.byWidgetPredicate(
              (w) => w is Material && w.color == VeayosColors.headerBlue,
            ),
          ),
        );
        expect(selectedMaterial.color, VeayosColors.headerBlue);
      },
    );

    testWidgets(
      'Selected sidebar item renders bright blue pill in Light Mode',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        await tester.pumpWidget(
          MaterialApp(
            theme: buildVeayosTheme(Brightness.light),
            home: Scaffold(
              body: SizedBox(
                width: 250,
                child: VeayosSidebar(
                  user: const AuthUser(
                    sub: 'u1',
                    email: 'doc@veayos.test',
                    clinicId: 'c1',
                    role: StaffRole.doctor,
                  ),
                  items: destinationsForRole(StaffRole.doctor),
                  currentRoute: '/consultation',
                  themeMode: ThemeMode.light,
                  onToggleTheme: () {},
                  onNavigate: (_) {},
                  onSignOut: () {},
                ),
              ),
            ),
          ),
        );
        final selectedMaterial = tester.widget<Material>(
          find.ancestor(
            of: find.text('Consultation'),
            matching: find.byWidgetPredicate(
              (w) => w is Material && w.color == VeayosColors.headerBlue,
            ),
          ),
        );
        expect(selectedMaterial.color, VeayosColors.headerBlue);
      },
    );

    testWidgets('ShimmerList and AnimatedPageEntry respect disableAnimations', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: MaterialApp(
            home: Scaffold(
              body: AnimatedPageEntry(
                child: Column(
                  children: [Text('Header'), ShimmerList(itemCount: 2)],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Header'), findsOneWidget);
      expect(find.byType(ShimmerBox), findsWidgets);
    });
  });
}

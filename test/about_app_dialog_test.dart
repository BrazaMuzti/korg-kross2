import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:kross2_controller/core/app_info.dart';
import 'package:kross2_controller/main.dart';
import 'package:kross2_controller/ui/widgets/about_app_dialog.dart';

void main() {
  group('Tentang Aplikasi (About) & AppInfo Terpusat', () {
    test('AppInfo memuat seluruh identitas, tautan komunitas, Saweria, rilis & disclaimer', () {
      expect(AppInfo.appName, 'Korg Kross 2 Editor');
      expect(AppInfo.appVersion, 'v0.9.0-beta');
      expect(AppInfo.developerName, 'Indra Nur Muhammad');
      expect(AppInfo.developerLocation, contains('Kota Banjar'));
      expect(
        AppInfo.socialLinks.map((e) => e.url),
        containsAll([
          'https://github.com/BrazaMuzti/korg-kross2',
          'https://www.youtube.com/@musikgram123',
          'https://instagram.com/indra_nurm',
          'https://instagram.com/_musik.gram',
          'https://tiktok.com/@indra_nm',
          'https://facebook.com/indra.muhammad.5',
          'https://facebook.com/musikgrammusik',
        ]),
      );
      expect(AppInfo.socialLinks.any((e) => e.url.startsWith('mailto:${AppInfo.contactEmail}')), isTrue);
      expect(AppInfo.donationLinks.any((d) => d.url == 'https://saweria.co/brazamuzti'), isTrue);
      expect(AppInfo.betaHighlights, isNotEmpty);
      expect(AppInfo.disclaimer, contains('Korg Inc.'));
    });

    testWidgets('Tombol Info (i) di header membuka AboutAppDialog bebas overflow di Portrait & Landscape', (tester) async {
      for (final size in const [Size(360, 800), Size(800, 360), Size(1280, 800)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(const Kross2ControllerApp());
        await tester.pump(const Duration(milliseconds: 300));

        // Tutup dialog startup jika muncul
        final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
        if (nav.canPop()) {
          nav.pop();
          await tester.pump(const Duration(milliseconds: 250));
        }

        final infoBtn = find.byKey(const ValueKey('header_about_info_btn'));
        expect(infoBtn, findsOneWidget, reason: 'Info button must exist at $size');
        await tester.ensureVisible(infoBtn);
        await tester.tap(infoBtn);
        await tester.pump(const Duration(milliseconds: 350));

        expect(tester.takeException(), isNull, reason: 'No overflow at $size');
        expect(find.byKey(const ValueKey('about_app_dialog')), findsOneWidget);
        expect(find.text(AppInfo.appName), findsOneWidget);
        expect(find.text(AppInfo.appVersion), findsOneWidget);
        expect(find.textContaining(AppInfo.developerName), findsWidgets);
      }
    });

    testWidgets('AboutAppDialog meluncurkan tautan sosial/donasi, menyalin Saweria + SnackBar, dan membuka Lisensi Open Source', (tester) async {
      final launchedUris = <Uri>[];
      String? copiedText;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, null);
      });

      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: AboutAppDialog(
              onLaunchUrl: (uri) async {
                launchedUris.add(uri);
                return true;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 1. Klik GitHub & Saweria
      await tester.ensureVisible(find.byKey(const ValueKey('about_social_github')));
      await tester.tap(find.byKey(const ValueKey('about_social_github')));
      await tester.pump();

      await tester.ensureVisible(find.byKey(const ValueKey('about_donation_saweria')));
      await tester.tap(find.byKey(const ValueKey('about_donation_saweria')));
      await tester.pump();

      expect(
        launchedUris.map((u) => u.toString()),
        containsAll([
          'https://github.com/BrazaMuzti/korg-kross2',
          'https://saweria.co/brazamuzti',
        ]),
      );

      // 2. Klik Salin Link Saweria -> Clipboard terisi & SnackBar "Berhasil disalin" tampil
      await tester.ensureVisible(find.byKey(const ValueKey('about_copy_donation_saweria')));
      await tester.tap(find.byKey(const ValueKey('about_copy_donation_saweria')));
      await tester.pumpAndSettle();

      expect(copiedText, 'https://saweria.co/brazamuzti');
      expect(find.textContaining('Berhasil disalin'), findsOneWidget);

      // 3. Klik Lisensi Open Source -> buka LicensePage bawaan Flutter
      await tester.ensureVisible(find.byKey(const ValueKey('about_open_source_licenses_btn')));
      await tester.tap(find.byKey(const ValueKey('about_open_source_licenses_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(LicensePage), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

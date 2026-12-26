import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:kross2_controller/arranger/style_engine.dart';
import 'package:kross2_controller/core/audio/ambient_drone_engine.dart';
import 'package:kross2_controller/core/diagnostics/kross2_diagnostic_service.dart';
import 'package:kross2_controller/core/kross2/kross2_protocol.dart';
import 'package:kross2_controller/core/midi/kross2_midi_service.dart';
import 'package:kross2_controller/data/models/voice_models.dart';
import 'package:kross2_controller/data/repositories/voice_database_repository.dart';
import 'package:kross2_controller/features/stage_worship/widgets/vertical_layer_fader.dart';
import 'package:kross2_controller/main.dart';
import 'package:kross2_controller/services/patch_rating_service.dart';
import 'package:kross2_controller/state/kross2_editor_state.dart';
import 'package:kross2_controller/state/kross2_stage_controller.dart';
import 'package:kross2_controller/ui/panels/basic_page.dart';
import 'package:kross2_controller/ui/panels/combi_key_vel_drum_tabs.dart';
import 'package:kross2_controller/ui/panels/combi_play_tab.dart';
import 'package:kross2_controller/ui/panels/combi_seq_pages.dart';
import 'package:kross2_controller/ui/panels/combi_timbre_parameter_tab.dart';
import 'package:kross2_controller/ui/panels/deep_edit_pages.dart';
import 'package:kross2_controller/ui/panels/filter_amp_lfo_pages.dart';
import 'package:kross2_controller/ui/panels/osc_pitch_page.dart';
import 'package:kross2_controller/ui/panels/performance_tools.dart';
import 'package:kross2_controller/ui/panels/play_page.dart';
import 'package:kross2_controller/ui/panels/top_control_bar.dart';
import 'package:kross2_controller/ui/widgets/browse_prog_dialog.dart';
import 'package:kross2_controller/ui/widgets/knobs_and_graphs.dart';
import 'package:kross2_controller/ui/widgets/multi_column_picker.dart';

Widget _wrapWithProviders({
  required Widget child,
  Kross2EditorState? editor,
  VoiceDatabaseRepository? db,
}) {
  final midi = Kross2MidiService();
  final ed = editor ?? Kross2EditorState(midi);
  final repo = db ?? VoiceDatabaseRepository();
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<Kross2DiagnosticService>.value(
        value: Kross2DiagnosticService.instance,
      ),
      ChangeNotifierProvider<Kross2MidiService>.value(value: midi),
      ChangeNotifierProvider<VoiceDatabaseRepository>.value(value: repo),
      ChangeNotifierProvider<AmbientDroneEngine>(create: (_) => AmbientDroneEngine()),
      ChangeNotifierProvider<Kross2StageController>(create: (_) => Kross2StageController(midi)),
      ChangeNotifierProvider<Kross2EditorState>.value(value: ed),
      ChangeNotifierProvider<StyleEngine>(create: (_) => StyleEngine(midi)),
    ],
    child: MaterialApp(
      theme: ThemeData.dark(useMaterial3: true),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PatchRatingService auto-rating & persistence', () {
    late Directory tempDir;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('kross2_ratings_test_');
      PatchRatingService.instance.setTestStorageFile(File('${tempDir.path}/ratings.json'));
      await PatchRatingService.instance.clearAllForTest();
      await PatchRatingService.instance.init();
    });

    tearDown(() async {
      PatchRatingService.instance.setTestStorageFile(null);
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('default auto-ratings assign 5★ flagship, 4★ main, 3★ default, 2★ SFX, 1★ InitProg', () {
      expect(
        PatchRatingService.computeDefaultAutoRating(
          name: 'KROSS2 Grand Piano',
          category: 'PIANO',
        ),
        5,
      );
      expect(
        PatchRatingService.computeDefaultAutoRating(
          name: 'Any Patch',
          category: 'OTHER',
          isFavorite: true,
        ),
        5,
      );
      expect(
        PatchRatingService.computeDefaultAutoRating(
          name: 'Bright Brass Ens',
          category: 'BRASS',
        ),
        4,
      );
      expect(
        PatchRatingService.computeDefaultAutoRating(
          name: 'Custom Texture',
          category: 'MISC',
        ),
        3,
      );
      expect(
        PatchRatingService.computeDefaultAutoRating(
          name: 'Laser Zap SFX',
          category: 'DRUM/SFX',
        ),
        2,
      );
      expect(
        PatchRatingService.computeDefaultAutoRating(
          name: 'InitProg001',
          category: 'USER',
        ),
        1,
      );
    });

    test('user rating persists to JSON and reloads across init()', () async {
      const key = 'voice:PROG:A000:Test Grand';
      await PatchRatingService.instance.setRating(key, 5);
      expect(PatchRatingService.instance.isUserRated(key), isTrue);
      expect(PatchRatingService.instance.ratingFor(key, name: 'Test Grand'), 5);

      // Simulasikan restart aplikasi dengan file JSON yang sama
      PatchRatingService.instance.setTestStorageFile(File('${tempDir.path}/ratings.json'));
      await PatchRatingService.instance.init();
      expect(PatchRatingService.instance.ratingFor(key, name: 'Test Grand'), 5);
      expect(PatchRatingService.instance.isUserRated(key), isTrue);
    });
  });

  group('Magnifier Preview & Dominant Axis Lock on Knobs and Faders', () {
    testWidgets('RotaryKnob shows magnifier overlay on drag, obeys axis lock, and hides on release', (tester) async {
      double currentVal = 50;
      await tester.pumpWidget(
        _wrapWithProviders(
          child: StatefulBuilder(
            builder: (ctx, setState) => Center(
              child: RotaryKnob(
                label: 'Cutoff',
                value: currentVal,
                min: 0,
                max: 127,
                onChanged: (v) => setState(() => currentVal = v),
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const ValueKey('control_magnifier_overlay')), findsNothing);

      final center = tester.getCenter(find.byType(RotaryKnob));
      final gesture = await tester.startGesture(center);
      await tester.pump();
      // Langkah 1: lewati touch slop untuk memicu onPanStart (overlay langsung tampil)
      await gesture.moveBy(const Offset(0, -24));
      await tester.pump();
      expect(find.byKey(const ValueKey('control_magnifier_overlay')), findsOneWidget);

      // Langkah 2: geser vertikal ke atas (dominant axis lock -> nilai bertambah)
      await gesture.moveBy(const Offset(0, -35));
      await tester.pump();
      expect(currentVal, greaterThan(50));

      await gesture.up();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const ValueKey('control_magnifier_overlay')), findsNothing);
    });

    testWidgets('VerticalLayerFader shows magnifier overlay during vertical drag and hides on end', (tester) async {
      final layer = TimbreLayerState(
        timbreNumber: 1,
        midiChannel: 1,
        label: 'Piano',
        volume: 80,
      );
      await tester.pumpWidget(
        _wrapWithProviders(
          child: StatefulBuilder(
            builder: (ctx, setState) => SizedBox(
              height: 300,
              child: VerticalLayerFader(
                layer: layer,
                anySoloActive: false,
                onVolumeChanged: (v) => setState(() => layer.volume = v),
                onToggleMute: () {},
                onToggleSolo: () {},
              ),
            ),
          ),
        ),
      );

      final faderCenter = tester.getCenter(find.byType(VerticalLayerFader));
      final gesture = await tester.startGesture(faderCenter);
      await tester.pump();
      await gesture.moveBy(const Offset(0, -35));
      await tester.pump();

      expect(find.byKey(const ValueKey('control_magnifier_overlay')), findsOneWidget);
      expect(layer.volume, greaterThan(80));

      await gesture.up();
      await tester.pump();
      expect(find.byKey(const ValueKey('control_magnifier_overlay')), findsNothing);
    });
  });

  group('Browse Prog & Arp Pattern Popups (Landscape & Portrait)', () {
    testWidgets('BrowseProgDialog Landscape: 1-row short tabs, Sub Category left of search, top-center star rating', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = VoiceDatabaseRepository();
      await tester.runAsync(() => db.load());

      await tester.pumpWidget(
        _wrapWithProviders(
          db: db,
          child: const BrowseProgDialog(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('popup_header_center_rating')), findsOneWidget);
      expect(find.byKey(const ValueKey('browse_landscape_single_row_cats')), findsOneWidget);
      expect(find.text('Piano'), findsWidgets);
      expect(find.text('E.Piano'), findsWidgets);

      final subRect = tester.getRect(find.byKey(const ValueKey('browse_sub_category_dropdown')));
      final searchRect = tester.getRect(find.byType(TextField));
      expect(subRect.right, lessThanOrEqualTo(searchRect.left + 2));

      // Klik bintang ke-5 pada header rating
      await tester.tap(find.byKey(const ValueKey('popup_rating_star_5')));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });

    testWidgets('BrowseProgDialog Portrait (360x800): Sub Category right after User tab, zero overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final db = VoiceDatabaseRepository();
      await tester.runAsync(() => db.load());

      await tester.pumpWidget(
        _wrapWithProviders(
          db: db,
          child: const BrowseProgDialog(),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('popup_header_center_rating')), findsOneWidget);
      expect(find.byKey(const ValueKey('browse_portrait_cats_with_sub')), findsOneWidget);
      expect(find.byKey(const ValueKey('browse_sub_category_dropdown')), findsOneWidget);
    });

    testWidgets('MultiColumnPicker (Pilih Arpeggio Pattern) shows header icon + star rating without overflow', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _wrapWithProviders(
          child: Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () {
                showMultiColumnPicker<int>(
                  context: ctx,
                  title: 'Pilih Arpeggio Pattern (0000–1279)',
                  selectedValue: 0,
                  items: const [
                    PickerGridItem(value: 0, code: 'P00', title: 'Preset: UP', category: 'Preset'),
                    PickerGridItem(value: 1, code: '0000', title: 'InitArpPattern', category: 'User'),
                  ],
                );
              },
              child: const Text('Open Arp'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Arp'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('popup_header_center_rating')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('popup_rating_star_4')));
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  });

  group('Responsive Portrait & Landscape Layouts (360x800, 800x1280 SM-P205, 1280x800)', () {
    testWidgets('TopControlBar merges Layar Utama + MIDI CH 1-16 in 1 Row on Landscape and compacts on Portrait', (tester) async {
      final db = VoiceDatabaseRepository();
      await tester.runAsync(() => db.load());

      // Landscape 1280x800
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        _wrapWithProviders(
          db: db,
          child: TopControlBar(
            onOpenBrowse: () {},
            onOpenFavorites: () {},
            onOpenStageView: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('top_bar_landscape_merged_row')), findsOneWidget);

      // Portrait Phone 360x800
      tester.view.physicalSize = const Size(360, 800);
      await tester.pumpWidget(
        _wrapWithProviders(
          db: db,
          child: TopControlBar(
            onOpenBrowse: () {},
            onOpenFavorites: () {},
            onOpenStageView: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('top_bar_portrait_compact_col')), findsOneWidget);
    });

    testWidgets('PROG unified 1-row tab bar places active sub-tabs inline right next to active main tab', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const Kross2ControllerApp());
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump(const Duration(milliseconds: 300));

      // Tutup QuickSetupDialog jika muncul
      final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
      if (navigator.canPop()) {
        navigator.pop();
        await tester.pump(const Duration(milliseconds: 300));
      }

      // Masuk ke mode PROG
      await tester.tap(find.byKey(const ValueKey('nav_mode_PROG')));
      await tester.pump(const Duration(milliseconds: 300));

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('editor_nested_scroll_view')), findsOneWidget);
      expect(find.byKey(const ValueKey('prog_unified_nav_bar')), findsOneWidget);

      final playTabRect = tester.getRect(find.byKey(const ValueKey('prog_main_tab_play')));
      final sub0Rect = tester.getRect(find.byKey(const ValueKey('prog_sub_tab_play_0')));
      final basicTabRect = tester.getRect(find.byKey(const ValueKey('prog_main_tab_basic')));

      expect(sub0Rect.left, greaterThan(playTabRect.right));
      expect(basicTabRect.left, greaterThan(sub0Rect.right));
    });

    for (final vp in [
      const (label: 'Phone Portrait 360x800', size: Size(360, 800), expectPortrait: true),
      const (label: 'Tablet Portrait SM-P205 800x1280', size: Size(800, 1280), expectPortrait: true),
      const (label: 'Tablet Landscape 1280x800', size: Size(1280, 800), expectPortrait: false),
    ]) {
      testWidgets('PROG A. Play, B. Basic, C. OSC/Pitch render cleanly with zero overflow on ${vp.label}', (tester) async {
        tester.view.physicalSize = vp.size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final midi = Kross2MidiService();
        final editor = Kross2EditorState(midi);
        final db = VoiceDatabaseRepository();
        await tester.runAsync(() => db.load());

        // 1. A. Play
        await tester.pumpWidget(_wrapWithProviders(editor: editor, db: db, child: const PlayPage()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (vp.expectPortrait) {
          expect(find.byKey(const ValueKey('prog_a1_portrait_assign_mixer_row')), findsOneWidget);
          expect(find.byKey(const ValueKey('prog_a1_portrait_tone_eg_row')), findsOneWidget);
        }

        // 2. B. Basic
        await tester.pumpWidget(_wrapWithProviders(editor: editor, db: db, child: const BasicPage()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('prog_b1_pair_basic_unison_row')), findsOneWidget);
        expect(find.byKey(const ValueKey('prog_b1_pair_noteon_scale_row')), findsOneWidget);

        // 3. C. OSC/Pitch (Sub-tab 0: Multisample & Sub-tab 1: Pitch)
        editor.setActivePage(EditorPageId.oscPitch);
        editor.setActiveSubTab(0);
        await tester.pumpWidget(_wrapWithProviders(editor: editor, db: db, child: const OscPitchPage()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('prog_c_osc_header_row')), findsOneWidget);
        expect(find.byKey(const ValueKey('prog_c_osc_ms_row')), findsOneWidget);

        editor.setActiveSubTab(1);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('prog_c_osc_pitch_row')), findsOneWidget);
      });
    }
  });

  group('SafeArea, Portrait Header/Filter/Mixer Overflow Fixes, Portrait 1-8/9-16 Split & Prog H. STEP SEQ SysEx', () {
    testWidgets('Portrait Header (3 rows) + Root SafeArea render with zero overflow on 360x800', (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const Kross2ControllerApp());
      await tester.pump(const Duration(milliseconds: 300));

      final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
      if (navigator.canPop()) {
        navigator.pop();
        await tester.pump(const Duration(milliseconds: 300));
      }

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('portrait_multiline_header')), findsOneWidget);
      expect(find.byKey(const ValueKey('app_root_safe_area')), findsOneWidget);
    });

    testWidgets('Prog D. Filter Overview & Combi A. Play Unified Monitor render with zero overflow on 360x800 & 800x1280', (tester) async {
      for (final size in const [Size(360, 800), Size(800, 1280)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final midi = Kross2MidiService();
        final editor = Kross2EditorState(midi);
        final db = VoiceDatabaseRepository();
        await tester.runAsync(() => db.load());

        // Prog D. Filter D1. Main (Filter 1 & 2 Overview: Filter 1 A, B & Filter 2 A, B)
        editor.setActivePage(EditorPageId.filter);
        editor.setActiveSubTab(0);
        await tester.pumpWidget(_wrapWithProviders(editor: editor, db: db, child: const FilterPage()));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        // Combi A. Play -> 16 Timbre Live Mixer with unified monitor panel
        await tester.pumpWidget(
          _wrapWithProviders(
            editor: editor,
            db: db,
            child: CombiPlayTab(editor: editor, subTabIndex: 0),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('combi_unified_mini_monitor')), findsOneWidget);
      }
    });

    testWidgets('Portrait splits Combi B. Timbre (all 5 tabs) & C. Key/Vel Zone into 1-8 and 9-16 with zero overflow', (tester) async {
      for (final size in const [Size(360, 800), Size(800, 1280)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final midi = Kross2MidiService();
        final editor = Kross2EditorState(midi);
        final db = VoiceDatabaseRepository();
        await tester.runAsync(() => db.load());

        // All 5 tabs of Combi B. Timbre
        for (int sub = 0; sub < 5; sub++) {
          await tester.pumpWidget(
            _wrapWithProviders(
              editor: editor,
              db: db,
              child: CombiTimbreParameterTab(editor: editor, subTabIndex: sub),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        expect(find.byKey(const ValueKey('timbre_matrix_block_1_8')), findsOneWidget);
        expect(find.byKey(const ValueKey('timbre_matrix_block_9_16')), findsOneWidget);

        // Combi C. Key/Vel Zone
        await tester.pumpWidget(
          _wrapWithProviders(
            editor: editor,
            db: db,
            child: CombiKeyVelZoneTab(editor: editor),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('combi_key_zone_block_1_8')), findsOneWidget);
        expect(find.byKey(const ValueKey('combi_key_zone_block_9_16')), findsOneWidget);
        expect(find.byKey(const ValueKey('combi_vel_zone_block_1_8')), findsOneWidget);
        expect(find.byKey(const ValueKey('combi_vel_zone_block_9_16')), findsOneWidget);
      }
    });

    testWidgets('Step Seq 1. Basic shows Length quick buttons (4, 8, 16, 32, 64) for Combi & Prog', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      final db = VoiceDatabaseRepository();
      await tester.runAsync(() => db.load());

      for (final isCombi in [true, false]) {
        await tester.pumpWidget(
          _wrapWithProviders(
            editor: editor,
            db: db,
            child: StepSeqPage(isCombi: isCombi),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('step_seq_length_quick_buttons')), findsOneWidget);

        for (final presetLen in const [4, 8, 16, 32, 64]) {
          expect(find.byKey(ValueKey('step_seq_len_btn_$presetLen')), findsOneWidget);
        }
        await tester.tap(find.byKey(const ValueKey('step_seq_len_btn_32')));
        await tester.pump();
        expect(editor.stepSeqFor(isCombi: isCombi).length, 32);

        await tester.tap(find.byKey(const ValueKey('step_seq_len_btn_64')));
        await tester.pump(const Duration(milliseconds: 400));
        expect(editor.stepSeqFor(isCombi: isCombi).length, 64);
      }
    });

    test('Prog H. STEP SEQ & Step 1-64 Tone Bitmask 18-byte SysEx TX & RX round-trip matches Kross 2 sniffing', () {
      // Exact TX packet verification against sniffed Kross 2 hardware frames
      expect(
        Kross2Protocol.progStepSeqMuteSysEx(0, play: true),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x09, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqProgramSysEx(0, 0x2BA),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x09, 0x00, 0x00, 0x00, 0x00, 0x00, 0x05, 0x3A, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqDetuneSysEx(0, 1),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x09, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqBus1SysEx(0, 0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x09, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqResolutionSysEx(0, 4),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x04, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqLengthSysEx(0, 17),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x05, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x11, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqStepsPerBeatSysEx(0, 0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x05, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqModVelocitySysEx(0, 1),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x03, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqModSwingSysEx(0, 1),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x03, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqModAccentSysEx(0, 33),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x03, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x21, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqSoloSysEx(0, true),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x01, 0x00, 0x12, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqToneGroupSysEx(0, 0, 1),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x05, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqToneInstrumentSysEx(0, 0, 0x60),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x05, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x60, 0xF7]),
      );

      // Step 1, 34, 35 (7-bit rollover), and 64 bitmasks
      expect(
        Kross2Protocol.progStepSeqStepBitmaskSysEx(0, 0, 0x00),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x05, 0x00, 0x1B, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqStepBitmaskSysEx(0, 33, 0x01),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x05, 0x00, 0x7E, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqStepBitmaskSysEx(0, 34, 0x01),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x05, 0x01, 0x01, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.progStepSeqStepBitmaskSysEx(0, 63, 0x09),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x05, 0x01, 0x58, 0x00, 0x00, 0x00, 0x00, 0x09, 0xF7]),
      );

      // RX round-trip into Kross2EditorState.progStepSeq
      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      addTearDown(() {
        editor.dispose();
        midi.dispose();
      });

      editor.processIncomingMidiForTest(Kross2Protocol.progStepSeqDetuneSysEx(0, -12));
      expect(editor.progStepSeq.detune, -12);

      editor.processIncomingMidiForTest(Kross2Protocol.progStepSeqBus1SysEx(0, 2));
      expect(editor.progStepSeq.bus1, 'IFX2');

      editor.processIncomingMidiForTest(Kross2Protocol.progStepSeqResolutionSysEx(0, 4));
      expect(editor.progStepSeq.resolution, '1/12');

      editor.processIncomingMidiForTest(Kross2Protocol.progStepSeqLengthSysEx(0, 32));
      expect(editor.progStepSeq.length, 32);

      editor.processIncomingMidiForTest(Kross2Protocol.progStepSeqModSwingSysEx(0, -25));
      expect(editor.progStepSeq.swing, -25);

      editor.processIncomingMidiForTest(Kross2Protocol.progStepSeqModAccentSysEx(0, 99));
      expect(editor.progStepSeq.accent, 99);

      editor.processIncomingMidiForTest(Kross2Protocol.progStepSeqSoloSysEx(0, true));
      expect(editor.progStepSeq.tones[0].solo, isTrue);

      editor.processIncomingMidiForTest(Kross2Protocol.progStepSeqStepBitmaskSysEx(0, 63, 0x09));
      expect(editor.progStepSeq.stepBitmask(63), 0x09);
    });
  });

  group('Gyroscope Auto-Lock, Reaper 1-Screen 16ch Mixer (Combi & SEQ), & SEQ Unified A-G Navigation', () {
    testWidgets('Gyroscope locks active orientation on ON, shows lock badge, and restores on OFF & dispose', (tester) async {
      final recordedOrientationCalls = <List<String>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemChrome.setPreferredOrientations') {
          recordedOrientationCalls.add(List<String>.from(call.arguments as List));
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

      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      editor.setGyroSimulationMode(true);
      // Buka panel gyro di PerformanceToolsDock
      editor.toggleCollapse('gyro_panel', defaultCollapsed: true);
      final db = VoiceDatabaseRepository();
      await tester.runAsync(() => db.load());
      addTearDown(() {
        editor.dispose();
        midi.dispose();
      });

      await tester.pumpWidget(
        _wrapWithProviders(
          editor: editor,
          db: db,
          child: const Align(
            alignment: Alignment.bottomCenter,
            child: PerformanceToolsDock(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('gyro_orientation_lock_badge')), findsNothing);

      // Nyalakan Gyro di Landscape -> harus mengunci ke landscapeLeft & landscapeRight
      await tester.tap(find.byKey(const ValueKey('gyro_enable_chip')));
      await tester.pumpAndSettle();
      expect(editor.gyroEnabled, isTrue);
      expect(find.byKey(const ValueKey('gyro_orientation_lock_badge')), findsOneWidget);
      expect(recordedOrientationCalls, isNotEmpty);
      expect(
        recordedOrientationCalls.last,
        containsAll(['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight']),
      );
      expect(recordedOrientationCalls.last.length, 2);

      // Matikan Gyro -> harus mengembalikan semua orientasi (4 nilai)
      await tester.tap(find.byKey(const ValueKey('gyro_enable_chip')));
      await tester.pumpAndSettle();
      expect(editor.gyroEnabled, isFalse);
      expect(find.byKey(const ValueKey('gyro_orientation_lock_badge')), findsNothing);
      expect(recordedOrientationCalls.last.length, DeviceOrientation.values.length);

      // Uji Portrait: nyalakan lagi lalu dispose halaman -> harus auto-unlock
      tester.view.physicalSize = const Size(360, 800);
      await tester.pumpWidget(
        _wrapWithProviders(
          editor: editor,
          db: db,
          child: const Align(
            alignment: Alignment.bottomCenter,
            child: PerformanceToolsDock(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('gyro_enable_chip')));
      await tester.pumpAndSettle();
      expect(
        recordedOrientationCalls.last,
        containsAll(['DeviceOrientation.portraitUp', 'DeviceOrientation.portraitDown']),
      );

      // Unmount / keluar halaman -> dispose harus mengembalikan DeviceOrientation.values
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      expect(recordedOrientationCalls.last.length, DeviceOrientation.values.length);
    });

    testWidgets('Combi 16 Timbre Live Mixer fits all 16 Reaper channels on 1 screen in Phone & Tablet Landscape with M/S beside fader', (tester) async {
      for (final size in const [Size(800, 360), Size(1280, 800), Size(1280, 720)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final midi = Kross2MidiService();
        final editor = Kross2EditorState(midi);
        final db = VoiceDatabaseRepository();
        await tester.runAsync(() => db.load());
        addTearDown(() {
          editor.dispose();
          midi.dispose();
        });

        await tester.pumpWidget(
          _wrapWithProviders(
            editor: editor,
            db: db,
            child: const CombiModePage(),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'No overflow at $size');
        expect(find.byKey(const ValueKey('combi_reaper_16ch_row')), findsOneWidget);

        // Semua 16 channel harus langsung tampil dalam 1 layar
        for (int ch = 1; ch <= 16; ch++) {
          expect(find.byKey(ValueKey('combi_mixer_ch_$ch')), findsOneWidget);
        }

        // Pastikan tombol Mute & Solo berada di samping kanan fader (ala Reaper)
        final faderRect = tester.getRect(find.byKey(const ValueKey('combi_fader_ch_1')));
        final muteRect = tester.getRect(find.byKey(const ValueKey('combi_mute_btn_ch_1')));
        final soloRect = tester.getRect(find.byKey(const ValueKey('combi_solo_btn_ch_1')));
        final padRect = tester.getRect(find.byKey(const ValueKey('combi_pad_sampler_btn_ch_1')));
        final stepRect = tester.getRect(find.byKey(const ValueKey('combi_step_btn_ch_1')));
        expect(muteRect.left, greaterThanOrEqualTo(faderRect.right - 1.0));
        expect(soloRect.left, greaterThanOrEqualTo(faderRect.right - 1.0));
        expect(padRect.left, greaterThanOrEqualTo(faderRect.right - 1.0));
        expect(stepRect.left, greaterThanOrEqualTo(faderRect.right - 1.0));
      }
    });

    testWidgets('SEQ has unified A-G navigation (A1..A3) and A1. Track Mixer uses 1-screen Reaper layout with state isolated from COMBI', (tester) async {
      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      final db = VoiceDatabaseRepository();
      await tester.runAsync(() => db.load());
      addTearDown(() {
        editor.dispose();
        midi.dispose();
      });

      // 1. Uji isolasi state SEQ vs COMBI
      final combiOrigVol = editor.combiTimbres[0].volume;
      final combiOrigProg = editor.combiTimbres[0].programName;
      final combiOrigMuted = editor.combiTimbres[0].muted;

      editor.updateSeqMixerTrack(
        0,
        volume: 42,
        pan: 100,
        muted: true,
        solo: true,
        padSamplerOn: true,
        stepSeqOn: true,
      );
      editor.selectSeqTrackProgram(
        0,
        bankCode: 'C005',
        programName: 'SEQ Lead Synth',
        category: 'SYNTH',
        msb: 63,
        lsb: 2,
        pc: 5,
      );

      expect(editor.seqMixerTracks[0].volume, 42);
      expect(editor.seqMixerTracks[0].pan, 100);
      expect(editor.seqMixerTracks[0].muted, isTrue);
      expect(editor.seqMixerTracks[0].programName, 'SEQ Lead Synth');
      // COMBI tidak berubah sama sekali
      expect(editor.combiTimbres[0].volume, combiOrigVol);
      expect(editor.combiTimbres[0].programName, combiOrigProg);
      expect(editor.combiTimbres[0].muted, combiOrigMuted);
      expect(editor.combiTimbres[0].padSamplerOn, isFalse);

      // Kembalikan padSamplerOn ke false agar program button tampil untuk uji UI
      editor.updateSeqMixerTrack(0, padSamplerOn: false);

      // 2. Uji UI Landscape 1-layar (Phone Landscape 800x360 & Tablet Landscape 1280x800) + Portrait 360x800
      for (final size in const [Size(800, 360), Size(1280, 800), Size(360, 800)]) {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(
          _wrapWithProviders(
            editor: editor,
            db: db,
            child: const SeqModePage(),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'SEQ A1 no overflow at $size');
        expect(find.byKey(const ValueKey('seq_unified_nav_bar')), findsOneWidget);

        // Cek seluruh tab utama A..G dan sub-tab A1..A3
        expect(find.text('A. Play'), findsOneWidget);
        expect(find.text('A1. Track Mixer'), findsOneWidget);
        expect(find.text('A2. Loop / Pattern'), findsOneWidget);
        expect(find.text('A3. Realtime Controls'), findsOneWidget);
        expect(find.text('B. Track Edit / Event'), findsOneWidget);
        expect(find.text('C. Key / Vel Zone'), findsOneWidget);
        expect(find.text('D. Drum Track'), findsOneWidget);
        expect(find.text('E. Step'), findsOneWidget);
        expect(find.text('F. IFX'), findsOneWidget);
        expect(find.text('G. MFX'), findsOneWidget);

        if (size.width >= 680 && size.width > size.height) {
          expect(find.byKey(const ValueKey('seq_reaper_16ch_row')), findsOneWidget);
          for (int tr = 1; tr <= 16; tr++) {
            expect(find.byKey(ValueKey('seq_mixer_ch_$tr')), findsOneWidget);
          }
        } else {
          expect(find.byKey(const ValueKey('seq_reaper_portrait_grid')), findsOneWidget);
        }
      }

      // 3. Uji navigasi ke tab A2, A3, B, C, D, E, F, G di 1280x800
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpWidget(
        _wrapWithProviders(
          editor: editor,
          db: db,
          child: const SeqModePage(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('seq_sub_tab_0_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('seq_loop_pattern_tab')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('seq_sub_tab_0_2')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      for (int m = 1; m <= 6; m++) {
        await tester.ensureVisible(find.byKey(ValueKey('seq_main_tab_$m')));
        await tester.tap(find.byKey(ValueKey('seq_main_tab_$m')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'SEQ main tab $m should render cleanly');
      }

      // Bersihkan pending throttle timers dari updateSeqMixerTrack
      await tester.pump(const Duration(milliseconds: 400));
    });
  });
}

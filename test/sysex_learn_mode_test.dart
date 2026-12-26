import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:kross2_controller/core/diagnostics/kross2_diagnostic_service.dart';
import 'package:kross2_controller/core/kross2/kross2_protocol.dart';
import 'package:kross2_controller/core/midi/kross2_midi_service.dart';
import 'package:kross2_controller/state/kross2_editor_state.dart';
import 'package:kross2_controller/ui/widgets/diagnostic_dialog.dart';
import 'package:kross2_controller/ui/widgets/diagnostic_overlay.dart';

void main() {
  group('Diagnosis SysEx/CC Learn Mode', () {
    setUp(() {
      final diag = Kross2DiagnosticService.instance;
      diag.closeOverlay(stopLearn: true);
      diag.clearAllLearnRows();
      diag.clearMidiLogs();
      diag.setLearnAutoNext(true);
    });

    tearDown(() {
      final diag = Kross2DiagnosticService.instance;
      diag.closeOverlay(stopLearn: true);
      diag.clearAllLearnRows();
      diag.stopLearnListening();
    });

    test('LearnCapturedPacket decodes 18B SysEx, 17B SysEx, signed negative values, and MIDI CC while ignoring noise', () {
      // 18-byte KORG 0x41 positive (S01 EQ Trim = 100 / 0x64)
      final sysex18Pos = Uint8List.fromList([
        0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41,
        0x02, 0x00, 0x0B, 0x00, 0x03,
        0x00, 0x00, 0x00, 0x00, 0x64, 0xF7,
      ]);
      final p18 = LearnCapturedPacket.tryParse(sysex18Pos);
      expect(p18, isNotNull);
      expect(p18!.kind, 'SysEx');
      expect(p18.packetLength, 18);
      expect(p18.protocolTag, 'SysEx 41:18B');
      expect(p18.groupHex, '02 00 0B 00');
      expect(p18.indexHex, '03');
      expect(p18.sampleValueDec, 100);
      expect(p18.sampleValueHex, '0x64');
      expect(p18.rawHex, 'F0 42 30 00 01 49 41 02 00 0B 00 03 00 00 00 00 64 F7');

      // 18-byte KORG 0x41 negative (-5 = 0F 7F 7F 7F 7B)
      final sysex18Neg = Kross2Protocol.fxSlotParamSysEx(
        0,
        isMfx: false,
        slotIndex: 0,
        paramIndex: 0x04,
        value: -5,
      );
      final pNeg = LearnCapturedPacket.tryParse(sysex18Neg);
      expect(pNeg, isNotNull);
      expect(pNeg!.packetLength, 18);
      expect(pNeg.sampleValueDec, -5);
      expect(pNeg.sampleValueHex, '-0x05');

      // 17-byte KORG 0x41 (4-byte value: IFX1 Pan = 65 / 0x41)
      final sysex17 = Uint8List.fromList([
        0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41,
        0x02, 0x00, 0x0A, 0x00, 0x0A,
        0x00, 0x00, 0x00, 0x41, 0xF7,
      ]);
      final p17 = LearnCapturedPacket.tryParse(sysex17);
      expect(p17, isNotNull);
      expect(p17!.packetLength, 17);
      expect(p17.protocolTag, 'SysEx 41:17B');
      expect(p17.groupHex, '02 00 0A 00');
      expect(p17.indexHex, '0A');
      expect(p17.sampleValueDec, 65);
      expect(p17.sampleValueHex, '0x41');

      // MIDI CC (Ch 1, CC#93 = 127)
      final ccMsg = Uint8List.fromList([0xB0, 93, 127]);
      final pCc = LearnCapturedPacket.tryParse(ccMsg);
      expect(pCc, isNotNull);
      expect(pCc!.kind, 'CC');
      expect(pCc.packetLength, 3);
      expect(pCc.groupHex, 'Ch 1');
      expect(pCc.indexHex, 'CC#93 (5D)');
      expect(pCc.sampleValueDec, 127);
      expect(pCc.sampleValueHex, '0x7F');
      expect(pCc.rawHex, 'B0 5D 7F');

      // Noise packets ignored (Note On, Clock, Device Inquiry, KORG Error 0x24)
      expect(LearnCapturedPacket.tryParse(Uint8List.fromList([0x90, 60, 100])), isNull);
      expect(LearnCapturedPacket.tryParse(Uint8List.fromList([0xF8])), isNull);
      expect(LearnCapturedPacket.tryParse(Uint8List.fromList([0xF0, 0x7E, 0x7F, 0x06, 0x01, 0xF7])), isNull);
      expect(
        LearnCapturedPacket.tryParse(Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x24, 0xF7])),
        isNull,
      );
    });

    test('Kross2DiagnosticService Learn Mode auto-next, single-shot stop, Markdown Prompt & JSON export', () {
      final diag = Kross2DiagnosticService.instance;
      diag.loadEffectLearnQueue(
        slotName: 'IFX1',
        isMfx: false,
        slotIndex: 0,
        effectTypeId: 3, // S03: Stereo Limiter (18 params)
        startFirst: true,
      );
      expect(diag.learnRows.length, 18);
      expect(diag.isLearnListening, isTrue);
      expect(diag.activeLearnRowId, diag.learnRows[0].id);

      // Noise Note On does NOT stop listening or capture
      diag.logMidiRx(Uint8List.fromList([0x90, 64, 90]));
      expect(diag.learnRows[0].isCaptured, isFalse);
      expect(diag.activeLearnRowId, diag.learnRows[0].id);

      // First valid RX SysEx captures row 0 & auto-advances to row 1 (Auto-Next ON)
      diag.logMidiRx(
        Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: 0x00, value: 1),
      );
      expect(diag.learnRows[0].isCaptured, isTrue);
      expect(diag.learnRows[0].captured!.indexHex, '00');
      expect(diag.learnRows[0].captured!.sampleValueDec, 1);
      expect(diag.activeLearnRowId, diag.learnRows[1].id);

      // Disable Auto-Next -> capturing row 1 stops listening immediately
      diag.setLearnAutoNext(false);
      diag.logMidiRx(
        Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: 0x01, value: 51),
      );
      expect(diag.learnRows[1].isCaptured, isTrue);
      expect(diag.learnRows[1].captured!.sampleValueDec, 51);
      expect(diag.isLearnListening, isFalse);
      expect(diag.learnCapturedCount, 2);

      // Markdown Prompt matches prompt_prog_fx.md style
      final md = diag.generateLearnMarkdownPrompt();
      expect(md, contains('17-1 IFX1 (S03 Stereo Limiter): Envelope Select'));
      expect(md, contains('17-1 IFX1 (S03 Stereo Limiter): FX Control Trim'));
      expect(md, contains('SysEx `41:18B`, Grup `02 00 0B 00`, Index `00`, Sample Val: `1` / `0x01`'));
      expect(md, contains('SysEx `41:18B`, Grup `02 00 0B 00`, Index `01`, Sample Val: `51` / `0x33`'));

      // JSON export parses cleanly
      final decoded = jsonDecode(diag.generateLearnJson()) as Map<String, dynamic>;
      expect(decoded['captured_count'], 2);
      expect((decoded['captures'] as List).length, 18);
      expect((decoded['captures'] as List)[0]['captured']['group'], '02 00 0B 00');
    });

    test('Learn Mode is passive and does not interfere with Kross2EditorState RX listeners', () {
      final midi = Kross2MidiService();
      final state = Kross2EditorState(midi);
      final diag = Kross2DiagnosticService.instance;
      addTearDown(() {
        state.dispose();
        midi.dispose();
      });

      diag.addLearnRow(paramName: 'IFX1 Pan', sectionPrefix: '16-3 IFX1', startListening: true);
      final pkt = Kross2Protocol.ifxPanSysEx(0, 0, 95);
      diag.logMidiRx(pkt);
      state.processIncomingMidiForTest(pkt);

      expect(diag.learnRows.first.captured?.sampleValueDec, 95);
      expect(state.ifxSlots[0].pan, 95);
    });

    testWidgets('DiagnosticDialog Learn tab loads S03 queue, toggles LEARN, captures RX, and clears cleanly',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final midi = Kross2MidiService();
      final state = Kross2EditorState(midi);
      final diag = Kross2DiagnosticService.instance;
      addTearDown(() {
        state.dispose();
        midi.dispose();
      });

      // Set IFX1 to S03: Stereo Limiter
      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 3));

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<Kross2DiagnosticService>.value(value: diag),
            ChangeNotifierProvider<Kross2MidiService>.value(value: midi),
            ChangeNotifierProvider<Kross2EditorState>.value(value: state),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DiagnosticDialog(initialTabIndex: 1),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2. SysEx/CC Learn'), findsOneWidget);
      expect(find.text('Muat IFX1 (S03)'), findsOneWidget);

      // Load S03 queue (18 params)
      await tester.tap(find.text('Muat IFX1 (S03)'));
      await tester.pumpAndSettle();
      expect(find.text('Envelope Select'), findsOneWidget);
      expect(find.text('FX Control Trim'), findsOneWidget);

      // Tap LEARN on first row
      final firstRowId = diag.learnRows.first.id;
      await tester.tap(find.byKey(ValueKey('learn_btn_$firstRowId')));
      await tester.pumpAndSettle();
      expect(find.text('LISTENING'), findsOneWidget);
      expect(find.textContaining('LISTENING RX -> "Envelope Select"'), findsOneWidget);

      // Simulate RX SysEx from Korg Kross 2
      diag.logMidiRx(
        Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: 0x00, value: 1),
      );
      await tester.pumpAndSettle();

      // Captured metadata visible & Auto-Next advanced listening to FX Control Trim
      expect(find.textContaining('18-byte (SysEx 41:18B)'), findsOneWidget);
      expect(find.textContaining('Grup: 02 00 0B 00'), findsOneWidget);
      expect(find.textContaining('Index: 00'), findsOneWidget);
      expect(find.textContaining('Val: 1 (0x01)'), findsOneWidget);
      expect(find.textContaining('LISTENING RX -> "FX Control Trim"'), findsOneWidget);

      // Clear all rows cleanly
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(diag.learnRows, isEmpty);
      expect(diag.isLearnListening, isFalse);
    });

    testWidgets('Desktop Pin/Float & Split modes keep main app operable, support drag/collapse, and share single RX stream',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final midi = Kross2MidiService();
      final state = Kross2EditorState(midi);
      final diag = Kross2DiagnosticService.instance;
      addTearDown(() {
        state.dispose();
        midi.dispose();
      });

      int mainAppTaps = 0;

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<Kross2DiagnosticService>.value(value: diag),
            ChangeNotifierProvider<Kross2MidiService>.value(value: midi),
            ChangeNotifierProvider<Kross2EditorState>.value(value: state),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: DiagnosticWorkspaceOverlayHost(
                child: Builder(
                  builder: (ctx) => Align(
                    alignment: Alignment.topLeft,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ElevatedButton(
                            key: const ValueKey('main_prog_ifx_btn'),
                            onPressed: () => mainAppTaps++,
                            child: const Text('Main Prog IFX Action'),
                          ),
                          ElevatedButton(
                            key: const ValueKey('open_diag_dialog_btn'),
                            onPressed: () => showDialog<void>(
                              context: ctx,
                              builder: (_) => const DiagnosticDialog(initialTabIndex: 1),
                            ),
                            child: const Text('Open Diagnosis'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Open full DiagnosticDialog, start Learn on S03, then tap Pin / Float
      diag.loadEffectLearnQueue(
        slotName: 'IFX1',
        isMfx: false,
        slotIndex: 0,
        effectTypeId: 3,
        startFirst: true,
      );
      await tester.tap(find.byKey(const ValueKey('open_diag_dialog_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('diag_pin_float_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('diag_pin_split_btn')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('diag_pin_float_btn')));
      await tester.pumpAndSettle();

      // Full dialog dismissed -> Floating Overlay active, Learn STILL listening!
      expect(find.byType(DiagnosticDialog), findsNothing);
      expect(find.byKey(const ValueKey('diag_floating_panel')), findsOneWidget);
      expect(diag.isLearnListening, isTrue);

      // User can still operate main app while Floating Diagnosis is open
      await tester.tap(find.byKey(const ValueKey('main_prog_ifx_btn')));
      await tester.pumpAndSettle();
      expect(mainAppTaps, 1);

      // Drag floating header updates position
      await tester.drag(find.byKey(const ValueKey('diag_floating_drag_header')), const Offset(-60, 40));
      await tester.pumpAndSettle();
      expect(diag.floatingOffset, isNotNull);

      // Collapse floating overlay -> shows compact collapsed bar -> uncollapse
      await tester.tap(find.byKey(const ValueKey('diag_collapse_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('diag_collapsed_floating_bar')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('diag_uncollapse_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('diag_floating_console_body')), findsOneWidget);

      // Switch to Split Side Panel -> main app still operable + single RX stream captures live
      await tester.tap(find.byKey(const ValueKey('diag_switch_to_split_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('diag_docked_side_panel')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('main_prog_ifx_btn')));
      await tester.pumpAndSettle();
      expect(mainAppTaps, 2);

      diag.logMidiRx(
        Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: 0x00, value: 1),
      );
      await tester.pumpAndSettle();
      expect(diag.learnCapturedCount, 1);
      expect(diag.learnRows.first.captured?.indexHex, '00');

      // Expand back to Full Dialog without dropping Learn listening
      await tester.tap(find.byKey(const ValueKey('diag_expand_full_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(DiagnosticDialog), findsOneWidget);
      expect(diag.isOverlayOpen, isFalse);
      expect(diag.isLearnListening, isTrue);
    });

    testWidgets('Mobile small screen renders Compact Mini-Bar with LEARN, Last RX Hex, Expand & Close',
        (tester) async {
      tester.view.physicalSize = const Size(412, 840);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final midi = Kross2MidiService();
      final state = Kross2EditorState(midi);
      final diag = Kross2DiagnosticService.instance;
      addTearDown(() {
        state.dispose();
        midi.dispose();
      });

      diag.pinAsFloating(tabIndex: 1);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<Kross2DiagnosticService>.value(value: diag),
            ChangeNotifierProvider<Kross2MidiService>.value(value: midi),
            ChangeNotifierProvider<Kross2EditorState>.value(value: state),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DiagnosticWorkspaceOverlayHost(
                child: Center(child: Text('Main Mobile Editor')),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Compact mini-bar shown on small screen (not desktop floating/split panels)
      expect(find.byKey(const ValueKey('diag_mobile_mini_bar')), findsOneWidget);
      expect(find.byKey(const ValueKey('diag_floating_panel')), findsNothing);
      expect(find.byKey(const ValueKey('diag_docked_side_panel')), findsNothing);
      expect(find.text('Main Mobile Editor'), findsOneWidget);

      // Tap LEARN on mini-bar -> starts listening & creates Param #1
      await tester.tap(find.byKey(const ValueKey('diag_mobile_learn_btn')));
      await tester.pumpAndSettle();
      expect(diag.isLearnListening, isTrue);
      expect(find.text('LISTENING'), findsOneWidget);

      // Inject RX SysEx -> mini-bar updates Last RX Hex live
      final pkt = Kross2Protocol.ifxPanSysEx(0, 0, 65);
      diag.logMidiRx(pkt);
      await tester.pumpAndSettle();
      expect(find.textContaining('F0 42 30 00 01 49 41 02 00 0A 00 0A'), findsOneWidget);
      expect(diag.learnCapturedCount, 1);

      // Close mini-bar cleanly
      await tester.tap(find.byKey(const ValueKey('diag_mobile_close_btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('diag_mobile_mini_bar')), findsNothing);
      expect(diag.isOverlayOpen, isFalse);
    });
  });
}

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:kross2_controller/core/diagnostics/kross2_diagnostic_service.dart';
import 'package:kross2_controller/core/kross2/kross2_effects_catalog.dart';
import 'package:kross2_controller/core/kross2/kross2_menu_mapper.dart';
import 'package:kross2_controller/core/kross2/kross2_protocol.dart';
import 'package:kross2_controller/core/midi/kross2_midi_service.dart';
import 'package:kross2_controller/core/midi/step_seq_midi_codec.dart';
import 'package:kross2_controller/data/repositories/voice_database_repository.dart';
import 'package:kross2_controller/services/custom_mapping_service.dart';
import 'package:kross2_controller/state/kross2_editor_state.dart';
import 'package:kross2_controller/ui/panels/combi_seq_pages.dart';
import 'package:kross2_controller/ui/panels/deep_edit_pages.dart';
import 'package:kross2_controller/ui/panels/play_page.dart';
import 'package:kross2_controller/ui/widgets/browse_prog_dialog.dart';
import 'package:kross2_controller/ui/widgets/diagnostic_dialog.dart';

Widget _wrapCombiApp({
  required Kross2MidiService midi,
  required Kross2EditorState editor,
  required VoiceDatabaseRepository db,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<Kross2DiagnosticService>.value(
        value: Kross2DiagnosticService.instance,
      ),
      ChangeNotifierProvider<Kross2MidiService>.value(value: midi),
      ChangeNotifierProvider<Kross2EditorState>.value(value: editor),
      ChangeNotifierProvider<VoiceDatabaseRepository>.value(value: db),
    ],
    child: const MaterialApp(
      home: Scaffold(
        body: CombiModePage(),
      ),
    ),
  );
}

void main() {
  group('Menu Combi Redesign, Sticky Matrix Table, Scan Zone & Sniffed SysEx TX/RX', () {
    test('Catalog exposes Combi Scale (up to User All Notes Scale 15) and exact Arp Resolution order 1/48..1/4', () {
      expect(Kross2Catalog.combiScaleTypes.first, 'Equal Temperament');
      expect(Kross2Catalog.combiScaleTypes, contains('Pythagoras'));
      expect(Kross2Catalog.combiScaleTypes, contains('Slendro'));
      expect(Kross2Catalog.combiScaleTypes, contains('Pelog'));
      expect(Kross2Catalog.combiScaleTypes.last, 'User All Notes Scale 15');

      expect(
        Kross2Catalog.combiArpResolutions,
        const ['1/48', '1/32', '1/24', '1/16', '1/12', '1/8', '1/6', '1/4'],
      );
    });

    test('Diagnosis Learn catalog includes Run 1-16 and categorized presets (PROG/COMBI/ARP/AUDIO/CTRL/IFX/MFX/GLOBAL)', () {
      final diag = Kross2DiagnosticService.instance;
      diag.clearAllLearnRows();

      expect(
        Kross2DiagnosticService.learnPresetCategories,
        containsAll(['ALL', 'PROG', 'COMBI', 'ARP', 'AUDIO/CTRL', 'IFX/MFX', 'GLOBAL']),
      );

      diag.loadRoutingLearnPreset('combi_arp_run');
      expect(diag.learnContextTitle, contains('Run 1–16'));
      expect(diag.learnRows.length, 16);

      diag.loadRoutingLearnPreset('combi_audio_ctrl');
      expect(diag.learnContextTitle, contains('Audio / Controller'));
      expect(diag.learnRows.any((r) => r.paramName.contains('LINE Pan')), isTrue);
      expect(diag.learnRows.any((r) => r.paramName.contains('Octave')), isTrue);

      diag.loadRoutingLearnPreset('combi_realtime');
      expect(diag.learnContextTitle, contains('Realtime Controls'));
      expect(diag.learnRows.length, greaterThanOrEqualTo(12));

      // Menu Combi -> B. Timbre sub-tabs
      diag.loadRoutingLearnPreset('combi_b_tone_adjust');
      expect(
        diag.learnRows.map((r) => r.paramName),
        containsAll(['Tone Vel. Intensity', 'EG Decay', 'EG Sustain', 'EG Release']),
      );
      diag.loadRoutingLearnPreset('combi_b_midi_osc');
      expect(
        diag.learnRows.map((r) => r.paramName),
        containsAll(['Bank MSB', 'Bank LSB', 'Force OSC Mode', 'OSC Select']),
      );
      diag.loadRoutingLearnPreset('combi_b_pitch_other');
      expect(
        diag.learnRows.map((r) => r.paramName),
        containsAll(['Transpose', 'Detune', 'Bend Range']),
      );
      diag.loadRoutingLearnPreset('combi_b_delay');
      expect(
        diag.learnRows.map((r) => r.paramName),
        containsAll(['Tempo Sync', 'Base Note', 'Note Times']),
      );
      diag.loadRoutingLearnPreset('combi_midi_filter');
      expect(
        diag.learnRows.map((r) => r.paramName),
        containsAll([
          'After Touch',
          'Damper',
          'Portamento SW',
          'Pitch Bend',
          'JS / AMS',
          'Foot Pedal',
          'Foot Switch',
          'Other CC',
        ]),
      );

      // Menu Combi -> Tab C..G
      for (final presetId in const [
        'combi_c_key_vel',
        'combi_d_drum_track',
        'combi_e_step',
        'combi_f_ifx',
        'combi_g_mfx',
      ]) {
        diag.loadRoutingLearnPreset(presetId);
        expect(diag.learnRows, isNotEmpty, reason: 'Preset $presetId should have rows');
      }

      diag.clearAllLearnRows();
    });

    test('Exact sniffed 18-byte SysEx TX & real-time RX sync for Combi Mixer, Arp, Audio/Controller & Realtime Controls', () {
      // --- Combi A. Play — Timbre Mixer exact bytes ---
      final t1Status = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      );
      final t1Prog = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x00, 0x00, 0x00, 0x00, 0x06, 0x32, 0xF7],
      );
      final t1Vol = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x7F, 0xF7],
      );
      final t1Pan = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x41, 0xF7],
      );
      final t1MuteOff = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x21, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7],
      );
      final t1SoloOn = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x22, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      );
      final padSamplerOn = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x01, 0x00, 0x0F, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      );
      final stepSeqOn = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x01, 0x00, 0x0E, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      );

      expect(Kross2Protocol.combiTimbreStatusSysEx(0, 0, 1), t1Status);
      expect(Kross2Protocol.combiTimbreProgramSelectSysEx(0, 0, 818), t1Prog);
      expect(Kross2Protocol.combiTimbreVolumeSysEx(0, 0, 127), t1Vol);
      expect(Kross2Protocol.combiTimbrePanSysEx(0, 0, 65), t1Pan);
      expect(Kross2Protocol.combiTimbreMuteSysEx(0, 0, false), t1MuteOff);
      expect(Kross2Protocol.combiTimbreSoloSysEx(0, 0, true), t1SoloOn);
      expect(Kross2Protocol.combiPadSamplerOnOffSysEx(0, true), padSamplerOn);
      expect(Kross2Protocol.combiStepSeqOnOffSysEx(0, true), stepSeqOn);

      // --- Combi A. Play — Arp A & B + negative signed 5-byte Gate (-61 = 0F 7F 7F 7F 43) ---
      final arpGateNeg61 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x02, 0x00, 0x02, 0x0F, 0x7F, 0x7F, 0x7F, 0x43, 0xF7],
      );
      final combiTempo67 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x34, 0x2C, 0xF7],
      );
      expect(Kross2Protocol.combiArpGateSysEx(0, -61), arpGateNeg61);
      expect(Kross2Protocol.combiTempoChangeSysEx(0, 67.00), combiTempo67);

      // --- Combi A. Play — Audio / Controller exact bytes ---
      final useGlobalOff = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x01, 0x00, 0x0C, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7],
      );
      final activeLine = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x01, 0x00, 0x0D, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7],
      );
      final lineMute = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x22, 0x00, 0x05, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      );
      final lineLvl = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x22, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x7F, 0xF7],
      );
      final lineBus1 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x22, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      );
      final lineFxCtrl2 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x22, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x02, 0xF7],
      );
      final micPan63 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x23, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x3F, 0xF7],
      );
      final micSend2Val44 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x23, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x2C, 0xF7],
      );
      final sw1Assign3 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x01, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x03, 0xF7],
      );
      final rtInsertFx14 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x1A, 0x00, 0x11, 0x00, 0x00, 0x00, 0x00, 0x0E, 0xF7],
      );
      final rtMfx2Rev52 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x21, 0x00, 0x07, 0x00, 0x00, 0x00, 0x00, 0x34, 0xF7],
      );
      final rt4fOctaveOn = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x4F, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      );
      final rt4fGain37 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x4F, 0x00, 0x00, 0x00, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x25, 0xF7],
      );

      expect(Kross2Protocol.combiAudioInUseGlobalSysEx(0, false), useGlobalOff);
      expect(Kross2Protocol.combiAudioInSelectSysEx(0, isMic: false), activeLine);
      expect(Kross2Protocol.combiAudioInLineMuteSysEx(0, play: false), lineMute);
      expect(Kross2Protocol.combiAudioInLineLevelSysEx(0, 127), lineLvl);
      expect(Kross2Protocol.combiAudioInLineBusSelectSysEx(0, 1), lineBus1);
      expect(Kross2Protocol.combiAudioInLineFxCtrlBusSysEx(0, 2), lineFxCtrl2);
      expect(Kross2Protocol.combiAudioInMicPanSysEx(0, 63), micPan63);
      expect(Kross2Protocol.combiAudioInMicSend2SysEx(0, 44), micSend2Val44);
      expect(Kross2Protocol.combiSw1AssignSysEx(0, 3), sw1Assign3);
      expect(Kross2Protocol.combiRtInsertFxLevelSysEx(0, 14), rtInsertFx14);
      expect(Kross2Protocol.combiRtMfx2ReverbLevelSysEx(0, 52), rtMfx2Rev52);
      expect(Kross2Protocol.combiRealtimeStatus18SysEx(0, 0x01, 1), rt4fOctaveOn);
      expect(Kross2Protocol.combiRealtimeStatus18SysEx(0, 0x06, 37), rt4fGain37);

      // --- Real-time RX sync into Kross2EditorState ---
      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      addTearDown(() {
        editor.dispose();
        midi.dispose();
      });

      editor.processIncomingMidiForTest(useGlobalOff);
      editor.processIncomingMidiForTest(lineMute);
      editor.processIncomingMidiForTest(lineLvl);
      editor.processIncomingMidiForTest(lineBus1);
      editor.processIncomingMidiForTest(lineFxCtrl2);
      editor.processIncomingMidiForTest(micPan63);
      editor.processIncomingMidiForTest(micSend2Val44);
      editor.processIncomingMidiForTest(sw1Assign3);
      editor.processIncomingMidiForTest(rtInsertFx14);
      editor.processIncomingMidiForTest(rtMfx2Rev52);
      editor.processIncomingMidiForTest(rt4fOctaveOn);
      editor.processIncomingMidiForTest(rt4fGain37);
      editor.processIncomingMidiForTest(combiTempo67);
      editor.processIncomingMidiForTest(arpGateNeg61);

      expect(editor.useGlobalAudioIn, isFalse);
      expect(editor.linePlay, isFalse);
      expect(editor.lineLevel, 127);
      expect(editor.lineBus, Kross2Protocol.audioInBusOptions[1]);
      expect(editor.lineFxCtrlBus, Kross2Protocol.audioInFxCtrlOptions[2]);
      expect(editor.micPan, 63);
      expect(editor.micSend2, 44);
      expect(editor.rtAudioMfx2Reverb, 44);
      expect(editor.sw1AssignIndex, 3);
      expect(editor.rtInsertFx, 14);
      expect(editor.rtMfx2Reverb, 52);
      expect(editor.rtOctaveOn, isTrue);
      expect(editor.rtAudioGain, 37);
      expect(editor.tempoBpm, 67.00);
      expect(editor.combiArpGate, -61);

      // --- Verifikasi TX Velocity & Octave (18B 0x4F identik RX, tanpa blocked/echo loop) ---
      final diag = Kross2DiagnosticService.instance;
      diag.clearMidiLogs();
      editor.setMode('COMBI');
      diag.clearMidiLogs();

      editor.updateRealtimeControls(velocityMode: 'Light');
      expect(
        diag.midiLogs.first.bytes,
        Uint8List.fromList([
          0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x4F,
          0x00, 0x00, 0x00, 0x00, 0x00,
          0x00, 0x00, 0x00, 0x00, 0x01, 0xF7,
        ]),
      );
      expect(diag.midiLogs.first.isError, isFalse);

      editor.updateRealtimeControls(octaveOn: true);
      expect(
        diag.midiLogs.first.bytes,
        Uint8List.fromList([
          0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x4F,
          0x00, 0x00, 0x00, 0x00, 0x01,
          0x00, 0x00, 0x00, 0x00, 0x01, 0xF7,
        ]),
      );
      expect(diag.midiLogs.first.isError, isFalse);

      // --- Verifikasi TX LINE Pan (00 00 23 00 06) ---
      editor.updateAudioIn(linePan: 63);
      expect(diag.midiLogs.first.bytes, micPan63);

      // --- Verifikasi TX & RX Run 1-16 (Timbre 1..16 -> Grup 00 00 [09..18] 00, Index 09) ---
      for (int i = 0; i < 16; i++) {
        final expectedOff = Uint8List.fromList([
          0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41,
          0x00, 0x00, 0x09 + i, 0x00, 0x09,
          0x00, 0x00, 0x00, 0x00, 0x00, 0xF7,
        ]);
        expect(Kross2Protocol.combiTimbreArpAssignSysEx(0, i, 0), expectedOff);
      }

      editor.toggleCombiTimbreArpRun(2, runA: true, runB: false); // Timbre 03 -> Grup 00 00 0B 00, idx 09, val 01
      expect(
        diag.midiLogs.first.bytes,
        Uint8List.fromList([
          0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41,
          0x00, 0x00, 0x0B, 0x00, 0x09,
          0x00, 0x00, 0x00, 0x00, 0x01, 0xF7,
        ]),
      );

      // RX Timbre 16 Run B (Grup 00 00 18 00, idx 09, val 02)
      editor.processIncomingMidiForTest(
        Kross2Protocol.combiTimbreArpAssignSysEx(0, 15, 2),
      );
      expect(editor.combiTimbres[15].arpRunA, isFalse);
      expect(editor.combiTimbres[15].arpRunB, isTrue);

      // --- Exact sniffed bytes: Combi A. Play — ARP Scan Zone A & B ---
      final scanABotKey = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x03, 0x00, 0x0C, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7],
      );
      final scanATopKey = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x03, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      );
      final scanABotVel = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x03, 0x00, 0x0E, 0x00, 0x00, 0x00, 0x00, 0x3E, 0xF7],
      );
      final scanATopVel = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x03, 0x00, 0x0D, 0x00, 0x00, 0x00, 0x00, 0x3F, 0xF7],
      );
      final scanBBotKey = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x04, 0x00, 0x0C, 0x00, 0x00, 0x00, 0x00, 0x0B, 0xF7],
      );
      final scanBTopKey = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x04, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x0C, 0xF7],
      );
      final scanBBotVel = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x04, 0x00, 0x0E, 0x00, 0x00, 0x00, 0x00, 0x4D, 0xF7],
      );
      final scanBTopVel = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x04, 0x00, 0x0D, 0x00, 0x00, 0x00, 0x00, 0x4F, 0xF7],
      );
      expect(Kross2Protocol.combiArpScanBottomKeySysEx(0, isArpB: false, key: 0), scanABotKey);
      expect(Kross2Protocol.combiArpScanTopKeySysEx(0, isArpB: false, key: 1), scanATopKey);
      expect(Kross2Protocol.combiArpScanBottomVelocitySysEx(0, isArpB: false, velocity: 62), scanABotVel);
      expect(Kross2Protocol.combiArpScanTopVelocitySysEx(0, isArpB: false, velocity: 63), scanATopVel);
      expect(Kross2Protocol.combiArpScanBottomKeySysEx(0, isArpB: true, key: 11), scanBBotKey);
      expect(Kross2Protocol.combiArpScanTopKeySysEx(0, isArpB: true, key: 12), scanBTopKey);
      expect(Kross2Protocol.combiArpScanBottomVelocitySysEx(0, isArpB: true, velocity: 77), scanBBotVel);
      expect(Kross2Protocol.combiArpScanTopVelocitySysEx(0, isArpB: true, velocity: 79), scanBTopVel);

      editor.processIncomingMidiForTest(scanATopKey);
      editor.processIncomingMidiForTest(scanABotKey);
      editor.processIncomingMidiForTest(scanATopVel);
      editor.processIncomingMidiForTest(scanABotVel);
      editor.processIncomingMidiForTest(scanBTopKey);
      editor.processIncomingMidiForTest(scanBBotKey);
      editor.processIncomingMidiForTest(scanBTopVel);
      editor.processIncomingMidiForTest(scanBBotVel);
      expect(editor.combiArpA.scanTopKey, 1);
      expect(editor.combiArpA.scanBottomKey, 0);
      expect(editor.combiArpA.scanTopVelocity, 63);
      expect(editor.combiArpA.scanBottomVelocity, 62);
      expect(editor.combiArpB.scanTopKey, 12);
      expect(editor.combiArpB.scanBottomKey, 11);
      expect(editor.combiArpB.scanTopVelocity, 79);
      expect(editor.combiArpB.scanBottomVelocity, 77);

      // --- Exact sniffed bytes: Combi B. Timbre — Scale & Tone/EG Adjust ---
      final scaleType0 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x01, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7],
      );
      final scaleKey0 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x01, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7],
      );
      final scaleRnd1 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x01, 0x00, 0x05, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      );
      final t2ToneCutoff = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x0A, 0x00, 0x34, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      );
      final t2EgRelease = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x0A, 0x00, 0x3B, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      );
      expect(Kross2Protocol.combiScaleTypeSysEx(0, 0), scaleType0);
      expect(Kross2Protocol.combiScaleKeySysEx(0, 0), scaleKey0);
      expect(Kross2Protocol.combiScaleRandomSysEx(0, 1), scaleRnd1);
      expect(Kross2Protocol.combiTimbreToneCutoffSysEx(0, 1, 1), t2ToneCutoff);
      expect(Kross2Protocol.combiTimbreEgReleaseSysEx(0, 1, 1), t2EgRelease);

      editor.processIncomingMidiForTest(scaleRnd1);
      editor.processIncomingMidiForTest(t2ToneCutoff);
      editor.processIncomingMidiForTest(t2EgRelease);
      expect(editor.combiScaleRandom, 1);
      expect(editor.combiTimbres[1].toneCutoff, 1);
      expect(editor.combiTimbres[1].egRelease, 1);

      // --- Exact sniffed bytes: Combi B. Timbre — MIDI/OSC, Delay & MIDI Filter ---
      final t1PortamentoPrg = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x0A, 0x0F, 0x7F, 0x7F, 0x7F, 0x7F, 0xF7],
      );
      final t1DelayTime1 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x0F, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      );
      final t1DelayBase1 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x10, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      );
      final t1DelaySyncOn = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x11, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      );
      final t1DelayTimes10 = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x12, 0x00, 0x00, 0x00, 0x00, 0x0A, 0xF7],
      );
      final t1FilterJsAmsOff = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x1A, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7],
      );
      final t1FilterFootPedalOff = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x1F, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7],
      );
      final t1FilterOtherCcOff = Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x20, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7],
      );

      expect(Kross2Protocol.combiTimbrePortamentoSysEx(0, 0, -1), t1PortamentoPrg);
      expect(Kross2Protocol.combiTimbreDelayTimeSysEx(0, 0, 1), t1DelayTime1);
      expect(Kross2Protocol.combiTimbreDelayBaseNoteSysEx(0, 0, 1), t1DelayBase1);
      expect(Kross2Protocol.combiTimbreDelayTempoSyncSysEx(0, 0, true), t1DelaySyncOn);
      expect(Kross2Protocol.combiTimbreDelayNoteTimesSysEx(0, 0, 10), t1DelayTimes10);
      expect(Kross2Protocol.combiTimbreMidiFilterSysEx(0, 0, 0x1A, false), t1FilterJsAmsOff);
      expect(Kross2Protocol.combiTimbreMidiFilterSysEx(0, 0, 0x1F, false), t1FilterFootPedalOff);
      expect(Kross2Protocol.combiTimbreMidiFilterSysEx(0, 0, 0x20, false), t1FilterOtherCcOff);

      editor.processIncomingMidiForTest(t1PortamentoPrg);
      editor.processIncomingMidiForTest(t1DelayTime1);
      editor.processIncomingMidiForTest(t1DelayBase1);
      editor.processIncomingMidiForTest(t1DelaySyncOn);
      editor.processIncomingMidiForTest(t1DelayTimes10);
      editor.processIncomingMidiForTest(t1FilterJsAmsOff);
      editor.processIncomingMidiForTest(t1FilterFootPedalOff);
      editor.processIncomingMidiForTest(t1FilterOtherCcOff);

      expect(editor.combiTimbres[0].portamento, -1);
      expect(editor.combiTimbres[0].delayTimeMs, 1);
      expect(editor.combiTimbres[0].delayTimeLabel, '0002');
      expect(editor.combiTimbres[0].delayBaseNote, '1/24');
      expect(editor.combiTimbres[0].delayTempoSync, isTrue);
      expect(editor.combiTimbres[0].delayNoteTimes, 10);
      expect(editor.combiTimbres[0].filterJsAms, isFalse);
      expect(editor.combiTimbres[0].filterFootPedal, isFalse);
      expect(editor.combiTimbres[0].filterOtherCc, isFalse);
      diag.clearMidiLogs();
    });

    testWidgets('Combi unified nav, Scan Zone piano, Audio Octave/Line Pan, B. Timbre drag/right-click/double-tap & Tabs C-G (Landscape)',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      final db = VoiceDatabaseRepository();
      addTearDown(() {
        editor.dispose();
        midi.dispose();
        db.dispose();
      });

      await tester.pumpWidget(_wrapCombiApp(midi: midi, editor: editor, db: db));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Navigasi 1 baris terpadu berisi A..G sejajar sub-tab A. Play
      final navBar = find.byKey(const ValueKey('combi_unified_nav_bar'));
      for (final label in const [
        'A. Play',
        '16 Timbre Live Mixer',
        'Arp',
        'Audio / Controller',
        'Realtime Controls',
        'B. Timbre',
        'C. Key/Vel Zone',
        'D. Drum Track',
        'E. Step',
        'F. IFX',
        'G. MFX',
      ]) {
        expect(find.descendant(of: navBar, matching: find.text(label)), findsOneWidget);
      }

      // Select Program wide modal + Pad Sampler toggle
      await tester.tap(find.byKey(const ValueKey('combi_select_prog_ch_1')));
      await tester.pumpAndSettle();
      expect(find.byType(BrowseProgDialog), findsOneWidget);
      await tester.tap(find.text('BACK'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('combi_pad_sampler_btn_ch_1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('combi_select_prog_ch_1')), findsNothing);
      expect(find.byKey(const ValueKey('combi_sampler_badge_ch_1')), findsOneWidget);

      // Sub-tab Arp: cek Scan Zone piano & Scan Zone A & B
      await tester.tap(find.byKey(const ValueKey('combi_sub_tab_0_1')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('combi_arp_scan_zone_panel')), findsOneWidget);
      expect(find.byKey(const ValueKey('combi_scan_zone_ab_panel')), findsOneWidget);

      // Sub-tab Audio / Controller: cek knob Pan pada LINE & tombol Octave (Off / -1)
      await tester.tap(find.byKey(const ValueKey('combi_sub_tab_0_2')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(PlayAudioControllerTab), findsOneWidget);
      expect(find.byKey(const ValueKey('audio_in_line_pan_knob')), findsOneWidget);
      expect(find.byKey(const ValueKey('audio_ctrl_octave_off')), findsOneWidget);
      expect(find.byKey(const ValueKey('audio_ctrl_octave_minus1')), findsOneWidget);

      await tester.ensureVisible(find.byKey(const ValueKey('audio_ctrl_octave_minus1')));
      await tester.tap(find.byKey(const ValueKey('audio_ctrl_octave_minus1')));
      await tester.pumpAndSettle();
      expect(editor.rtOctaveOn, isTrue);

      // B. Timbre: cek kelengkapan parameter & interaksi baru (left-tap tidak buka popup, drag ubah nilai, right-click & double-tap buka popup)
      await tester.tap(find.byKey(const ValueKey('combi_main_tab_1')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('timbre_matrix_row_label_Tone Vel. Intensity')), findsOneWidget);
      expect(find.byKey(const ValueKey('timbre_matrix_row_label_EG Decay')), findsOneWidget);
      expect(find.byKey(const ValueKey('timbre_matrix_row_label_EG Sustain')), findsOneWidget);
      expect(find.byKey(const ValueKey('timbre_matrix_row_label_EG Release')), findsOneWidget);

      final cutoffCell = find.byKey(const ValueKey('b_timbre_cutoff_1'));
      expect(cutoffCell, findsOneWidget);

      // 1) Klik kiri tunggal TIDAK membuka dialog
      await tester.tap(cutoffCell);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);

      // 2) Drag vertikal ke atas mengubah nilai Cutoff secara langsung tanpa dialog
      await tester.drag(cutoffCell, const Offset(0, -40));
      await tester.pumpAndSettle();
      expect(editor.combiTimbres[0].toneCutoff, greaterThan(0));
      expect(find.byType(AlertDialog), findsNothing);

      // 3) Klik kanan (Desktop) membuka popup input detail
      await tester.tap(cutoffCell, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);

      // 4) Double-tap (Touch/Android) membuka popup input detail
      await tester.tap(cutoffCell);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(cutoffCell);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // Cek Delay (Base Note, Tempo Sync, Note Times) & MIDI Filter (JS/AMS, dll.)
      await tester.tap(find.byKey(const ValueKey('combi_sub_tab_1_3')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('timbre_matrix_row_label_Tempo Sync')), findsOneWidget);
      expect(find.byKey(const ValueKey('timbre_matrix_row_label_Base Note')), findsOneWidget);
      expect(find.byKey(const ValueKey('timbre_matrix_row_label_Note Times')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('combi_sub_tab_1_4')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('timbre_matrix_row_label_JS/AMS')), findsOneWidget);

      // Cek tab C..G fungsional tanpa error/overflow
      for (int m = 2; m <= 6; m++) {
        final tab = find.byKey(ValueKey('combi_main_tab_$m'));
        await tester.ensureVisible(tab);
        await tester.tap(tab);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Combi main tab $m');
      }
    });

    testWidgets('Diagnosis Learn wide modal preset picker shows categories and loads Run 1-16', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      final diag = Kross2DiagnosticService.instance;
      diag.clearAllLearnRows();
      addTearDown(() {
        diag.clearAllLearnRows();
        editor.dispose();
        midi.dispose();
      });

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<Kross2DiagnosticService>.value(value: diag),
            ChangeNotifierProvider<Kross2MidiService>.value(value: midi),
            ChangeNotifierProvider<Kross2EditorState>.value(value: editor),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: DiagnosticDialog(initialTabIndex: 1),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('learn_preset_modal_btn')));
      await tester.pumpAndSettle();
      expect(find.text('ARP'), findsOneWidget);
      expect(find.text('COMBI'), findsWidgets);
      expect(find.text('Run 1–16 (Assign Timbre ke Arpeggiator A & B)'), findsOneWidget);

      await tester.tap(find.text('Run 1–16 (Assign Timbre ke Arpeggiator A & B)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(diag.learnRows.length, 16);
      expect(diag.learnRows.first.paramName, 'Timbre 01 Run A/B');
    });

    testWidgets('Combi unified nav, A. Play & B. Timbre render cleanly without overflow in Portrait (390x844)',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      final db = VoiceDatabaseRepository();
      addTearDown(() {
        editor.dispose();
        midi.dispose();
        db.dispose();
      });

      await tester.pumpWidget(_wrapCombiApp(midi: midi, editor: editor, db: db));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      for (int s = 1; s <= 3; s++) {
        final f = find.byKey(ValueKey('combi_sub_tab_0_$s'));
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Portrait A. Play sub $s');
      }

      final bTab = find.byKey(const ValueKey('combi_main_tab_1'));
      await tester.ensureVisible(bTab);
      await tester.tap(bTab);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      for (int s = 0; s <= 4; s++) {
        final sub = find.byKey(ValueKey('combi_sub_tab_1_$s'));
        await tester.ensureVisible(sub);
        await tester.tap(sub);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Portrait B. Timbre sub $s');
      }
    });

    testWidgets(
      'Combi C. Key/Vel Zone renders 2 sticky 1-16 matrix tables, Piano Graph, drag & right-click/double-tap popup (Landscape & Portrait)',
      (tester) async {
        Future<void> pumpAtSize(Size size) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final midi = Kross2MidiService();
          final editor = Kross2EditorState(midi);
          final db = VoiceDatabaseRepository();
          addTearDown(() {
            editor.dispose();
            midi.dispose();
            db.dispose();
          });

          await tester.pumpWidget(_wrapCombiApp(midi: midi, editor: editor, db: db));
          await tester.pumpAndSettle();

          final cTab = find.byKey(const ValueKey('combi_main_tab_2'));
          await tester.ensureVisible(cTab);
          await tester.tap(cTab);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'C. Key/Vel Zone at $size');

          // Grafik Piano & kedua header tabel K/V Zone
          expect(find.byKey(const ValueKey('combi_kv_piano_graph_panel')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_matrix_key_zone')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_matrix_vel_zone')), findsOneWidget);
          expect(find.text('K/V Zone'), findsNWidgets(2));

          // Sticky labels Key Zone
          expect(find.byKey(const ValueKey('combi_key_zone_row_label_Top Key')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_key_zone_row_label_Bottom Key')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_key_zone_row_label_Top Slope')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_key_zone_row_label_Bottom Slope')), findsOneWidget);

          // Sticky labels Velocity Zone
          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('combi_vel_zone_row_label_Top Velocity')),
            180,
            scrollable: find.descendant(
              of: find.byKey(const ValueKey('combi_key_vel_zone_listview')),
              matching: find.byType(Scrollable),
            ).first,
          );
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('combi_vel_zone_row_label_Top Velocity')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_vel_zone_row_label_Bottom Velocity')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_vel_zone_row_label_Top Slope')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_vel_zone_row_label_Bottom Slope')), findsOneWidget);
          expect(tester.takeException(), isNull);

          // Interaksi hanya dicek sekali pada Landscape agar ringkas
          if (size.width >= 1000) {
            final velTopCell = find.byKey(const ValueKey('kv_vel_top_1'));
            await tester.ensureVisible(velTopCell);
            await tester.pumpAndSettle();

            // Single left tap tidak membuka popup
            await tester.tap(velTopCell);
            await tester.pumpAndSettle();
            expect(find.byType(AlertDialog), findsNothing);

            // Drag vertikal ke bawah mengubah Top Velocity dari 127
            await tester.drag(velTopCell, const Offset(0, 60));
            await tester.pumpAndSettle();
            expect(editor.combiTimbres[0].velTop, lessThan(127));

            // Klik kanan membuka popup detail
            await tester.tap(velTopCell, buttons: kSecondaryMouseButton);
            await tester.pumpAndSettle();
            expect(find.byType(AlertDialog), findsOneWidget);
            await tester.tap(find.text('OK'));
            await tester.pumpAndSettle();

            // Double-tap (Android/touch) juga membuka popup detail
            await tester.tap(velTopCell);
            await tester.pump(const Duration(milliseconds: 50));
            await tester.tap(velTopCell);
            await tester.pumpAndSettle();
            expect(find.byType(AlertDialog), findsOneWidget);
            await tester.tap(find.text('OK'));
            await tester.pumpAndSettle();
          }
        }

        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await pumpAtSize(const Size(1280, 800));
        await pumpAtSize(const Size(390, 844));
      },
    );

    testWidgets(
      'Combi D. Drum Track renders Drum Pattern wide modal, Shift, MIDI Out Ch default 10, Trigger, Zone & Piano Graph (Landscape & Portrait)',
      (tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final size in const [Size(1280, 800), Size(390, 844)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final midi = Kross2MidiService();
          final editor = Kross2EditorState(midi);
          final db = VoiceDatabaseRepository();
          addTearDown(() {
            editor.dispose();
            midi.dispose();
            db.dispose();
          });

          await tester.pumpWidget(_wrapCombiApp(midi: midi, editor: editor, db: db));
          await tester.pumpAndSettle();

          final dTab = find.byKey(const ValueKey('combi_main_tab_3'));
          await tester.ensureVisible(dTab);
          await tester.tap(dTab);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'D. Drum Track at $size');

          // Verifikasi panel & nilai default
          expect(find.byKey(const ValueKey('combi_drum_pattern_panel')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_drum_trigger_panel')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_drum_zone_panel')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_drum_piano_panel')), findsOneWidget);
          expect(editor.combiDrumTrack.midiOutCh, '10');
          expect(editor.combiDrumTrack.triggerMode, 'Start Immediately');

          if (size.width >= 1000) {
            // Buka wide modal Select Drum Pattern: 001 Pop & Ballad di awal, tab khusus `Off` di akhir
            await tester.tap(find.byKey(const ValueKey('combi_drum_pattern_btn')));
            await tester.pumpAndSettle();
            expect(find.textContaining('Select Drum Pattern'), findsOneWidget);
            expect(find.text('Pop & Ballad 1 [All]'), findsWidgets);

            // Tab kategori terakhir di dalam Dialog adalah `Off`, dan memilihnya menampilkan `000` + `Off` rapi tanpa duplikasi
            final catChips = find.descendant(
              of: find.byType(Dialog),
              matching: find.byType(ChoiceChip),
            );
            final lastChip = tester.widget<ChoiceChip>(catChips.last);
            expect((lastChip.label as Text).data, 'Off');
            await tester.tap(catChips.last);
            await tester.pumpAndSettle();
            expect(find.descendant(of: find.byType(Dialog), matching: find.text('000')), findsOneWidget);
            // Kembali ke tab All lalu cari pattern 772
            await tester.tap(catChips.first);
            await tester.pumpAndSettle();

            // Cari pattern 772 dan pilih
            await tester.enterText(find.byType(TextField).first, '772');
            await tester.pumpAndSettle();
            expect(find.text('6/8 Groove [All]'), findsOneWidget);
            await tester.tap(find.text('6/8 Groove [All]'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('OK'));
            await tester.pumpAndSettle();
            expect(editor.combiDrumTrack.patternNo, 772);
            expect(editor.combiDrumTrack.patternName, '772 6/8 Groove [All]');

            // Uji Trigger Mode + Sync + Latch
            await tester.tap(find.byKey(const ValueKey('combi_drum_mode_Wait_KBD_Trigger')));
            await tester.pumpAndSettle();
            expect(editor.combiDrumTrack.triggerMode, 'Wait KBD Trigger');

            await tester.tap(find.byKey(const ValueKey('combi_drum_latch_toggle')));
            await tester.pumpAndSettle();
            expect(editor.combiDrumTrack.latch, isTrue);

            // Uji MIDI Out Ch dropdown (1G, 2-16, Global Channel)
            await tester.tap(find.byKey(const ValueKey('combi_drum_midi_out_ch_dropdown')));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Global Channel').last);
            await tester.pumpAndSettle();
            expect(editor.combiDrumTrack.midiOutCh, 'Global Channel');

            // Uji update Shift & Zone clamping pada state
            editor.updateCombiDrumTrack(shift: -12, keyboardBottom: 36, keyboardTop: 84, velocityBottom: 20, velocityTop: 110);
            await tester.pumpAndSettle();
            expect(editor.combiDrumTrack.shift, -12);
            expect(editor.combiDrumTrack.keyboardBottom, 36);
            expect(editor.combiDrumTrack.keyboardTop, 84);
            expect(editor.combiDrumTrack.velocityBottom, 20);
            expect(editor.combiDrumTrack.velocityTop, 110);
            expect(tester.takeException(), isNull);
          }
        }
      },
    );

    test('Delay Time 0000-0097 conversion, Base Note order 1/32..1/1 & Diagnosis D. Drum Track preset', () {
      expect(CombiTimbreConfig.formatDelayTimeStep(0), '0000');
      expect(CombiTimbreConfig.formatDelayTimeStep(1), '0002');
      expect(CombiTimbreConfig.formatDelayTimeStep(25), '0050');
      expect(CombiTimbreConfig.formatDelayTimeStep(26), '0060');
      expect(CombiTimbreConfig.formatDelayTimeStep(40), '0200');
      expect(CombiTimbreConfig.formatDelayTimeStep(41), '0250');
      expect(CombiTimbreConfig.formatDelayTimeStep(56), '1000');
      expect(CombiTimbreConfig.formatDelayTimeStep(57), '1100');
      expect(CombiTimbreConfig.formatDelayTimeStep(96), '5000');
      expect(CombiTimbreConfig.formatDelayTimeStep(97), 'Key Off');

      expect(Kross2Catalog.combiDelayBaseNotes, const [
        '1/32',
        '1/24',
        '1/16',
        '1/12',
        '1/8',
        '1/6',
        '1/4',
        '1/3',
        '1/2',
        '1/1',
      ]);

      final diag = Kross2DiagnosticService.instance;
      diag.loadRoutingLearnPreset('combi_d_drum_track');
      expect(diag.learnContextTitle, 'Combi D. Drum Track');
      final names = diag.learnRows.map((r) => r.paramName).toList();
      expect(names, containsAll([
        'Drum Track On/Off',
        'Drum Pattern No.',
        'Drum Pattern Shift',
        'MIDI Out Ch',
        'Trigger Mode',
        'Trigger Sync',
        'Trigger Latch',
        'Zone Keyboard Bottom',
        'Zone Keyboard Top',
        'Zone Velocity Bottom',
        'Zone Velocity Top',
      ]));
      diag.clearAllLearnRows();
    });

    test('Hardware-sniffed SysEx TX & RX for Combi Pitch/Other (0x0B/0x0C/0x0E) & Key/Vel Zone (0x23..0x2A)', () {
      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      addTearDown(() {
        editor.dispose();
        midi.dispose();
      });

      final t1Transpose1 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]);
      final t1Detune1 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x0C, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]);
      final t1BendNeg24 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x0E, 0x0F, 0x7F, 0x7F, 0x7F, 0x68, 0xF7]);

      final t1KeyTop87 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x23, 0x00, 0x00, 0x00, 0x00, 0x57, 0xF7]);
      final t1KeyTopSlope15 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x24, 0x00, 0x00, 0x00, 0x00, 0x0F, 0xF7]);
      final t1KeyBotSlope0 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x25, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]);
      final t1KeyBot60 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x26, 0x00, 0x00, 0x00, 0x00, 0x3C, 0xF7]);
      final t1VelTop127 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x27, 0x00, 0x00, 0x00, 0x00, 0x7F, 0xF7]);
      final t1VelTopSlope15 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x28, 0x00, 0x00, 0x00, 0x00, 0x0F, 0xF7]);
      final t1VelBotSlope0 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x29, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]);
      final t1VelBot1 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x09, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]);

      // Verifikasi TX byte-for-byte
      expect(Kross2Protocol.combiTimbreTransposeSysEx(0, 0, 1), t1Transpose1);
      expect(Kross2Protocol.combiTimbreDetuneSysEx(0, 0, 1), t1Detune1);
      expect(Kross2Protocol.combiTimbreBendRangeSysEx(0, 0, -24), t1BendNeg24);
      expect(Kross2Protocol.combiTimbreKeyTopSysEx(0, 0, 87), t1KeyTop87);
      expect(Kross2Protocol.combiTimbreKeyTopSlopeSysEx(0, 0, 15), t1KeyTopSlope15);
      expect(Kross2Protocol.combiTimbreKeyBottomSlopeSysEx(0, 0, 0), t1KeyBotSlope0);
      expect(Kross2Protocol.combiTimbreKeyBottomSysEx(0, 0, 60), t1KeyBot60);
      expect(Kross2Protocol.combiTimbreVelTopSysEx(0, 0, 127), t1VelTop127);
      expect(Kross2Protocol.combiTimbreVelTopSlopeSysEx(0, 0, 15), t1VelTopSlope15);
      expect(Kross2Protocol.combiTimbreVelBottomSlopeSysEx(0, 0, 0), t1VelBotSlope0);
      expect(Kross2Protocol.combiTimbreVelBottomSysEx(0, 0, 1), t1VelBot1);

      // Verifikasi RX real-time mengupdate state Timbre 1
      editor.processIncomingMidiForTest(t1Transpose1);
      editor.processIncomingMidiForTest(t1Detune1);
      editor.processIncomingMidiForTest(t1BendNeg24);
      editor.processIncomingMidiForTest(t1KeyTop87);
      editor.processIncomingMidiForTest(t1KeyTopSlope15);
      editor.processIncomingMidiForTest(t1KeyBotSlope0);
      editor.processIncomingMidiForTest(t1KeyBot60);
      editor.processIncomingMidiForTest(t1VelTop127);
      editor.processIncomingMidiForTest(t1VelTopSlope15);
      editor.processIncomingMidiForTest(t1VelBotSlope0);
      editor.processIncomingMidiForTest(t1VelBot1);

      final t1 = editor.combiTimbres[0];
      expect(t1.transpose, 1);
      expect(t1.detune, 1);
      expect(t1.bendRange, -24);
      expect(t1.keyTop, 87);
      expect(t1.keyTopSlope, 15);
      expect(t1.keyBottomSlope, 0);
      expect(t1.keyBottom, 60);
      expect(t1.velTop, 127);
      expect(t1.velTopSlope, 15);
      expect(t1.velBottomSlope, 0);
      expect(t1.velBottom, 1);
    });

    testWidgets('Combi C. Key/Vel Piano Graph supports Shift multi-select & clickable Key Zone lines', (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      final db = VoiceDatabaseRepository();
      addTearDown(() {
        editor.dispose();
        midi.dispose();
        db.dispose();
      });

      await tester.pumpWidget(_wrapCombiApp(midi: midi, editor: editor, db: db));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('combi_main_tab_2')));
      await tester.pumpAndSettle();

      // Aktifkan Shift dan pilih Ch 2 & Ch 3 (total 3 channel: 1, 2, 3)
      await tester.tap(find.byKey(const ValueKey('kv_graph_shift_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('kv_graph_ch_chip_2')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('kv_graph_ch_chip_3')));
      await tester.pumpAndSettle();

      expect(find.text('3 Ch (1,2,3)'), findsOneWidget);
      expect(find.byKey(const ValueKey('kv_interactive_key_line_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('kv_interactive_key_line_2')), findsOneWidget);
      expect(find.byKey(const ValueKey('kv_interactive_key_line_3')), findsOneWidget);

      // Klik pada garis rentang Key Zone di atas tuts piano (sekitar 25% dari kiri -> ubah Bottom Key)
      final lineFinder = find.byKey(const ValueKey('kv_interactive_key_line_1'));
      final rect = tester.getRect(lineFinder);
      await tester.tapAt(Offset(rect.left + rect.width * 0.25, rect.center.dy));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();

      expect(editor.combiTimbres[0].keyBottom, greaterThan(15));
      expect(editor.combiTimbres[1].keyBottom, editor.combiTimbres[0].keyBottom);
      expect(editor.combiTimbres[2].keyBottom, editor.combiTimbres[0].keyBottom);

      // Klik pada batang/teks Velocity Zone membuka popup editor Bottom/Top Velocity
      final velTapArea = find.byKey(const ValueKey('combi_kv_vel_graph_tap_area'));
      final velRect = tester.getRect(velTapArea);
      await tester.tapAt(Offset(velRect.left + 10, velRect.center.dy));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('combi_kv_vel_editor_dialog')), findsOneWidget);
      await tester.tap(find.text('+10').first);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(editor.combiTimbres[0].velBottom, 11);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    test('Bend Range -25=PRG & -24..+24 clamping + Combi D. Drum Track verified SysEx TX/RX (0x01..0x0B)', () {
      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      addTearDown(() {
        editor.dispose();
        midi.dispose();
      });

      // 1. Bend Range (-25 = PRG, -24..+24)
      expect(editor.combiTimbres[0].bendRange, -25);
      expect(editor.combiTimbres[0].bendRangeLabel, 'PRG');
      editor.updateCombiTimbre(0, bendRange: -99);
      expect(editor.combiTimbres[0].bendRange, -25);
      expect(editor.combiTimbres[0].bendRangeLabel, 'PRG');
      editor.updateCombiTimbre(0, bendRange: 50);
      expect(editor.combiTimbres[0].bendRange, 24);
      expect(editor.combiTimbres[0].bendRangeLabel, '+24');
      editor.updateCombiTimbre(0, bendRange: -24);
      expect(editor.combiTimbres[0].bendRange, -24);
      expect(editor.combiTimbres[0].bendRangeLabel, '-24');

      // 2. Combi D. Drum Track schema verified: true & exact sniffed SysEx 41:18B (Grup 00 00 05 00)
      expect(Kross2Protocol.combiDrumTrackParamSchema.length, 11);
      expect(Kross2Protocol.combiDrumTrackParamSchema.every((e) => e['verified'] == true), isTrue);

      final drumOn = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x05, 0x00, 0x0A, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]);
      final pat774 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x05, 0x00, 0x01, 0x00, 0x00, 0x00, 0x06, 0x06, 0xF7]);
      final shift24 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x05, 0x00, 0x09, 0x00, 0x00, 0x00, 0x00, 0x18, 0xF7]);
      final midiOut10 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x05, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x0A, 0xF7]);
      final trigModeWait = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x05, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]);
      final latchOff = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x05, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]);
      final syncOn = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x05, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]);
      final keyBot0 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x05, 0x00, 0x05, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]);
      final keyTop127 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x05, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x7F, 0xF7]);
      final velBot1 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x05, 0x00, 0x07, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]);
      final velTop127 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x05, 0x00, 0x08, 0x00, 0x00, 0x00, 0x00, 0x7F, 0xF7]);

      expect(Kross2Protocol.combiDrumTrackOnOffSysEx(0, true), drumOn);
      expect(Kross2Protocol.combiDrumTrackPatternNoSysEx(0, 774), pat774);
      expect(Kross2Protocol.combiDrumTrackShiftSysEx(0, 24), shift24);
      expect(Kross2Protocol.combiDrumTrackMidiOutChSysEx(0, 10), midiOut10);
      expect(Kross2Protocol.combiDrumTrackTriggerModeSysEx(0, 1), trigModeWait);
      expect(Kross2Protocol.combiDrumTrackLatchSysEx(0, false), latchOff);
      expect(Kross2Protocol.combiDrumTrackSyncSysEx(0, true), syncOn);
      expect(Kross2Protocol.combiDrumTrackKeyBottomSysEx(0, 0), keyBot0);
      expect(Kross2Protocol.combiDrumTrackKeyTopSysEx(0, 127), keyTop127);
      expect(Kross2Protocol.combiDrumTrackVelBottomSysEx(0, 1), velBot1);
      expect(Kross2Protocol.combiDrumTrackVelTopSysEx(0, 127), velTop127);

      // RX real-time ke state CombiDrumTrackConfig
      editor.processIncomingMidiForTest(drumOn);
      editor.processIncomingMidiForTest(pat774);
      editor.processIncomingMidiForTest(shift24);
      editor.processIncomingMidiForTest(midiOut10);
      editor.processIncomingMidiForTest(trigModeWait);
      editor.processIncomingMidiForTest(latchOff);
      editor.processIncomingMidiForTest(syncOn);
      editor.processIncomingMidiForTest(keyBot0);
      editor.processIncomingMidiForTest(keyTop127);
      editor.processIncomingMidiForTest(velBot1);
      editor.processIncomingMidiForTest(velTop127);

      expect(editor.combiDrumTrack.enabled, isTrue);
      expect(editor.combiDrumTrack.patternNo, 774);
      expect(editor.combiDrumTrack.shift, 24);
      expect(editor.combiDrumTrack.midiOutCh, '11');
      expect(editor.combiDrumTrack.triggerMode, 'Wait KBD Trigger');
      expect(editor.combiDrumTrack.latch, isFalse);
      expect(editor.combiDrumTrack.sync, isTrue);
      expect(editor.combiDrumTrack.keyboardBottom, 0);
      expect(editor.combiDrumTrack.keyboardTop, 127);
      expect(editor.combiDrumTrack.velocityBottom, 1);
      expect(editor.combiDrumTrack.velocityTop, 127);
    });

    test('StepSeqData tools, dynamics, variations, presets & JSON Save/Load round-trip', () {
      final data = StepSeqData();
      expect(StepSeqCatalog.formatCombiPan(0), 'RND');
      expect(StepSeqCatalog.formatCombiPan(1), 'L001');
      expect(StepSeqCatalog.formatCombiPan(64), 'C064');
      expect(StepSeqCatalog.formatCombiPan(127), 'R127');

      data.setCellVelocity(0, 1, 95);
      expect(data.activeGrid[0][1], 95);
      expect(data.canUndo, isTrue);
      data.undo();
      expect(data.activeGrid[0][1], 0);
      expect(data.canRedo, isTrue);
      data.redo();
      expect(data.activeGrid[0][1], 95);

      data.applyRamp(1, 0, 7, 30, 120);
      expect(data.activeGrid[1][0], 30);
      expect(data.activeGrid[1][7], 120);

      data.applyCrescendo();
      data.applyDecrescendo();
      data.applyHumanize();
      data.applyAccentDownbeat();
      data.applyGhostNotes();
      data.applyFlatVelocity();
      data.applyRandomizeVelocity();
      data.copyBar(0);
      data.pasteBar(1);
      data.duplicateBar(0);
      data.shiftSteps(1);
      data.shiftSteps(-1);

      final dangdut = StepSeqCatalog.genrePresets.firstWhere((p) => p.genre == 'Dangdut');
      data.applyPreset(dangdut);
      expect(data.program, dangdut.program);

      final jsonStr = data.toPrettyJson();
      final restored = StepSeqData();
      restored.clearAll();
      restored.loadFromJsonString(jsonStr);
      expect(restored.program, data.program);
      expect(restored.activeGrid[0][0], data.activeGrid[0][0]);
    });

    testWidgets(
      'E. Step Sequencer renders Combi vs Prog differences cleanly in Landscape & Portrait',
      (tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final size in const [Size(1280, 800), Size(390, 844)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final midi = Kross2MidiService();
          final editor = Kross2EditorState(midi);
          final db = VoiceDatabaseRepository();
          addTearDown(() {
            editor.dispose();
            midi.dispose();
            db.dispose();
          });

          // 1. Mode COMBI: Pan (bukan Detune/BUS), Instrument Select selalu aktif
          await tester.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider<Kross2MidiService>.value(value: midi),
                ChangeNotifierProvider<Kross2EditorState>.value(value: editor),
                ChangeNotifierProvider<VoiceDatabaseRepository>.value(value: db),
              ],
              child: const MaterialApp(home: Scaffold(body: StepSeqPage(isCombi: true))),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('step_seq_combi_pan_knob')), findsOneWidget);
          expect(find.byKey(const ValueKey('step_seq_prog_detune_knob')), findsNothing);
          expect(find.byKey(const ValueKey('step_seq_prog_bus1_dropdown')), findsNothing);

          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('step_inst_select_1')),
            220,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          final combiInstDropdown =
              tester.widget<DropdownButton<String>>(find.byKey(const ValueKey('step_inst_select_1')));
          expect(combiInstDropdown.onChanged, isNotNull, reason: 'Combi Instrument Select selalu aktif');
          expect(tester.takeException(), isNull, reason: 'Combi E. Step at $size');

          // 2. Mode PROG: Detune + BUS 1 & BUS 2 (bukan Pan), Instrument Select aktif HANYA jika Group == ALL
          await tester.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider<Kross2MidiService>.value(value: midi),
                ChangeNotifierProvider<Kross2EditorState>.value(value: editor),
                ChangeNotifierProvider<VoiceDatabaseRepository>.value(value: db),
              ],
              child: const MaterialApp(home: Scaffold(body: StepSeqPage(isCombi: false))),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('step_seq_prog_detune_knob')), findsOneWidget);
          expect(find.byKey(const ValueKey('step_seq_prog_bus1_dropdown')), findsOneWidget);
          expect(find.byKey(const ValueKey('step_seq_prog_bus2_dropdown')), findsOneWidget);
          expect(find.byKey(const ValueKey('step_seq_combi_pan_knob')), findsNothing);

          await tester.scrollUntilVisible(
            find.byKey(const ValueKey('step_inst_select_1')),
            220,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          // Default Tone 01 group = 'Kick' -> di PROG harus nonaktif (onChanged == null)
          final progDisabledDropdown =
              tester.widget<DropdownButton<String>>(find.byKey(const ValueKey('step_inst_select_1')));
          expect(progDisabledDropdown.onChanged, isNull, reason: 'Prog Instrument Select nonaktif saat Group != ALL');

          // Ubah Group Tone 01 -> 'ALL', maka Instrument Select di PROG menjadi aktif
          editor.progStepSeq.tones[0].group = 'ALL';
          editor.notifyStepSeqChanged(isCombi: false);
          await tester.pumpAndSettle();
          final progEnabledDropdown =
              tester.widget<DropdownButton<String>>(find.byKey(const ValueKey('step_inst_select_1')));
          expect(progEnabledDropdown.onChanged, isNotNull, reason: 'Prog Instrument Select aktif saat Group == ALL');
          expect(tester.takeException(), isNull, reason: 'Prog E. Step at $size');
        }
      },
    );

    test('StepSeqData selection operations: copy, paste, duplicate, delete, shift L/R/U/D & batch velocity', () {
      final data = StepSeqData();
      data.clearAll();
      data.setCellVelocity(0, 0, 100);
      data.setCellVelocity(0, 2, 80);
      data.setCellVelocity(1, 0, 90);

      final sel = {(0, 0), (0, 2), (1, 0)};
      // Batch velocity
      data.batchVelocitySelection(sel, setVelocity: 115);
      expect(data.activeGrid[0][0], 115);
      expect(data.activeGrid[0][2], 115);
      expect(data.activeGrid[1][0], 115);

      // Copy & Paste ke Tone 4, Step 8
      expect(data.copySelection(sel), isTrue);
      final pasted = data.pasteSelection(4, 8);
      expect(pasted, {(4, 8), (4, 10), (5, 8)});
      expect(data.activeGrid[4][8], 115);
      expect(data.activeGrid[5][8], 115);

      // Duplicate blok seleksi (width 3 -> pindah ke step 3)
      final dup = data.duplicateSelection(sel);
      expect(dup, {(0, 3), (0, 5), (1, 3)});
      expect(data.activeGrid[0][3], 115);

      // Shift Up (dTone +1) & Shift Right (dStep +1)
      final shiftedUp = data.shiftSelection({(0, 0)}, dTone: 1);
      expect(shiftedUp, {(1, 0)});
      expect(data.activeGrid[0][0], 0);
      expect(data.activeGrid[1][0], 115);

      final shiftedRight = data.shiftSelection({(1, 0)}, dStep: 1);
      expect(shiftedRight, {(1, 1)});
      expect(data.activeGrid[1][1], 115);

      // Delete seleksi & Undo
      data.deleteSelection({(1, 1)});
      expect(data.activeGrid[1][1], 0);
      data.undo();
      expect(data.activeGrid[1][1], 115);
    });

    testWidgets(
      'E. Step 1-row top panels, 6-col Instrument grid, Select marquee drag, Batch Vel & Delete/Ctrl+Z shortcuts',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final midi = Kross2MidiService();
        final editor = Kross2EditorState(midi);
        final db = VoiceDatabaseRepository();
        addTearDown(() {
          editor.dispose();
          midi.dispose();
          db.dispose();
        });

        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider<Kross2MidiService>.value(value: midi),
              ChangeNotifierProvider<Kross2EditorState>.value(value: editor),
              ChangeNotifierProvider<VoiceDatabaseRepository>.value(value: db),
            ],
            child: const MaterialApp(home: Scaffold(body: StepSeqPage(isCombi: true))),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Verifikasi 3 panel atas berada pada 1 baris horizontal yang sama
        final basicRect = tester.getRect(find.byKey(const ValueKey('step_seq_basic_panel')));
        final modRect = tester.getRect(find.byKey(const ValueKey('step_seq_mod_panel')));
        final presetRect = tester.getRect(find.byKey(const ValueKey('step_seq_presets_panel')));
        expect((basicRect.top - modRect.top).abs(), lessThan(2.0));
        expect((modRect.top - presetRect.top).abs(), lessThan(2.0));
        expect(basicRect.left, lessThan(modRect.left));
        expect(modRect.left, lessThan(presetRect.left));

        // 2. Marquee drag pada grid saat mode Select memilih banyak sel
        final gridFinder = find.byKey(const ValueKey('step_grid_interactive_surface'));
        await tester.ensureVisible(gridFinder);
        await tester.pumpAndSettle();
        final gridRect = tester.getRect(gridFinder);
        final gesture = await tester.startGesture(Offset(gridRect.left + 10, gridRect.bottom - 10));
        await gesture.moveTo(Offset(gridRect.left + 110, gridRect.bottom - 50));
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();

        final badgeText = tester.widget<Text>(find.byKey(const ValueKey('step_selection_count_badge'))).data!;
        final selCount = int.parse(badgeText.replaceAll(RegExp(r'[^0-9]'), ''));
        expect(selCount, greaterThan(2));

        // 3. Batch Velocity dialog & apply
        await tester.tap(find.byKey(const ValueKey('step_sel_batch_vel_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('step_batch_vel_dialog')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('step_batch_vel_apply_btn')));
        await tester.pumpAndSettle();

        // 4. Delete seleksi & Undo via tombol/shortcut
        final prevVel = editor.combiStepSeq.activeGrid[0][0];
        expect(prevVel, greaterThan(0));
        await tester.tap(find.byKey(const ValueKey('step_sel_del_btn')));
        await tester.pumpAndSettle();
        expect(editor.combiStepSeq.activeGrid[0][0], 0);
        await tester.tap(find.byKey(const ValueKey('step_undo_btn')));
        await tester.pumpAndSettle();
        expect(editor.combiStepSeq.activeGrid[0][0], prevVel);

        // 5. Verifikasi grid Instrument 6 kolom di layar lebar (Tone 12..07 sejajar di 1 baris)
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('step_inst_row_12')),
          220,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        final r12 = tester.getRect(find.byKey(const ValueKey('step_inst_row_12')));
        final r7 = tester.getRect(find.byKey(const ValueKey('step_inst_row_7')));
        final r6 = tester.getRect(find.byKey(const ValueKey('step_inst_row_6')));
        expect((r12.top - r7.top).abs(), lessThan(2.0), reason: 'Tone 12..07 berada di baris pertama (6 kolom)');
        expect(r6.top, greaterThan(r12.bottom - 1.0), reason: 'Tone 06 mulai di baris kedua');
        expect(tester.takeException(), isNull);
      },
    );

    test('Diagnosis Learn presets cover Prog/Combi E. Step & Combi F. IFX (Timbre 1-16, DKit Patch & Control Ch)', () {
      final diag = Kross2DiagnosticService.instance;
      final ids = Kross2DiagnosticService.learnPresetCatalog.map((e) => e.id).toSet();
      expect(ids, containsAll(['prog_e_step', 'combi_e_step', 'combi_f_ifx', 'combi_f_ifx_timbre']));

      diag.loadRoutingLearnPreset('prog_e_step');
      expect(
        diag.learnRows.map((r) => r.paramName),
        containsAll(['Detune (-50..+50)', 'BUS 1 Select', 'BUS 2 Select', 'Tone 01 Instrument Select (ALL)']),
      );

      diag.loadRoutingLearnPreset('combi_e_step');
      expect(
        diag.learnRows.map((r) => r.paramName),
        containsAll(['Pan (RND / L001–C064–R127)', 'MOD Velocity (1–127)', 'Variation (A / B / Fill)']),
      );

      diag.loadRoutingLearnPreset('combi_f_ifx');
      expect(
        diag.learnRows.map((r) => r.paramName),
        containsAll([
          'Timbre 01 Bus Select (DKit/L/R/IFX1-5/Off)',
          'Timbre 01 Ctrl Bus (Off/FC1/FC2)',
          'Timbre 01 DKit IFX1 Patch',
          'IFX1 Control Ch (1–16 / Global / All Routed)',
          'IFX5 Control Ch',
        ]),
      );

      diag.loadRoutingLearnPreset('combi_f_ifx_timbre');
      expect(diag.learnRows.length, greaterThanOrEqualTo(20));
      diag.clearAllLearnRows();
    });

    testWidgets(
      'Combi F. IFX merges F1..F6 sub-tabs into top nav bar, renders Timbre 1-16 Routing/DKit matrix & IFX Control Ch (Landscape & Portrait)',
      (tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final size in const [Size(1280, 800), Size(390, 844)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final midi = Kross2MidiService();
          final editor = Kross2EditorState(midi);
          final db = VoiceDatabaseRepository();
          addTearDown(() {
            editor.dispose();
            midi.dispose();
            db.dispose();
          });

          await tester.pumpWidget(_wrapCombiApp(midi: midi, editor: editor, db: db));
          await tester.pumpAndSettle();

          final fTab = find.byKey(const ValueKey('combi_main_tab_5'));
          await tester.ensureVisible(fTab);
          await tester.tap(fTab);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Combi F. IFX at $size');

          // Sub-tab F1..F6 digabung di baris navigasi atas tunggal (combi_unified_nav_bar)
          expect(find.byKey(const ValueKey('combi_sub_tab_5_0')), findsOneWidget);
          expect(find.text('F1. IFX Setup'), findsOneWidget);
          expect(find.text('F2. IFX1'), findsOneWidget);
          expect(find.text('F3. IFX2'), findsOneWidget);
          expect(find.text('F4. IFX3'), findsOneWidget);
          expect(find.text('F5. IFX4'), findsOneWidget);
          expect(find.text('F6. IFX5'), findsOneWidget);

          // Panel Grid Tabel Timbre 1–16 Routing & DKit IFX Patch
          expect(find.byKey(const ValueKey('combi_ifx_timbre_matrix_panel')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_ifx_timbre_row_label_Bus Select')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_ifx_timbre_row_label_Ctrl Bus')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_ifx_timbre_row_label_Send 1')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_ifx_timbre_row_label_Send 2')), findsOneWidget);
          expect(find.byKey(const ValueKey('combi_ifx_timbre_row_label_IFX1')), findsOneWidget);

          if (size.width >= 1000) {
            // Uji update Timbre IFX Routing & DKit Patch
            editor.updateCombiTimbre(
              0,
              ifxBusSelect: 'DKit',
              ifxCtrlBus: 'FC1',
              ifxSend1: 64,
              ifxSend2: 96,
              dkitIfxPatchSlotIndex: 0,
              dkitIfxPatchTarget: 'IFX3',
            );
            await tester.pumpAndSettle();
            expect(editor.combiTimbres[0].ifxBusSelect, 'DKit');
            expect(editor.combiTimbres[0].ifxCtrlBus, 'FC1');
            expect(editor.combiTimbres[0].ifxSend1, 64);
            expect(editor.combiTimbres[0].ifxSend2, 96);
            expect(editor.combiTimbres[0].dkitIfxPatch[0], 'IFX3');

            // Uji Control Ch dropdown pada IFX1..5 di IFX SETUP & POST-IFX MIXER
            final ctrlChFinder = find.byKey(const ValueKey('ifx_ctrl_ch_IFX1'));
            await tester.ensureVisible(ctrlChFinder);
            await tester.pumpAndSettle();
            expect(ctrlChFinder, findsOneWidget);
            expect(find.byKey(const ValueKey('ifx_ctrl_ch_IFX5')), findsOneWidget);
            await tester.tap(ctrlChFinder);
            await tester.pumpAndSettle();
            await tester.tap(find.text('All Routed').last);
            await tester.pumpAndSettle();
            expect(editor.ifxSlots[0].controlCh, 'All Routed');

            // Uji pindah ke F2. IFX1 langsung dari bar atas
            await tester.tap(find.byKey(const ValueKey('combi_sub_tab_5_1')));
            await tester.pumpAndSettle();
            expect(editor.subTabIndexFor(EditorPageId.ifx), 1);
            expect(tester.takeException(), isNull);
          }
        }
      },
    );

    test('Combi E. Step hardware-sniffed 18B SysEx TX & RX round-trip matches Kross 2 packets', () {
      String hexOf(Uint8List bytes) => bytes.map((b) => b.toRadixString(16).toUpperCase().padLeft(2, '0')).join(' ');

      // 1. Verifikasi byte-for-byte 12 paket TX hasil hardware sniffing
      expect(
        hexOf(Kross2Protocol.combiStepSeqMuteSysEx(0, play: false)),
        'F0 42 30 00 01 49 41 00 00 18 00 21 00 00 00 00 01 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqProgramSysEx(0, 673)),
        'F0 42 30 00 01 49 41 00 00 18 00 00 00 00 00 05 21 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqVolumeSysEx(0, 127)),
        'F0 42 30 00 01 49 41 00 00 18 00 02 00 00 00 00 7F F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqPanSysEx(0, 65)),
        'F0 42 30 00 01 49 41 00 00 18 00 01 00 00 00 00 41 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqResolutionSysEx(0, 7)),
        'F0 42 30 00 01 49 41 00 00 07 00 00 00 00 00 00 07 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqLengthSysEx(0, 64)),
        'F0 42 30 00 01 49 41 00 00 08 00 01 00 00 00 00 40 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqStepsPerBeatSysEx(0, 0)),
        'F0 42 30 00 01 49 41 00 00 08 00 00 00 00 00 00 00 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqModVelocitySysEx(0, 1)),
        'F0 42 30 00 01 49 41 00 00 06 00 01 00 00 00 00 01 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqModSwingSysEx(0, 1)),
        'F0 42 30 00 01 49 41 00 00 06 00 02 00 00 00 00 01 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqModAccentSysEx(0, 33)),
        'F0 42 30 00 01 49 41 00 00 06 00 03 00 00 00 00 21 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqToneGroupSysEx(0, 0, 1)),
        'F0 42 30 00 01 49 41 00 00 08 00 03 00 00 00 00 01 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqToneInstrumentSysEx(0, 0, 48)),
        'F0 42 30 00 01 49 41 00 00 08 00 02 00 00 00 00 30 F7',
      );

      // 2. Verifikasi RX parsing ke state Combi Step Sequencer
      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      addTearDown(() {
        editor.dispose();
        midi.dispose();
      });

      final packets = <Uint8List>[
        Kross2Protocol.combiStepSeqMuteSysEx(0, play: false),
        Kross2Protocol.combiStepSeqProgramSysEx(0, 673),
        Kross2Protocol.combiStepSeqVolumeSysEx(0, 127),
        Kross2Protocol.combiStepSeqPanSysEx(0, 65),
        Kross2Protocol.combiStepSeqResolutionSysEx(0, 7),
        Kross2Protocol.combiStepSeqLengthSysEx(0, 64),
        Kross2Protocol.combiStepSeqStepsPerBeatSysEx(0, 0),
        Kross2Protocol.combiStepSeqModVelocitySysEx(0, 1),
        Kross2Protocol.combiStepSeqModSwingSysEx(0, 1),
        Kross2Protocol.combiStepSeqModAccentSysEx(0, 33),
        Kross2Protocol.combiStepSeqToneGroupSysEx(0, 0, 1),
        Kross2Protocol.combiStepSeqToneInstrumentSysEx(0, 0, 48),
      ];
      for (final pkt in packets) {
        editor.processIncomingMidiForTest(pkt);
      }

      final step = editor.combiStepSeq;
      expect(step.play, isFalse);
      expect(step.program, '000: Rock Kit');
      expect(step.volume, 127);
      expect(step.pan, 65);
      expect(step.resolution, '1/4');
      expect(step.length, 64);
      expect(step.stepsPerBeat, 'x1');
      expect(step.velocity, 1);
      expect(step.swing, 1);
      expect(step.accent, 33);
      expect(step.tones[0].group, 'Kick');
      expect(StepSeqCatalog.noteForInstrumentLabel(step.tones[0].instrumentLabel), 48);
    });

    testWidgets(
      'E. Step Auto-Detect PLAY/RUN RX (Note On, 0xFA/0xFC, 800ms timeout), Grid Preview & Playback Engine MIDI Out (Landscape & Portrait)',
      (tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final size in const [Size(1280, 800), Size(390, 844)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final midi = Kross2MidiService();
          final editor = Kross2EditorState(midi);
          final db = VoiceDatabaseRepository();
          final diag = Kross2DiagnosticService.instance;
          diag.clearMidiLogs();
          addTearDown(() {
            editor.dispose();
            midi.dispose();
            db.dispose();
          });

          await tester.pumpWidget(_wrapCombiApp(midi: midi, editor: editor, db: db));
          await tester.pumpAndSettle();

          // Pindah ke tab E. Step
          final eTab = find.byKey(const ValueKey('combi_main_tab_4'));
          await tester.ensureVisible(eTab);
          await tester.tap(eTab);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Combi E. Step at $size');

          // Badge status hardware awalnya STOPPED
          expect(find.byKey(const ValueKey('step_seq_hw_status_badge')), findsOneWidget);
          expect(find.text('STOPPED'), findsOneWidget);

          if (size.width >= 1000) {
            // 1. Auto-Detect PLAY / RUN dari Note On masuk di Ch 10 (0x99, note 36 = Tone 01 Kick, vel 100)
            editor.processIncomingMidiForTest(Uint8List.fromList([0x99, 36, 100]));
            await tester.pump();
            expect(editor.stepSeqHardwareRunning, isTrue);
            expect(editor.stepSeqActiveRxTones.contains(0), isTrue);
            expect(find.text('PLAYING'), findsOneWidget);

            // 0xFC Stop langsung menonaktifkan status
            editor.processIncomingMidiForTest(Uint8List.fromList([0xFC]));
            await tester.pump();
            expect(editor.stepSeqHardwareRunning, isFalse);
            expect(find.text('STOPPED'), findsOneWidget);

            // 0xFA Start + timeout ~800ms otomatis kembali STOPPED
            editor.processIncomingMidiForTest(Uint8List.fromList([0xFA]));
            await tester.pump();
            expect(editor.stepSeqHardwareRunning, isTrue);
            await tester.pump(const Duration(milliseconds: 850));
            expect(editor.stepSeqHardwareRunning, isFalse);
            expect(find.text('STOPPED'), findsOneWidget);

            // 2. Preview Not saat menggambar di Grid Interaktif (Draw mode)
            diag.clearMidiLogs();
            final drawBtn = find.byKey(const ValueKey('step_tool_draw'));
            await tester.ensureVisible(drawBtn);
            await tester.tap(drawBtn);
            await tester.pumpAndSettle();

            final gridFinder = find.byKey(const ValueKey('step_grid_interactive_surface'));
            await tester.ensureVisible(gridFinder);
            await tester.pumpAndSettle();
            // Sel baris paling bawah (row 11 = Tone 01 Kick, note 36), kolom step 1 (kosong -> jadi aktif)
            final gridRect = tester.getRect(gridFinder);
            final tapPos = Offset(gridRect.left + 28 + 10, gridRect.bottom - 10);
            editor.combiStepSeq.activeGrid[0][1] = 0;
            await tester.tapAt(tapPos);
            await tester.pump();
            expect(
              diag.midiLogs.any((l) => l.direction == MidiLogDirection.tx && l.hex.startsWith('99 24 ')),
              isTrue,
              reason: 'Grid Draw tap harus mengirim Note On Ch 10 (0x99) untuk Tone 01 (0x24 = 36)',
            );
            // Tunggu ~60ms untuk Note Off otomatis
            await tester.pump(const Duration(milliseconds: 80));
            expect(
              diag.midiLogs.any((l) => l.direction == MidiLogDirection.tx && l.hex == '89 24 00'),
              isTrue,
              reason: 'Grid Preview harus mengirim Note Off setelah ~60ms',
            );

            // 3. Playback Engine (PLAY ▶ -> Note On + Playhead -> STOP ■ -> All Notes Off CC#123)
            diag.clearMidiLogs();
            final runBtn = find.byKey(const ValueKey('step_seq_run_led_btn'));
            await tester.scrollUntilVisible(
              runBtn,
              -250,
              scrollable: find.descendant(
                of: find.byKey(const ValueKey('step_seq_page_combi')),
                matching: find.byType(Scrollable),
              ).first,
            );
            await tester.pumpAndSettle();
            await tester.tap(runBtn);
            await tester.pump();
            expect(editor.combiStepSeq.running, isTrue);
            expect(
              diag.midiLogs.any((l) => l.direction == MidiLogDirection.tx && l.hex.startsWith('99 ')),
              isTrue,
              reason: 'Playback Engine step 0 harus memancarkan Note On',
            );

            // Maju satu interval step (1/16 @ 120 BPM = 125ms)
            await tester.pump(const Duration(milliseconds: 140));
            expect(editor.combiStepSeq.running, isTrue);

            // Tekan STOP ■ -> berhenti & kirim CC#123 All Notes Off (B9 7B 00)
            await tester.tap(runBtn);
            await tester.pump(const Duration(milliseconds: 80));
            expect(editor.combiStepSeq.running, isFalse);
            expect(
              diag.midiLogs.any((l) => l.direction == MidiLogDirection.tx && l.hex == 'B9 7B 00'),
              isTrue,
              reason: 'STOP harus mengirim All Notes Off (CC#123) pada Ch 10',
            );

            // 4. Berpindah keluar dari tab E. Step saat sedang PLAY -> otomatis berhenti & kirim CC#123
            await tester.tap(runBtn);
            await tester.pump();
            expect(editor.combiStepSeq.running, isTrue);
            diag.clearMidiLogs();
            final aTab = find.byKey(const ValueKey('combi_main_tab_0'));
            await tester.ensureVisible(aTab);
            await tester.tap(aTab);
            await tester.pumpAndSettle();
            expect(editor.combiStepSeq.running, isFalse);
            expect(
              diag.midiLogs.any((l) => l.direction == MidiLogDirection.tx && l.hex == 'B9 7B 00'),
              isTrue,
              reason: 'Keluar dari tab E. Step harus menghentikan engine & mengirim All Notes Off (CC#123)',
            );
          }
        }
      },
    );

    test('Step Seq 000..055 Drum Kits, 12-bit SysEx Bitmask TX/RX, MIDI .mid Codec & JSON full state', () {
      String hexOf(Uint8List bytes) => bytes.map((b) => b.toRadixString(16).toUpperCase().padLeft(2, '0')).join(' ');

      // 1. Daftar 56 Program Drum Kit resmi Korg Kross 2 (000..055)
      expect(StepSeqCatalog.drumKitPrograms.length, 56);
      expect(StepSeqCatalog.drumKitPrograms.first, '000: Rock Kit');
      expect(StepSeqCatalog.drumKitPrograms[1], '001: Rock Kit Mono');
      expect(StepSeqCatalog.drumKitPrograms.last, '055: Industrial Kit');

      // 2. Hardware-sniffed Step 1..64 bitmask packets (stride +3 dengan rollover 7-bit di Step 35: 08 01 01)
      expect(
        hexOf(Kross2Protocol.combiStepSeqStepBitmaskSysEx(0, 0, 0x00)),
        'F0 42 30 00 01 49 41 00 00 08 00 1B 00 00 00 00 00 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqStepBitmaskSysEx(0, 1, 0x01)),
        'F0 42 30 00 01 49 41 00 00 08 00 1E 00 00 00 00 01 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqStepBitmaskSysEx(0, 2, 0x09)),
        'F0 42 30 00 01 49 41 00 00 08 00 21 00 00 00 00 09 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqStepBitmaskSysEx(0, 33, 0x01)),
        'F0 42 30 00 01 49 41 00 00 08 00 7E 00 00 00 00 01 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqStepBitmaskSysEx(0, 34, 0x01)),
        'F0 42 30 00 01 49 41 00 00 08 01 01 00 00 00 00 01 F7',
      );
      // Step 64 (08 01 58): Tone 12 ON (0x800 -> bytes 10 00) & Sample Val 0x01
      expect(
        hexOf(Kross2Protocol.combiStepSeqStepBitmaskSysEx(0, 63, 0x01)),
        'F0 42 30 00 01 49 41 00 00 08 01 58 00 00 00 00 01 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiStepSeqStepBitmaskSysEx(0, 63, 0x800)),
        'F0 42 30 00 01 49 41 00 00 08 01 58 00 00 00 10 00 F7',
      );

      // 3. RX bitmask decoding -> langsung memperbarui grid Tone 01..12 pada Step 1 & Step 64
      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      addTearDown(() {
        editor.dispose();
        midi.dispose();
      });

      editor.combiStepSeq.clearAll();
      // Step 1: Tone 01 + Tone 02 ON (0x03)
      editor.processIncomingMidiForTest(Kross2Protocol.combiStepSeqStepBitmaskSysEx(0, 0, 0x03));
      expect(editor.combiStepSeq.activeGrid[0][0], greaterThan(0));
      expect(editor.combiStepSeq.activeGrid[1][0], greaterThan(0));
      expect(editor.combiStepSeq.activeGrid[2][0], 0);
      expect(editor.combiStepSeq.stepBitmask(0), 0x03);

      // Step 1: Tone 02 OFF sementara Tone 01 tetap ON (0x01)
      editor.processIncomingMidiForTest(Kross2Protocol.combiStepSeqStepBitmaskSysEx(0, 0, 0x01));
      expect(editor.combiStepSeq.activeGrid[0][0], greaterThan(0));
      expect(editor.combiStepSeq.activeGrid[1][0], 0);
      expect(editor.combiStepSeq.stepBitmask(0), 0x01);

      // Step 64: Tone 12 ON (0x800)
      editor.processIncomingMidiForTest(Kross2Protocol.combiStepSeqStepBitmaskSysEx(0, 63, 0x800));
      expect(editor.combiStepSeq.activeGrid[11][63], greaterThan(0));
      expect(editor.combiStepSeq.stepBitmask(63), 0x800);

      // 4. MIDI (.mid) Export & Import round-trip
      final src = StepSeqData()..clearAll();
      src.setCellVelocity(0, 0, 120);
      src.setCellVelocity(1, 4, 110);
      src.setCellVelocity(3, 8, 95);
      final midBytes = StepSeqMidiCodec.encode(src, bpm: 128.0, midiChannelZeroBased: 9);
      expect(midBytes.sublist(0, 4), [0x4D, 0x54, 0x68, 0x64]); // MThd

      final dst = StepSeqData()..clearAll();
      final res = StepSeqMidiCodec.decodeInto(midBytes, dst);
      expect(res.importedNotes, 3);
      expect(res.detectedBpm, closeTo(128.0, 0.5));
      expect(dst.activeGrid[0][0], 120);
      expect(dst.activeGrid[1][4], 110);
      expect(dst.activeGrid[3][8], 95);

      // 5. JSON full round-trip termasuk Custom Sampler & Pad Trigger
      src.program = '055: Industrial Kit';
      src.soundSource = StepSeqSoundSource.customAppSampler;
      src.instrumentMode = StepSeqInstrumentMode.customSampler;
      src.tones[0].customSamplePath = '/tmp/kick.wav';
      src.tones[0].customSampleName = 'kick.wav';
      src.tones[1].padSamplerTrigger = 7;

      final restored = StepSeqData();
      restored.loadFromJsonString(src.toPrettyJson());
      expect(restored.program, '055: Industrial Kit');
      expect(restored.soundSource, StepSeqSoundSource.customAppSampler);
      expect(restored.instrumentMode, StepSeqInstrumentMode.customSampler);
      expect(restored.tones[0].customSamplePath, '/tmp/kick.wav');
      expect(restored.tones[0].customSampleName, 'kick.wav');
      expect(restored.tones[1].padSamplerTrigger, 7);

      // 6. Diagnosis presets baru: DKit IFX Patch & Step Seq Bitmask (Step 1-64)
      final diag = Kross2DiagnosticService.instance;
      diag.loadRoutingLearnPreset('dkit_ifx_patch');
      expect(diag.learnRows.length, 6);
      expect(diag.learnRows.map((r) => r.paramName), contains('DKit IFX5 Patch (L/R, IFX1–IFX5, Off)'));

      diag.loadRoutingLearnPreset('step_seq_bitmask');
      expect(diag.learnRows.length, 64);
      expect(diag.learnRows.first.paramName, contains('08 00 1B'));
      expect(diag.learnRows[34].paramName, contains('08 01 01'));
      expect(diag.learnRows.last.paramName, contains('08 01 58'));
      diag.clearAllLearnRows();
    });

    test('Combi F. IFX hardware-sniffed 18B SysEx TX & RX round-trip (Timbre 0x2B..0x2E & IFX1-5 00 00 19 00 [00..33])', () {
      String hexOf(Uint8List bytes) => bytes.map((b) => b.toRadixString(16).toUpperCase().padLeft(2, '0')).join(' ');

      // 1. Verifikasi byte-for-byte seluruh 18 paket hardware sniffing Combi F. IFX
      expect(
        hexOf(Kross2Protocol.combiTimbreBusSelectSysEx(0, 0, 'DKit')),
        'F0 42 30 00 01 49 41 00 00 09 00 2B 00 00 00 00 0D F7',
      );
      expect(
        hexOf(Kross2Protocol.combiTimbreCtrlBusSysEx(0, 0, 0)),
        'F0 42 30 00 01 49 41 00 00 09 00 2C 00 00 00 00 00 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiTimbreSend1SysEx(0, 0, 127)),
        'F0 42 30 00 01 49 41 00 00 09 00 2D 00 00 00 00 7F F7',
      );
      expect(
        hexOf(Kross2Protocol.combiTimbreSend2SysEx(0, 0, 127)),
        'F0 42 30 00 01 49 41 00 00 09 00 2E 00 00 00 00 7F F7',
      );
      expect(
        hexOf(Kross2Protocol.ifxEffectSelectSysEx(0, 0, 8, isCombi: true)),
        'F0 42 30 00 01 49 41 00 00 19 00 00 00 00 00 00 08 F7',
      );
      expect(
        hexOf(Kross2Protocol.ifxOnOffSysEx(0, 0, true, isCombi: true)),
        'F0 42 30 00 01 49 41 00 00 19 00 05 00 00 00 00 01 F7',
      );
      expect(
        hexOf(Kross2Protocol.ifxChainOnOffSysEx(0, 0, false, isCombi: true)),
        'F0 42 30 00 01 49 41 00 00 19 00 28 00 00 00 00 00 F7',
      );
      expect(
        hexOf(Kross2Protocol.ifxChainToSysEx(0, 0, 3, isCombi: true)),
        'F0 42 30 00 01 49 41 00 00 19 00 2C 00 00 00 00 03 F7',
      );
      expect(
        hexOf(Kross2Protocol.ifxPanSysEx(0, 0, 65, isCombi: true)),
        'F0 42 30 00 01 49 41 00 00 19 00 0A 00 00 00 00 41 F7',
      );
      expect(
        hexOf(Kross2Protocol.ifxBusSysEx(0, 0, 0, isCombi: true)),
        'F0 42 30 00 01 49 41 00 00 19 00 0F 00 00 00 00 00 F7',
      );
      expect(
        hexOf(Kross2Protocol.ifxFxCtrlBusSysEx(0, 0, 0, isCombi: true)),
        'F0 42 30 00 01 49 41 00 00 19 00 1E 00 00 00 00 00 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiIfxControlChSysEx(0, 0, 15)),
        'F0 42 30 00 01 49 41 00 00 19 00 2F 00 00 00 00 0F F7',
      );
      expect(
        hexOf(Kross2Protocol.ifxSend1SysEx(0, 0, 127, isCombi: true)),
        'F0 42 30 00 01 49 41 00 00 19 00 14 00 00 00 00 7F F7',
      );
      expect(
        hexOf(Kross2Protocol.ifxSend2SysEx(0, 0, 127, isCombi: true)),
        'F0 42 30 00 01 49 41 00 00 19 00 19 00 00 00 00 7F F7',
      );
      expect(
        hexOf(Kross2Protocol.combiIfxControlChSysEx(0, 1, 17)),
        'F0 42 30 00 01 49 41 00 00 19 00 30 00 00 00 00 11 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiIfxControlChSysEx(0, 2, 17)),
        'F0 42 30 00 01 49 41 00 00 19 00 31 00 00 00 00 11 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiIfxControlChSysEx(0, 3, 17)),
        'F0 42 30 00 01 49 41 00 00 19 00 32 00 00 00 00 11 F7',
      );
      expect(
        hexOf(Kross2Protocol.combiIfxControlChSysEx(0, 4, 17)),
        'F0 42 30 00 01 49 41 00 00 19 00 33 00 00 00 00 11 F7',
      );

      // 2. Verifikasi RX parsing -> langsung sinkron ke state Combi Timbre 1 & IFX1..5
      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      addTearDown(() {
        editor.dispose();
        midi.dispose();
      });

      final rxPackets = <Uint8List>[
        Kross2Protocol.combiTimbreBusSelectSysEx(0, 0, 'DKit'),
        Kross2Protocol.combiTimbreCtrlBusSysEx(0, 0, 2),
        Kross2Protocol.combiTimbreSend1SysEx(0, 0, 127),
        Kross2Protocol.combiTimbreSend2SysEx(0, 0, 99),
        Kross2Protocol.ifxEffectSelectSysEx(0, 0, 8, isCombi: true),
        Kross2Protocol.ifxOnOffSysEx(0, 0, true, isCombi: true),
        Kross2Protocol.ifxPanSysEx(0, 0, 65, isCombi: true),
        Kross2Protocol.ifxBusSysEx(0, 0, 1, isCombi: true),
        Kross2Protocol.ifxFxCtrlBusSysEx(0, 0, 1, isCombi: true),
        Kross2Protocol.ifxSend1SysEx(0, 0, 120, isCombi: true),
        Kross2Protocol.ifxSend2SysEx(0, 0, 110, isCombi: true),
        Kross2Protocol.ifxChainOnOffSysEx(0, 0, true, isCombi: true),
        Kross2Protocol.ifxChainToSysEx(0, 0, 3, isCombi: true),
        Kross2Protocol.combiIfxControlChSysEx(0, 0, 15),
        Kross2Protocol.combiIfxControlChSysEx(0, 1, 17),
        Kross2Protocol.combiIfxControlChSysEx(0, 4, 17),
      ];
      for (final pkt in rxPackets) {
        editor.processIncomingMidiForTest(pkt);
      }

      expect(editor.combiTimbres[0].ifxBusSelect, 'DKit');
      expect(editor.combiTimbres[0].ifxCtrlBus, 'FC2');
      expect(editor.combiTimbres[0].ifxSend1, 127);
      expect(editor.combiTimbres[0].ifxSend2, 99);
      expect(editor.ifxSlots[0].effectTypeId, 8);
      expect(editor.ifxSlots[0].enabled, isTrue);
      expect(editor.ifxSlots[0].pan, 65);
      expect(editor.ifxSlots[0].busSelect, 'Off');
      expect(editor.ifxSlots[0].fxControlBus, 'FC1');
      expect(editor.ifxSlots[0].send1, 120);
      expect(editor.ifxSlots[0].send2, 110);
      expect(editor.ifxSlots[0].chainNext, isTrue);
      expect(editor.ifxSlots[0].chainTo, 5);
      expect(editor.ifxSlots[0].controlCh, '16');
      expect(editor.ifxSlots[1].controlCh, 'All Routed');
      expect(editor.ifxSlots[4].controlCh, 'All Routed');

      // 3. Verifikasi TX dari updateIfx(..., isCombi: true) mengirim Grup 00 00 19 00 & Control Ch 2F..33
      final diag = Kross2DiagnosticService.instance;
      diag.clearMidiLogs();
      editor.updateIfx(1, editor.ifxSlots[1].copyWith(controlCh: 'Global Channel'), isCombi: true);
      expect(
        diag.midiLogs.any(
          (l) =>
              l.direction == MidiLogDirection.tx &&
              l.hex == 'F0 42 30 00 01 49 41 00 00 19 00 30 00 00 00 00 10 F7',
        ),
        isTrue,
      );
    });

    testWidgets(
      'DKit IFX Patch enables when Bus Select == DKit (PROG & COMBI) + E. Step Edit Play, Custom Sampler & Save/Load MIDI UI (Landscape & Portrait)',
      (tester) async {
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final size in const [Size(1280, 800), Size(390, 844)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final midi = Kross2MidiService();
          final editor = Kross2EditorState(midi);
          final db = VoiceDatabaseRepository();
          final diag = Kross2DiagnosticService.instance;
          diag.clearMidiLogs();
          addTearDown(() {
            editor.dispose();
            midi.dispose();
            db.dispose();
          });

          // A. PROG mode IFX -> DKit IFX Patch nonaktif saat Bus Select != DKit, aktif saat Bus Select == DKit
          await tester.pumpWidget(
            MultiProvider(
              providers: [
                ChangeNotifierProvider<Kross2MidiService>.value(value: midi),
                ChangeNotifierProvider<Kross2EditorState>.value(value: editor),
                ChangeNotifierProvider<VoiceDatabaseRepository>.value(value: db),
              ],
              child: const MaterialApp(home: Scaffold(body: IfxPage(isCombi: false))),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'PROG IFX DKit panel at $size');
          expect(find.byKey(const ValueKey('prog_dkit_ifx_patch_panel')), findsOneWidget);
          expect(find.byKey(const ValueKey('prog_dkit_patch_hint')), findsOneWidget);
          expect(ProgFxRoutingSchema.dkitIfxPatchOptions, ['L/R', 'IFX1', 'IFX2', 'IFX3', 'IFX4', 'IFX5', 'Off']);

          editor.updateProgFxBusSend(busSelect: 'DKit');
          await tester.pumpAndSettle();
          expect(find.byKey(const ValueKey('prog_dkit_patch_hint')), findsNothing);
          editor.updateProgDkitIfxPatch(0, 'L/R');
          editor.updateProgDkitIfxPatch(4, 'Off');
          await tester.pumpAndSettle();
          expect(editor.progDkitIfxPatch[0], 'L/R');
          expect(editor.progDkitIfxPatch[4], 'Off');

          // B. COMBI mode: F. IFX DKit banner + E. Step (Edit Play, Sound Source, Custom Sampler, Save/Load MIDI, Bitmask TX)
          await tester.pumpWidget(_wrapCombiApp(midi: midi, editor: editor, db: db));
          await tester.pumpAndSettle();

          final fTab = find.byKey(const ValueKey('combi_main_tab_5'));
          await tester.ensureVisible(fTab);
          await tester.tap(fTab);
          await tester.pumpAndSettle();
          expect(find.text('Set Bus Select ke DKit untuk mengaktifkan DKit IFX Patch'), findsOneWidget);

          editor.updateCombiTimbre(0, ifxBusSelect: 'DKit', dkitIfxPatchSlotIndex: 0, dkitIfxPatchTarget: 'L/R');
          await tester.pumpAndSettle();
          expect(editor.combiTimbres[0].dkitIfxPatch[0], 'L/R');
          expect(find.textContaining('DKit IFX Patch aktif (T1)'), findsOneWidget);

          final eTab = find.byKey(const ValueKey('combi_main_tab_4'));
          await tester.ensureVisible(eTab);
          await tester.tap(eTab);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Combi E. Step updated UI at $size');

          expect(find.byKey(const ValueKey('step_seq_edit_play_btn')), findsOneWidget);
          expect(find.byKey(const ValueKey('step_seq_sound_source_dropdown')), findsOneWidget);
          expect(find.byKey(const ValueKey('step_seq_save_midi_btn')), findsOneWidget);
          expect(find.byKey(const ValueKey('step_seq_load_midi_btn')), findsOneWidget);

          if (size.width >= 1000) {
            // Uji TX SysEx Bitmask 12-bit saat menaruh note di Grid
            diag.clearMidiLogs();
            editor.combiStepSeq.clearAll();
            await tester.tap(find.byKey(const ValueKey('step_tool_draw')));
            await tester.pumpAndSettle();
            final gridFinder = find.byKey(const ValueKey('step_grid_interactive_surface'));
            await tester.ensureVisible(gridFinder);
            await tester.pumpAndSettle();
            final rect = tester.getRect(gridFinder);
            // Step 1 (kolom 0), Tone 01 (baris terbawah) -> bitmask 0x01 di Index 0x1B
            await tester.tapAt(Offset(rect.left + 10, rect.bottom - 10));
            await tester.pump(const Duration(milliseconds: 80));
            expect(
              diag.midiLogs.any(
                (l) =>
                    l.direction == MidiLogDirection.tx &&
                    l.hex == 'F0 42 30 00 01 49 41 00 00 08 00 1B 00 00 00 00 01 F7',
              ),
              isTrue,
              reason: 'Menggambar Tone 01 di Step 1 harus mengirim SysEx Bitmask 0x01 di Index 0x1B',
            );

            // Uji switch ke Mode Custom Sampler pada 4. Instrument
            final samplerModeChip = find.byKey(const ValueKey('step_inst_mode_sampler'));
            await tester.scrollUntilVisible(
              samplerModeChip,
              250,
              scrollable: find.descendant(
                of: find.byKey(const ValueKey('step_seq_page_combi')),
                matching: find.byType(Scrollable),
              ).first,
            );
            await tester.pumpAndSettle();
            await tester.tap(samplerModeChip);
            await tester.pumpAndSettle();
            expect(find.byKey(const ValueKey('step_seq_custom_sampler_panel')), findsOneWidget);
            expect(find.byKey(const ValueKey('step_sampler_pick_1')), findsOneWidget);
            expect(find.byKey(const ValueKey('step_sampler_pad_1')), findsOneWidget);
          }
        }
      },
    );

    test('E. Step Dynamic Tone 1-12 labels & CustomMappingService persistence + TX/RX override (17B/18B SysEx & CC)', () async {
      // 1. Nama Dinamis Tone 1-12 mengikuti Program Drum Kit, 4. Instrument, Custom Sampler & fallback GM
      final tone1 = StepSeqCatalog.defaultTones().first;
      expect(
        StepSeqCatalog.dynamicToneLabel(
          program: '000: Rock Kit',
          tone: tone1,
          mode: StepSeqInstrumentMode.korgKross2,
        ).shortName,
        'Rock Kick',
      );
      expect(
        StepSeqCatalog.dynamicToneLabel(
          program: '023: Nu EDM Kit',
          tone: tone1,
          mode: StepSeqInstrumentMode.korgKross2,
        ).shortName,
        'EDM Kick',
      );
      expect(
        StepSeqCatalog.dynamicToneLabel(
          program: '055: Industrial Kit',
          tone: tone1,
          mode: StepSeqInstrumentMode.korgKross2,
        ).shortName,
        'Ind. Kick',
      );
      // Fallback GM Drum standar untuk program tanpa pemetaan khusus
      expect(
        StepSeqCatalog.dynamicToneLabel(
          program: '099: Unknown Custom Kit',
          tone: tone1,
          mode: StepSeqInstrumentMode.korgKross2,
        ).shortName,
        'Kick',
      );
      // Mengikuti perubahan manual di 4. Instrument
      tone1.instrumentLabel = 'B1: Sub Punch Kick';
      final customInst = StepSeqCatalog.dynamicToneLabel(
        program: '000: Rock Kit',
        tone: tone1,
        mode: StepSeqInstrumentMode.korgKross2,
      );
      expect(customInst.shortName, 'Sub Punch Kick');
      expect(customInst.fullTooltip, contains('000: Rock Kit'));
      expect(customInst.fullTooltip, contains('#35'));
      // Mengikuti Custom Sampler (audio lokal & Sample Pad)
      tone1.customSampleName = 'punchy_808.wav';
      expect(
        StepSeqCatalog.dynamicToneLabel(
          program: '000: Rock Kit',
          tone: tone1,
          mode: StepSeqInstrumentMode.customSampler,
        ).shortName,
        'punchy_808',
      );
      tone1.padSamplerTrigger = 4;
      expect(
        StepSeqCatalog.dynamicToneLabel(
          program: '000: Rock Kit',
          tone: tone1,
          mode: StepSeqInstrumentMode.customSampler,
        ).shortName,
        'Pad 04',
      );

      // 2. CustomMappingService persistence (user_ifx_mfx_mappings.json), export/import, reset & TX/RX override
      final tmpDir = Directory.systemTemp.createTempSync('kross2_custom_map_test_');
      final tmpPath = '${tmpDir.path}/user_ifx_mfx_mappings.json';
      final svc = CustomMappingService.instance;
      svc.resetForTest(customFilePath: tmpPath);
      addTearDown(() {
        svc.resetForTest();
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      });

      await svc.init(customFilePath: tmpPath);
      expect(svc.mappingCount, 0);

      // Capture 18B SysEx untuk combi.ifx1.pan -> Grup 00 00 1A 00, Index 11
      svc.startLearning(paramId: 'combi.ifx1.pan', label: 'IFX1 Pan', minValue: 0, maxValue: 127);
      final customRxPkt = Uint8List.fromList([
        0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41,
        0x00, 0x00, 0x1A, 0x00, 0x11,
        0x00, 0x00, 0x00, 0x00, 0x55, 0xF7,
      ]);
      final captured = svc.captureIncomingMidi(customRxPkt);
      expect(captured, isNotNull);
      expect(captured!.packetLength, 18);
      expect(captured.groupHex, '00 00 1A 00');
      expect(captured.indexHex, '11');
      expect(svc.lastConfirmationMessage, contains('Tersimpan!'));

      // Capture MIDI CC untuk prog.mfx1.return -> Ch 1, CC#91
      svc.startLearning(paramId: 'prog.mfx1.return', label: 'MFX1 Return 1', minValue: 0, maxValue: 127);
      final ccCaptured = svc.captureIncomingMidi(Uint8List.fromList([0xB0, 91, 80]));
      expect(ccCaptured, isNotNull);
      expect(ccCaptured!.protocol, CustomMappingProtocol.cc);
      expect(ccCaptured.ccNumber, 91);

      // Verifikasi file JSON tersimpan & termuat otomatis lewat init()
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final exported = svc.exportJson();
      expect(File(tmpPath).existsSync(), isTrue);
      svc.resetForTest(customFilePath: tmpPath);
      await svc.init(customFilePath: tmpPath);
      expect(svc.mappingCount, 2);
      expect(svc.mappingFor('combi.ifx1.pan')?.indexByte, 0x11);
      expect(svc.mappingFor('prog.mfx1.return')?.ccNumber, 91);

      // Verifikasi TX & RX override di Kross2MidiService / Kross2EditorState
      final midi = Kross2MidiService();
      final editor = Kross2EditorState(midi);
      final diag = Kross2DiagnosticService.instance;
      addTearDown(() {
        editor.dispose();
        midi.dispose();
      });

      diag.clearMidiLogs();
      editor.updateIfx(0, editor.ifxSlots[0].copyWith(chainNext: false, pan: 90), isCombi: true);
      expect(
        diag.midiLogs.any(
          (l) =>
              l.direction == MidiLogDirection.tx &&
              l.hex == 'F0 42 30 00 01 49 41 00 00 1A 00 11 00 00 00 00 5A F7',
        ),
        isTrue,
        reason: 'TX IFX1 Pan harus memakai override CustomMappingService (Grup 00 00 1A 00, Index 11)',
      );

      // RX custom packet langsung menggerakkan IFX1 Pan ke 0x55 (85)
      editor.processIncomingMidiForTest(customRxPkt);
      expect(editor.ifxSlots[0].pan, 85);

      // Reset & Import ulang
      await svc.resetParam('combi.ifx1.pan');
      expect(svc.mappingFor('combi.ifx1.pan'), isNull);
      await svc.resetAll();
      expect(svc.mappingCount, 0);
      final importedCount = await svc.importJson(exported);
      expect(importedCount, 2);
    });

    testWidgets(
      'Combi F. IFX merges Routing & Mixer into 1 row on wide screen + ASSIGN Mode UI works in F. IFX & G. MFX (Landscape & Portrait)',
      (tester) async {
        final svc = CustomMappingService.instance;
        final tmpDir = Directory.systemTemp.createTempSync('kross2_assign_ui_');
        svc.resetForTest(customFilePath: '${tmpDir.path}/user_ifx_mfx_mappings.json');
        addTearDown(() {
          svc.resetForTest();
          if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        for (final size in const [Size(1280, 800), Size(390, 844)]) {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;

          final midi = Kross2MidiService();
          final editor = Kross2EditorState(midi);
          final db = VoiceDatabaseRepository();
          addTearDown(() {
            editor.dispose();
            midi.dispose();
            db.dispose();
          });

          await tester.pumpWidget(_wrapCombiApp(midi: midi, editor: editor, db: db));
          await tester.pumpAndSettle();

          // Pindah ke Combi F. IFX
          final fTab = find.byKey(const ValueKey('combi_main_tab_5'));
          await tester.ensureVisible(fTab);
          await tester.tap(fTab);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Combi F. IFX with ASSIGN toolbar at $size');

          expect(find.byKey(const ValueKey('fx_assign_mode_toggle')), findsOneWidget);
          expect(find.byKey(const ValueKey('fx_assign_export_btn')), findsOneWidget);
          expect(find.byKey(const ValueKey('fx_assign_import_btn')), findsOneWidget);
          expect(find.byKey(const ValueKey('fx_assign_reset_btn')), findsOneWidget);

          if (size.width >= 1000) {
            // Verifikasi 2 panel IFX sejajar 1 baris horizontal di layar lebar
            expect(find.byKey(const ValueKey('combi_ifx_merged_row')), findsOneWidget);

            // Alur Mode ASSIGN end-to-end: toggle ASSIGN -> klik knob IFX1 Pan -> terima SysEx -> Tersimpan!
            await tester.tap(find.byKey(const ValueKey('fx_assign_mode_toggle')));
            await tester.pumpAndSettle();
            expect(svc.assignMode, isTrue);

            final panTarget = find.byKey(const ValueKey('fx_assign_target_combi.ifx1.pan'));
            await tester.ensureVisible(panTarget);
            await tester.tap(panTarget);
            await tester.pumpAndSettle();
            expect(find.byKey(const ValueKey('fx_assign_listening_banner')), findsOneWidget);
            expect(find.textContaining('Menunggu input SysEx/CC dari Korg Kross 2 untuk: IFX1 Pan'), findsOneWidget);

            // Inject SysEx 18B dari hardware Kross 2
            editor.processIncomingMidiForTest(Uint8List.fromList([
              0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41,
              0x00, 0x00, 0x19, 0x00, 0x0A,
              0x00, 0x00, 0x00, 0x00, 0x44, 0xF7,
            ]));
            await tester.pumpAndSettle();
            expect(find.byKey(const ValueKey('fx_assign_saved_banner')), findsOneWidget);
            expect(find.textContaining('Tersimpan!'), findsOneWidget);
            expect(find.byKey(const ValueKey('fx_assigned_badge_combi.ifx1.pan')), findsOneWidget);
          } else {
            expect(find.byKey(const ValueKey('combi_ifx_stacked_col')), findsOneWidget);
          }

          // Pindah ke Combi G. MFX -> verifikasi ASSIGN toolbar muncul & bebas overflow
          final gTab = find.byKey(const ValueKey('combi_main_tab_6'));
          await tester.ensureVisible(gTab);
          await tester.tap(gTab);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Combi G. MFX with ASSIGN toolbar at $size');
          expect(find.byKey(const ValueKey('fx_assign_toolbar_c_mfx')), findsOneWidget);
        }
      },
    );
  });
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:kross2_controller/arranger/audio_sample_router.dart';
import 'package:kross2_controller/arranger/chord_recognizer.dart';
import 'package:kross2_controller/arranger/midi_output_router.dart';
import 'package:kross2_controller/arranger/parsers/style_loader.dart';
import 'package:kross2_controller/arranger/style_control_bar.dart';
import 'package:kross2_controller/arranger/style_engine.dart';
import 'package:kross2_controller/arranger/style_model.dart';
import 'package:kross2_controller/core/midi/kross2_midi_service.dart';
import 'package:kross2_controller/state/kross2_editor_state.dart';
import 'package:kross2_controller/ui/panels/combi_seq_pages.dart';
import 'package:kross2_controller/ui/panels/style_arranger_page.dart';

class _FakeGeneralMidiHook implements LocalGeneralMidiSynthHook {
  final List<String> log = [];

  @override
  String get engineName => 'Fake FluidSynth GM';

  @override
  bool get isReady => true;

  @override
  void sendNoteOn(int channel, int note, int velocity) => log.add('ON:$channel:$note:$velocity');

  @override
  void sendNoteOff(int channel, int note, {int velocity = 0}) => log.add('OFF:$channel:$note');

  @override
  void sendControlChange(int channel, int cc, int value) => log.add('CC:$channel:$cc:$value');

  @override
  void sendProgramChange(int channel, int program) => log.add('PC:$channel:$program');

  @override
  void sendPitchBend(int channel, int lsb, int msb) => log.add('PB:$channel:$lsb:$msb');

  @override
  void sendRawBytes(Uint8List bytes) => log.add('RAW:${bytes.length}');
}

// -----------------------------------------------------------------------------
// Binary fixture builders for Yamaha SFF2, Korg Pa, Roland STL/SMF & Plain SMF
// -----------------------------------------------------------------------------

List<int> _be16(int v) => [(v >> 8) & 0xFF, v & 0xFF];
List<int> _be32(int v) => [(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF];

List<int> _vlq(int value) {
  var v = value;
  final out = <int>[v & 0x7F];
  v >>= 7;
  while (v > 0) {
    out.insert(0, (v & 0x7F) | 0x80);
    v >>= 7;
  }
  return out;
}

List<int> _metaMarker(int delta, String text) {
  final bytes = latin1.encode(text);
  return [..._vlq(delta), 0xFF, 0x06, ..._vlq(bytes.length), ...bytes];
}

List<int> _chunk(String fourCc, List<int> payload) =>
    [...latin1.encode(fourCc), ..._be32(payload.length), ...payload];

Uint8List _buildYamahaSff2Fixture() {
  final trk = <int>[
    // Track Name
    ..._vlq(0), 0xFF, 0x03, ..._vlq(10), ...latin1.encode('WorshipSFF'),
    // Tempo 120 BPM (500000 us)
    ..._vlq(0), 0xFF, 0x51, 0x03, 0x07, 0xA1, 0x20,
    // Time Signature 4/4
    ..._vlq(0), 0xFF, 0x58, 0x04, 0x04, 0x02, 0x18, 0x08,
    ..._metaMarker(0, 'SFF2'),
    ..._metaMarker(0, 'SInt'),
    // Intro A (1 bar = 1920 ticks)
    ..._metaMarker(0, 'Intro A'),
    ..._vlq(0), 0x99, 36, 100, // Ch 10 Drum Kick
    ..._vlq(480), 0x89, 36, 0,
    // Main A (1 bar = 1920 ticks)
    ..._metaMarker(1440, 'Main A'),
    ..._vlq(0), 0x90, 72, 100, // Ch 1 (right-hand manual note -> MUST be dropped!)
    ..._vlq(0), 0x9A, 36, 100, // Ch 11 Bass C2
    ..._vlq(0), 0x9C, 60, 90, // Ch 13 Piano C4
    ..._vlq(480), 0x8A, 36, 0,
    ..._vlq(0), 0x8C, 60, 0,
    // Fill In AA (1 bar)
    ..._metaMarker(1440, 'Fill In AA'),
    ..._vlq(0), 0x99, 38, 110,
    ..._vlq(480), 0x89, 38, 0,
    // Fill In BA (Break, 1 bar)
    ..._metaMarker(1440, 'Fill In BA'),
    ..._vlq(0), 0x99, 49, 108,
    ..._vlq(480), 0x89, 49, 0,
    // Ending A (1 bar)
    ..._metaMarker(1440, 'Ending A'),
    ..._vlq(0), 0x9A, 36, 95,
    ..._vlq(1920), 0x8A, 36, 0,
    // End of track
    ..._vlq(0), 0xFF, 0x2F, 0x00,
  ];

  // CASM -> CSEG -> Sdec("Main A") + Ctb2 (src Ch 12 [0x0C] -> dest Ch 12 [0x0C], root=C, NTR=RootFixed)
  final sdec = _chunk('Sdec', latin1.encode('Main A'));
  final ctb2Payload = List<int>.filled(40, 0);
  ctb2Payload[0] = 12; // src Ch 13 (0-based 12)
  final lbl = latin1.encode('PianoCmp');
  for (var i = 0; i < 8; i++) {
    ctb2Payload[1 + i] = lbl[i];
  }
  ctb2Payload[9] = 12; // dest Ch 13
  ctb2Payload[18] = 0; // sourceRoot = C
  ctb2Payload[28] = 1; // range_mid NTR = RootFixed
  ctb2Payload[30] = 7; // HighKey = G
  ctb2Payload[31] = 48; // NoteLow
  ctb2Payload[32] = 84; // NoteHigh
  final ctb2 = _chunk('Ctb2', ctb2Payload);
  final cseg = _chunk('CSEG', [...sdec, ...ctb2]);
  final casm = _chunk('CASM', cseg);

  final mthd = _chunk('MThd', [..._be16(0), ..._be16(1), ..._be16(480)]);
  final mtrk = _chunk('MTrk', trk);
  return Uint8List.fromList([...mthd, ...mtrk, ...casm]);
}

Uint8List _buildKorgPaBinaryFixture() {
  // Header: 'KORG' + PPQ(384) + BPM*10(1150 -> 115.0) + 4/4 + 16B name
  final nameBytes = List<int>.filled(16, 0);
  final rawName = latin1.encode('Pa4X Dangdut');
  for (var i = 0; i < rawName.length; i++) {
    nameBytes[i] = rawName[i];
  }

  List<int> elemChunk(int elemIdx, int cvVariant, int bars, List<List<int>> evs) {
    final payload = <int>[elemIdx, cvVariant, bars];
    for (final e in evs) {
      payload.addAll(e);
    }
    return _chunk('ELEM', payload);
  }

  // Var 1 (elem 0), Fill 1 Major (elem 7, cv 0), Fill 1 7th (elem 7, cv 2), Break (elem 11)
  final var1 = elemChunk(0, 0, 1, [
    [..._be16(0), 0, 0, 36, 100], // Drum Kick
    [..._be16(192), 0, 1, 36, 0],
    [..._be16(0), 2, 0, 36, 98], // Bass C2
    [..._be16(384), 2, 1, 36, 0],
  ]);
  final fill1Maj = elemChunk(7, 0, 1, [
    [..._be16(0), 4, 0, 60, 90], // Acc2 Piano C4
    [..._be16(384), 4, 1, 60, 0],
  ]);
  final fill1Seventh = elemChunk(7, 2, 1, [
    [..._be16(0), 4, 0, 60, 90],
    [..._be16(0), 4, 0, 70, 88], // Dedicated 7th Bb4
    [..._be16(384), 4, 1, 60, 0],
    [..._be16(384), 4, 1, 70, 0],
  ]);
  final brk = elemChunk(11, 0, 1, [
    [..._be16(0), 0, 0, 49, 105],
  ]);

  return Uint8List.fromList([
    ...latin1.encode('KORG'),
    ..._be16(384),
    ..._be16(1150),
    4,
    4,
    ...nameBytes,
    ...var1,
    ...fill1Maj,
    ...fill1Seventh,
    ...brk,
  ]);
}

Uint8List _buildRolandSmfFixture() {
  final trk = <int>[
    ..._metaMarker(0, 'Original'),
    ..._vlq(0), 0x99, 36, 100,
    ..._vlq(480), 0x89, 36, 0,
    ..._metaMarker(1440, 'Variation'),
    ..._vlq(0), 0x9A, 36, 96,
    ..._vlq(480), 0x8A, 36, 0,
    ..._metaMarker(1440, 'Fill To Var 7th'),
    ..._vlq(0), 0x9C, 70, 90,
    ..._vlq(480), 0x8C, 70, 0,
    ..._metaMarker(1440, 'Ending'),
    ..._vlq(0), 0x99, 49, 100,
    ..._vlq(1920), 0x89, 49, 0,
    ..._vlq(0), 0xFF, 0x2F, 0x00,
  ];
  return Uint8List.fromList([
    ..._chunk('MThd', [..._be16(0), ..._be16(1), ..._be16(480)]),
    ..._chunk('MTrk', trk),
  ]);
}

Uint8List _buildPlainMidiFixture() {
  final trk = <int>[
    ..._vlq(0), 0x90, 60, 100, // Ch 1 note -> should be remapped out of Ch 1..3 into Ch 11..16!
    ..._vlq(480), 0x80, 60, 0,
    ..._vlq(1440), 0xFF, 0x2F, 0x00,
  ];
  return Uint8List.fromList([
    ..._chunk('MThd', [..._be16(0), ..._be16(1), ..._be16(480)]),
    ..._chunk('MTrk', trk),
  ]);
}

void main() {
  group('1. Universal Style Model & 16-Channel COMBI Map', () {
    test('Supports all 15 sections across 4 groups & protects COMBI Ch 1–3', () {
      expect(StyleSectionId.values.length, 15);
      expect(StyleSectionId.values.where((s) => s.group == StyleSectionGroup.intro).length, 3);
      expect(StyleSectionId.values.where((s) => s.group == StyleSectionGroup.main).length, 4);
      expect(StyleSectionId.values.where((s) => s.group == StyleSectionGroup.fillBreak).length, 5);
      expect(StyleSectionId.values.where((s) => s.group == StyleSectionGroup.ending).length, 3);

      // COMBI Channel protection & roles
      for (final rh in [0, 1, 2]) {
        expect(Kross2CombiChannelMap.isRightHandProtected(rh), isTrue);
        expect(Kross2CombiChannelMap.isAccompanimentChannel(rh), isFalse);
      }
      expect(Kross2CombiChannelMap.isNonTransposedChannel(8), isTrue); // Ch 9 Perc
      expect(Kross2CombiChannelMap.isNonTransposedChannel(9), isTrue); // Ch 10 Drums
      expect(Kross2CombiChannelMap.isBassChannel(10), isTrue); // Ch 11 Bass
      for (final ch in [11, 12, 13, 14, 15]) {
        expect(Kross2CombiChannelMap.isHarmonicChannel(ch), isTrue); // Ch 12..16
      }

      final builtIn = UniversalStyle.createBuiltInStagePop();
      expect(builtIn.fillChord7Enabled, isTrue);
      for (final id in StyleSectionId.values) {
        expect(builtIn.hasSection(id), isTrue, reason: 'Built-in style should include $id');
      }
      expect(builtIn.sections[StyleSectionId.fillA]!.hasDedicatedSeventhTrack, isTrue);
      expect(builtIn.sections[StyleSectionId.breakFill]!.hasDedicatedSeventhTrack, isTrue);
    });
  });

  group('2. Left-Hand Chord Recognizer (9 qualities + inversions + slash chords)', () {
    test('Recognizes Major, Minor, 7th, Maj7, m7, m7b5, Sus4, Dim, Aug and slash chords', () {
      expect(ChordRecognizer.detectFromMidiNotes([48, 52, 55])?.displayName, 'C'); // C Major
      expect(ChordRecognizer.detectFromMidiNotes([45, 48, 52])?.displayName, 'Am'); // A Minor
      expect(ChordRecognizer.detectFromMidiNotes([43, 47, 50, 53])?.displayName, 'G7'); // G7
      expect(ChordRecognizer.detectFromMidiNotes([41, 45, 48, 52])?.displayName, 'Fmaj7'); // Fmaj7
      expect(ChordRecognizer.detectFromMidiNotes([50, 53, 57, 60])?.displayName, 'Dm7'); // Dm7
      expect(ChordRecognizer.detectFromMidiNotes([47, 50, 53, 57])?.displayName, 'Bm7b5'); // Bm7b5
      expect(ChordRecognizer.detectFromMidiNotes([50, 55, 57])?.displayName, 'Dsus4'); // Dsus4
      expect(ChordRecognizer.detectFromMidiNotes([49, 52, 55])?.displayName, 'C#dim'); // C#dim
      expect(ChordRecognizer.detectFromMidiNotes([48, 52, 56])?.displayName, 'Caug'); // Caug

      // Slash chords (different bass note)
      final cOverE = ChordRecognizer.detectFromMidiNotes([40, 48, 55]); // E2, C3, G3
      expect(cOverE?.displayName, 'C/E');
      expect(cOverE?.isSlashChord, isTrue);
      expect(cOverE?.root, 0);
      expect(cOverE?.bass, 4);

      final dOverFSharp = ChordRecognizer.detectFromMidiNotes([42, 50, 57]); // F#2, D3, A3
      expect(dOverFSharp?.displayName, 'D/F#');

      // Split point zone enforcement (default 59 / B2)
      final rec = ChordRecognizer();
      expect(rec.splitPoint, 59);
      expect(rec.noteOn(60, 100), isNull); // C3 is right-hand melody -> ignored
      expect(rec.hasHeldLeftNotes, isFalse);

      rec.noteOn(48, 95); // C3? No, C3=48 (C2=36, C3=48, B2=47/59 depending on Yamaha/Roland octave naming)
      rec.noteOn(51, 95); // Eb
      final cm = rec.noteOn(55, 95); // G
      expect(cm?.displayName, 'Cm');
      expect(cm?.toSeventhVariant().displayName, 'Cm7');
    });
  });

  group('3. Multi-Brand Style Parsers & Auto-Detector (StyleLoader)', () {
    final loader = StyleLoader();

    test('Auto-detects & parses Yamaha SFF2 (.sty) with CASM and drops right-hand Ch 1–3', () {
      final bytes = _buildYamahaSff2Fixture();
      final style = loader.loadFromBytes(bytes, fileName: 'Worship.prs');

      expect(style.brand, StyleBrand.yamahaSff);
      expect(style.sourceFormat, 'Yamaha SFF2');
      expect(style.name, 'WorshipSFF');
      expect(style.hasSection(StyleSectionId.intro1), isTrue);
      expect(style.hasSection(StyleSectionId.mainA), isTrue);
      expect(style.hasSection(StyleSectionId.fillA), isTrue);
      expect(style.hasSection(StyleSectionId.breakFill), isTrue);
      expect(style.hasSection(StyleSectionId.ending1), isTrue);

      final mainA = style.sections[StyleSectionId.mainA]!;
      // Ch 1 note (0x90) MUST NOT leak into accompaniment events!
      expect(mainA.events.any((e) => e.channel < 8), isFalse);
      // CASM Ctb2 config for Ch 13 (12) parsed as RootFixed with label 'PianoCmp'
      expect(mainA.configForChannel(12).ntr, NoteTranspositionRule.rootFixed);
      expect(mainA.configForChannel(12).label, 'PianoCmp');
    });

    test('Auto-detects & parses Korg Pa-Series (.sty) including CV3 7th fill sub-track', () {
      final bytes = _buildKorgPaBinaryFixture();
      final style = loader.loadFromBytes(bytes, fileName: 'Dangdut.sty');

      expect(style.brand, StyleBrand.korgPa);
      expect(style.name, 'Pa4X Dangdut');
      expect(style.defaultBpm, closeTo(115.0, 0.1));
      expect(style.hasSection(StyleSectionId.mainA), isTrue);
      expect(style.hasSection(StyleSectionId.fillA), isTrue);
      expect(style.hasSection(StyleSectionId.breakFill), isTrue);
      expect(style.sections[StyleSectionId.fillA]!.hasDedicatedSeventhTrack, isTrue);
      expect(style.sections[StyleSectionId.fillA]!.seventhEvents.any((e) => e.data1 == 70), isTrue);
    });

    test('Auto-detects & parses Roland (.stl) SMF marker style', () {
      final bytes = _buildRolandSmfFixture();
      final style = loader.loadFromBytes(bytes, fileName: 'PopBallad.stl');

      expect(style.brand, StyleBrand.roland);
      expect(style.hasSection(StyleSectionId.mainA), isTrue);
      expect(style.hasSection(StyleSectionId.mainB), isTrue);
      expect(style.hasSection(StyleSectionId.fillB), isTrue);
      expect(style.hasSection(StyleSectionId.ending1), isTrue);
      expect(style.sections[StyleSectionId.fillB]!.hasDedicatedSeventhTrack, isTrue);
    });

    test('Falls back cleanly to SmfFallbackParser for plain .mid and protects Ch 1–3', () {
      final bytes = _buildPlainMidiFixture();
      final style = loader.loadFromBytes(bytes, fileName: 'Groove.mid');

      expect(style.brand, StyleBrand.smfFallback);
      expect(style.hasSection(StyleSectionId.mainA), isTrue);
      expect(style.sections[StyleSectionId.mainA]!.events.every((e) => e.channel >= 8), isTrue);
    });
  });

  group('4. StyleEngine Quantized Switching, Sync Start/Stop, Fill Chord 7 & Transposition', () {
    test('Quantized Main->AutoFill(7th)->Main, Ending auto-stop, Sync Start/Stop, and Ch 9–16 isolation', () {
      final midi = Kross2MidiService();
      final engine = StyleEngine(midi);
      final emitted = <ArrangerMidiOutEvent>[];
      engine.onMidiOutForTest = emitted.add;

      addTearDown(() {
        engine.dispose();
        midi.dispose();
      });

      // 1. SYNC START + SYNC STOP via incoming left-hand MIDI notes
      engine.setSyncStart(true);
      engine.setSyncStop(true);
      expect(engine.isPlaying, isFalse);

      // Right-hand note (64 > splitPoint 59) does NOT trigger Sync Start
      engine.processIncomingMidi(Uint8List.fromList([0x90, 64, 100]));
      expect(engine.isPlaying, isFalse);

      // Left-hand D Major chord (D=50, F#=54, A=57) triggers Sync Start!
      engine.processIncomingMidi(Uint8List.fromList([0x90, 50, 100]));
      engine.processIncomingMidi(Uint8List.fromList([0x90, 54, 100]));
      engine.processIncomingMidi(Uint8List.fromList([0x90, 57, 100]));
      expect(engine.isPlaying, isTrue);
      expect(engine.currentChord?.displayName, 'D');

      // Releasing all left-hand notes triggers Sync Stop & re-arms Sync Start
      engine.processIncomingMidi(Uint8List.fromList([0x80, 50, 0]));
      engine.processIncomingMidi(Uint8List.fromList([0x80, 54, 0]));
      engine.processIncomingMidi(Uint8List.fromList([0x80, 57, 0]));
      expect(engine.isPlaying, isFalse);
      expect(engine.syncStart, isTrue);

      // 2. Quantized Section Switching + AUTO FILL + FILL CHORD 7
      engine.setSyncStop(false);
      engine.setAutoFill(true);
      engine.setFillChord7Enabled(true);
      engine.triggerManualChord(const RecognizedChord(root: 0, quality: ChordQuality.major), triggerSyncStart: false);
      engine.selectSection(StyleSectionId.mainA);
      engine.start();
      expect(engine.activeSection, StyleSectionId.mainA);

      // Advance half a bar (960 ticks) and request Main B -> queues Fill B (quantized!)
      engine.advanceTicksForTest(960);
      engine.selectSection(StyleSectionId.mainB);
      expect(engine.activeSection, StyleSectionId.mainA); // Belum pindah sebelum batas bar!
      expect(engine.pendingSection, StyleSectionId.fillB);

      // Finish remaining 960 ticks of Main A -> switches precisely at bar boundary to Fill B!
      emitted.clear();
      engine.advanceTicksForTest(960);
      expect(engine.activeSection, StyleSectionId.fillB);
      expect(engine.isFillChord7ActiveNow, isTrue);
      expect(engine.chordDisplayText, 'C7');

      // Step through Fill B -> emits dedicated 7th note (Bb4 = 70 on Ch 13 / idx 12) and transitions to Main B
      engine.advanceTicksForTest(1920);
      expect(emitted.any((e) => e.isNoteOn && e.channel == Kross2CombiChannelMap.chPianoComping && e.note == 70), isTrue);
      expect(engine.activeSection, StyleSectionId.mainB);
      expect(engine.isFillChord7ActiveNow, isFalse);

      // 3. Ending 1 quantized transition & auto-stop
      engine.selectSection(StyleSectionId.ending1);
      expect(engine.pendingSection, StyleSectionId.ending1);
      engine.advanceTicksForTest(1920); // finish Main B bar -> enter Ending 1
      expect(engine.activeSection, StyleSectionId.ending1);
      engine.advanceTicksForTest(1920); // finish Ending 1 bar -> auto-stop!
      expect(engine.isPlaying, isFalse);

      // 4. Verify NO event ever touched protected right-hand channels Ch 1–3 (0..2)
      expect(emitted.any((e) => e.channel < 8), isFalse);

      // 5. Verify transposition rules: Drums/Perc untouched, Slash Bass follows bass note
      final drumCfg = ChannelTranspositionConfig.defaultForKross2Channel(Kross2CombiChannelMap.chDrums);
      final bassCfg = ChannelTranspositionConfig.defaultForKross2Channel(Kross2CombiChannelMap.chBass);
      final pianoCfg = ChannelTranspositionConfig.defaultForKross2Channel(Kross2CombiChannelMap.chPianoComping);
      const chordCOverE = RecognizedChord(root: 0, bass: 4, quality: ChordQuality.major);
      const chordCMinor = RecognizedChord(root: 0, quality: ChordQuality.minor);

      expect(StyleEngine.transposeNoteForChannel(rawNote: 36, config: drumCfg, chord: chordCOverE), 36);
      expect(StyleEngine.transposeNoteForChannel(rawNote: 36, config: bassCfg, chord: chordCOverE) % 12, 4); // E bass
      expect(StyleEngine.transposeNoteForChannel(rawNote: 64, config: pianoCfg, chord: chordCMinor), 63); // E4 -> Eb4
    });
  });

  group('5. StyleControlBar Stage UI Widget Test', () {
    testWidgets('Renders all 15 section buttons, Chord Display, toggles, and responds to taps', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final midi = Kross2MidiService();
      final engine = StyleEngine(midi);
      addTearDown(() {
        engine.dispose();
        midi.dispose();
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<StyleEngine>.value(
          value: engine,
          child: const MaterialApp(
            home: Scaffold(
              body: StyleArrangerScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Verify status controls
      expect(find.byKey(const ValueKey('arranger_chord_display')), findsOneWidget);
      expect(find.byKey(const ValueKey('arranger_load_style_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('arranger_bpm_text')), findsOneWidget);
      expect(find.text('ACMP'), findsOneWidget);
      expect(find.text('SYNC START'), findsOneWidget);
      expect(find.text('SYNC STOP'), findsOneWidget);
      expect(find.text('FILL 7th'), findsOneWidget);
      expect(find.text('SPLIT POINT'), findsOneWidget);

      // Verify all 15 section buttons across 4 groups
      for (final sec in StyleSectionId.values) {
        expect(find.byKey(ValueKey('arranger_sec_${sec.name}')), findsOneWidget);
      }
      expect(find.text('INTRO'), findsOneWidget);
      expect(find.text('MAIN'), findsOneWidget);
      expect(find.text('FILL & BREAK'), findsOneWidget);
      expect(find.text('ENDING'), findsOneWidget);

      // Tap FILL 7th toggle & section buttons
      expect(engine.fillChord7Enabled, isTrue);
      await tester.tap(find.byKey(const ValueKey('arranger_fill7_btn')));
      await tester.pumpAndSettle();
      expect(engine.fillChord7Enabled, isFalse);

      await tester.tap(find.byKey(const ValueKey('arranger_sec_breakFill')));
      await tester.pumpAndSettle();
      expect(engine.activeSection, StyleSectionId.breakFill);

      await tester.tap(find.byKey(const ValueKey('arranger_sec_intro3')));
      await tester.pumpAndSettle();
      expect(engine.activeSection, StyleSectionId.intro3);

      await tester.tap(find.byKey(const ValueKey('arranger_sec_ending2')));
      await tester.pumpAndSettle();
      expect(engine.activeSection, StyleSectionId.ending2);
    });
  });

  group('6. Tab STYLE Isolation, Multi-Target MIDI, Audio Sample Router, OTS/Reg & Scale Tuning', () {
    test('Leaving STYLE tab stops playback & sends CC#123 unless Background Style Play is enabled', () async {
      final midi = Kross2MidiService();
      final gmHook = _FakeGeneralMidiHook();
      final router = MidiOutputRouter(midi, initialTarget: StyleMidiTarget.generalMidi, generalMidiHook: gmHook);
      final engine = StyleEngine(midi, midiRouter: router);
      addTearDown(() {
        engine.dispose();
        midi.dispose();
      });

      engine.start();
      expect(engine.isPlaying, isTrue);
      gmHook.log.clear();

      // Default backgroundStylePlay == false -> onLeaveStyleTab stops & sends CC#123 on Ch 9..16 (8..15)
      engine.onLeaveStyleTab();
      expect(engine.isPlaying, isFalse);
      for (final ch in Kross2CombiChannelMap.accompanimentChannels) {
        expect(gmHook.log, contains('CC:$ch:123:0'));
      }

      // With backgroundStylePlay == true -> stays playing when leaving STYLE tab
      engine.setBackgroundStylePlay(true);
      engine.start();
      engine.onLeaveStyleTab();
      expect(engine.isPlaying, isTrue);
      engine.stop();
    });

    test('Chord Hold, Tempo Lock, Tap Tempo, OTS 1–4, Reg Mem 1–8, Mixer Mute & Scale Tuning', () async {
      final midi = Kross2MidiService();
      final gmHook = _FakeGeneralMidiHook();
      final router = MidiOutputRouter(midi, initialTarget: StyleMidiTarget.generalMidi, generalMidiHook: gmHook);
      final audio = AudioSampleRouter(
        router,
        initialMode: StyleAudioRoutingMode.kross2Hardware,
        enablePlatformAudio: false,
      );
      final audioActions = <String>[];
      audio.onSampleActionForTest = (idx, mode, act) => audioActions.add('$idx:${mode.name}:$act');
      final engine = StyleEngine(midi, midiRouter: router, audioRouter: audio);
      addTearDown(() {
        engine.dispose();
        midi.dispose();
      });

      // AudioSampleRouter 3 modes
      await engine.triggerSamplePad(0);
      expect(audioActions.last, '0:kross2Hardware:MIDI_PAD_TRIGGER:36');
      engine.setAudioRoutingMode(StyleAudioRoutingMode.appInternal);
      engine.assignSamplePadFile(1, filePath: '/tmp/worship_pad.wav');
      await engine.triggerSamplePad(1);
      expect(audioActions.last, '1:appInternal:APP_AUDIO_PLAY:/tmp/worship_pad.wav');
      engine.setAudioRoutingMode(StyleAudioRoutingMode.hybrid);
      await engine.triggerSamplePad(1);
      expect(audioActions.last, '1:hybrid:APP_AUDIO_PLAY:/tmp/worship_pad.wav');

      // Tap Tempo (500ms interval -> 120 BPM)
      final t0 = DateTime(2026, 1, 1, 12, 0, 0);
      engine.tapTempo(t0);
      engine.tapTempo(t0.add(const Duration(milliseconds: 500)));
      engine.tapTempo(t0.add(const Duration(milliseconds: 1000)));
      expect(engine.bpm, closeTo(120.0, 0.5));

      // Tempo Lock preserves BPM across style load
      engine.setBpm(94);
      engine.setTempoLock(true);
      engine.loadBuiltInStyle(); // default 118 BPM
      expect(engine.bpm, 94.0);

      // Chord Memory / Hold toggle
      engine.setChordHold(false);
      engine.processIncomingMidi(Uint8List.fromList([0x90, 48, 100]));
      engine.processIncomingMidi(Uint8List.fromList([0x90, 52, 100]));
      engine.processIncomingMidi(Uint8List.fromList([0x90, 55, 100]));
      expect(engine.currentChord?.displayName, 'C');
      engine.processIncomingMidi(Uint8List.fromList([0x80, 48, 0]));
      engine.processIncomingMidi(Uint8List.fromList([0x80, 52, 0]));
      engine.processIncomingMidi(Uint8List.fromList([0x80, 55, 0]));
      expect(engine.currentChord, isNull); // Cleared when chordHold == false

      // Scale / Quarter-Tone Tuning
      engine.applyScalePreset('Rast (C)');
      expect(engine.scaleTuningCents[4], -50); // E -50c
      expect(engine.scaleTuningCents[11], -50); // B -50c
      expect(engine.hasCustomScaleTuning, isTrue);

      // OTS & Registration Memory Store/Recall
      engine.selectOts(2); // OTS 3 -> Main C
      expect(engine.activeOtsIndex, 2);
      expect(engine.activeMainVariation, StyleSectionId.mainC);
      engine.setTranspose(3);
      engine.toggleMixerMute(0); // Mute DRUM
      engine.storeRegistration(0);

      // Mutate state then recall Registration 1
      engine.setTranspose(0);
      engine.toggleMixerMute(0);
      engine.resetScaleTuning();
      engine.selectSection(StyleSectionId.mainA);
      expect(engine.recallRegistration(0), isTrue);
      expect(engine.transpose, 3);
      expect(engine.mixerStrips[0].muted, isTrue);
      expect(engine.scaleTuningCents[4], -50);
      expect(engine.activeMainVariation, StyleSectionId.mainC);
    });

    testWidgets('StyleArrangerPage 10 tabs render cleanly on Phone, Tablet & Desktop & COMBI stays untouched',
        (tester) async {
      final midi = Kross2MidiService();
      final engine = StyleEngine(midi);
      final editor = Kross2EditorState(midi);
      addTearDown(() {
        engine.dispose();
        editor.dispose();
        midi.dispose();
      });
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      tester.view.devicePixelRatio = 1.0;

      Widget wrap(Widget child) => MultiProvider(
            providers: [
              ChangeNotifierProvider<Kross2MidiService>.value(value: midi),
              ChangeNotifierProvider<StyleEngine>.value(value: engine),
              ChangeNotifierProvider<Kross2EditorState>.value(value: editor),
            ],
            child: MaterialApp(home: Scaffold(body: child)),
          );

      // 1. Desktop (1280x900) — Layar Utama + all 10 tabs
      tester.view.physicalSize = const Size(1280, 900);
      await tester.pumpWidget(wrap(const StyleArrangerPage()));
      await tester.pumpAndSettle();

      // Verify 10 internal icon tabs exist
      for (var i = 0; i < 10; i++) {
        expect(find.byKey(ValueKey('style_tab_$i')), findsOneWidget);
      }

      // Verify Layar Utama Top (Assign/Monitor/Dial), Mid (VoiceType/MiniMixer/SamplingPads), Bottom (15 Sec + Reg 1-10 + XY-Pad)
      expect(find.byKey(const ValueKey('style_chord_display')), findsOneWidget);
      expect(find.byKey(const ValueKey('style_src_Main')), findsOneWidget);
      expect(find.byKey(const ValueKey('style_src_SF2 Dir')), findsOneWidget);
      expect(find.byKey(const ValueKey('style_panic_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('style_pad_rec_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('style_pad_open_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('style_pad_stop_btn')), findsOneWidget);

      // Switch Multi-View Monitor: Panggung -> Gambar -> Panggung
      await tester.tap(find.byKey(const ValueKey('style_monitor_mode_image')));
      await tester.pumpAndSettle();
      expect(engine.monitorViewMode, 1);
      await tester.tap(find.byKey(const ValueKey('style_monitor_mode_stage')));
      await tester.pumpAndSettle();
      expect(engine.monitorViewMode, 0);

      // Open quick Menu popup from Layar Utama
      await tester.tap(find.byKey(const ValueKey('style_quick_menu_popup_btn')));
      await tester.pumpAndSettle();
      expect(find.textContaining('MIDI OUTPUT & AUDIO ROUTING'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();

      // Scroll main vertical ListView to bottom to verify 15 sections, Maj-Min, Reg 1..10 & XY-Pad
      final mainScrollable = find
          .descendant(
            of: find.byKey(const ValueKey('style_main_listview')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('style_reg_10')),
        350,
        scrollable: mainScrollable,
      );
      await tester.pumpAndSettle();
      for (final sec in StyleSectionId.values) {
        expect(find.byKey(ValueKey('style_sec_${sec.name}')), findsOneWidget);
      }
      expect(find.byKey(const ValueKey('style_maj_min_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('style_reg_bank_btn')), findsOneWidget);
      expect(find.byKey(const ValueKey('style_reg_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('style_reg_10')), findsOneWidget);

      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('style_xy_pad')),
        350,
        scrollable: mainScrollable,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('style_xy_pad')), findsOneWidget);

      // Switch through all remaining tabs (1..9): Volume, EQ, Reverb, Key Setting, Tempo & Tone, Scale, Preset, Piano Roll, Menu
      for (var i = 1; i < 10; i++) {
        await tester.ensureVisible(find.byKey(ValueKey('style_tab_$i')));
        await tester.tap(find.byKey(ValueKey('style_tab_$i')));
        await tester.pumpAndSettle();
      }
      expect(find.text('MIDI OUTPUT TARGET'), findsOneWidget);

      // Jump back to Tab 0 (Layar Utama) & verify zero RenderFlex overflow on Tablet Landscape (1024x768) & Phone (390x844)
      await tester.ensureVisible(find.byKey(const ValueKey('style_tab_0')));
      await tester.tap(find.byKey(const ValueKey('style_tab_0')));
      await tester.pumpAndSettle();

      tester.view.physicalSize = const Size(1024, 768);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Verify scrolling through Layar Utama (top, middle, bottom) & switching all 9 secondary tabs on Phone (390x844) without overflow
      final phoneScrollState = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byKey(const ValueKey('style_main_listview')),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      phoneScrollState.position.jumpTo(phoneScrollState.position.maxScrollExtent * 0.5);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      phoneScrollState.position.jumpTo(phoneScrollState.position.maxScrollExtent);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('style_xy_pad')), findsOneWidget);
      expect(tester.takeException(), isNull);

      for (var i = 1; i < 10; i++) {
        await tester.ensureVisible(find.byKey(ValueKey('style_tab_$i')));
        await tester.tap(find.byKey(ValueKey('style_tab_$i')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }

      // 2. Verify COMBI tab stays 100% factory Korg Kross 2
      tester.view.physicalSize = const Size(1280, 900);
      await tester.pumpWidget(wrap(const CombiModePage()));
      await tester.pumpAndSettle();
      expect(find.text('COMBI Master Tone, ARP & Drum Track'), findsNothing);
      expect(find.text('16 Timbre Live Mixer (Status INT/OFF/EXT - Volume - Pan - Mute/Solo)'), findsOneWidget);
      expect(find.byType(StyleControlBar), findsNothing);
      expect(find.byType(StyleArrangerPage), findsNothing);
    });
  });
}

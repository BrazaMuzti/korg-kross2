import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../core/kross2/kross2_effects_catalog.dart';
import '../core/kross2/kross2_menu_mapper.dart';
import '../core/kross2/kross2_protocol.dart';
import '../core/kross2/kross2_sysex_parser.dart';
import '../core/midi/kross2_midi_service.dart';
import '../data/repositories/voice_database_repository.dart';
import '../services/custom_mapping_service.dart';
import 'kross2_synth_models.dart';
import 'step_sequencer_models.dart';

export 'kross2_synth_models.dart';
export 'step_sequencer_models.dart';

/// Identitas 10 Halaman Utama KORG KROSS 2 Editor (A sampai J).
enum EditorPageId {
  play('A. PLAY'),
  basic('B. BASIC'),
  oscPitch('C. OSC / PITCH'),
  filter('D. FILTER'),
  amp('E. AMP'),
  lfo('F. LFO'),
  amsMix('G. AMS MIX / C.KEY TRK'),
  stepSeq('H. STEP SEQ'),
  ifx('I. IFX (Insert Effects)'),
  mfx('J. MFX (Master Effects)');

  final String label;
  const EditorPageId(this.label);

  List<String> get subTabs => switch (this) {
        EditorPageId.play => const ['A1. Main', 'A2. Audio / Controller', 'A3. Realtime Controls'],
        EditorPageId.basic => const ['B1. Prog Basic', 'B2. Note On', 'B3. ARP', 'B4. Drum Track'],
        EditorPageId.oscPitch => const ['C1. Multisample', 'C2. Pitch', 'C3. Pitch EG'],
        EditorPageId.filter => const ['D1. Main', 'D2. Filter', 'D3. Modulation', 'D4. LFO Mod.', 'D5. EG'],
        EditorPageId.amp => const ['E1. Amp 1', 'E2. Amp 2'],
        EditorPageId.lfo => const ['F1. OSC1 LFO1', 'F2. OSC1 LFO2', 'F3. OSC2 LFO1', 'F4. OSC2 LFO2', 'F5. Common LFO'],
        EditorPageId.amsMix => const ['G1. OSC1 AMS Mix', 'G2. OSC2 AMS Mix', 'G3. AMS Mix 2 & C.Key Trk'],
        EditorPageId.stepSeq => const ['H1. Basic', 'H2. Mod', 'H3. Edit (Grid)', 'H4. Inst', 'H5. Bus'],
        EditorPageId.ifx => const ['I1. IFX Setup', 'I2. IFX1', 'I3. IFX2', 'I4. IFX3', 'I5. IFX4', 'I6. IFX5'],
        EditorPageId.mfx => const ['J1. MFX Setup', 'J2. MFX1', 'J3. MFX2'],
      };
}

class MultisampleZone {
  int msNumber; // 0..495
  String bank; // 'Mono' atau 'Stereo'
  String name;
  String startOffset; // 'Off', '1st', '2nd', '3rd', '4th'
  int level; // 0..127
  bool reverse;
  int bottomVel; // 1..127
  int crossfade; // 0 (Off)..127
  String curve; // 'Linear', 'Power', 'Layer'
  int zoneTop; // 1..127
  int zoneBottom; // 1..127
  bool enabled;

  MultisampleZone({
    this.msNumber = 0,
    required this.bank,
    required this.name,
    this.startOffset = 'Off',
    this.level = 127,
    this.reverse = false,
    required this.bottomVel,
    this.crossfade = 0,
    this.curve = 'Linear',
    int? zoneTop,
    int? zoneBottom,
    this.enabled = true,
  })  : zoneTop = zoneTop ?? 127,
        zoneBottom = zoneBottom ?? bottomVel;

  int get topVel => zoneTop;
  set topVel(int v) => zoneTop = v.clamp(1, 127);
}

class OscState {
  final int oscNumber; // 1 atau 2
  final List<MultisampleZone> zones;

  // Tuning (C1/C3)
  int octave; // -2 [32'], -1 [16'], 0 [8'], +1 [4']
  int transpose; // -12..+12
  int tune; // -1200..+1200 cents (Fine Tune)
  double freqOfsHz; // -10.0..+10.0 Hz

  int get fineTune => tune;
  set fineTune(int v) => tune = v.clamp(-1200, 1200);

  // Pitch (C2/C4)
  double pitchSlope; // -1.0..+2.0
  int ribbonCc16; // -12..+12
  int bendUp; // -60..+12
  int bendDown; // -60..+12
  String pitchAms;
  double pitchAmsInt; // -12.00..+12.00

  // Pitch EG
  double pitchEgInt; // -12.00..+12.00
  String pitchEgAms;
  double pitchEgAmsInt; // -12.00..+12.00

  // LFO1 & LFO2
  double lfo1Int; // -12.00..+12.00
  double lfo1MwInt; // -12.00..+12.00
  String lfo1Ams;
  double lfo1AmsInt; // -12.00..+12.00

  double lfo2Int; // -12.00..+12.00
  double lfo2MwInt; // -12.00..+12.00
  String lfo2Ams;
  double lfo2AmsInt; // -12.00..+12.00

  // Master Velocity Split / Zone (MS1..MS4: 03 00 [03/13] 00 [23/24])
  int masterZoneBottom; // 1..127
  int masterZoneTop; // 1..127

  // Program Pitch & Bend Range per OSC (03 00 [06/16] 00)
  int progTranspose; // -12..+12
  int progTune; // -50..+50
  int progJsBendUp; // -24..+24
  int progJsBendDown; // -24..+24

  // Portamento
  bool portamentoOn;
  bool portamentoFingered;
  String portamentoMode; // 'Rate' atau 'Time'
  int portamentoTime; // 0..127

  OscState({
    required this.oscNumber,
    required this.zones,
    this.octave = 0,
    this.transpose = 0,
    this.tune = 0,
    this.freqOfsHz = 0.0,
    this.pitchSlope = 1.0,
    this.ribbonCc16 = 0,
    this.bendUp = 2,
    this.bendDown = -2,
    this.masterZoneBottom = 1,
    this.masterZoneTop = 127,
    this.progTranspose = 0,
    this.progTune = 0,
    this.progJsBendUp = 2,
    this.progJsBendDown = -2,
    this.pitchAms = 'Off',
    this.pitchAmsInt = 0.0,
    this.pitchEgInt = 0.0,
    this.pitchEgAms = 'Off',
    this.pitchEgAmsInt = 0.0,
    this.lfo1Int = 0.0,
    this.lfo1MwInt = 2.0,
    this.lfo1Ams = 'Off',
    this.lfo1AmsInt = 0.0,
    this.lfo2Int = 0.0,
    this.lfo2MwInt = 0.0,
    this.lfo2Ams = 'Off',
    this.lfo2AmsInt = 0.0,
    this.portamentoOn = false,
    this.portamentoFingered = false,
    this.portamentoMode = 'Rate',
    this.portamentoTime = 24,
  });
}

class EnvelopeState {
  int startLevel; // -99..+99
  int attackTime; // 0..99
  int attackLevel; // -99..+99
  int attackCurve; // 0 (Linear) .. 10 (Exp/Log)
  int decayTime; // 0..99
  int decayCurve; // 0..10
  int breakLevel; // -99..+99
  int slopeTime; // 0..99
  int slopeCurve; // 0..10
  int sustainLevel; // 0..99
  int releaseTime; // 0..99
  int releaseCurve; // 0..10
  int releaseLevel; // -99..+99

  // Level Modulation (C5 Pitch EG & Filter/Amp EG)
  String levelModSource;
  int levelModInt;
  int levelModStart; // -99..+99
  int levelModAttack; // -99..+99
  int levelModBreak; // -99..+99
  String levelMod2Source;
  int levelMod2Start; // -99..+99
  int levelMod2Attack; // -99..+99
  int levelMod2Break; // -99..+99

  // Time Modulation (AMS1, AMS2, AMS3)
  String timeModSource;
  int timeModInt;
  int timeModStart; // -99..+99
  int timeModDecay; // -99..+99
  int timeModSlope; // -99..+99
  int timeModRelease; // -99..+99
  String timeMod2Source;
  int timeMod2Attack;
  int timeMod2Decay;
  int timeMod2Slope;
  int timeMod2Release;
  String timeMod3Source;
  int timeMod3Attack;
  int timeMod3Decay;
  int timeMod3Slope;
  int timeMod3Release;

  // EG Reset
  bool egReset;
  String egResetAms;
  int egResetThreshold; // -99..+99

  EnvelopeState({
    this.startLevel = 0,
    this.attackTime = 12,
    this.attackLevel = 99,
    this.attackCurve = 0,
    this.decayTime = 48,
    this.decayCurve = 4,
    this.breakLevel = 78,
    this.slopeTime = 36,
    this.slopeCurve = 3,
    this.sustainLevel = 72,
    this.releaseTime = 44,
    this.releaseCurve = 5,
    this.releaseLevel = 0,
    this.levelModSource = 'Velocity',
    this.levelModInt = 25,
    this.levelModStart = 0,
    this.levelMod2Source = 'Off',
    this.levelMod2Start = 0,
    this.levelMod2Attack = 0,
    this.levelMod2Break = 0,
    this.levelModAttack = 15,
    this.levelModBreak = 0,
    this.timeModSource = 'Note Number',
    this.timeModInt = 0,
    this.timeModStart = 0,
    this.timeModDecay = 0,
    this.timeModSlope = 0,
    this.timeModRelease = 0,
    this.timeMod2Source = 'Velocity',
    this.timeMod2Attack = 0,
    this.timeMod2Decay = 0,
    this.timeMod2Slope = 0,
    this.timeMod2Release = 0,
    this.timeMod3Source = 'Off',
    this.timeMod3Attack = 0,
    this.timeMod3Decay = 0,
    this.timeMod3Slope = 0,
    this.timeMod3Release = 0,
    this.egReset = false,
    this.egResetAms = 'Off',
    this.egResetThreshold = 0,
  });
}

class FilterUnitState {
  bool bypass;
  String type;
  int frequency; // 0..99
  int resonance; // 0..99
  int trim; // 0..99
  int outputLevel; // 0..99
  String amsSource;
  int amsIntensity; // -99..+99
  String outAmsSource;
  int outAmsIntensity; // -99..+99
  String modAms1Source;
  int modAms1Intensity; // -99..+99
  String modAms2Source;
  int modAms2Intensity; // -99..+99

  FilterUnitState({
    this.bypass = false,
    this.type = 'Low Pass (LPF)',
    this.frequency = 76,
    this.resonance = 18,
    this.trim = 99,
    this.outputLevel = 99,
    this.amsSource = 'Off',
    this.amsIntensity = 0,
    this.outAmsSource = 'Off',
    this.outAmsIntensity = 0,
    this.modAms1Source = 'Mod Wheel:CC#01',
    this.modAms1Intensity = 20,
    this.modAms2Source = 'Off',
    this.modAms2Intensity = 0,
  });
}

class FilterSectionState {
  final int filterNumber;
  String routing; // Single, Serial, Parallel, 24 dB (4-Pole)
  final FilterUnitState filterA;
  final FilterUnitState filterB;
  final KeyboardTrackConfig keyboardTrack;

  // Filter EG Modulation
  int velToA; // -99..+99
  int intToA;
  int velToB;
  int intToB;
  String egAmsSource;
  int egAmsIntToA;
  int egAmsIntToB;

  // LFO Modulation (LFO1, LFO2, Common LFO)
  final FilterLfoModConfig lfo1Mod;
  final FilterLfoModConfig lfo2Mod;
  final FilterLfoModConfig commonLfoMod;

  final EnvelopeState eg;

  FilterSectionState({
    required this.filterNumber,
    this.routing = 'Serial',
    required this.filterA,
    required this.filterB,
    KeyboardTrackConfig? keyboardTrack,
    this.velToA = 30,
    this.intToA = 45,
    this.velToB = 0,
    this.intToB = 0,
    this.egAmsSource = 'Off',
    this.egAmsIntToA = 0,
    this.egAmsIntToB = 0,
    FilterLfoModConfig? lfo1Mod,
    FilterLfoModConfig? lfo2Mod,
    FilterLfoModConfig? commonLfoMod,
    required this.eg,
  })  : keyboardTrack = keyboardTrack ?? KeyboardTrackConfig(),
        lfo1Mod = lfo1Mod ?? FilterLfoModConfig(label: 'LFO1', intToA: 10),
        lfo2Mod = lfo2Mod ?? FilterLfoModConfig(label: 'LFO2'),
        commonLfoMod = commonLfoMod ?? FilterLfoModConfig(label: 'Common LFO');
}

class AmpSectionState {
  final int ampNumber;
  int level; // 0..127
  int pan; // -1 = RND, 0..127 (L000..C064..R127)
  String panAmsSource;
  int panAmsIntensity; // -99..+99
  bool useDrumKitSetting;

  final KeyboardTrackConfig keyboardTrack;
  int velInt; // -99..+99
  String modSource;
  int modInt; // -99..+99

  // LFO1 & LFO2 Modulation
  int lfo1Int; // -99..+99
  String lfo1AmsSource;
  int lfo1AmsInt; // -99..+99
  int lfo2Int; // -99..+99
  String lfo2AmsSource;
  int lfo2AmsInt; // -99..+99

  // Amp EG + Time Mod AMS1, AMS2, AMS3
  final EnvelopeState eg;
  final List<AmpTimeModAms> timeModAms;

  AmpSectionState({
    required this.ampNumber,
    this.level = 115,
    this.pan = 64,
    this.panAmsSource = 'Off',
    this.panAmsIntensity = 0,
    this.useDrumKitSetting = false,
    KeyboardTrackConfig? keyboardTrack,
    this.velInt = 45,
    this.modSource = 'LFO1',
    this.modInt = 0,
    this.lfo1Int = 0,
    this.lfo1AmsSource = 'Off',
    this.lfo1AmsInt = 0,
    this.lfo2Int = 0,
    this.lfo2AmsSource = 'Off',
    this.lfo2AmsInt = 0,
    required this.eg,
    List<AmpTimeModAms>? timeModAms,
  })  : keyboardTrack = keyboardTrack ?? KeyboardTrackConfig(),
        timeModAms = timeModAms ??
            [
              AmpTimeModAms(label: 'AMS1'),
              AmpTimeModAms(label: 'AMS2'),
              AmpTimeModAms(label: 'AMS3'),
            ];

  String get formattedPan {
    if (pan < 0) return 'RND';
    if (pan == 64) return 'C064';
    if (pan < 64) return 'L${pan.toString().padLeft(3, '0')}';
    return 'R${pan.toString().padLeft(3, '0')}';
  }
}

class LfoUnitState {
  final String title;
  String waveform;
  int frequency; // 0..99
  int startPhase; // -180..+180
  bool randomPhase;
  int shape; // -99..+99
  String shapeAmsSource;
  int shapeAmsInt; // -99..+99
  bool stop;
  bool keySync;
  int offset; // -99..+99
  int fade; // 0..99
  int delay; // 0..99
  String resetAmsSource; // Common LFO Reset AMS

  // Frequency Modulation (AMS1 + IntMod, AMS2)
  String freqAms1Source;
  int freqAms1Int; // -99..+99
  String freqAms1IntModSource;
  int freqAms1IntModInt; // -99..+99
  String freqAms2Source;
  int freqAms2Int; // -99..+99

  // MIDI / Tempo Sync
  bool midiSync;
  String baseNote;
  int times; // 1..32

  LfoUnitState({
    required this.title,
    this.waveform = 'Triangle',
    this.frequency = 54,
    this.startPhase = 0,
    this.randomPhase = false,
    this.shape = 0,
    this.shapeAmsSource = 'Off',
    this.shapeAmsInt = 0,
    this.stop = false,
    this.keySync = true,
    this.offset = 0,
    this.fade = 0,
    this.delay = 0,
    this.resetAmsSource = 'Off',
    this.freqAms1Source = 'Mod Wheel:CC#01',
    this.freqAms1Int = 16,
    this.freqAms1IntModSource = 'Off',
    this.freqAms1IntModInt = 0,
    this.freqAms2Source = 'Off',
    this.freqAms2Int = 0,
    this.midiSync = false,
    this.baseNote = '1/8',
    this.times = 1,
  });
}

class AmsMixerUnit {
  final String name;
  String mixerType;
  String amsA;
  int amountA;
  String amsB;
  int amountB;
  // Offset
  int offsetAmount;
  int offsetValue;
  // Smoothing
  int smoothAttack;
  int smoothDecay;
  // Shape
  int shapeValue;
  String shapeMode; // 'Symmetric' | 'Asymmetric'
  // Quantize
  int quantizeSteps;
  // Gate Control
  bool gateBelowIsAms;
  int gateBelowFixed;
  String gateBelowAms;
  bool gateAtAbvIsAms;
  int gateAtAbvFixed;
  String gateAtAbvAms;
  String gateSource;
  bool gateNoteOnOnly;
  int gateThreshold;

  AmsMixerUnit({
    required this.name,
    this.mixerType = 'A+B',
    this.amsA = 'Mod Wheel:CC#01',
    this.amountA = 50,
    this.amsB = 'Velocity',
    this.amountB = 25,
    this.offsetAmount = 0,
    this.offsetValue = 0,
    this.smoothAttack = 0,
    this.smoothDecay = 0,
    this.shapeValue = 0,
    this.shapeMode = 'Symmetric',
    this.quantizeSteps = 4,
    this.gateBelowIsAms = false,
    this.gateBelowFixed = 0,
    this.gateBelowAms = 'Off',
    this.gateAtAbvIsAms = false,
    this.gateAtAbvFixed = 99,
    this.gateAtAbvAms = 'Off',
    this.gateSource = 'Off',
    this.gateNoteOnOnly = false,
    this.gateThreshold = 0,
  });
}

class XyPadState {
  final String id;
  double x;
  double y;
  bool holdMode;
  bool springBack;
  String xTarget;
  String yTarget;
  final List<({double x, double y})> trail = [];

  XyPadState({
    required this.id,
    this.x = 0.5,
    this.y = 0.5,
    this.holdMode = false,
    this.springBack = false,
    required this.xTarget,
    required this.yTarget,
  });
}

/// Info slot Channel MIDI (1–16) untuk Channel Icon Bar.
class MidiChannelSlotInfo {
  final int channel; // 1..16
  String category;
  String voiceName;
  int volume; // CC#07 (0..127)
  int expression; // CC#11 (0..127)
  int pan; // CC#10 (0..127, 64=Center)
  bool active;
  bool muted;
  bool solo;

  MidiChannelSlotInfo({
    required this.channel,
    required this.category,
    required this.voiceName,
    this.volume = 110,
    this.expression = 127,
    this.pan = 64,
    this.active = false,
    this.muted = false,
    this.solo = false,
  });
}

/// Slot Favorite Virtual untuk Bank I–P (disimpan lokal di aplikasi sebagai JSON).
class VirtualFavoriteSlot {
  final String slotCode; // misal 'I01'..'P16'
  final String name;
  final String mode; // 'PROG' atau 'COMBI'
  final String bankCode;
  final String category;
  final int msb;
  final int lsb;
  final int pc;

  const VirtualFavoriteSlot({
    required this.slotCode,
    required this.name,
    required this.mode,
    required this.bankCode,
    required this.category,
    required this.msb,
    required this.lsb,
    required this.pc,
  });

  Map<String, dynamic> toJson() => {
        'slotCode': slotCode,
        'name': name,
        'mode': mode,
        'bankCode': bankCode,
        'category': category,
        'msb': msb,
        'lsb': lsb,
        'pc': pc,
      };

  factory VirtualFavoriteSlot.fromJson(Map<String, dynamic> m) => VirtualFavoriteSlot(
        slotCode: m['slotCode'] as String? ?? 'I01',
        name: m['name'] as String? ?? 'Virtual Patch',
        mode: m['mode'] as String? ?? 'PROG',
        bankCode: m['bankCode'] as String? ?? 'A000',
        category: m['category'] as String? ?? 'PIANO',
        msb: (m['msb'] as num?)?.toInt() ?? 0,
        lsb: (m['lsb'] as num?)?.toInt() ?? 0,
        pc: (m['pc'] as num?)?.toInt() ?? 0,
      );
}

/// Engine state penuh KORG KROSS 2 Editor dengan:
/// - Hold-to-Edit duration (100..1000ms) & Fine Shift precision mode
/// - History Snapshot (BACK Undo & RESET) per grup parameter
/// - Komunikasi SysEx dua arah (ARP LED, DRUM TRACK LED, Tempo 0.01 BPM)
/// - Detail penuh Halaman A (PLAY), B (BASIC), C (OSC/PITCH) + D–J + Performance Tools.
class Kross2EditorState extends ChangeNotifier {
  final Kross2MidiService midi;
  StreamSubscription<Uint8List>? _midiRxSub;
  StreamSubscription<int>? _midiTxSub;
  StreamSubscription<ParsedCombiDump>? _combiSub;
  StreamSubscription<ParsedProgramDump>? _progSub;
  StreamSubscription<ParsedSeqDump>? _seqSub;
  StreamSubscription<ParsedBankDump>? _bankSub;
  StreamSubscription<AccelerometerEvent>? _accelSub;
  Timer? _autoSyncTimer;

  // --- Startup Batch Hardware Sync Engine ---
  VoiceDatabaseRepository? _attachedVoiceDb;
  bool _isHardwareSyncing = false;
  bool _batchSyncCompleted = false;
  double _hardwareSyncProgress = 0.0;
  String _hardwareSyncStatus = 'Siap (Cache Lokal)';
  bool _startupSyncTriggered = false;
  int _batchUserProgDone = 0;
  int _batchUserCombiDone = 0;
  int _batchFavoritesDone = 0;
  Completer<bool>? _pendingBankDumpAck;
  int? _expectedBankObjType;

  // --- Favorites Hardware (Bank A–H: 0..127) & Virtual (Bank I–P) ---
  int? _activeFavoriteIndex; // 0..127 (A01..H16)
  String? _activeVirtualFavoriteCode;
  final Map<String, VirtualFavoriteSlot> _virtualFavorites = {};
  int _activeTxChannel = 0; // 0..15 (Ch 1..16)

  // --- Global Interaction Settings ---
  int _holdToEditMs = 300; // 100..1000ms
  bool _fineModeToggle = false;
  bool _shiftHeld = false;
  double _zoomScale = 1.0; // 0.7..1.6

  // --- Mode COMBI (16 Timbres), ARP A/B, Drum Track, Scale, SEQ (16 Tracks + Transport), GLOBAL ---
  late List<CombiTimbreConfig> combiTimbres;
  late CombiArpUnitConfig combiArpA;
  late CombiArpUnitConfig combiArpB;
  late CombiDrumTrackConfig combiDrumTrack;
  int _combiArpGate = 0; // -64..+63
  int _combiArpVelocity = 0; // -64..+63
  int _combiArpSwing = 0; // -64..+63
  String _combiScaleType = 'Equal Temperament';
  String _combiScaleKey = 'C';
  int _combiScaleRandom = 0; // 0..7
  late List<SeqTrackConfig> seqTracks;
  /// State terpisah 16 Track untuk **Menu SEQ → A1. Track Mixer** (tidak menimpa `combiTimbres`).
  late List<CombiTimbreConfig> seqMixerTracks;
  int _seqSongNumber = 0; // 0..127
  bool _seqPlaying = false;
  bool _seqRecording = false;
  bool _seqLoopOn = false;
  int _seqMeasure = 1;
  int _seqBeat = 1;
  int _seqTick = 0;
  double _globalMasterTuneHz = 440.0;
  bool _globalLocalControl = true;
  String _globalMidiClock = 'Auto'; // Internal, Ext-MIDI, Ext-USB, Auto
  bool _globalEnableExclusive = true;

  // --- History Snapshot Store per Group (BACK & RESET) ---
  final Map<String, Map<String, dynamic>> _groupDefaults = {};
  final Map<String, List<Map<String, dynamic>>> _groupHistory = {};

  // --- Universal Minimize State ---
  final Map<String, bool> _collapsedPanels = {
    'channel_icons': false,
    'top_bar': false,
    'play_overview': false,
    'sustain_panel': true,
    'xypad_panel': true,
    'gyro_panel': true,
  };

  // --- Top Control Bar & Global Navigation ---
  EditorPageId _activePage = EditorPageId.play;
  final Map<EditorPageId, int> _subTabIndices = {};
  String _mode = 'PROG';
  bool _arpOn = false;
  bool _drumTrackOn = false;
  double _tempoBpm = 120.00;
  bool _tapFlashActive = false;
  final List<DateTime> _tapTimes = [];
  String _selectedCategory = 'PIANO';
  String _selectedSubCategory = 'Natural Piano';
  String _activeUserBankLabel = 'ALL'; // ALL atau 'User 0'..'User 7'
  int _rxBankMsb = 0;
  int _rxBankLsb = 0;
  String _patchNumber = 'A000';
  String _patchName = 'Kross Grand Piano 1';

  // --- Channel Icon Bar (1–16 dengan Ikon & Nama Voice) ---
  late List<MidiChannelSlotInfo> channelSlots;

  // --- Page A: Play / Main / Audio-Controller / Realtime Controls ---
  bool _sw1On = false;
  int _sw1AssignIndex = 1; // 0..5 -> default 1: SW1 Mod. :#80
  String _sw1Mode = 'Toggle'; // Toggle / Momentary
  bool _sw2On = false;
  int _sw2AssignIndex = 1; // 0..5 -> default 1: SW2 Mod. :#81
  String _sw2Mode = 'Toggle';

  // Tone Adjust & EG Adjust (bipolar -64..+64, center 0 -> SysEx 00 00)
  int _toneCutoff = 0;
  int _toneResonance = 0;
  int _toneEgInt = 0;
  int _toneVelInt = 0;
  int _egAdjAttack = 0;
  int _egAdjDecay = 0;
  int _egAdjSustain = 0;
  int _egAdjRelease = 0;
  bool _osc1Play = true;
  bool _osc2Play = true;
  bool _drumMixPlay = true; // Mixer Drum Track Play/Mute (0x00 = Play, 0x01 = Mute)
  bool _stepSeqMixPlay = true; // Mixer Step Seq Play/Mute (0x00 = Play, 0x01 = Mute)
  int _osc1Level = 127;
  int _osc2Level = 127;
  int _drumTrackLevel = 127;
  int _stepSeqLevel = 127;

  // Arp (A1 & B3)
  int _arpPatternNumber = -5; // -5..-1 preset (UP..RANDOM), 0..1279 user -> SysEx index = number + 5
  String _arpPatternName = 'UP: Preset: UP';
  String _arpResolution = '1/16';
  int _arpOctave = 1;
  int _arpGate = 0; // bipolar -64..+63 (02 00 06 00 02)
  int _arpVelocity = 0; // bipolar -64..+63 (02 00 06 00 03)
  int _arpSwing = 0; // bipolar -64..+63 (02 00 06 00 04)
  bool _arpSort = true;
  bool _arpLatch = false;
  bool _arpKeySync = true;
  bool _arpKeyboard = true;
  bool _arpMatrixLocked = true; // Default LOCK agar aman saat scroll
  late List<List<bool>> _arpMatrix;

  // A2. Audio In (LINE & MIC) + Controller + Automation
  bool _useGlobalAudioIn = true;
  bool _audioInSelectMic = false; // false = LINE (0x00), true = MIC (0x01)
  bool _linePlay = true;
  int _lineLevel = 100;
  int _linePan = 64; // 0..127 (L000..C064..R127)
  String _lineBus = 'L/R';
  String _lineFxCtrlBus = 'Off';
  int _lineSend1 = 0;
  int _lineSend2 = 30;
  bool _micPlay = false;
  int _micGainRef = 64; // Visual reference indicator: HW Analog Preamp
  int _micLevel = 80;
  int _micPan = 64; // 0..127 (L000..C064..R127)
  String _micBus = 'L/R';
  String _micFxCtrlBus = 'Off';
  int _micSend1 = 0;
  int _micSend2 = 50;

  String _realtimeControlGroup = 'TONE 1'; // TONE 1, TONE 2, AUDIO IN 1, AUDIO IN 2, TEMPO
  int _autoCutoff = 64;
  int _autoResonance = 64;
  int _autoEgInt = 64;
  int _autoRelease = 64;
  int _autoAttack = 64;
  int _autoDecay = 64;
  int _autoSustain = 64;
  int _autoPan = 64;

  // A3. Realtime Controls & CC Performance Controller (Parameter Guide)
  String _rtVelocityMode = 'Normal';
  bool _rtOctaveOn = false;
  String _rtKnobSelect = 'Cutoff';
  int _rtCutoff = 76;
  int _rtResonance = 24;
  int _rtAttack = 64;
  int _rtEgInt = 50;
  int _rtSustain = 64; // CC#70
  int _rtRelease = 48;
  bool _rtMasterFxOn = true;
  bool _ccIfxBypass = false; // CC#92 (0=Bypass, 127=On)
  bool _ccMfxBypass = false; // CC#94 (0=Bypass, 127=On)
  int _rtInsertFx = 64;
  int _rtMfx2Reverb = 72; // CC#91
  int _ccMfx1Send = 64; // CC#93
  bool _rtAudioInOn = false;
  bool _rtAudioIsMic = true; // true = Mic, false = Line
  int _rtAudioGain = 64;
  int _rtAudioMfx2Reverb = 40;
  String _rtVocoderPreset = 'Off';
  int _rtFxControl = 0;

  // Virtual Expression Controller (JS-Y CC#02, Ribbon CC#16, Porta SW CC#65)
  int _jsY = 0; // CC#02 (0..127)
  int _ribbonValue = 64; // CC#16 (0..127, 64=Center)
  bool _jsYSpringBack = true;
  bool _ribbonSpringBack = true;
  bool _portaSwOn = false; // CC#65
  String _portaSwMode = 'Toggle'; // 'Toggle' / 'Momentary'
  String _lastMidiCcFeedback = 'Siap mengirim MIDI CC';
  bool _ccFeedbackPulse = false;

  Completer<String?>? _pendingCurrentDumpName;
  bool _cancelHardwareSyncRequested = false;

  // --- Page B: Basic (Persistent Piano Zones + B1..B4) ---
  String _oscMode = 'Double';
  String _scaleType = 'Equal Temperament';

  // 5 Key Zones untuk Grafik Piano Penuh C-1 (0) .. G9 (127)
  int _osc1KeyBottom = 0;
  int _osc1KeyTop = 127;
  int _osc1DelayMs = 0;
  String _osc1NoteOnMode = 'Key'; // Key / Key+Damper

  int _osc2KeyBottom = 24;
  int _osc2KeyTop = 108;
  int _osc2DelayMs = 0;
  String _osc2NoteOnMode = 'Key';

  bool _holdOn = false;
  int _holdBottom = 0;
  int _holdTop = 127;
  bool _enableHalfDamper = true;

  int _arpZoneBottom = 36;
  int _arpZoneTop = 96;

  // B1. Prog Basic
  String _scaleKey = 'C';
  int _scaleRandom = 0; // 0..7
  String _voiceMode = 'Poly'; // 'Poly' atau 'Mono'
  bool _polyLegato = false;
  bool _singleTrigger = false;
  bool _monoLegato = true;
  String _monoMode = 'Normal'; // 'Normal', 'Use Legato Offset'
  String _priority = 'Last'; // 'Low', 'High', 'Last'
  bool _unisonOn = false;
  int _unisonVoices = 2; // 2..6
  int _unisonDetune = 15; // 0..99 cents
  int _unisonThickness = 0; // 0 (Off), 1..9

  // B1. Pitch, Portamento & Bend Range (Grup 03 00 06 00)
  int _basicTranspose = 0; // -12..+12
  int _basicTune = 0; // -50..+50 cents
  bool _basicPortamentoEnable = false;
  bool _basicPortamentoFingered = false;
  int _basicPortamentoTime = 24; // 0..127
  int _basicJsBendUp = 2; // -24..+24
  int _basicJsBendDown = -2; // -24..+24

  // B4. Drum Track
  int _drumPatternNo = 1; // 0..772
  String _drumPatternName = '001: Pop & Ballad 1 [All]';
  int _drumShift = 0; // -24..+24
  String _drumTriggerMode = 'Start Immediately'; // Start Immediately, Wait KBD Trigger
  bool _drumSync = true;
  bool _drumLatch = true;
  bool _drumProgPlay = true;
  int _drumProgIndex = 0; // 0..61
  String _drumProgName = 'F033: Rock Kit 1';
  int _drumProgVolume = 110; // 0..127
  int _drumProgDetune = 0; // -1200..+1200
  int _drumKeyBottom = 0;
  int _drumKeyTop = 127;
  int _drumVelBottom = 1;
  int _drumVelTop = 127;
  String _drumBusSelect = 'L/R';
  String _drumFxCtrlBus = 'Off';
  int _drumMfxSend1 = 0;
  int _drumMfxSend2 = 32;
  final List<String> drumIfxPatch = ['IFX1', 'IFX2', 'IFX3', 'IFX4', 'IFX5'];

  // --- Page C: OSC / Pitch ---
  late OscState osc1;
  late OscState osc2;
  late EnvelopeState pitchEg;

  // --- Pages D–J ---
  late FilterSectionState filter1;
  late FilterSectionState filter2;
  late AmpSectionState amp1;
  late AmpSectionState amp2;
  late LfoUnitState osc1Lfo1;
  late LfoUnitState osc1Lfo2;
  late LfoUnitState osc2Lfo1;
  late LfoUnitState osc2Lfo2;
  late LfoUnitState commonLfo;
  late AmsMixerUnit osc1AmsMix1;
  late AmsMixerUnit osc2AmsMix1;
  late AmsMixerUnit amsMix2;
  late AmsMixerUnit osc2AmsMix2;
  final KeyboardTrackConfig commonKeyTrack1 = KeyboardTrackConfig();
  final KeyboardTrackConfig commonKeyTrack2 = KeyboardTrackConfig();
  int _commonKeyTrackLow = -15;
  int _commonKeyTrackHigh = 25;
  int _commonKeyTrackCenterNote = 60;
  bool _stepSeqRun = false;
  int _stepSeqLength = 16;
  int _stepSeqSwing = 0;
  String _stepSeqResolution = '1/16';
  int _stepSeqAccentLevel = 110;
  int _stepSeqGateTime = 75;
  String _stepSeqBus = 'L/R';
  final List<String> stepSeqInstruments = [
    'Kick', 'Snare', 'Closed HH', 'Open HH', 'Clap', 'Low Tom',
    'Mid Tom', 'Hi Tom', 'Rimshot', 'Crash', 'Ride', 'Perc', 'ACCENT',
  ];
  late List<List<bool>> _stepSeqGrid;
  final StepSeqData combiStepSeq = StepSeqData();
  final StepSeqData progStepSeq = StepSeqData();
  bool _stepSeqHardwareRunning = false;
  Timer? _stepSeqHwTimeoutTimer;
  final Set<int> _stepSeqActiveRxTones = {};
  final Map<int, Timer> _stepSeqRxToneTimers = {};
  final List<Timer> _stepSeqNoteOffTimers = [];
  late List<Kross2EffectSlot> ifxSlots;
  late List<Kross2EffectSlot> mfxSlots;
  bool _ifxAllOn = true;
  bool _mfxAllOn = true;

  // --- 16: P-FX ROUTING (16-1 BUS & 16-2 SEND) + 18-1 MFX SETUP ---
  String _progBusSelect = 'IFX1';
  String _progFxCtrlBus = 'Off';
  bool _progUseDrumKitSetting = false;
  final List<String> progDkitIfxPatch = ['IFX1', 'IFX2', 'IFX3', 'IFX4', 'IFX5'];
  int _osc1SendToMfx1 = 40;
  int _osc1SendToMfx2 = 64;
  int _osc2SendToMfx1 = 40;
  int _osc2SendToMfx2 = 64;
  bool _mfxChainOn = false;
  int _mfxChainLevel = 64;
  final List<String> _ifxCategoryFilters = List.filled(5, 'ALL');
  final List<String> _mfxCategoryFilters = List.filled(2, 'ALL');
  final Map<String, Map<String, dynamic>> _fxParamValues = {};
  final Map<String, int> _fxSlotBoundEffectId = {};
  final Map<String, int> _fxSlotEpoch = {};
  final Map<String, bool> _fxSlotGenericFallbackMode = {};
  final Map<String, Timer> _fxPendingTxTimers = {};
  final Set<String> _fxSwitchingSlots = {};
  bool _isDisposed = false;

  // --- Floating Performance Tools ---
  bool _autoSustainOn = false;
  bool _smartSustainOn = false;
  int _smartSustainGapMs = 28;
  int _autoSustainTimeoutSec = 10; // Safety limiter: 5..30 detik
  int _autoSustainRemainingSec = 0;
  Timer? _autoSustainTimer;
  int _sustainRetriggerCount = 0;
  static const int _maxSustainRetriggers = 24;
  final List<bool> _sustainChannels = List.generate(16, (i) => i == 1 || i == 2);
  DateTime _lastChordTrigger = DateTime.fromMillisecondsSinceEpoch(0);
  int _smartPulseCount = 0;

  late XyPadState xyPad1;
  late XyPadState xyPad2;

  bool _gyroEnabled = false;
  bool _gyroSimulationMode = false;
  double _gyroPitch = 0.0;
  double _gyroRoll = 0.0;
  double _gyroYaw = 0.0;
  double _gyroCenterPitch = 0.0;
  double _gyroCenterRoll = 0.0;
  double _gyroDeadzone = 0.08;
  String _gyroXTarget = 'CC#74 Filter Cutoff';
  String _gyroYTarget = 'CC#01 Mod Wheel (+)';
  int _lastGyroSentX = -1;
  int _lastGyroSentY = -1;

  Kross2EditorState(this.midi) {
    _initChannelSlots();
    _initCombiAndSeqDefaults();
    _initSynthDefaults();
    _initArpAndStepMatrices();
    _initDefaultGroupSnapshots();

    xyPad1 = XyPadState(
      id: 'XY1',
      xTarget: 'CC#74 Filter Cutoff',
      yTarget: 'CC#71 Filter Resonance',
    );
    xyPad2 = XyPadState(
      id: 'XY2',
      xTarget: 'CC#93 MFX1 Send (Delay/Cho)',
      yTarget: 'CC#91 MFX2 Send (Reverb)',
    );

    _gyroSimulationMode = kIsWeb ||
        defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS;

    _midiRxSub = midi.onMidiData.listen(_handleIncomingMidi);
    _midiTxSub = midi.onTxChannelActivity.listen(_pulseChannelActivity);
    _combiSub = midi.onCombiDump.listen(_syncFromCombiDump);
    _progSub = midi.onProgramDump.listen(_syncFromProgramDump);
    _seqSub = midi.onSeqDump.listen(_syncFromSeqDump);
    _bankSub = midi.onBankDump.listen(_syncFromBankDump);
    _loadVirtualFavoritesFromDisk();
  }

  void attachVoiceDatabase(VoiceDatabaseRepository db) {
    _attachedVoiceDb = db;
    if (midi.isConnected && midi.sysexVerified && !_startupSyncTriggered && !_isHardwareSyncing) {
      _startupSyncTriggered = true;
      quickSyncCurrentState();
    }
  }

  /// Sinkronisasi instan (< 1 detik) hanya untuk patch aktif & status saat ini
  /// tanpa mengganti patch / membuat layar Korg KROSS 2 berkedip.
  Future<void> quickSyncCurrentState() async {
    if (!midi.isConnected) return;
    _hardwareSyncStatus = 'Sinkronisasi otomatis state aktif dari KROSS 2...';
    scheduleAutoSyncCurrentDump(targetMode: _mode, delayMs: 25);
    _batchSyncCompleted = true;
    notifyListeners();
  }

  /// On-Demand / Lazy Loading untuk 1 Bank User saja (64 slot: `User 0`..`User 7`).
  /// Hanya dipanggil saat pengguna membuka layar Browse Preset & menekan "Sync Bank Ini".
  Future<void> syncSingleUserBank(VoiceDatabaseRepository db, int userBankIndex) async {
    _attachedVoiceDb = db;
    if (_isHardwareSyncing) return;
    final safeBank = userBankIndex.clamp(0, 7);
    _isHardwareSyncing = true;
    _cancelHardwareSyncRequested = false;
    _hardwareSyncProgress = 0.02;
    _hardwareSyncStatus = 'Sync Bank User $safeBank (U${(safeBank * 64).toString().padLeft(3, '0')}–U${(safeBank * 64 + 63).toString().padLeft(3, '0')})...';
    notifyListeners();

    try {
      if (!midi.isConnected) {
        await midi.refreshDevices(autoConnect: true);
      }
      if (!midi.isConnected) {
        _hardwareSyncProgress = 1.0;
        _hardwareSyncStatus = 'Offline — menampilkan Cache Lokal';
        return;
      }

      midi.switchMode(Kross2Protocol.modeProgram);
      await Future.delayed(const Duration(milliseconds: 25));

      final startSlot = safeBank * 64;
      for (int i = 0; i < 64; i++) {
        if (_cancelHardwareSyncRequested) break;
        final slot = startSlot + i;
        final addr = Kross2Protocol.userProgramAddress(slot);
        final extracted = await _scanSingleUserSlot(slot);
        if (extracted != null && extracted.trim().isNotEmpty) {
          db.upsertSingleUserProgram(addr.bankCode, extracted.trim());
        }
        _hardwareSyncProgress = (i + 1) / 64.0;
        if (i % 4 == 0 || i == 63) {
          _hardwareSyncStatus = 'Sync Bank User $safeBank (${addr.bankCode} • ${i + 1}/64)...';
          notifyListeners();
        }
        if ((i + 1) % 16 == 0) {
          db.saveHardwareCacheCheckpoint();
        }
      }

      _hardwareSyncProgress = 1.0;
      _hardwareSyncStatus = _cancelHardwareSyncRequested
          ? 'Sync Bank User $safeBank dihentikan (cache tersimpan)'
          : 'Sync Bank User $safeBank selesai (${db.loadedUserProgramCount} User Prog di cache)';
      db.saveHardwareCacheCheckpoint();
    } finally {
      _isHardwareSyncing = false;
      notifyListeners();
    }
  }

  /// Helper antrean pembacaan massal dengan jeda aman 20ms + timeout & auto-retry (maks 2x).
  Future<bool> _requestBankWithRetry({
    required int expectedObjType,
    required VoidCallback sendRequest,
    Duration timeout = const Duration(milliseconds: 220),
    int maxAttempts = 2,
  }) async {
    for (int attempt = 1; attempt <= maxAttempts; attempt++) {
      _expectedBankObjType = expectedObjType;
      _pendingBankDumpAck = Completer<bool>();
      sendRequest();
      bool received = false;
      try {
        received = await _pendingBankDumpAck!.future.timeout(timeout);
      } catch (_) {
        received = false;
      } finally {
        _pendingBankDumpAck = null;
        _expectedBankObjType = null;
      }
      // Jeda aman antar-paket 20ms agar buffer SysEx KROSS 2 tidak pernah overflow (0x24)
      await Future.delayed(const Duration(milliseconds: 20));
      if (received) return true;
    }
    return false;
  }

  void cancelHardwareSync() {
    _cancelHardwareSyncRequested = true;
    if (_pendingCurrentDumpName != null && !_pendingCurrentDumpName!.isCompleted) {
      _pendingCurrentDumpName!.complete(null);
    }
  }

  /// Bulk scan 1 slot User Program `Uxxx` (0..511):
  /// Kirim CC#00 = 0x00, CC#32 = 6 + (xxx ~/ 64), PC = xxx % 64, lalu tunggu SysEx 0x75 Current Dump Data
  /// (atau kirim Dump Request 0x74 00 jika belum tiba) dan ekstrak nama ASCII dari payload-nya.
  Future<String?> _scanSingleUserSlot(int slot) async {
    final addr = Kross2Protocol.userProgramAddress(slot);
    final ch = midi.globalChannel;
    _pendingCurrentDumpName = Completer<String?>();
    midi.sendBankAndProgram(msb: addr.msb, lsb: addr.lsb, program: addr.pc, channelZeroBased: ch);
    String? name;
    try {
      name = await _pendingCurrentDumpName!.future.timeout(const Duration(milliseconds: 70));
    } catch (_) {
      name = null;
    }
    if ((name == null || name.isEmpty) && !_cancelHardwareSyncRequested) {
      _pendingCurrentDumpName = Completer<String?>();
      midi.requestCurrentProgramDump();
      try {
        name = await _pendingCurrentDumpName!.future.timeout(const Duration(milliseconds: 85));
      } catch (_) {
        name = null;
      }
    }
    _pendingCurrentDumpName = null;
    return name;
  }

  /// Sinkronisasi awal parameter Arpeggiator & A2 Audio/Controller dari hardware (Current Program Dump + Global).
  Future<void> _syncArpAndAudioControllerState() async {
    midi.requestCurrentProgramDump();
    await Future.delayed(const Duration(milliseconds: 35));
    midi.requestCurrentCombiDump();
    await Future.delayed(const Duration(milliseconds: 25));
  }

  /// Engine Batch Hardware Loader (`syncAllBanksBatch`):
  /// Menarik secara massal & otomatis saat Quick Setup (dapat berjalan di latar belakang):
  /// 1. Auto-Sync Current Program/Combi (Arpeggiator & A2 Audio/Controller)
  /// 2. Bulk Scan User Program Bank 0–7 (U000–U511 via CC#00=0, CC#32=6..13, PC=0..63 + 0x75)
  /// 3. Batch Favorites Bank A–H (8×16 = 128 slot)
  Future<void> syncAllBanksBatch(VoiceDatabaseRepository db) async {
    _attachedVoiceDb = db;
    if (_isHardwareSyncing) return;
    _isHardwareSyncing = true;
    _cancelHardwareSyncRequested = false;
    _batchSyncCompleted = false;
    _batchUserProgDone = 0;
    _batchUserCombiDone = 0;
    _batchFavoritesDone = 0;
    _hardwareSyncProgress = 0.02;
    _hardwareSyncStatus = 'Menyinkronkan Arpeggiator, Audio/Controller & Current Dump...';
    notifyListeners();

    try {
      if (!midi.isConnected) {
        await midi.refreshDevices(autoConnect: true);
      }
      if (!midi.isConnected) {
        _hardwareSyncProgress = 1.0;
        _hardwareSyncStatus = 'Offline — menggunakan Cache Lokal (kross2_hardware_cache.json)';
        return;
      }

      // 0. Auto-Sync Arpeggiator & A2 Audio/Controller via Current Program/Combi Dump
      await _syncArpAndAudioControllerState();
      if (_cancelHardwareSyncRequested) return;

      // 1. Bulk Scan User Program Bank 0–7 (U000–U511: 512 slot)
      midi.switchMode(Kross2Protocol.modeProgram);
      await Future.delayed(const Duration(milliseconds: 25));

      for (int slot = 0; slot < 512; slot++) {
        if (_cancelHardwareSyncRequested) break;
        final addr = Kross2Protocol.userProgramAddress(slot);
        final extracted = await _scanSingleUserSlot(slot);
        if (extracted != null && extracted.trim().isNotEmpty) {
          db.upsertSingleUserProgram(addr.bankCode, extracted.trim());
        }
        _batchUserProgDone = slot + 1;
        _hardwareSyncProgress = 0.05 + (0.80 * (_batchUserProgDone / 512.0));
        if (slot % 4 == 0 || slot == 511) {
          _hardwareSyncStatus =
              'Bulk Scan ${addr.bankLabel} (${addr.bankCode} • $_batchUserProgDone/512) • Loaded: ${db.loadedUserProgramCount}';
          notifyListeners();
        }
        if ((slot + 1) % 16 == 0) {
          db.saveHardwareCacheCheckpoint();
        }
      }

      // 2. Batch Favorites Bank A–H (8×16 = 128 slot)
      if (!_cancelHardwareSyncRequested) {
        for (int b = 0; b < 8; b++) {
          if (_cancelHardwareSyncRequested) break;
          _hardwareSyncStatus =
              'Memuat Favorites Bank A–H ($_batchFavoritesDone/128)...';
          notifyListeners();
          await _requestBankWithRetry(
            expectedObjType: 0x08,
            sendRequest: () => midi.requestFavoritesBankDump(bankIndex: b),
          );
          _batchFavoritesDone = ((b + 1) * 16);
          _hardwareSyncProgress = 0.85 + (0.15 * (_batchFavoritesDone / 128.0));
          db.saveHardwareCacheCheckpoint();
          notifyListeners();
        }
      }

      _batchSyncCompleted = !_cancelHardwareSyncRequested;
      _hardwareSyncProgress = 1.0;
      _hardwareSyncStatus = _cancelHardwareSyncRequested
          ? 'Scan dihentikan (${db.loadedUserProgramCount} User Prog tersimpan di cache)'
          : 'Sync Selesai: User Prog (${db.loadedUserProgramCount}/512) • Arp & Audio/Ctrl • Favorites A–H';
      db.saveHardwareCacheCheckpoint();
    } finally {
      _isHardwareSyncing = false;
      notifyListeners();
    }
  }

  /// Alias kompatibilitas untuk memicu batch sync penuh.
  Future<void> syncAllFromHardware(VoiceDatabaseRepository db) => syncAllBanksBatch(db);

  /// Bulk Scan / Import seluruh Bank User 0–7 (`U000–U511`, LSB 6–13, PC 0–63) dari Korg KROSS 2.
  Future<void> importUserBanksFromHardware(VoiceDatabaseRepository db) async {
    _attachedVoiceDb = db;
    if (_isHardwareSyncing) return;
    _isHardwareSyncing = true;
    _cancelHardwareSyncRequested = false;
    _batchUserProgDone = 0;
    _hardwareSyncProgress = 0.02;
    _hardwareSyncStatus = 'Memulai Bulk Scan User 0–7 (U000–U511) dari KROSS 2...';
    notifyListeners();

    try {
      if (!midi.isConnected) {
        await midi.refreshDevices(autoConnect: true);
      }
      if (!midi.isConnected) {
        _hardwareSyncProgress = 1.0;
        _hardwareSyncStatus = 'Offline — menampilkan Cache Lokal (kross2_hardware_cache.json)';
        return;
      }

      midi.switchMode(Kross2Protocol.modeProgram);
      await Future.delayed(const Duration(milliseconds: 25));

      for (int slot = 0; slot < 512; slot++) {
        if (_cancelHardwareSyncRequested) break;
        final addr = Kross2Protocol.userProgramAddress(slot);
        final extracted = await _scanSingleUserSlot(slot);
        if (extracted != null && extracted.trim().isNotEmpty) {
          db.upsertSingleUserProgram(addr.bankCode, extracted.trim());
        }
        _batchUserProgDone = slot + 1;
        _hardwareSyncProgress = _batchUserProgDone / 512.0;
        if (slot % 4 == 0 || slot == 511) {
          _hardwareSyncStatus =
              'Scanning ${addr.bankLabel} (${addr.bankCode} • $_batchUserProgDone/512) • Ditemukan: ${db.loadedUserProgramCount}';
          notifyListeners();
        }
        if ((slot + 1) % 16 == 0) {
          db.saveHardwareCacheCheckpoint();
        }
      }

      _hardwareSyncProgress = 1.0;
      _hardwareSyncStatus = _cancelHardwareSyncRequested
          ? 'Scan User dihentikan (${db.loadedUserProgramCount} tersimpan di cache)'
          : 'Bulk Scan User 0–7 selesai (${db.loadedUserProgramCount}/512 tersimpan di cache)';
      db.saveHardwareCacheCheckpoint();
    } finally {
      _isHardwareSyncing = false;
      notifyListeners();
    }
  }

  void _syncFromBankDump(ParsedBankDump dump) {
    final db = _attachedVoiceDb;
    if (db != null && dump.names.isNotEmpty) {
      if (dump.objType == 0x00) {
        final userBankIdx = dump.bankIndex >= 0x06 && dump.bankIndex <= 0x0D
            ? (dump.bankIndex - 0x06)
            : (dump.bankIndex >= 0x40 ? (dump.bankIndex - 0x40).clamp(0, 7) : 0);
        db.applyUserProgramNames(dump.names, userBankIndex: userBankIdx);
      } else if (dump.objType == 0x01) {
        final userBankIdx = dump.bankIndex >= 0x06 && dump.bankIndex <= 0x0D
            ? (dump.bankIndex - 0x06)
            : (dump.bankIndex >= 0x40 ? (dump.bankIndex - 0x40).clamp(0, 7) : 0);
        db.applyUserCombiNames(dump.names, userBankIndex: userBankIdx);
      } else if (dump.objType == 0x08) {
        final startIdx = (dump.bankIndex.clamp(0, 7)) * 16;
        db.applyHardwareFavoriteNames(dump.names, startIndex: startIdx);
      }
    }
    if (_pendingBankDumpAck != null &&
        !_pendingBankDumpAck!.isCompleted &&
        (_expectedBankObjType == null || _expectedBankObjType == dump.objType)) {
      _pendingBankDumpAck!.complete(true);
    }
  }

  File? _virtualFavoritesFile() {
    if (kIsWeb) return null;
    try {
      final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
      final base = (home != null && home.isNotEmpty) ? '$home/.config/kross2_controller' : Directory.systemTemp.path;
      return File('$base/virtual_favorites.json');
    } catch (_) {
      return null;
    }
  }

  void _loadVirtualFavoritesFromDisk() {
    final f = _virtualFavoritesFile();
    if (f == null) return;
    try {
      if (f.existsSync()) {
        final raw = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
        raw.forEach((k, v) {
          if (v is Map<String, dynamic>) {
            _virtualFavorites[k] = VirtualFavoriteSlot.fromJson(v);
          }
        });
      }
    } catch (_) {
      // Abaikan jika gagal baca (misal lingkungan sandbox/test)
    }
  }

  void _saveVirtualFavoritesToDisk() {
    final f = _virtualFavoritesFile();
    if (f == null) return;
    try {
      if (!f.parent.existsSync()) f.parent.createSync(recursive: true);
      final encoded = jsonEncode(_virtualFavorites.map((k, v) => MapEntry(k, v.toJson())));
      f.writeAsStringSync(encoded);
    } catch (_) {
      // Abaikan jika gagal tulis
    }
  }

  void _initChannelSlots() {
    const defaults = [
      ('PIANO', 'Kross Grand Piano 1'),
      ('STRINGS', 'Stereo Strings 1'),
      ('SYNTH PAD', 'Sine Pad'),
      ('E.PIANO', 'E.P.Suit R&B SW1/2'),
      ('ORGAN', 'E.Organ Gospel'),
      ('BASS', 'E.Bass Finger 1'),
      ('SYNTH LEAD', 'Memory Lead SW2'),
      ('BELL', 'Ensemble Bells'),
      ('BRASS', 'Open Brass'),
      ('DRUM/SFX', 'Rock Kit 1'),
      ('GUITAR', 'Nylon Guitar 1'),
      ('SYNTH PAD', 'Warm Fire Pad'),
      ('STRINGS', 'Orchestra'),
      ('PIANO', 'Bright Grand Piano 1'),
      ('E.PIANO', 'E.P.Dyno Studio'),
      ('DRUM/SFX', 'Percussion Kit'),
    ];
    channelSlots = List.generate(
      16,
      (i) => MidiChannelSlotInfo(
        channel: i + 1,
        category: defaults[i].$1,
        voiceName: defaults[i].$2,
      ),
    );
  }

  void _initCombiAndSeqDefaults() {
    combiArpA = CombiArpUnitConfig(
      id: 'A',
      run: true,
      patternNumber: -5,
      patternName: 'Preset: UP',
      resolution: '1/16',
      octave: 1,
      sort: true,
      latch: false,
      keySync: true,
      keyboard: true,
    );
    combiArpB = CombiArpUnitConfig(
      id: 'B',
      run: false,
      patternNumber: -4,
      patternName: 'Preset: Down',
      resolution: '1/8',
      octave: 2,
      sort: false,
      latch: false,
      keySync: true,
      keyboard: true,
    );
    combiDrumTrack = CombiDrumTrackConfig();
    combiTimbres = List.generate(
      16,
      (i) => CombiTimbreConfig(
        timbreNumber: i + 1,
        status: i < 6 ? 'INT' : 'OFF',
        midiChannel: i < 2 ? 1 : i + 1,
        bankCode: i == 0 ? 'A000' : (i == 1 ? 'C001' : 'A${i.toString().padLeft(3, '0')}'),
        programName: channelSlots[i].voiceName,
        category: channelSlots[i].category,
        volume: i == 0 ? 127 : (i == 1 ? 85 : (i < 6 ? 78 : 0)),
        keyBottom: i == 4 ? 0 : (i == 5 ? 52 : 0),
        keyTop: i == 4 ? 51 : 127,
        arpRunA: i == 0,
        arpRunB: i == 1,
      ),
    );
    seqTracks = List.generate(
      16,
      (i) => SeqTrackConfig(
        trackNumber: i + 1,
        status: i == 0 ? 'REC' : (i < 8 ? 'PLAY' : 'MUTE'),
        midiChannel: i + 1,
        programName: channelSlots[i].voiceName,
        volume: i < 8 ? 105 : 80,
      ),
    );
    seqMixerTracks = List.generate(
      16,
      (i) => CombiTimbreConfig(
        timbreNumber: i + 1,
        status: i < 8 ? 'INT' : 'OFF',
        midiChannel: i + 1,
        bankCode: i == 0
            ? 'A000'
            : (i == 9 ? 'G000' : 'A${i.toString().padLeft(3, '0')}'),
        programName: channelSlots[i].voiceName,
        category: channelSlots[i].category,
        volume: i < 8 ? 105 : 80,
        pan: 64,
        muted: i >= 8,
      ),
    );
  }

  void _initSynthDefaults() {
    osc1 = OscState(
      oscNumber: 1,
      zones: [
        MultisampleZone(msNumber: 4, bank: 'Stereo', name: 'KROSS Piano-f-L', bottomVel: 96, zoneBottom: 96, zoneTop: 127),
        MultisampleZone(msNumber: 2, bank: 'Stereo', name: 'KROSS Piano-mf-L', bottomVel: 64, zoneBottom: 64, zoneTop: 95),
        MultisampleZone(msNumber: 0, bank: 'Stereo', name: 'KROSS Piano-mp-L', bottomVel: 32, zoneBottom: 32, zoneTop: 63),
        MultisampleZone(msNumber: 10, bank: 'Mono', name: 'KROSS Pf mp Mono', bottomVel: 1, zoneBottom: 1, zoneTop: 31),
      ],
    );
    osc2 = OscState(
      oscNumber: 2,
      zones: [
        MultisampleZone(msNumber: 199, bank: 'Mono', name: 'Str.Ensemble 1', bottomVel: 64, zoneBottom: 64, zoneTop: 127),
        MultisampleZone(msNumber: 176, bank: 'Mono', name: 'Voice-Choir', bottomVel: 1, zoneBottom: 1, zoneTop: 63),
        MultisampleZone(msNumber: 289, bank: 'Mono', name: 'White Pad', bottomVel: 1, zoneBottom: 1, zoneTop: 1, enabled: false),
        MultisampleZone(msNumber: 294, bank: 'Mono', name: 'Syn-Air Pad', bottomVel: 1, zoneBottom: 1, zoneTop: 1, enabled: false),
      ],
    );
    pitchEg = EnvelopeState(
      startLevel: 0,
      attackTime: 10,
      attackLevel: 20,
      attackCurve: 2,
      decayTime: 35,
      decayCurve: 4,
      breakLevel: 8,
      slopeTime: 30,
      slopeCurve: 2,
      sustainLevel: 0,
      releaseTime: 40,
      releaseCurve: 5,
      releaseLevel: 0,
    );

    filter1 = FilterSectionState(
      filterNumber: 1,
      routing: 'Serial',
      filterA: FilterUnitState(type: 'Low Pass (LPF)', frequency: 76, resonance: 18),
      filterB: FilterUnitState(type: 'High Pass (HPF)', frequency: 12, resonance: 0),
      eg: EnvelopeState(attackTime: 10, decayTime: 55, breakLevel: 65, sustainLevel: 50, releaseTime: 46),
    );
    filter2 = FilterSectionState(
      filterNumber: 2,
      routing: 'Parallel',
      filterA: FilterUnitState(type: 'Low Pass (LPF)', frequency: 64, resonance: 24),
      filterB: FilterUnitState(type: 'Band Pass (BPF)', frequency: 48, resonance: 12),
      eg: EnvelopeState(attackTime: 28, decayTime: 62, breakLevel: 72, sustainLevel: 68, releaseTime: 64),
    );
    amp1 = AmpSectionState(
      ampNumber: 1,
      level: 120,
      pan: 64,
      eg: EnvelopeState(attackTime: 4, decayTime: 58, breakLevel: 70, sustainLevel: 62, releaseTime: 42),
    );
    amp2 = AmpSectionState(
      ampNumber: 2,
      level: 96,
      pan: 64,
      eg: EnvelopeState(attackTime: 34, decayTime: 45, breakLevel: 85, sustainLevel: 84, releaseTime: 68),
    );
    osc1Lfo1 = LfoUnitState(title: 'OSC1 LFO1', waveform: 'Triangle', frequency: 52);
    osc1Lfo2 = LfoUnitState(title: 'OSC1 LFO2', waveform: 'Sine', frequency: 38);
    osc2Lfo1 = LfoUnitState(title: 'OSC2 LFO1', waveform: 'Saw', frequency: 60);
    osc2Lfo2 = LfoUnitState(title: 'OSC2 LFO2', waveform: 'Random 4 (Continuous)', frequency: 26);
    commonLfo = LfoUnitState(title: 'Common LFO', waveform: 'Sine', frequency: 44, midiSync: true);
    osc1AmsMix1 = AmsMixerUnit(name: 'OSC1 AMS Mixer 1');
    osc2AmsMix1 = AmsMixerUnit(name: 'OSC2 AMS Mixer 1', amsA: 'After touch', amsB: 'LFO2');
    amsMix2 = AmsMixerUnit(name: 'OSC1 AMS Mixer 2', mixerType: 'Offset', amsA: 'Knob Mod1:CC#17', amsB: 'Common KTrk1');
    osc2AmsMix2 = AmsMixerUnit(name: 'OSC2 AMS Mixer 2', mixerType: 'Offset', amsA: 'Knob Mod1:CC#17', amsB: 'Common KTrk1');

    ifxSlots = [
      const Kross2EffectSlot(
        slot: 'IFX1',
        enabled: true,
        chainNext: true,
        chainTo: 2,
        effectTypeId: 1, // S01: Stereo Compressor
        pan: 64,
        busSelect: 'L/R',
        fxControlBus: 'Off',
        send1: 40,
        send2: 64,
      ),
      const Kross2EffectSlot(
        slot: 'IFX2',
        enabled: true,
        chainNext: false,
        chainTo: 3,
        effectTypeId: 7, // S07: St.Parametric 4EQ
        pan: 64,
        busSelect: 'L/R',
        fxControlBus: 'Off',
        send1: 0,
        send2: 54,
      ),
      const Kross2EffectSlot(
        slot: 'IFX3',
        enabled: false,
        chainNext: false,
        chainTo: 4,
        effectTypeId: 29, // S29: Stereo Phaser
        pan: 64,
        busSelect: 'L/R',
        fxControlBus: 'Off',
        send1: 40,
        send2: 60,
      ),
      const Kross2EffectSlot(
        slot: 'IFX4',
        enabled: false,
        chainNext: false,
        chainTo: 5,
        effectTypeId: 37, // S37: Stereo Tremolo
        pan: 64,
        busSelect: 'L/R',
        fxControlBus: 'Off',
        send1: 0,
        send2: 45,
      ),
      const Kross2EffectSlot(
        slot: 'IFX5',
        enabled: true,
        chainNext: false,
        chainTo: 0,
        effectTypeId: 3, // S03: Stereo Limiter
        pan: 64,
        busSelect: 'L/R',
        fxControlBus: 'Off',
        send1: 0,
        send2: 15,
      ),
    ];
    mfxSlots = [
      const Kross2EffectSlot(
        slot: 'MFX1',
        enabled: true,
        effectTypeId: 64, // S64: Stereo Chorus
        send1: 100,
        send2: 0,
        returnLevel: 100,
      ),
      const Kross2EffectSlot(
        slot: 'MFX2',
        enabled: true,
        effectTypeId: 105, // S105: Reverb Hall
        send1: 0,
        send2: 96,
        returnLevel: 96,
      ),
    ];
    for (final s in [...ifxSlots, ...mfxSlots]) {
      _fxSlotBoundEffectId[s.slot] = s.effectTypeId;
      _fxSlotEpoch[s.slot] = 0;
      _fxSlotGenericFallbackMode[s.slot] = false;
      _fxParamValues[s.slot] = Kross2EffectSchemas.defaultValuesForEffectId(s.effectTypeId);
    }
  }

  void _initArpAndStepMatrices() {
    _arpMatrix = List.generate(12, (_) => List.filled(64, false));
    _fillArpMatrixSeed(0);
    _stepSeqGrid = List.generate(13, (_) => List.filled(16, false));
    for (int s = 0; s < 16; s++) {
      if (s % 4 == 0) _stepSeqGrid[0][s] = true;
      if (s == 4 || s == 12) _stepSeqGrid[1][s] = true;
      if (s % 2 == 0) _stepSeqGrid[2][s] = true;
      if (s == 0 || s == 8) _stepSeqGrid[12][s] = true;
    }
  }

  void _fillArpMatrixSeed(int seed) {
    for (final row in _arpMatrix) {
      row.fillRange(0, row.length, false);
    }
    final preset = Kross2Catalog.arpPresets[seed.abs() % Kross2Catalog.arpPresets.length];
    for (int col = 0; col < 64; col++) {
      final row = preset.steps[(col + seed.abs()) % preset.steps.length].clamp(0, 11);
      _arpMatrix[11 - row][col] = true;
    }
  }

  void _initDefaultGroupSnapshots() {
    _groupDefaults['a1_tone'] = _captureGroup('a1_tone');
    _groupDefaults['a1_eg'] = _captureGroup('a1_eg');
    _groupDefaults['a1_mixer'] = _captureGroup('a1_mixer');
    _groupDefaults['a1_arp'] = {'g': 0, 'v': 0, 's': 0};
    _groupDefaults['a2_automation'] = _captureGroup('a2_automation');
    _groupDefaults['a3_tone'] = _captureGroup('a3_tone');
    _groupDefaults['a3_fx'] = _captureGroup('a3_fx');
    _groupDefaults['a3_audio'] = _captureGroup('a3_audio');
    _groupDefaults['c5_pitcheg'] = _captureGroup('c5_pitcheg');
  }

  // --- History Snapshot (BACK Undo & RESET) ---
  Map<String, dynamic> _captureGroup(String groupKey) {
    switch (groupKey) {
      case 'a1_tone':
        return {'cutoff': _toneCutoff, 'res': _toneResonance, 'eg': _toneEgInt, 'vel': _toneVelInt};
      case 'a1_eg':
        return {'atk': _egAdjAttack, 'dcy': _egAdjDecay, 'sus': _egAdjSustain, 'rel': _egAdjRelease};
      case 'a1_mixer':
        return {
          'o1': _osc1Level, 'o2': _osc2Level, 'dr': _drumTrackLevel, 'st': _stepSeqLevel,
          'p1': _osc1Play, 'p2': _osc2Play, 'pd': _drumMixPlay, 'ps': _stepSeqMixPlay,
        };
      case 'a1_arp':
        return {'g': _arpGate, 'v': _arpVelocity, 's': _arpSwing};
      case 'a2_automation':
        return {
          'c': _autoCutoff, 'r': _autoResonance, 'e': _autoEgInt, 'rel': _autoRelease,
          'atk': _autoAttack, 'dcy': _autoDecay, 'sus': _autoSustain, 'pan': _autoPan,
        };
      case 'a3_tone':
        return {'c': _rtCutoff, 'r': _rtResonance, 'atk': _rtAttack, 'e': _rtEgInt, 'rel': _rtRelease};
      case 'a3_fx':
        return {'ifx': _rtInsertFx, 'mfx2': _rtMfx2Reverb};
      case 'a3_audio':
        return {'gain': _rtAudioGain, 'rev': _rtAudioMfx2Reverb, 'fxc': _rtFxControl};
      case 'c5_pitcheg':
        return {
          'sl': pitchEg.startLevel, 'at': pitchEg.attackTime, 'al': pitchEg.attackLevel,
          'ac': pitchEg.attackCurve, 'dt': pitchEg.decayTime, 'dc': pitchEg.decayCurve,
          'bl': pitchEg.breakLevel, 'st': pitchEg.slopeTime, 'sc': pitchEg.slopeCurve,
          'rt': pitchEg.releaseTime, 'rc': pitchEg.releaseCurve, 'rl': pitchEg.releaseLevel,
        };
      default:
        return {};
    }
  }

  void _applyGroupSnapshot(String groupKey, Map<String, dynamic> snap) {
    if (snap.isEmpty) return;
    final ch = _activeTxChannel;
    final gch = midi.globalChannel;
    switch (groupKey) {
      case 'a1_tone':
        _toneCutoff = (snap['cutoff'] as int).clamp(-64, 64);
        _toneResonance = (snap['res'] as int).clamp(-64, 64);
        _toneEgInt = (snap['eg'] as int).clamp(-64, 64);
        _toneVelInt = (snap['vel'] as int).clamp(-64, 64);
        filter1.filterA.frequency = ((_toneCutoff + 64) * 99 / 127).round();
        filter1.filterA.resonance = ((_toneResonance + 64) * 99 / 127).round();
        midi.sendSysEx(Kross2Protocol.toneAdjustCutoffSysEx(gch, _toneCutoff), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.toneAdjustResonanceSysEx(gch, _toneResonance), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.toneAdjustEgIntSysEx(gch, _toneEgInt), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.toneAdjustVelIntSysEx(gch, _toneVelInt), delayAfterMs: 12);
        break;
      case 'a1_eg':
        _egAdjAttack = (snap['atk'] as int).clamp(-64, 64);
        _egAdjDecay = (snap['dcy'] as int).clamp(-64, 64);
        _egAdjSustain = (snap['sus'] as int).clamp(-64, 64);
        _egAdjRelease = (snap['rel'] as int).clamp(-64, 64);
        midi.sendSysEx(Kross2Protocol.egAdjustAttackSysEx(gch, _egAdjAttack), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.egAdjustDecaySysEx(gch, _egAdjDecay), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.egAdjustSustainSysEx(gch, _egAdjSustain), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.egAdjustReleaseSysEx(gch, _egAdjRelease), delayAfterMs: 12);
        break;
      case 'a1_mixer':
        _osc1Level = snap['o1'] as int;
        _osc2Level = snap['o2'] as int;
        _drumTrackLevel = snap['dr'] as int;
        _stepSeqLevel = snap['st'] as int;
        _osc1Play = snap['p1'] as bool? ?? true;
        _osc2Play = snap['p2'] as bool? ?? true;
        _drumMixPlay = snap['pd'] as bool? ?? true;
        _stepSeqMixPlay = snap['ps'] as bool? ?? true;
        amp1.level = _osc1Level;
        amp2.level = _osc2Level;
        _drumProgVolume = _drumTrackLevel;
        midi.sendSysEx(Kross2Protocol.mixerOsc1MuteSysEx(gch, play: _osc1Play), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.mixerOsc1VolumeSysEx(gch, _osc1Level), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.mixerOsc2MuteSysEx(gch, play: _osc2Play), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.mixerOsc2VolumeSysEx(gch, _osc2Level), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.mixerDrumTrackMuteSysEx(gch, play: _drumMixPlay), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.mixerDrumTrackVolumeSysEx(gch, _drumTrackLevel), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.mixerStepSeqMuteSysEx(gch, play: _stepSeqMixPlay), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.mixerStepSeqVolumeSysEx(gch, _stepSeqLevel), delayAfterMs: 12);
        break;
      case 'a1_arp':
        _arpGate = (snap['g'] as int).clamp(-64, 63);
        _arpVelocity = (snap['v'] as int).clamp(-64, 63);
        _arpSwing = (snap['s'] as int).clamp(-64, 63);
        midi.sendSysEx(Kross2Protocol.arpGateSysEx(gch, _arpGate), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.arpVelocitySysEx(gch, _arpVelocity), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.arpSwingSysEx(gch, _arpSwing), delayAfterMs: 12);
        break;
      case 'a2_automation':
        _autoCutoff = snap['c'] as int;
        _autoResonance = snap['r'] as int;
        _autoEgInt = snap['e'] as int;
        _autoRelease = snap['rel'] as int;
        _autoAttack = snap['atk'] as int? ?? 64;
        _autoDecay = snap['dcy'] as int? ?? 64;
        _autoSustain = snap['sus'] as int? ?? 64;
        _autoPan = snap['pan'] as int? ?? 64;
        midi.sendControlChange(ch, Kross2Protocol.ccCutoff, _autoCutoff, bypassThrottle: true);
        midi.sendControlChange(ch, Kross2Protocol.ccResonance, _autoResonance, bypassThrottle: true);
        midi.sendControlChange(ch, Kross2Protocol.ccFilterEgInt, _autoEgInt, bypassThrottle: true);
        midi.sendControlChange(ch, Kross2Protocol.ccRelease, _autoRelease, bypassThrottle: true);
        midi.sendControlChange(ch, Kross2Protocol.ccAttack, _autoAttack, bypassThrottle: true);
        midi.sendControlChange(ch, Kross2Protocol.ccDecay, _autoDecay, bypassThrottle: true);
        midi.sendSysEx(Kross2Protocol.egAdjustSustainSysEx(gch, (_autoSustain - 64).clamp(-64, 64)), delayAfterMs: 10);
        midi.sendControlChange(ch, Kross2Protocol.ccPan, _autoPan, bypassThrottle: true);
        break;
      case 'a3_tone':
        _rtCutoff = snap['c'] as int;
        _rtResonance = snap['r'] as int;
        _rtAttack = snap['atk'] as int? ?? 64;
        _rtEgInt = snap['e'] as int;
        _rtRelease = snap['rel'] as int;
        midi.sendControlChange(ch, Kross2Protocol.ccCutoff, _rtCutoff, bypassThrottle: true);
        midi.sendControlChange(ch, Kross2Protocol.ccResonance, _rtResonance, bypassThrottle: true);
        midi.sendControlChange(ch, Kross2Protocol.ccAttack, _rtAttack, bypassThrottle: true);
        midi.sendControlChange(ch, Kross2Protocol.ccRelease, _rtRelease, bypassThrottle: true);
        break;
      case 'a3_fx':
        _rtInsertFx = snap['ifx'] as int;
        _rtMfx2Reverb = snap['mfx2'] as int;
        midi.sendControlChange(ch, 12, _rtInsertFx, bypassThrottle: true);
        midi.sendControlChange(ch, Kross2Protocol.ccMfx2Send, _rtMfx2Reverb, bypassThrottle: true);
        break;
      case 'a3_audio':
        _rtAudioGain = snap['gain'] as int;
        _rtAudioMfx2Reverb = snap['rev'] as int;
        _rtFxControl = snap['fxc'] as int? ?? 0;
        midi.sendSysEx(Kross2Protocol.audioInMicLevelSysEx(gch, _rtAudioGain), delayAfterMs: 12);
        midi.sendSysEx(Kross2Protocol.audioInMicSend2SysEx(gch, _rtAudioMfx2Reverb), delayAfterMs: 12);
        midi.sendControlChange(ch, Kross2Protocol.ccModWheelPos, _rtFxControl, bypassThrottle: true);
        break;
      case 'c5_pitcheg':
        pitchEg.startLevel = snap['sl'] as int;
        pitchEg.attackTime = snap['at'] as int;
        pitchEg.attackLevel = snap['al'] as int;
        pitchEg.attackCurve = snap['ac'] as int;
        pitchEg.decayTime = snap['dt'] as int;
        pitchEg.decayCurve = snap['dc'] as int;
        pitchEg.breakLevel = snap['bl'] as int;
        pitchEg.slopeTime = snap['st'] as int;
        pitchEg.slopeCurve = snap['sc'] as int;
        pitchEg.releaseTime = snap['rt'] as int;
        pitchEg.releaseCurve = snap['rc'] as int;
        pitchEg.releaseLevel = snap['rl'] as int;
        midi.sendSysEx(Kross2Protocol.programParam10SysEx(gch, group: 0x02, param: 0x51, value: pitchEg.attackTime));
        midi.sendSysEx(Kross2Protocol.programParam10SysEx(gch, group: 0x02, param: 0x57, value: pitchEg.releaseTime));
        break;
    }
    notifyListeners();
  }

  void recordHistory(String groupKey) {
    final stack = _groupHistory.putIfAbsent(groupKey, () => []);
    final snap = _captureGroup(groupKey);
    if (stack.isEmpty || stack.last.toString() != snap.toString()) {
      stack.add(snap);
      if (stack.length > 25) stack.removeAt(0);
    }
  }

  bool canUndoGroup(String groupKey) =>
      (_groupHistory[groupKey]?.isNotEmpty ?? false);

  void undoGroup(String groupKey) {
    final stack = _groupHistory[groupKey];
    if (stack == null || stack.isEmpty) return;
    final prev = stack.removeLast();
    _applyGroupSnapshot(groupKey, prev);
  }

  void resetGroup(String groupKey) {
    recordHistory(groupKey);
    final def = _groupDefaults[groupKey];
    if (def != null) _applyGroupSnapshot(groupKey, def);
  }

  // --- Interaction Settings Getters/Setters ---
  int get holdToEditMs => _holdToEditMs;
  bool get fineModeToggle => _fineModeToggle;
  bool get isFineActive => _fineModeToggle || _shiftHeld;
  double get zoomScale => _zoomScale;

  int get seqSongNumber => _seqSongNumber;
  bool get seqPlaying => _seqPlaying;
  bool get seqRecording => _seqRecording;
  bool get seqLoopOn => _seqLoopOn;
  int get seqMeasure => _seqMeasure;
  int get seqBeat => _seqBeat;
  int get seqTick => _seqTick;
  double get globalMasterTuneHz => _globalMasterTuneHz;
  bool get globalLocalControl => _globalLocalControl;
  String get globalMidiClock => _globalMidiClock;
  bool get globalEnableExclusive => _globalEnableExclusive;

  void setZoom(double scale) {
    _zoomScale = double.parse(scale.clamp(0.7, 1.6).toStringAsFixed(2));
    notifyListeners();
  }

  void zoomIn() => setZoom(_zoomScale + 0.1);
  void zoomOut() => setZoom(_zoomScale - 0.1);
  void resetZoom() => setZoom(1.0);

  void updateSeqTransport({
    int? songNumber, bool? playing, bool? recording, bool? loopOn, bool rewind = false,
  }) {
    if (songNumber != null) {
      _seqSongNumber = songNumber.clamp(0, 127);
      midi.sendRaw(Kross2Protocol.programChange(midi.globalChannel, _seqSongNumber), delayAfterMs: 40);
      scheduleAutoSyncCurrentDump(targetMode: 'SEQ', delayMs: 45);
    }
    if (playing != null) _seqPlaying = playing;
    if (recording != null) _seqRecording = recording;
    if (loopOn != null) _seqLoopOn = loopOn;
    if (rewind) {
      _seqMeasure = 1;
      _seqBeat = 1;
      _seqTick = 0;
    } else if (_seqPlaying) {
      _seqBeat = (_seqBeat % 4) + 1;
      if (_seqBeat == 1) _seqMeasure++;
    }
    notifyListeners();
  }

  void updateGlobalSettings({
    double? masterTuneHz, bool? localControl, String? midiClock, bool? enableExclusive,
  }) {
    if (masterTuneHz != null) _globalMasterTuneHz = masterTuneHz.clamp(430.0, 450.0);
    if (localControl != null) _globalLocalControl = localControl;
    if (midiClock != null) _globalMidiClock = midiClock;
    if (enableExclusive != null) _globalEnableExclusive = enableExclusive;
    notifyListeners();
  }

  void setHoldToEditMs(int ms) {
    _holdToEditMs = ms.clamp(100, 1000);
    notifyListeners();
  }

  void setFineModeToggle(bool v) {
    _fineModeToggle = v;
    notifyListeners();
  }

  void setShiftHeld(bool v) {
    if (_shiftHeld != v) {
      _shiftHeld = v;
      notifyListeners();
    }
  }

  // --- Universal Minimize Helpers ---
  bool isCollapsed(String panelId, {bool defaultCollapsed = false}) =>
      _collapsedPanels[panelId] ?? defaultCollapsed;

  void toggleCollapse(String panelId, {bool defaultCollapsed = false}) {
    _collapsedPanels[panelId] = !isCollapsed(panelId, defaultCollapsed: defaultCollapsed);
    notifyListeners();
  }

  // --- Getters ---
  EditorPageId get activePage => _activePage;
  int get activeSubTabIndex => subTabIndexFor(_activePage);
  int subTabIndexFor(EditorPageId page) => (_subTabIndices[page] ?? 0).clamp(0, page.subTabs.length - 1);
  String get mode => _mode;
  List<dynamic> get userPrograms => _attachedVoiceDb?.userPrograms ?? const [];
  String get activeUserBankLabel => _activeUserBankLabel;
  bool get isHardwareSyncing => _isHardwareSyncing;
  bool get batchSyncCompleted => _batchSyncCompleted;
  double get hardwareSyncProgress => _hardwareSyncProgress;
  String get hardwareSyncStatus => _hardwareSyncStatus;
  int get batchUserProgDone => _batchUserProgDone;
  int get batchUserCombiDone => _batchUserCombiDone;
  int get batchFavoritesDone => _batchFavoritesDone;
  int? get activeFavoriteIndex => _activeFavoriteIndex;
  String? get activeVirtualFavoriteCode => _activeVirtualFavoriteCode;
  Map<String, VirtualFavoriteSlot> get virtualFavorites => Map.unmodifiable(_virtualFavorites);
  int get activeTxChannel => _activeTxChannel;
  bool get arpOn => _arpOn;
  String get arpPattern => _arpPatternName;
  bool get drumTrackOn => _drumTrackOn;
  double get tempoBpm => _tempoBpm;
  bool get tapFlashActive => _tapFlashActive;
  String get selectedCategory => _selectedCategory;
  String get selectedSubCategory => _selectedSubCategory;
  String get patchNumber => _patchNumber;
  String get patchName => _patchName;

  bool get sw1On => _sw1On;
  int get sw1AssignIndex => _sw1AssignIndex;
  String get sw1Assign => Kross2Catalog.sw1Assignments[_sw1AssignIndex.clamp(0, 5)];
  String get sw1Mode => _sw1Mode;
  bool get sw2On => _sw2On;
  int get sw2AssignIndex => _sw2AssignIndex;
  String get sw2Assign => Kross2Catalog.sw2Assignments[_sw2AssignIndex.clamp(0, 5)];
  String get sw2Mode => _sw2Mode;
  int get toneCutoff => _toneCutoff;
  int get toneResonance => _toneResonance;
  int get toneEgInt => _toneEgInt;
  int get toneVelInt => _toneVelInt;
  int get egAdjAttack => _egAdjAttack;
  int get egAdjDecay => _egAdjDecay;
  int get egAdjSustain => _egAdjSustain;
  int get egAdjRelease => _egAdjRelease;
  bool get osc1Play => _osc1Play;
  bool get osc2Play => _osc2Play;
  bool get drumMixPlay => _drumMixPlay;
  bool get stepSeqMixPlay => _stepSeqMixPlay;
  int get osc1Level => _osc1Level;
  int get osc2Level => _osc2Level;
  int get drumTrackLevel => _drumTrackLevel;
  int get stepSeqLevel => _stepSeqLevel;

  int get arpPatternNumber => _arpPatternNumber;
  String get arpPatternName => _arpPatternName;
  String get arpResolution => _arpResolution;
  int get arpOctave => _arpOctave;
  int get arpGate => _arpGate;
  int get arpVelocity => _arpVelocity;
  int get arpSwing => _arpSwing;
  bool get arpSort => _arpSort;
  bool get arpLatch => _arpLatch;
  bool get arpKeySync => _arpKeySync;
  bool get arpKeyboard => _arpKeyboard;
  bool get arpMatrixLocked => _arpMatrixLocked;
  List<List<bool>> get arpMatrix => _arpMatrix;

  bool get useGlobalAudioIn => _useGlobalAudioIn;
  bool get audioInSelectMic => _audioInSelectMic;
  bool get linePlay => _linePlay;
  int get lineLevel => _lineLevel;
  int get linePan => _linePan;
  String get lineBus => _lineBus;
  String get lineFxCtrlBus => _lineFxCtrlBus;
  int get lineSend1 => _lineSend1;
  int get lineSend2 => _lineSend2;
  bool get micPlay => _micPlay;
  int get micGainRef => _micGainRef;
  int get micLevel => _micLevel;
  int get micPan => _micPan;
  String get micBus => _micBus;
  String get micFxCtrlBus => _micFxCtrlBus;
  int get micSend1 => _micSend1;
  int get micSend2 => _micSend2;
  String get realtimeControlGroup => _realtimeControlGroup;
  int get autoCutoff => _autoCutoff;
  int get autoResonance => _autoResonance;
  int get autoEgInt => _autoEgInt;
  int get autoRelease => _autoRelease;
  int get autoAttack => _autoAttack;
  int get autoDecay => _autoDecay;
  int get autoSustain => _autoSustain;
  int get autoPan => _autoPan;

  String get rtVelocityMode => _rtVelocityMode;
  bool get rtOctaveOn => _rtOctaveOn;
  String get rtKnobSelect => _rtKnobSelect;
  int get rtCutoff => _rtCutoff;
  int get rtResonance => _rtResonance;
  int get rtAttack => _rtAttack;
  int get rtEgInt => _rtEgInt;
  int get rtSustain => _rtSustain;
  int get rtRelease => _rtRelease;
  bool get rtMasterFxOn => _rtMasterFxOn;
  bool get ccIfxBypass => _ccIfxBypass;
  bool get ccMfxBypass => _ccMfxBypass;
  int get rtInsertFx => _rtInsertFx;
  int get rtMfx2Reverb => _rtMfx2Reverb;
  int get ccMfx1Send => _ccMfx1Send;
  bool get rtAudioInOn => _rtAudioInOn;
  bool get rtAudioIsMic => _rtAudioIsMic;
  int get rtAudioGain => _rtAudioGain;
  int get rtAudioMfx2Reverb => _rtAudioMfx2Reverb;
  String get rtVocoderPreset => _rtVocoderPreset;
  int get rtFxControl => _rtFxControl;
  int get jsY => _jsY;
  int get ribbonValue => _ribbonValue;
  bool get jsYSpringBack => _jsYSpringBack;
  bool get ribbonSpringBack => _ribbonSpringBack;
  bool get portaSwOn => _portaSwOn;
  String get portaSwMode => _portaSwMode;
  String get lastMidiCcFeedback => _lastMidiCcFeedback;
  bool get ccFeedbackPulse => _ccFeedbackPulse;

  String get oscMode => _oscMode;
  String get scaleType => _scaleType;
  int get osc1KeyBottom => _osc1KeyBottom;
  int get osc1KeyTop => _osc1KeyTop;
  int get osc1DelayMs => _osc1DelayMs;
  String get osc1NoteOnMode => _osc1NoteOnMode;
  int get osc2KeyBottom => _osc2KeyBottom;
  int get osc2KeyTop => _osc2KeyTop;
  int get osc2DelayMs => _osc2DelayMs;
  String get osc2NoteOnMode => _osc2NoteOnMode;
  bool get holdOn => _holdOn;
  int get holdBottom => _holdBottom;
  int get holdTop => _holdTop;
  bool get enableHalfDamper => _enableHalfDamper;
  int get arpZoneBottom => _arpZoneBottom;
  int get arpZoneTop => _arpZoneTop;

  String get voiceMode => _voiceMode;
  String get scaleKey => _scaleKey;
  int get scaleRandom => _scaleRandom;
  bool get polyLegato => _polyLegato;
  bool get singleTrigger => _singleTrigger;
  bool get monoLegato => _monoLegato;
  String get monoMode => _monoMode;
  String get priority => _priority;
  bool get unisonOn => _unisonOn;
  int get unisonVoices => _unisonVoices;
  int get unisonDetune => _unisonDetune;
  int get unisonThickness => _unisonThickness;
  int get basicTranspose => _basicTranspose;
  int get basicTune => _basicTune;
  bool get basicPortamentoEnable => _basicPortamentoEnable;
  bool get basicPortamentoFingered => _basicPortamentoFingered;
  int get basicPortamentoTime => _basicPortamentoTime;
  int get basicJsBendUp => _basicJsBendUp;
  int get basicJsBendDown => _basicJsBendDown;

  int get drumPatternNo => _drumPatternNo;
  String get drumPatternName => _drumPatternName;
  int get drumShift => _drumShift;
  String get drumTriggerMode => _drumTriggerMode;
  bool get drumSync => _drumSync;
  bool get drumLatch => _drumLatch;
  bool get drumProgPlay => _drumProgPlay;
  int get drumProgIndex => _drumProgIndex;
  String get drumProgName => _drumProgName;
  int get drumProgVolume => _drumProgVolume;
  int get drumProgDetune => _drumProgDetune;
  int get drumKeyBottom => _drumKeyBottom;
  int get drumKeyTop => _drumKeyTop;
  int get drumVelBottom => _drumVelBottom;
  int get drumVelTop => _drumVelTop;
  String get drumBusSelect => _drumBusSelect;
  String get drumFxCtrlBus => _drumFxCtrlBus;
  int get drumMfxSend1 => _drumMfxSend1;
  int get drumMfxSend2 => _drumMfxSend2;

  int get commonKeyTrackLow => _commonKeyTrackLow;
  int get commonKeyTrackHigh => _commonKeyTrackHigh;
  int get commonKeyTrackCenterNote => _commonKeyTrackCenterNote;
  bool get stepSeqRun => _stepSeqRun;
  int get stepSeqLength => _stepSeqLength;
  int get stepSeqSwing => _stepSeqSwing;
  String get stepSeqResolution => _stepSeqResolution;
  int get stepSeqAccentLevel => _stepSeqAccentLevel;
  int get stepSeqGateTime => _stepSeqGateTime;
  String get stepSeqBus => _stepSeqBus;
  List<List<bool>> get stepSeqGrid => _stepSeqGrid;
  bool get ifxAllOn => _ifxAllOn;
  bool get mfxAllOn => _mfxAllOn;
  String get progBusSelect => _progBusSelect;
  String get progFxCtrlBus => _progFxCtrlBus;
  bool get progUseDrumKitSetting => _progUseDrumKitSetting;
  /// Aktif saat `Oscillator Mode == Drums` atau Program yang dipilih berasal dari kategori `DRUM/SFX` / `DRUM KITS`.
  bool get isDrumsProgramActive =>
      _oscMode == 'Drums' || _selectedCategory.toUpperCase().contains('DRUM');
  int get osc1SendToMfx1 => _osc1SendToMfx1;
  int get osc1SendToMfx2 => _osc1SendToMfx2;
  int get osc2SendToMfx1 => _osc2SendToMfx1;
  int get osc2SendToMfx2 => _osc2SendToMfx2;
  bool get mfxChainOn => _mfxChainOn;
  int get mfxChainLevel => _mfxChainLevel;

  String ifxCategoryFilter(int index) =>
      (index >= 0 && index < _ifxCategoryFilters.length) ? _ifxCategoryFilters[index] : 'ALL';

  String mfxCategoryFilter(int index) =>
      (index >= 0 && index < _mfxCategoryFilters.length) ? _mfxCategoryFilters[index] : 'ALL';

  bool isIfxSlotDisabledByDoubleSize(int index) =>
      ProgFxRoutingSchema.isIfxSlotDisabledByPreviousDoubleSize(ifxSlots, index);

  bool get isMfx2DisabledByDoubleSize =>
      ProgFxRoutingSchema.isMfx2DisabledByMfx1DoubleSize(mfxSlots);

  int effectiveIfxChainTo(int index) {
    final targets = ProgFxRoutingSchema.chainToTargetsFor(index + 1);
    if (targets.isEmpty) return 0;
    final raw = ifxSlots[index].chainTo;
    return targets.contains(raw) ? raw : targets.first;
  }

  int fxSlotEpoch(String slotName) => _fxSlotEpoch[slotName] ?? 0;

  bool isFxSlotGenericFallback(String slotName) =>
      _fxSlotGenericFallbackMode[slotName] ?? false;

  void setFxSlotGenericFallback(String slotName, int effectTypeId, bool enabled) {
    _fxPendingTxTimers.remove(slotName)?.cancel();
    _fxSlotGenericFallbackMode[slotName] = enabled;
    _fxSlotBoundEffectId[slotName] = effectTypeId;
    _fxSlotEpoch[slotName] = (_fxSlotEpoch[slotName] ?? 0) + 1;
    _fxParamValues[slotName] = Kross2EffectSchemas.defaultValuesForEffectId(
      effectTypeId,
      forceGenericFallback: enabled,
    );
    notifyListeners();
  }

  void _resetSlotEffectBinding(String slotName, int nextEffectId) {
    _fxSwitchingSlots.add(slotName);
    try {
      // Putus binding sementara & batalkan TX tertunda agar parameter efek lama tidak bocor
      _fxPendingTxTimers.remove(slotName)?.cancel();
      _fxSlotEpoch[slotName] = (_fxSlotEpoch[slotName] ?? 0) + 1;
      _fxSlotGenericFallbackMode[slotName] = false;
      _fxSlotBoundEffectId[slotName] = nextEffectId;
      _fxParamValues[slotName] = Kross2EffectSchemas.defaultValuesForEffectId(nextEffectId);
    } finally {
      _fxSwitchingSlots.remove(slotName);
    }
  }

  void _syncFxSlotsBinding(List<Kross2EffectSlot> slots) {
    for (final s in slots) {
      if (_fxSlotBoundEffectId[s.slot] != s.effectTypeId) {
        _resetSlotEffectBinding(s.slot, s.effectTypeId);
      }
    }
  }

  Map<String, dynamic> fxParamsForSlot(String slotName, int effectTypeId) {
    final useFallback = isFxSlotGenericFallback(slotName);
    final boundId = _fxSlotBoundEffectId[slotName];
    final existing = _fxParamValues[slotName];
    if (existing == null || boundId != effectTypeId) {
      final fresh = Kross2EffectSchemas.defaultValuesForEffectId(
        effectTypeId,
        forceGenericFallback: useFallback,
      );
      _fxSlotBoundEffectId[slotName] = effectTypeId;
      _fxParamValues[slotName] = fresh;
      return fresh;
    }
    final schema = Kross2EffectSchemas.schemaForEffectId(
      effectTypeId,
      forceGenericFallback: useFallback,
    );
    if (schema.any((p) => !existing.containsKey(p['key']))) {
      final defaults = Kross2EffectSchemas.defaultValuesForEffectId(
        effectTypeId,
        forceGenericFallback: useFallback,
      );
      for (final entry in existing.entries) {
        if (defaults.containsKey(entry.key)) {
          defaults[entry.key] = entry.value;
        }
      }
      _fxParamValues[slotName] = defaults;
    }
    return _fxParamValues[slotName]!;
  }

  bool get autoSustainOn => _autoSustainOn;
  bool get smartSustainOn => _smartSustainOn;
  int get smartSustainGapMs => _smartSustainGapMs;
  int get autoSustainTimeoutSec => _autoSustainTimeoutSec;
  int get autoSustainRemainingSec => _autoSustainRemainingSec;
  int get sustainRetriggerCount => _sustainRetriggerCount;
  List<bool> get sustainChannels => _sustainChannels;
  int get smartPulseCount => _smartPulseCount;

  bool get gyroEnabled => _gyroEnabled;
  bool get gyroSimulationMode => _gyroSimulationMode;
  double get gyroPitch => _gyroPitch;
  double get gyroRoll => _gyroRoll;
  double get gyroYaw => _gyroYaw;
  double get gyroDeadzone => _gyroDeadzone;
  String get gyroXTarget => _gyroXTarget;
  String get gyroYTarget => _gyroYTarget;

  // --- Navigation & Top Control Bar ---
  void setActivePage(EditorPageId page) {
    _activePage = page;
    if (_mode == 'PROG' || _mode == 'COMBI' || _mode == 'SEQ') {
      scheduleAutoSyncCurrentDump(targetMode: _mode, delayMs: 35);
    }
    notifyListeners();
  }

  void setActiveSubTab(int index, {EditorPageId? page}) {
    final targetPage = page ?? _activePage;
    final maxIdx = targetPage.subTabs.length - 1;
    _subTabIndices[targetPage] = index.clamp(0, maxIdx);
    notifyListeners();
  }

  void setMode(String newMode) {
    _mode = newMode;
    final modeId = switch (newMode) {
      'COMBI' => Kross2Protocol.modeCombi,
      'SEQ' => Kross2Protocol.modeSequencer,
      'GLOBAL' => Kross2Protocol.modeGlobal,
      _ => Kross2Protocol.modeProgram,
    };
    midi.switchMode(modeId);
    if (newMode == 'PROG' || newMode == 'COMBI' || newMode == 'SEQ') {
      scheduleAutoSyncCurrentDump(targetMode: newMode, delayMs: 45);
    }
    notifyListeners();
  }

  /// Jadwalkan Current Dump Request (`0x74 [type]`) dengan jeda stabilisasi 35–50ms
  /// setelah perubahan preset (Program Change, Favorite Select, atau ganti Mode),
  /// sekaligus men-debounce putaran dial cepat di Korg KROSS 2.
  void scheduleAutoSyncCurrentDump({String? targetMode, int delayMs = 45}) {
    _autoSyncTimer?.cancel();
    final effectiveMode = targetMode ?? _mode;
    final waitMs = delayMs.clamp(35, 50);
    _autoSyncTimer = Timer(Duration(milliseconds: waitMs), () {
      switch (effectiveMode) {
        case 'COMBI':
          midi.requestCurrentCombiDump();
          break;
        case 'SEQ':
          midi.requestCurrentSeqDump();
          break;
        case 'FAVORITES':
          // Slot Favorite dapat memuat Program ataupun Combination
          midi.requestCurrentProgramDump();
          midi.requestCurrentCombiDump();
          break;
        default:
          midi.requestCurrentProgramDump();
          break;
      }
    });
  }

  void toggleArp() {
    _arpOn = !_arpOn;
    final gch = midi.globalChannel;
    if (_mode == 'FAVORITES') {
      midi.sendSysEx(Kross2Protocol.favoriteArpSwitchSysEx(gch, _arpOn));
    } else {
      midi.sendRaw(Kross2Protocol.arpSwitchSysEx(gch, _arpOn));
    }
    notifyListeners();
  }

  void toggleDrumTrack() {
    _drumTrackOn = !_drumTrackOn;
    final gch = midi.globalChannel;
    midi.sendRaw(Kross2Protocol.drumTrackSwitchSysEx(gch, _drumTrackOn));
    if (_mode == 'FAVORITES') {
      midi.sendSysEx(Kross2Protocol.favoriteDrumSwitchSysEx(gch, _drumTrackOn));
    }
    notifyListeners();
  }

  void setFavoriteArp(bool on) {
    _arpOn = on;
    midi.sendSysEx(Kross2Protocol.favoriteArpSwitchSysEx(midi.globalChannel, on));
    notifyListeners();
  }

  void setFavoriteDrum(bool on) {
    _drumTrackOn = on;
    final gch = midi.globalChannel;
    midi.sendSysEx(Kross2Protocol.drumTrackSwitchSysEx(gch, on));
    midi.sendSysEx(Kross2Protocol.favoriteDrumSwitchSysEx(gch, on));
    notifyListeners();
  }

  /// Sinkronisasi satu bank Favorites (`A–H`, index `0..7`) dari Korg Kross 2 secara on-demand.
  Future<void> syncFavoritesBankOnDemand(VoiceDatabaseRepository db, int bankIdx) async {
    _attachedVoiceDb = db;
    final safeBank = bankIdx.clamp(0, 7);
    if (!midi.isConnected) return;
    await _requestBankWithRetry(
      expectedObjType: 0x08,
      sendRequest: () => midi.requestFavoritesBankDump(bankIndex: safeBank),
    );
    db.saveHardwareCacheCheckpoint();
    notifyListeners();
  }

  void copyOsc1ToOsc2() => copyOscillator(fromOsc1ToOsc2: true);

  void _copyOscFields(OscState src, OscState dst) {
    dst.octave = src.octave;
    dst.transpose = src.transpose;
    dst.tune = src.tune;
    dst.freqOfsHz = src.freqOfsHz;
    dst.pitchSlope = src.pitchSlope;
    dst.ribbonCc16 = src.ribbonCc16;
    dst.bendUp = src.bendUp;
    dst.bendDown = src.bendDown;
    dst.pitchAms = src.pitchAms;
    dst.pitchAmsInt = src.pitchAmsInt;
    dst.pitchEgInt = src.pitchEgInt;
    dst.pitchEgAms = src.pitchEgAms;
    dst.lfo1Int = src.lfo1Int;
    dst.lfo1MwInt = src.lfo1MwInt;
    dst.lfo1Ams = src.lfo1Ams;
    dst.lfo1AmsInt = src.lfo1AmsInt;
    dst.lfo2Int = src.lfo2Int;
    dst.lfo2MwInt = src.lfo2MwInt;
    dst.lfo2Ams = src.lfo2Ams;
    dst.lfo2AmsInt = src.lfo2AmsInt;
    dst.portamentoOn = src.portamentoOn;
    dst.portamentoFingered = src.portamentoFingered;
    dst.portamentoMode = src.portamentoMode;
    dst.portamentoTime = src.portamentoTime;
    for (int i = 0; i < src.zones.length && i < dst.zones.length; i++) {
      final sz = src.zones[i];
      final dz = dst.zones[i];
      dz.enabled = sz.enabled;
      dz.bank = sz.bank;
      dz.msNumber = sz.msNumber;
      dz.name = sz.name;
      dz.level = sz.level;
      dz.reverse = sz.reverse;
      dz.bottomVel = sz.bottomVel;
      dz.crossfade = sz.crossfade;
      dz.curve = sz.curve;
      dz.zoneBottom = sz.zoneBottom;
      dz.zoneTop = sz.zoneTop;
    }
  }

  void _sendOscAllSysEx(OscState osc) {
    final gch = midi.globalChannel;
    final n = osc.oscNumber;
    midi.sendSysEx(Kross2Protocol.oscOctaveSysEx(gch, oscNumber: n, octave: osc.octave));
    midi.sendSysEx(Kross2Protocol.oscTransposeSysEx(gch, oscNumber: n, transpose: osc.transpose));
    for (int i = 0; i < osc.zones.length; i++) {
      final z = osc.zones[i];
      final bankId = Kross2Protocol.multisampleBankIdForName(z.bank);
      midi.sendSysEx(Kross2Protocol.oscMsEnableSysEx(gch, oscNumber: n, msIndex: i, enabled: z.enabled));
      midi.sendSysEx(Kross2Protocol.oscMsBankSysEx(gch, oscNumber: n, msIndex: i, bankIndex: bankId));
      for (final pkt in Kross2Protocol.oscMsNumberPairSysEx(
        gch,
        oscNumber: n,
        msIndex: i,
        bankIndex: bankId,
        msNumber: z.msNumber,
      )) {
        midi.sendSysEx(pkt);
      }
      midi.sendSysEx(Kross2Protocol.oscMsLevelSysEx(gch, oscNumber: n, msIndex: i, level: z.level));
      midi.sendSysEx(Kross2Protocol.oscMsReverseSysEx(gch, oscNumber: n, msIndex: i, reverse: z.reverse));
    }
  }

  void copyOscillator({bool fromOsc1ToOsc2 = true}) {
    final src = fromOsc1ToOsc2 ? osc1 : osc2;
    final dst = fromOsc1ToOsc2 ? osc2 : osc1;
    _copyOscFields(src, dst);
    _sendOscAllSysEx(dst);
    notifyListeners();
  }

  void swapOsc1AndOsc2() {
    final snapshot = OscState(
      oscNumber: 1,
      zones: osc1.zones
          .map((z) => MultisampleZone(
                msNumber: z.msNumber,
                bank: z.bank,
                name: z.name,
                bottomVel: z.bottomVel,
                zoneBottom: z.zoneBottom,
                zoneTop: z.zoneTop,
                crossfade: z.crossfade,
                curve: z.curve,
                level: z.level,
                reverse: z.reverse,
                enabled: z.enabled,
              ))
          .toList(),
    );
    _copyOscFields(osc1, snapshot);
    _copyOscFields(osc2, osc1);
    _copyOscFields(snapshot, osc2);
    _sendOscAllSysEx(osc1);
    _sendOscAllSysEx(osc2);
    notifyListeners();
  }

  /// Write Program ke Preset atau slot User (`CC#000` + `CC#032` + `PC` + `0x74 0x00` Dump Request).
  void writeProgramToSlot({
    required int msb,
    required int lsb,
    required int pc,
    required String bankCode,
    required String name,
    required String category,
    VoiceDatabaseRepository? db,
  }) {
    final gch = midi.globalChannel;
    final ch = _activeTxChannel;
    midi.sendSysEx(Kross2Protocol.writeProgramPrefixSysEx(gch));
    midi.sendBankAndProgram(msb: msb, lsb: lsb, program: pc, channelZeroBased: ch);
    midi.sendSysEx(Kross2Protocol.currentDumpRequest(gch, 0x00));
    _patchNumber = bankCode;
    _patchName = name;
    _selectedCategory = category;
    if (lsb >= 6 && lsb <= 13 && db != null) {
      db.applyUserProgramNames([name], userBankIndex: lsb - 6, startIndex: pc);
      db.saveHardwareCacheCheckpoint();
    }
    notifyListeners();
  }

  /// Copy Arpeggiator dari mode/kategori/voice sumber ke target (`ARP A` / `ARP B`).
  void copyArpeggiatorFrom({
    required String fromMode,
    required String category,
    required String voiceName,
    required int? patternNumber,
    required String arpUnit,
    required String toTarget,
  }) {
    final pNum = (patternNumber ?? _arpPatternNumber).clamp(-5, 1279);
    _arpPatternNumber = pNum;
    _arpPatternName = '${_arpPatternDisplayName(pNum)} ($arpUnit)';
    _fillArpMatrixSeed(pNum);
    midi.sendSysEx(Kross2Protocol.arpPatternSysEx(midi.globalChannel, pNum));
    notifyListeners();
  }

  Uint8List exportKrs2AllBytes(VoiceDatabaseRepository db) {
    final payload = {
      'format': 'KRS2all',
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
      'mode': _mode,
      'patch_number': _patchNumber,
      'patch_name': _patchName,
      'category': _selectedCategory,
      'tempo_bpm': _tempoBpm,
      'arp_on': _arpOn,
      'arp_pattern': _arpPatternNumber,
      'drum_track_on': _drumTrackOn,
      'osc_mode': _oscMode,
      'virtual_favorites': _virtualFavorites.map((k, v) => MapEntry(k, v.toJson())),
      'user_programs': db.userPrograms.map((u) => {'code': u.bankCode, 'name': u.name}).toList(),
    };
    return Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(payload)));
  }

  bool importKrs2AllBytes(Uint8List bytes, VoiceDatabaseRepository db) {
    try {
      final map = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      if (map['format'] != 'KRS2all') return false;
      if (map['patch_number'] is String) _patchNumber = map['patch_number'] as String;
      if (map['patch_name'] is String) _patchName = map['patch_name'] as String;
      if (map['category'] is String) _selectedCategory = map['category'] as String;
      if (map['tempo_bpm'] is num) setTempoBpm((map['tempo_bpm'] as num).toDouble());
      if (map['arp_pattern'] is int) {
        _arpPatternNumber = (map['arp_pattern'] as int).clamp(-5, 1279);
        _arpPatternName = _arpPatternDisplayName(_arpPatternNumber);
      }
      final uList = map['user_programs'] as List<dynamic>? ?? const [];
      if (uList.isNotEmpty) {
        final names = uList.map((e) => (e as Map<String, dynamic>)['name'] as String? ?? '').toList();
        for (int b = 0; b < 8; b++) {
          final start = b * 64;
          if (start >= names.length) break;
          final end = (start + 64).clamp(0, names.length);
          db.applyUserProgramNames(names.sublist(start, end), userBankIndex: b);
        }
        db.saveHardwareCacheCheckpoint();
      }
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Uint8List exportPcgBytes(VoiceDatabaseRepository db) {
    final jsonBytes = exportKrs2AllBytes(db);
    // KORG PCG container header ("KORG" + "KRS2" + 4-byte length + payload)
    final len = jsonBytes.length;
    final header = Uint8List.fromList([
      0x4B, 0x4F, 0x52, 0x47, // KORG
      0x4B, 0x52, 0x53, 0x32, // KRS2
      (len >> 24) & 0xFF,
      (len >> 16) & 0xFF,
      (len >> 8) & 0xFF,
      len & 0xFF,
    ]);
    return Uint8List.fromList([...header, ...jsonBytes]);
  }

  bool importPcgBytes(Uint8List bytes, VoiceDatabaseRepository db) {
    if (bytes.length > 12 &&
        bytes[0] == 0x4B &&
        bytes[1] == 0x4F &&
        bytes[2] == 0x52 &&
        bytes[3] == 0x47) {
      final jsonSlice = bytes.sublist(12);
      if (importKrs2AllBytes(jsonSlice, db)) return true;
    }
    // Fallback: ekstrak nama ASCII patch dari file .PCG KORG asli
    final text = String.fromCharCodes(bytes.map((b) => (b >= 32 && b <= 126) ? b : 32));
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    _patchName = trimmed.substring(0, trimmed.length.clamp(0, 24)).trim();
    notifyListeners();
    return true;
  }

  Future<String> runDataSyncUtility(String cmd, VoiceDatabaseRepository db) async {
    _attachedVoiceDb = db;
    _isHardwareSyncing = true;
    _hardwareSyncProgress = 0.15;
    notifyListeners();
    try {
      final gch = midi.globalChannel;
      switch (cmd) {
        case 'rx_all':
          _hardwareSyncStatus = 'Receive All: Meminta Prog, Combi, Global & Favorites...';
          notifyListeners();
          midi.requestCurrentProgramDump();
          midi.requestCurrentCombiDump();
          midi.requestGlobalDump();
          for (int b = 0; b < 8; b++) {
            midi.requestFavoritesBankDump(bankIndex: b);
            _hardwareSyncProgress = 0.2 + (0.75 * ((b + 1) / 8.0));
            notifyListeners();
          }
          _hardwareSyncProgress = 1.0;
          _hardwareSyncStatus = 'Receive All selesai dikirim ke KROSS 2';
          return _hardwareSyncStatus;
        case 'tx_all':
          _hardwareSyncStatus = 'Transmit All: Mengirim state Program, OSC & Global...';
          notifyListeners();
          transmitCurrentPatchState();
          _sendOscAllSysEx(osc1);
          _sendOscAllSysEx(osc2);
          _hardwareSyncProgress = 1.0;
          _hardwareSyncStatus = 'Transmit All selesai dikirim ke KROSS 2';
          return _hardwareSyncStatus;
        case 'rx_all_prog':
          _hardwareSyncStatus = 'Receive All Prog: Meminta Bank User 0–7...';
          notifyListeners();
          for (int b = 0; b < 8; b++) {
            midi.sendSysEx(Kross2Protocol.userProgramBankDumpRequest(gch, userBankIndex: b));
            _hardwareSyncProgress = 0.2 + (0.75 * ((b + 1) / 8.0));
            notifyListeners();
          }
          _hardwareSyncProgress = 1.0;
          _hardwareSyncStatus = 'Receive All Prog (User 0–7) selesai dikirim';
          return _hardwareSyncStatus;
        case 'tx_all_prog':
          _hardwareSyncStatus = 'Transmit All Prog: Mengirim parameter Program & OSC...';
          notifyListeners();
          transmitCurrentPatchState();
          _sendOscAllSysEx(osc1);
          _sendOscAllSysEx(osc2);
          _hardwareSyncProgress = 1.0;
          _hardwareSyncStatus = 'Transmit All Prog selesai dikirim';
          return _hardwareSyncStatus;
        case 'rx_cur_bank':
          final curBankIdx = _patchNumber.startsWith('U')
              ? ((int.tryParse(_patchNumber.substring(1)) ?? 0) ~/ 64).clamp(0, 7)
              : 0;
          _hardwareSyncStatus = 'Receive Current Prog Bank (User $curBankIdx)...';
          midi.sendSysEx(Kross2Protocol.userProgramBankDumpRequest(gch, userBankIndex: curBankIdx));
          _hardwareSyncProgress = 1.0;
          return _hardwareSyncStatus;
        case 'tx_cur_bank':
          _hardwareSyncStatus = 'Transmit Current Prog Bank...';
          transmitCurrentPatchState();
          _hardwareSyncProgress = 1.0;
          return _hardwareSyncStatus;
        case 'rx_cur_prog':
          _hardwareSyncStatus = 'Receive Current Prog (0x74 0x00)...';
          midi.sendSysEx(Kross2Protocol.currentDumpRequest(gch, 0x00));
          _hardwareSyncProgress = 1.0;
          return _hardwareSyncStatus;
        case 'tx_cur_prog':
        default:
          _hardwareSyncStatus = 'Transmit Current Prog (${_patchNumber})...';
          transmitCurrentPatchState();
          _sendOscAllSysEx(osc1);
          if (_oscMode == 'Double') _sendOscAllSysEx(osc2);
          _hardwareSyncProgress = 1.0;
          return _hardwareSyncStatus;
      }
    } finally {
      _isHardwareSyncing = false;
      notifyListeners();
    }
  }

  void transmitCurrentPatchState() {
    final gch = midi.globalChannel;
    midi.sendRaw(Kross2Protocol.tempoChangeSysEx(gch, _tempoBpm));
    midi.sendRaw(Kross2Protocol.arpSwitchSysEx(gch, _arpOn));
    midi.sendRaw(Kross2Protocol.drumTrackSwitchSysEx(gch, _drumTrackOn));
    midi.sendRaw(Kross2Protocol.sw1SysEx(gch, _sw1On));
    midi.sendRaw(Kross2Protocol.sw2SysEx(gch, _sw2On));
    notifyListeners();
  }

  void setTempoBpm(double bpm) {
    _tempoBpm = double.parse(bpm.clamp(40.0, 300.0).toStringAsFixed(2));
    midi.sendRaw(
      _mode == 'COMBI'
          ? Kross2Protocol.combiTempoChangeSysEx(midi.globalChannel, _tempoBpm)
          : Kross2Protocol.tempoChangeSysEx(midi.globalChannel, _tempoBpm),
    );
    notifyListeners();
  }

  void _triggerTapFlash() {
    _tapFlashActive = true;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 160), () {
      _tapFlashActive = false;
      notifyListeners();
    });
  }

  void tapTempo() {
    // Kirim Tap Tempo SysEx 0x41 grup 02 00 01 00 index 14 (value 05) ke Korg KROSS 2
    midi.sendRaw(Kross2Protocol.tapTempoSysEx(midi.globalChannel));
    _triggerTapFlash();

    final now = DateTime.now();
    if (_tapTimes.isNotEmpty && now.difference(_tapTimes.last).inMilliseconds > 2200) {
      _tapTimes.clear();
    }
    _tapTimes.add(now);
    if (_tapTimes.length > 5) _tapTimes.removeAt(0);
    if (_tapTimes.length >= 2) {
      int sum = 0;
      for (int i = 1; i < _tapTimes.length; i++) {
        sum += _tapTimes[i].difference(_tapTimes[i - 1]).inMilliseconds;
      }
      final avg = sum / (_tapTimes.length - 1);
      if (avg > 0) setTempoBpm(60000.0 / avg);
    }
  }

  void selectPatchDisplay({
    required String category,
    required String subCategory,
    required String bankCode,
    required String name,
    required String mode,
    required int msb,
    required int lsb,
    required int pc,
    int? targetChannelZeroBased,
  }) {
    final txCh = targetChannelZeroBased ?? _activeTxChannel;
    _selectedCategory = category;
    _selectedSubCategory = subCategory;
    if (category.toUpperCase() == 'USER' && lsb >= 6 && lsb <= 13) {
      _activeUserBankLabel = 'User ${lsb - 6}';
    }
    _patchNumber = bankCode;
    _patchName = name;
    _mode = mode;
    final isDrumCat = category.toUpperCase().contains('DRUM') || mode == 'DRUM';
    if (isDrumCat) {
      _oscMode = 'Drums';
    } else if (_oscMode == 'Drums') {
      _oscMode = 'Double';
      _progUseDrumKitSetting = false;
    }
    if (mode != 'FAVORITES') {
      _activeFavoriteIndex = null;
    }
    // Pengaman Anti-Panic: lepas Auto Sustain otomatis saat ganti patch
    if (_autoSustainOn) {
      setAutoSustain(false);
    }
    channelSlots[txCh].category = category;
    channelSlots[txCh].voiceName = name;
    midi.switchMode(
      mode == 'COMBI'
          ? Kross2Protocol.modeCombi
          : (mode == 'SEQ' ? Kross2Protocol.modeSequencer : Kross2Protocol.modeProgram),
    );
    midi.sendBankAndProgram(msb: msb, lsb: lsb, program: pc, channelZeroBased: txCh);
    scheduleAutoSyncCurrentDump(targetMode: mode, delayMs: 45);
    notifyListeners();
  }

  /// Pilih slot Favorites Hardware (Bank A–H, index = bankIdx * 16 + slotIdx, 0x00..0x7F).
  void selectHardwareFavorite({
    required int bankIdx,
    required int slotIdx,
    String? displayName,
    String? bankCode,
    String? category,
  }) {
    final index = ((bankIdx * 16) + slotIdx).clamp(0, 127);
    _activeFavoriteIndex = index;
    _activeVirtualFavoriteCode = null;
    if (_mode != 'FAVORITES') {
      _mode = 'FAVORITES';
      midi.switchMode(Kross2Protocol.modeFavorites);
    }
    midi.sendSysEx(Kross2Protocol.favoriteSelectSysEx(midi.globalChannel, index));
    if (displayName != null) _patchName = displayName;
    if (bankCode != null) _patchNumber = bankCode;
    if (category != null) _selectedCategory = category;
    scheduleAutoSyncCurrentDump(targetMode: 'FAVORITES', delayMs: 45);
    notifyListeners();
  }

  /// Assign slot Favorites Virtual (Bank I–P) ke Program/Combi lokal.
  void assignVirtualFavorite(VirtualFavoriteSlot slot) {
    _virtualFavorites[slot.slotCode] = slot;
    _saveVirtualFavoritesToDisk();
    notifyListeners();
  }

  /// Panggil slot Favorites Virtual (Bank I–P) dengan mengirim Mode + Bank MSB/LSB + PC.
  void selectVirtualFavorite(String slotCode) {
    final slot = _virtualFavorites[slotCode];
    if (slot == null) return;
    _activeFavoriteIndex = null;
    _activeVirtualFavoriteCode = slotCode;
    selectPatchDisplay(
      category: slot.category,
      subCategory: 'Virtual Fav $slotCode',
      bankCode: slot.bankCode,
      name: slot.name,
      mode: slot.mode,
      msb: slot.msb,
      lsb: slot.lsb,
      pc: slot.pc,
    );
  }

  void setActiveTxChannel(int chZeroBased) {
    _activeTxChannel = chZeroBased.clamp(0, 15);
    midi.setGlobalChannel(_activeTxChannel);
    _pulseChannelActivity(_activeTxChannel);
    notifyListeners();
  }

  void toggleChannelMute(int chIndex) {
    channelSlots[chIndex].muted = !channelSlots[chIndex].muted;
    midi.sendControlChange(chIndex, Kross2Protocol.ccVolume, channelSlots[chIndex].muted ? 0 : 100);
    notifyListeners();
  }

  void toggleChannelSolo(int chIndex) {
    channelSlots[chIndex].solo = !channelSlots[chIndex].solo;
    final anySolo = channelSlots.any((c) => c.solo);
    for (int i = 0; i < 16; i++) {
      final audible = anySolo ? (channelSlots[i].solo && !channelSlots[i].muted) : !channelSlots[i].muted;
      midi.sendControlChange(i, Kross2Protocol.ccVolume, audible ? 100 : 0);
    }
    notifyListeners();
  }

  // --- Page A Updates (Menggunakan Exact Sniffed Hardware SysEx + CC) ---
  void updateSw({
    bool? sw1On,
    int? sw1AssignIndex,
    String? sw1Assign,
    String? sw1Mode,
    bool? sw2On,
    int? sw2AssignIndex,
    String? sw2Assign,
    String? sw2Mode,
  }) {
    final ch = _activeTxChannel;
    final gch = midi.globalChannel;
    final isCombi = _mode == 'COMBI';

    // 1. SW1 Assign (0..5 -> Prog 02 00 01 00 06 / Combi 00 00 01 00 06)
    if (sw1AssignIndex != null) {
      _sw1AssignIndex = sw1AssignIndex.clamp(0, 5);
      midi.sendSysEx(isCombi
          ? Kross2Protocol.combiSw1AssignSysEx(gch, _sw1AssignIndex)
          : Kross2Protocol.sw1AssignSysEx(gch, _sw1AssignIndex));
    } else if (sw1Assign != null) {
      final idx = Kross2Catalog.sw1Assignments.indexOf(sw1Assign);
      if (idx >= 0) {
        _sw1AssignIndex = idx;
        midi.sendSysEx(isCombi
            ? Kross2Protocol.combiSw1AssignSysEx(gch, _sw1AssignIndex)
            : Kross2Protocol.sw1AssignSysEx(gch, _sw1AssignIndex));
      }
    }

    // 2. SW1 On/Off (Prog 02 00 01 00 08 / Combi 00 00 01 00 08)
    if (sw1On != null) {
      _sw1On = sw1On;
      midi.sendSysEx(isCombi
          ? Kross2Protocol.combiSw1SysEx(gch, _sw1On)
          : Kross2Protocol.sw1SysEx(gch, _sw1On));
      final ccVal = _sw1On ? 127 : 0;
      if (_sw1AssignIndex == 2) {
        midi.sendControlChange(ch, Kross2Protocol.ccPortamentoSw, ccVal, bypassThrottle: true);
      } else if (_sw1AssignIndex == 1) {
        midi.sendControlChange(ch, Kross2Protocol.ccSw1, ccVal, bypassThrottle: true);
      }
    }

    // 3. SW1 Mode (0 = Toggle, 1 = Momentary -> Prog 02 / Combi 00, idx 0A)
    if (sw1Mode != null) {
      _sw1Mode = sw1Mode;
      if (_sw1Mode == 'Momentary' && _sw1On) {
        _sw1On = false;
        midi.sendSysEx(isCombi
            ? Kross2Protocol.combiSw1SysEx(gch, false)
            : Kross2Protocol.sw1SysEx(gch, false));
      }
      midi.sendSysEx(isCombi
          ? Kross2Protocol.combiSw1ModeSysEx(gch, isMomentary: _sw1Mode == 'Momentary')
          : Kross2Protocol.sw1ModeSysEx(gch, isMomentary: _sw1Mode == 'Momentary'));
    }

    // 4. SW2 Assign (0..5 -> Prog 02 / Combi 00, idx 07)
    if (sw2AssignIndex != null) {
      _sw2AssignIndex = sw2AssignIndex.clamp(0, 5);
      midi.sendSysEx(isCombi
          ? Kross2Protocol.combiSw2AssignSysEx(gch, _sw2AssignIndex)
          : Kross2Protocol.sw2AssignSysEx(gch, _sw2AssignIndex));
    } else if (sw2Assign != null) {
      final idx = Kross2Catalog.sw2Assignments.indexOf(sw2Assign);
      if (idx >= 0) {
        _sw2AssignIndex = idx;
        midi.sendSysEx(isCombi
            ? Kross2Protocol.combiSw2AssignSysEx(gch, _sw2AssignIndex)
            : Kross2Protocol.sw2AssignSysEx(gch, _sw2AssignIndex));
      }
    }

    // 5. SW2 On/Off (Prog 02 / Combi 00, idx 09)
    if (sw2On != null) {
      _sw2On = sw2On;
      midi.sendSysEx(isCombi
          ? Kross2Protocol.combiSw2SysEx(gch, _sw2On)
          : Kross2Protocol.sw2SysEx(gch, _sw2On));
      final ccVal = _sw2On ? 127 : 0;
      if (_sw2AssignIndex == 2) {
        midi.sendControlChange(ch, Kross2Protocol.ccPortamentoSw, ccVal, bypassThrottle: true);
      } else {
        midi.sendControlChange(ch, Kross2Protocol.ccSw2, ccVal, bypassThrottle: true);
      }
    }

    // 6. SW2 Mode (0 = Toggle, 1 = Momentary -> Prog 02 / Combi 00, idx 0B)
    if (sw2Mode != null) {
      _sw2Mode = sw2Mode;
      if (_sw2Mode == 'Momentary' && _sw2On) {
        _sw2On = false;
        midi.sendSysEx(isCombi
            ? Kross2Protocol.combiSw2SysEx(gch, false)
            : Kross2Protocol.sw2SysEx(gch, false));
        midi.sendControlChange(ch, Kross2Protocol.ccSw2, 0, bypassThrottle: true);
      }
      midi.sendSysEx(isCombi
          ? Kross2Protocol.combiSw2ModeSysEx(gch, isMomentary: _sw2Mode == 'Momentary')
          : Kross2Protocol.sw2ModeSysEx(gch, isMomentary: _sw2Mode == 'Momentary'));
    }

    notifyListeners();
  }

  void updateTone({int? cutoff, int? resonance, int? egInt, int? velInt}) {
    recordHistory('a1_tone');
    final gch = midi.globalChannel;
    if (cutoff != null) {
      _toneCutoff = cutoff.clamp(-64, 64);
      filter1.filterA.frequency = ((_toneCutoff + 64) * 99 / 127).round();
      midi.sendSysExRealtime(0x1502, Kross2Protocol.toneAdjustCutoffSysEx(gch, _toneCutoff));
    }
    if (resonance != null) {
      _toneResonance = resonance.clamp(-64, 64);
      filter1.filterA.resonance = ((_toneResonance + 64) * 99 / 127).round();
      midi.sendSysExRealtime(0x1503, Kross2Protocol.toneAdjustResonanceSysEx(gch, _toneResonance));
    }
    if (egInt != null) {
      _toneEgInt = egInt.clamp(-64, 64);
      midi.sendSysExRealtime(0x1504, Kross2Protocol.toneAdjustEgIntSysEx(gch, _toneEgInt));
    }
    if (velInt != null) {
      _toneVelInt = velInt.clamp(-64, 64);
      midi.sendSysExRealtime(0x1505, Kross2Protocol.toneAdjustVelIntSysEx(gch, _toneVelInt));
    }
    notifyListeners();
  }

  void updateEgAdjust({int? attack, int? decay, int? sustain, int? release}) {
    recordHistory('a1_eg');
    final gch = midi.globalChannel;
    if (attack != null) {
      _egAdjAttack = attack.clamp(-64, 64);
      midi.sendSysExRealtime(0x1506, Kross2Protocol.egAdjustAttackSysEx(gch, _egAdjAttack));
    }
    if (decay != null) {
      _egAdjDecay = decay.clamp(-64, 64);
      midi.sendSysExRealtime(0x1507, Kross2Protocol.egAdjustDecaySysEx(gch, _egAdjDecay));
    }
    if (sustain != null) {
      _egAdjSustain = sustain.clamp(-64, 64);
      midi.sendSysExRealtime(0x1508, Kross2Protocol.egAdjustSustainSysEx(gch, _egAdjSustain));
    }
    if (release != null) {
      _egAdjRelease = release.clamp(-64, 64);
      midi.sendSysExRealtime(0x1509, Kross2Protocol.egAdjustReleaseSysEx(gch, _egAdjRelease));
    }
    notifyListeners();
  }

  void updateMainMixer({
    bool? osc1Play, bool? osc2Play, bool? drumPlay, bool? stepSeqPlay,
    int? osc1Level, int? osc2Level, int? drumLevel, int? stepSeqLevel,
  }) {
    recordHistory('a1_mixer');
    final gch = midi.globalChannel;
    if (osc1Play != null) {
      _osc1Play = osc1Play;
      midi.sendSysEx(Kross2Protocol.mixerOsc1MuteSysEx(gch, play: _osc1Play));
    }
    if (osc2Play != null) {
      _osc2Play = osc2Play;
      midi.sendSysEx(Kross2Protocol.mixerOsc2MuteSysEx(gch, play: _osc2Play));
    }
    if (drumPlay != null) {
      _drumMixPlay = drumPlay;
      midi.sendSysEx(Kross2Protocol.mixerDrumTrackMuteSysEx(gch, play: _drumMixPlay));
    }
    if (stepSeqPlay != null) {
      _stepSeqMixPlay = stepSeqPlay;
      midi.sendSysEx(Kross2Protocol.mixerStepSeqMuteSysEx(gch, play: _stepSeqMixPlay));
    }
    if (osc1Level != null) {
      _osc1Level = osc1Level.clamp(0, 127);
      amp1.level = _osc1Level;
      midi.sendSysExRealtime(0x010C, Kross2Protocol.mixerOsc1VolumeSysEx(gch, _osc1Level));
    }
    if (osc2Level != null) {
      _osc2Level = osc2Level.clamp(0, 127);
      amp2.level = _osc2Level;
      midi.sendSysExRealtime(0x010D, Kross2Protocol.mixerOsc2VolumeSysEx(gch, _osc2Level));
    }
    if (drumLevel != null) {
      _drumTrackLevel = drumLevel.clamp(0, 127);
      _drumProgVolume = _drumTrackLevel;
      midi.sendSysExRealtime(0x0801, Kross2Protocol.mixerDrumTrackVolumeSysEx(gch, _drumTrackLevel));
    }
    if (stepSeqLevel != null) {
      _stepSeqLevel = stepSeqLevel.clamp(0, 127);
      midi.sendSysExRealtime(0x0901, Kross2Protocol.mixerStepSeqVolumeSysEx(gch, _stepSeqLevel));
    }
    notifyListeners();
  }

  void updateArp({
    int? patternNumber, String? patternName, String? resolution, int? octave,
    int? gate, int? velocity, int? swing,
    bool? sort, bool? latch, bool? keySync, bool? keyboard, bool? locked,
  }) {
    final gch = midi.globalChannel;
    if (patternNumber != null) {
      _arpPatternNumber = patternNumber.clamp(-5, 1279);
      _fillArpMatrixSeed(_arpPatternNumber);
      // 02 00 07 00 00 ... [MSB][LSB] (0 = UP .. 4 = RANDOM, 5.. = 0000..1279)
      midi.sendSysEx(Kross2Protocol.arpPatternSysEx(gch, _arpPatternNumber));
    }
    if (patternName != null) _arpPatternName = patternName;
    if (resolution != null) {
      final resIdx = Kross2Protocol.arpResolutionOrder.indexOf(resolution);
      if (resIdx >= 0) {
        _arpResolution = resolution;
        midi.sendSysEx(Kross2Protocol.arpResolutionSysEx(gch, resIdx));
      }
    }
    if (octave != null) {
      _arpOctave = octave.clamp(1, 4);
      midi.sendSysEx(Kross2Protocol.arpOctaveSysEx(gch, _arpOctave));
    }
    if (gate != null || velocity != null || swing != null) recordHistory('a1_arp');
    if (gate != null) {
      _arpGate = gate.clamp(-64, 63);
      midi.sendSysExRealtime(0x0602, Kross2Protocol.arpGateSysEx(gch, _arpGate));
    }
    if (velocity != null) {
      _arpVelocity = velocity.clamp(-64, 63);
      midi.sendSysExRealtime(0x0603, Kross2Protocol.arpVelocitySysEx(gch, _arpVelocity));
    }
    if (swing != null) {
      _arpSwing = swing.clamp(-64, 63);
      midi.sendSysExRealtime(0x0604, Kross2Protocol.arpSwingSysEx(gch, _arpSwing));
    }
    if (sort != null) {
      _arpSort = sort;
      midi.sendSysEx(Kross2Protocol.arpSortSysEx(gch, _arpSort));
    }
    if (latch != null) {
      _arpLatch = latch;
      midi.sendSysEx(Kross2Protocol.arpLatchSysEx(gch, _arpLatch));
    }
    if (keySync != null) {
      _arpKeySync = keySync;
      midi.sendSysEx(Kross2Protocol.arpKeySyncSysEx(gch, _arpKeySync));
    }
    if (keyboard != null) {
      _arpKeyboard = keyboard;
      midi.sendSysEx(Kross2Protocol.arpKeyboardSysEx(gch, _arpKeyboard));
    }
    if (locked != null) _arpMatrixLocked = locked;
    notifyListeners();
  }

  /// Nama tampilan pola Arp dari nomor internal (-5..1279), memakai database suara bila tersedia.
  String _arpPatternDisplayName(int number) {
    final db = _attachedVoiceDb;
    if (db != null) {
      for (final p in db.arpPatterns) {
        if (p.number == number) return '${p.code}: ${p.name}';
      }
    }
    const presets = ['UP', 'DOWN', 'ALT1', 'ALT2', 'RANDOM'];
    if (number < 0) return '${presets[number + 5]}: Preset: ${presets[number + 5]}';
    return number.toString().padLeft(4, '0');
  }

  void toggleArpCell(int row, int col) {
    if (_arpMatrixLocked) return;
    _arpMatrix[row][col] = !_arpMatrix[row][col];
    final active = _arpMatrix[row][col];
    // Kirim perubahan step 12x64 ke KROSS 2 via SysEx (group 0x02, param 0x20 + row)
    midi.sendSysEx(Kross2Protocol.programParam10SysEx(
      midi.globalChannel,
      group: 0x02,
      param: 0x20 + (row & 0x0F),
      value: ((col & 0x3F) << 1) | (active ? 1 : 0),
    ));
    notifyListeners();
  }

  void updateAudioIn({
    bool? useGlobal,
    bool? selectMic,
    bool? linePlay, int? lineLevel, int? linePan, String? lineBus, String? lineFxCtrlBus, int? lineSend1, int? lineSend2,
    bool? micPlay, int? micGainRef, int? micLevel, int? micPan, String? micBus, String? micFxCtrlBus, int? micSend1, int? micSend2,
    String? realtimeGroup,
  }) {
    final gch = midi.globalChannel;
    final isCombi = _mode == 'COMBI';
    if (useGlobal != null) {
      _useGlobalAudioIn = useGlobal;
      midi.sendSysEx(isCombi
          ? Kross2Protocol.combiAudioInUseGlobalSysEx(gch, useGlobal)
          : Kross2Protocol.audioInUseGlobalSysEx(gch, useGlobal));
    }
    if (selectMic != null) {
      _audioInSelectMic = selectMic;
      midi.sendSysEx(isCombi
          ? Kross2Protocol.combiAudioInSelectSysEx(gch, isMic: selectMic)
          : Kross2Protocol.audioInSelectSysEx(gch, isMic: selectMic));
    }
    if (linePlay != null) {
      _linePlay = linePlay;
      midi.sendSysEx(isCombi
          ? Kross2Protocol.combiAudioInLineMuteSysEx(gch, play: linePlay)
          : Kross2Protocol.audioInLineMuteSysEx(gch, play: linePlay));
    }
    if (lineLevel != null) {
      _lineLevel = lineLevel.clamp(0, 127);
      midi.sendSysExRealtime(
        0x1300,
        isCombi
            ? Kross2Protocol.combiAudioInLineLevelSysEx(gch, _lineLevel)
            : Kross2Protocol.audioInLineLevelSysEx(gch, _lineLevel),
      );
    }
    if (linePan != null) {
      _linePan = linePan.clamp(0, 127);
      midi.sendSysExRealtime(
        0x1306,
        isCombi
            ? Kross2Protocol.combiAudioInMicPanSysEx(gch, _linePan)
            : Kross2Protocol.audioInMicPanSysEx(gch, _linePan),
      );
    }
    if (lineBus != null) {
      _lineBus = lineBus;
      final idx = Kross2Protocol.audioInBusOptions.indexOf(lineBus);
      if (idx >= 0) {
        midi.sendSysEx(isCombi
            ? Kross2Protocol.combiAudioInLineBusSelectSysEx(gch, idx)
            : Kross2Protocol.audioInLineBusSelectSysEx(gch, idx));
      }
    }
    if (lineFxCtrlBus != null) {
      _lineFxCtrlBus = lineFxCtrlBus;
      final idx = Kross2Protocol.audioInFxCtrlOptions.indexOf(lineFxCtrlBus);
      if (idx >= 0) {
        midi.sendSysEx(isCombi
            ? Kross2Protocol.combiAudioInLineFxCtrlBusSysEx(gch, idx)
            : Kross2Protocol.audioInLineFxCtrlBusSysEx(gch, idx));
      }
    }
    if (lineSend1 != null) {
      _lineSend1 = lineSend1.clamp(0, 127);
      midi.sendSysExRealtime(
        0x1301,
        isCombi
            ? Kross2Protocol.combiAudioInLineSend1SysEx(gch, _lineSend1)
            : Kross2Protocol.audioInLineSend1SysEx(gch, _lineSend1),
      );
    }
    if (lineSend2 != null) {
      _lineSend2 = lineSend2.clamp(0, 127);
      midi.sendSysExRealtime(
        0x1302,
        isCombi
            ? Kross2Protocol.combiAudioInLineSend2SysEx(gch, _lineSend2)
            : Kross2Protocol.audioInLineSend2SysEx(gch, _lineSend2),
      );
    }
    if (micPlay != null) {
      _micPlay = micPlay;
      midi.sendSysEx(isCombi
          ? Kross2Protocol.combiAudioInMicMuteSysEx(gch, play: micPlay)
          : Kross2Protocol.audioInMicMuteSysEx(gch, play: micPlay));
    }
    if (micGainRef != null) {
      // Referensi visual HW Analog Preamp (tidak mengirim SysEx)
      _micGainRef = micGainRef.clamp(0, 127);
    }
    if (micLevel != null) {
      _micLevel = micLevel.clamp(0, 127);
      midi.sendSysExRealtime(
        0x1400,
        isCombi
            ? Kross2Protocol.combiAudioInMicLevelSysEx(gch, _micLevel)
            : Kross2Protocol.audioInMicLevelSysEx(gch, _micLevel),
      );
    }
    if (micPan != null) {
      _micPan = micPan.clamp(0, 127);
      midi.sendSysExRealtime(
        0x1406,
        isCombi
            ? Kross2Protocol.combiAudioInMicPanSysEx(gch, _micPan)
            : Kross2Protocol.audioInMicPanSysEx(gch, _micPan),
      );
    }
    if (micBus != null) {
      _micBus = micBus;
      final idx = Kross2Protocol.audioInBusOptions.indexOf(micBus);
      if (idx >= 0) {
        midi.sendSysEx(isCombi
            ? Kross2Protocol.combiAudioInMicBusSelectSysEx(gch, idx)
            : Kross2Protocol.audioInMicBusSelectSysEx(gch, idx));
      }
    }
    if (micFxCtrlBus != null) {
      _micFxCtrlBus = micFxCtrlBus;
      final idx = Kross2Protocol.audioInFxCtrlOptions.indexOf(micFxCtrlBus);
      if (idx >= 0) {
        midi.sendSysEx(isCombi
            ? Kross2Protocol.combiAudioInMicFxCtrlBusSysEx(gch, idx)
            : Kross2Protocol.audioInMicFxCtrlBusSysEx(gch, idx));
      }
    }
    if (micSend1 != null) {
      _micSend1 = micSend1.clamp(0, 127);
      midi.sendSysExRealtime(
        0x1401,
        isCombi
            ? Kross2Protocol.combiAudioInMicSend1SysEx(gch, _micSend1)
            : Kross2Protocol.audioInMicSend1SysEx(gch, _micSend1),
      );
    }
    if (micSend2 != null) {
      _micSend2 = micSend2.clamp(0, 127);
      midi.sendSysExRealtime(
        0x1402,
        isCombi
            ? Kross2Protocol.combiAudioInMicSend2SysEx(gch, _micSend2)
            : Kross2Protocol.audioInMicSend2SysEx(gch, _micSend2),
      );
    }
    if (realtimeGroup != null) {
      _realtimeControlGroup = realtimeGroup;
      const map = {
        'TONE 1': 0, 'TONE 2': 1, 'EFFECT': 2,
        'AUDIO IN 1': 3, 'AUDIO IN 2': 4, 'TEMPO': 5,
      };
      final idx = map[realtimeGroup];
      if (idx != null) {
        midi.sendRaw(Kross2Protocol.realtimeControlSelectSysEx(gch, idx));
      }
    }
    notifyListeners();
  }

  void updateAutomation({
    int? cutoff, int? resonance, int? egInt, int? release,
    int? attack, int? decay, int? sustain, int? pan,
  }) {
    recordHistory('a2_automation');
    final ch = midi.globalChannel;
    if (cutoff != null) {
      _autoCutoff = cutoff.clamp(0, 127);
      _rtCutoff = _autoCutoff;
      midi.sendControlChange(ch, Kross2Protocol.ccCutoff, _autoCutoff);
    }
    if (resonance != null) {
      _autoResonance = resonance.clamp(0, 127);
      _rtResonance = _autoResonance;
      midi.sendControlChange(ch, Kross2Protocol.ccResonance, _autoResonance);
    }
    if (egInt != null) {
      _autoEgInt = egInt.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccFilterEgInt, _autoEgInt);
    }
    if (release != null) {
      _autoRelease = release.clamp(0, 127);
      _rtRelease = _autoRelease;
      midi.sendControlChange(ch, Kross2Protocol.ccRelease, _autoRelease);
    }
    if (attack != null) {
      _autoAttack = attack.clamp(0, 127);
      _rtAttack = _autoAttack;
      midi.sendControlChange(ch, Kross2Protocol.ccAttack, _autoAttack);
    }
    if (decay != null) {
      _autoDecay = decay.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccDecay, _autoDecay);
    }
    if (sustain != null) {
      _autoSustain = sustain.clamp(0, 127);
      midi.sendSysExRealtime(
        0x1508,
        Kross2Protocol.egAdjustSustainSysEx(ch, (_autoSustain - 64).clamp(-64, 64)),
      );
    }
    if (pan != null) {
      _autoPan = pan.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccPan, _autoPan);
    }
    notifyListeners();
  }

  void _recordCcFeedback(String label, int cc, int val, int chZeroBased) {
    _lastMidiCcFeedback = 'CC#${cc.toString().padLeft(2, '0')} $label → $val (Ch ${chZeroBased + 1})';
    _ccFeedbackPulse = true;
    Future.delayed(const Duration(milliseconds: 160), () {
      _ccFeedbackPulse = false;
      notifyListeners();
    });
  }

  /// A. Real-Time Tone Adjust & EG Control (CC#74, CC#71, CC#79, CC#75, CC#70, CC#72)
  void sendToneEgCc({
    int? cutoff,
    int? resonance,
    int? egInt,
    int? attackDecay,
    int? sustain,
    int? release,
  }) {
    final ch = _activeTxChannel;
    if (cutoff != null) {
      _rtCutoff = cutoff.clamp(0, 127);
      _autoCutoff = _rtCutoff;
      midi.sendControlChange(ch, Kross2Protocol.ccCutoff, _rtCutoff);
      _recordCcFeedback('Cutoff', Kross2Protocol.ccCutoff, _rtCutoff, ch);
    }
    if (resonance != null) {
      _rtResonance = resonance.clamp(0, 127);
      _autoResonance = _rtResonance;
      midi.sendControlChange(ch, Kross2Protocol.ccResonance, _rtResonance);
      _recordCcFeedback('Reso/HPF', Kross2Protocol.ccResonance, _rtResonance, ch);
    }
    if (egInt != null) {
      _rtEgInt = egInt.clamp(0, 127);
      _autoEgInt = _rtEgInt;
      midi.sendControlChange(ch, Kross2Protocol.ccFilterEgInt, _rtEgInt);
      _recordCcFeedback('EG Int', Kross2Protocol.ccFilterEgInt, _rtEgInt, ch);
    }
    if (attackDecay != null) {
      _autoDecay = attackDecay.clamp(0, 127);
      _rtAttack = _autoDecay;
      midi.sendControlChange(ch, Kross2Protocol.ccDecay, _autoDecay);
      _recordCcFeedback('Atk/Dcy', Kross2Protocol.ccDecay, _autoDecay, ch);
    }
    if (sustain != null) {
      _rtSustain = sustain.clamp(0, 127);
      _autoSustain = _rtSustain;
      midi.sendControlChange(ch, Kross2Protocol.ccSustain, _rtSustain);
      _recordCcFeedback('Sustain', Kross2Protocol.ccSustain, _rtSustain, ch);
    }
    if (release != null) {
      _rtRelease = release.clamp(0, 127);
      _autoRelease = _rtRelease;
      midi.sendControlChange(ch, Kross2Protocol.ccRelease, _rtRelease);
      _recordCcFeedback('Release', Kross2Protocol.ccRelease, _rtRelease, ch);
    }
    notifyListeners();
  }

  void resetToneEgCc() {
    sendToneEgCc(cutoff: 64, resonance: 64, egInt: 64, attackDecay: 64, sustain: 64, release: 64);
  }

  /// B. Virtual Expression Controller (JS-Y CC#02, Ribbon CC#16, SW1 CC#80, SW2 CC#81, Porta CC#65)
  void updateVirtualExpression({
    int? jsY,
    int? ribbon,
    bool? jsYSpringBack,
    bool? ribbonSpringBack,
    bool? portaOn,
    String? portaMode,
  }) {
    final ch = _activeTxChannel;
    if (jsYSpringBack != null) _jsYSpringBack = jsYSpringBack;
    if (ribbonSpringBack != null) _ribbonSpringBack = ribbonSpringBack;
    if (portaMode != null) _portaSwMode = portaMode;
    if (jsY != null) {
      _jsY = jsY.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccModWheelNeg, _jsY);
      _recordCcFeedback('JS-Y', Kross2Protocol.ccModWheelNeg, _jsY, ch);
    }
    if (ribbon != null) {
      _ribbonValue = ribbon.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccRibbon, _ribbonValue);
      _recordCcFeedback('Ribbon', Kross2Protocol.ccRibbon, _ribbonValue, ch);
    }
    if (portaOn != null) {
      _portaSwOn = portaOn;
      final v = portaOn ? 127 : 0;
      midi.sendControlChange(ch, Kross2Protocol.ccPortamentoSw, v, bypassThrottle: true);
      _recordCcFeedback('Portamento', Kross2Protocol.ccPortamentoSw, v, ch);
    }
    notifyListeners();
  }

  /// C. 16-Channel Mixer CC (CC#07 Volume, CC#11 Expression, CC#10 Pan, Mute/Solo)
  void updateChannelMixerCc(
    int chZeroBased, {
    int? volume,
    int? expression,
    int? pan,
  }) {
    final ch = chZeroBased.clamp(0, 15);
    final slot = channelSlots[ch];
    final timbre = combiTimbres[ch];
    if (volume != null) {
      slot.volume = volume.clamp(0, 127);
      timbre.volume = slot.volume;
      midi.sendControlChange(ch, Kross2Protocol.ccVolume, slot.muted ? 0 : slot.volume);
      _recordCcFeedback('Volume', Kross2Protocol.ccVolume, slot.muted ? 0 : slot.volume, ch);
    }
    if (expression != null) {
      slot.expression = expression.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccExpression, slot.expression);
      _recordCcFeedback('Expression', Kross2Protocol.ccExpression, slot.expression, ch);
    }
    if (pan != null) {
      slot.pan = pan.clamp(0, 127);
      timbre.pan = slot.pan;
      midi.sendControlChange(ch, Kross2Protocol.ccPan, slot.pan);
      _recordCcFeedback('Pan', Kross2Protocol.ccPan, slot.pan, ch);
    }
    notifyListeners();
  }

  /// D. Effects & Performance Quick Control (CC#92 IFX Bypass, CC#94 MFX Bypass, CC#93 MFX1, CC#91 MFX2)
  void updateEffectsQuickCc({
    bool? ifxBypass,
    bool? mfxBypass,
    int? mfx1Send,
    int? mfx2Send,
  }) {
    final ch = _activeTxChannel;
    if (ifxBypass != null) {
      _ccIfxBypass = ifxBypass;
      _ifxAllOn = !ifxBypass;
      final v = ifxBypass ? 0 : 127; // 0 = Off/Bypass, 127 = On
      midi.sendControlChange(ch, Kross2Protocol.ccIfxAllOnOff, v, bypassThrottle: true);
      _recordCcFeedback('IFX ${ifxBypass ? "Bypass" : "On"}', Kross2Protocol.ccIfxAllOnOff, v, ch);
    }
    if (mfxBypass != null) {
      _ccMfxBypass = mfxBypass;
      _mfxAllOn = !mfxBypass;
      _rtMasterFxOn = !mfxBypass;
      final v = mfxBypass ? 0 : 127;
      midi.sendControlChange(ch, Kross2Protocol.ccMfxAllOnOff, v, bypassThrottle: true);
      _recordCcFeedback('MFX ${mfxBypass ? "Bypass" : "On"}', Kross2Protocol.ccMfxAllOnOff, v, ch);
    }
    if (mfx1Send != null) {
      _ccMfx1Send = mfx1Send.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccMfx1Send, _ccMfx1Send);
      _recordCcFeedback('MFX1 Send', Kross2Protocol.ccMfx1Send, _ccMfx1Send, ch);
    }
    if (mfx2Send != null) {
      _rtMfx2Reverb = mfx2Send.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccMfx2Send, _rtMfx2Reverb);
      _recordCcFeedback('MFX2 Send', Kross2Protocol.ccMfx2Send, _rtMfx2Reverb, ch);
    }
    notifyListeners();
  }

  void updateRealtimeControls({
    String? velocityMode, bool? octaveOn, String? knobSelect,
    int? cutoff, int? resonance, int? attack, int? egInt, int? release,
    bool? masterFxOn, int? insertFx, int? mfx2Reverb,
    bool? audioInOn, bool? audioIsMic, int? audioGain, int? audioMfx2Reverb,
    String? vocoderPreset, int? fxControl,
  }) {
    final ch = midi.globalChannel;
    if (cutoff != null || resonance != null || attack != null || egInt != null || release != null) {
      recordHistory('a3_tone');
    }
    if (insertFx != null || mfx2Reverb != null) recordHistory('a3_fx');
    if (audioGain != null || audioMfx2Reverb != null || fxControl != null) recordHistory('a3_audio');

    // TX Velocity & Octave menggunakan format 18-byte 0x4F identik dengan RX hardware Korg KROSS 2
    // (00 00 00 00 00 untuk Velocity, 00 00 00 00 01 untuk Octave).
    if (velocityMode != null) {
      _rtVelocityMode = velocityMode;
      final isLight = velocityMode == 'Light' || velocityMode == 'Light Touch';
      midi.sendSysEx(Kross2Protocol.combiRtVelocitySysEx(ch, lightTouch: isLight));
    }
    if (octaveOn != null) {
      _rtOctaveOn = octaveOn;
      midi.sendSysEx(Kross2Protocol.combiRtOctaveSysEx(ch, octaveOn));
    }
    if (knobSelect != null) _rtKnobSelect = knobSelect;
    if (cutoff != null) {
      _rtCutoff = cutoff.clamp(0, 127);
      _autoCutoff = _rtCutoff;
      midi.sendControlChange(ch, Kross2Protocol.ccCutoff, _rtCutoff);
    }
    if (resonance != null) {
      _rtResonance = resonance.clamp(0, 127);
      _autoResonance = _rtResonance;
      midi.sendControlChange(ch, Kross2Protocol.ccResonance, _rtResonance);
    }
    if (attack != null) {
      _rtAttack = attack.clamp(0, 127);
      _autoAttack = _rtAttack;
      midi.sendControlChange(ch, Kross2Protocol.ccAttack, _rtAttack);
    }
    if (egInt != null) {
      _rtEgInt = egInt.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccFilterEgInt, _rtEgInt);
    }
    if (release != null) {
      _rtRelease = release.clamp(0, 127);
      _autoRelease = _rtRelease;
      midi.sendControlChange(ch, Kross2Protocol.ccRelease, _rtRelease);
    }
    final isCombi = _mode == 'COMBI';
    if (masterFxOn != null) {
      _rtMasterFxOn = masterFxOn;
      midi.sendControlChange(ch, Kross2Protocol.ccMfxAllOnOff, masterFxOn ? 127 : 0, bypassThrottle: true);
    }
    if (insertFx != null) {
      _rtInsertFx = insertFx.clamp(0, 127);
      if (isCombi) {
        midi.sendSysExRealtime(0x1A11, Kross2Protocol.combiRtInsertFxLevelSysEx(ch, _rtInsertFx));
      } else {
        midi.sendControlChange(ch, 12, _rtInsertFx);
      }
    }
    if (mfx2Reverb != null) {
      _rtMfx2Reverb = mfx2Reverb.clamp(0, 127);
      if (isCombi) {
        midi.sendSysExRealtime(0x2107, Kross2Protocol.combiRtMfx2ReverbLevelSysEx(ch, _rtMfx2Reverb));
      } else {
        midi.sendControlChange(ch, Kross2Protocol.ccMfx2Send, _rtMfx2Reverb);
      }
    }
    if (audioInOn != null) {
      _rtAudioInOn = audioInOn;
      _micPlay = audioInOn;
      midi.sendSysEx(isCombi
          ? Kross2Protocol.combiAudioInMicMuteSysEx(ch, play: audioInOn)
          : Kross2Protocol.audioInMicMuteSysEx(ch, play: audioInOn));
    }
    if (audioIsMic != null) {
      _rtAudioIsMic = audioIsMic;
      _audioInSelectMic = audioIsMic;
      midi.sendSysEx(isCombi
          ? Kross2Protocol.combiAudioInSelectSysEx(ch, isMic: audioIsMic)
          : Kross2Protocol.audioInSelectSysEx(ch, isMic: audioIsMic));
    }
    if (audioGain != null) {
      _rtAudioGain = audioGain.clamp(0, 127);
      _micLevel = _rtAudioGain;
      midi.sendSysExRealtime(
        0x1400,
        isCombi
            ? Kross2Protocol.combiAudioInMicLevelSysEx(ch, _rtAudioGain)
            : Kross2Protocol.audioInMicLevelSysEx(ch, _rtAudioGain),
      );
    }
    if (audioMfx2Reverb != null) {
      _rtAudioMfx2Reverb = audioMfx2Reverb.clamp(0, 127);
      _micSend2 = _rtAudioMfx2Reverb;
      midi.sendSysExRealtime(
        0x1402,
        isCombi
            ? Kross2Protocol.combiAudioInMicSend2SysEx(ch, _rtAudioMfx2Reverb)
            : Kross2Protocol.audioInMicSend2SysEx(ch, _rtAudioMfx2Reverb),
      );
    }
    if (vocoderPreset != null) {
      _rtVocoderPreset = vocoderPreset;
      if (isCombi) {
        midi.sendControlChange(
          ch,
          Kross2Protocol.ccPortamentoSw,
          vocoderPreset == 'Off' ? 0 : 127,
          bypassThrottle: true,
        );
      } else {
        switch (vocoderPreset) {
          case 'Off':
            midi.sendControlChange(ch, Kross2Protocol.ccSw1, 0, bypassThrottle: true);
            break;
          case 'Vocoder Delay MW':
          case 'Vocoder Vel Choir':
          case 'SqrSaw Vocoder':
            midi.sendControlChange(ch, Kross2Protocol.ccSw2, 0, bypassThrottle: true);
            break;
          case 'PitchMod Voice FX':
            midi.sendControlChange(ch, Kross2Protocol.ccSw2, 127, bypassThrottle: true);
            break;
          case 'Mic & Reverb':
          case 'Mic & Doubled':
            _rtFxControl = 0;
            midi.sendControlChange(ch, Kross2Protocol.ccModWheelPos, 0, bypassThrottle: true);
            break;
        }
      }
    }
    if (fxControl != null) {
      _rtFxControl = fxControl.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccModWheelPos, _rtFxControl);
    }
    notifyListeners();
  }

  // --- Page B: Basic Updates (Grup 03 00 00 00 & 03 00 06 00) ---
  void updateBasic({
    String? oscMode, String? scaleType, String? scaleKey, int? scaleRandom,
    String? voiceMode, bool? polyLegato, bool? singleTrigger,
    bool? monoLegato, String? monoMode, String? priority,
    bool? unisonOn, int? unisonVoices, int? unisonDetune, int? unisonThickness,
    int? osc1Bottom, int? osc1Top, int? osc1Delay, String? osc1Mode,
    int? osc2Bottom, int? osc2Top, int? osc2Delay, String? osc2Mode,
    bool? holdOn, int? holdBottom, int? holdTop, bool? halfDamper,
    int? arpBottom, int? arpTop,
    int? basicTranspose, int? basicTune,
    bool? basicPortamentoEnable, bool? basicPortamentoFingered, int? basicPortamentoTime,
    int? basicJsBendUp, int? basicJsBendDown,
  }) {
    final gch = midi.globalChannel;
    if (oscMode != null) {
      _oscMode = oscMode;
      final idx = Kross2Protocol.basicOscModes.indexOf(oscMode);
      if (idx >= 0) midi.sendSysEx(Kross2Protocol.basicOscModeSysEx(gch, idx));
    }
    if (scaleType != null) {
      _scaleType = scaleType;
      final idx = Kross2Catalog.scaleTypes.indexOf(scaleType);
      if (idx >= 0) midi.sendSysEx(Kross2Protocol.basicScaleTypeSysEx(gch, idx));
    }
    if (scaleKey != null) {
      _scaleKey = scaleKey;
      final idx = Kross2Protocol.basicScaleKeys.indexOf(scaleKey);
      if (idx >= 0) midi.sendSysEx(Kross2Protocol.basicScaleKeySysEx(gch, idx));
    }
    if (scaleRandom != null) {
      _scaleRandom = scaleRandom.clamp(0, 7);
      midi.sendSysEx(Kross2Protocol.basicScaleRandomSysEx(gch, _scaleRandom));
    }
    if (voiceMode != null) {
      _voiceMode = voiceMode;
      midi.sendSysEx(Kross2Protocol.basicVoiceAssignSysEx(gch, isMono: voiceMode == 'Mono'));
    }
    if (polyLegato != null) {
      _polyLegato = polyLegato;
      midi.sendSysEx(Kross2Protocol.basicPolyLegatoSysEx(gch, polyLegato));
    }
    if (singleTrigger != null) {
      _singleTrigger = singleTrigger;
      midi.sendSysEx(Kross2Protocol.basicSingleTriggerSysEx(gch, singleTrigger));
    }
    if (monoLegato != null) {
      _monoLegato = monoLegato;
      midi.sendSysEx(Kross2Protocol.basicMonoLegatoSysEx(gch, monoLegato));
    }
    if (monoMode != null) {
      _monoMode = monoMode;
      midi.sendSysEx(Kross2Protocol.basicMonoLegatoOffsetSysEx(
        gch,
        useLegatoOffset: monoMode == 'Use Legato Offset',
      ));
    }
    if (priority != null) {
      _priority = priority;
      final idx = Kross2Protocol.basicMonoPriorities.indexOf(priority);
      if (idx >= 0) midi.sendSysEx(Kross2Protocol.basicMonoPrioritySysEx(gch, idx));
    }
    if (unisonOn != null) {
      _unisonOn = unisonOn;
      midi.sendSysEx(Kross2Protocol.basicUnisonOnSysEx(gch, unisonOn));
    }
    if (unisonVoices != null) {
      _unisonVoices = unisonVoices.clamp(2, 6);
      midi.sendSysEx(Kross2Protocol.basicUnisonVoicesSysEx(gch, _unisonVoices));
    }
    if (unisonDetune != null) {
      _unisonDetune = unisonDetune.clamp(0, 99);
      midi.sendSysExRealtime(0x300A, Kross2Protocol.basicUnisonDetuneSysEx(gch, _unisonDetune));
    }
    if (unisonThickness != null) {
      _unisonThickness = unisonThickness.clamp(0, 9);
      midi.sendSysEx(Kross2Protocol.basicUnisonThicknessSysEx(gch, _unisonThickness));
    }
    if (osc1Bottom != null) {
      _osc1KeyBottom = osc1Bottom.clamp(0, _osc1KeyTop);
      midi.sendSysExRealtime(0x3012, Kross2Protocol.basicOsc1BottomKeySysEx(gch, _osc1KeyBottom));
    }
    if (osc1Top != null) {
      _osc1KeyTop = osc1Top.clamp(_osc1KeyBottom, 127);
      midi.sendSysExRealtime(0x3013, Kross2Protocol.basicOsc1TopKeySysEx(gch, _osc1KeyTop));
    }
    if (osc1Delay != null) {
      _osc1DelayMs = osc1Delay.clamp(0, 5001);
      midi.sendSysExRealtime(0x3016, Kross2Protocol.basicNoteOnDelaySysEx(gch, _osc1DelayMs));
    }
    if (osc1Mode != null) {
      _osc1NoteOnMode = osc1Mode;
      midi.sendSysEx(Kross2Protocol.basicNoteOnModeSysEx(gch, keyPlusDamper: osc1Mode == 'Key+Damper'));
    }
    if (osc2Bottom != null) {
      _osc2KeyBottom = osc2Bottom.clamp(0, _osc2KeyTop);
      midi.sendSysExRealtime(0x3014, Kross2Protocol.basicOsc2BottomKeySysEx(gch, _osc2KeyBottom));
    }
    if (osc2Top != null) {
      _osc2KeyTop = osc2Top.clamp(_osc2KeyBottom, 127);
      midi.sendSysExRealtime(0x3015, Kross2Protocol.basicOsc2TopKeySysEx(gch, _osc2KeyTop));
    }
    if (osc2Delay != null) {
      _osc2DelayMs = osc2Delay.clamp(0, 5001);
      midi.sendSysExRealtime(0x3016, Kross2Protocol.basicNoteOnDelaySysEx(gch, _osc2DelayMs));
    }
    if (osc2Mode != null) {
      _osc2NoteOnMode = osc2Mode;
      midi.sendSysEx(Kross2Protocol.basicNoteOnModeSysEx(gch, keyPlusDamper: osc2Mode == 'Key+Damper'));
    }
    if (holdOn != null) {
      _holdOn = holdOn;
      midi.sendSysEx(Kross2Protocol.basicHoldSysEx(gch, holdOn));
    }
    if (holdBottom != null) {
      _holdBottom = holdBottom.clamp(0, _holdTop);
      midi.sendSysExRealtime(0x300D, Kross2Protocol.basicHoldBottomKeySysEx(gch, _holdBottom));
    }
    if (holdTop != null) {
      _holdTop = holdTop.clamp(_holdBottom, 127);
      midi.sendSysExRealtime(0x300E, Kross2Protocol.basicHoldTopKeySysEx(gch, _holdTop));
    }
    if (halfDamper != null) {
      _enableHalfDamper = halfDamper;
      midi.sendSysEx(Kross2Protocol.basicHalfDamperSysEx(gch, halfDamper));
    }
    if (arpBottom != null) _arpZoneBottom = arpBottom.clamp(0, _arpZoneTop);
    if (arpTop != null) _arpZoneTop = arpTop.clamp(_arpZoneBottom, 127);
    if (basicTranspose != null) {
      _basicTranspose = basicTranspose.clamp(-12, 12);
      midi.sendSysExRealtime(0x3601, Kross2Protocol.basicTransposeSysEx(gch, _basicTranspose));
    }
    if (basicTune != null) {
      _basicTune = basicTune.clamp(-50, 50);
      midi.sendSysExRealtime(0x3602, Kross2Protocol.basicTuneSysEx(gch, _basicTune));
    }
    if (basicPortamentoEnable != null) {
      _basicPortamentoEnable = basicPortamentoEnable;
      midi.sendSysEx(Kross2Protocol.basicPortamentoEnableSysEx(gch, basicPortamentoEnable));
    }
    if (basicPortamentoFingered != null) {
      _basicPortamentoFingered = basicPortamentoFingered;
      midi.sendSysEx(Kross2Protocol.basicPortamentoFingeredSysEx(gch, basicPortamentoFingered));
    }
    if (basicPortamentoTime != null) {
      _basicPortamentoTime = basicPortamentoTime.clamp(0, 127);
      midi.sendSysExRealtime(0x360E, Kross2Protocol.basicPortamentoTimeSysEx(gch, _basicPortamentoTime));
    }
    if (basicJsBendUp != null) {
      _basicJsBendUp = basicJsBendUp.clamp(-24, 24);
      midi.sendSysExRealtime(0x360F, Kross2Protocol.basicJsBendUpSysEx(gch, _basicJsBendUp));
    }
    if (basicJsBendDown != null) {
      _basicJsBendDown = basicJsBendDown.clamp(-24, 24);
      midi.sendSysExRealtime(0x3610, Kross2Protocol.basicJsBendDownSysEx(gch, _basicJsBendDown));
    }
    notifyListeners();
  }

  void updateOscTuning({
    required int oscNumber,
    int? octave,
    int? transpose,
    int? fineTune,
    double? freqOfsHz,
  }) {
    final gch = midi.globalChannel;
    final osc = oscNumber == 2 ? osc2 : osc1;
    if (octave != null) {
      osc.octave = octave.clamp(-2, 2);
      midi.sendSysEx(Kross2Protocol.oscOctaveSysEx(gch, oscNumber: oscNumber, octave: osc.octave));
    }
    if (transpose != null) {
      osc.transpose = transpose.clamp(-12, 12);
      if (oscNumber == 1) _basicTranspose = osc.transpose;
      midi.sendSysExRealtime(
        oscNumber == 2 ? 0x3161 : 0x3061,
        Kross2Protocol.oscTransposeSysEx(gch, oscNumber: oscNumber, transpose: osc.transpose),
      );
    }
    if (fineTune != null) {
      osc.tune = fineTune.clamp(-50, 50);
      osc.progTune = osc.tune;
      if (oscNumber == 1) {
        _basicTune = osc.tune;
      }
      midi.sendSysExRealtime(
        oscNumber == 2 ? 0x3162 : 0x3062,
        Kross2Protocol.oscProgramTuneSysEx(gch, oscNumber: oscNumber, cents: osc.tune),
      );
    }
    if (freqOfsHz != null) {
      osc.freqOfsHz = double.parse(freqOfsHz.clamp(-10.0, 10.0).toStringAsFixed(1));
      midi.sendSysExRealtime(
        oscNumber == 2 ? 0x3172 : 0x3072,
        Kross2Protocol.oscFreqOffsetSysEx(gch, oscNumber: oscNumber, freqOfsHz: osc.freqOfsHz),
      );
    }
    notifyListeners();
  }

  /// Kirim Parameter Change pada grup Pitch `03 00 06 00 [subId]`.
  void updateOscPitchGroupParam({
    required int paramIndex,
    required int value,
    bool realtime = true,
  }) {
    final pkt = Kross2Protocol.oscPitchGroupParamSysEx(
      midi.globalChannel,
      paramIndex: paramIndex,
      value: value,
    );
    if (realtime) {
      midi.sendSysExRealtime(0x3600 + paramIndex, pkt);
    } else {
      midi.sendSysEx(pkt);
    }
    notifyListeners();
  }

  void updateOscMultisample({
    required int oscNumber,
    required int msIndex,
    bool? enabled,
    String? bank,
    int? level,
    int? msNumber,
    String? msName,
    bool? reverse,
    int? bottomVel,
    int? crossfade,
    String? curve,
  }) {
    final gch = midi.globalChannel;
    final osc = oscNumber == 2 ? osc2 : osc1;
    final idx = msIndex.clamp(0, 3);
    final z = osc.zones[idx];
    final keyPrefix = (oscNumber == 2 ? 0x1300 : 0x0300);

    if (enabled != null) {
      z.enabled = enabled;
      midi.sendSysEx(Kross2Protocol.oscMsEnableSysEx(gch, oscNumber: oscNumber, msIndex: idx, enabled: enabled));
    }
    if (bank != null) {
      final normalizedBank = bank == 'KG4S' ? 'KG4 S' : bank;
      z.bank = normalizedBank;
      final bankId = Kross2Protocol.multisampleBankIdForName(normalizedBank);
      for (final pkt in Kross2Protocol.oscMsBankInitSequenceSysEx(
        gch,
        oscNumber: oscNumber,
        msIndex: idx,
        bankId: bankId,
      )) {
        midi.sendSysEx(pkt);
      }
      if (msNumber == null) {
        if (bankId >= 0x04) {
          z.msNumber = 0;
          z.reverse = false;
        }
        final db = _attachedVoiceDb;
        if (db != null) {
          final list = db.multisamplesForBank(normalizedBank);
          if (list.isNotEmpty) {
            final match = list.firstWhere((m) => m.number == z.msNumber, orElse: () => list.first);
            z.msNumber = match.number;
            z.name = match.name;
          }
        }
      }
    }
    if (level != null) {
      z.level = level.clamp(0, 127);
      midi.sendSysExRealtime(keyPrefix + 0x03 + idx * 6, Kross2Protocol.oscMsLevelSysEx(gch, oscNumber: oscNumber, msIndex: idx, level: z.level));
    }
    if (msNumber != null) {
      z.msNumber = msNumber.clamp(0, 2047);
      if (msName != null) z.name = msName;
      z.enabled = true;
      final bankId = Kross2Protocol.multisampleBankIdForName(z.bank);
      for (final pkt in Kross2Protocol.oscMsNumberPairSysEx(
        gch,
        oscNumber: oscNumber,
        msIndex: idx,
        bankIndex: bankId,
        msNumber: z.msNumber,
      )) {
        midi.sendSysEx(pkt);
      }
    }
    if (reverse != null) {
      z.reverse = reverse;
      midi.sendSysEx(Kross2Protocol.oscMsReverseSysEx(gch, oscNumber: oscNumber, msIndex: idx, reverse: reverse));
    }
    if (bottomVel != null) {
      z.bottomVel = bottomVel.clamp(1, 127);
      z.zoneBottom = z.bottomVel;
      if (z.zoneTop < z.zoneBottom) z.zoneTop = z.zoneBottom;
      midi.sendSysExRealtime(keyPrefix + 0x18 + idx * 3, Kross2Protocol.oscMsBottomVelSysEx(gch, oscNumber: oscNumber, msIndex: idx, bottomVel: z.bottomVel));
    }
    if (crossfade != null) {
      z.crossfade = crossfade.clamp(0, 127);
      midi.sendSysExRealtime(keyPrefix + 0x19 + idx * 3, Kross2Protocol.oscMsCrossfadeSysEx(gch, oscNumber: oscNumber, msIndex: idx, xfade: z.crossfade));
    }
    if (curve != null) {
      z.curve = curve;
      final cIdx = Kross2Protocol.msVelocityCurves.indexOf(curve);
      if (cIdx >= 0) {
        midi.sendSysEx(Kross2Protocol.oscMsCurveSysEx(gch, oscNumber: oscNumber, msIndex: idx, curveIndex: cIdx));
      }
    }
    notifyListeners();
  }

  /// Master Velocity Split / Zone (MS1–MS4) untuk OSC1 (`03 00 03`) & OSC2 (`03 00 13`):
  /// `0x23` = Zone Bottom (`001..127`), `0x24` = Zone Top (`001..127`).
  void updateOscMasterZone({
    required int oscNumber,
    int? zoneBottom,
    int? zoneTop,
  }) {
    final gch = midi.globalChannel;
    final osc = oscNumber == 2 ? osc2 : osc1;
    final keyPrefix = oscNumber == 2 ? 0x1300 : 0x0300;
    if (zoneBottom != null) {
      osc.masterZoneBottom = zoneBottom.clamp(1, osc.masterZoneTop);
      midi.sendSysExRealtime(
        keyPrefix + 0x23,
        Kross2Protocol.oscMasterZoneBottomSysEx(gch, oscNumber: oscNumber, bottom: osc.masterZoneBottom),
      );
    }
    if (zoneTop != null) {
      osc.masterZoneTop = zoneTop.clamp(osc.masterZoneBottom, 127);
      midi.sendSysExRealtime(
        keyPrefix + 0x24,
        Kross2Protocol.oscMasterZoneTopSysEx(gch, oscNumber: oscNumber, top: osc.masterZoneTop),
      );
    }
    notifyListeners();
  }

  /// Program Pitch & Bend Range per OSC (`03 00 06` untuk OSC1 & `03 00 16` untuk OSC2).
  void updateOscProgramPitchBend({
    required int oscNumber,
    int? transpose,
    int? tune,
    int? jsBendUp,
    int? jsBendDown,
  }) {
    final gch = midi.globalChannel;
    final osc = oscNumber == 2 ? osc2 : osc1;
    final keyPrefix = oscNumber == 2 ? 0x1600 : 0x0600;
    if (transpose != null) {
      final v = transpose.clamp(-12, 12);
      osc.progTranspose = v;
      if (oscNumber == 1) _basicTranspose = v;
      midi.sendSysExRealtime(
        keyPrefix + 0x01,
        Kross2Protocol.oscProgramTransposeSysEx(gch, oscNumber: oscNumber, semitones: v),
      );
    }
    if (tune != null) {
      final v = tune.clamp(-50, 50);
      osc.progTune = v;
      if (oscNumber == 1) _basicTune = v;
      midi.sendSysExRealtime(
        keyPrefix + 0x02,
        Kross2Protocol.oscProgramTuneSysEx(gch, oscNumber: oscNumber, cents: v),
      );
    }
    if (jsBendUp != null) {
      final v = jsBendUp.clamp(-24, 24);
      osc.progJsBendUp = v;
      if (oscNumber == 1) _basicJsBendUp = v;
      midi.sendSysExRealtime(
        keyPrefix + 0x0F,
        Kross2Protocol.oscProgramJsBendUpSysEx(gch, oscNumber: oscNumber, semitones: v),
      );
    }
    if (jsBendDown != null) {
      final v = jsBendDown.clamp(-24, 24);
      osc.progJsBendDown = v;
      if (oscNumber == 1) _basicJsBendDown = v;
      midi.sendSysExRealtime(
        keyPrefix + 0x10,
        Kross2Protocol.oscProgramJsBendDownSysEx(gch, oscNumber: oscNumber, semitones: v),
      );
    }
    notifyListeners();
  }

  /// Pitch EG Parameter Change (`03 00 01 00 [subId]`) dengan history group `c5_pitcheg`.
  void updatePitchEgParam({
    required int paramIndex,
    required int value,
    bool realtime = true,
  }) {
    recordHistory('c5_pitcheg');
    final pkt = Kross2Protocol.pitchEgParamSysEx(
      midi.globalChannel,
      paramIndex: paramIndex,
      value: value,
    );
    if (realtime) {
      midi.sendSysExRealtime(0x3100 + paramIndex, pkt);
    } else {
      midi.sendSysEx(pkt);
    }
    notifyListeners();
  }

  void updateDrumTrack({
    int? patternNo, String? patternName, int? shift,
    String? triggerMode, bool? sync, bool? latch,
    bool? progPlay, int? progIndex, String? progName, int? progVolume, int? progDetune,
    int? keyBottom, int? keyTop, int? velBottom, int? velTop,
    String? busSelect, String? fxCtrlBus, int? send1, int? send2,
    int? ifxPatchIdx, String? ifxPatchTarget,
  }) {
    if (patternNo != null) _drumPatternNo = patternNo.clamp(0, 772);
    if (patternName != null) _drumPatternName = patternName;
    if (shift != null) _drumShift = shift.clamp(-24, 24);
    if (triggerMode != null) _drumTriggerMode = triggerMode;
    if (sync != null) _drumSync = sync;
    if (latch != null) _drumLatch = latch;
    if (progPlay != null) _drumProgPlay = progPlay;
    if (progIndex != null) _drumProgIndex = progIndex.clamp(0, 61);
    if (progName != null) _drumProgName = progName;
    if (progVolume != null) _drumProgVolume = progVolume.clamp(0, 127);
    if (progDetune != null) _drumProgDetune = progDetune.clamp(-1200, 1200);
    if (keyBottom != null) _drumKeyBottom = keyBottom.clamp(0, _drumKeyTop);
    if (keyTop != null) _drumKeyTop = keyTop.clamp(_drumKeyBottom, 127);
    if (velBottom != null) _drumVelBottom = velBottom.clamp(0, _drumVelTop);
    if (velTop != null) _drumVelTop = velTop.clamp(_drumVelBottom, 127);
    if (busSelect != null) _drumBusSelect = busSelect;
    if (fxCtrlBus != null) _drumFxCtrlBus = fxCtrlBus;
    if (send1 != null) _drumMfxSend1 = send1.clamp(0, 127);
    if (send2 != null) _drumMfxSend2 = send2.clamp(0, 127);
    if (ifxPatchIdx != null && ifxPatchTarget != null) {
      drumIfxPatch[ifxPatchIdx] = ifxPatchTarget;
    }
    notifyListeners();
  }

  // --- Generic Deep Param Commit ---
  void commitDeepParam({
    required int paramGroup,
    required int paramIndex,
    int subIndex = 0,
    required int value,
    int? ccFallback,
    String? historyGroup,
  }) {
    if (historyGroup != null) recordHistory(historyGroup);
    if (ccFallback != null) {
      midi.sendControlChange(midi.globalChannel, ccFallback, value.clamp(0, 127));
    } else {
      midi.sendRaw(Kross2Protocol.parameterChange(
        globalCh: midi.globalChannel,
        paramGroup: paramGroup,
        paramIndex: paramIndex,
        subIndex: subIndex,
        value: value,
      ));
    }
    notifyListeners();
  }

  /// Kirim Parameter Change pada Tab D. Filter (`03 00 02 00` untuk Filter 1, `03 00 12 00` untuk Filter 2).
  void commitFilterParam({
    required int filterNumber,
    required int paramIndex,
    required int value,
    bool realtime = true,
  }) {
    final pkt = Kross2MenuMapper.filterParamSysEx(
      midi.globalChannel,
      filterNumber: filterNumber,
      paramIndex: paramIndex,
      value: value,
    );
    if (realtime) {
      midi.sendSysExRealtime(((filterNumber == 2 ? 0x12 : 0x02) << 8) + paramIndex, pkt);
    } else {
      midi.sendSysEx(pkt);
    }
    notifyListeners();
  }

  /// Filter Routing (`03 00 07 00` / `03 00 17 00`, Index `00`).
  void commitFilterRouting({required int filterNumber, required String routing}) {
    final sec = filterNumber == 2 ? filter2 : filter1;
    sec.routing = routing;
    final idx = Kross2Catalog.filterRoutings.indexOf(routing);
    if (idx >= 0) {
      midi.sendSysEx(Kross2MenuMapper.filterRoutingSysEx(
        midi.globalChannel,
        filterNumber: filterNumber,
        routingIndex: idx,
      ));
    }
    notifyListeners();
  }

  /// Filter Common AMS (`03 00 07 00` / `03 00 17 00`, Index `01..04`: EG, LFO1, LFO2, Common LFO).
  void commitFilterCommon({
    required int filterNumber,
    required int paramIndex,
    required int value,
    bool realtime = false,
  }) {
    final pkt = Kross2MenuMapper.filterCommonSysEx(
      midi.globalChannel,
      filterNumber: filterNumber,
      paramIndex: paramIndex,
      value: value,
    );
    if (realtime) {
      midi.sendSysExRealtime(((filterNumber == 2 ? 0x17 : 0x07) << 8) + paramIndex, pkt);
    } else {
      midi.sendSysEx(pkt);
    }
    notifyListeners();
  }

  /// Filter 1 (`03 00 08/09 00`) & Filter 2 (`03 00 18/19 00`) Unit SysEx.
  void commitFilterUnit({
    required int filterNumber,
    bool isFilterB = false,
    required int paramIndex,
    required int value,
    bool realtime = true,
  }) {
    final pkt = Kross2MenuMapper.filterUnitSysEx(
      midi.globalChannel,
      filterNumber: filterNumber,
      isFilterB: isFilterB,
      paramIndex: paramIndex,
      value: value,
    );
    if (realtime) {
      final grpByte = (filterNumber == 2 ? 0x18 : 0x08) + (isFilterB ? 1 : 0);
      midi.sendSysExRealtime((grpByte << 8) + paramIndex, pkt);
    } else {
      midi.sendSysEx(pkt);
    }
    notifyListeners();
  }

  /// Filter 1 (`03 00 0B 00`) & Filter 2 (`03 00 1B 00`) Keyboard Track SysEx.
  void commitFilterKeyTrack({
    required int filterNumber,
    required int paramIndex,
    required int value,
    bool realtime = true,
  }) {
    final pkt = Kross2MenuMapper.filterKeyTrackSysEx(
      midi.globalChannel,
      filterNumber: filterNumber,
      paramIndex: paramIndex,
      value: value,
    );
    if (realtime) {
      midi.sendSysExRealtime(((filterNumber == 2 ? 0x1B : 0x0B) << 8) + paramIndex, pkt);
    } else {
      midi.sendSysEx(pkt);
    }
    notifyListeners();
  }

  /// Filter 1 (`03 00 0A 00`) & Filter 2 (`03 00 1A 00`) EG SysEx.
  void commitFilterEg({
    required int filterNumber,
    required int paramIndex,
    required int value,
    bool realtime = true,
  }) {
    final pkt = Kross2MenuMapper.filterEgSysEx(
      midi.globalChannel,
      filterNumber: filterNumber,
      paramIndex: paramIndex,
      value: value,
    );
    if (realtime) {
      midi.sendSysExRealtime(((filterNumber == 2 ? 0x1A : 0x0A) << 8) + paramIndex, pkt);
    } else {
      midi.sendSysEx(pkt);
    }
    notifyListeners();
  }

  /// Amp 1 (`03 00 0C 00`) & Amp 2 (`03 00 1C 00`) Level & Modulation SysEx.
  void commitAmpMod({
    required int ampNumber,
    required int paramIndex,
    required int value,
    bool realtime = true,
  }) {
    final pkt = Kross2MenuMapper.ampModSysEx(
      midi.globalChannel,
      ampNumber: ampNumber,
      paramIndex: paramIndex,
      value: value,
    );
    if (realtime) {
      midi.sendSysExRealtime(((ampNumber == 2 ? 0x1C : 0x0C) << 8) + paramIndex, pkt);
    } else {
      midi.sendSysEx(pkt);
    }
    notifyListeners();
  }

  /// Amp 1 (`03 00 0F 00`) & Amp 2 (`03 00 1F 00`) Pan / PanAMS / Pan Int SysEx.
  void commitAmpPan({
    required int ampNumber,
    required int paramIndex,
    required int value,
    bool realtime = true,
  }) {
    final pkt = Kross2MenuMapper.ampPanSysEx(
      midi.globalChannel,
      ampNumber: ampNumber,
      paramIndex: paramIndex,
      value: value,
    );
    if (realtime) {
      midi.sendSysExRealtime(((ampNumber == 2 ? 0x1F : 0x0F) << 8) + paramIndex, pkt);
    } else {
      midi.sendSysEx(pkt);
    }
    notifyListeners();
  }

  /// Amp 1 (`03 00 0E 00`) & Amp 2 (`03 00 1E 00`) Keyboard Track SysEx.
  void commitAmpKeyTrack({
    required int ampNumber,
    required int paramIndex,
    required int value,
    bool realtime = true,
  }) {
    final pkt = Kross2MenuMapper.ampKeyTrackSysEx(
      midi.globalChannel,
      ampNumber: ampNumber,
      paramIndex: paramIndex,
      value: value,
    );
    if (realtime) {
      midi.sendSysExRealtime(((ampNumber == 2 ? 0x1E : 0x0E) << 8) + paramIndex, pkt);
    } else {
      midi.sendSysEx(pkt);
    }
    notifyListeners();
  }

  /// LFO (`03 00 04/05/14/15/02 00`) SysEx Parameter Change.
  void commitLfoParam({
    required int lfoSlot,
    required int paramIndex,
    required int value,
    bool realtime = true,
  }) {
    final pkt = Kross2MenuMapper.lfoSysEx(
      midi.globalChannel,
      lfoSlot: lfoSlot,
      paramIndex: paramIndex,
      value: value,
    );
    if (realtime) {
      final grpByte = Kross2MenuMapper.lfoGroup4(lfoSlot)[2];
      midi.sendSysExRealtime((grpByte << 8) + paramIndex, pkt);
    } else {
      midi.sendSysEx(pkt);
    }
    notifyListeners();
  }
  void commitAmpEg({
    required int ampNumber,
    required int paramIndex,
    required int value,
    bool realtime = true,
  }) {
    final pkt = Kross2MenuMapper.ampEgSysEx(
      midi.globalChannel,
      ampNumber: ampNumber,
      paramIndex: paramIndex,
      value: value,
    );
    if (realtime) {
      midi.sendSysExRealtime(((ampNumber == 2 ? 0x1D : 0x0D) << 8) + paramIndex, pkt);
    } else {
      midi.sendSysEx(pkt);
    }
    notifyListeners();
  }

  void updateCommonKeyTrack({int? low, int? high, int? centerNote}) {
    if (low != null) _commonKeyTrackLow = low.clamp(-99, 99);
    if (high != null) _commonKeyTrackHigh = high.clamp(-99, 99);
    if (centerNote != null) _commonKeyTrackCenterNote = centerNote.clamp(0, 127);
    notifyListeners();
  }

  /// AMS Mixer (`03 00 10 00` = Mix1/OSC1, `03 00 20 00` = OSC2, `03 00 11 00` = Mix2).
  void commitAmsMixerParam({
    required int mixerSlot,
    required int paramIndex,
    required int value,
    bool realtime = true,
  }) {
    final pkt = Kross2MenuMapper.amsMixerSysEx(
      midi.globalChannel,
      mixerSlot: mixerSlot,
      paramIndex: paramIndex,
      value: value,
    );
    if (realtime) {
      final grpByte = Kross2MenuMapper.amsMixerGroup4(mixerSlot)[2];
      midi.sendSysExRealtime((grpByte << 8) + paramIndex, pkt);
    } else {
      midi.sendSysEx(pkt);
    }
    notifyListeners();
  }

  /// Common Keyboard Track 1 (`03 00 12 00`) & 2 (`03 00 22 00`).
  void commitCommonKeyTrackParam({
    required int ktNumber,
    required int paramIndex,
    required int value,
    bool realtime = true,
  }) {
    final pkt = Kross2MenuMapper.commonKeyTrackSysEx(
      midi.globalChannel,
      ktNumber: ktNumber,
      paramIndex: paramIndex,
      value: value,
    );
    if (realtime) {
      midi.sendSysExRealtime(((ktNumber == 2 ? 0x22 : 0x12) << 8) + paramIndex, pkt);
    } else {
      midi.sendSysEx(pkt);
    }
    notifyListeners();
  }

  void updateStepSeq({
    bool? run, int? length, int? swing, String? resolution,
    int? accent, int? gate, String? bus,
  }) {
    if (run != null) _stepSeqRun = run;
    if (length != null) _stepSeqLength = length.clamp(1, 64);
    if (swing != null) _stepSeqSwing = swing.clamp(-100, 100);
    if (resolution != null) _stepSeqResolution = resolution;
    if (accent != null) _stepSeqAccentLevel = accent.clamp(0, 127);
    if (gate != null) _stepSeqGateTime = gate.clamp(0, 127);
    if (bus != null) _stepSeqBus = bus;
    notifyListeners();
  }

  void toggleStepSeqCell(int row, int col) {
    _stepSeqGrid[row][col] = !_stepSeqGrid[row][col];
    notifyListeners();
  }

  StepSeqData stepSeqFor({required bool isCombi}) => isCombi ? combiStepSeq : progStepSeq;
  bool get stepSeqHardwareRunning => _stepSeqHardwareRunning;
  Set<int> get stepSeqActiveRxTones => Set.unmodifiable(_stepSeqActiveRxTones);

  /// Channel MIDI 0-based (0..15) untuk output Drum / Step Sequencer (default Ch 10 / index 9).
  int get stepSeqMidiOutChannel {
    final opt = combiDrumTrack.midiOutCh;
    if (opt == 'Global Channel') return midi.globalChannel.clamp(0, 15);
    if (opt == '1G') return 0;
    final parsed = int.tryParse(opt);
    if (parsed != null && parsed >= 1 && parsed <= 16) return parsed - 1;
    return 9;
  }

  /// Kirim Note On real-time + Note Off otomatis setelah [durationMs] (~60 ms) ke Korg Kross 2.
  void sendStepSeqNoteHit({
    required int note,
    required int velocity,
    int? midiChannelZeroBased,
    int durationMs = 60,
  }) {
    final ch = (midiChannelZeroBased ?? stepSeqMidiOutChannel).clamp(0, 15);
    final safeNote = note.clamp(0, 127);
    final safeVel = velocity.clamp(1, 127);
    midi.sendNoteOn(ch, safeNote, safeVel);
    late final Timer offTimer;
    offTimer = Timer(Duration(milliseconds: durationMs.clamp(20, 400)), () {
      _stepSeqNoteOffTimers.remove(offTimer);
      if (!_isDisposed) {
        midi.sendNoteOff(ch, safeNote);
      }
    });
    _stepSeqNoteOffTimers.add(offTimer);
  }

  /// Hentikan semua Note Off tertunda dan kirim `CC#123` (All Notes Off) agar tidak ada nada menggantung.
  void sendStepSeqAllNotesOff({int? midiChannelZeroBased}) {
    for (final t in _stepSeqNoteOffTimers) {
      t.cancel();
    }
    _stepSeqNoteOffTimers.clear();
    final ch = (midiChannelZeroBased ?? stepSeqMidiOutChannel).clamp(0, 15);
    midi.sendAllNotesOff(ch);
  }

  void _armStepSeqHardwareRunningTimeout() {
    _stepSeqHwTimeoutTimer?.cancel();
    _stepSeqHwTimeoutTimer = Timer(const Duration(milliseconds: 800), () {
      if (_isDisposed) return;
      _stepSeqHardwareRunning = false;
      _stepSeqActiveRxTones.clear();
      for (final t in _stepSeqRxToneTimers.values) {
        t.cancel();
      }
      _stepSeqRxToneTimers.clear();
      notifyListeners();
    });
  }

  void _pulseStepSeqRxNote(int note) {
    final activeData = _mode == 'COMBI' ? combiStepSeq : progStepSeq;
    bool matched = false;
    for (int i = 0; i < activeData.tones.length; i++) {
      if (StepSeqCatalog.noteForInstrumentLabel(activeData.tones[i].instrumentLabel) == note) {
        matched = true;
        _stepSeqActiveRxTones.add(i);
        _stepSeqRxToneTimers[i]?.cancel();
        _stepSeqRxToneTimers[i] = Timer(const Duration(milliseconds: 180), () {
          _stepSeqRxToneTimers.remove(i);
          if (!_isDisposed && _stepSeqActiveRxTones.remove(i)) {
            notifyListeners();
          }
        });
      }
    }
    if (matched) notifyListeners();
  }

  void _detectStepSeqHardwareActivity(Uint8List data) {
    if (data.isEmpty) return;
    final status = data[0];
    // MIDI Realtime Start (0xFA) / Stop (0xFC) / Clock (0xF8)
    if (status == 0xFA) {
      _stepSeqHardwareRunning = true;
      _armStepSeqHardwareRunningTimeout();
      notifyListeners();
      return;
    }
    if (status == 0xFC) {
      _stepSeqHwTimeoutTimer?.cancel();
      _stepSeqHardwareRunning = false;
      _stepSeqActiveRxTones.clear();
      for (final t in _stepSeqRxToneTimers.values) {
        t.cancel();
      }
      _stepSeqRxToneTimers.clear();
      notifyListeners();
      return;
    }
    if (status == 0xF8) {
      if (_stepSeqHardwareRunning) {
        _armStepSeqHardwareRunningTimeout();
      }
      return;
    }
    // MIDI Note On (0x90..0x9F dengan velocity > 0)
    final msgType = status & 0xF0;
    if (msgType == 0x90 && data.length >= 3 && data[2] > 0) {
      final ch = status & 0x0F;
      final note = data[1] & 0x7F;
      final drumCh = stepSeqMidiOutChannel;
      final t16Ch = (combiTimbres.length >= 16 ? combiTimbres[15].midiChannel - 1 : 9).clamp(0, 15);
      final activeData = _mode == 'COMBI' ? combiStepSeq : progStepSeq;
      final matchesAnyToneNote = activeData.tones.any(
        (t) => StepSeqCatalog.noteForInstrumentLabel(t.instrumentLabel) == note,
      );
      if (ch == drumCh || ch == 9 || ch == t16Ch || matchesAnyToneNote) {
        final changed = !_stepSeqHardwareRunning;
        _stepSeqHardwareRunning = true;
        _armStepSeqHardwareRunningTimeout();
        _pulseStepSeqRxNote(note);
        if (changed) notifyListeners();
      }
    }
  }

  void notifyStepSeqChanged({
    required bool isCombi,
    bool sendPlayToggle = false,
    bool sendProgram = false,
    bool sendVolume = false,
    bool sendPan = false,
    bool sendDetune = false,
    bool sendBus1 = false,
    bool sendResolution = false,
    bool sendLength = false,
    bool sendStepsPerBeat = false,
    bool sendModVelocity = false,
    bool sendModSwing = false,
    bool sendModAccent = false,
    int? sendToneInstrumentIdx,
    int? sendToneGroupIdx,
    int? sendToneMuteIdx,
    int? sendToneSoloIdx,
    Iterable<int>? sendStepBitmaskSteps,
    bool sendAllActiveBitmasks = false,
  }) {
    final data = stepSeqFor(isCombi: isCombi);
    _stepSeqRun = data.running;
    _stepSeqLength = data.activeStepCount;
    _stepSeqSwing = data.swing;
    _stepSeqResolution = data.resolution;
    _stepSeqAccentLevel = data.accent;
    _stepSeqBus = data.bus1;
    _stepSeqMixPlay = data.play;
    _stepSeqLevel = data.volume;

    final gch = midi.globalChannel;
    if (isCombi) {
      // Sinkronkan juga ke Timbre 16 (Grup 00 00 18 00) yang menjadi engine Step Sequencer Combi
      if (combiTimbres.length >= 16) {
        combiTimbres[15].muted = !data.play;
        combiTimbres[15].volume = data.volume.clamp(0, 127);
        combiTimbres[15].pan = data.pan.clamp(0, 127);
      }
      if (sendPlayToggle) {
        midi.sendRaw(Kross2Protocol.combiStepSeqMuteSysEx(gch, play: data.play));
      }
      if (sendProgram) {
        final kitIdx = StepSeqCatalog.gmKitIndexForProgram(data.program);
        midi.sendRaw(Kross2Protocol.combiStepSeqProgramSysEx(
          gch,
          StepSeqCatalog.gmKitProgramNumberBase + kitIdx,
        ));
      }
      if (sendVolume) {
        midi.sendSysExRealtime(
          0x1802,
          Kross2Protocol.combiStepSeqVolumeSysEx(gch, data.volume),
        );
      }
      if (sendPan) {
        midi.sendSysExRealtime(
          0x1801,
          Kross2Protocol.combiStepSeqPanSysEx(gch, data.pan),
        );
      }
      if (sendResolution) {
        final idx = StepSeqCatalog.resolutions.indexOf(data.resolution);
        midi.sendRaw(Kross2Protocol.combiStepSeqResolutionSysEx(gch, idx < 0 ? 3 : idx));
      }
      if (sendLength) {
        midi.sendSysExRealtime(
          0x0801,
          Kross2Protocol.combiStepSeqLengthSysEx(gch, data.length),
        );
      }
      if (sendStepsPerBeat) {
        final idx = StepSeqCatalog.stepsPerBeatOptions.indexOf(data.stepsPerBeat);
        midi.sendRaw(Kross2Protocol.combiStepSeqStepsPerBeatSysEx(gch, idx < 0 ? 2 : idx));
      }
      if (sendModVelocity) {
        midi.sendSysExRealtime(
          0x0601,
          Kross2Protocol.combiStepSeqModVelocitySysEx(gch, data.velocity),
        );
      }
      if (sendModSwing) {
        midi.sendSysExRealtime(
          0x0602,
          Kross2Protocol.combiStepSeqModSwingSysEx(gch, data.swing),
        );
      }
      if (sendModAccent) {
        midi.sendSysExRealtime(
          0x0603,
          Kross2Protocol.combiStepSeqModAccentSysEx(gch, data.accent),
        );
      }
      if (sendToneInstrumentIdx != null &&
          sendToneInstrumentIdx >= 0 &&
          sendToneInstrumentIdx < data.tones.length) {
        final note = StepSeqCatalog.noteForInstrumentLabel(data.tones[sendToneInstrumentIdx].instrumentLabel);
        midi.sendRaw(Kross2Protocol.combiStepSeqToneInstrumentSysEx(gch, sendToneInstrumentIdx, note));
      }
      if (sendToneGroupIdx != null &&
          sendToneGroupIdx >= 0 &&
          sendToneGroupIdx < data.tones.length) {
        final grp = data.tones[sendToneGroupIdx].group;
        final grpIdx = grp == 'ALL' ? 0 : 1;
        midi.sendRaw(Kross2Protocol.combiStepSeqToneGroupSysEx(gch, sendToneGroupIdx, grpIdx));
      }
      if (sendAllActiveBitmasks) {
        final total = data.activeStepCount.clamp(1, 64);
        for (int s = 0; s < total; s++) {
          midi.sendSysExRealtime(
            0x081B + s,
            Kross2Protocol.combiStepSeqStepBitmaskSysEx(gch, s, data.stepBitmask(s)),
            bypassThrottle: true,
          );
        }
      } else if (sendStepBitmaskSteps != null) {
        final seen = <int>{};
        for (final rawStep in sendStepBitmaskSteps) {
          final s = rawStep.clamp(0, 63);
          if (!seen.add(s)) continue;
          midi.sendSysExRealtime(
            0x081B + s,
            Kross2Protocol.combiStepSeqStepBitmaskSysEx(gch, s, data.stepBitmask(s)),
            bypassThrottle: true,
          );
        }
      }
    } else {
      // PROG H. STEP SEQ — Verified Hardware Sniffing (semua 18-byte 0x41, modeByte 0x02)
      if (sendPlayToggle) {
        midi.sendRaw(Kross2Protocol.progStepSeqMuteSysEx(gch, play: data.play));
      }
      if (sendProgram) {
        final kitIdx = StepSeqCatalog.gmKitIndexForProgram(data.program);
        midi.sendRaw(Kross2Protocol.progStepSeqProgramSysEx(
          gch,
          StepSeqCatalog.gmKitProgramNumberBase + kitIdx,
        ));
      }
      if (sendVolume) {
        midi.sendSysExRealtime(
          0x2901,
          Kross2Protocol.progStepSeqVolumeSysEx(gch, data.volume),
        );
      }
      if (sendDetune) {
        midi.sendSysExRealtime(
          0x2903,
          Kross2Protocol.progStepSeqDetuneSysEx(gch, data.detune),
        );
      }
      if (sendBus1) {
        final busIdx = StepSeqCatalog.busOptions.indexOf(data.bus1);
        midi.sendRaw(Kross2Protocol.progStepSeqBus1SysEx(gch, busIdx < 0 ? 0 : busIdx));
      }
      if (sendResolution) {
        final idx = StepSeqCatalog.resolutions.indexOf(data.resolution);
        midi.sendRaw(Kross2Protocol.progStepSeqResolutionSysEx(gch, idx < 0 ? 3 : idx));
      }
      if (sendLength) {
        midi.sendSysExRealtime(
          0x2501,
          Kross2Protocol.progStepSeqLengthSysEx(gch, data.length),
        );
      }
      if (sendStepsPerBeat) {
        final idx = StepSeqCatalog.stepsPerBeatOptions.indexOf(data.stepsPerBeat);
        midi.sendRaw(Kross2Protocol.progStepSeqStepsPerBeatSysEx(gch, idx < 0 ? 2 : idx));
      }
      if (sendModVelocity) {
        midi.sendSysExRealtime(
          0x2301,
          Kross2Protocol.progStepSeqModVelocitySysEx(gch, data.velocity),
        );
      }
      if (sendModSwing) {
        midi.sendSysExRealtime(
          0x2302,
          Kross2Protocol.progStepSeqModSwingSysEx(gch, data.swing),
        );
      }
      if (sendModAccent) {
        midi.sendSysExRealtime(
          0x2303,
          Kross2Protocol.progStepSeqModAccentSysEx(gch, data.accent),
        );
      }
      if (sendToneInstrumentIdx != null &&
          sendToneInstrumentIdx >= 0 &&
          sendToneInstrumentIdx < data.tones.length) {
        final note = StepSeqCatalog.noteForInstrumentLabel(data.tones[sendToneInstrumentIdx].instrumentLabel);
        midi.sendRaw(Kross2Protocol.progStepSeqToneInstrumentSysEx(gch, sendToneInstrumentIdx, note));
      }
      if (sendToneGroupIdx != null &&
          sendToneGroupIdx >= 0 &&
          sendToneGroupIdx < data.tones.length) {
        final grp = data.tones[sendToneGroupIdx].group;
        final grpIdx = grp == 'ALL' ? 0 : 1;
        midi.sendRaw(Kross2Protocol.progStepSeqToneGroupSysEx(gch, sendToneGroupIdx, grpIdx));
      }
      if (sendToneMuteIdx != null &&
          sendToneMuteIdx >= 0 &&
          sendToneMuteIdx < data.tones.length) {
        midi.sendRaw(Kross2Protocol.progStepSeqMuteSysEx(gch, play: !data.tones[sendToneMuteIdx].muted));
      }
      if (sendToneSoloIdx != null &&
          sendToneSoloIdx >= 0 &&
          sendToneSoloIdx < data.tones.length) {
        midi.sendRaw(Kross2Protocol.progStepSeqSoloSysEx(gch, data.tones[sendToneSoloIdx].solo));
      }
      if (sendAllActiveBitmasks) {
        final total = data.activeStepCount.clamp(1, 64);
        for (int s = 0; s < total; s++) {
          midi.sendSysExRealtime(
            0x251B + s,
            Kross2Protocol.progStepSeqStepBitmaskSysEx(gch, s, data.stepBitmask(s)),
            bypassThrottle: true,
          );
        }
      } else if (sendStepBitmaskSteps != null) {
        final seen = <int>{};
        for (final rawStep in sendStepBitmaskSteps) {
          final s = rawStep.clamp(0, 63);
          if (!seen.add(s)) continue;
          midi.sendSysExRealtime(
            0x251B + s,
            Kross2Protocol.progStepSeqStepBitmaskSysEx(gch, s, data.stepBitmask(s)),
            bypassThrottle: true,
          );
        }
      }
    }
    notifyListeners();
  }

  /// Kirim trigger MIDI ke 16 Sample Pad Korg Kross 2 (`padNumber` 1..16 -> MIDI note `36..51` pada Ch aktif).
  void sendStepSeqPadTrigger({
    required int padNumber,
    required int velocity,
    int durationMs = 60,
  }) {
    final pad = padNumber.clamp(1, 16);
    final note = (35 + pad).clamp(36, 51);
    sendStepSeqNoteHit(note: note, velocity: velocity, durationMs: durationMs);
  }

  void updateProgFxBusSend({
    String? busSelect,
    String? fxCtrlBus,
    bool? useDrumKitSetting,
    int? osc1Send1,
    int? osc1Send2,
    int? osc2Send1,
    int? osc2Send2,
  }) {
    final ch = midi.globalChannel;
    if (busSelect != null && ProgFxRoutingSchema.progBusSelectWithDKitOptions.contains(busSelect)) {
      _progBusSelect = busSelect;
      if (busSelect == 'DKit') {
        _progUseDrumKitSetting = true;
        midi.sendSysEx(Kross2Protocol.progFxUseDrumKitSysEx(ch, true));
      } else {
        midi.sendSysEx(Kross2Protocol.progFxBusSelectSysEx(
          ch,
          ProgFxRoutingSchema.busSelectOptions.indexOf(busSelect),
        ));
      }
    }
    if (fxCtrlBus != null && ProgFxRoutingSchema.fxCtrlBusOptions.contains(fxCtrlBus)) {
      _progFxCtrlBus = fxCtrlBus;
      midi.sendSysEx(Kross2Protocol.progFxCtrlBusSysEx(
        ch,
        ProgFxRoutingSchema.fxCtrlBusOptions.indexOf(fxCtrlBus),
      ));
    }
    if (useDrumKitSetting != null && (isDrumsProgramActive || _progBusSelect == 'DKit')) {
      _progUseDrumKitSetting = useDrumKitSetting;
      midi.sendSysEx(Kross2Protocol.progFxUseDrumKitSysEx(ch, useDrumKitSetting));
    }
    if (osc1Send1 != null) {
      _osc1SendToMfx1 = osc1Send1.clamp(0, 127);
      midi.sendSysEx(Kross2Protocol.progOscSend1SysEx(ch, oscNumber: 1, value: _osc1SendToMfx1));
    }
    if (osc1Send2 != null) {
      _osc1SendToMfx2 = osc1Send2.clamp(0, 127);
      midi.sendSysEx(Kross2Protocol.progOscSend2SysEx(ch, oscNumber: 1, value: _osc1SendToMfx2));
    }
    if (osc2Send1 != null) {
      _osc2SendToMfx1 = osc2Send1.clamp(0, 127);
      midi.sendSysEx(Kross2Protocol.progOscSend1SysEx(ch, oscNumber: 2, value: _osc2SendToMfx1));
    }
    if (osc2Send2 != null) {
      _osc2SendToMfx2 = osc2Send2.clamp(0, 127);
      midi.sendSysEx(Kross2Protocol.progOscSend2SysEx(ch, oscNumber: 2, value: _osc2SendToMfx2));
    }
    notifyListeners();
  }

  /// Ubah destinasi `DKit IFX Patch` (`IFX1`–`IFX5` -> `L/R`, `IFX1`–`IFX5`, `Off`) di mode PROG.
  void updateProgDkitIfxPatch(int slotIndex, String target) {
    if (slotIndex < 0 || slotIndex >= 5) return;
    if (!ProgFxRoutingSchema.dkitIfxPatchOptions.contains(target)) return;
    progDkitIfxPatch[slotIndex] = target;
    notifyListeners();
  }

  void setIfxCategoryFilter(int index, String category) {
    if (index < 0 || index >= _ifxCategoryFilters.length) return;
    final allowDouble = ProgFxRoutingSchema.canIfxUseDoubleSize(index + 1);
    final allowedCats = Kross2Catalog.categoriesForSlot(
      allowDoubleSize: allowDouble,
      slotName: 'IFX${index + 1}',
    );
    if (!allowedCats.contains(category)) return;
    _ifxCategoryFilters[index] = category;
    notifyListeners();
  }

  void setMfxCategoryFilter(int index, String category) {
    if (index < 0 || index >= _mfxCategoryFilters.length) return;
    final allowDouble = index == 0
        ? ProgFxRoutingSchema.mfx1DoubleSizeAllowed
        : ProgFxRoutingSchema.mfx2DoubleSizeAllowed;
    final allowedCats = Kross2Catalog.categoriesForSlot(
      allowDoubleSize: allowDouble,
      slotName: 'MFX${index + 1}',
    );
    if (!allowedCats.contains(category)) return;
    _mfxCategoryFilters[index] = category;
    notifyListeners();
  }

  /// ID parameter unik untuk sistem **Custom MIDI & SysEx Learn (`ASSIGN`)** pada `F. IFX` & `G. MFX`.
  static String fxDynamicParamId({
    required bool isCombi,
    required bool isMfx,
    required int slotIndex,
    required int paramIndex,
  }) =>
      '${isCombi ? "combi" : "prog"}.${isMfx ? "mfx" : "ifx"}${slotIndex + 1}.param.$paramIndex';

  static String fxSlotFieldParamId({
    required bool isCombi,
    required bool isMfx,
    required int slotIndex,
    required String field,
  }) =>
      '${isCombi ? "combi" : "prog"}.${isMfx ? "mfx" : "ifx"}${slotIndex + 1}.$field';

  /// Terapkan nilai RX hasil pencocokan [CustomMappingService] langsung ke parameter IFX/MFX terkait.
  bool _applyCustomMappedRx(String paramId, int value) {
    final dyn = RegExp(r'^(combi|prog)\.(ifx|mfx)([1-5])\.param\.(\d+)$').firstMatch(paramId);
    if (dyn != null) {
      final isMfx = dyn.group(2) == 'mfx';
      final slotIdx = int.parse(dyn.group(3)!) - 1;
      final paramIdx = int.parse(dyn.group(4)!);
      final slots = isMfx ? mfxSlots : ifxSlots;
      if (slotIdx >= 0 && slotIdx < slots.length) {
        _applyDynamicFxParamRx(slots[slotIdx], paramIdx, value);
        return true;
      }
      return false;
    }

    final fld = RegExp(r'^(combi|prog)\.(ifx|mfx)([1-5])\.([a-zA-Z0-9_]+)$').firstMatch(paramId);
    if (fld != null) {
      final isMfx = fld.group(2) == 'mfx';
      final slotIdx = int.parse(fld.group(3)!) - 1;
      final field = fld.group(4)!;
      if (isMfx) {
        if (field == 'chainLevel') {
          _mfxChainLevel = value.clamp(0, 127);
          return true;
        }
        if (slotIdx >= 0 && slotIdx < mfxSlots.length && field == 'return') {
          mfxSlots[slotIdx] = mfxSlots[slotIdx].copyWith(returnLevel: value.clamp(0, 127));
          return true;
        }
      } else if (slotIdx >= 0 && slotIdx < ifxSlots.length) {
        final cur = ifxSlots[slotIdx];
        switch (field) {
          case 'pan':
            ifxSlots[slotIdx] = cur.copyWith(pan: value.clamp(0, 127));
            return true;
          case 'send1':
            ifxSlots[slotIdx] = cur.copyWith(send1: value.clamp(0, 127));
            return true;
          case 'send2':
            ifxSlots[slotIdx] = cur.copyWith(send2: value.clamp(0, 127));
            return true;
        }
      }
    }
    return false;
  }

  void updateIfx(int index, Kross2EffectSlot updated, {bool? isCombi}) {
    if (index < 0 || index >= ifxSlots.length) return;
    if (isIfxSlotDisabledByDoubleSize(index)) return;

    final prev = ifxSlots[index];
    final allowDouble = ProgFxRoutingSchema.canIfxUseDoubleSize(index + 1);
    int nextTypeId = updated.effectTypeId.clamp(0, Kross2Catalog.ifxMfxEffects.length - 1);
    // Blokir efek S64..S120 (tidak didukung/feedback di IFX) dan Double Size pada IFX5
    if (!Kross2Catalog.isSupportedOnIfx(nextTypeId)) {
      nextTypeId = Kross2Catalog.isSupportedOnIfx(prev.effectTypeId) ? prev.effectTypeId : 0;
    }
    if (!allowDouble && Kross2Catalog.isDoubleSizeEffect(nextTypeId)) {
      nextTypeId = Kross2Catalog.isDoubleSizeEffect(prev.effectTypeId) ? 0 : prev.effectTypeId;
    }

    final validTargets = ProgFxRoutingSchema.chainToTargetsFor(index + 1);
    final bool normalizedChainNext = validTargets.isEmpty ? false : updated.chainNext;
    final int normalizedChainTo = validTargets.isEmpty
        ? 0
        : (validTargets.contains(updated.chainTo) ? updated.chainTo : validTargets.first);

    final normalizedControlCh = Kross2EffectSlot.combiControlChOptions.contains(updated.controlCh)
        ? updated.controlCh
        : prev.controlCh;

    final normalized = updated.copyWith(
      effectTypeId: nextTypeId,
      chainNext: normalizedChainNext,
      chainTo: normalizedChainTo,
      pan: updated.pan.clamp(0, 127),
      busSelect: ProgFxRoutingSchema.postIfxBusOptions.contains(updated.busSelect)
          ? updated.busSelect
          : 'L/R',
      fxControlBus: ProgFxRoutingSchema.fxCtrlBusOptions.contains(updated.fxControlBus)
          ? updated.fxControlBus
          : 'Off',
      controlCh: normalizedControlCh,
      send1: updated.send1.clamp(0, 127),
      send2: updated.send2.clamp(0, 127),
    );

    ifxSlots[index] = normalized;

    // Validasi Double Size: jika IFX1–IFX4 memilih Double Size, otomatis disable slot tepat di bawahnya (IFX+1)
    if (index < 4 && Kross2Catalog.isDoubleSizeEffect(nextTypeId)) {
      final nextSlot = ifxSlots[index + 1];
      final resetType = Kross2Catalog.isDoubleSizeEffect(nextSlot.effectTypeId) ? 0 : nextSlot.effectTypeId;
      ifxSlots[index + 1] = nextSlot.copyWith(
        enabled: false,
        chainNext: false,
        effectTypeId: resetType,
      );
      if (resetType != nextSlot.effectTypeId) {
        _resetSlotEffectBinding(nextSlot.slot, resetType);
      }
    }

    if (nextTypeId != prev.effectTypeId) {
      _resetSlotEffectBinding(normalized.slot, nextTypeId);
    }

    // Kirim paket SysEx 41:18B persis per slot:
    // - PROG: Grup `02 00 0A 00`
    // - COMBI: Grup `00 00 19 00` (+ Control Ch di Index `2F..33`)
    final ch = midi.globalChannel;
    final combiCtx = isCombi ?? (_mode == 'COMBI');
    if (normalized.effectTypeId != prev.effectTypeId) {
      midi.sendSysEx(Kross2Protocol.ifxEffectSelectSysEx(ch, index, normalized.effectTypeId, isCombi: combiCtx));
    }
    if (normalized.enabled != prev.enabled) {
      midi.sendSysEx(Kross2Protocol.ifxOnOffSysEx(ch, index, normalized.enabled, isCombi: combiCtx));
    }
    if (normalized.pan != prev.pan && !normalized.chainNext) {
      final pid = fxSlotFieldParamId(isCombi: combiCtx, isMfx: false, slotIndex: index, field: 'pan');
      if (!midi.sendCustomMappedParam(pid, normalized.pan)) {
        midi.sendSysEx(Kross2Protocol.ifxPanSysEx(ch, index, normalized.pan, isCombi: combiCtx));
      }
    }
    if (normalized.busSelect != prev.busSelect) {
      midi.sendSysEx(Kross2Protocol.ifxBusSysEx(
        ch,
        index,
        ProgFxRoutingSchema.postIfxBusOptions.indexOf(normalized.busSelect),
        isCombi: combiCtx,
      ));
    }
    if (normalized.send1 != prev.send1 && !normalized.chainNext) {
      final pid = fxSlotFieldParamId(isCombi: combiCtx, isMfx: false, slotIndex: index, field: 'send1');
      if (!midi.sendCustomMappedParam(pid, normalized.send1)) {
        midi.sendSysEx(Kross2Protocol.ifxSend1SysEx(ch, index, normalized.send1, isCombi: combiCtx));
      }
    }
    if (normalized.send2 != prev.send2 && !normalized.chainNext) {
      final pid = fxSlotFieldParamId(isCombi: combiCtx, isMfx: false, slotIndex: index, field: 'send2');
      if (!midi.sendCustomMappedParam(pid, normalized.send2)) {
        midi.sendSysEx(Kross2Protocol.ifxSend2SysEx(ch, index, normalized.send2, isCombi: combiCtx));
      }
    }
    if (normalized.fxControlBus != prev.fxControlBus) {
      midi.sendSysEx(Kross2Protocol.ifxFxCtrlBusSysEx(
        ch,
        index,
        ProgFxRoutingSchema.fxCtrlBusOptions.indexOf(normalized.fxControlBus),
        isCombi: combiCtx,
      ));
    }
    if (normalized.controlCh != prev.controlCh) {
      final ctrlChIdx = Kross2EffectSlot.combiControlChOptions.indexOf(normalized.controlCh);
      if (ctrlChIdx >= 0) {
        midi.sendSysEx(Kross2Protocol.combiIfxControlChSysEx(ch, index, ctrlChIdx));
      }
    }
    if (index < 4 && normalized.chainNext != prev.chainNext) {
      midi.sendSysEx(Kross2Protocol.ifxChainOnOffSysEx(ch, index, normalized.chainNext, isCombi: combiCtx));
    }
    if (index < 3 && normalized.chainTo != prev.chainTo) {
      final relIdx = validTargets.indexOf(normalized.chainTo);
      if (relIdx >= 0) {
        midi.sendSysEx(Kross2Protocol.ifxChainToSysEx(ch, index, relIdx, isCombi: combiCtx));
      }
    }
    notifyListeners();
  }

  void toggleIfxAll(bool enabled) {
    _ifxAllOn = enabled;
    midi.sendControlChange(midi.globalChannel, Kross2Protocol.ccIfxAllOnOff, enabled ? 127 : 0);
    notifyListeners();
  }

  void updateMfx(int index, Kross2EffectSlot updated, {bool? isCombi}) {
    if (index < 0 || index >= mfxSlots.length) return;
    if (index == 1 && isMfx2DisabledByDoubleSize) return;

    final prev = mfxSlots[index];
    final slotName = prev.slot;
    final allowDouble = index == 0
        ? ProgFxRoutingSchema.mfx1DoubleSizeAllowed
        : ProgFxRoutingSchema.mfx2DoubleSizeAllowed;
    int nextTypeId = updated.effectTypeId.clamp(0, Kross2Catalog.ifxMfxEffects.length - 1);
    // Validasi aturan slot hardware KROSS 2:
    // - MFX1: 000, S01..S87, D00..D13 (tolak S88..S120)
    // - MFX2: 000, S01..S120 (tolak Double Size D00..D13)
    if (!Kross2Catalog.isEffectAllowedForSlot(slotName, nextTypeId) ||
        (!allowDouble && Kross2Catalog.isDoubleSizeEffect(nextTypeId))) {
      nextTypeId = Kross2Catalog.isEffectAllowedForSlot(slotName, prev.effectTypeId)
          ? prev.effectTypeId
          : 0;
    }

    final normalized = updated.copyWith(
      effectTypeId: nextTypeId,
      returnLevel: updated.returnLevel.clamp(0, 127),
      send1: updated.send1.clamp(0, 127),
      send2: updated.send2.clamp(0, 127),
    );
    mfxSlots[index] = normalized;

    // Validasi Double Size: jika MFX1 menggunakan Double Size, otomatis disable MFX2 & Master FX Chain
    if (index == 0 && Kross2Catalog.isDoubleSizeEffect(nextTypeId)) {
      mfxSlots[1] = mfxSlots[1].copyWith(enabled: false);
      _mfxChainOn = false;
    }

    if (nextTypeId != prev.effectTypeId) {
      _resetSlotEffectBinding(normalized.slot, nextTypeId);
    }

    // Kirim paket SysEx 41:18B persis hasil hardware sniffing (Grup 02 00 10 00)
    final ch = midi.globalChannel;
    if (normalized.effectTypeId != prev.effectTypeId) {
      midi.sendSysEx(Kross2Protocol.mfxEffectSelectSysEx(ch, index, normalized.effectTypeId));
    }
    if (normalized.enabled != prev.enabled) {
      midi.sendSysEx(Kross2Protocol.mfxOnOffSysEx(ch, index, normalized.enabled));
    }
    if (normalized.returnLevel != prev.returnLevel) {
      final pid = fxSlotFieldParamId(
        isCombi: isCombi ?? (_mode == 'COMBI'),
        isMfx: true,
        slotIndex: index,
        field: 'return',
      );
      if (!midi.sendCustomMappedParam(pid, normalized.returnLevel)) {
        midi.sendSysEx(Kross2Protocol.mfxReturnSysEx(ch, index, normalized.returnLevel));
      }
    }
    notifyListeners();
  }

  void updateMfxChain({bool? chainOn, int? chainLevel, bool? isCombi}) {
    if (isMfx2DisabledByDoubleSize) {
      _mfxChainOn = false;
      notifyListeners();
      return;
    }
    final ch = midi.globalChannel;
    if (chainOn != null) {
      _mfxChainOn = chainOn;
      midi.sendSysEx(Kross2Protocol.mfxChainOnOffSysEx(ch, _mfxChainOn));
    }
    if (chainLevel != null) {
      _mfxChainLevel = chainLevel.clamp(0, 127);
      final pid = fxSlotFieldParamId(
        isCombi: isCombi ?? (_mode == 'COMBI'),
        isMfx: true,
        slotIndex: 0,
        field: 'chainLevel',
      );
      if (!midi.sendCustomMappedParam(pid, _mfxChainLevel)) {
        midi.sendSysEx(Kross2Protocol.mfxChainLevelSysEx(ch, _mfxChainLevel));
      }
    }
    notifyListeners();
  }

  void updateFxParam({
    required String slotName,
    required bool isMfx,
    required int slotIndex,
    required int effectTypeId,
    required String key,
    required int paramIndex,
    required dynamic value,
    int? expectedEpoch,
    bool? isCombi,
  }) {
    // Mekanisme aman anti salah-mapping saat ganti Effect Type
    if (_fxSwitchingSlots.contains(slotName)) return;
    if (effectTypeId <= 0) return;
    final liveSlot = isMfx
        ? (slotIndex >= 0 && slotIndex < mfxSlots.length ? mfxSlots[slotIndex] : null)
        : (slotIndex >= 0 && slotIndex < ifxSlots.length ? ifxSlots[slotIndex] : null);
    if (liveSlot == null || liveSlot.effectTypeId != effectTypeId) return;
    if (_fxSlotBoundEffectId[slotName] != effectTypeId) return;
    if (expectedEpoch != null && expectedEpoch != fxSlotEpoch(slotName)) return;

    final useFallback = isFxSlotGenericFallback(slotName);
    final schema = Kross2EffectSchemas.schemaForEffectId(
      effectTypeId,
      forceGenericFallback: useFallback,
    );
    final paramSpec = schema.cast<Map<String, dynamic>?>().firstWhere(
          (p) => p?['key'] == key,
          orElse: () => null,
        );
    if (paramSpec == null) return;

    final map = fxParamsForSlot(slotName, effectTypeId);
    map[key] = value;

    int encoded = 0;
    if (value is bool) {
      encoded = value ? 1 : 0;
    } else if (value is int) {
      final rawOffset = (paramSpec['rawOffset'] as int?) ?? 0;
      encoded = value + rawOffset;
    } else if (value is double) {
      final step = (paramSpec['step'] as num?)?.toDouble();
      final rawBase = (paramSpec['rawBase'] as num?)?.toDouble() ?? 0.0;
      if (step != null && step > 0) {
        encoded = ((value - rawBase) / step).round();
      } else {
        encoded = (value - rawBase).round();
      }
    } else if (value is String) {
      encoded = Kross2Catalog.dmodSources.indexOf(value).clamp(0, 127);
    }

    // Cek CustomMappingService override terlebih dahulu; jika tidak ada, gunakan paket SysEx default
    final combiCtx = isCombi ?? (_mode == 'COMBI');
    final customParamId = fxDynamicParamId(
      isCombi: combiCtx,
      isMfx: isMfx,
      slotIndex: slotIndex,
      paramIndex: paramIndex,
    );
    if (!midi.sendCustomMappedParam(customParamId, encoded)) {
      midi.sendSysEx(Kross2Protocol.fxSlotParamSysEx(
        midi.globalChannel,
        isMfx: isMfx,
        slotIndex: slotIndex,
        paramIndex: paramIndex,
        value: encoded,
      ));
    }
    notifyListeners();
  }

  void resetFxParamsForSlot(String slotName, int effectTypeId) {
    final useFallback = isFxSlotGenericFallback(slotName);
    _fxSlotBoundEffectId[slotName] = effectTypeId;
    _fxParamValues[slotName] = Kross2EffectSchemas.defaultValuesForEffectId(
      effectTypeId,
      forceGenericFallback: useFallback,
    );
    notifyListeners();
  }

  void toggleMfxAll(bool enabled) {
    _mfxAllOn = enabled;
    midi.sendControlChange(midi.globalChannel, Kross2Protocol.ccMfxAllOnOff, enabled ? 127 : 0);
    notifyListeners();
  }

  // --- Auto & Smart Sustain (dengan Pengaman Anti-Panic Timeout & Re-Trigger Limiter) ---
  void setAutoSustainTimeoutSec(int sec) {
    _autoSustainTimeoutSec = sec.clamp(5, 30);
    if (_autoSustainOn) {
      _restartAutoSustainTimer();
    }
    notifyListeners();
  }

  void _restartAutoSustainTimer() {
    _autoSustainTimer?.cancel();
    _autoSustainRemainingSec = _autoSustainTimeoutSec;
    _autoSustainTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!_autoSustainOn) {
        timer.cancel();
        _autoSustainRemainingSec = 0;
        return;
      }
      _autoSustainRemainingSec--;
      if (_autoSustainRemainingSec <= 0) {
        timer.cancel();
        setAutoSustain(false);
      } else {
        notifyListeners();
      }
    });
  }

  void setAutoSustain(bool enabled) {
    _autoSustainOn = enabled;
    if (!enabled) {
      _autoSustainTimer?.cancel();
      _autoSustainTimer = null;
      _autoSustainRemainingSec = 0;
      _sustainRetriggerCount = 0;
      for (int ch = 0; ch < 16; ch++) {
        midi.sendControlChange(ch, Kross2Protocol.ccDamper, 0);
      }
    } else {
      _sustainRetriggerCount = 0;
      for (int ch = 0; ch < 16; ch++) {
        if (_sustainChannels[ch]) {
          midi.sendControlChange(ch, Kross2Protocol.ccDamper, 127);
        }
      }
      _restartAutoSustainTimer();
    }
    notifyListeners();
  }

  void setSmartSustain(bool enabled) {
    _smartSustainOn = enabled;
    if (enabled && !_autoSustainOn) setAutoSustain(true);
    notifyListeners();
  }

  void setSmartSustainGapMs(int ms) {
    _smartSustainGapMs = ms.clamp(10, 120);
    notifyListeners();
  }

  void toggleSustainChannel(int chIndex) {
    _sustainChannels[chIndex] = !_sustainChannels[chIndex];
    if (_autoSustainOn) {
      midi.sendControlChange(chIndex, Kross2Protocol.ccDamper, _sustainChannels[chIndex] ? 127 : 0);
    }
    notifyListeners();
  }

  Future<void> triggerSmartSustainRepedal() async {
    if (!_autoSustainOn) return;
    final now = DateTime.now();
    // Debounce / voice re-trigger limiter: cegah spam note-on cepat (<120ms)
    if (now.difference(_lastChordTrigger).inMilliseconds < 120) return;
    _lastChordTrigger = now;

    // Reset hitung mundur timeout karena ada input akor baru
    _restartAutoSustainTimer();

    if (!_smartSustainOn) {
      notifyListeners();
      return;
    }

    _sustainRetriggerCount++;
    if (_sustainRetriggerCount > _maxSustainRetriggers) {
      // Safety limiter: lepas pedal sejenak & reset counter agar polifoni tidak menumpuk
      _sustainRetriggerCount = 0;
      for (int ch = 0; ch < 16; ch++) {
        if (_sustainChannels[ch]) midi.sendControlChange(ch, Kross2Protocol.ccDamper, 0);
      }
      notifyListeners();
      return;
    }

    _smartPulseCount++;
    for (int ch = 0; ch < 16; ch++) {
      if (_sustainChannels[ch]) midi.sendControlChange(ch, Kross2Protocol.ccDamper, 0);
    }
    await Future.delayed(Duration(milliseconds: _smartSustainGapMs));
    if (_autoSustainOn) {
      for (int ch = 0; ch < 16; ch++) {
        if (_sustainChannels[ch]) midi.sendControlChange(ch, Kross2Protocol.ccDamper, 127);
      }
    }
    notifyListeners();
  }

  // --- Dual XY-Pads ---
  void updateXyPad(XyPadState pad, double nx, double ny) {
    pad.x = nx.clamp(0.0, 1.0);
    pad.y = ny.clamp(0.0, 1.0);
    pad.trail.add((x: pad.x, y: pad.y));
    if (pad.trail.length > 26) pad.trail.removeAt(0);
    _dispatchAssignableTarget(pad.xTarget, (pad.x * 127).round());
    _dispatchAssignableTarget(pad.yTarget, (pad.y * 127).round());
    notifyListeners();
  }

  void releaseXyPad(XyPadState pad) {
    if (pad.springBack && !pad.holdMode) updateXyPad(pad, 0.5, 0.5);
    notifyListeners();
  }

  void configureXyPad(XyPadState pad, {bool? holdMode, bool? springBack, String? xTarget, String? yTarget}) {
    if (holdMode != null) pad.holdMode = holdMode;
    if (springBack != null) pad.springBack = springBack;
    if (xTarget != null) pad.xTarget = xTarget;
    if (yTarget != null) pad.yTarget = yTarget;
    notifyListeners();
  }

  // --- Gyroscope ---
  void setGyroEnabled(bool enabled) {
    _gyroEnabled = enabled;
    _accelSub?.cancel();
    _accelSub = null;
    if (enabled && !_gyroSimulationMode) {
      try {
        _accelSub = accelerometerEventStream().listen(
          (event) {
            _gyroRoll = (event.x / 9.8).clamp(-1.0, 1.0);
            _gyroPitch = (event.y / 9.8).clamp(-1.0, 1.0);
            _gyroYaw = (event.z / 9.8).clamp(-1.0, 1.0);
            _emitGyroMidi();
          },
          onError: (_) {
            _gyroSimulationMode = true;
            notifyListeners();
          },
        );
      } catch (_) {
        _gyroSimulationMode = true;
      }
    }
    notifyListeners();
  }

  void setGyroSimulationMode(bool sim) {
    _gyroSimulationMode = sim;
    if (_gyroEnabled) {
      setGyroEnabled(true);
    } else {
      notifyListeners();
    }
  }

  void calibrateGyroCenter() {
    _gyroCenterPitch = _gyroPitch;
    _gyroCenterRoll = _gyroRoll;
    notifyListeners();
  }

  void setGyroDeadzone(double dz) {
    _gyroDeadzone = dz.clamp(0.0, 0.35);
    notifyListeners();
  }

  void setGyroTargets({String? xTarget, String? yTarget}) {
    if (xTarget != null) _gyroXTarget = xTarget;
    if (yTarget != null) _gyroYTarget = yTarget;
    notifyListeners();
  }

  void simulateGyro({double? roll, double? pitch, double? yaw}) {
    if (roll != null) _gyroRoll = roll.clamp(-1.0, 1.0);
    if (pitch != null) _gyroPitch = pitch.clamp(-1.0, 1.0);
    if (yaw != null) _gyroYaw = yaw.clamp(-1.0, 1.0);
    if (_gyroEnabled) _emitGyroMidi();
    notifyListeners();
  }

  void _emitGyroMidi() {
    double applyDeadzone(double raw, double center) {
      final delta = (raw - center).clamp(-1.0, 1.0);
      if (delta.abs() < _gyroDeadzone) return 0.0;
      final sign = delta.isNegative ? -1.0 : 1.0;
      return sign * ((delta.abs() - _gyroDeadzone) / (1.0 - _gyroDeadzone));
    }

    final normX = ((applyDeadzone(_gyroRoll, _gyroCenterRoll) + 1.0) * 0.5).clamp(0.0, 1.0);
    final normY = ((applyDeadzone(_gyroPitch, _gyroCenterPitch) + 1.0) * 0.5).clamp(0.0, 1.0);
    final ccX = (normX * 127).round();
    final ccY = (normY * 127).round();

    if ((ccX - _lastGyroSentX).abs() >= 1) {
      _lastGyroSentX = ccX;
      _dispatchAssignableTarget(_gyroXTarget, ccX);
    }
    if ((ccY - _lastGyroSentY).abs() >= 1) {
      _lastGyroSentY = ccY;
      _dispatchAssignableTarget(_gyroYTarget, ccY);
    }
    notifyListeners();
  }

  void _dispatchAssignableTarget(String target, int value0to127) {
    final cc = Kross2Catalog.ccNumberFromTarget(target);
    if (cc >= 0) {
      midi.sendControlChange(midi.globalChannel, cc, value0to127);
    } else {
      midi.sendRaw(Kross2Protocol.parameterChange(
        globalCh: midi.globalChannel,
        paramGroup: 0x09,
        paramIndex: target.hashCode & 0x7F,
        subIndex: 0x00,
        value: value0to127,
      ));
    }
  }

  // --- Incoming Bidirectional Hardware Sync (ARP LED, DRUM LED, Tempo, Note-On) ---
  void _handleIncomingMidi(Uint8List data) {
    if (data.isEmpty) return;

    // 1. Jika Mode ASSIGN sedang menunggu input SysEx/CC dari Korg Kross 2, tangkap & simpan!
    if (CustomMappingService.instance.isLearning) {
      final captured = CustomMappingService.instance.captureIncomingMidi(data);
      if (captured != null) {
        notifyListeners();
        return;
      }
    }

    // 2. Cocokkan paket RX masuk terhadap daftar CustomMappingService terlebih dahulu
    final customHit = CustomMappingService.instance.matchIncomingRx(data);
    if (customHit != null && _applyCustomMappedRx(customHit.paramId, customHit.value)) {
      notifyListeners();
    }

    final status = data[0];
    final msgType = status & 0xF0;
    final ch = status & 0x0F;

    if (msgType >= 0x80 && msgType <= 0xE0) {
      _pulseChannelActivity(ch);
    }
    _detectStepSeqHardwareActivity(data);
    if (msgType == 0x90 && data.length >= 3 && data[2] > 0) {
      if (_autoSustainOn && _smartSustainOn) triggerSmartSustainRepedal();
    }
    if (msgType == 0xC0 && data.length >= 2) {
      final pc = data[1] & 0x7F;
      // Program Change dari dial/tombol fisik Korg KROSS 2
      if (ch == midi.globalChannel || ch == _activeTxChannel) {
        final userSlot = Kross2Protocol.tryDecodeUserProgramSlot(
          msb: _rxBankMsb,
          lsb: _rxBankLsb,
          pc: pc,
        );
        if (userSlot != null) {
          final addr = Kross2Protocol.userProgramAddress(userSlot);
          _selectedCategory = 'User';
          _selectedSubCategory = 'All';
          _activeUserBankLabel = addr.bankLabel;
          _patchNumber = addr.bankCode;
          if (_mode != 'FAVORITES') _mode = 'PROG';
          final db = _attachedVoiceDb;
          if (db != null && userSlot < db.userPrograms.length) {
            _patchName = db.userPrograms[userSlot].name;
            channelSlots[_activeTxChannel].voiceName = _patchName;
          }
          notifyListeners();
        }
        scheduleAutoSyncCurrentDump(delayMs: 45);
      }
    }
    if (msgType == 0xB0 && data.length >= 3) {
      final cc = data[1];
      final val = data[2];
      if (cc == Kross2Protocol.ccBankSelectMsb && (ch == midi.globalChannel || ch == _activeTxChannel)) {
        _rxBankMsb = val & 0x7F;
      } else if (cc == Kross2Protocol.ccBankSelectLsb && (ch == midi.globalChannel || ch == _activeTxChannel)) {
        _rxBankLsb = val & 0x7F;
      } else if (cc == Kross2Protocol.ccSw1) {
        _sw1On = val >= 64;
        if (val == 0 && _rtVocoderPreset != 'Off') {
          _rtVocoderPreset = 'Off';
        }
        notifyListeners();
      } else if (cc == Kross2Protocol.ccSw2) {
        _sw2On = val >= 64;
        if (val >= 64) {
          _rtVocoderPreset = 'PitchMod Voice FX';
        } else if (_rtVocoderPreset == 'PitchMod Voice FX' || _rtVocoderPreset == 'Off') {
          _rtVocoderPreset = 'Vocoder Delay MW';
        }
        notifyListeners();
      } else if (cc == Kross2Protocol.ccModWheelPos) {
        _rtFxControl = val & 0x7F;
        if (val == 0 && _rtVocoderPreset == 'Off') {
          _rtVocoderPreset = 'Mic & Reverb';
        }
        notifyListeners();
      } else if (cc == Kross2Protocol.ccCutoff) {
        _rtCutoff = val & 0x7F;
        _autoCutoff = _rtCutoff;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccResonance) {
        _rtResonance = val & 0x7F;
        _autoResonance = _rtResonance;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccAttack) {
        _rtAttack = val & 0x7F;
        _autoAttack = _rtAttack;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccRelease) {
        _rtRelease = val & 0x7F;
        _autoRelease = _rtRelease;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccDecay) {
        _autoDecay = val & 0x7F;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccPan) {
        _autoPan = val & 0x7F;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccFilterEgInt) {
        _autoEgInt = val & 0x7F;
        _rtEgInt = _autoEgInt;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccSustain) {
        _rtSustain = val & 0x7F;
        _autoSustain = _rtSustain;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccModWheelNeg) {
        _jsY = val & 0x7F;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccRibbon) {
        _ribbonValue = val & 0x7F;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccPortamentoSw) {
        _portaSwOn = val >= 64;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccVolume && ch < 16) {
        channelSlots[ch].volume = val & 0x7F;
        combiTimbres[ch].volume = val & 0x7F;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccExpression && ch < 16) {
        channelSlots[ch].expression = val & 0x7F;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccPan && ch < 16) {
        channelSlots[ch].pan = val & 0x7F;
        combiTimbres[ch].pan = val & 0x7F;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccIfxAllOnOff) {
        _ccIfxBypass = val < 64;
        _ifxAllOn = val >= 64;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccMfxAllOnOff) {
        _ccMfxBypass = val < 64;
        _mfxAllOn = val >= 64;
        _rtMasterFxOn = val >= 64;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccMfx1Send) {
        _ccMfx1Send = val & 0x7F;
        notifyListeners();
      } else if (cc == Kross2Protocol.ccMfx2Send) {
        _rtMfx2Reverb = val & 0x7F;
        notifyListeners();
      }
    }

    // Ekstraksi ringan nama patch dari SysEx 0x75 Current Dump Data (fallback langsung & bulk scan)
    if (data.length > 16 && data.first == 0xF0 && data.last == 0xF7 && data[6] == Kross2Protocol.funcCurrentDumpData) {
      final quickName = Kross2SysExParser.tryExtractCurrentDumpName(data);
      if (_pendingCurrentDumpName != null && !_pendingCurrentDumpName!.isCompleted) {
        _pendingCurrentDumpName!.complete(quickName);
      }
      if (quickName != null && quickName.isNotEmpty) {
        _patchName = quickName;
        channelSlots[_activeTxChannel].voiceName = quickName;
        if (_patchNumber.startsWith('U')) {
          _attachedVoiceDb?.upsertSingleUserProgram(_patchNumber, quickName);
        }
        if (_activeFavoriteIndex != null) {
          final dumpMode = data[7] == 0x01 ? 'COMBI' : 'PROG';
          _attachedVoiceDb?.upsertSingleHardwareFavorite(
            _activeFavoriteIndex!,
            quickName,
            mode: dumpMode,
            bankCode: _patchNumber,
          );
        }
        notifyListeners();
      }
    }

    // Bidirectional Hardware SysEx Parser (SW1, SW2, DRUM TRACK, REALTIME 0x41/0x4F, Mode 0x4E)
    final hwEvent = Kross2Protocol.parseHardwareEvent(data);
    if (hwEvent != null) {
      switch (hwEvent.type) {
        case 'sw1':
          _sw1On = hwEvent.value != 0;
          break;
        case 'sw2':
          _sw2On = hwEvent.value != 0;
          break;
        case 'drum_track':
          _drumTrackOn = hwEvent.value != 0;
          combiDrumTrack.enabled = _drumTrackOn;
          break;
        case 'arp':
          _arpOn = hwEvent.value != 0;
          break;
        case 'tempo_cent_bpm':
          _tempoBpm = double.parse((hwEvent.value / 100.0).clamp(40.0, 300.0).toStringAsFixed(2));
          break;
        case 'tap_tempo':
          _triggerTapFlash();
          break;
        case 'rt_select':
          const groups = ['TONE 1', 'TONE 2', 'EFFECT', 'AUDIO IN 1', 'AUDIO IN 2', 'TEMPO'];
          if (hwEvent.value < groups.length) _realtimeControlGroup = groups[hwEvent.value];
          break;
        case 'rt_velocity':
          _rtVelocityMode = hwEvent.value == 1 ? 'Light' : 'Normal';
          break;
        case 'rt_octave':
          _rtOctaveOn = hwEvent.value != 0;
          break;
        case 'rt_master_fx':
          _rtMasterFxOn = hwEvent.value != 0;
          break;
        case 'rt_insert_fx':
          _rtInsertFx = hwEvent.value.clamp(0, 127);
          break;
        case 'rt_mfx2_reverb':
          _rtMfx2Reverb = hwEvent.value.clamp(0, 127);
          break;
        case 'rt_audio_in':
          _rtAudioInOn = hwEvent.value != 0;
          break;
        case 'rt_audio_gain':
          _rtAudioGain = hwEvent.value.clamp(0, 127);
          break;
        case 'rt_audio_mfx2_reverb':
          _rtAudioMfx2Reverb = hwEvent.value.clamp(0, 127);
          _micSend2 = _rtAudioMfx2Reverb;
          break;
        case 'rt_mic_line':
          _rtAudioIsMic = hwEvent.value != 0;
          break;
        case 'mode':
          if (hwEvent.value == Kross2Protocol.modeCombi) {
            _mode = 'COMBI';
            scheduleAutoSyncCurrentDump(targetMode: 'COMBI', delayMs: 45);
          } else if (hwEvent.value == Kross2Protocol.modeProgram) {
            _mode = 'PROG';
            scheduleAutoSyncCurrentDump(targetMode: 'PROG', delayMs: 45);
          } else if (hwEvent.value == Kross2Protocol.modeSequencer) {
            _mode = 'SEQ';
            scheduleAutoSyncCurrentDump(targetMode: 'SEQ', delayMs: 45);
          } else if (hwEvent.value == Kross2Protocol.modeGlobal) {
            _mode = 'GLOBAL';
          } else if (hwEvent.value == Kross2Protocol.modeFavorites) {
            _mode = 'FAVORITES';
            scheduleAutoSyncCurrentDump(targetMode: 'FAVORITES', delayMs: 45);
          }
          break;
        case 'favorite_select':
          _activeFavoriteIndex = hwEvent.value.clamp(0, 127);
          _activeVirtualFavoriteCode = null;
          scheduleAutoSyncCurrentDump(targetMode: 'FAVORITES', delayMs: 45);
          break;
        case 'sw1_assign':
          _sw1AssignIndex = hwEvent.value.clamp(0, 5);
          break;
        case 'sw2_assign':
          _sw2AssignIndex = hwEvent.value.clamp(0, 5);
          break;
        case 'sw1_mode':
          // 0 = Toggle, 1 = Momentary
          _sw1Mode = hwEvent.value != 0 ? 'Momentary' : 'Toggle';
          break;
        case 'sw2_mode':
          // 0 = Toggle, 1 = Momentary
          _sw2Mode = hwEvent.value != 0 ? 'Momentary' : 'Toggle';
          break;
        case 'tone_cutoff':
          _toneCutoff = hwEvent.value.clamp(-64, 64);
          filter1.filterA.frequency = ((_toneCutoff + 64) * 99 / 127).round();
          break;
        case 'tone_resonance':
          _toneResonance = hwEvent.value.clamp(-64, 64);
          filter1.filterA.resonance = ((_toneResonance + 64) * 99 / 127).round();
          break;
        case 'tone_eg_int':
          _toneEgInt = hwEvent.value.clamp(-64, 64);
          break;
        case 'tone_vel_int':
          _toneVelInt = hwEvent.value.clamp(-64, 64);
          break;
        case 'eg_attack':
          _egAdjAttack = hwEvent.value.clamp(-64, 64);
          break;
        case 'eg_decay':
          _egAdjDecay = hwEvent.value.clamp(-64, 64);
          break;
        case 'eg_sustain':
          _egAdjSustain = hwEvent.value.clamp(-64, 64);
          break;
        case 'eg_release':
          _egAdjRelease = hwEvent.value.clamp(-64, 64);
          break;
        // Arpeggiator RX (02 00 07 00 [00..09])
        case 'arp_pattern':
          _arpPatternNumber = Kross2Protocol.arpPatternIndexToNumber(hwEvent.value);
          _arpPatternName = _arpPatternDisplayName(_arpPatternNumber);
          _fillArpMatrixSeed(_arpPatternNumber);
          break;
        case 'arp_resolution':
          _arpResolution = Kross2Protocol.arpResolutionOrder[hwEvent.value.clamp(0, 7)];
          break;
        case 'arp_octave':
          _arpOctave = hwEvent.value.clamp(1, 4);
          break;
        case 'arp_gate':
          _arpGate = hwEvent.value.clamp(-64, 63);
          break;
        case 'arp_velocity':
          _arpVelocity = hwEvent.value.clamp(-64, 63);
          break;
        case 'arp_swing':
          _arpSwing = hwEvent.value.clamp(-64, 63);
          break;
        case 'arp_sort':
          _arpSort = hwEvent.value != 0;
          break;
        case 'arp_latch':
          _arpLatch = hwEvent.value != 0;
          break;
        case 'arp_key_sync':
          _arpKeySync = hwEvent.value != 0;
          break;
        case 'arp_keyboard':
          _arpKeyboard = hwEvent.value != 0;
          break;
        // Mixer RX (0 = Play, 1 = Mute; Volume 0..127)
        case 'mix_osc1_mute':
          _osc1Play = hwEvent.value == 0;
          break;
        case 'mix_osc2_mute':
          _osc2Play = hwEvent.value == 0;
          break;
        case 'mix_drum_mute':
          _drumMixPlay = hwEvent.value == 0;
          break;
        case 'mix_step_mute':
          _stepSeqMixPlay = hwEvent.value == 0;
          progStepSeq.play = _stepSeqMixPlay;
          break;
        case 'mix_osc1_vol':
          _osc1Level = hwEvent.value.clamp(0, 127);
          amp1.level = _osc1Level;
          break;
        case 'mix_osc2_vol':
          _osc2Level = hwEvent.value.clamp(0, 127);
          amp2.level = _osc2Level;
          break;
        case 'mix_drum_vol':
          _drumTrackLevel = hwEvent.value.clamp(0, 127);
          _drumProgVolume = _drumTrackLevel;
          break;
        case 'mix_step_vol':
          _stepSeqLevel = hwEvent.value.clamp(0, 127);
          progStepSeq.volume = _stepSeqLevel;
          break;
        // Audio In Global & LINE (02 00 13 00) & MIC (02 00 14 00) RX
        case 'audio_in_use_global':
          _useGlobalAudioIn = hwEvent.value != 0;
          break;
        case 'audio_in_select':
          _audioInSelectMic = hwEvent.value != 0;
          break;
        case 'audio_line_level':
          _lineLevel = hwEvent.value.clamp(0, 127);
          break;
        case 'audio_line_send1':
          _lineSend1 = hwEvent.value.clamp(0, 127);
          break;
        case 'audio_line_send2':
          _lineSend2 = hwEvent.value.clamp(0, 127);
          break;
        case 'audio_line_bus':
          _lineBus = Kross2Protocol.audioInBusOptions[hwEvent.value.clamp(0, 6)];
          break;
        case 'audio_line_fx_ctrl':
          _lineFxCtrlBus = Kross2Protocol.audioInFxCtrlOptions[hwEvent.value.clamp(0, 2)];
          break;
        case 'audio_line_mute':
          _linePlay = hwEvent.value == 0;
          break;
        case 'audio_line_pan':
          _linePan = hwEvent.value.clamp(0, 127);
          break;
        case 'audio_mic_level':
          _micLevel = hwEvent.value.clamp(0, 127);
          break;
        case 'audio_mic_send1':
          _micSend1 = hwEvent.value.clamp(0, 127);
          break;
        case 'audio_mic_send2':
          _micSend2 = hwEvent.value.clamp(0, 127);
          _rtAudioMfx2Reverb = _micSend2;
          break;
        case 'audio_mic_bus':
          _micBus = Kross2Protocol.audioInBusOptions[hwEvent.value.clamp(0, 6)];
          break;
        case 'audio_mic_fx_ctrl':
          _micFxCtrlBus = Kross2Protocol.audioInFxCtrlOptions[hwEvent.value.clamp(0, 2)];
          break;
        case 'audio_mic_mute':
          _micPlay = hwEvent.value == 0;
          break;
        case 'audio_mic_pan':
          _micPan = hwEvent.value.clamp(0, 127);
          if (_useGlobalAudioIn || _mode == 'COMBI') _linePan = _micPan;
          break;
        // Menu Prog -> B. Basic RX (Grup 03 00 00 00 & 03 00 06 00)
        case 'basic_osc_mode':
          _oscMode = Kross2Protocol.basicOscModes[hwEvent.value.clamp(0, 2)];
          break;
        case 'basic_hold':
          _holdOn = hwEvent.value != 0;
          break;
        case 'basic_voice_mode':
          _voiceMode = hwEvent.value != 0 ? 'Mono' : 'Poly';
          break;
        case 'basic_single_trigger':
          _singleTrigger = hwEvent.value != 0;
          break;
        case 'basic_poly_legato':
          _polyLegato = hwEvent.value != 0;
          break;
        case 'basic_mono_priority':
          _priority = Kross2Protocol.basicMonoPriorities[hwEvent.value.clamp(0, 2)];
          break;
        case 'basic_mono_legato':
          _monoLegato = hwEvent.value != 0;
          break;
        case 'basic_mono_legato_offset':
          _monoMode = hwEvent.value != 0 ? 'Use Legato Offset' : 'Normal';
          break;
        case 'basic_unison_voices':
          _unisonVoices = hwEvent.value.clamp(2, 6);
          break;
        case 'basic_unison_on':
          _unisonOn = hwEvent.value != 0;
          break;
        case 'basic_unison_detune':
          _unisonDetune = hwEvent.value.clamp(0, 99);
          break;
        case 'basic_unison_thickness':
          _unisonThickness = hwEvent.value.clamp(0, 9);
          break;
        case 'basic_half_damper':
          _enableHalfDamper = hwEvent.value != 0;
          break;
        case 'basic_hold_bottom':
          _holdBottom = hwEvent.value.clamp(0, _holdTop);
          break;
        case 'basic_hold_top':
          _holdTop = hwEvent.value.clamp(_holdBottom, 127);
          break;
        case 'basic_osc1_bottom':
          _osc1KeyBottom = hwEvent.value.clamp(0, _osc1KeyTop);
          break;
        case 'basic_osc1_top':
          _osc1KeyTop = hwEvent.value.clamp(_osc1KeyBottom, 127);
          break;
        case 'basic_osc2_bottom':
          _osc2KeyBottom = hwEvent.value.clamp(0, _osc2KeyTop);
          break;
        case 'basic_osc2_top':
          _osc2KeyTop = hwEvent.value.clamp(_osc2KeyBottom, 127);
          break;
        case 'basic_note_on_delay':
          _osc1DelayMs = hwEvent.value.clamp(0, 5001);
          _osc2DelayMs = _osc1DelayMs;
          break;
        case 'basic_note_on_mode':
          _osc1NoteOnMode = hwEvent.value != 0 ? 'Key+Damper' : 'Key';
          _osc2NoteOnMode = _osc1NoteOnMode;
          break;
        case 'basic_scale_type':
          _scaleType = Kross2Catalog.scaleTypes[hwEvent.value.clamp(0, Kross2Catalog.scaleTypes.length - 1)];
          break;
        case 'basic_scale_key':
          _scaleKey = Kross2Protocol.basicScaleKeys[hwEvent.value.clamp(0, 11)];
          break;
        case 'basic_scale_random':
          _scaleRandom = hwEvent.value.clamp(0, 7);
          break;
        case 'basic_transpose':
          _basicTranspose = hwEvent.value.clamp(-12, 12);
          osc1.transpose = _basicTranspose;
          break;
        case 'osc1_octave':
          osc1.octave = hwEvent.value.clamp(-2, 2);
          break;
        case 'osc2_octave':
          osc2.octave = hwEvent.value.clamp(-2, 2);
          break;
        case 'osc2_transpose':
          osc2.transpose = hwEvent.value.clamp(-12, 12);
          break;
        case 'basic_tune':
          _basicTune = hwEvent.value.clamp(-50, 50);
          osc1.tune = _basicTune;
          osc1.progTune = _basicTune;
          break;
        case 'osc1_freq_ofs':
          osc1.freqOfsHz = (hwEvent.value.clamp(-100, 100)) / 10.0;
          break;
        case 'osc2_freq_ofs':
          osc2.freqOfsHz = (hwEvent.value.clamp(-100, 100)) / 10.0;
          break;
        case 'osc1_pitch_ams':
          osc1.pitchAms = Kross2Catalog.amsSources[hwEvent.value.clamp(0, Kross2Catalog.amsSources.length - 1)];
          break;
        case 'osc1_pitch_ams_int':
          osc1.pitchAmsInt = (hwEvent.value / 100.0).clamp(-12.0, 12.0);
          break;
        case 'osc1_pitch_slope':
          osc1.pitchSlope = (hwEvent.value / 10.0).clamp(-1.0, 2.0);
          break;
        case 'osc1_ribbon_cc16':
          osc1.ribbonCc16 = hwEvent.value.clamp(-12, 12);
          break;
        case 'pitch_eg_mod_int':
          osc1.pitchEgInt = (hwEvent.value / 100.0).clamp(-12.0, 12.0);
          break;
        case 'pitch_eg_mod_ams':
          osc1.pitchEgAms = Kross2Catalog.amsSources[hwEvent.value.clamp(0, Kross2Catalog.amsSources.length - 1)];
          break;
        case 'pitch_eg_mod_ams_int':
          osc1.pitchEgAmsInt = (hwEvent.value / 100.0).clamp(-12.0, 12.0);
          break;
        case 'lfo1_pitch_int':
          osc1.lfo1Int = (hwEvent.value / 100.0).clamp(-12.0, 12.0);
          break;
        case 'lfo1_jsy_int':
          osc1.lfo1MwInt = (hwEvent.value / 100.0).clamp(-12.0, 12.0);
          break;
        case 'lfo1_pitch_ams':
          osc1.lfo1Ams = Kross2Catalog.amsSources[hwEvent.value.clamp(0, Kross2Catalog.amsSources.length - 1)];
          break;
        case 'lfo1_pitch_ams_int':
          osc1.lfo1AmsInt = (hwEvent.value / 100.0).clamp(-12.0, 12.0);
          break;
        case 'lfo2_pitch_int':
          osc1.lfo2Int = (hwEvent.value / 100.0).clamp(-12.0, 12.0);
          break;
        case 'lfo2_jsy_int':
          osc1.lfo2MwInt = (hwEvent.value / 100.0).clamp(-12.0, 12.0);
          break;
        case 'lfo2_pitch_ams':
          osc1.lfo2Ams = Kross2Catalog.amsSources[hwEvent.value.clamp(0, Kross2Catalog.amsSources.length - 1)];
          break;
        case 'lfo2_pitch_ams_int':
          osc1.lfo2AmsInt = (hwEvent.value / 100.0).clamp(-12.0, 12.0);
          break;
        case 'basic_portamento_enable':
          _basicPortamentoEnable = hwEvent.value != 0;
          break;
        case 'basic_portamento_fingered':
          _basicPortamentoFingered = hwEvent.value != 0;
          break;
        case 'basic_portamento_mode':
          osc1.portamentoMode = hwEvent.value != 0 ? 'Time' : 'Rate';
          break;
        case 'basic_portamento_time':
          _basicPortamentoTime = hwEvent.value.clamp(0, 127);
          break;
        case 'basic_js_bend_up':
          _basicJsBendUp = hwEvent.value.clamp(-24, 24);
          break;
        case 'basic_js_bend_down':
          _basicJsBendDown = hwEvent.value.clamp(-24, 24);
          osc1.progJsBendDown = _basicJsBendDown;
          break;
        case 'osc1_zone_bottom':
          osc1.masterZoneBottom = hwEvent.value.clamp(1, osc1.masterZoneTop);
          break;
        case 'osc1_zone_top':
          osc1.masterZoneTop = hwEvent.value.clamp(osc1.masterZoneBottom, 127);
          break;
        case 'osc2_zone_bottom':
          osc2.masterZoneBottom = hwEvent.value.clamp(1, osc2.masterZoneTop);
          break;
        case 'osc2_zone_top':
          osc2.masterZoneTop = hwEvent.value.clamp(osc2.masterZoneBottom, 127);
          break;
        case 'osc2_program_transpose':
          osc2.progTranspose = hwEvent.value.clamp(-12, 12);
          break;
        case 'osc2_program_tune':
          osc2.progTune = hwEvent.value.clamp(-50, 50);
          osc2.tune = osc2.progTune;
          break;
        case 'osc2_js_bend_up':
          osc2.progJsBendUp = hwEvent.value.clamp(-24, 24);
          break;
        case 'osc2_js_bend_down':
          osc2.progJsBendDown = hwEvent.value.clamp(-24, 24);
          break;
        case 'pitch_eg_start_level':
          pitchEg.startLevel = hwEvent.value.clamp(-99, 99);
          break;
        case 'pitch_eg_atk_time':
          pitchEg.attackTime = hwEvent.value.clamp(0, 99);
          break;
        case 'pitch_eg_atk_level':
          pitchEg.attackLevel = hwEvent.value.clamp(-99, 99);
          break;
        case 'pitch_eg_dcy_time':
          pitchEg.decayTime = hwEvent.value.clamp(0, 99);
          break;
        case 'pitch_eg_brk_level':
          pitchEg.breakLevel = hwEvent.value.clamp(-99, 99);
          break;
        case 'pitch_eg_slp_time':
          pitchEg.slopeTime = hwEvent.value.clamp(0, 99);
          break;
        case 'pitch_eg_rel_time':
          pitchEg.releaseTime = hwEvent.value.clamp(0, 99);
          break;
        case 'pitch_eg_rel_level':
          pitchEg.releaseLevel = hwEvent.value.clamp(-99, 99);
          break;
        case 'pitch_eg_lmod_start':
          pitchEg.levelModStart = hwEvent.value.clamp(-99, 99);
          break;
        case 'pitch_eg_lmod_atk':
          pitchEg.levelModAttack = hwEvent.value.clamp(-99, 99);
          break;
        case 'pitch_eg_lmod_brk':
          pitchEg.levelModBreak = hwEvent.value.clamp(-99, 99);
          break;
        case 'pitch_eg_lmod2_ams':
          pitchEg.levelMod2Source = Kross2Catalog.amsSources[hwEvent.value.clamp(0, Kross2Catalog.amsSources.length - 1)];
          break;
        case 'pitch_eg_lmod2_start':
          pitchEg.levelMod2Start = hwEvent.value.clamp(-99, 99);
          break;
        case 'pitch_eg_lmod2_atk':
          pitchEg.levelMod2Attack = hwEvent.value.clamp(-99, 99);
          break;
        case 'pitch_eg_lmod2_brk':
          pitchEg.levelMod2Break = hwEvent.value.clamp(-99, 99);
          break;
        case 'pitch_eg_tmod_ams':
          pitchEg.timeModSource = Kross2Catalog.amsSources[hwEvent.value.clamp(0, Kross2Catalog.amsSources.length - 1)];
          break;
        case 'pitch_eg_tmod_atk':
          pitchEg.timeModStart = hwEvent.value.clamp(-99, 99);
          break;
        case 'pitch_eg_tmod_dcy':
          pitchEg.timeModDecay = hwEvent.value.clamp(-99, 99);
          break;
        case 'pitch_eg_tmod_slp':
          pitchEg.timeModSlope = hwEvent.value.clamp(-99, 99);
          break;
        case 'pitch_eg_atk_curve':
          pitchEg.attackCurve = hwEvent.value.clamp(0, 10);
          break;
        case 'pitch_eg_dcy_curve':
          pitchEg.decayCurve = hwEvent.value.clamp(0, 10);
          break;
        case 'pitch_eg_slp_curve':
          pitchEg.slopeCurve = hwEvent.value.clamp(0, 10);
          break;
        case 'pitch_eg_rel_curve':
          pitchEg.releaseCurve = hwEvent.value.clamp(0, 10);
          break;
        case 'pitch_eg_ams_source':
          final idx = hwEvent.value.clamp(0, Kross2Catalog.amsSources.length - 1);
          pitchEg.levelModSource = Kross2Catalog.amsSources[idx];
          pitchEg.egResetAms = Kross2Catalog.amsSources[idx];
          break;
        case 'pitch_eg_reset_int':
          pitchEg.egResetThreshold = hwEvent.value.clamp(-99, 99);
          break;
        default:
          if (hwEvent.type.startsWith('osc1_ms') || hwEvent.type.startsWith('osc2_ms')) {
            _applyOscMultisampleRxEvent(hwEvent.type, hwEvent.value);
          } else if (hwEvent.type.startsWith('filter1_') || hwEvent.type.startsWith('filter2_')) {
            _applyFilterRxEvent(hwEvent.type, hwEvent.value);
          } else if (hwEvent.type.startsWith('amp1_') || hwEvent.type.startsWith('amp2_')) {
            _applyAmpRxEvent(hwEvent.type, hwEvent.value);
          } else if (hwEvent.type.startsWith('osc1_lfo') || hwEvent.type.startsWith('osc2_lfo') || hwEvent.type.startsWith('common_lfo_')) {
            _applyLfoRxEvent(hwEvent.type, hwEvent.value);
          } else if (hwEvent.type.startsWith('ams_mix') || hwEvent.type.startsWith('osc1_ams_mix') || hwEvent.type.startsWith('osc2_ams_mix') || hwEvent.type.startsWith('ckeytrk')) {
            _applyAmsAndCommonKtRxEvent(hwEvent.type, hwEvent.value);
          } else if (hwEvent.type.startsWith('fx_')) {
            _applyFxRxEvent(hwEvent.type, hwEvent.value);
          } else if (hwEvent.type.startsWith('prog_step_')) {
            _applyProgStepSeqRxEvent(hwEvent.type, hwEvent.value);
          } else if (hwEvent.type.startsWith('combi_')) {
            _applyCombiRxEvent(hwEvent.type, hwEvent.value);
          }
          break;
      }
      notifyListeners();
    }
  }

  /// Entrypoint uji unit untuk menyuntikkan paket MIDI/SysEx RX secara langsung.
  @visibleForTesting
  void processIncomingMidiForTest(Uint8List data) => _handleIncomingMidi(data);

  void _applyProgStepSeqRxEvent(String type, int value) {
    switch (type) {
      case 'prog_step_program':
        progStepSeq.program = StepSeqCatalog.gmKitProgramFromSysExNumber(value);
        return;
      case 'prog_step_detune':
        progStepSeq.detune = value.clamp(-50, 50);
        return;
      case 'prog_step_bus1':
        progStepSeq.bus1 = StepSeqCatalog.busOptions[
            value.clamp(0, StepSeqCatalog.busOptions.length - 1)];
        _stepSeqBus = progStepSeq.bus1;
        return;
      case 'prog_step_solo':
        if (progStepSeq.tones.isNotEmpty) {
          progStepSeq.tones[0].solo = value != 0;
        }
        return;
      case 'prog_step_mod_velocity':
        progStepSeq.velocity = value.clamp(1, 127);
        return;
      case 'prog_step_mod_swing':
        progStepSeq.swing = value.clamp(-100, 100);
        _stepSeqSwing = progStepSeq.swing;
        return;
      case 'prog_step_mod_accent':
        progStepSeq.accent = value.clamp(0, 127);
        _stepSeqAccentLevel = progStepSeq.accent;
        return;
      case 'prog_step_resolution':
        progStepSeq.resolution = StepSeqCatalog.resolutions[
            value.clamp(0, StepSeqCatalog.resolutions.length - 1)];
        _stepSeqResolution = progStepSeq.resolution;
        return;
      case 'prog_step_steps_per_beat':
        progStepSeq.stepsPerBeat = StepSeqCatalog.stepsPerBeatOptions[
            value.clamp(0, StepSeqCatalog.stepsPerBeatOptions.length - 1)];
        return;
      case 'prog_step_length':
        progStepSeq.length = value.clamp(1, 64);
        _stepSeqLength = progStepSeq.activeStepCount;
        return;
    }
    final bm = RegExp(r'^prog_step_bitmask_(\d+)$').firstMatch(type);
    if (bm != null) {
      final stepIdx = (int.tryParse(bm.group(1)!) ?? 1) - 1;
      if (stepIdx >= 0 && stepIdx < 64) {
        progStepSeq.applyStepBitmask(stepIdx, value);
      }
      return;
    }
    final tm = RegExp(r'^prog_step_t(\d+)_(instrument|group)$').firstMatch(type);
    if (tm != null) {
      final tIdx = (int.tryParse(tm.group(1)!) ?? 1) - 1;
      if (tIdx >= 0 && tIdx < progStepSeq.tones.length) {
        if (tm.group(2) == 'instrument') {
          progStepSeq.tones[tIdx].instrumentLabel = StepSeqCatalog.instrumentLabelForNote(value);
        } else {
          progStepSeq.tones[tIdx].group = value == 0
              ? 'ALL'
              : StepSeqCatalog.nativeGroupForTone(tIdx + 1);
        }
      }
    }
  }

  void _applyCombiRxEvent(String type, int value) {
    switch (type) {
      case 'combi_step_seq':
        final on = value != 0;
        final chIdx = _activeTxChannel.clamp(0, combiTimbres.length - 1);
        combiTimbres[chIdx].stepSeqOn = on;
        return;
      case 'combi_pad_sampler':
        final on = value != 0;
        final chIdx = _activeTxChannel.clamp(0, combiTimbres.length - 1);
        combiTimbres[chIdx].padSamplerOn = on;
        return;
      case 'combi_arp_gate':
        _combiArpGate = value.clamp(-64, 63);
        return;
      case 'combi_arp_velocity':
        _combiArpVelocity = value.clamp(-64, 63);
        return;
      case 'combi_arp_swing':
        _combiArpSwing = value.clamp(-64, 63);
        return;
      case 'combi_scale_type':
        _combiScaleType = Kross2Catalog.combiScaleTypes[
            value.clamp(0, Kross2Catalog.combiScaleTypes.length - 1)];
        return;
      case 'combi_scale_key':
        _combiScaleKey = Kross2Protocol.basicScaleKeys[
            value.clamp(0, Kross2Protocol.basicScaleKeys.length - 1)];
        return;
      case 'combi_scale_random':
        _combiScaleRandom = value.clamp(0, 7);
        return;
    }

    // Combi Arp A & Arp B (00 00 03 00 / 00 00 04 00)
    if (type.startsWith('combi_arp_a_') || type.startsWith('combi_arp_b_')) {
      final isB = type.startsWith('combi_arp_b_');
      final unit = isB ? combiArpB : combiArpA;
      final suffix = type.substring('combi_arp_a_'.length);
      switch (suffix) {
        case 'pattern':
          unit.patternNumber = Kross2Protocol.arpPatternIndexToNumber(value);
          unit.patternName = _combiArpPatternLabel(unit.patternNumber);
          return;
        case 'resolution':
          unit.resolution = Kross2Catalog.combiArpResolutions[
              value.clamp(0, Kross2Catalog.combiArpResolutions.length - 1)];
          return;
        case 'octave':
          unit.octave = value.clamp(1, 4);
          return;
        case 'sort':
          unit.sort = value != 0;
          return;
        case 'latch':
          unit.latch = value != 0;
          return;
        case 'key_sync':
          unit.keySync = value != 0;
          return;
        case 'keyboard':
          unit.keyboard = value != 0;
          return;
        case 'run':
          unit.run = value != 0;
          return;
        case 'scan_top_key':
          unit.scanTopKey = value.clamp(0, 127);
          if (unit.scanBottomKey > unit.scanTopKey) unit.scanBottomKey = unit.scanTopKey;
          return;
        case 'scan_bottom_key':
          unit.scanBottomKey = value.clamp(0, 127);
          if (unit.scanTopKey < unit.scanBottomKey) unit.scanTopKey = unit.scanBottomKey;
          return;
        case 'scan_top_vel':
          unit.scanTopVelocity = value.clamp(1, 127);
          if (unit.scanBottomVelocity > unit.scanTopVelocity) unit.scanBottomVelocity = unit.scanTopVelocity;
          return;
        case 'scan_bottom_vel':
          unit.scanBottomVelocity = value.clamp(1, 127);
          if (unit.scanTopVelocity < unit.scanBottomVelocity) unit.scanTopVelocity = unit.scanBottomVelocity;
          return;
      }
      return;
    }

    // Combi D. Drum Track (00 00 05 00) — Verified Hardware Sniffing
    if (type.startsWith('combi_drum_')) {
      switch (type) {
        case 'combi_drum_pattern_no':
          final pNo = value.clamp(0, 1023);
          combiDrumTrack.patternNo = pNo;
          _drumPatternNo = pNo;
          final db = _attachedVoiceDb;
          if (db != null && db.drumPatterns.isNotEmpty) {
            final idx = db.drumPatterns.indexWhere((d) => d.number == pNo);
            if (idx >= 0) {
              final d = db.drumPatterns[idx];
              combiDrumTrack.patternName = '${d.code} ${d.name}';
              _drumPatternName = combiDrumTrack.patternName;
              return;
            }
          }
          combiDrumTrack.patternName = pNo == 0
              ? '000 Off'
              : '${pNo.toString().padLeft(3, '0')} Pattern $pNo';
          _drumPatternName = combiDrumTrack.patternName;
          return;
        case 'combi_drum_trigger_mode':
          combiDrumTrack.triggerMode =
              CombiDrumTrackConfig.triggerModeOptions[value.clamp(0, 1)];
          return;
        case 'combi_drum_latch':
          combiDrumTrack.latch = value != 0;
          return;
        case 'combi_drum_sync':
          combiDrumTrack.sync = value != 0;
          return;
        case 'combi_drum_key_bottom':
          combiDrumTrack.keyboardBottom = value.clamp(0, combiDrumTrack.keyboardTop);
          return;
        case 'combi_drum_key_top':
          combiDrumTrack.keyboardTop = value.clamp(combiDrumTrack.keyboardBottom, 127);
          return;
        case 'combi_drum_vel_bottom':
          combiDrumTrack.velocityBottom = value.clamp(1, combiDrumTrack.velocityTop);
          return;
        case 'combi_drum_vel_top':
          combiDrumTrack.velocityTop = value.clamp(combiDrumTrack.velocityBottom, 127);
          return;
        case 'combi_drum_shift':
          combiDrumTrack.shift = value.clamp(-24, 24);
          return;
        case 'combi_drum_midi_out_ch':
          combiDrumTrack.midiOutCh = CombiDrumTrackConfig
              .midiOutChannelOptions[value.clamp(0, CombiDrumTrackConfig.midiOutChannelOptions.length - 1)];
          return;
      }
      return;
    }

    // Combi E. Step Sequencer (Grup 06, 07, 08) — Verified Hardware Sniffing
    if (type.startsWith('combi_step_')) {
      switch (type) {
        case 'combi_step_mod_velocity':
          combiStepSeq.velocity = value.clamp(1, 127);
          return;
        case 'combi_step_mod_swing':
          combiStepSeq.swing = value.clamp(-100, 100);
          _stepSeqSwing = combiStepSeq.swing;
          return;
        case 'combi_step_mod_accent':
          combiStepSeq.accent = value.clamp(0, 127);
          _stepSeqAccentLevel = combiStepSeq.accent;
          return;
        case 'combi_step_resolution':
          combiStepSeq.resolution = StepSeqCatalog.resolutions[
              value.clamp(0, StepSeqCatalog.resolutions.length - 1)];
          _stepSeqResolution = combiStepSeq.resolution;
          return;
        case 'combi_step_steps_per_beat':
          combiStepSeq.stepsPerBeat = StepSeqCatalog.stepsPerBeatOptions[
              value.clamp(0, StepSeqCatalog.stepsPerBeatOptions.length - 1)];
          return;
        case 'combi_step_length':
          combiStepSeq.length = value.clamp(1, 64);
          _stepSeqLength = combiStepSeq.activeStepCount;
          return;
      }
      final bm = RegExp(r'^combi_step_bitmask_(\d+)$').firstMatch(type);
      if (bm != null) {
        final stepIdx = (int.tryParse(bm.group(1)!) ?? 1) - 1;
        if (stepIdx >= 0 && stepIdx < 64) {
          combiStepSeq.applyStepBitmask(stepIdx, value);
        }
        return;
      }
      final tm = RegExp(r'^combi_step_t(\d+)_(instrument|group)$').firstMatch(type);
      if (tm != null) {
        final tIdx = (int.tryParse(tm.group(1)!) ?? 1) - 1;
        if (tIdx >= 0 && tIdx < combiStepSeq.tones.length) {
          if (tm.group(2) == 'instrument') {
            combiStepSeq.tones[tIdx].instrumentLabel = StepSeqCatalog.instrumentLabelForNote(value);
          } else {
            combiStepSeq.tones[tIdx].group = value == 0
                ? 'ALL'
                : StepSeqCatalog.nativeGroupForTone(tIdx + 1);
          }
        }
      }
      return;
    }

    // Combi Timbre 1..16 (00 00 [09..18] 00)
    final m = RegExp(r'^combi_t(\d+)_(.+)$').firstMatch(type);
    if (m != null) {
      final tIdx = (int.tryParse(m.group(1)!) ?? 1) - 1;
      if (tIdx < 0 || tIdx >= combiTimbres.length) return;
      final t = combiTimbres[tIdx];
      final field = m.group(2)!;
      switch (field) {
        case 'program':
          final lsb = (value ~/ 128).clamp(0, 127);
          final pc = (value % 128).clamp(0, 127);
          t.bankLsb = lsb;
          t.programChange = pc;
          if (tIdx == 15) {
            combiStepSeq.program = StepSeqCatalog.gmKitProgramFromSysExNumber(value);
          }
          final db = _attachedVoiceDb;
          if (db != null) {
            for (final v in db.programs) {
              if (v.lsb == lsb && v.programChange == pc) {
                t.bankCode = v.bankCode;
                t.programName = v.name;
                t.category = v.category;
                t.subCategory = v.subCategory;
                return;
              }
            }
          }
          t.bankCode = 'P${value.toString().padLeft(4, '0')}';
          return;
        case 'pan':
          t.pan = value.clamp(0, 127);
          if (tIdx == 15) combiStepSeq.pan = t.pan;
          return;
        case 'volume':
          t.volume = value.clamp(0, 127);
          if (tIdx == 15) {
            combiStepSeq.volume = t.volume;
            _stepSeqLevel = t.volume;
          }
          return;
        case 'status':
          const statuses = ['OFF', 'INT', 'EXT'];
          t.status = statuses[value.clamp(0, 2)];
          return;
        case 'midi_ch':
          t.midiChannel = value.clamp(1, 16);
          return;
        case 'bank_msb':
          t.bankMsb = value.clamp(0, 127);
          return;
        case 'bank_lsb':
          t.bankLsb = value.clamp(0, 127);
          return;
        case 'force_osc_mode':
          t.forceOscMode = Kross2Catalog.combiForceOscModes[
              value.clamp(0, Kross2Catalog.combiForceOscModes.length - 1)];
          return;
        case 'osc_select':
          t.oscSelect = Kross2Catalog.combiOscSelectOptions[
              value.clamp(0, Kross2Catalog.combiOscSelectOptions.length - 1)];
          return;
        case 'arp_assign':
          t.arpRunA = value == 1 || value == 3;
          t.arpRunB = value == 2 || value == 3;
          return;
        case 'portamento':
          t.portamento = value.clamp(-1, 127);
          return;
        case 'transpose':
          t.transpose = value.clamp(-60, 60);
          return;
        case 'detune':
          t.detune = value.clamp(-1200, 1200);
          return;
        case 'bend_range':
          t.bendRange = value.clamp(-25, 24);
          return;
        case 'delay_time':
          t.delayTimeMs = value.clamp(0, 97);
          return;
        case 'delay_base_note':
          t.delayBaseNote = Kross2Catalog.combiDelayBaseNotes[
              value.clamp(0, Kross2Catalog.combiDelayBaseNotes.length - 1)];
          return;
        case 'delay_tempo_sync':
          t.delayTempoSync = value != 0;
          return;
        case 'delay_note_times':
          t.delayNoteTimes = value.clamp(1, 32);
          return;
        case 'filter_pc':
          t.filterProgramChange = value != 0;
          return;
        case 'filter_at':
          t.filterAfterTouch = value != 0;
          return;
        case 'filter_damper':
          t.filterDamper = value != 0;
          return;
        case 'filter_porta_sw':
          t.filterPortamentoSw = value != 0;
          return;
        case 'filter_pitch_bend':
          t.filterPitchBend = value != 0;
          return;
        case 'filter_mod_wheel':
          t.filterModWheel = value != 0;
          return;
        case 'filter_js_ams':
          t.filterJsAms = value != 0;
          return;
        case 'filter_ribbon':
          t.filterRibbon = value != 0;
          return;
        case 'filter_sw1':
          t.filterSw1 = value != 0;
          return;
        case 'filter_sw2':
          t.filterSw2 = value != 0;
          return;
        case 'filter_foot_sw':
          t.filterFootSwitch = value != 0;
          return;
        case 'filter_foot_pedal':
          t.filterFootPedal = value != 0;
          return;
        case 'filter_other_cc':
          t.filterOtherCc = value != 0;
          return;
        case 'mute':
          t.muted = value != 0;
          if (tIdx == 15) {
            combiStepSeq.play = !t.muted;
            _stepSeqMixPlay = combiStepSeq.play;
          }
          return;
        case 'solo':
          t.solo = value != 0;
          return;
        case 'ifx_bus_select':
          t.ifxBusSelect = Kross2Protocol.combiTimbreBusSelectFromSysEx(value);
          return;
        case 'ifx_ctrl_bus':
          t.ifxCtrlBus = CombiTimbreConfig.ifxCtrlBusOptions[
              value.clamp(0, CombiTimbreConfig.ifxCtrlBusOptions.length - 1)];
          return;
        case 'ifx_send1':
          t.ifxSend1 = value.clamp(0, 127);
          return;
        case 'ifx_send2':
          t.ifxSend2 = value.clamp(0, 127);
          return;
        case 'key_top':
          t.keyTop = value.clamp(t.keyBottom, 127);
          return;
        case 'key_top_slope':
          t.keyTopSlope = value.clamp(0, 127);
          return;
        case 'key_bottom_slope':
          t.keyBottomSlope = value.clamp(0, 127);
          return;
        case 'key_bottom':
          t.keyBottom = value.clamp(0, t.keyTop);
          return;
        case 'vel_top':
          t.velTop = value.clamp(t.velBottom, 127);
          return;
        case 'vel_top_slope':
          t.velTopSlope = value.clamp(0, 127);
          return;
        case 'vel_bottom_slope':
          t.velBottomSlope = value.clamp(0, 127);
          return;
        case 'vel_bottom':
          t.velBottom = value.clamp(1, t.velTop);
          return;
        case 'tone_cutoff':
          t.toneCutoff = value.clamp(-64, 64);
          return;
        case 'tone_resonance':
          t.toneResonance = value.clamp(-64, 64);
          return;
        case 'tone_eg_int':
          t.toneEgIntensity = value.clamp(-64, 64);
          return;
        case 'tone_vel_int':
          t.toneVel = value.clamp(-64, 64);
          return;
        case 'eg_attack':
          t.egAttack = value.clamp(-64, 64);
          return;
        case 'eg_decay':
          t.egDecay = value.clamp(-64, 64);
          return;
        case 'eg_sustain':
          t.egSustain = value.clamp(-64, 64);
          return;
        case 'eg_release':
          t.egRelease = value.clamp(-64, 64);
          return;
      }
    }
  }

  String _combiArpPatternLabel(int patternNumber) {
    switch (patternNumber) {
      case -5:
        return 'Preset: UP';
      case -4:
        return 'Preset: Down';
      case -3:
        return 'Preset: ALT1';
      case -2:
        return 'Preset: ALT2';
      case -1:
        return 'Preset: Random';
    }
    final db = _attachedVoiceDb;
    if (db != null) {
      for (final p in db.arpPatterns) {
        if (p.number == patternNumber) {
          return '${p.code}: ${p.name}';
        }
      }
    }
    final code = patternNumber.clamp(0, 1279).toString().padLeft(4, '0');
    return '$code: InitArpPattern';
  }

  void _applyFxRxEvent(String type, int value) {
    // 16-1 BUS & 16-2 SEND
    switch (type) {
      case 'fx_bus_select':
        _progBusSelect = ProgFxRoutingSchema.busSelectOptions[value.clamp(0, ProgFxRoutingSchema.busSelectOptions.length - 1)];
        return;
      case 'fx_ctrl_bus':
        _progFxCtrlBus = ProgFxRoutingSchema.fxCtrlBusOptions[value.clamp(0, ProgFxRoutingSchema.fxCtrlBusOptions.length - 1)];
        return;
      case 'fx_use_drumkit':
        _progUseDrumKitSetting = value != 0;
        return;
      case 'fx_osc1_send1':
        _osc1SendToMfx1 = value.clamp(0, 127);
        return;
      case 'fx_osc1_send2':
        _osc1SendToMfx2 = value.clamp(0, 127);
        return;
      case 'fx_osc2_send1':
        _osc2SendToMfx1 = value.clamp(0, 127);
        return;
      case 'fx_osc2_send2':
        _osc2SendToMfx2 = value.clamp(0, 127);
        return;
      case 'fx_mfx_chain':
        _mfxChainOn = !isMfx2DisabledByDoubleSize && value != 0;
        return;
      case 'fx_mfx_chain_level':
        _mfxChainLevel = value.clamp(0, 127);
        return;
    }

    // 16-3/4 IFX1..5 Setup & 17-1..5 IFX Dynamic Params
    final ifxParamMatch = RegExp(r'^fx_ifx([1-5])_p_(\d+)$').firstMatch(type);
    if (ifxParamMatch != null) {
      final slotIdx = int.parse(ifxParamMatch.group(1)!) - 1;
      final paramIdx = int.parse(ifxParamMatch.group(2)!);
      _applyDynamicFxParamRx(ifxSlots[slotIdx], paramIdx, value);
      return;
    }
    final ifxSetupMatch = RegExp(r'^fx_ifx([1-5])_(.+)$').firstMatch(type);
    if (ifxSetupMatch != null) {
      final slotIdx = int.parse(ifxSetupMatch.group(1)!) - 1;
      final field = ifxSetupMatch.group(2)!;
      final cur = ifxSlots[slotIdx];
      switch (field) {
        case 'effect':
          final nextId = value.clamp(0, Kross2Catalog.ifxMfxEffects.length - 1);
          if (slotIdx == 4 && Kross2Catalog.isDoubleSizeEffect(nextId)) return;
          ifxSlots[slotIdx] = cur.copyWith(effectTypeId: nextId);
          _resetSlotEffectBinding(cur.slot, nextId);
          if (slotIdx < 4 && Kross2Catalog.isDoubleSizeEffect(nextId)) {
            ifxSlots[slotIdx + 1] = ifxSlots[slotIdx + 1].copyWith(enabled: false, chainNext: false);
          }
          return;
        case 'on':
          ifxSlots[slotIdx] = cur.copyWith(enabled: value != 0);
          return;
        case 'pan':
          ifxSlots[slotIdx] = cur.copyWith(pan: value.clamp(0, 127));
          return;
        case 'bus':
          ifxSlots[slotIdx] = cur.copyWith(
            busSelect: ProgFxRoutingSchema.postIfxBusOptions[value.clamp(0, ProgFxRoutingSchema.postIfxBusOptions.length - 1)],
          );
          return;
        case 'send1':
          ifxSlots[slotIdx] = cur.copyWith(send1: value.clamp(0, 127));
          return;
        case 'send2':
          ifxSlots[slotIdx] = cur.copyWith(send2: value.clamp(0, 127));
          return;
        case 'fxctrl':
          ifxSlots[slotIdx] = cur.copyWith(
            fxControlBus: ProgFxRoutingSchema.fxCtrlBusOptions[value.clamp(0, ProgFxRoutingSchema.fxCtrlBusOptions.length - 1)],
          );
          return;
        case 'chain':
          if (slotIdx < 4) {
            ifxSlots[slotIdx] = cur.copyWith(chainNext: value != 0);
          }
          return;
        case 'chain_to':
          final targets = ProgFxRoutingSchema.chainToTargetsFor(slotIdx + 1);
          if (targets.isNotEmpty) {
            final targetSlot = targets[value.clamp(0, targets.length - 1)];
            ifxSlots[slotIdx] = cur.copyWith(chainTo: targetSlot);
          }
          return;
        case 'control_ch':
          ifxSlots[slotIdx] = cur.copyWith(
            controlCh: Kross2EffectSlot.combiControlChOptions[
                value.clamp(0, Kross2EffectSlot.combiControlChOptions.length - 1)],
          );
          return;
      }
      return;
    }

    // 18-2..3 MFX Dynamic Params
    final mfxParamMatch = RegExp(r'^fx_mfx([1-2])_p_(\d+)$').firstMatch(type);
    if (mfxParamMatch != null) {
      final slotIdx = int.parse(mfxParamMatch.group(1)!) - 1;
      final paramIdx = int.parse(mfxParamMatch.group(2)!);
      _applyDynamicFxParamRx(mfxSlots[slotIdx], paramIdx, value);
      return;
    }

    // 18-1 MFX1..2 Setup
    final mfxSetupMatch = RegExp(r'^fx_mfx([1-2])_(.+)$').firstMatch(type);
    if (mfxSetupMatch != null) {
      final slotIdx = int.parse(mfxSetupMatch.group(1)!) - 1;
      final field = mfxSetupMatch.group(2)!;
      final cur = mfxSlots[slotIdx];
      switch (field) {
        case 'effect':
          final nextId = value.clamp(0, Kross2Catalog.ifxMfxEffects.length - 1);
          if (!Kross2Catalog.isEffectAllowedForSlot(cur.slot, nextId)) return;
          mfxSlots[slotIdx] = cur.copyWith(effectTypeId: nextId);
          _resetSlotEffectBinding(cur.slot, nextId);
          if (slotIdx == 0 && Kross2Catalog.isDoubleSizeEffect(nextId)) {
            mfxSlots[1] = mfxSlots[1].copyWith(enabled: false);
            _mfxChainOn = false;
          }
          return;
        case 'on':
          mfxSlots[slotIdx] = cur.copyWith(enabled: value != 0);
          return;
        case 'return':
          mfxSlots[slotIdx] = cur.copyWith(returnLevel: value.clamp(0, 127));
          return;
      }
    }
  }

  void _applyDynamicFxParamRx(Kross2EffectSlot slot, int paramIdx, int rawVal) {
    final schema = Kross2EffectSchemas.schemaForEffectId(
      slot.effectTypeId,
      forceGenericFallback: isFxSlotGenericFallback(slot.slot),
    );
    final param = schema.cast<Map<String, dynamic>?>().firstWhere(
          (p) => p?['paramIndex'] == paramIdx,
          orElse: () => null,
        );
    if (param == null) return;
    final key = param['key'] as String;
    final type = param['type'] as String;
    final map = fxParamsForSlot(slot.slot, slot.effectTypeId);

    switch (type) {
      case 'enum':
        final opts = param['options'] as List;
        final rawOffset = (param['rawOffset'] as int?) ?? 0;
        map[key] = (rawVal - rawOffset).clamp(0, opts.length - 1);
        break;
      case 'dmod_source':
        map[key] = Kross2Catalog.dmodSources[rawVal.clamp(0, Kross2Catalog.dmodSources.length - 1)];
        break;
      case 'bool':
        map[key] = rawVal != 0;
        break;
      case 'double':
        final min = (param['min'] as num).toDouble();
        final max = (param['max'] as num).toDouble();
        final step = ((param['step'] as num?) ?? 0.5).toDouble();
        final rawBase = (param['rawBase'] as num?)?.toDouble() ?? 0.0;
        map[key] = double.parse((rawBase + rawVal * step).clamp(min, max).toStringAsFixed(2));
        break;
      case 'freq_hz':
      case 'bpm':
        final min = (param['min'] as num).toDouble();
        final max = (param['max'] as num).toDouble();
        map[key] = rawVal.toDouble().clamp(min, max);
        break;
      default:
        final min = (param['min'] as num? ?? 0).toInt();
        final max = (param['max'] as num? ?? 100).toInt();
        map[key] = rawVal.clamp(min, max);
        break;
    }
  }

  void _applyFilterRxEvent(String type, int value) {
    final isF2 = type.startsWith('filter2_');
    final sec = isF2 ? filter2 : filter1;
    var key = type.substring('filter1_'.length);
    FilterUnitState unit = sec.filterA;
    if (key.startsWith('a_')) {
      unit = sec.filterA;
      key = key.substring(2);
    } else if (key.startsWith('b_')) {
      unit = sec.filterB;
      key = key.substring(2);
    }
    switch (key) {
      case 'routing':
        sec.routing = Kross2Catalog.filterRoutings[value.clamp(0, Kross2Catalog.filterRoutings.length - 1)];
        break;
      case 'type':
        unit.type = Kross2Catalog.filterTypes[value.clamp(0, Kross2Catalog.filterTypes.length - 1)];
        break;
      case 'bypass':
        unit.bypass = value != 0;
        break;
      case 'trim':
        unit.trim = value.clamp(0, 99);
        break;
      case 'out_level':
        unit.outputLevel = value.clamp(0, 99);
        break;
      case 'out_ams':
        unit.outAmsSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'out_ams_int':
        unit.outAmsIntensity = value.clamp(-99, 99);
        break;
      case 'eg_int':
        if (unit == sec.filterB) {
          sec.intToB = value.clamp(-99, 99);
        } else {
          sec.intToA = value.clamp(-99, 99);
        }
        break;
      case 'eg_ams':
        sec.egAmsSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'eg_ams_int':
        if (unit == sec.filterB) {
          sec.egAmsIntToB = value.clamp(-99, 99);
        } else {
          sec.egAmsIntToA = value.clamp(-99, 99);
        }
        break;
      case 'kt_int':
        if (unit == sec.filterB) {
          sec.keyboardTrack.intensityToB = value.clamp(-99, 99);
        } else {
          sec.keyboardTrack.intensityToA = value.clamp(-99, 99);
        }
        break;
      case 'lfo1_int':
        if (unit == sec.filterB) {
          sec.lfo1Mod.intToB = value.clamp(-99, 99);
        } else {
          sec.lfo1Mod.intToA = value.clamp(-99, 99);
        }
        break;
      case 'lfo1_jsy':
        if (unit == sec.filterB) {
          sec.lfo1Mod.jsYIntToB = value.clamp(-99, 99);
        } else {
          sec.lfo1Mod.jsYIntToA = value.clamp(-99, 99);
        }
        break;
      case 'lfo1_ams':
        sec.lfo1Mod.amsSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'lfo1_ams_int':
        if (unit == sec.filterB) {
          sec.lfo1Mod.amsIntToB = value.clamp(-99, 99);
        } else {
          sec.lfo1Mod.amsIntToA = value.clamp(-99, 99);
        }
        break;
      case 'lfo2_int':
        if (unit == sec.filterB) {
          sec.lfo2Mod.intToB = value.clamp(-99, 99);
        } else {
          sec.lfo2Mod.intToA = value.clamp(-99, 99);
        }
        break;
      case 'lfo2_jsy':
        if (unit == sec.filterB) {
          sec.lfo2Mod.jsYIntToB = value.clamp(-99, 99);
        } else {
          sec.lfo2Mod.jsYIntToA = value.clamp(-99, 99);
        }
        break;
      case 'lfo2_ams':
        sec.lfo2Mod.amsSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'lfo2_ams_int':
        if (unit == sec.filterB) {
          sec.lfo2Mod.amsIntToB = value.clamp(-99, 99);
        } else {
          sec.lfo2Mod.amsIntToA = value.clamp(-99, 99);
        }
        break;
      case 'clfo_int':
        if (unit == sec.filterB) {
          sec.commonLfoMod.intToB = value.clamp(-99, 99);
        } else {
          sec.commonLfoMod.intToA = value.clamp(-99, 99);
        }
        break;
      case 'clfo_jsy':
        if (unit == sec.filterB) {
          sec.commonLfoMod.jsYIntToB = value.clamp(-99, 99);
        } else {
          sec.commonLfoMod.jsYIntToA = value.clamp(-99, 99);
        }
        break;
      case 'clfo_ams':
        sec.commonLfoMod.amsSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'clfo_ams_int':
        if (unit == sec.filterB) {
          sec.commonLfoMod.amsIntToB = value.clamp(-99, 99);
        } else {
          sec.commonLfoMod.amsIntToA = value.clamp(-99, 99);
        }
        break;
      case 'cutoff':
        unit.frequency = value.clamp(0, 99);
        break;
      case 'resonance':
        unit.resonance = value.clamp(0, 99);
        break;
      case 'res_ams':
        unit.amsSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'res_ams_int':
        unit.amsIntensity = value.clamp(-99, 99);
        break;
      case 'freq_ams1':
        unit.modAms1Source = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'freq_ams1_int':
        unit.modAms1Intensity = value.clamp(-99, 99);
        break;
      case 'freq_ams2':
        unit.modAms2Source = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'freq_ams2_int':
        unit.modAms2Intensity = value.clamp(-99, 99);
        break;
      case 'vel_to_eg':
        if (unit == sec.filterB) {
          sec.velToB = value.clamp(-99, 99);
        } else {
          sec.velToA = value.clamp(-99, 99);
        }
        break;
      case 'kt_low':
        sec.keyboardTrack.setLowKey(value.clamp(0, 127));
        break;
      case 'kt_center':
        sec.keyboardTrack.setCenterKey(value.clamp(0, 127));
        break;
      case 'kt_high':
        sec.keyboardTrack.setHighKey(value.clamp(0, 127));
        break;
      case 'kt_ramp_low':
        sec.keyboardTrack.bottomLow = value.clamp(-100, 100);
        break;
      case 'kt_ramp_low_ctr':
        sec.keyboardTrack.lowCenter = value.clamp(-100, 100);
        break;
      case 'kt_ramp_ctr_high':
        sec.keyboardTrack.centerHigh = value.clamp(-100, 100);
        break;
      case 'kt_ramp_high':
        sec.keyboardTrack.highTop = value.clamp(-100, 100);
        break;
      case 'eg_start':
        sec.eg.startLevel = value.clamp(-99, 99);
        break;
      case 'eg_atk_time':
        sec.eg.attackTime = value.clamp(0, 99);
        break;
      case 'eg_atk_level':
        sec.eg.attackLevel = value.clamp(-99, 99);
        break;
      case 'eg_dcy_time':
        sec.eg.decayTime = value.clamp(0, 99);
        break;
      case 'eg_brk_level':
        sec.eg.breakLevel = value.clamp(-99, 99);
        break;
      case 'eg_slp_time':
        sec.eg.slopeTime = value.clamp(0, 99);
        break;
      case 'eg_sustain':
        sec.eg.sustainLevel = value.clamp(-99, 99);
        break;
      case 'eg_rel_time':
        sec.eg.releaseTime = value.clamp(0, 99);
        break;
      case 'eg_rel_level':
        sec.eg.releaseLevel = value.clamp(-99, 99);
        break;
      case 'eg_lmod_ams':
        sec.eg.levelModSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'eg_lmod_start':
        sec.eg.levelModStart = value.clamp(-99, 99);
        break;
      case 'eg_lmod_atk':
        sec.eg.levelModAttack = value.clamp(-99, 99);
        break;
      case 'eg_lmod_brk':
        sec.eg.levelModBreak = value.clamp(-99, 99);
        break;
      case 'eg_tmod1_ams':
        sec.eg.timeModSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'eg_tmod1_atk':
        sec.eg.timeModStart = value.clamp(-99, 99);
        break;
      case 'eg_tmod1_dcy':
        sec.eg.timeModDecay = value.clamp(-99, 99);
        break;
      case 'eg_tmod1_slp':
        sec.eg.timeModSlope = value.clamp(-99, 99);
        break;
      case 'eg_tmod1_rel':
        sec.eg.timeModRelease = value.clamp(-99, 99);
        break;
      case 'eg_tmod2_ams':
        sec.eg.timeMod2Source = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'eg_tmod2_atk':
        sec.eg.timeMod2Attack = value.clamp(-99, 99);
        break;
      case 'eg_tmod2_dcy':
        sec.eg.timeMod2Decay = value.clamp(-99, 99);
        break;
      case 'eg_tmod2_slp':
        sec.eg.timeMod2Slope = value.clamp(-99, 99);
        break;
      case 'eg_tmod2_rel':
        sec.eg.timeMod2Release = value.clamp(-99, 99);
        break;
      case 'eg_tmod3_ams':
        sec.eg.timeMod3Source = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'eg_tmod3_atk':
        sec.eg.timeMod3Attack = value.clamp(-99, 99);
        break;
      case 'eg_tmod3_dcy':
        sec.eg.timeMod3Decay = value.clamp(-99, 99);
        break;
      case 'eg_tmod3_slp':
        sec.eg.timeMod3Slope = value.clamp(-99, 99);
        break;
      case 'eg_tmod3_rel':
        sec.eg.timeMod3Release = value.clamp(-99, 99);
        break;
      case 'eg_atk_curve':
        sec.eg.attackCurve = value.clamp(0, 10);
        break;
      case 'eg_dcy_curve':
        sec.eg.decayCurve = value.clamp(0, 10);
        break;
      case 'eg_slp_curve':
        sec.eg.slopeCurve = value.clamp(0, 10);
        break;
      case 'eg_rel_curve':
        sec.eg.releaseCurve = value.clamp(0, 10);
        break;
      case 'eg_reset_ams':
        sec.eg.egResetAms = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'eg_reset_threshold':
        sec.eg.egResetThreshold = value.clamp(-99, 99);
        break;
    }
  }

  void _applyAmpRxEvent(String type, int value) {
    final isA2 = type.startsWith('amp2_');
    final sec = isA2 ? amp2 : amp1;
    final key = type.substring('amp1_'.length);
    switch (key) {
      case 'level':
        sec.level = value.clamp(0, 127);
        break;
      case 'pan':
        sec.pan = value.clamp(0, 127);
        break;
      case 'pan_ams':
        sec.panAmsSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'pan_ams_int':
        sec.panAmsIntensity = value.clamp(-99, 99);
        break;
      case 'use_drumkit':
        sec.useDrumKitSetting = value != 0;
        break;
      case 'vel_int':
        sec.velInt = value.clamp(-99, 99);
        break;
      case 'mod_ams':
        sec.modSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'mod_ams_int':
        sec.modInt = value.clamp(-99, 99);
        break;
      case 'lfo1_int':
        sec.lfo1Int = value.clamp(-99, 99);
        break;
      case 'lfo1_ams':
        sec.lfo1AmsSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'lfo1_ams_int':
        sec.lfo1AmsInt = value.clamp(-99, 99);
        break;
      case 'lfo2_int':
        sec.lfo2Int = value.clamp(-99, 99);
        break;
      case 'lfo2_ams':
        sec.lfo2AmsSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'lfo2_ams_int':
        sec.lfo2AmsInt = value.clamp(-99, 99);
        break;
      case 'kt_low':
        sec.keyboardTrack.setLowKey(value.clamp(0, 127));
        break;
      case 'kt_center':
        sec.keyboardTrack.setCenterKey(value.clamp(0, 127));
        break;
      case 'kt_high':
        sec.keyboardTrack.setHighKey(value.clamp(0, 127));
        break;
      case 'kt_ramp_low':
        sec.keyboardTrack.bottomLow = value.clamp(-100, 100);
        break;
      case 'kt_ramp_low_ctr':
        sec.keyboardTrack.lowCenter = value.clamp(-100, 100);
        break;
      case 'kt_ramp_ctr_high':
        sec.keyboardTrack.centerHigh = value.clamp(-100, 100);
        break;
      case 'kt_ramp_high':
        sec.keyboardTrack.highTop = value.clamp(-100, 100);
        break;
      case 'eg_start':
        sec.eg.startLevel = value.clamp(0, 99);
        break;
      case 'eg_atk_time':
        sec.eg.attackTime = value.clamp(0, 99);
        break;
      case 'eg_atk_level':
        sec.eg.attackLevel = value.clamp(0, 99);
        break;
      case 'eg_dcy_time':
        sec.eg.decayTime = value.clamp(0, 99);
        break;
      case 'eg_brk_level':
        sec.eg.breakLevel = value.clamp(0, 99);
        break;
      case 'eg_slp_time':
        sec.eg.slopeTime = value.clamp(0, 99);
        break;
      case 'eg_sustain':
        sec.eg.sustainLevel = value.clamp(0, 99);
        break;
      case 'eg_rel_time':
        sec.eg.releaseTime = value.clamp(0, 99);
        break;
      case 'eg_lmod_ams':
        sec.eg.levelModSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'eg_lmod_start':
        sec.eg.levelModStart = value.clamp(-99, 99);
        break;
      case 'eg_lmod_atk':
        sec.eg.levelModAttack = value.clamp(-99, 99);
        break;
      case 'eg_lmod_brk':
        sec.eg.levelModBreak = value.clamp(-99, 99);
        break;
      case 'eg_tmod1_ams':
        sec.timeModAms[0].source = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'eg_tmod1_atk':
        sec.timeModAms[0].start = value.clamp(-99, 99);
        break;
      case 'eg_tmod1_dcy':
        sec.timeModAms[0].decay = value.clamp(-99, 99);
        break;
      case 'eg_tmod1_slp':
        sec.timeModAms[0].slope = value.clamp(-99, 99);
        break;
      case 'eg_tmod1_rel':
        sec.timeModAms[0].release = value.clamp(-99, 99);
        break;
      case 'eg_tmod2_ams':
        sec.timeModAms[1].source = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'eg_tmod2_atk':
        sec.timeModAms[1].start = value.clamp(-99, 99);
        break;
      case 'eg_tmod2_dcy':
        sec.timeModAms[1].decay = value.clamp(-99, 99);
        break;
      case 'eg_tmod2_slp':
        sec.timeModAms[1].slope = value.clamp(-99, 99);
        break;
      case 'eg_tmod2_rel':
        sec.timeModAms[1].release = value.clamp(-99, 99);
        break;
      case 'eg_tmod3_ams':
        sec.timeModAms[2].source = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'eg_tmod3_atk':
        sec.timeModAms[2].start = value.clamp(-99, 99);
        break;
      case 'eg_tmod3_dcy':
        sec.timeModAms[2].decay = value.clamp(-99, 99);
        break;
      case 'eg_tmod3_slp':
        sec.timeModAms[2].slope = value.clamp(-99, 99);
        break;
      case 'eg_tmod3_rel':
        sec.timeModAms[2].release = value.clamp(-99, 99);
        break;
      case 'eg_reset_ams':
        sec.eg.egResetAms = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'eg_reset_threshold':
        sec.eg.egResetThreshold = value.clamp(-99, 99);
        break;
      case 'eg_atk_curve':
        sec.eg.attackCurve = value.clamp(0, 10);
        break;
      case 'eg_dcy_curve':
        sec.eg.decayCurve = value.clamp(0, 10);
        break;
      case 'eg_slp_curve':
        sec.eg.slopeCurve = value.clamp(0, 10);
        break;
      case 'eg_rel_curve':
        sec.eg.releaseCurve = value.clamp(0, 10);
        break;
    }
  }

  void _applyLfoRxEvent(String type, int value) {
    final LfoUnitState unit;
    final String key;
    if (type.startsWith('osc1_lfo1_')) {
      unit = osc1Lfo1;
      key = type.substring('osc1_lfo1_'.length);
    } else if (type.startsWith('osc1_lfo2_')) {
      unit = osc1Lfo2;
      key = type.substring('osc1_lfo2_'.length);
    } else if (type.startsWith('osc2_lfo1_')) {
      unit = osc2Lfo1;
      key = type.substring('osc2_lfo1_'.length);
    } else if (type.startsWith('osc2_lfo2_')) {
      unit = osc2Lfo2;
      key = type.substring('osc2_lfo2_'.length);
    } else {
      unit = commonLfo;
      key = type.substring('common_lfo_'.length);
    }
    switch (key) {
      case 'waveform':
        unit.waveform = Kross2Catalog.lfoWaveforms[value.clamp(0, Kross2Catalog.lfoWaveforms.length - 1)];
        break;
      case 'stop':
        unit.stop = value != 0;
        break;
      case 'key_sync':
        unit.keySync = value != 0;
        break;
      case 'frequency':
        unit.frequency = value.clamp(0, 99);
        break;
      case 'phase':
        unit.randomPhase = false;
        unit.startPhase = value.clamp(-180, 180);
        break;
      case 'shape':
        unit.shape = value.clamp(-99, 99);
        break;
      case 'shape_ams':
        unit.shapeAmsSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'shape_ams_int':
        unit.shapeAmsInt = value.clamp(-99, 99);
        break;
      case 'offset':
        unit.offset = value.clamp(-99, 99);
        break;
      case 'delay':
        unit.delay = value.clamp(0, 99);
        break;
      case 'fade':
        unit.fade = value.clamp(0, 99);
        break;
      case 'reset_ams':
        unit.resetAmsSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'fmod_ams1':
        unit.freqAms1Source = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'fmod_ams1_int':
        unit.freqAms1Int = value.clamp(-99, 99);
        break;
      case 'fmod_ams1_intmod':
        unit.freqAms1IntModSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'fmod_ams1_intmod_int':
        unit.freqAms1IntModInt = value.clamp(-99, 99);
        break;
      case 'fmod_ams2':
        unit.freqAms2Source = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
        break;
      case 'fmod_ams2_int':
        unit.freqAms2Int = value.clamp(-99, 99);
        break;
      case 'midi_sync':
        unit.midiSync = value != 0;
        break;
      case 'base_note':
        unit.baseNote = Kross2Catalog.lfoBaseNotes[value.clamp(0, Kross2Catalog.lfoBaseNotes.length - 1)];
        break;
      case 'times':
        unit.times = value.clamp(1, 32);
        break;
    }
  }

  void _applyAmsAndCommonKtRxEvent(String type, int value) {
    const mixerTypes = Kross2Catalog.amsMixerTypes;
    AmsMixerUnit? u;
    String key = '';
    if (type.startsWith('osc1_ams_mix1_')) {
      u = osc1AmsMix1;
      key = type.substring('osc1_ams_mix1_'.length);
    } else if (type.startsWith('osc1_ams_mix2_')) {
      u = amsMix2;
      key = type.substring('osc1_ams_mix2_'.length);
    } else if (type.startsWith('osc2_ams_mix1_')) {
      u = osc2AmsMix1;
      key = type.substring('osc2_ams_mix1_'.length);
    } else if (type.startsWith('osc2_ams_mix2_')) {
      u = osc2AmsMix2;
      key = type.substring('osc2_ams_mix2_'.length);
    }
    if (u != null) {
      switch (key) {
        case 'type':
          u.mixerType = mixerTypes[value.clamp(0, mixerTypes.length - 1)];
          break;
        case 'a_src':
          u.amsA = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
          break;
        case 'a_amt':
          u.amountA = value.clamp(-99, 99);
          break;
        case 'b_src':
          u.amsB = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
          break;
        case 'b_amt':
          u.amountB = value.clamp(-99, 99);
          break;
        case 'offset':
          u.offsetValue = value.clamp(-199, 199);
          break;
        case 'offset_amt':
          u.offsetAmount = value.clamp(-199, 199);
          break;
        case 'smooth_atk':
          u.smoothAttack = value.clamp(0, 99);
          break;
        case 'smooth_dcy':
          u.smoothDecay = value.clamp(0, 99);
          break;
        case 'shape':
          u.shapeValue = value.clamp(-99, 99);
          break;
        case 'shape_mode':
          u.shapeMode = value != 0 ? 'Asymmetric' : 'Symmetric';
          break;
        case 'quant_steps':
          u.quantizeSteps = value.clamp(2, 32);
          break;
        case 'gate_src':
          u.gateSource = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
          break;
        case 'gate_note_on':
          u.gateNoteOnOnly = value != 0;
          break;
        case 'gate_thresh':
          u.gateThreshold = value.clamp(-99, 99);
          break;
        case 'gate_below_mode':
          u.gateBelowIsAms = value != 0;
          break;
        case 'gate_below_fixed':
          u.gateBelowFixed = value.clamp(-99, 99);
          break;
        case 'gate_atabv_mode':
          u.gateAtAbvIsAms = value != 0;
          break;
        case 'gate_atabv_fixed':
          u.gateAtAbvFixed = value.clamp(-99, 99);
          break;
        case 'gate_below_ams':
          u.gateBelowAms = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
          break;
        case 'gate_atabv_ams':
          u.gateAtAbvAms = Kross2Catalog.amsSources[value.clamp(0, Kross2Catalog.amsSources.length - 1)];
          break;
      }
      return;
    }
    if (type.startsWith('ckeytrk')) {
          final isKt2 = type.startsWith('ckeytrk2_');
          final kt = isKt2 ? commonKeyTrack2 : commonKeyTrack1;
          final field = type.substring('ckeytrk1_'.length);
          switch (field) {
            case 'low':
              kt.setLowKey(value.clamp(0, 127));
              break;
            case 'center':
              kt.setCenterKey(value.clamp(0, 127));
              break;
            case 'high':
              kt.setHighKey(value.clamp(0, 127));
              break;
            case 'ramp_low':
              kt.bottomLow = value.clamp(-100, 100);
              break;
            case 'ramp_low_ctr':
              kt.lowCenter = value.clamp(-100, 100);
              break;
            case 'ramp_ctr_high':
              kt.centerHigh = value.clamp(-100, 100);
              break;
            case 'ramp_high':
              kt.highTop = value.clamp(-100, 100);
              break;
          }
    }
  }

  void _applyOscMultisampleRxEvent(String type, int value) {
    final m = RegExp(r'^osc([12])_ms([0-3])_(.+)$').firstMatch(type);
    if (m == null) return;
    final oscNum = int.parse(m.group(1)!);
    final msIdx = int.parse(m.group(2)!);
    final field = m.group(3)!;
    final z = (oscNum == 2 ? osc2 : osc1).zones[msIdx];
    switch (field) {
      case 'enable':
        z.enabled = value != 0;
        break;
      case 'bank':
        z.bank = Kross2Protocol.multisampleBankNameForId(value);
        final bankDb = _attachedVoiceDb;
        if (bankDb != null) {
          for (final ms in bankDb.multisamplesForBank(z.bank)) {
            if (ms.number == z.msNumber) {
              z.name = ms.name;
              break;
            }
          }
        }
        break;
      case 'level':
        z.level = value.clamp(0, 127);
        break;
      case 'number':
        z.msNumber = value.clamp(0, 2047);
        final db = _attachedVoiceDb;
        if (db != null) {
          for (final ms in db.multisamplesForBank(z.bank)) {
            if (ms.number == z.msNumber) {
              z.name = ms.name;
              break;
            }
          }
        }
        break;
      case 'sub':
        // Sub-index 00 04 (+6 per MS) pasangan 00 00 dari hardware tidak menimpa z.msNumber.
        break;
      case 'reverse':
        z.reverse = value != 0;
        break;
      case 'bottom_vel':
        z.bottomVel = value.clamp(1, 127);
        z.zoneBottom = z.bottomVel;
        if (z.zoneTop < z.zoneBottom) z.zoneTop = z.zoneBottom;
        if (oscNum == 1 && msIdx == 3) {
          _osc1DelayMs = Kross2Protocol.noteOnDelayByteToMs(value);
        }
        break;
      case 'xfade':
        z.crossfade = value.clamp(0, 127);
        if (oscNum == 1 && msIdx == 3) {
          _osc1NoteOnMode = value != 0 ? 'Key+Damper' : 'Key';
        }
        break;
      case 'curve':
        z.curve = Kross2Protocol.msVelocityCurves[value.clamp(0, 2)];
        break;
    }
  }

  void _pulseChannelActivity(int ch) {
    if (_isDisposed || ch < 0 || ch >= 16) return;
    channelSlots[ch].active = true;
    notifyListeners();
    Future.delayed(const Duration(milliseconds: 220), () {
      if (_isDisposed) return;
      channelSlots[ch].active = false;
      notifyListeners();
    });
  }

  static String _bankIdToLabel(int bankId) {
    return switch (bankId) {
      0 => 'A',
      1 => 'B',
      2 => 'C',
      3 => 'D',
      4 => 'E',
      5 => 'F',
      6 => 'G',
      0x40 => 'UA',
      0x41 => 'UB',
      0x42 => 'UC',
      0x43 => 'UD',
      _ => 'A',
    };
  }

  void _syncFromCombiDump(ParsedCombiDump dump) {
    if (dump.patchName.isNotEmpty) {
      _patchName = dump.patchName;
      channelSlots[_activeTxChannel].voiceName = dump.patchName;
      if (_activeFavoriteIndex != null) {
        _attachedVoiceDb?.upsertSingleHardwareFavorite(
          _activeFavoriteIndex!,
          dump.patchName,
          mode: 'COMBI',
          bankCode: _patchNumber,
        );
      }
    }
    if (_mode != 'FAVORITES') _mode = 'COMBI';
    if (dump.ifx.length == 5) {
      ifxSlots = List.of(dump.ifx);
      _syncFxSlotsBinding(ifxSlots);
      _ifxAllOn = dump.ifx.any((s) => s.enabled);
    }
    if (dump.mfx.length == 2) {
      mfxSlots = List.of(dump.mfx);
      _syncFxSlotsBinding(mfxSlots);
      _mfxAllOn = dump.mfx.any((s) => s.enabled);
      _rtMasterFxOn = _mfxAllOn;
    }
    for (int i = 0; i < dump.timbres.length && i < combiTimbres.length; i++) {
      final snap = dump.timbres[i];
      final dst = combiTimbres[i];
      dst.status = snap.status;
      dst.midiChannel = snap.midiChannel.clamp(1, 16);
      dst.bankCode = '${_bankIdToLabel(snap.bankId)}${snap.programNo.toString().padLeft(3, '0')}';
      dst.volume = snap.volume.clamp(0, 127);
      dst.pan = snap.pan.clamp(0, 127);
      dst.keyBottom = snap.bottomKey.clamp(0, 127);
      dst.keyTop = snap.topKey.clamp(0, 127);
      dst.muted = snap.status == 'OFF' || snap.volume == 0;
    }
    notifyListeners();
  }

  void _syncFromSeqDump(ParsedSeqDump dump) {
    if (dump.songName.isNotEmpty) _patchName = dump.songName;
    if (_mode != 'FAVORITES') _mode = 'SEQ';
    if (dump.ifx.length == 5) {
      ifxSlots = List.of(dump.ifx);
      _syncFxSlotsBinding(ifxSlots);
      _ifxAllOn = dump.ifx.any((s) => s.enabled);
    }
    if (dump.mfx.length == 2) {
      mfxSlots = List.of(dump.mfx);
      _syncFxSlotsBinding(mfxSlots);
      _mfxAllOn = dump.mfx.any((s) => s.enabled);
      _rtMasterFxOn = _mfxAllOn;
    }
    for (int i = 0; i < dump.tracks.length && i < seqTracks.length; i++) {
      final snap = dump.tracks[i];
      final dst = seqTracks[i];
      dst.status = snap.status == 'OFF' ? 'MUTE' : 'PLAY';
      dst.midiChannel = snap.midiChannel.clamp(1, 16);
      dst.volume = snap.volume.clamp(0, 127);
      dst.pan = snap.pan.clamp(0, 127);
      if (i < seqMixerTracks.length) {
        final m = seqMixerTracks[i];
        m.status = snap.status;
        m.midiChannel = dst.midiChannel;
        m.volume = dst.volume;
        m.pan = dst.pan;
      }
    }
    notifyListeners();
  }

  void _syncFromProgramDump(ParsedProgramDump dump) {
    if (dump.patchName.isNotEmpty) {
      _patchName = dump.patchName;
      channelSlots[_activeTxChannel].voiceName = dump.patchName;
      if (_patchNumber.startsWith('U')) {
        _attachedVoiceDb?.upsertSingleUserProgram(_patchNumber, dump.patchName);
      }
      if (_activeFavoriteIndex != null) {
        _attachedVoiceDb?.upsertSingleHardwareFavorite(
          _activeFavoriteIndex!,
          dump.patchName,
          mode: 'PROG',
          bankCode: _patchNumber,
        );
      }
    }
    if (dump.sw1AssignIndex != null) _sw1AssignIndex = dump.sw1AssignIndex!;
    if (dump.sw2AssignIndex != null) _sw2AssignIndex = dump.sw2AssignIndex!;
    if (dump.sw1On != null) _sw1On = dump.sw1On!;
    if (dump.sw2On != null) _sw2On = dump.sw2On!;
    if (dump.sw1Momentary != null) _sw1Mode = dump.sw1Momentary! ? 'Momentary' : 'Toggle';
    if (dump.sw2Momentary != null) _sw2Mode = dump.sw2Momentary! ? 'Momentary' : 'Toggle';
    if (dump.ifx.length == 5) {
      ifxSlots = List.of(dump.ifx);
      _syncFxSlotsBinding(ifxSlots);
      _ifxAllOn = dump.ifx.any((s) => s.enabled);
    }
    if (dump.mfx.length == 2) {
      mfxSlots = List.of(dump.mfx);
      _syncFxSlotsBinding(mfxSlots);
      _mfxAllOn = dump.mfx.any((s) => s.enabled);
      _rtMasterFxOn = _mfxAllOn;
    }
    notifyListeners();
  }

  // --- Combi ARP A & B + Combi Scale Getters & Mutators ---
  int get combiArpGate => _combiArpGate;
  int get combiArpVelocity => _combiArpVelocity;
  int get combiArpSwing => _combiArpSwing;
  String get combiScaleType => _combiScaleType;
  String get combiScaleKey => _combiScaleKey;
  int get combiScaleRandom => _combiScaleRandom;

  void selectCombiTimbreProgram(
    int timbreIndex, {
    required String bankCode,
    required String programName,
    String category = '',
    String subCategory = '',
    required int msb,
    required int lsb,
    required int pc,
  }) {
    if (timbreIndex < 0 || timbreIndex >= combiTimbres.length) return;
    final t = combiTimbres[timbreIndex];
    t.bankCode = bankCode;
    t.programName = programName;
    if (category.isNotEmpty) t.category = category;
    t.subCategory = subCategory;
    t.bankMsb = msb.clamp(0, 127);
    t.bankLsb = lsb.clamp(0, 127);
    t.programChange = pc.clamp(0, 127);

    final linearProg = (t.bankLsb * 128 + t.programChange).clamp(0, 16383);
    midi.sendRaw(
      Kross2Protocol.combiTimbreProgramSelectSysEx(midi.globalChannel, timbreIndex, linearProg),
    );
    notifyListeners();
  }

  /// Pilih Program untuk **SEQ Track 1–16** tanpa mengubah `combiTimbres`.
  void selectSeqTrackProgram(
    int trackIndex, {
    required String bankCode,
    required String programName,
    String category = '',
    String subCategory = '',
    required int msb,
    required int lsb,
    required int pc,
  }) {
    if (trackIndex < 0 || trackIndex >= seqMixerTracks.length) return;
    final tr = seqMixerTracks[trackIndex];
    tr.bankCode = bankCode;
    tr.programName = programName;
    if (category.isNotEmpty) tr.category = category;
    tr.subCategory = subCategory;
    tr.bankMsb = msb.clamp(0, 127);
    tr.bankLsb = lsb.clamp(0, 127);
    tr.programChange = pc.clamp(0, 127);

    if (trackIndex < seqTracks.length) {
      seqTracks[trackIndex].programName = programName;
    }

    final midiCh = (tr.midiChannel - 1).clamp(0, 15);
    midi.sendBankAndProgram(
      channelZeroBased: midiCh,
      msb: tr.bankMsb,
      lsb: tr.bankLsb,
      program: tr.programChange,
    );
    notifyListeners();
  }

  /// Perbarui parameter **SEQ Track 1–16** secara terisolasi (tidak menimpa `combiTimbres`).
  void updateSeqMixerTrack(
    int trackIndex, {
    String? status,
    int? midiChannel,
    int? volume,
    int? pan,
    bool? muted,
    bool? solo,
    bool? padSamplerOn,
    bool? stepSeqOn,
  }) {
    if (trackIndex < 0 || trackIndex >= seqMixerTracks.length) return;
    final tr = seqMixerTracks[trackIndex];
    final legacy = trackIndex < seqTracks.length ? seqTracks[trackIndex] : null;
    final ch = (tr.midiChannel - 1).clamp(0, 15);

    if (status != null) {
      tr.status = status;
      if (legacy != null) {
        legacy.status = status == 'OFF' ? 'MUTE' : (tr.solo ? 'SOLO' : 'PLAY');
      }
      final idx = const ['INT', 'EXT', 'OFF'].indexOf(status);
      midi.sendSysExRealtime(
        0x4000 + trackIndex,
        Kross2Protocol.parameterChange(
          globalCh: midi.globalChannel,
          paramGroup: 4,
          paramIndex: trackIndex + 1,
          subIndex: 0,
          value: idx < 0 ? 0 : idx,
        ),
      );
    }
    if (midiChannel != null) {
      tr.midiChannel = midiChannel.clamp(1, 16);
      if (legacy != null) legacy.midiChannel = tr.midiChannel;
    }
    if (volume != null) {
      tr.volume = volume.clamp(0, 127);
      if (legacy != null) legacy.volume = tr.volume;
      midi.sendControlChange(ch, Kross2Protocol.ccVolume, tr.volume);
    }
    if (pan != null) {
      tr.pan = pan.clamp(0, 127);
      if (legacy != null) legacy.pan = tr.pan;
      midi.sendControlChange(ch, Kross2Protocol.ccPan, tr.pan);
    }
    if (muted != null) {
      tr.muted = muted;
      if (legacy != null) {
        legacy.status = muted ? 'MUTE' : (tr.solo ? 'SOLO' : 'PLAY');
      }
      midi.sendSysExRealtime(
        0x4100 + trackIndex,
        Kross2Protocol.parameterChange(
          globalCh: midi.globalChannel,
          paramGroup: 4,
          paramIndex: 40 + trackIndex,
          subIndex: 0,
          value: muted ? 1 : 0,
        ),
      );
    }
    if (solo != null) {
      tr.solo = solo;
      if (legacy != null) {
        legacy.status = solo ? 'SOLO' : (tr.muted ? 'MUTE' : 'PLAY');
      }
      midi.sendSysExRealtime(
        0x4200 + trackIndex,
        Kross2Protocol.parameterChange(
          globalCh: midi.globalChannel,
          paramGroup: 4,
          paramIndex: 60 + trackIndex,
          subIndex: 0,
          value: solo ? 1 : 0,
        ),
      );
    }
    if (padSamplerOn != null) {
      tr.padSamplerOn = padSamplerOn;
      midi.sendSysExRealtime(
        0x4300 + trackIndex,
        Kross2Protocol.parameterChange(
          globalCh: midi.globalChannel,
          paramGroup: 4,
          paramIndex: 80 + trackIndex,
          subIndex: 0,
          value: padSamplerOn ? 1 : 0,
        ),
      );
    }
    if (stepSeqOn != null) {
      tr.stepSeqOn = stepSeqOn;
      midi.sendSysExRealtime(
        0x4400 + trackIndex,
        Kross2Protocol.parameterChange(
          globalCh: midi.globalChannel,
          paramGroup: 4,
          paramIndex: 100 + trackIndex,
          subIndex: 0,
          value: stepSeqOn ? 1 : 0,
        ),
      );
    }
    notifyListeners();
  }

  void updateCombiScale({
    String? type,
    String? key,
    int? random,
  }) {
    if (type != null) {
      _combiScaleType = type;
      final idx = Kross2Catalog.combiScaleTypes.indexOf(type);
      midi.sendRaw(Kross2Protocol.combiScaleTypeSysEx(midi.globalChannel, idx < 0 ? 0 : idx));
    }
    if (key != null) {
      _combiScaleKey = key;
      final idx = Kross2Protocol.basicScaleKeys.indexOf(key);
      midi.sendRaw(Kross2Protocol.combiScaleKeySysEx(midi.globalChannel, idx < 0 ? 0 : idx));
    }
    if (random != null) {
      _combiScaleRandom = random.clamp(0, 7);
      midi.sendRaw(Kross2Protocol.combiScaleRandomSysEx(midi.globalChannel, _combiScaleRandom));
    }
    notifyListeners();
  }

  void updateCombiArpMaster({
    int? gate,
    int? velocity,
    int? swing,
  }) {
    if (gate != null) {
      _combiArpGate = gate.clamp(-64, 63);
      midi.sendSysExRealtime(
        0x2202,
        Kross2Protocol.combiArpGateSysEx(midi.globalChannel, _combiArpGate),
      );
    }
    if (velocity != null) {
      _combiArpVelocity = velocity.clamp(-64, 63);
      midi.sendSysExRealtime(
        0x2203,
        Kross2Protocol.combiArpVelocitySysEx(midi.globalChannel, _combiArpVelocity),
      );
    }
    if (swing != null) {
      _combiArpSwing = swing.clamp(-64, 63);
      midi.sendSysExRealtime(
        0x2204,
        Kross2Protocol.combiArpSwingSysEx(midi.globalChannel, _combiArpSwing),
      );
    }
    notifyListeners();
  }

  void updateCombiArpUnit(
    String unitId, {
    bool? run,
    int? patternNumber,
    String? patternName,
    String? resolution,
    int? octave,
    bool? sort,
    bool? latch,
    bool? keySync,
    bool? keyboard,
    int? scanBottomKey,
    int? scanTopKey,
    int? scanBottomVelocity,
    int? scanTopVelocity,
  }) {
    final isB = unitId == 'B';
    final unit = isB ? combiArpB : combiArpA;
    if (run != null) {
      unit.run = run;
      midi.sendRaw(Kross2Protocol.combiArpRunSysEx(midi.globalChannel, isArpB: isB, on: run));
    }
    if (patternNumber != null) {
      unit.patternNumber = patternNumber.clamp(-5, 1279);
      midi.sendRaw(Kross2Protocol.combiArpPatternSysEx(
        midi.globalChannel,
        isArpB: isB,
        patternNumber: unit.patternNumber,
      ));
    }
    if (patternName != null) unit.patternName = patternName;
    if (resolution != null) {
      unit.resolution = resolution;
      final rIdx = Kross2Catalog.combiArpResolutions.indexOf(resolution);
      midi.sendRaw(Kross2Protocol.combiArpResolutionSysEx(
        midi.globalChannel,
        isArpB: isB,
        resolutionIndex: rIdx < 0 ? 0 : rIdx,
      ));
    }
    if (octave != null) {
      unit.octave = octave.clamp(1, 4);
      midi.sendRaw(Kross2Protocol.combiArpOctaveSysEx(
        midi.globalChannel,
        isArpB: isB,
        octave: unit.octave,
      ));
    }
    if (sort != null) {
      unit.sort = sort;
      midi.sendRaw(Kross2Protocol.combiArpSortSysEx(midi.globalChannel, isArpB: isB, on: sort));
    }
    if (latch != null) {
      unit.latch = latch;
      midi.sendRaw(Kross2Protocol.combiArpLatchSysEx(midi.globalChannel, isArpB: isB, on: latch));
    }
    if (keySync != null) {
      unit.keySync = keySync;
      midi.sendRaw(Kross2Protocol.combiArpKeySyncSysEx(midi.globalChannel, isArpB: isB, on: keySync));
    }
    if (keyboard != null) {
      unit.keyboard = keyboard;
      midi.sendRaw(Kross2Protocol.combiArpKeyboardSysEx(midi.globalChannel, isArpB: isB, on: keyboard));
    }
    if (scanBottomKey != null) {
      unit.scanBottomKey = scanBottomKey.clamp(0, unit.scanTopKey);
      midi.sendRaw(Kross2Protocol.combiArpScanBottomKeySysEx(
        midi.globalChannel,
        isArpB: isB,
        key: unit.scanBottomKey,
      ));
    }
    if (scanTopKey != null) {
      unit.scanTopKey = scanTopKey.clamp(unit.scanBottomKey, 127);
      midi.sendRaw(Kross2Protocol.combiArpScanTopKeySysEx(
        midi.globalChannel,
        isArpB: isB,
        key: unit.scanTopKey,
      ));
    }
    if (scanBottomVelocity != null) {
      unit.scanBottomVelocity = scanBottomVelocity.clamp(1, unit.scanTopVelocity);
      midi.sendRaw(Kross2Protocol.combiArpScanBottomVelocitySysEx(
        midi.globalChannel,
        isArpB: isB,
        velocity: unit.scanBottomVelocity,
      ));
    }
    if (scanTopVelocity != null) {
      unit.scanTopVelocity = scanTopVelocity.clamp(unit.scanBottomVelocity, 127);
      midi.sendRaw(Kross2Protocol.combiArpScanTopVelocitySysEx(
        midi.globalChannel,
        isArpB: isB,
        velocity: unit.scanTopVelocity,
      ));
    }
    notifyListeners();
  }

  void toggleCombiTimbreArpRun(
    int timbreIndex, {
    bool? runA,
    bool? runB,
  }) {
    if (timbreIndex < 0 || timbreIndex >= combiTimbres.length) return;
    final t = combiTimbres[timbreIndex];
    bool changed = false;
    if (runA != null) {
      t.arpRunA = runA;
      changed = true;
    }
    if (runB != null) {
      t.arpRunB = runB;
      changed = true;
    }
    if (changed) {
      final assignVal = (t.arpRunA ? 1 : 0) | (t.arpRunB ? 2 : 0);
      midi.sendRaw(Kross2Protocol.combiTimbreArpAssignSysEx(
        midi.globalChannel,
        timbreIndex,
        assignVal,
      ));
    }
    notifyListeners();
  }

  void updateCombiTimbre(
    int timbreIndex, {
    String? status,
    int? midiChannel,
    int? bankMsb,
    int? bankLsb,
    int? volume,
    int? pan,
    bool? muted,
    bool? solo,
    bool? padSamplerOn,
    bool? stepSeqOn,
    int? keyBottom,
    int? keyTop,
    int? keyBottomSlope,
    int? keyTopSlope,
    int? velBottom,
    int? velTop,
    int? velBottomSlope,
    int? velTopSlope,
    int? toneCutoff,
    int? toneResonance,
    int? toneEgIntensity,
    int? toneVel,
    int? egAttack,
    int? egDecay,
    int? egSustain,
    int? egRelease,
    String? forceOscMode,
    String? oscSelect,
    int? portamento,
    int? transpose,
    int? detune,
    int? bendRange,
    int? delayTimeMs,
    bool? delayTempoSync,
    String? delayBaseNote,
    int? delayNoteTimes,
    bool? filterProgramChange,
    bool? filterAfterTouch,
    bool? filterDamper,
    bool? filterPortamentoSw,
    bool? filterPitchBend,
    bool? filterJsAms,
    bool? filterModWheel,
    bool? filterRibbon,
    bool? filterSw1,
    bool? filterSw2,
    bool? filterFootPedal,
    bool? filterFootSwitch,
    bool? filterOtherCc,
    String? ifxBusSelect,
    String? ifxCtrlBus,
    int? ifxSend1,
    int? ifxSend2,
    int? dkitIfxPatchSlotIndex,
    String? dkitIfxPatchTarget,
  }) {
    if (timbreIndex < 0 || timbreIndex >= combiTimbres.length) return;
    final t = combiTimbres[timbreIndex];

    if (status != null) {
      t.status = status;
      const statusMap = {'OFF': 0, 'INT': 1, 'EXT': 2};
      midi.sendRaw(Kross2Protocol.combiTimbreStatusSysEx(
        midi.globalChannel,
        timbreIndex,
        statusMap[status] ?? 1,
      ));
    }
    if (midiChannel != null) {
      t.midiChannel = midiChannel.clamp(1, 16);
      midi.sendRaw(Kross2Protocol.combiTimbreMidiChSysEx(
        midi.globalChannel,
        timbreIndex,
        t.midiChannel - 1,
      ));
    }
    if (bankMsb != null) {
      t.bankMsb = bankMsb.clamp(0, 127);
      midi.sendRaw(Kross2Protocol.combiTimbreBankMsbSysEx(midi.globalChannel, timbreIndex, t.bankMsb));
    }
    if (bankLsb != null) {
      t.bankLsb = bankLsb.clamp(0, 127);
      midi.sendRaw(Kross2Protocol.combiTimbreBankLsbSysEx(midi.globalChannel, timbreIndex, t.bankLsb));
    }
    if (volume != null) {
      t.volume = volume.clamp(0, 127);
      midi.sendSysExRealtime(
        0x2000 + timbreIndex,
        Kross2Protocol.combiTimbreVolumeSysEx(midi.globalChannel, timbreIndex, t.volume),
      );
    }
    if (pan != null) {
      t.pan = pan.clamp(0, 127);
      midi.sendSysExRealtime(
        0x2100 + timbreIndex,
        Kross2Protocol.combiTimbrePanSysEx(midi.globalChannel, timbreIndex, t.pan),
      );
    }
    if (muted != null) {
      t.muted = muted;
      midi.sendRaw(Kross2Protocol.combiTimbreMuteSysEx(midi.globalChannel, timbreIndex, muted));
    }
    if (solo != null) {
      t.solo = solo;
      midi.sendRaw(Kross2Protocol.combiTimbreSoloSysEx(midi.globalChannel, timbreIndex, solo));
    }
    if (padSamplerOn != null) {
      t.padSamplerOn = padSamplerOn;
      midi.sendRaw(Kross2Protocol.combiPadSamplerOnOffSysEx(midi.globalChannel, padSamplerOn));
    }
    if (stepSeqOn != null) {
      t.stepSeqOn = stepSeqOn;
      midi.sendRaw(Kross2Protocol.combiStepSeqOnOffSysEx(midi.globalChannel, stepSeqOn));
    }
    if (keyTop != null) {
      t.keyTop = keyTop.clamp(t.keyBottom, 127);
      midi.sendSysExRealtime(
        0x2300 + timbreIndex,
        Kross2Protocol.combiTimbreKeyTopSysEx(midi.globalChannel, timbreIndex, t.keyTop),
      );
    }
    if (keyTopSlope != null) {
      t.keyTopSlope = keyTopSlope.clamp(0, 127);
      midi.sendSysExRealtime(
        0x2400 + timbreIndex,
        Kross2Protocol.combiTimbreKeyTopSlopeSysEx(midi.globalChannel, timbreIndex, t.keyTopSlope),
      );
    }
    if (keyBottomSlope != null) {
      t.keyBottomSlope = keyBottomSlope.clamp(0, 127);
      midi.sendSysExRealtime(
        0x2500 + timbreIndex,
        Kross2Protocol.combiTimbreKeyBottomSlopeSysEx(midi.globalChannel, timbreIndex, t.keyBottomSlope),
      );
    }
    if (keyBottom != null) {
      t.keyBottom = keyBottom.clamp(0, t.keyTop);
      midi.sendSysExRealtime(
        0x2600 + timbreIndex,
        Kross2Protocol.combiTimbreKeyBottomSysEx(midi.globalChannel, timbreIndex, t.keyBottom),
      );
    }
    if (velTop != null) {
      t.velTop = velTop.clamp(t.velBottom, 127);
      midi.sendSysExRealtime(
        0x2700 + timbreIndex,
        Kross2Protocol.combiTimbreVelTopSysEx(midi.globalChannel, timbreIndex, t.velTop),
      );
    }
    if (velTopSlope != null) {
      t.velTopSlope = velTopSlope.clamp(0, 127);
      midi.sendSysExRealtime(
        0x2800 + timbreIndex,
        Kross2Protocol.combiTimbreVelTopSlopeSysEx(midi.globalChannel, timbreIndex, t.velTopSlope),
      );
    }
    if (velBottomSlope != null) {
      t.velBottomSlope = velBottomSlope.clamp(0, 127);
      midi.sendSysExRealtime(
        0x2900 + timbreIndex,
        Kross2Protocol.combiTimbreVelBottomSlopeSysEx(midi.globalChannel, timbreIndex, t.velBottomSlope),
      );
    }
    if (velBottom != null) {
      t.velBottom = velBottom.clamp(1, t.velTop);
      midi.sendSysExRealtime(
        0x2A00 + timbreIndex,
        Kross2Protocol.combiTimbreVelBottomSysEx(midi.globalChannel, timbreIndex, t.velBottom),
      );
    }
    if (toneCutoff != null) {
      t.toneCutoff = toneCutoff.clamp(-64, 64);
      midi.sendSysExRealtime(
        0x3400 + timbreIndex,
        Kross2Protocol.combiTimbreToneCutoffSysEx(midi.globalChannel, timbreIndex, t.toneCutoff),
      );
    }
    if (toneResonance != null) {
      t.toneResonance = toneResonance.clamp(-64, 64);
      midi.sendSysExRealtime(
        0x3500 + timbreIndex,
        Kross2Protocol.combiTimbreToneResonanceSysEx(midi.globalChannel, timbreIndex, t.toneResonance),
      );
    }
    if (toneEgIntensity != null) {
      t.toneEgIntensity = toneEgIntensity.clamp(-64, 64);
      midi.sendSysExRealtime(
        0x3600 + timbreIndex,
        Kross2Protocol.combiTimbreToneEgIntSysEx(midi.globalChannel, timbreIndex, t.toneEgIntensity),
      );
    }
    if (toneVel != null) {
      t.toneVel = toneVel.clamp(-64, 64);
      midi.sendSysExRealtime(
        0x3700 + timbreIndex,
        Kross2Protocol.combiTimbreToneVelIntSysEx(midi.globalChannel, timbreIndex, t.toneVel),
      );
    }
    if (egAttack != null) {
      t.egAttack = egAttack.clamp(-64, 64);
      midi.sendSysExRealtime(
        0x3800 + timbreIndex,
        Kross2Protocol.combiTimbreEgAttackSysEx(midi.globalChannel, timbreIndex, t.egAttack),
      );
    }
    if (egDecay != null) {
      t.egDecay = egDecay.clamp(-64, 64);
      midi.sendSysExRealtime(
        0x3900 + timbreIndex,
        Kross2Protocol.combiTimbreEgDecaySysEx(midi.globalChannel, timbreIndex, t.egDecay),
      );
    }
    if (egSustain != null) {
      t.egSustain = egSustain.clamp(-64, 64);
      midi.sendSysExRealtime(
        0x3A00 + timbreIndex,
        Kross2Protocol.combiTimbreEgSustainSysEx(midi.globalChannel, timbreIndex, t.egSustain),
      );
    }
    if (egRelease != null) {
      t.egRelease = egRelease.clamp(-64, 64);
      midi.sendSysExRealtime(
        0x3B00 + timbreIndex,
        Kross2Protocol.combiTimbreEgReleaseSysEx(midi.globalChannel, timbreIndex, t.egRelease),
      );
    }
    if (forceOscMode != null) {
      t.forceOscMode = forceOscMode;
      final idx = Kross2Catalog.combiForceOscModes.indexOf(forceOscMode);
      midi.sendRaw(Kross2Protocol.combiTimbreForceOscModeSysEx(
        midi.globalChannel,
        timbreIndex,
        idx < 0 ? 0 : idx,
      ));
    }
    if (oscSelect != null) {
      t.oscSelect = oscSelect;
      final idx = Kross2Catalog.combiOscSelectOptions.indexOf(oscSelect);
      midi.sendRaw(Kross2Protocol.combiTimbreOscSelectSysEx(
        midi.globalChannel,
        timbreIndex,
        idx < 0 ? 0 : idx,
      ));
    }
    if (portamento != null) {
      t.portamento = portamento.clamp(-1, 127);
      midi.sendSysExRealtime(
        0x0A00 + timbreIndex,
        Kross2Protocol.combiTimbrePortamentoSysEx(midi.globalChannel, timbreIndex, t.portamento),
      );
    }
    if (transpose != null) {
      t.transpose = transpose.clamp(-60, 60);
      midi.sendSysExRealtime(
        0x0B00 + timbreIndex,
        Kross2Protocol.combiTimbreTransposeSysEx(midi.globalChannel, timbreIndex, t.transpose),
      );
    }
    if (detune != null) {
      t.detune = detune.clamp(-1200, 1200);
      midi.sendSysExRealtime(
        0x0C00 + timbreIndex,
        Kross2Protocol.combiTimbreDetuneSysEx(midi.globalChannel, timbreIndex, t.detune),
      );
    }
    if (bendRange != null) {
      t.bendRange = bendRange.clamp(-25, 24);
      midi.sendSysExRealtime(
        0x0E00 + timbreIndex,
        Kross2Protocol.combiTimbreBendRangeSysEx(midi.globalChannel, timbreIndex, t.bendRange),
      );
    }
    if (delayTimeMs != null) {
      t.delayTimeMs = delayTimeMs.clamp(0, 97);
      midi.sendSysExRealtime(
        0x0F00 + timbreIndex,
        Kross2Protocol.combiTimbreDelayTimeSysEx(midi.globalChannel, timbreIndex, t.delayTimeMs),
      );
    }
    if (delayTempoSync != null) {
      t.delayTempoSync = delayTempoSync;
      midi.sendRaw(Kross2Protocol.combiTimbreDelayTempoSyncSysEx(
        midi.globalChannel,
        timbreIndex,
        delayTempoSync,
      ));
    }
    if (delayBaseNote != null) {
      t.delayBaseNote = delayBaseNote;
      final idx = Kross2Catalog.combiDelayBaseNotes.indexOf(delayBaseNote);
      midi.sendRaw(Kross2Protocol.combiTimbreDelayBaseNoteSysEx(
        midi.globalChannel,
        timbreIndex,
        idx < 0 ? 0 : idx,
      ));
    }
    if (delayNoteTimes != null) {
      t.delayNoteTimes = delayNoteTimes.clamp(1, 32);
      midi.sendRaw(Kross2Protocol.combiTimbreDelayNoteTimesSysEx(
        midi.globalChannel,
        timbreIndex,
        t.delayNoteTimes,
      ));
    }

    void sendFilterBit(int paramIdx, bool enabled) {
      midi.sendRaw(Kross2Protocol.combiTimbreMidiFilterSysEx(
        midi.globalChannel,
        timbreIndex,
        paramIdx,
        enabled,
      ));
    }

    if (filterProgramChange != null) {
      t.filterProgramChange = filterProgramChange;
      sendFilterBit(0x14, filterProgramChange);
    }
    if (filterAfterTouch != null) {
      t.filterAfterTouch = filterAfterTouch;
      sendFilterBit(0x15, filterAfterTouch);
    }
    if (filterDamper != null) {
      t.filterDamper = filterDamper;
      sendFilterBit(0x16, filterDamper);
    }
    if (filterPortamentoSw != null) {
      t.filterPortamentoSw = filterPortamentoSw;
      sendFilterBit(0x17, filterPortamentoSw);
    }
    if (filterPitchBend != null) {
      t.filterPitchBend = filterPitchBend;
      sendFilterBit(0x18, filterPitchBend);
    }
    if (filterModWheel != null) {
      t.filterModWheel = filterModWheel;
      sendFilterBit(0x19, filterModWheel);
    }
    if (filterJsAms != null) {
      t.filterJsAms = filterJsAms;
      sendFilterBit(0x1A, filterJsAms);
    }
    if (filterRibbon != null) {
      t.filterRibbon = filterRibbon;
      sendFilterBit(0x1B, filterRibbon);
    }
    if (filterSw1 != null) {
      t.filterSw1 = filterSw1;
      sendFilterBit(0x1C, filterSw1);
    }
    if (filterSw2 != null) {
      t.filterSw2 = filterSw2;
      sendFilterBit(0x1D, filterSw2);
    }
    if (filterFootSwitch != null) {
      t.filterFootSwitch = filterFootSwitch;
      sendFilterBit(0x1E, filterFootSwitch);
    }
    if (filterFootPedal != null) {
      t.filterFootPedal = filterFootPedal;
      sendFilterBit(0x1F, filterFootPedal);
    }
    if (filterOtherCc != null) {
      t.filterOtherCc = filterOtherCc;
      sendFilterBit(0x20, filterOtherCc);
    }
    if (ifxBusSelect != null && CombiTimbreConfig.ifxBusSelectOptions.contains(ifxBusSelect)) {
      t.ifxBusSelect = ifxBusSelect;
      midi.sendRaw(Kross2Protocol.combiTimbreBusSelectSysEx(midi.globalChannel, timbreIndex, ifxBusSelect));
    }
    if (ifxCtrlBus != null && CombiTimbreConfig.ifxCtrlBusOptions.contains(ifxCtrlBus)) {
      t.ifxCtrlBus = ifxCtrlBus;
      final cIdx = CombiTimbreConfig.ifxCtrlBusOptions.indexOf(ifxCtrlBus);
      midi.sendRaw(Kross2Protocol.combiTimbreCtrlBusSysEx(midi.globalChannel, timbreIndex, cIdx));
    }
    if (ifxSend1 != null) {
      t.ifxSend1 = ifxSend1.clamp(0, 127);
      midi.sendSysExRealtime(
        0x2D00 + timbreIndex,
        Kross2Protocol.combiTimbreSend1SysEx(midi.globalChannel, timbreIndex, t.ifxSend1),
      );
    }
    if (ifxSend2 != null) {
      t.ifxSend2 = ifxSend2.clamp(0, 127);
      midi.sendSysExRealtime(
        0x2E00 + timbreIndex,
        Kross2Protocol.combiTimbreSend2SysEx(midi.globalChannel, timbreIndex, t.ifxSend2),
      );
    }
    if (dkitIfxPatchSlotIndex != null &&
        dkitIfxPatchTarget != null &&
        dkitIfxPatchSlotIndex >= 0 &&
        dkitIfxPatchSlotIndex < 5 &&
        CombiTimbreConfig.dkitIfxPatchOptions.contains(dkitIfxPatchTarget)) {
      t.dkitIfxPatch[dkitIfxPatchSlotIndex] = dkitIfxPatchTarget;
    }

    notifyListeners();
  }

  void updateCombiDrumTrack({
    bool? enabled,
    int? patternNo,
    String? patternName,
    int? shift,
    String? midiOutCh,
    String? triggerMode,
    bool? sync,
    bool? latch,
    int? keyboardBottom,
    int? keyboardTop,
    int? velocityBottom,
    int? velocityTop,
  }) {
    final gch = midi.globalChannel;
    if (enabled != null) {
      combiDrumTrack.enabled = enabled;
      _drumTrackOn = enabled;
      midi.sendRaw(Kross2Protocol.combiDrumTrackOnOffSysEx(gch, enabled));
    }
    if (patternNo != null) {
      combiDrumTrack.patternNo = patternNo.clamp(0, 1023);
      _drumPatternNo = combiDrumTrack.patternNo;
      midi.sendRaw(Kross2Protocol.combiDrumTrackPatternNoSysEx(gch, combiDrumTrack.patternNo));
    }
    if (patternName != null) {
      combiDrumTrack.patternName = patternName;
      _drumPatternName = patternName;
    }
    if (shift != null) {
      combiDrumTrack.shift = shift.clamp(-24, 24);
      midi.sendSysExRealtime(
        0x0509,
        Kross2Protocol.combiDrumTrackShiftSysEx(gch, combiDrumTrack.shift),
      );
    }
    if (midiOutCh != null && CombiDrumTrackConfig.midiOutChannelOptions.contains(midiOutCh)) {
      combiDrumTrack.midiOutCh = midiOutCh;
      final idx = CombiDrumTrackConfig.midiOutChannelOptions.indexOf(midiOutCh);
      midi.sendRaw(Kross2Protocol.combiDrumTrackMidiOutChSysEx(gch, idx));
    }
    if (triggerMode != null && CombiDrumTrackConfig.triggerModeOptions.contains(triggerMode)) {
      combiDrumTrack.triggerMode = triggerMode;
      final idx = CombiDrumTrackConfig.triggerModeOptions.indexOf(triggerMode);
      midi.sendRaw(Kross2Protocol.combiDrumTrackTriggerModeSysEx(gch, idx));
    }
    if (sync != null) {
      combiDrumTrack.sync = sync;
      midi.sendRaw(Kross2Protocol.combiDrumTrackSyncSysEx(gch, sync));
    }
    if (latch != null) {
      combiDrumTrack.latch = latch;
      midi.sendRaw(Kross2Protocol.combiDrumTrackLatchSysEx(gch, latch));
    }
    if (keyboardBottom != null) {
      combiDrumTrack.keyboardBottom = keyboardBottom.clamp(0, combiDrumTrack.keyboardTop);
      midi.sendSysExRealtime(
        0x0505,
        Kross2Protocol.combiDrumTrackKeyBottomSysEx(gch, combiDrumTrack.keyboardBottom),
      );
    }
    if (keyboardTop != null) {
      combiDrumTrack.keyboardTop = keyboardTop.clamp(combiDrumTrack.keyboardBottom, 127);
      midi.sendSysExRealtime(
        0x0506,
        Kross2Protocol.combiDrumTrackKeyTopSysEx(gch, combiDrumTrack.keyboardTop),
      );
    }
    if (velocityBottom != null) {
      combiDrumTrack.velocityBottom = velocityBottom.clamp(1, combiDrumTrack.velocityTop);
      midi.sendSysExRealtime(
        0x0507,
        Kross2Protocol.combiDrumTrackVelBottomSysEx(gch, combiDrumTrack.velocityBottom),
      );
    }
    if (velocityTop != null) {
      combiDrumTrack.velocityTop = velocityTop.clamp(combiDrumTrack.velocityBottom, 127);
      midi.sendSysExRealtime(
        0x0508,
        Kross2Protocol.combiDrumTrackVelTopSysEx(gch, combiDrumTrack.velocityTop),
      );
    }
    notifyListeners();
  }

  double get gyroDeltaRoll => (_gyroRoll - _gyroCenterRoll).clamp(-1.0, 1.0);
  double get gyroDeltaPitch => (_gyroPitch - _gyroCenterPitch).clamp(-1.0, 1.0);
  double get gyroTiltMagnitude =>
      math.min(1.0, math.sqrt(gyroDeltaRoll * gyroDeltaRoll + gyroDeltaPitch * gyroDeltaPitch));

  @override
  void dispose() {
    _isDisposed = true;
    _stepSeqHwTimeoutTimer?.cancel();
    for (final t in _stepSeqRxToneTimers.values) {
      t.cancel();
    }
    _stepSeqRxToneTimers.clear();
    for (final t in _stepSeqNoteOffTimers) {
      t.cancel();
    }
    _stepSeqNoteOffTimers.clear();
    for (final t in _fxPendingTxTimers.values) {
      t.cancel();
    }
    _fxPendingTxTimers.clear();
    _autoSyncTimer?.cancel();
    _autoSustainTimer?.cancel();
    _midiRxSub?.cancel();
    _midiTxSub?.cancel();
    _combiSub?.cancel();
    _progSub?.cancel();
    _seqSub?.cancel();
    _bankSub?.cancel();
    _accelSub?.cancel();
    super.dispose();
  }
}

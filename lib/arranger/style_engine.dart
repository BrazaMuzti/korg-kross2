import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/midi/kross2_midi_service.dart';
import 'audio_sample_router.dart';
import 'chord_recognizer.dart';
import 'midi_output_router.dart';
import 'parsers/style_loader.dart';
import 'style_model.dart';

/// Catatan output MIDI real-time untuk observabilitas & unit testing.
class ArrangerMidiOutEvent {
  final int channel; // 0-based (8..15 -> Style Ch 9..16; 0 -> Virtual Upper)
  final int note;
  final int velocity;
  final bool isNoteOn;

  const ArrangerMidiOutEvent({
    required this.channel,
    required this.note,
    required this.velocity,
    required this.isNoteOn,
  });
}

/// Mode sinkronisasi MIDI Clock (`0xF8` 24 PPQN).
enum MidiClockMode {
  off,
  master,
  slave,
}

extension MidiClockModeX on MidiClockMode {
  String get label => switch (this) {
        MidiClockMode.off => 'CLK OFF',
        MidiClockMode.master => 'CLK MSTR',
        MidiClockMode.slave => 'CLK SLV',
      };
}

/// Satu strip jalur pada Mini Mixer tab `STYLE` (`DRUM`, `PERC`, `BASS`, `CHORD 1–4`, `UPPER`).
class StyleMixerStrip {
  final String id;
  final String label;
  final List<int> channels; // 0-based MIDI channels
  final int volume; // 0..127
  final bool muted;
  final bool solo;

  const StyleMixerStrip({
    required this.id,
    required this.label,
    required this.channels,
    this.volume = 100,
    this.muted = false,
    this.solo = false,
  });

  StyleMixerStrip copyWith({
    int? volume,
    bool? muted,
    bool? solo,
  }) {
    return StyleMixerStrip(
      id: id,
      label: label,
      channels: channels,
      volume: volume ?? this.volume,
      muted: muted ?? this.muted,
      solo: solo ?? this.solo,
    );
  }
}

/// Preset One-Touch Setting (`OTS 1–4`) untuk jalur Upper & feel style.
class OtsPreset {
  final int slot; // 1..4
  final String name;
  final int upperProgram; // GM/KROSS PC 0..127
  final int upperVolume;
  final StyleSectionId suggestedMain;
  final bool fill7Preferred;

  const OtsPreset({
    required this.slot,
    required this.name,
    required this.upperProgram,
    required this.upperVolume,
    required this.suggestedMain,
    required this.fill7Preferred,
  });
}

/// Snapshot lengkap Registration Memory (`1–8`) terinspirasi `ensembles-app/RegistryView.vala`.
class StyleRegistrationSnapshot {
  final int slot; // 1..8
  final String label;
  final StyleSectionId mainVariation;
  final double bpm;
  final int transpose;
  final int octaveShift;
  final bool acmpOn;
  final bool autoFill;
  final bool fillChord7Enabled;
  final bool chordHold;
  final bool tempoLock;
  final int splitPoint;
  final int activeOtsIndex;
  final List<int> mixerVolumes;
  final List<bool> mixerMutes;
  final List<int> scaleTuningCents;

  const StyleRegistrationSnapshot({
    required this.slot,
    required this.label,
    required this.mainVariation,
    required this.bpm,
    required this.transpose,
    required this.octaveShift,
    required this.acmpOn,
    required this.autoFill,
    required this.fillChord7Enabled,
    required this.chordHold,
    required this.tempoLock,
    required this.splitPoint,
    required this.activeOtsIndex,
    required this.mixerVolumes,
    required this.mixerMutes,
    required this.scaleTuningCents,
  });
}

/// Mesin **Universal Style Arranger (Auto-Accompaniment)** terisolasi di tab **`STYLE`**
/// (Linux Desktop, Windows, HP & Tablet Android via USB OTG):
///
/// - **Isolasi Penuh**: Tidak menyentuh tab `COMBI`, `PROG`, `SEQ`, atau `GLOBAL`.
///   Saat keluar dari tab `STYLE`, memanggil [onLeaveStyleTab] yang mengirim `CC#123` (All Notes Off)
///   pada seluruh channel style (`Ch 9–16`), kecuali `backgroundStylePlay == true`.
/// - **Multi-Target MIDI Out** ([MidiOutputRouter]: Korg Kross 2 / General MIDI).
/// - **Audio Sampling & Routing** ([AudioSampleRouter]: Kross 2 Hardware / App Internal / Hybrid).
/// - **Clock / BPM / Tap Tempo / Tempo Lock / MIDI Clock Master-Slave**.
/// - **Quantized Section Switching** untuk 15 section + `ACMP`, `SYNC START`, `SYNC STOP`,
///   `AUTO FILL`, `FILL CHORD 7`, `CHORD HOLD`, `Transpose/Octave`, `OTS 1–4`, `Reg Mem 1–8`,
///   `Mini Mixer (8 jalur)`, dan `Scale / Quarter-Tone Tuning (C–B)`.
class StyleEngine extends ChangeNotifier {
  final Kross2MidiService midi;
  final MidiOutputRouter midiRouter;
  final AudioSampleRouter audioRouter;
  final StyleLoader _loader;
  final ChordRecognizer _chordRecognizer;

  UniversalStyle _style;
  double _bpm;
  bool _tempoLock = false;
  bool _acmpOn = true;
  bool _syncStart = false;
  bool _syncStop = false;
  bool _autoFill = true;
  bool _fillChord7Enabled = true;
  bool _backgroundStylePlay = false;
  MidiClockMode _midiClockMode = MidiClockMode.off;

  int _transpose = 0; // -12..+12 semitones
  int _octaveShift = 0; // -2..+2 octaves
  bool _isPlaying = false;

  StyleSectionId _activeSection = StyleSectionId.mainA;
  StyleSectionId? _pendingSection;
  StyleSectionId _activeMainVariation = StyleSectionId.mainA;
  StyleSectionId? _afterFillMainTarget;

  int _tickInSection = 0;
  int _nextEventIndex = 0;
  int _clockTickRemainder = 0;
  List<StyleMidiEvent> _activeTrackEvents = const [];
  String? _lastLoadError;

  // Tap tempo timestamps
  final List<DateTime> _tapTimes = <DateTime>[];

  // Pelacakan nada aktif per channel (`ch -> {origNote: soundingNote}`) agar anti stuck-note
  final Map<int, Map<int, int>> _soundingNotes = {
    for (final ch in Kross2CombiChannelMap.accompanimentChannels) ch: <int, int>{},
  };
  final Map<int, int> _virtualUpperSounding = <int, int>{};

  // Mini Mixer 8 Jalur (DRUM, PERC, BASS, CHORD 1-4, UPPER)
  final List<StyleMixerStrip> _mixerStrips = [
    const StyleMixerStrip(id: 'drum', label: 'DRUM', channels: [Kross2CombiChannelMap.chDrums], volume: 108),
    const StyleMixerStrip(id: 'perc', label: 'PERC', channels: [Kross2CombiChannelMap.chPercussion], volume: 96),
    const StyleMixerStrip(id: 'bass', label: 'BASS', channels: [Kross2CombiChannelMap.chBass], volume: 104),
    const StyleMixerStrip(id: 'chord1', label: 'CHORD 1', channels: [Kross2CombiChannelMap.chRhythmGuitar], volume: 92),
    const StyleMixerStrip(id: 'chord2', label: 'CHORD 2', channels: [Kross2CombiChannelMap.chPianoComping], volume: 96),
    const StyleMixerStrip(id: 'chord3', label: 'CHORD 3', channels: [Kross2CombiChannelMap.chStringsPad], volume: 88),
    const StyleMixerStrip(
      id: 'chord4',
      label: 'CHORD 4',
      channels: [Kross2CombiChannelMap.chBrassArp1, Kross2CombiChannelMap.chBrassArp2],
      volume: 90,
    ),
    const StyleMixerStrip(id: 'upper', label: 'UPPER', channels: [0], volume: 112),
  ];

  // OTS 1–4 presets
  static const List<OtsPreset> otsPresets = [
    OtsPreset(
      slot: 1,
      name: 'Grand Piano',
      upperProgram: 0,
      upperVolume: 112,
      suggestedMain: StyleSectionId.mainA,
      fill7Preferred: false,
    ),
    OtsPreset(
      slot: 2,
      name: 'E.Piano + Pad',
      upperProgram: 4,
      upperVolume: 108,
      suggestedMain: StyleSectionId.mainB,
      fill7Preferred: true,
    ),
    OtsPreset(
      slot: 3,
      name: 'Strings Ensemble',
      upperProgram: 48,
      upperVolume: 106,
      suggestedMain: StyleSectionId.mainC,
      fill7Preferred: true,
    ),
    OtsPreset(
      slot: 4,
      name: 'Brass Lead',
      upperProgram: 61,
      upperVolume: 116,
      suggestedMain: StyleSectionId.mainD,
      fill7Preferred: true,
    ),
  ];
  int _activeOtsIndex = 0;

  // Registration Memory: 10 Bank × 10 Slot (Bank 1..10, Reg 1..10)
  final List<List<StyleRegistrationSnapshot?>> _registrationBanks = List.generate(
    10,
    (_) => List<StyleRegistrationSnapshot?>.filled(10, null),
  );
  int _registrationBank = 1; // 1..10
  int? _activeRegistrationIndex;
  bool _memorizeModeArmed = false;

  // --- Workstation Layar Utama & Tab 2..10 State ---
  static const List<String> assignSources = [
    'Main',
    'Voice',
    'Drum',
    'KMP',
    'KMP Dir',
    'SF2',
    'SF2 Bank',
    'SF2 Dir',
  ];
  static const List<String> voiceTypes = [
    'Piano',
    'E.Piano',
    'Organ',
    'Guitar',
    'Strings',
    'Brass',
    'Synth',
    'Ethnic',
    'Choir',
    'Bass',
    'Drum Kit',
    'Pad',
  ];
  static const List<String> xyTargets = [
    'Cutoff (CC#74)',
    'Resonance (CC#71)',
    'Pan (CC#10)',
    'Modulation (CC#1)',
    'Expression (CC#11)',
    'Reverb (CC#91)',
    'Chorus (CC#93)',
    'Volume (CC#7)',
  ];
  static const List<String> eqBandLabels = ['60 Hz', '250 Hz', '1 kHz', '4 kHz', '12 kHz'];
  static const Map<String, List<double>> eqPresets = {
    'Flat': [0, 0, 0, 0, 0],
    'Stage Punch': [4, 2, -1, 3, 4],
    'Warm Worship': [3, 3, 0, 1, -1],
    'Dangdut Bass': [6, 3, 1, 2, 3],
    'Bright Pop': [2, -1, 1, 4, 5],
  };

  int _selectedAssignSourceIndex = 0;
  final List<double> _assignKnobs = [64, 82, 54, 70]; // 4x Knob Assign (0..127)
  double _masterAssign = 100; // 0..127
  final List<double> _assignSliders = [108, 96, 104, 92, 96, 88, 90, 112, 80, 100]; // 1..10

  // Main Monitor (Atas Tengah)
  int _monitorViewMode = 0; // 0 = Panggung, 1 = Gambar
  String _monitorImageTheme = 'Stage Rig';
  String? _customMonitorImagePath;
  String _voiceLeft = 'Warm Strings';
  String _voiceRight1 = 'Grand Piano';
  String _voiceRight2 = 'Air Pad';
  String _selectedVoiceType = 'Piano';

  // Live MIDI Channel LEDs & Spectrum Analyzer (0..15 = Ch 1..16, 16 = L, 17 = R1, 18 = R2)
  final List<double> _channelActivity = List<double>.filled(19, 0.0);

  // Main Dial & Control Grid (Atas Kanan)
  double _mainDialValue = 118;
  bool _layerDualOn = true;
  bool _splitOn = true;
  bool _metronomeOn = false;
  bool _clickOff = true;
  bool _arpeggiatorOn = false;
  bool _fxOn = true;
  bool _noAccOn = false;
  bool _accOn = true;
  bool _orientOn = false;
  bool _worldOn = false;
  bool _majMinMinorMode = false;
  String _activeKitPreset = 'SF2 Kit';
  bool _samplePadRecording = false;

  // Full 19-Channel Mixer (Ch 1..16 + L, R1, R2) untuk Tab Volume
  final List<StyleMixerStrip> _fullMixerChannels = [
    for (var i = 0; i < 16; i++)
      StyleMixerStrip(
        id: 'ch_${i + 1}',
        label: 'CH ${i + 1}',
        channels: [i],
        volume: i == 9 ? 108 : (i == 10 ? 104 : 96),
      ),
    const StyleMixerStrip(id: 'part_l', label: 'L', channels: [1], volume: 96),
    const StyleMixerStrip(id: 'part_r1', label: 'R1', channels: [0], volume: 112),
    const StyleMixerStrip(id: 'part_r2', label: 'R2', channels: [2], volume: 98),
  ];

  // Tab EQ
  bool _eqEnabled = true;
  String _activeEqPreset = 'Flat';
  final List<double> _eqBandsDb = [0, 0, 0, 0, 0];

  // Tab Reverb
  bool _reverbEnabled = true;
  String _reverbType = 'Hall';
  double _reverbLevel = 48; // CC#91
  double _reverbTime = 62;
  double _reverbPreDelay = 20;
  double _chorusLevel = 32; // CC#93

  // Tab Key Setting & Expression Bar
  String _velocityCurve = 'Medium';
  double _touchSensitivity = 96;
  int _leftOctave = 0;
  int _right1Octave = 0;
  int _right2Octave = 0;
  int _rangeOctave = 2; // 1..4
  String _xyTargetX = 'Cutoff (CC#74)';
  String _xyTargetY = 'Resonance (CC#71)';
  double _xyX = 0.5;
  double _xyY = 0.5;
  double _expressionLevel = 110; // CC#11

  // Tab Piano Roll (Playback & Mode Games)
  bool _pianoRollGameMode = false;
  int _pianoRollGameScore = 0;
  int _pianoRollGameStreak = 0;

  // Scale / Quarter-Tone Tuning (C..B = 12 nada, -50..+50 cents)
  final List<int> _scaleTuningCents = List<int>.filled(12, 0);
  String _activeScalePreset = 'Equal (12-TET)';

  static const Map<String, List<int>> scaleTuningPresets = {
    'Equal (12-TET)': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
    'Rast (C)': [0, 0, 0, 0, -50, 0, 0, 0, 0, 0, 0, -50],
    'Bayati (D)': [0, 0, 0, 0, -50, 0, 0, 0, 0, 0, 0, -50],
    'Hijaz (D)': [0, 0, 0, -25, 0, 0, -15, 0, 0, 0, 0, 0],
    'Saba (D)': [0, 0, 0, 0, -50, 0, 0, -50, 0, 0, 0, 0],
    'Pelog Mood': [0, -18, 0, -12, 0, 0, -20, 0, -15, 0, 0, -10],
  };

  // Clock internal
  final Stopwatch _stopwatch = Stopwatch();
  Timer? _clockTimer;
  int _lastElapsedUs = 0;
  double _fractionalTicks = 0.0;

  StreamSubscription<Uint8List>? _midiRxSub;

  /// Callback opsional untuk inspeksi TX di unit test.
  void Function(ArrangerMidiOutEvent event)? onMidiOutForTest;

  StyleEngine(
    this.midi, {
    MidiOutputRouter? midiRouter,
    AudioSampleRouter? audioRouter,
    StyleLoader? loader,
    UniversalStyle? initialStyle,
  })  : midiRouter = midiRouter ?? MidiOutputRouter(midi),
        audioRouter = audioRouter ?? AudioSampleRouter(midiRouter ?? MidiOutputRouter(midi)),
        _loader = loader ?? StyleLoader(),
        _chordRecognizer = ChordRecognizer(
          splitPoint: ChordRecognizer.defaultSplitPoint,
          chordMemoryHold: true,
        ),
        _style = initialStyle ?? UniversalStyle.createBuiltInStagePop(),
        _bpm = (initialStyle ?? UniversalStyle.createBuiltInStagePop()).defaultBpm {
    _fillChord7Enabled = _style.fillChord7Enabled;
    _chordRecognizer.setManualChord(const RecognizedChord(root: 0, quality: ChordQuality.major));
    _prepareSectionEvents(_activeSection);

    _midiRxSub = midi.onMidiData.listen(processIncomingMidi);
  }

  // --- Getters ---
  UniversalStyle get style => _style;
  double get bpm => _bpm;
  bool get tempoLock => _tempoLock;
  bool get acmpOn => _acmpOn;
  bool get syncStart => _syncStart;
  bool get syncStop => _syncStop;
  bool get autoFill => _autoFill;
  bool get fillChord7Enabled => _fillChord7Enabled;
  bool get chordHold => _chordRecognizer.chordMemoryHold;
  bool get backgroundStylePlay => _backgroundStylePlay;
  MidiClockMode get midiClockMode => _midiClockMode;
  int get transpose => _transpose;
  int get octaveShift => _octaveShift;
  bool get isPlaying => _isPlaying;
  int get splitPoint => _chordRecognizer.splitPoint;
  String get splitPointName => ChordRecognizer.midiNoteName(_chordRecognizer.splitPoint);
  StyleSectionId get activeSection => _activeSection;
  StyleSectionId? get pendingSection => _pendingSection;
  StyleSectionId get activeMainVariation => _activeMainVariation;
  RecognizedChord? get currentChord => _chordRecognizer.currentChord;
  String? get lastLoadError => _lastLoadError;

  StyleMidiTarget get midiTarget => midiRouter.target;
  String get activeMidiTargetDescription => midiRouter.activeTargetDescription;
  StyleAudioRoutingMode get audioRoutingMode => audioRouter.mode;
  List<SamplePadSlot> get samplePads => audioRouter.pads;

  List<StyleMixerStrip> get mixerStrips => List.unmodifiable(_mixerStrips);
  List<StyleMixerStrip> get fullMixerChannels => List.unmodifiable(_fullMixerChannels);
  int get activeOtsIndex => _activeOtsIndex;
  int get registrationBank => _registrationBank;
  List<StyleRegistrationSnapshot?> get registrations =>
      List.unmodifiable(_registrationBanks[_registrationBank - 1]);
  int? get activeRegistrationIndex => _activeRegistrationIndex;
  bool get memorizeModeArmed => _memorizeModeArmed;
  List<int> get scaleTuningCents => List.unmodifiable(_scaleTuningCents);
  String get activeScalePreset => _activeScalePreset;
  bool get hasCustomScaleTuning => _scaleTuningCents.any((c) => c != 0);

  // Workstation Getters
  int get selectedAssignSourceIndex => _selectedAssignSourceIndex;
  String get selectedAssignSource => assignSources[_selectedAssignSourceIndex];
  List<double> get assignKnobs => List.unmodifiable(_assignKnobs);
  double get masterAssign => _masterAssign;
  List<double> get assignSliders => List.unmodifiable(_assignSliders);
  int get monitorViewMode => _monitorViewMode;
  String get monitorImageTheme => _monitorImageTheme;
  String? get customMonitorImagePath => _customMonitorImagePath;
  String get voiceLeft => _voiceLeft;
  String get voiceRight1 => _voiceRight1;
  String get voiceRight2 => _voiceRight2;
  String get selectedVoiceType => _selectedVoiceType;
  List<double> get channelActivity => List.unmodifiable(_channelActivity);
  double get mainDialValue => _mainDialValue;
  bool get layerDualOn => _layerDualOn;
  bool get splitOn => _splitOn;
  bool get metronomeOn => _metronomeOn;
  bool get clickOff => _clickOff;
  bool get arpeggiatorOn => _arpeggiatorOn;
  bool get fxOn => _fxOn;
  bool get noAccOn => _noAccOn;
  bool get accOn => _accOn;
  bool get orientOn => _orientOn;
  bool get worldOn => _worldOn;
  bool get majMinMinorMode => _majMinMinorMode;
  String get activeKitPreset => _activeKitPreset;
  bool get samplePadRecording => _samplePadRecording;

  bool get eqEnabled => _eqEnabled;
  String get activeEqPreset => _activeEqPreset;
  List<double> get eqBandsDb => List.unmodifiable(_eqBandsDb);

  bool get reverbEnabled => _reverbEnabled;
  String get reverbType => _reverbType;
  double get reverbLevel => _reverbLevel;
  double get reverbTime => _reverbTime;
  double get reverbPreDelay => _reverbPreDelay;
  double get chorusLevel => _chorusLevel;

  String get velocityCurve => _velocityCurve;
  double get touchSensitivity => _touchSensitivity;
  int get leftOctave => _leftOctave;
  int get right1Octave => _right1Octave;
  int get right2Octave => _right2Octave;
  int get rangeOctave => _rangeOctave;
  String get xyTargetX => _xyTargetX;
  String get xyTargetY => _xyTargetY;
  double get xyX => _xyX;
  double get xyY => _xyY;
  double get expressionLevel => _expressionLevel;

  bool get pianoRollGameMode => _pianoRollGameMode;
  int get pianoRollGameScore => _pianoRollGameScore;
  int get pianoRollGameStreak => _pianoRollGameStreak;

  /// Event MIDI dari section yang sedang aktif (untuk visualisasi Piano Roll).
  List<StyleMidiEvent> get currentSectionEvents => List.unmodifiable(_activeTrackEvents);

  int get ticksPerBeat => _style.ticksPerBeat;
  int get ticksPerBar => _style.ticksPerBar;
  int get currentTickInSection => _tickInSection;
  int get currentBar => (_tickInSection ~/ ticksPerBar) + 1;
  int get currentBeat => ((_tickInSection % ticksPerBar) ~/ ticksPerBeat) + 1;

  bool get isFillChord7ActiveNow =>
      _isPlaying && _fillChord7Enabled && _activeSection.isFillOrBreak;

  RecognizedChord get effectivePlaybackChord {
    final base = _chordRecognizer.currentChord ?? const RecognizedChord(root: 0, quality: ChordQuality.major);
    if (_fillChord7Enabled && _activeSection.isFillOrBreak) {
      return base.toSeventhVariant();
    }
    return base;
  }

  String get chordDisplayText {
    final c = _chordRecognizer.currentChord;
    if (c == null) return 'N.C.';
    if (isFillChord7ActiveNow) {
      return c.toSeventhVariant().displayName;
    }
    return c.displayName;
  }

  // --- Isolasi Tab STYLE ---

  /// Dipanggil otomatis ketika pengguna berpindah keluar dari tab **`STYLE`**.
  /// Menghentikan playback dan mengirim **All Notes Off (`CC#123`)** pada semua channel style
  /// agar tidak ada nada menggantung, kecuali opsi `Background Style Play` diaktifkan.
  void onLeaveStyleTab() {
    _releaseVirtualUpperNotes();
    if (_backgroundStylePlay) return;
    if (_isPlaying) {
      stop();
    } else {
      sendAllStyleNotesOff();
    }
  }

  /// Kirim `CC#123` (All Notes Off) secara eksplisit pada seluruh channel style (`Ch 9–16`).
  void sendAllStyleNotesOff() {
    for (final ch in Kross2CombiChannelMap.accompanimentChannels) {
      midiRouter.sendChannelAllNotesOff(ch);
    }
  }

  // --- Style Loading ---

  void loadStyle(UniversalStyle newStyle) {
    final wasPlaying = _isPlaying;
    if (wasPlaying) stop();

    _style = newStyle.copyWith(fillChord7Enabled: _fillChord7Enabled);
    if (!_tempoLock) {
      _bpm = newStyle.defaultBpm.clamp(40.0, 240.0);
    }
    _lastLoadError = null;
    _pendingSection = null;
    _afterFillMainTarget = null;

    _activeMainVariation = _firstAvailable([
          StyleSectionId.mainA,
          StyleSectionId.mainB,
          StyleSectionId.mainC,
          StyleSectionId.mainD,
        ]) ??
        (newStyle.sections.isNotEmpty ? newStyle.sections.keys.first : StyleSectionId.mainA);
    _activeSection = _activeMainVariation;
    _tickInSection = 0;
    _prepareSectionEvents(_activeSection);
    _sendStyleSetupEvents();
    notifyListeners();
  }

  bool loadStyleBytes(Uint8List bytes, {String? fileName}) {
    try {
      final parsed = _loader.loadFromBytes(bytes, fileName: fileName);
      loadStyle(parsed);
      return true;
    } catch (e) {
      _lastLoadError = e.toString();
      notifyListeners();
      return false;
    }
  }

  void loadBuiltInStyle() => loadStyle(UniversalStyle.createBuiltInStagePop());

  // --- Multi-Target MIDI & Audio Sample Routing ---

  Future<void> setMidiTarget(StyleMidiTarget target) async {
    if (midiRouter.target == target) return;
    sendAllStyleNotesOff();
    await midiRouter.setTarget(target);
    notifyListeners();
  }

  void setAudioRoutingMode(StyleAudioRoutingMode mode) {
    if (audioRouter.mode == mode) return;
    audioRouter.setMode(mode);
    notifyListeners();
  }

  Future<void> triggerSamplePad(int padIndex) async {
    await audioRouter.triggerPad(padIndex);
    notifyListeners();
  }

  Future<void> stopSamplePad(int padIndex) async {
    await audioRouter.stopPad(padIndex);
    notifyListeners();
  }

  Future<void> stopAllSamplePads() async {
    await audioRouter.stopAllPads();
    notifyListeners();
  }

  void assignSamplePadFile(int padIndex, {required String filePath, String? label, bool? loop}) {
    audioRouter.assignSampleFile(padIndex, filePath: filePath, label: label, loop: loop);
    notifyListeners();
  }

  void setSamplePadVolume(int padIndex, double volume) {
    audioRouter.setPadVolume(padIndex, volume);
    notifyListeners();
  }

  void toggleSamplePadLoop(int padIndex) {
    audioRouter.togglePadLoop(padIndex);
    notifyListeners();
  }

  // --- Controls ---

  void setBpm(double value) {
    final clamped = value.clamp(40.0, 240.0);
    if ((clamped - _bpm).abs() < 0.01) return;
    _bpm = clamped;
    notifyListeners();
  }

  void nudgeBpm(double delta) => setBpm(_bpm + delta);

  /// Hitung BPM rata-rata dari ketukan Tap Tempo (window maks 2.5 detik, 4 tap terakhir).
  void tapTempo([DateTime? nowOverride]) {
    final now = nowOverride ?? DateTime.now();
    if (_tapTimes.isNotEmpty && now.difference(_tapTimes.last).inMilliseconds > 2500) {
      _tapTimes.clear();
    }
    _tapTimes.add(now);
    if (_tapTimes.length > 5) {
      _tapTimes.removeAt(0);
    }
    if (_tapTimes.length >= 2) {
      var sumMs = 0;
      for (var i = 1; i < _tapTimes.length; i++) {
        sumMs += _tapTimes[i].difference(_tapTimes[i - 1]).inMilliseconds;
      }
      final avgMs = sumMs / (_tapTimes.length - 1);
      if (avgMs > 200) {
        setBpm((60000.0 / avgMs).roundToDouble());
      }
    }
  }

  void setTempoLock(bool locked) {
    if (_tempoLock == locked) return;
    _tempoLock = locked;
    notifyListeners();
  }

  void toggleTempoLock() => setTempoLock(!_tempoLock);

  void setBackgroundStylePlay(bool enabled) {
    if (_backgroundStylePlay == enabled) return;
    _backgroundStylePlay = enabled;
    notifyListeners();
  }

  void toggleBackgroundStylePlay() => setBackgroundStylePlay(!_backgroundStylePlay);

  void setMidiClockMode(MidiClockMode mode) {
    if (_midiClockMode == mode) return;
    _midiClockMode = mode;
    notifyListeners();
  }

  void cycleMidiClockMode() {
    final next = switch (_midiClockMode) {
      MidiClockMode.off => MidiClockMode.master,
      MidiClockMode.master => MidiClockMode.slave,
      MidiClockMode.slave => MidiClockMode.off,
    };
    setMidiClockMode(next);
  }

  void setTranspose(int semitones) {
    final clamped = semitones.clamp(-12, 12);
    if (_transpose == clamped) return;
    _transpose = clamped;
    if (_isPlaying) {
      _releaseHarmonicAndBassNotes();
    }
    notifyListeners();
  }

  void setOctaveShift(int octaves) {
    final clamped = octaves.clamp(-2, 2);
    if (_octaveShift == clamped) return;
    _octaveShift = clamped;
    notifyListeners();
  }

  void setAcmpOn(bool enabled) {
    if (_acmpOn == enabled) return;
    _acmpOn = enabled;
    if (!_acmpOn) {
      _releaseHarmonicAndBassNotes();
    }
    notifyListeners();
  }

  void toggleAcmp() => setAcmpOn(!_acmpOn);

  void setSyncStart(bool enabled) {
    if (_syncStart == enabled) return;
    _syncStart = enabled;
    notifyListeners();
  }

  void toggleSyncStart() => setSyncStart(!_syncStart);

  void setSyncStop(bool enabled) {
    if (_syncStop == enabled) return;
    _syncStop = enabled;
    notifyListeners();
  }

  void toggleSyncStop() => setSyncStop(!_syncStop);

  void setAutoFill(bool enabled) {
    if (_autoFill == enabled) return;
    _autoFill = enabled;
    notifyListeners();
  }

  void toggleAutoFill() => setAutoFill(!_autoFill);

  void setFillChord7Enabled(bool enabled) {
    if (_fillChord7Enabled == enabled) return;
    _fillChord7Enabled = enabled;
    _style = _style.copyWith(fillChord7Enabled: enabled);
    if (_activeSection.isFillOrBreak) {
      _prepareSectionEvents(_activeSection, keepTickPosition: true);
    }
    notifyListeners();
  }

  void toggleFillChord7() => setFillChord7Enabled(!_fillChord7Enabled);

  void setChordHold(bool enabled) {
    if (_chordRecognizer.chordMemoryHold == enabled) return;
    _chordRecognizer.chordMemoryHold = enabled;
    if (!enabled && !_chordRecognizer.hasHeldLeftNotes) {
      _chordRecognizer.clearHeldNotes(clearChord: true);
      if (_isPlaying) _releaseHarmonicAndBassNotes();
    }
    notifyListeners();
  }

  void toggleChordHold() => setChordHold(!chordHold);

  void setSplitPoint(int midiNote) {
    final clamped = midiNote.clamp(36, 84);
    if (_chordRecognizer.splitPoint == clamped) return;
    _chordRecognizer.splitPoint = clamped;
    notifyListeners();
  }

  // --- Mini Mixer (DRUM, PERC, BASS, CHORD 1-4, UPPER) ---

  void setMixerVolume(int stripIndex, int volume) {
    if (stripIndex < 0 || stripIndex >= _mixerStrips.length) return;
    final v = volume.clamp(0, 127);
    final strip = _mixerStrips[stripIndex];
    _mixerStrips[stripIndex] = strip.copyWith(volume: v);
    for (final ch in strip.channels) {
      midiRouter.sendControlChange(ch, 7, v);
    }
    notifyListeners();
  }

  void toggleMixerMute(int stripIndex) {
    if (stripIndex < 0 || stripIndex >= _mixerStrips.length) return;
    final strip = _mixerStrips[stripIndex];
    final nextMuted = !strip.muted;
    _mixerStrips[stripIndex] = strip.copyWith(muted: nextMuted);
    if (nextMuted) {
      for (final ch in strip.channels) {
        _releaseChannelNotes(ch);
      }
    }
    notifyListeners();
  }

  void toggleMixerSolo(int stripIndex) {
    if (stripIndex < 0 || stripIndex >= _mixerStrips.length) return;
    final strip = _mixerStrips[stripIndex];
    _mixerStrips[stripIndex] = strip.copyWith(solo: !strip.solo);
    for (final s in _mixerStrips) {
      if (!_isStripAudible(s)) {
        for (final ch in s.channels) {
          _releaseChannelNotes(ch);
        }
      }
    }
    notifyListeners();
  }

  bool _isStripAudible(StyleMixerStrip strip) {
    if (strip.muted) return false;
    final anySolo = _mixerStrips.any((s) => s.solo);
    if (anySolo && !strip.solo) return false;
    return true;
  }

  bool _isChannelAudible(int ch) {
    for (final strip in _mixerStrips) {
      if (strip.channels.contains(ch)) {
        return _isStripAudible(strip);
      }
    }
    return true;
  }

  // --- OTS 1–4 & Registration Memory 1–8 ---

  void selectOts(int zeroBasedIndex) {
    if (zeroBasedIndex < 0 || zeroBasedIndex >= otsPresets.length) return;
    _activeOtsIndex = zeroBasedIndex;
    final ots = otsPresets[zeroBasedIndex];
    // Kirim Program Change & Volume ke jalur Upper (Ch 1 / idx 0) untuk OTS
    midiRouter.sendProgramChange(0, ots.upperProgram);
    setMixerVolume(_mixerStrips.length - 1, ots.upperVolume);
    setFillChord7Enabled(ots.fill7Preferred);
    if (_style.hasSection(ots.suggestedMain)) {
      selectSection(ots.suggestedMain);
    }
    notifyListeners();
  }

  void toggleMemorizeMode() {
    _memorizeModeArmed = !_memorizeModeArmed;
    notifyListeners();
  }

  void setRegistrationBank(int bankOneBased) {
    final next = bankOneBased.clamp(1, 10);
    if (_registrationBank == next) return;
    _registrationBank = next;
    _activeRegistrationIndex = null;
    notifyListeners();
  }

  void cycleRegistrationBank() => setRegistrationBank(_registrationBank >= 10 ? 1 : _registrationBank + 1);

  void storeRegistration(int slotIndex, {String? label}) {
    final bankSlots = _registrationBanks[_registrationBank - 1];
    if (slotIndex < 0 || slotIndex >= bankSlots.length) return;
    bankSlots[slotIndex] = StyleRegistrationSnapshot(
      slot: slotIndex + 1,
      label: label ?? 'B$_registrationBank·R${slotIndex + 1} (${_activeMainVariation.shortLabel})',
      mainVariation: _activeMainVariation,
      bpm: _bpm,
      transpose: _transpose,
      octaveShift: _octaveShift,
      acmpOn: _acmpOn,
      autoFill: _autoFill,
      fillChord7Enabled: _fillChord7Enabled,
      chordHold: chordHold,
      tempoLock: _tempoLock,
      splitPoint: splitPoint,
      activeOtsIndex: _activeOtsIndex,
      mixerVolumes: _mixerStrips.map((s) => s.volume).toList(),
      mixerMutes: _mixerStrips.map((s) => s.muted).toList(),
      scaleTuningCents: List<int>.from(_scaleTuningCents),
    );
    _activeRegistrationIndex = slotIndex;
    _memorizeModeArmed = false;
    notifyListeners();
  }

  bool recallRegistration(int slotIndex) {
    final bankSlots = _registrationBanks[_registrationBank - 1];
    if (slotIndex < 0 || slotIndex >= bankSlots.length) return false;
    if (_memorizeModeArmed) {
      storeRegistration(slotIndex);
      return true;
    }
    final snap = bankSlots[slotIndex];
    if (snap == null) return false;

    _activeRegistrationIndex = slotIndex;
    if (!_tempoLock) {
      _bpm = snap.bpm.clamp(40.0, 240.0);
    }
    _transpose = snap.transpose.clamp(-12, 12);
    _octaveShift = snap.octaveShift.clamp(-2, 2);
    _acmpOn = snap.acmpOn;
    _autoFill = snap.autoFill;
    _fillChord7Enabled = snap.fillChord7Enabled;
    _style = _style.copyWith(fillChord7Enabled: _fillChord7Enabled);
    _chordRecognizer.chordMemoryHold = snap.chordHold;
    _tempoLock = snap.tempoLock;
    _chordRecognizer.splitPoint = snap.splitPoint.clamp(36, 84);
    _activeOtsIndex = snap.activeOtsIndex.clamp(0, otsPresets.length - 1);

    for (var i = 0; i < _mixerStrips.length && i < snap.mixerVolumes.length; i++) {
      _mixerStrips[i] = _mixerStrips[i].copyWith(
        volume: snap.mixerVolumes[i],
        muted: i < snap.mixerMutes.length ? snap.mixerMutes[i] : false,
      );
      for (final ch in _mixerStrips[i].channels) {
        midiRouter.sendControlChange(ch, 7, snap.mixerVolumes[i]);
      }
    }
    for (var i = 0; i < 12 && i < snap.scaleTuningCents.length; i++) {
      _scaleTuningCents[i] = snap.scaleTuningCents[i];
    }
    midiRouter.sendScaleTuning12(_scaleTuningCents);
    if (_style.hasSection(snap.mainVariation)) {
      selectSection(snap.mainVariation);
    }
    notifyListeners();
    return true;
  }

  // --- Scale / Quarter-Tone Tuning (C–B, -50..+50 cents) ---

  void setScaleNoteCents(int pitchClass, int cents) {
    final pc = ((pitchClass % 12) + 12) % 12;
    final clamped = cents.clamp(-50, 50);
    if (_scaleTuningCents[pc] == clamped) return;
    _scaleTuningCents[pc] = clamped;
    _activeScalePreset = 'Custom';
    midiRouter.sendScaleTuning12(_scaleTuningCents);
    notifyListeners();
  }

  void toggleQuarterToneNote(int pitchClass) {
    final pc = ((pitchClass % 12) + 12) % 12;
    setScaleNoteCents(pc, _scaleTuningCents[pc] == -50 ? 0 : -50);
  }

  void applyScalePreset(String presetName) {
    final preset = scaleTuningPresets[presetName];
    if (preset == null) return;
    for (var i = 0; i < 12; i++) {
      _scaleTuningCents[i] = preset[i];
    }
    _activeScalePreset = presetName;
    midiRouter.sendScaleTuning12(_scaleTuningCents);
    notifyListeners();
  }

  void resetScaleTuning() => applyScalePreset('Equal (12-TET)');

  // --- Workstation Layar Utama & Tab 2..10 Controllers ---

  void setAssignSourceIndex(int index) {
    final idx = index.clamp(0, assignSources.length - 1);
    if (_selectedAssignSourceIndex == idx) return;
    _selectedAssignSourceIndex = idx;
    notifyListeners();
  }

  void setAssignKnob(int index, double value) {
    if (index < 0 || index >= _assignKnobs.length) return;
    final v = value.clamp(0.0, 127.0);
    _assignKnobs[index] = v;
    const knobCcs = [74, 71, 73, 72]; // Cutoff, Resonance, Attack, Release
    midiRouter.sendControlChange(0, knobCcs[index], v.round());
    notifyListeners();
  }

  void setMasterAssign(double value) {
    _masterAssign = value.clamp(0.0, 127.0);
    midiRouter.sendControlChange(0, 7, _masterAssign.round());
    notifyListeners();
  }

  void setAssignSlider(int index, double value) {
    if (index < 0 || index >= _assignSliders.length) return;
    final v = value.clamp(0.0, 127.0);
    _assignSliders[index] = v;
    if (index < _mixerStrips.length) {
      setMixerVolume(index, v.round());
      return;
    }
    notifyListeners();
  }

  void setMonitorViewMode(int mode) {
    final m = mode.clamp(0, 1);
    if (_monitorViewMode == m) return;
    _monitorViewMode = m;
    notifyListeners();
  }

  void setMonitorImageTheme(String theme, {String? customPath}) {
    _monitorImageTheme = theme;
    if (customPath != null) _customMonitorImagePath = customPath;
    notifyListeners();
  }

  void selectVoiceType(String type) {
    _selectedVoiceType = type;
    _voiceRight1 = switch (type) {
      'Piano' => 'Grand Piano',
      'E.Piano' => 'Stage E.Piano',
      'Organ' => 'Jazz Drawbar',
      'Guitar' => 'Nylon Guitar',
      'Strings' => 'Lush Strings',
      'Brass' => 'Power Brass',
      'Synth' => 'Poly Lead',
      'Ethnic' => 'Suling Sunda',
      'Choir' => 'Worship Choir',
      'Bass' => 'Finger Bass',
      'Drum Kit' => 'Standard Kit',
      _ => 'Warm Pad',
    };
    final gmProg = switch (type) {
      'Piano' => 0,
      'E.Piano' => 4,
      'Organ' => 16,
      'Guitar' => 24,
      'Strings' => 48,
      'Brass' => 61,
      'Synth' => 81,
      'Ethnic' => 73,
      'Choir' => 52,
      'Bass' => 33,
      _ => 89,
    };
    midiRouter.sendProgramChange(0, gmProg);
    _pulseChannelActivity(17, 0.9);
    notifyListeners();
  }

  void setVoices({String? left, String? right1, String? right2}) {
    if (left != null) _voiceLeft = left;
    if (right1 != null) _voiceRight1 = right1;
    if (right2 != null) _voiceRight2 = right2;
    notifyListeners();
  }

  void setMainDialValue(double value) {
    final v = value.clamp(40.0, 240.0);
    _mainDialValue = v;
    setBpm(v);
  }

  void stepMainDial(int delta) => setMainDialValue(_bpm + delta);

  void toggleLayerDual() {
    _layerDualOn = !_layerDualOn;
    notifyListeners();
  }

  void toggleSplit() {
    _splitOn = !_splitOn;
    notifyListeners();
  }

  void toggleMetronome() {
    _metronomeOn = !_metronomeOn;
    if (_metronomeOn) _clickOff = false;
    notifyListeners();
  }

  void toggleClickOff() {
    _clickOff = !_clickOff;
    if (_clickOff) _metronomeOn = false;
    notifyListeners();
  }

  void toggleArpeggiator() {
    _arpeggiatorOn = !_arpeggiatorOn;
    notifyListeners();
  }

  void toggleFx() {
    _fxOn = !_fxOn;
    notifyListeners();
  }

  void toggleNoAcc() {
    _noAccOn = !_noAccOn;
    if (_noAccOn) {
      _accOn = false;
      setAcmpOn(false);
    } else {
      _accOn = true;
      setAcmpOn(true);
    }
    notifyListeners();
  }

  void toggleAcc() {
    _accOn = !_accOn;
    _noAccOn = !_accOn;
    setAcmpOn(_accOn);
  }

  void toggleOrient() {
    _orientOn = !_orientOn;
    if (_orientOn) {
      applyScalePreset('Rast (C)');
    } else {
      resetScaleTuning();
    }
  }

  void toggleWorld() {
    _worldOn = !_worldOn;
    notifyListeners();
  }

  void setActiveKitPreset(String preset) {
    _activeKitPreset = preset;
    notifyListeners();
  }

  void toggleMajMinMode() {
    _majMinMinorMode = !_majMinMinorMode;
    final cur = _chordRecognizer.currentChord ?? const RecognizedChord(root: 0, quality: ChordQuality.major);
    final nextQ = _majMinMinorMode ? ChordQuality.minor : ChordQuality.major;
    triggerManualChord(RecognizedChord(root: cur.root, bass: cur.bass, quality: nextQ), triggerSyncStart: false);
  }

  void toggleSamplePadRecording() {
    _samplePadRecording = !_samplePadRecording;
    notifyListeners();
  }

  /// Tombol **Panic**: hentikan style, sample pads, dan kirim `CC#120` + `CC#123` pada Ch 1–16.
  void panic() {
    if (_isPlaying) stop();
    stopAllSamplePads();
    _releaseVirtualUpperNotes();
    for (var ch = 0; ch < 16; ch++) {
      midiRouter.sendControlChange(ch, 120, 0); // All Sound Off
      midiRouter.sendControlChange(ch, 123, 0); // All Notes Off
    }
    for (var i = 0; i < _channelActivity.length; i++) {
      _channelActivity[i] = 0.0;
    }
    notifyListeners();
  }

  // Full Mixer 16-Channel + L / R1 / R2 (Tab Volume)
  void setFullMixerVolume(int index, int volume) {
    if (index < 0 || index >= _fullMixerChannels.length) return;
    final v = volume.clamp(0, 127);
    final strip = _fullMixerChannels[index];
    _fullMixerChannels[index] = strip.copyWith(volume: v);
    for (final ch in strip.channels) {
      midiRouter.sendControlChange(ch, 7, v);
    }
    notifyListeners();
  }

  void toggleFullMixerMute(int index) {
    if (index < 0 || index >= _fullMixerChannels.length) return;
    final strip = _fullMixerChannels[index];
    _fullMixerChannels[index] = strip.copyWith(muted: !strip.muted);
    if (!strip.muted) {
      for (final ch in strip.channels) {
        _releaseChannelNotes(ch);
      }
    }
    notifyListeners();
  }

  void toggleFullMixerSolo(int index) {
    if (index < 0 || index >= _fullMixerChannels.length) return;
    final strip = _fullMixerChannels[index];
    _fullMixerChannels[index] = strip.copyWith(solo: !strip.solo);
    notifyListeners();
  }

  // Tab EQ
  void toggleEqEnabled() {
    _eqEnabled = !_eqEnabled;
    notifyListeners();
  }

  void setEqBandDb(int bandIndex, double db) {
    if (bandIndex < 0 || bandIndex >= _eqBandsDb.length) return;
    _eqBandsDb[bandIndex] = db.clamp(-12.0, 12.0);
    _activeEqPreset = 'Custom';
    notifyListeners();
  }

  void applyEqPreset(String name) {
    final vals = eqPresets[name];
    if (vals == null) return;
    for (var i = 0; i < _eqBandsDb.length; i++) {
      _eqBandsDb[i] = vals[i];
    }
    _activeEqPreset = name;
    notifyListeners();
  }

  // Tab Reverb
  void toggleReverbEnabled() {
    _reverbEnabled = !_reverbEnabled;
    midiRouter.sendControlChange(0, 91, _reverbEnabled ? _reverbLevel.round() : 0);
    notifyListeners();
  }

  void setReverbType(String type) {
    _reverbType = type;
    notifyListeners();
  }

  void setReverbLevel(double val) {
    _reverbLevel = val.clamp(0.0, 127.0);
    if (_reverbEnabled) {
      for (final ch in Kross2CombiChannelMap.accompanimentChannels) {
        midiRouter.sendControlChange(ch, 91, _reverbLevel.round());
      }
    }
    notifyListeners();
  }

  void setReverbTime(double val) {
    _reverbTime = val.clamp(0.0, 127.0);
    notifyListeners();
  }

  void setReverbPreDelay(double val) {
    _reverbPreDelay = val.clamp(0.0, 127.0);
    notifyListeners();
  }

  void setChorusLevel(double val) {
    _chorusLevel = val.clamp(0.0, 127.0);
    for (final ch in Kross2CombiChannelMap.accompanimentChannels) {
      midiRouter.sendControlChange(ch, 93, _chorusLevel.round());
    }
    notifyListeners();
  }

  // Tab Key Setting & Expression Bar
  void setVelocityCurve(String curve) {
    _velocityCurve = curve;
    notifyListeners();
  }

  void setTouchSensitivity(double val) {
    _touchSensitivity = val.clamp(0.0, 127.0);
    notifyListeners();
  }

  void setPartOctaves({int? left, int? right1, int? right2}) {
    if (left != null) _leftOctave = left.clamp(-2, 2);
    if (right1 != null) _right1Octave = right1.clamp(-2, 2);
    if (right2 != null) _right2Octave = right2.clamp(-2, 2);
    notifyListeners();
  }

  void setRangeOctave(int octaves) {
    _rangeOctave = octaves.clamp(1, 4);
    notifyListeners();
  }

  void setXyTargetX(String target) {
    _xyTargetX = target;
    notifyListeners();
  }

  void setXyTargetY(String target) {
    _xyTargetY = target;
    notifyListeners();
  }

  void setXyPad(double x, double y) {
    _xyX = x.clamp(0.0, 1.0);
    _xyY = y.clamp(0.0, 1.0);
    midiRouter.sendControlChange(0, _ccForXyTarget(_xyTargetX), (_xyX * 127).round());
    midiRouter.sendControlChange(0, _ccForXyTarget(_xyTargetY), (_xyY * 127).round());
    notifyListeners();
  }

  void setExpressionLevel(double val) {
    _expressionLevel = val.clamp(0.0, 127.0);
    midiRouter.sendControlChange(0, 11, _expressionLevel.round());
    notifyListeners();
  }

  static int _ccForXyTarget(String target) {
    if (target.contains('#74')) return 74;
    if (target.contains('#71')) return 71;
    if (target.contains('#10')) return 10;
    if (target.contains('#11')) return 11;
    if (target.contains('#91')) return 91;
    if (target.contains('#93')) return 93;
    if (target.contains('#7')) return 7;
    return 1;
  }

  // Tab Piano Roll (Playback & Mode Games)
  void togglePianoRollGameMode() {
    _pianoRollGameMode = !_pianoRollGameMode;
    notifyListeners();
  }

  void submitPianoRollGameHit(bool correct) {
    if (correct) {
      _pianoRollGameStreak++;
      _pianoRollGameScore += 100 + (_pianoRollGameStreak * 10);
    } else {
      _pianoRollGameStreak = 0;
    }
    notifyListeners();
  }

  void resetPianoRollGame() {
    _pianoRollGameScore = 0;
    _pianoRollGameStreak = 0;
    notifyListeners();
  }

  void _pulseChannelActivity(int idx, double level) {
    if (idx < 0 || idx >= _channelActivity.length) return;
    _channelActivity[idx] = level.clamp(0.0, 1.0);
  }

  void _decayChannelActivity() {
    for (var i = 0; i < _channelActivity.length; i++) {
      if (_channelActivity[i] > 0.01) {
        _channelActivity[i] = (_channelActivity[i] * 0.72).clamp(0.0, 1.0);
      } else {
        _channelActivity[i] = 0.0;
      }
    }
  }

  // --- Manual Chord & Virtual Keyboard Input ---

  void triggerManualChord(RecognizedChord chord, {bool triggerSyncStart = true}) {
    final prev = _chordRecognizer.currentChord;
    _chordRecognizer.setManualChord(chord);
    if (prev != chord && _isPlaying) {
      _onChordChangedWhilePlaying();
    }
    if (triggerSyncStart && !_isPlaying && _syncStart) {
      start();
      return;
    }
    notifyListeners();
  }

  /// Input tuts virtual layar sentuh:
  /// - `<= splitPoint`: deteksi akor tangan kiri (+ Sync Start).
  /// - `> splitPoint`: melodi Upper di Ch 1 (`0`) dengan Transpose & Octave Shift.
  void virtualKeyDown(int midiNote, {int velocity = 104}) {
    if (_chordRecognizer.isInLeftZone(midiNote)) {
      processIncomingMidi(Uint8List.fromList([0x90, midiNote & 0x7F, velocity & 0x7F]));
      return;
    }
    if (!_isChannelAudible(0)) return;
    final outNote = (midiNote + _transpose + _octaveShift * 12).clamp(0, 127);
    _virtualUpperSounding[midiNote] = outNote;
    midiRouter.sendNoteOn(0, outNote, velocity);
  }

  void virtualKeyUp(int midiNote) {
    if (_chordRecognizer.isInLeftZone(midiNote)) {
      processIncomingMidi(Uint8List.fromList([0x80, midiNote & 0x7F, 0]));
      return;
    }
    final sounding = _virtualUpperSounding.remove(midiNote);
    if (sounding != null) {
      midiRouter.sendNoteOff(0, sounding);
    }
  }

  void _releaseVirtualUpperNotes() {
    for (final note in _virtualUpperSounding.values.toList()) {
      midiRouter.sendNoteOff(0, note);
    }
    _virtualUpperSounding.clear();
  }

  // --- Transport ---

  void start() {
    if (_isPlaying) return;
    if (!_style.hasSection(_activeSection)) {
      _activeSection = _activeMainVariation;
    }
    _syncStart = false;
    _isPlaying = true;
    _tickInSection = 0;
    _clockTickRemainder = 0;
    _prepareSectionEvents(_activeSection);
    _sendStyleSetupEvents();
    if (_midiClockMode == MidiClockMode.master) {
      midiRouter.sendRealtimeStatusByte(0xFA); // MIDI Start
    }

    _dispatchEventsUpTo(0);

    _stopwatch
      ..reset()
      ..start();
    _lastElapsedUs = 0;
    _fractionalTicks = 0.0;
    _clockTimer?.cancel();
    if (_midiClockMode != MidiClockMode.slave) {
      _clockTimer = Timer.periodic(const Duration(milliseconds: 5), _onClockTick);
    }
    notifyListeners();
  }

  void stop({bool rearmSyncStart = false}) {
    _clockTimer?.cancel();
    _clockTimer = null;
    _stopwatch.stop();
    if (_isPlaying && _midiClockMode == MidiClockMode.master) {
      midiRouter.sendRealtimeStatusByte(0xFC); // MIDI Stop
    }
    _isPlaying = false;
    _pendingSection = null;
    _afterFillMainTarget = null;
    _tickInSection = 0;
    _nextEventIndex = 0;
    if (rearmSyncStart) {
      _syncStart = true;
    }
    _releaseAllAccompanimentNotes();
    notifyListeners();
  }

  void toggleStartStop() {
    if (_isPlaying) {
      stop();
    } else {
      start();
    }
  }

  // --- Quantized Section Switching (15 Section) ---

  void selectSection(StyleSectionId target) {
    if (!_style.hasSection(target)) return;

    if (!_isPlaying) {
      _activeSection = target;
      if (target.isMain) {
        _activeMainVariation = target;
      }
      _pendingSection = null;
      _afterFillMainTarget = target.pairedMain;
      _tickInSection = 0;
      _prepareSectionEvents(_activeSection);
      notifyListeners();
      return;
    }

    if (target.isMain) {
      final previousMain = _activeMainVariation;
      _activeMainVariation = target;

      if (_autoFill &&
          _activeSection.isMain &&
          target != previousMain &&
          _style.hasSection(target.pairedFill)) {
        _pendingSection = target.pairedFill;
        _afterFillMainTarget = target;
      } else {
        _pendingSection = target;
        _afterFillMainTarget = null;
      }
    } else if (target.isFillOrBreak) {
      _pendingSection = target;
      _afterFillMainTarget = target.pairedMain ?? _activeMainVariation;
    } else if (target.isIntro) {
      _pendingSection = target;
      _afterFillMainTarget = _activeMainVariation;
    } else if (target.isEnding) {
      _pendingSection = target;
      _afterFillMainTarget = null;
    }

    notifyListeners();
  }

  // --- Incoming MIDI (Left-Hand Chord Recognition + Sync Start/Stop + MIDI Clock Slave) ---

  void processIncomingMidi(Uint8List data) {
    if (data.isEmpty) return;

    // MIDI Clock Slave (0xF8 = 1/24 quarter note)
    if (data.first == 0xF8 && _midiClockMode == MidiClockMode.slave && _isPlaying) {
      final ticksPerClock = (_style.ppq / 24.0).round().clamp(1, 96);
      _advanceTicks(ticksPerClock);
      return;
    }
    if (data.length < 3) return;

    final status = data[0];
    final msgType = status & 0xF0;
    if (msgType != 0x80 && msgType != 0x90) return;

    final note = data[1] & 0x7F;
    final velocity = data[2] & 0x7F;
    if (!_chordRecognizer.isInLeftZone(note)) return;

    if (msgType == 0x90 && velocity > 0) {
      final prev = _chordRecognizer.currentChord;
      final detected = _chordRecognizer.noteOn(note, velocity);
      if (detected != null && detected != prev && _isPlaying) {
        _onChordChangedWhilePlaying();
      }
      if (!_isPlaying && _syncStart) {
        start();
        return;
      }
      notifyListeners();
    } else {
      final allReleased = _chordRecognizer.noteOff(note);
      if (allReleased && _isPlaying && _syncStop) {
        stop(rearmSyncStart: true);
        return;
      }
      if (allReleased && !chordHold && _isPlaying) {
        _releaseHarmonicAndBassNotes();
      }
      notifyListeners();
    }
  }

  // --- Internal Clock & Quantized Scheduler ---

  void _onClockTick(Timer _) {
    if (!_isPlaying) return;
    final nowUs = _stopwatch.elapsedMicroseconds;
    final deltaUs = nowUs - _lastElapsedUs;
    if (deltaUs <= 0) return;
    _lastElapsedUs = nowUs;

    _fractionalTicks += (deltaUs * _bpm * _style.ppq) / 60000000.0;
    final wholeTicks = _fractionalTicks.floor();
    if (wholeTicks <= 0) return;
    _fractionalTicks -= wholeTicks;

    _advanceTicks(wholeTicks);
  }

  @visibleForTesting
  void advanceTicksForTest(int deltaTicks) {
    if (!_isPlaying || deltaTicks <= 0) return;
    _advanceTicks(deltaTicks);
  }

  void _advanceTicks(int deltaTicks) {
    final prevBeat = currentBeat;
    final prevBar = currentBar;

    // MIDI Clock Master (kirim 0xF8 setiap ppq/24 tick)
    if (_midiClockMode == MidiClockMode.master) {
      final ticksPerClock = (_style.ppq ~/ 24).clamp(1, 96);
      _clockTickRemainder += deltaTicks;
      while (_clockTickRemainder >= ticksPerClock) {
        _clockTickRemainder -= ticksPerClock;
        midiRouter.sendRealtimeStatusByte(0xF8);
      }
    }

    var remaining = deltaTicks;
    while (remaining > 0 && _isPlaying) {
      final sec = _style.sections[_activeSection];
      final secLen = (sec != null && sec.lengthTicks > 0) ? sec.lengthTicks : ticksPerBar;
      final nextBarBoundary = ((_tickInSection ~/ ticksPerBar) + 1) * ticksPerBar;
      final nextStop = nextBarBoundary < secLen ? nextBarBoundary : secLen;
      final distToBoundary = nextStop - _tickInSection;

      if (remaining < distToBoundary) {
        _tickInSection += remaining;
        _dispatchEventsUpTo(_tickInSection);
        remaining = 0;
      } else {
        final targetTick = nextStop;
        if (targetTick > _tickInSection) {
          _dispatchEventsUpTo(targetTick - 1);
        }
        remaining -= distToBoundary;
        _tickInSection = targetTick;

        final reachedEndOfSection = _tickInSection >= secLen;

        if (_pendingSection != null) {
          final nextSec = _pendingSection!;
          _pendingSection = null;
          _switchNowToSection(nextSec);
          _dispatchEventsUpTo(0);
          continue;
        }

        if (reachedEndOfSection) {
          if (_activeSection.isEnding) {
            stop();
            return;
          } else if (_activeSection.isIntro || _activeSection.isFillOrBreak) {
            final nextMain = _afterFillMainTarget ?? _activeMainVariation;
            _afterFillMainTarget = null;
            _switchNowToSection(
              _style.hasSection(nextMain) ? nextMain : _activeMainVariation,
            );
            _dispatchEventsUpTo(0);
            continue;
          } else {
            _tickInSection = 0;
            _nextEventIndex = 0;
            _prepareSectionEvents(_activeSection);
            _dispatchEventsUpTo(0);
            continue;
          }
        }
      }
    }

    if (currentBeat != prevBeat || currentBar != prevBar) {
      _decayChannelActivity();
      if (_metronomeOn && !_clickOff) {
        final clickNote = currentBeat == 1 ? 76 : 77; // Hi/Low Wood Block
        midiRouter.sendNoteOn(Kross2CombiChannelMap.chDrums, clickNote, currentBeat == 1 ? 100 : 78);
      }
      notifyListeners();
    }
  }

  void _switchNowToSection(StyleSectionId next) {
    _releaseHarmonicAndBassNotes();
    _activeSection = next;
    if (next.isMain) {
      _activeMainVariation = next;
    }
    _tickInSection = 0;
    _nextEventIndex = 0;
    _prepareSectionEvents(next);
    notifyListeners();
  }

  void _prepareSectionEvents(StyleSectionId secId, {bool keepTickPosition = false}) {
    final sec = _style.sections[secId];
    if (sec == null) {
      _activeTrackEvents = const [];
      _nextEventIndex = 0;
      return;
    }

    final chord = _chordRecognizer.currentChord;
    final wantSeventh =
        _fillChord7Enabled && secId.isFillOrBreak && sec.hasDedicatedSeventhTrack;
    final wantMinor =
        !wantSeventh && (chord?.quality.isMinorFamily ?? false) && sec.hasDedicatedMinorTrack;

    if (wantSeventh) {
      _activeTrackEvents = sec.seventhEvents;
    } else if (wantMinor) {
      _activeTrackEvents = sec.minorEvents;
    } else {
      _activeTrackEvents = sec.events;
    }

    if (keepTickPosition) {
      var idx = 0;
      while (idx < _activeTrackEvents.length && _activeTrackEvents[idx].tick <= _tickInSection) {
        idx++;
      }
      _nextEventIndex = idx;
    } else {
      _nextEventIndex = 0;
    }
  }

  void _onChordChangedWhilePlaying() {
    _releaseHarmonicAndBassNotes();
    _prepareSectionEvents(_activeSection, keepTickPosition: true);
  }

  void _dispatchEventsUpTo(int upToTick) {
    final sec = _style.sections[_activeSection];
    if (sec == null) return;

    while (_nextEventIndex < _activeTrackEvents.length &&
        _activeTrackEvents[_nextEventIndex].tick <= upToTick) {
      final ev = _activeTrackEvents[_nextEventIndex++];
      _emitStyleEvent(sec, ev);
    }
  }

  void _emitStyleEvent(StyleSectionData sec, StyleMidiEvent ev) {
    final ch = ev.channel;
    if (!Kross2CombiChannelMap.isAccompanimentChannel(ch)) return;

    final isDrumOrPerc = Kross2CombiChannelMap.isNonTransposedChannel(ch);
    if (!_acmpOn && !isDrumOrPerc) return;
    if (!isDrumOrPerc && _chordRecognizer.currentChord == null && !chordHold) return;
    if (!_isChannelAudible(ch) && ev.isNoteOn) return;

    switch (ev.type) {
      case StyleEventType.controlChange:
        midiRouter.sendControlChange(ch, ev.data1, ev.data2);
        return;
      case StyleEventType.programChange:
        midiRouter.sendProgramChange(ch, ev.data1);
        return;
      case StyleEventType.pitchBend:
        midiRouter.sendPitchBend(ch, ev.data1, ev.data2);
        return;
      case StyleEventType.noteOn:
        if (ev.data2 <= 0) {
          _sendTrackedNoteOff(ch, ev.data1);
          return;
        }
        final cfg = sec.configForChannel(ch);
        final outNote = transposeNoteForChannel(
          rawNote: ev.data1,
          config: cfg,
          chord: effectivePlaybackChord,
          globalTranspose: _transpose,
          usingDedicatedSeventhSubTrack:
              _fillChord7Enabled && _activeSection.isFillOrBreak && sec.hasDedicatedSeventhTrack,
        );
        final prevSounding = _soundingNotes[ch]?[ev.data1];
        if (prevSounding != null) {
          midiRouter.sendNoteOff(ch, prevSounding);
          onMidiOutForTest?.call(ArrangerMidiOutEvent(
            channel: ch,
            note: prevSounding,
            velocity: 0,
            isNoteOn: false,
          ));
        }
        if (!isDrumOrPerc) {
          _soundingNotes[ch]?[ev.data1] = outNote;
        }
        midiRouter.sendNoteOn(ch, outNote, ev.data2);
        _pulseChannelActivity(ch, (ev.data2 / 127.0).clamp(0.25, 1.0));
        onMidiOutForTest?.call(ArrangerMidiOutEvent(
          channel: ch,
          note: outNote,
          velocity: ev.data2,
          isNoteOn: true,
        ));
        return;
      case StyleEventType.noteOff:
        _sendTrackedNoteOff(ch, ev.data1);
        return;
    }
  }

  void _sendTrackedNoteOff(int ch, int rawNote) {
    final isDrumOrPerc = Kross2CombiChannelMap.isNonTransposedChannel(ch);
    final outNote = isDrumOrPerc ? rawNote : (_soundingNotes[ch]?.remove(rawNote) ?? rawNote);
    midiRouter.sendNoteOff(ch, outNote);
    onMidiOutForTest?.call(ArrangerMidiOutEvent(
      channel: ch,
      note: outNote,
      velocity: 0,
      isNoteOn: false,
    ));
  }

  /// Mesin transposisi nada real-time + Global Transpose (`-12..+12`) + Fill Chord 7.
  static int transposeNoteForChannel({
    required int rawNote,
    required ChannelTranspositionConfig config,
    required RecognizedChord chord,
    int globalTranspose = 0,
    bool usingDedicatedSeventhSubTrack = false,
  }) {
    if (config.isNonTransposed) {
      return rawNote.clamp(0, 127);
    }

    final normalized = rawNote - config.sourceRoot;
    final pc = ((normalized % 12) + 12) % 12;

    if (config.isBass) {
      if (chord.isSlashChord) {
        var out = (((chord.bass + globalTranspose) % 12) + 12) % 12 + 24;
        while (out < 28) {
          out += 12;
        }
        return out.clamp(28, 60);
      }
      var voiced = normalized;
      if (pc != 0) {
        voiced += chord.quality.voicingOffsets12[pc];
      }
      final rootShift = (((chord.root + globalTranspose) % 12) + 12) % 12;
      var out = voiced + rootShift;
      if (rootShift > config.highKey) {
        out -= 12;
      }
      while (out < 28) {
        out += 12;
      }
      while (out > config.noteHighLimit && out - 12 >= 28) {
        out -= 12;
      }
      return out.clamp(0, 127);
    }

    var voiced = normalized + chord.quality.voicingOffsets12[pc];
    if (!usingDedicatedSeventhSubTrack &&
        chord.quality.isSeventhFamily &&
        pc == 0 &&
        rawNote >= 66) {
      voiced += (chord.quality == ChordQuality.major7) ? -1 : -2;
    }

    final rootShift = (((chord.root + globalTranspose) % 12) + 12) % 12;
    int out;
    switch (config.ntr) {
      case NoteTranspositionRule.bypass:
        return rawNote.clamp(0, 127);
      case NoteTranspositionRule.rootFixed:
      case NoteTranspositionRule.guitar:
        final signedShift = rootShift > 6 ? rootShift - 12 : rootShift;
        out = voiced + signedShift;
        break;
      case NoteTranspositionRule.rootTrans:
        out = voiced + rootShift;
        if (rootShift > config.highKey) {
          out -= 12;
        }
        break;
    }

    while (out < config.noteLowLimit && out + 12 <= 127) {
      out += 12;
    }
    while (out > config.noteHighLimit && out - 12 >= 0) {
      out -= 12;
    }
    return out.clamp(0, 127);
  }

  void _sendStyleSetupEvents() {
    for (final ev in _style.setupEvents) {
      if (!Kross2CombiChannelMap.isAccompanimentChannel(ev.channel)) continue;
      if (ev.type == StyleEventType.controlChange) {
        midiRouter.sendControlChange(ev.channel, ev.data1, ev.data2);
      } else if (ev.type == StyleEventType.programChange) {
        midiRouter.sendProgramChange(ev.channel, ev.data1);
      }
    }
    // Sinkronkan volume mixer jalur style
    for (final strip in _mixerStrips) {
      for (final ch in strip.channels) {
        if (Kross2CombiChannelMap.isAccompanimentChannel(ch)) {
          midiRouter.sendControlChange(ch, 7, strip.volume);
        }
      }
    }
  }

  void _releaseChannelNotes(int ch) {
    final active = _soundingNotes[ch];
    if (active != null && active.isNotEmpty) {
      for (final sounding in active.values.toList()) {
        midiRouter.sendNoteOff(ch, sounding);
        onMidiOutForTest?.call(ArrangerMidiOutEvent(
          channel: ch,
          note: sounding,
          velocity: 0,
          isNoteOn: false,
        ));
      }
      active.clear();
    }
  }

  void _releaseHarmonicAndBassNotes() {
    for (final ch in [Kross2CombiChannelMap.chBass, ...Kross2CombiChannelMap.harmonicChannels]) {
      _releaseChannelNotes(ch);
    }
  }

  void _releaseAllAccompanimentNotes() {
    for (final ch in Kross2CombiChannelMap.accompanimentChannels) {
      _releaseChannelNotes(ch);
      midiRouter.sendChannelAllNotesOff(ch);
    }
  }

  StyleSectionId? _firstAvailable(List<StyleSectionId> candidates) {
    for (final id in candidates) {
      if (_style.hasSection(id)) return id;
    }
    return null;
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _stopwatch.stop();
    _midiRxSub?.cancel();
    _releaseVirtualUpperNotes();
    audioRouter.dispose();
    midiRouter.dispose();
    super.dispose();
  }
}

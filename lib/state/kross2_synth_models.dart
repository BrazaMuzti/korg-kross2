/// Model data terstruktur untuk Filter 1/2, Amp 1/2, LFO (5 unit),
/// Mode Combi (16 Timbre), dan Mode Seq (16 Track + Transport).

class KeyboardTrackConfig {
  /// Break Keys (C-1 = 0 .. C4 = 60, atau full 0..127 dengan validasi Low <= Center <= High)
  int lowKey;
  int centerKey;
  int highKey;

  /// Intensitas/Ramp: -100 = '-inf', -99..+99, +100 = '+inf'
  int bottomLow;
  int lowCenter;
  int centerHigh;
  int highTop;
  int intensityToA;
  int intensityToB;

  KeyboardTrackConfig({
    this.lowKey = 24, // C1
    this.centerKey = 48, // C3
    this.highKey = 60, // C4
    this.bottomLow = 0,
    this.lowCenter = 0,
    this.centerHigh = 24,
    this.highTop = 0,
    this.intensityToA = 0,
    this.intensityToB = 0,
  });

  void setLowKey(int v) => lowKey = v.clamp(0, centerKey);
  void setCenterKey(int v) => centerKey = v.clamp(lowKey, highKey);
  void setHighKey(int v) => highKey = v.clamp(centerKey, 127);

  static String formatRamp(int v) {
    if (v <= -100) return '-inf';
    if (v >= 100) return '+inf';
    return v > 0 ? '+$v' : '$v';
  }
}

class FilterLfoModConfig {
  final String label;
  int intToA; // -99..+99
  int jsYIntToA;
  int intToB;
  int jsYIntToB;
  String amsSource;
  int amsIntToA;
  int amsIntToB;

  FilterLfoModConfig({
    required this.label,
    this.intToA = 0,
    this.jsYIntToA = 0,
    this.intToB = 0,
    this.jsYIntToB = 0,
    this.amsSource = 'Off',
    this.amsIntToA = 0,
    this.amsIntToB = 0,
  });
}

class AmpTimeModAms {
  final String label;
  String source;
  int start; // -99..+99
  int decay;
  int slope;
  int release;

  AmpTimeModAms({
    required this.label,
    this.source = 'Off',
    this.start = 0,
    this.decay = 0,
    this.slope = 0,
    this.release = 0,
  });
}

class CombiArpUnitConfig {
  final String id; // 'A' atau 'B'
  bool run;
  int patternNumber; // -5..-1 preset (UP..Random), 0..1279 InitArpPattern/User
  String patternName;
  String resolution; // '1/48' .. '1/4'
  int octave; // 1..4
  bool sort;
  bool latch;
  bool keySync;
  bool keyboard;

  // ARP Scan Zone A & B (Key 0..127 = C-1..G9, Velocity 1..127)
  int scanBottomKey;
  int scanTopKey;
  int scanBottomVelocity;
  int scanTopVelocity;

  CombiArpUnitConfig({
    required this.id,
    this.run = false,
    this.patternNumber = -5,
    this.patternName = 'Preset: UP',
    this.resolution = '1/16',
    this.octave = 1,
    this.sort = true,
    this.latch = false,
    this.keySync = true,
    this.keyboard = true,
    this.scanBottomKey = 0,
    this.scanTopKey = 127,
    this.scanBottomVelocity = 1,
    this.scanTopVelocity = 127,
  });
}

class CombiTimbreConfig {
  static const List<String> ifxBusSelectOptions = [
    'DKit',
    'L/R',
    'IFX1',
    'IFX2',
    'IFX3',
    'IFX4',
    'IFX5',
    'Off',
  ];

  static const List<String> ifxCtrlBusOptions = ['Off', 'FC1', 'FC2'];

  static const List<String> dkitIfxPatchOptions = ['L/R', 'IFX1', 'IFX2', 'IFX3', 'IFX4', 'IFX5', 'Off'];

  final int timbreNumber; // 1..16
  String status; // 'INT', 'OFF', 'EXT'
  int midiChannel; // 1..16
  String bankCode;
  String programName;
  String category;
  String subCategory;
  int bankMsb; // 0..127
  int bankLsb; // 0..127
  int programChange; // 0..127
  int volume; // 0..127
  int pan; // 0..127
  bool muted;
  bool solo;
  int keyBottom; // 0..127
  int keyTop; // 0..127
  int keyBottomSlope; // 0..127
  int keyTopSlope; // 0..127
  int velBottom; // 1..127
  int velTop; // 1..127
  int velBottomSlope; // 0..127
  int velTopSlope; // 0..127

  // A. Play -> Mixer channel actions & Arp Run 1-16
  bool padSamplerOn;
  bool stepSeqOn;
  bool arpRunA;
  bool arpRunB;

  // B1. Tone Adjust & EG Adjust (-64..+64)
  int toneCutoff;
  int toneResonance;
  int toneEgIntensity;
  int toneVel;
  int egAttack;
  int egDecay;
  int egSustain;
  int egRelease;

  // B2. OSC
  String forceOscMode; // 'Program', 'Poly', 'Mono', 'Mono Legato'
  String oscSelect; // 'Both', 'OSC1', 'OSC2'
  int portamento; // -1 = 'PRG', 0..127 = '000'..'127'

  // B3. Pitch / Other
  int transpose; // -60..+60
  int detune; // -1200..+1200
  int bendRange; // -25 = 'PRG', -24..+24

  // B4. Delay
  int delayTimeMs; // raw step 0..97 (0000..0050 +2, 0060..0200 +10, 0250..1000 +50, 1100..5000 +100, 97=Key Off)
  bool delayTempoSync;
  String delayBaseNote; // '1/32'..'1/1'
  int delayNoteTimes; // 1..32

  // B5. MIDI Filter (13 On/Off toggles)
  bool filterProgramChange;
  bool filterAfterTouch;
  bool filterDamper;
  bool filterPortamentoSw;
  bool filterPitchBend;
  bool filterJsAms;
  bool filterModWheel;
  bool filterRibbon;
  bool filterSw1;
  bool filterSw2;
  bool filterFootPedal;
  bool filterFootSwitch;
  bool filterOtherCc;

  // F. IFX Timbre Routing & DKit IFX Patch (IFX1..IFX5)
  String ifxBusSelect; // 'DKit', 'L/R', 'IFX1'..'IFX5', 'Off'
  String ifxCtrlBus; // 'Off', 'FC1', 'FC2'
  int ifxSend1; // 0..127
  int ifxSend2; // 0..127
  final List<String> dkitIfxPatch; // 5 entries for DKit IFX1..IFX5 -> 'IFX1'..'IFX5'

  CombiTimbreConfig({
    required this.timbreNumber,
    this.status = 'INT',
    required this.midiChannel,
    this.bankCode = 'A000',
    required this.programName,
    this.category = 'PIANO',
    this.subCategory = '',
    this.bankMsb = 0,
    this.bankLsb = 0,
    this.programChange = 0,
    this.volume = 100,
    this.pan = 64,
    this.muted = false,
    this.solo = false,
    this.keyBottom = 0,
    this.keyTop = 127,
    this.keyBottomSlope = 0,
    this.keyTopSlope = 0,
    this.velBottom = 1,
    this.velTop = 127,
    this.velBottomSlope = 0,
    this.velTopSlope = 0,
    this.padSamplerOn = false,
    this.stepSeqOn = false,
    this.arpRunA = false,
    this.arpRunB = false,
    this.toneCutoff = 0,
    this.toneResonance = 0,
    this.toneEgIntensity = 0,
    this.toneVel = 0,
    this.egAttack = 0,
    this.egDecay = 0,
    this.egSustain = 0,
    this.egRelease = 0,
    this.forceOscMode = 'Program',
    this.oscSelect = 'Both',
    this.portamento = -1,
    this.transpose = 0,
    this.detune = 0,
    this.bendRange = -25,
    this.delayTimeMs = 0,
    this.delayTempoSync = false,
    this.delayBaseNote = '1/4',
    this.delayNoteTimes = 1,
    this.filterProgramChange = true,
    this.filterAfterTouch = true,
    this.filterDamper = true,
    this.filterPortamentoSw = true,
    this.filterPitchBend = true,
    this.filterJsAms = true,
    this.filterModWheel = true,
    this.filterRibbon = true,
    this.filterSw1 = true,
    this.filterSw2 = true,
    this.filterFootPedal = true,
    this.filterFootSwitch = true,
    this.filterOtherCc = true,
    this.ifxBusSelect = 'L/R',
    this.ifxCtrlBus = 'Off',
    this.ifxSend1 = 0,
    this.ifxSend2 = 0,
    List<String>? dkitIfxPatch,
  }) : dkitIfxPatch = dkitIfxPatch ?? ['IFX1', 'IFX2', 'IFX3', 'IFX4', 'IFX5'];

  String get portamentoLabel =>
      portamento < 0 ? 'PRG' : portamento.clamp(0, 127).toString().padLeft(3, '0');

  String get bendRangeLabel {
    final clamped = bendRange.clamp(-25, 24);
    if (clamped <= -25) return 'PRG';
    if (clamped > 0) return '+$clamped';
    return '$clamped';
  }

  /// Konversi langkah mentah Delay Time (`0..97`) Korg KROSS 2 ke teks tampilan:
  /// - `0000–0025` -> `0000–0050` (+2 ms/langkah)
  /// - `0026–0040` -> `0060–0200` (+10 ms/langkah)
  /// - `0041–0056` -> `0250–1000` (+50 ms/langkah)
  /// - `0057–0096` -> `1100–5000` (+100 ms/langkah)
  /// - `0097`      -> `Key Off`
  static String formatDelayTimeStep(int step) {
    final s = step.clamp(0, 97);
    if (s >= 97) return 'Key Off';
    final int ms;
    if (s <= 25) {
      ms = s * 2;
    } else if (s <= 40) {
      ms = 50 + (s - 25) * 10;
    } else if (s <= 56) {
      ms = 200 + (s - 40) * 50;
    } else {
      ms = 1000 + (s - 56) * 100;
    }
    return ms.toString().padLeft(4, '0');
  }

  String get delayTimeLabel => formatDelayTimeStep(delayTimeMs);
}

class CombiDrumTrackConfig {
  static const List<String> midiOutChannelOptions = [
    '1G',
    '2',
    '3',
    '4',
    '5',
    '6',
    '7',
    '8',
    '9',
    '10',
    '11',
    '12',
    '13',
    '14',
    '15',
    '16',
    'Global Channel',
  ];

  static const List<String> triggerModeOptions = [
    'Start Immediately',
    'Wait KBD Trigger',
  ];

  bool enabled;
  int patternNo; // 0..772
  String patternName;
  int shift; // -24..+24
  String midiOutCh; // '1G', '2'..'16', 'Global Channel' (default '10')
  String triggerMode; // 'Start Immediately' | 'Wait KBD Trigger'
  bool sync;
  bool latch;
  int keyboardBottom; // 0..127
  int keyboardTop; // 0..127
  int velocityBottom; // 1..127
  int velocityTop; // 1..127

  CombiDrumTrackConfig({
    this.enabled = false,
    this.patternNo = 1,
    this.patternName = '001 Pop & Ballad 1 [All]',
    this.shift = 0,
    this.midiOutCh = '10',
    this.triggerMode = 'Start Immediately',
    this.sync = true,
    this.latch = false,
    this.keyboardBottom = 0,
    this.keyboardTop = 127,
    this.velocityBottom = 1,
    this.velocityTop = 127,
  });
}

class SeqTrackConfig {
  final int trackNumber; // 1..16
  String status; // 'PLAY', 'REC', 'MUTE', 'SOLO'
  int midiChannel; // 1..16
  String programName;
  int volume; // 0..127
  int pan; // 0..127

  SeqTrackConfig({
    required this.trackNumber,
    this.status = 'PLAY',
    required this.midiChannel,
    required this.programName,
    this.volume = 100,
    this.pan = 64,
  });
}

export 'kross2_effect_schemas.dart';

/// Entri tunggal katalog efek IFX / MFX Korg KROSS 2 (`000`, `S01`–`S120`, `D00`–`D13`).
class Kross2EffectEntry {
  final int id; // 0..134
  final String code; // '000', 'S01'..'S120', 'D00'..'D13'
  final String name;
  final String category;
  final bool isDoubleSize;
  final bool verified;

  const Kross2EffectEntry({
    required this.id,
    required this.code,
    required this.name,
    required this.category,
    this.isDoubleSize = false,
    this.verified = false,
  });

  String get displayLabel => '$code: $name';
}

/// Katalog lengkap 135 tipe efek Korg KROSS 2 (`000`, `S01`–`S120`, `D00`–`D13`),
/// daftar parameter SW1/SW2, AMS/Dmod sources, LFO waveforms, dan preset Arpeggio.
class Kross2Catalog {
  Kross2Catalog._();

  /// 11 Kategori resmi filter efek IFX/MFX Korg KROSS 2.
  static const List<String> effectCategories = [
    'ALL',
    'Dynamics',
    'EQ/Filter',
    'Overdrive/Amp Sim',
    'Phaser/AutoPan/Tremolo',
    'Chorus/Flanger',
    'Pitch/Modulation',
    'Mono-Mono Delay',
    'Stereo/BPM Delay',
    'Reverb',
    'Double Size',
  ];

  /// Daftar resmi 38 Dynamic Modulation (Dmod) Sources Korg KROSS 2 (indeks SysEx 0..37),
  /// identik 100% dengan `DMOD_SOURCES` di `tools/kross2_menu_mapper.py`.
  static const List<String> dmodSources = [
    'Off', // 00
    'Gate1', // 01
    'Gate1 + Damper', // 02
    'Gate2', // 03
    'Gate2 + Damper', // 04
    'Note Number', // 05
    'Velocity', // 06
    'Exp.Velocity', // 07
    'After Touch', // 08
    'JS X (Pitch Bend)', // 09
    'JS +Y: CC#01', // 10
    'JS -Y: CC#02', // 11
    'Pedal: CC#04', // 12
    'FX1: CC#12', // 13
    'FX2: CC#13', // 14
    'Ribbon: CC#16', // 15
    'Value Slider: CC#18', // 16
    'KnobM1: CC#17', // 17
    'KnobM2: CC#19', // 18
    'KnobM3: CC#20', // 19
    'KnobM4: CC#21', // 20
    'KnobM1[+]', // 21
    'KnobM2[+]', // 22
    'KnobM3[+]', // 23
    'KnobM4[+]', // 24
    'Damper: CC#64', // 25
    'Porta.SW: CC#65', // 26
    'Sostenuto: CC#66', // 27
    'Soft: CC#67', // 28
    'SW1: CC#80', // 29
    'SW2: CC#81', // 30
    'Foot SW: CC#82', // 31
    'MIDI CC#83', // 32
    'MIDI CC#85', // 33
    'MIDI CC#86', // 34
    'MIDI CC#87', // 35
    'MIDI CC#88', // 36
    'Tempo', // 37
  ];

  /// Daftar resmi 6 opsi SW1 Assign Korg KROSS 2 (indeks 0..5).
  static const List<String> sw1Assignments = [
    'Off',
    'SW1 Mod. :#80',
    'Porta. SW :#65',
    'Octave Down',
    'Octave Up',
    'Pitch Bend Lock',
  ];

  /// Daftar resmi 6 opsi SW2 Assign Korg KROSS 2 (indeks 0..5).
  static const List<String> sw2Assignments = [
    'Off',
    'SW2 Mod. :#81',
    'Porta. SW :#65',
    'Octave Down',
    'Octave Up',
    'Pitch Bend Lock',
  ];

  /// Alias kompatibilitas ke daftar SW1.
  static const List<String> swAssignments = sw1Assignments;

  static const List<String> amsSources = [
    'Off',
    'AMS Mixer1',
    'AMS Mixer2',
    'Pitch EG',
    'Filter EG',
    'AMP EG',
    'LFO1',
    'LFO2',
    'Common LFO',
    'Filter Kbd Trk',
    'AMP Key Track',
    'Common KTrk1',
    'Common KTrk2',
    'Note Number',
    'Velocity',
    'Exp. Velocity',
    'Poly After',
    'After touch',
    'Pitch bend',
    'Mod Wheel:CC#01',
    'JS-Y:CC#02',
    'JS+Y &AT/2',
    'JS-Y &AT/2',
    'Pedal:CC#04',
    'Ribbon:CC#16',
    'Knob Mod1:CC#17',
    'ValueSldr:CC#18',
    'Knob Mod2:CC#19',
    'Knob Mod3:CC#20',
    'Knob Mod4:CC#21',
    'Knob Mod1[+]',
    'Knob Mod2[+]',
    'Knob Mod3[+]',
    'Knob Mod4[+]',
    'Damper:CC#64',
    'Porta.SW:CC#65',
    'Sostenuto:CC#66',
    'Soft:CC#67',
    'SW 1:CC#80',
    'SW 2:CC#81',
    'Foot SW:CC#82',
    'MIDI: CC#83',
    'MIDI: CC#85',
    'MIDI: CC#86',
    'MIDI: CC#87',
    'MIDI: CC#88',
    'Tempo',
  ];

  static const List<String> lfoWaveforms = [
    'Triangle',
    'Saw',
    'Square',
    'Sine',
    'Guitar',
    'Exp. Triangle',
    'Exp. Saw Up',
    'Exp. Saw Down',
    'Step Triangle 4',
    'Step Triangle 6',
    'Step Saw 4',
    'Step Saw 6',
    'Random 1 (S/H)',
    'Random 2 (S/H)',
    'Random 3 (S/H)',
    'Random 4 (Continuous)',
    'Random 5 (Continuous)',
    'Random 6 (Continuous)',
  ];

  static const List<String> lfoBaseNotes = [
    '1/1', '1/2', '1/3', '1/4', '1/6', '1/8', '1/12', '1/16', '1/24', '1/32',
  ];

  static const List<String> amsMixerTypes = [
    'A+B',
    'Amt A+B',
    'Offset',
    'Smoothing',
    'Shape',
    'Quantize',
    'Gate Control',
  ];

  static const List<String> filterTypes = [
    'Low Pass (LPF)',
    'High Pass (HPF)',
    'Band Pass (BPF)',
    'Band Reject (BEF)',
  ];

  static const List<String> filterRoutings = [
    'Single',
    'Serial',
    'Parallel',
    '24 dB (4-Pole)',
  ];

  static const List<String> scaleTypes = [
    'Equal Temperament',
    'Pure Major',
    'Pure Minor',
    'Arabic',
    'Pythagorean',
    'Werkmeister',
    'Kirnberger',
    'Slendro',
    'Pelog',
    'Stretch',
    'User Octave Scale 00',
    'User Octave Scale 01',
    'User Octave Scale 02',
    'User Octave Scale 03',
    'User Octave Scale 04',
    'User Octave Scale 05',
    'User Octave Scale 06',
    'User Octave Scale 07',
    'User Octave Scale 08',
    'User Octave Scale 09',
    'User Octave Scale 10',
    'User Octave Scale 11',
    'User Octave Scale 12',
    'User Octave Scale 13',
    'User Octave Scale 14',
    'User Octave Scale 15',
    'User All Notes Scale 00',
    'User All Notes Scale 01',
    'User All Notes Scale 02',
    'User All Notes Scale 03',
    'User All Notes Scale 04',
    'User All Notes Scale 05',
    'User All Notes Scale 06',
  ];

  /// Daftar Scale lengkap untuk Menu Combi -> B. Timbre Parameter -> Tone Adjust
  /// (termasuk Equal Temperament .. User Octave Scale 00–15 .. User All Notes Scale 00–15).
  static const List<String> combiScaleTypes = [
    'Equal Temperament',
    'Pure Major',
    'Pure Minor',
    'Arabic',
    'Pythagoras',
    'Werkmeister',
    'Kirnberger',
    'Slendro',
    'Pelog',
    'Stretch',
    'User Octave Scale 00',
    'User Octave Scale 01',
    'User Octave Scale 02',
    'User Octave Scale 03',
    'User Octave Scale 04',
    'User Octave Scale 05',
    'User Octave Scale 06',
    'User Octave Scale 07',
    'User Octave Scale 08',
    'User Octave Scale 09',
    'User Octave Scale 10',
    'User Octave Scale 11',
    'User Octave Scale 12',
    'User Octave Scale 13',
    'User Octave Scale 14',
    'User Octave Scale 15',
    'User All Notes Scale 00',
    'User All Notes Scale 01',
    'User All Notes Scale 02',
    'User All Notes Scale 03',
    'User All Notes Scale 04',
    'User All Notes Scale 05',
    'User All Notes Scale 06',
    'User All Notes Scale 07',
    'User All Notes Scale 08',
    'User All Notes Scale 09',
    'User All Notes Scale 10',
    'User All Notes Scale 11',
    'User All Notes Scale 12',
    'User All Notes Scale 13',
    'User All Notes Scale 14',
    'User All Notes Scale 15',
  ];

  /// Opsi Resolution Arpeggiator A & B pada Menu Combi (`1/48` – `1/4`, urutan resmi Korg KROSS 2).
  static const List<String> combiArpResolutions = [
    '1/48',
    '1/32',
    '1/24',
    '1/16',
    '1/12',
    '1/8',
    '1/6',
    '1/4',
  ];

  static const List<String> combiForceOscModes = [
    'Program',
    'Poly',
    'Mono',
    'Mono Legato',
  ];

  static const List<String> combiOscSelectOptions = [
    'Both',
    'OSC1',
    'OSC2',
  ];

  static const List<String> combiDelayBaseNotes = [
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
  ];

  static const List<String> arpResolutions = [
    '1/32',
    '1/16T',
    '1/16',
    '1/8T',
    '1/8',
    '1/4T',
    '1/4',
    '1/2',
    '1/1',
  ];

  static const List<String> realtimeControlTargets = [
    'Cutoff / Resonance',
    'EG Int / Release',
    'MFX1 / MFX2 Send',
    'ARP Gate / Velocity',
    'Tempo / Swing',
    'Tone Adjust 1 / 2',
  ];

  static const List<String> assignableMidiTargets = [
    'CC#01 Mod Wheel (+)',
    'CC#02 Mod Wheel (-)',
    'CC#07 Channel Volume',
    'CC#10 Pan',
    'CC#11 Expression',
    'CC#71 Filter Resonance',
    'CC#72 Amp EG Release',
    'CC#73 Amp EG Attack',
    'CC#74 Filter Cutoff',
    'CC#75 Decay',
    'CC#91 MFX2 Send (Reverb)',
    'CC#93 MFX1 Send (Delay/Cho)',
    'SysEx Pitch EG Int',
    'SysEx Common LFO Freq',
  ];

  static int ccNumberFromTarget(String target) {
    final m = RegExp(r'CC#(\d+)').firstMatch(target);
    if (m != null) return int.parse(m.group(1)!);
    return -1; // SysEx target
  }

  /// Preset pola Arpeggio beserta data pola mini (16 step x 0..11 tinggi nada) untuk thumbnail dropdown.
  static const List<({String name, List<int> steps})> arpPresets = [
    (name: 'P000: UP', steps: [0, 2, 4, 7, 9, 11, 0, 2, 4, 7, 9, 11, 0, 4, 7, 11]),
    (name: 'P001: DOWN', steps: [11, 9, 7, 4, 2, 0, 11, 9, 7, 4, 2, 0, 11, 7, 4, 0]),
    (name: 'P002: ALT1', steps: [0, 3, 7, 11, 7, 3, 0, 3, 7, 11, 7, 3, 0, 7, 11, 7]),
    (name: 'P003: ALT2', steps: [0, 4, 7, 11, 11, 7, 4, 0, 0, 4, 7, 11, 11, 7, 4, 0]),
    (name: 'P004: RANDOM', steps: [4, 11, 1, 8, 3, 10, 0, 6, 9, 2, 7, 5, 11, 3, 8, 1]),
    (name: 'U0000: Worship Piano Pulse', steps: [0, 7, 4, 7, 0, 7, 5, 7, 0, 7, 4, 7, 2, 7, 4, 7]),
    (name: 'U0001: Ambient Shimmer 16th', steps: [0, 4, 7, 11, 4, 7, 11, 9, 0, 4, 7, 11, 7, 9, 11, 7]),
    (name: 'U0002: Pop Synth Octaves', steps: [0, 11, 0, 11, 2, 11, 0, 11, 4, 11, 2, 11, 0, 11, 7, 11]),
    (name: 'U0003: Acoustic Guitar Strum', steps: [0, 3, 7, 10, 7, 3, 0, 5, 7, 10, 7, 5, 0, 3, 7, 10]),
    (name: 'U0004: EDM Trance Gate', steps: [0, 0, 7, 0, 4, 7, 0, 11, 0, 0, 7, 0, 5, 7, 9, 11]),
  ];

  /// Katalog resmi 135 Efek Korg KROSS 2 (`000`, `S01`–`S120`, `D00`–`D13`),
  /// identik 100% (id, code, name, category, isDoubleSize, verified) dengan `IFX_MFX_EFFECTS` di `tools/kross2_menu_mapper.py`.
  static const List<Kross2EffectEntry> ifxMfxEffects = [
    Kross2EffectEntry(id: 0, code: '000', name: 'No Effect', category: 'ALL', verified: true),
    Kross2EffectEntry(id: 1, code: 'S01', name: 'Stereo Compressor', category: 'Dynamics', verified: true),
    Kross2EffectEntry(id: 2, code: 'S02', name: 'Red Comp', category: 'Dynamics', verified: true),
    Kross2EffectEntry(id: 3, code: 'S03', name: 'Stereo Limiter', category: 'Dynamics', verified: true),
    Kross2EffectEntry(id: 4, code: 'S04', name: 'Multiband Limiter', category: 'Dynamics', verified: true),
    Kross2EffectEntry(id: 5, code: 'S05', name: 'Stereo Mastering Limiter', category: 'Dynamics', verified: true),
    Kross2EffectEntry(id: 6, code: 'S06', name: 'Stereo Gate', category: 'Dynamics', verified: true),
    Kross2EffectEntry(id: 7, code: 'S07', name: 'Stereo Parametric 4EQ', category: 'EQ/Filter', verified: true),
    Kross2EffectEntry(id: 8, code: 'S08', name: 'Stereo Graphic 7EQ', category: 'EQ/Filter', verified: true),
    Kross2EffectEntry(id: 9, code: 'S09', name: 'Stereo Exciter', category: 'EQ/Filter', verified: true),
    Kross2EffectEntry(id: 10, code: 'S10', name: 'Stereo Isolator', category: 'EQ/Filter', verified: true),
    Kross2EffectEntry(id: 11, code: 'S11', name: 'Stereo Wah/Auto Wah', category: 'EQ/Filter'),
    Kross2EffectEntry(id: 12, code: 'S12', name: 'Stereo Vintage Wah', category: 'EQ/Filter'),
    Kross2EffectEntry(id: 13, code: 'S13', name: 'VOX Wah', category: 'EQ/Filter'),
    Kross2EffectEntry(id: 14, code: 'S14', name: 'Stereo Random Filter', category: 'EQ/Filter'),
    Kross2EffectEntry(id: 15, code: 'S15', name: 'Stereo Multi Mode Filter', category: 'EQ/Filter'),
    Kross2EffectEntry(id: 16, code: 'S16', name: 'Stereo Sub Oscillator', category: 'EQ/Filter'),
    Kross2EffectEntry(id: 17, code: 'S17', name: 'Talking Modulator', category: 'EQ/Filter'),
    Kross2EffectEntry(id: 18, code: 'S18', name: 'Stereo Decimator', category: 'EQ/Filter'),
    Kross2EffectEntry(id: 19, code: 'S19', name: 'Stereo Analog Record', category: 'EQ/Filter'),
    Kross2EffectEntry(id: 20, code: 'S20', name: 'OD/Hi Gain Wah', category: 'Overdrive/Amp Sim'),
    Kross2EffectEntry(id: 21, code: 'S21', name: 'Stereo Guitar Cabinet', category: 'Overdrive/Amp Sim'),
    Kross2EffectEntry(id: 22, code: 'S22', name: 'Stereo Bass Cabinet', category: 'Overdrive/Amp Sim'),
    Kross2EffectEntry(id: 23, code: 'S23', name: 'Bass Amp Model', category: 'Overdrive/Amp Sim'),
    Kross2EffectEntry(id: 24, code: 'S24', name: 'Bass Amp Model+Cab', category: 'Overdrive/Amp Sim'),
    Kross2EffectEntry(id: 25, code: 'S25', name: 'Treble Booster', category: 'Overdrive/Amp Sim'),
    Kross2EffectEntry(id: 26, code: 'S26', name: 'Tube PreAmp Modeling', category: 'Overdrive/Amp Sim'),
    Kross2EffectEntry(id: 27, code: 'S27', name: 'St. Tube PreAmp', category: 'Overdrive/Amp Sim'),
    Kross2EffectEntry(id: 28, code: 'S28', name: 'Mic Modeling+PreAmp', category: 'Overdrive/Amp Sim'),
    Kross2EffectEntry(id: 29, code: 'S29', name: 'Stereo Phaser', category: 'Phaser/AutoPan/Tremolo'),
    Kross2EffectEntry(id: 30, code: 'S30', name: 'Small PHASE', category: 'Phaser/AutoPan/Tremolo'),
    Kross2EffectEntry(id: 31, code: 'S31', name: 'Orange PHASE', category: 'Phaser/AutoPan/Tremolo'),
    Kross2EffectEntry(id: 32, code: 'S32', name: 'Black PHASE', category: 'Phaser/AutoPan/Tremolo'),
    Kross2EffectEntry(id: 33, code: 'S33', name: 'U-VIBE', category: 'Phaser/AutoPan/Tremolo'),
    Kross2EffectEntry(id: 34, code: 'S34', name: 'Stereo Random Phaser', category: 'Phaser/AutoPan/Tremolo'),
    Kross2EffectEntry(id: 35, code: 'S35', name: 'Stereo Envelope Phaser', category: 'Phaser/AutoPan/Tremolo'),
    Kross2EffectEntry(id: 36, code: 'S36', name: '2Voice Resonator', category: 'Phaser/AutoPan/Tremolo'),
    Kross2EffectEntry(id: 37, code: 'S37', name: 'Stereo Tremolo', category: 'Phaser/AutoPan/Tremolo'),
    Kross2EffectEntry(id: 38, code: 'S38', name: 'TEXTREM', category: 'Phaser/AutoPan/Tremolo'),
    Kross2EffectEntry(id: 39, code: 'S39', name: 'Stereo Envelope Tremolo', category: 'Phaser/AutoPan/Tremolo'),
    Kross2EffectEntry(id: 40, code: 'S40', name: 'Stereo Auto Pan', category: 'Phaser/AutoPan/Tremolo'),
    Kross2EffectEntry(id: 41, code: 'S41', name: 'Stereo Phaser+Tremolo', category: 'Phaser/AutoPan/Tremolo'),
    Kross2EffectEntry(id: 42, code: 'S42', name: 'Stereo Ring Modulator', category: 'Phaser/AutoPan/Tremolo'),
    Kross2EffectEntry(id: 43, code: 'S43', name: 'P4EQ - Exciter', category: 'EQ/Filter'),
    Kross2EffectEntry(id: 44, code: 'S44', name: 'P4EQ - Wah', category: 'EQ/Filter'),
    Kross2EffectEntry(id: 45, code: 'S45', name: 'P4EQ - Phaser', category: 'EQ/Filter'),
    Kross2EffectEntry(id: 46, code: 'S46', name: 'Comp - Wah', category: 'Dynamics'),
    Kross2EffectEntry(id: 47, code: 'S47', name: 'Comp - Amp Sim', category: 'Dynamics'),
    Kross2EffectEntry(id: 48, code: 'S48', name: 'Comp - OD/Hi Gain', category: 'Dynamics'),
    Kross2EffectEntry(id: 49, code: 'S49', name: 'Comp - P4EQ', category: 'Dynamics'),
    Kross2EffectEntry(id: 50, code: 'S50', name: 'Comp - Phaser', category: 'Dynamics'),
    Kross2EffectEntry(id: 51, code: 'S51', name: 'Limiter - P4EQ', category: 'Dynamics'),
    Kross2EffectEntry(id: 52, code: 'S52', name: 'Limiter - Phaser', category: 'Dynamics'),
    Kross2EffectEntry(id: 53, code: 'S53', name: 'Exciter - Comp', category: 'Dynamics'),
    Kross2EffectEntry(id: 54, code: 'S54', name: 'Exciter - Limiter', category: 'Dynamics'),
    Kross2EffectEntry(id: 55, code: 'S55', name: 'Exciter - Phaser', category: 'EQ/Filter'),
    Kross2EffectEntry(id: 56, code: 'S56', name: 'OD/Hi Gain - Amp Sim', category: 'Overdrive/Amp Sim'),
    Kross2EffectEntry(id: 57, code: 'S57', name: 'OD/Hi Gain - Phaser', category: 'Overdrive/Amp Sim'),
    Kross2EffectEntry(id: 58, code: 'S58', name: 'Wah - Amp Sim', category: 'Overdrive/Amp Sim'),
    Kross2EffectEntry(id: 59, code: 'S59', name: 'Decimator - Amp Sim', category: 'Overdrive/Amp Sim'),
    Kross2EffectEntry(id: 60, code: 'S60', name: 'Decimator - Comp', category: 'Dynamics'),
    Kross2EffectEntry(id: 61, code: 'S61', name: 'Amp Sim - Tremolo', category: 'Overdrive/Amp Sim'),
    Kross2EffectEntry(id: 62, code: 'S62', name: 'Organ Vibrato/Chorus', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 63, code: 'S63', name: 'Rotary Speaker', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 64, code: 'S64', name: 'Stereo Chorus', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 65, code: 'S65', name: 'Vintage Chorus', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 66, code: 'S66', name: 'Black Chorus', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 67, code: 'S67', name: 'Stereo Harmonic Chorus', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 68, code: 'S68', name: 'Stereo Biphase Mod.', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 69, code: 'S69', name: 'Multitap Chorus/Delay', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 70, code: 'S70', name: 'Ensemble', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 71, code: 'S71', name: 'Polysix Ensemble', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 72, code: 'S72', name: 'Stereo Flanger', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 73, code: 'S73', name: 'Vintage Flanger', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 74, code: 'S74', name: 'Stereo Random Flanger', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 75, code: 'S75', name: 'Stereo Envelope Flanger', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 76, code: 'S76', name: 'Stereo Vibrato', category: 'Pitch/Modulation'),
    Kross2EffectEntry(id: 77, code: 'S77', name: 'Stereo Auto Fade Mod.', category: 'Pitch/Modulation', verified: true),
    Kross2EffectEntry(id: 78, code: 'S78', name: 'Doppler', category: 'Pitch/Modulation'),
    Kross2EffectEntry(id: 79, code: 'S79', name: 'Detune', category: 'Pitch/Modulation'),
    Kross2EffectEntry(id: 80, code: 'S80', name: 'Pitch Shifter', category: 'Pitch/Modulation'),
    Kross2EffectEntry(id: 81, code: 'S81', name: 'Pitch Shift Mod.', category: 'Pitch/Modulation'),
    Kross2EffectEntry(id: 82, code: 'S82', name: 'P4EQ - Chorus/Flanger', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 83, code: 'S83', name: 'Comp - Chorus/Flanger', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 84, code: 'S84', name: 'Limiter - Chorus/Flanger', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 85, code: 'S85', name: 'Exciter - Chorus/Flanger', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 86, code: 'S86', name: 'OD/Hi Gain - Cho/Flanger', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 87, code: 'S87', name: 'Phaser - Chorus/Flanger', category: 'Chorus/Flanger'),
    Kross2EffectEntry(id: 88, code: 'S88', name: 'Grain Shifter', category: 'Pitch/Modulation'),
    Kross2EffectEntry(id: 89, code: 'S89', name: 'L/C/R Delay', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 90, code: 'S90', name: 'Stereo/Cross Delay', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 91, code: 'S91', name: 'Stereo Multitap Delay', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 92, code: 'S92', name: 'Stereo Modulation Delay', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 93, code: 'S93', name: 'Stereo Dynamic Delay', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 94, code: 'S94', name: 'St. Auto Panning Delay', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 95, code: 'S95', name: 'Tape Echo', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 96, code: 'S96', name: 'Echo Plus', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 97, code: 'S97', name: 'Auto Reverse', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 98, code: 'S98', name: 'Sequence BPM Delay', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 99, code: 'S99', name: 'L/C/R BPM Delay', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 100, code: 'S100', name: 'Stereo BPM Delay', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 101, code: 'S101', name: 'St. BPM Multitap Delay', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 102, code: 'S102', name: 'Stereo BPM Mod. Delay', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 103, code: 'S103', name: 'St. BPM Auto Panning Delay', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 104, code: 'S104', name: 'Tape Echo BPM', category: 'Stereo/BPM Delay'),
    Kross2EffectEntry(id: 105, code: 'S105', name: 'Reverb Hall', category: 'Reverb', verified: true),
    Kross2EffectEntry(id: 106, code: 'S106', name: 'Reverb Plate', category: 'Reverb', verified: true),
    Kross2EffectEntry(id: 107, code: 'S107', name: 'Reverb Room', category: 'Reverb', verified: true),
    Kross2EffectEntry(id: 108, code: 'S108', name: 'Reverb Bright Room', category: 'Reverb'),
    Kross2EffectEntry(id: 109, code: 'S109', name: 'Reverb2 Spring', category: 'Reverb'),
    Kross2EffectEntry(id: 110, code: 'S110', name: 'Reverb2 Hall', category: 'Reverb'),
    Kross2EffectEntry(id: 111, code: 'S111', name: 'Reverb2 Plate', category: 'Reverb'),
    Kross2EffectEntry(id: 112, code: 'S112', name: 'Reverb2 Room', category: 'Reverb'),
    Kross2EffectEntry(id: 113, code: 'S113', name: 'Early Reflections', category: 'Reverb'),
    Kross2EffectEntry(id: 114, code: 'S114', name: 'P4EQ - Multitap Delay', category: 'Mono-Mono Delay'),
    Kross2EffectEntry(id: 115, code: 'S115', name: 'Comp - Multitap Delay', category: 'Mono-Mono Delay'),
    Kross2EffectEntry(id: 116, code: 'S116', name: 'Limiter - Multitap Delay', category: 'Mono-Mono Delay'),
    Kross2EffectEntry(id: 117, code: 'S117', name: 'Exciter - Multitap Delay', category: 'Mono-Mono Delay'),
    Kross2EffectEntry(id: 118, code: 'S118', name: 'OD/Hi Gain - Multitap Delay', category: 'Mono-Mono Delay'),
    Kross2EffectEntry(id: 119, code: 'S119', name: 'Cho/Flng - Multitap Delay', category: 'Mono-Mono Delay'),
    Kross2EffectEntry(id: 120, code: 'S120', name: 'Reverb - Gate', category: 'Reverb'),
    Kross2EffectEntry(id: 121, code: 'D00', name: 'Stereo Multiband Limiter', category: 'Double Size', isDoubleSize: true),
    Kross2EffectEntry(id: 122, code: 'D01', name: 'OD/Hyper Gain Wah', category: 'Double Size', isDoubleSize: true),
    Kross2EffectEntry(id: 123, code: 'D02', name: 'Guitar Amp+P4EQ', category: 'Double Size', isDoubleSize: true),
    Kross2EffectEntry(id: 124, code: 'D03', name: 'G.Amp Clean Combo', category: 'Double Size', isDoubleSize: true),
    Kross2EffectEntry(id: 125, code: 'D04', name: 'G.Amp California', category: 'Double Size', isDoubleSize: true),
    Kross2EffectEntry(id: 126, code: 'D05', name: 'G.Amp Tweed', category: 'Double Size', isDoubleSize: true),
    Kross2EffectEntry(id: 127, code: 'D06', name: 'G.Amp Modded OD', category: 'Double Size', isDoubleSize: true),
    Kross2EffectEntry(id: 128, code: 'D07', name: 'Bass Tube Amp+Cabinet', category: 'Double Size', isDoubleSize: true),
    Kross2EffectEntry(id: 129, code: 'D08', name: 'St. Mic Model+PreAmp', category: 'Double Size', isDoubleSize: true),
    Kross2EffectEntry(id: 130, code: 'D09', name: 'Vocoder', category: 'Double Size', isDoubleSize: true),
    Kross2EffectEntry(id: 131, code: 'D10', name: 'Rotary Speaker OD', category: 'Double Size', isDoubleSize: true),
    Kross2EffectEntry(id: 132, code: 'D11', name: 'Multitap Chorus/Delay', category: 'Double Size', isDoubleSize: true),
    Kross2EffectEntry(id: 133, code: 'D12', name: 'Stereo Pitch Shifter', category: 'Double Size', isDoubleSize: true),
    Kross2EffectEntry(id: 134, code: 'D13', name: 'Early Reflections', category: 'Double Size', isDoubleSize: true),
  ];

  /// Daftar tampilan string kompatibilitas (`000: No Effect` .. `D13: Early Reflections`).
  static final List<String> effectTypes134 =
      ifxMfxEffects.map((e) => e.displayLabel).toList(growable: false);

  static Kross2EffectEntry effectById(int id) {
    if (id >= 0 && id < ifxMfxEffects.length) {
      return ifxMfxEffects[id];
    }
    return ifxMfxEffects.first;
  }

  static bool isDoubleSizeEffect(int id) => effectById(id).isDoubleSize;

  /// Rentang Single Size maksimum per tipe slot (sinkron 100% dengan `PROG_FX_ROUTING_SCHEMA["slot_effect_rules"]` di Python):
  /// - `IFX1–5`: `000`, `S01`–`S63` (`1..63`); `S64`–`S120` tidak muncul / memicu feedback di IFX.
  /// - `MFX1`:   `000`, `S01`–`S87` (`1..87`) + Double Size `D00`–`D13` (`121..134`).
  /// - `MFX2`:   `000`, `S01`–`S120` (`1..120`), Single Size only (`D00`–`D13` disembunyikan).
  static const int ifxMaxSingleEffectId = 63;
  static const int mfx1MaxSingleEffectId = 87;
  static const int mfx2MaxSingleEffectId = 120;

  /// Efek `S64: Stereo Chorus` s/d `S120: Reverb Gate` (ID `64..120`) tidak didukung /
  /// memicu feedback pada slot Insert Effect (`IFX1–5`) di Korg KROSS 2 (khusus MFX).
  static bool isSupportedOnIfx(int id) => id < 64 || id > 120;

  /// `P-MFX1`: mendukung `000`, `S01`–`S87` (`1..87`), dan Double Size `D00`–`D13` (`121..134`).
  static bool isSupportedOnMfx1(int id) =>
      id == 0 || (id >= 1 && id <= mfx1MaxSingleEffectId) || isDoubleSizeEffect(id);

  /// `P-MFX2`: mendukung `000` dan `S01`–`S120` (`1..120`, Single Size only; tanpa `D00`–`D13`).
  static bool isSupportedOnMfx2(int id) =>
      id == 0 || (id >= 1 && id <= mfx2MaxSingleEffectId);

  /// Validasi ketersediaan [id] pada nama slot spesifik (`IFX1`–`IFX5`, `MFX1`, `MFX2`).
  static bool isEffectAllowedForSlot(String slotName, int id) {
    final norm = slotName.trim().toUpperCase();
    if (norm == 'MFX1') return isSupportedOnMfx1(id);
    if (norm == 'MFX2') return isSupportedOnMfx2(id);
    if (norm == 'IFX5') return id == 0 || (id >= 1 && id <= ifxMaxSingleEffectId);
    if (norm.startsWith('IFX')) return isSupportedOnIfx(id);
    return true;
  }

  static List<String> categoriesForSlot({
    required bool allowDoubleSize,
    String? slotName,
  }) {
    if (slotName != null && slotName.trim().isNotEmpty) {
      final norm = slotName.trim().toUpperCase();
      final allowedCats = <String>{};
      for (final e in ifxMfxEffects) {
        if (e.id == 0) continue;
        if (!allowDoubleSize && e.isDoubleSize) continue;
        if (norm == 'MFX1' && !isSupportedOnMfx1(e.id)) continue;
        if (norm == 'MFX2' && !isSupportedOnMfx2(e.id)) continue;
        if (norm.startsWith('IFX') && !isSupportedOnIfx(e.id)) continue;
        allowedCats.add(e.category);
      }
      return [
        'ALL',
        ...effectCategories.where((c) => c != 'ALL' && allowedCats.contains(c)),
      ];
    }
    if (allowDoubleSize) return effectCategories;
    return effectCategories.where((c) => c != 'Double Size').toList(growable: false);
  }

  static List<Kross2EffectEntry> effectsForCategory(
    String category, {
    required bool allowDoubleSize,
    String? slotName,
  }) {
    return ifxMfxEffects.where((e) {
      if (!allowDoubleSize && e.isDoubleSize) return false;
      if (slotName != null && !isEffectAllowedForSlot(slotName, e.id)) return false;
      if (category == 'ALL') return true;
      return e.category == category;
    }).toList(growable: false);
  }

  static String effectNameById(int id) {
    if (id >= 0 && id < ifxMfxEffects.length) {
      return ifxMfxEffects[id].displayLabel;
    }
    return '${id.toString().padLeft(3, '0')}: Effect #$id';
  }
}

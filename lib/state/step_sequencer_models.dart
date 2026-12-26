import 'dart:convert';
import 'dart:math' as math;

enum StepSeqTool { select, draw, erase, ramp }

enum StepSeqVariation { a, b, fill }

/// Sumber suara playback engine per-sesi untuk Step Sequencer.
enum StepSeqSoundSource { korgMidiOut, customAppSampler }

/// Mode tampilan & sumber pada Panel `4. Instrument (Tone 12–01)`.
enum StepSeqInstrumentMode { korgKross2, customSampler }

class StepSeqInstrumentOption {
  final int note;
  final String noteName;
  final String name;
  final String group;

  const StepSeqInstrumentOption({
    required this.note,
    required this.noteName,
    required this.name,
    required this.group,
  });

  String get displayLabel => '$noteName: $name';
}

class StepSeqToneConfig {
  final int toneNumber; // 1..12
  String group; // Native Kross 2 Group ('Kick', 'Snare 1', ..., 'SFX') atau 'ALL'
  String instrumentLabel; // 'C2: Acoustic Bass Drum'
  bool muted;
  bool solo;
  /// Jalur file audio lokal (`.wav` / `.ogg` / `.mp3`) untuk Mode `Custom Sampler`.
  String? customSamplePath;
  /// Nama tampilan file audio lokal untuk Mode `Custom Sampler`.
  String? customSampleName;
  /// Nomor trigger Sample Pad Korg Kross 2 (`1..16`), atau `null` jika tidak menggunakan Pad Sampler.
  int? padSamplerTrigger;

  StepSeqToneConfig({
    required this.toneNumber,
    required this.group,
    required this.instrumentLabel,
    this.muted = false,
    this.solo = false,
    this.customSamplePath,
    this.customSampleName,
    this.padSamplerTrigger,
  });

  Map<String, dynamic> toJson() => {
        'toneNumber': toneNumber,
        'group': group,
        'instrumentLabel': instrumentLabel,
        'muted': muted,
        'solo': solo,
        'customSamplePath': customSamplePath,
        'customSampleName': customSampleName,
        'padSamplerTrigger': padSamplerTrigger,
      };

  factory StepSeqToneConfig.fromJson(Map<String, dynamic> m, int fallbackTone) {
    final tNum = (m['toneNumber'] as num?)?.toInt() ?? fallbackTone;
    final rawPad = (m['padSamplerTrigger'] as num?)?.toInt();
    return StepSeqToneConfig(
      toneNumber: tNum,
      group: (m['group'] as String?) ?? StepSeqCatalog.nativeGroupForTone(tNum),
      instrumentLabel: (m['instrumentLabel'] as String?) ?? 'C2: Acoustic Bass Drum',
      muted: m['muted'] as bool? ?? false,
      solo: m['solo'] as bool? ?? false,
      customSamplePath: m['customSamplePath'] as String?,
      customSampleName: m['customSampleName'] as String?,
      padSamplerTrigger: (rawPad != null && rawPad >= 1 && rawPad <= 16) ? rawPad : null,
    );
  }
}

class StepSeqGenrePreset {
  final String id;
  final String code;
  final String genre;
  final String name;
  final String program;
  final String resolution;
  final int length; // 1..24
  final String stepsPerBeat; // 'x1', 'x2', 'x4'
  final int swing;
  final int accent;
  /// Map: toneIndex (0..11, Tone 01..12) -> Map<stepIndex 0..63, velocity 1..127>
  final Map<int, Map<int, int>> notes;

  const StepSeqGenrePreset({
    required this.id,
    required this.code,
    required this.genre,
    required this.name,
    required this.program,
    required this.resolution,
    required this.length,
    required this.stepsPerBeat,
    this.swing = 0,
    this.accent = 110,
    required this.notes,
  });
}

/// Katalog lengkap dan model state untuk **Menu Combi & Prog → `E. Step` (Step Sequencer 12 × 64)**.
class StepSeqCatalog {
  /// Daftar Program Drum Kit resmi Korg Kross 2 (`000: Rock Kit` .. `055: Industrial Kit`).
  static const List<String> drumKitPrograms = [
    '000: Rock Kit',
    '001: Rock Kit Mono',
    '002: Rock Kit 2',
    '003: Jazz Kit',
    '004: Jazz Kit Mono',
    '005: Jazz/Brush Kit',
    '006: Wild Kit',
    '007: Power Kit 1',
    '008: Power Kit 2',
    '009: Basic Kit 1',
    '010: Basic Kit 2',
    '011: Jazzy Hop Kit',
    '012: Urban Hip Hop Kit',
    '013: Hip Hop Kit 1',
    '014: Hip Hop Kit 2',
    '015: Trapper Kit',
    '016: Electronic R&B Kit',
    '017: Nu R&B Kit',
    '018: R&B Kit',
    '019: Breakbeat Kit',
    '020: Drum\'n\'Bass Kit',
    '021: Breaks Kit',
    '022: Bigroom Kit',
    '023: Nu EDM Kit',
    '024: Dubstep Kit',
    '025: Moombahton Kit',
    '026: Tropical Kit',
    '027: Trance Kit',
    '028: House Kit',
    '029: Tekno Klub Kit',
    '030: Minimal Kit',
    '031: Nica/Glitch Kit',
    '032: Analog Kit',
    '033: Mad Analog Kit',
    '034: Tricki Kit',
    '035: Human Beat Box Kit',
    '036: Percussion Kit',
    '037: Orch&Ethno Kit',
    '038: Nippon Kit',
    '039: BD&SD Catalog 1',
    '040: BD&SD Catalog 2',
    '041: Cymbal Catalog',
    '042: GM STANDARD Kit',
    '043: GM ROOM Kit',
    '044: GM POWER Kit',
    '045: GM ELECTRONIC Kit',
    '046: GM ANALOG Kit',
    '047: GM JAZZ Kit',
    '048: GM BRUSH Kit',
    '049: GM ORCHESTRA Kit',
    '050: GM SFX Kit',
    '051: Standard Kit 1',
    '052: Standard Kit 2',
    '053: Synth Pop Kit',
    '054: Electro Club Kit',
    '055: Industrial Kit',
  ];

  /// Alias kompatibilitas ke daftar 56 Drum Kit resmi Korg Kross 2 (`000`–`055`).
  static const List<String> gmDrumPrograms = drumKitPrograms;

  /// Nama Group asli Korg Kross 2 untuk setiap Tone `01`–`12` (`Parameter Guide 8-3 INST`).
  static const List<String> nativeToneGroups = [
    'Kick',      // Tone 01
    'Snare 1',   // Tone 02
    'Snare 2',   // Tone 03
    'H.H Close', // Tone 04
    'H.H Open',  // Tone 05
    'Crash',     // Tone 06
    'Ride',      // Tone 07
    'Tom L',     // Tone 08
    'Tom H',     // Tone 09
    'Perc 1',    // Tone 10
    'Perc 2',    // Tone 11
    'SFX',       // Tone 12
  ];

  static String nativeGroupForTone(int toneNumber1Based) =>
      nativeToneGroups[(toneNumber1Based - 1).clamp(0, 11)];

  /// Pilihan `GROUP / ALL` asli Korg Kross 2 untuk satu baris Tone (misal Tone 01: `['Kick', 'ALL']`).
  static List<String> kross2GroupOptionsForTone(int toneNumber1Based) => [
        nativeGroupForTone(toneNumber1Based),
        'ALL',
      ];

  static const List<String> resolutions = [
    '1/48',
    '1/32',
    '1/24',
    '1/16',
    '1/12',
    '1/8',
    '1/6',
    '1/4',
  ];

  static const List<String> stepsPerBeatOptions = ['x1', 'x2', 'x4'];

  static const List<String> busOptions = ['L/R', 'IFX1', 'IFX2', 'IFX3', 'IFX4', 'IFX5', 'OFF'];

  static const List<String> groupOptions = [
    'ALL',
    'Kick',
    'Snare',
    'Hi-Hat',
    'Tom',
    'Cymbal',
    'Percussion',
    'SFX',
  ];

  static const List<StepSeqInstrumentOption> instruments = [
    StepSeqInstrumentOption(note: 36, noteName: 'C2', name: 'Acoustic Bass Drum', group: 'Kick'),
    StepSeqInstrumentOption(note: 35, noteName: 'B1', name: 'Sub Punch Kick', group: 'Kick'),
    StepSeqInstrumentOption(note: 38, noteName: 'D2', name: 'Acoustic Snare', group: 'Snare'),
    StepSeqInstrumentOption(note: 40, noteName: 'E2', name: 'Electric Snare', group: 'Snare'),
    StepSeqInstrumentOption(note: 37, noteName: 'C#2', name: 'Side Stick / Rim', group: 'Snare'),
    StepSeqInstrumentOption(note: 39, noteName: 'D#2', name: 'Hand Clap', group: 'Snare'),
    StepSeqInstrumentOption(note: 42, noteName: 'F#2', name: 'Closed Hi-Hat', group: 'Hi-Hat'),
    StepSeqInstrumentOption(note: 44, noteName: 'G#2', name: 'Pedal Hi-Hat', group: 'Hi-Hat'),
    StepSeqInstrumentOption(note: 46, noteName: 'A#2', name: 'Open Hi-Hat', group: 'Hi-Hat'),
    StepSeqInstrumentOption(note: 41, noteName: 'F2', name: 'Low Floor Tom', group: 'Tom'),
    StepSeqInstrumentOption(note: 45, noteName: 'A2', name: 'Low Tom', group: 'Tom'),
    StepSeqInstrumentOption(note: 47, noteName: 'B2', name: 'Mid Tom', group: 'Tom'),
    StepSeqInstrumentOption(note: 50, noteName: 'D3', name: 'High Tom', group: 'Tom'),
    StepSeqInstrumentOption(note: 49, noteName: 'C#3', name: 'Crash Cymbal 1', group: 'Cymbal'),
    StepSeqInstrumentOption(note: 51, noteName: 'D#3', name: 'Ride Cymbal 1', group: 'Cymbal'),
    StepSeqInstrumentOption(note: 53, noteName: 'F3', name: 'Ride Bell', group: 'Cymbal'),
    StepSeqInstrumentOption(note: 54, noteName: 'F#3', name: 'Tambourine', group: 'Percussion'),
    StepSeqInstrumentOption(note: 56, noteName: 'G#3', name: 'Cowbell', group: 'Percussion'),
    StepSeqInstrumentOption(note: 60, noteName: 'C4', name: 'Kendang / Hi Bongo', group: 'Percussion'),
    StepSeqInstrumentOption(note: 61, noteName: 'C#4', name: 'Ketipung / Lo Bongo', group: 'Percussion'),
    StepSeqInstrumentOption(note: 62, noteName: 'D4', name: 'Mute Conga / Tak', group: 'Percussion'),
    StepSeqInstrumentOption(note: 63, noteName: 'D#4', name: 'Open Conga / Dut', group: 'Percussion'),
    StepSeqInstrumentOption(note: 70, noteName: 'A#4', name: 'Shaker / Maracas', group: 'Percussion'),
    StepSeqInstrumentOption(note: 81, noteName: 'A5', name: 'SFX Triangle / Bell', group: 'SFX'),
    StepSeqInstrumentOption(note: 84, noteName: 'C6', name: 'SFX Laser / Zapp', group: 'SFX'),
    StepSeqInstrumentOption(note: 86, noteName: 'D6', name: 'SFX Vinyl Scratch', group: 'SFX'),
  ];

  static List<String> instrumentLabelsForGroup(String group) {
    if (group == 'ALL') {
      return instruments.map((e) => e.displayLabel).toList();
    }
    final canonical = switch (group) {
      'Snare 1' || 'Snare 2' => 'Snare',
      'H.H Close' || 'H.H Open' => 'Hi-Hat',
      'Crash' || 'Ride' => 'Cymbal',
      'Tom L' || 'Tom H' => 'Tom',
      'Perc 1' || 'Perc 2' => 'Percussion',
      _ => group,
    };
    final filtered = instruments.where((e) => e.group == canonical).map((e) => e.displayLabel).toList();
    return filtered.isEmpty ? instruments.map((e) => e.displayLabel).toList() : filtered;
  }

  /// Format Pan Combi Step Seq: `0 = RND`, `1..63 = L001..L063`, `64 = C064`, `65..127 = R065..R127`.
  static String formatCombiPan(int pan) {
    final p = pan.clamp(0, 127);
    if (p == 0) return 'RND';
    if (p == 64) return 'C064';
    return p < 64 ? 'L${p.toString().padLeft(3, '0')}' : 'R${p.toString().padLeft(3, '0')}';
  }

  /// Base SysEx Program Number untuk `000: Rock Kit` (`F033` = `5*128 + 33 = 673` = `0x05 0x21` hasil hardware sniffing).
  static const int gmKitProgramNumberBase = 673;

  static int gmKitIndexForProgram(String programName) {
    final idx = drumKitPrograms.indexOf(programName);
    if (idx >= 0) return idx;
    // Fallback kecocokan prefix nomor `000`..`055` atau nama lama GM
    final m = RegExp(r'^(\d{3})').firstMatch(programName.trim());
    if (m != null) {
      final parsed = int.tryParse(m.group(1)!);
      if (parsed != null && parsed >= 0 && parsed < drumKitPrograms.length) {
        return parsed;
      }
    }
    return 0;
  }

  static String gmKitProgramFromSysExNumber(int progVal) {
    if (progVal >= gmKitProgramNumberBase &&
        progVal < gmKitProgramNumberBase + drumKitPrograms.length) {
      return drumKitPrograms[progVal - gmKitProgramNumberBase];
    }
    return drumKitPrograms[progVal.clamp(0, drumKitPrograms.length - 1)];
  }

  /// Normalisasi nama program lama (misal `'000 GM Standard Kit'`) ke daftar resmi `000: Rock Kit`..`055: Industrial Kit`.
  static String normalizeProgramName(String? raw) {
    if (raw == null || raw.isEmpty) return drumKitPrograms.first;
    if (drumKitPrograms.contains(raw)) return raw;
    const legacyMap = {
      '000 GM Standard Kit': '042: GM STANDARD Kit',
      '001 GM Room Kit': '043: GM ROOM Kit',
      '002 GM Power Kit': '044: GM POWER Kit',
      '003 GM Electronic Kit': '045: GM ELECTRONIC Kit',
      '004 GM Analog Kit': '046: GM ANALOG Kit',
      '005 GM Jazz Kit': '047: GM JAZZ Kit',
      '006 GM Brush Kit': '048: GM BRUSH Kit',
      '007 GM Orchestra Kit': '049: GM ORCHESTRA Kit',
      '008 GM SFX Kit': '050: GM SFX Kit',
    };
    return legacyMap[raw] ?? drumKitPrograms[gmKitIndexForProgram(raw)];
  }

  static int noteForInstrumentLabel(String label) {
    for (final opt in instruments) {
      if (opt.displayLabel == label) return opt.note;
    }
    // Parse prefix note misal 'C3: ...' atau 'F#2: ...'
    final m = RegExp(r'^([A-G]#?)(-?\d)\b').firstMatch(label.trim());
    if (m != null) {
      const semiMap = {
        'C': 0, 'C#': 1, 'D': 2, 'D#': 3, 'E': 4, 'F': 5,
        'F#': 6, 'G': 7, 'G#': 8, 'A': 9, 'A#': 10, 'B': 11,
      };
      final semi = semiMap[m.group(1)!];
      final oct = int.tryParse(m.group(2)!);
      if (semi != null && oct != null) {
        return ((oct + 1) * 12 + semi).clamp(0, 127);
      }
    }
    return 36; // Default C2 Kick
  }

  static String instrumentLabelForNote(int note) {
    final clamped = note.clamp(0, 127);
    for (final opt in instruments) {
      if (opt.note == clamped) return opt.displayLabel;
    }
    const names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
    final name = '${names[clamped % 12]}${(clamped ~/ 12) - 1}';
    return '$name: Drum Note $clamped';
  }

  static int resolutionDenominator(String res) => switch (res) {
        '1/48' => 48,
        '1/32' => 32,
        '1/24' => 24,
        '1/16' => 16,
        '1/12' => 12,
        '1/8' => 8,
        '1/6' => 6,
        '1/4' => 4,
        _ => 16,
      };

  /// Durasi 1 step dalam milidetik berdasarkan BPM global, Resolution, Swing (-100..+100), dan index step.
  static int stepDurationMs({
    required double bpm,
    required String resolution,
    required int swing,
    required int stepIndex,
  }) {
    final safeBpm = bpm.clamp(40.0, 300.0);
    final denom = resolutionDenominator(resolution);
    final quarterMs = 60000.0 / safeBpm;
    final baseStepMs = quarterMs * (4.0 / denom);
    final swingFrac = (swing.clamp(-100, 100) / 100.0) * 0.33;
    final factor = stepIndex.isEven ? (1.0 + swingFrac) : (1.0 - swingFrac);
    return (baseStepMs * factor).round().clamp(20, 2000);
  }

  static int stepsPerBeatMultiplier(String spb) => switch (spb) {
        'x1' => 1,
        'x2' => 2,
        _ => 4,
      };

  static List<StepSeqToneConfig> defaultTones() => [
        StepSeqToneConfig(toneNumber: 1, group: 'Kick', instrumentLabel: 'C2: Acoustic Bass Drum'),
        StepSeqToneConfig(toneNumber: 2, group: 'Snare 1', instrumentLabel: 'D2: Acoustic Snare'),
        StepSeqToneConfig(toneNumber: 3, group: 'Snare 2', instrumentLabel: 'D#2: Hand Clap'),
        StepSeqToneConfig(toneNumber: 4, group: 'H.H Close', instrumentLabel: 'F#2: Closed Hi-Hat'),
        StepSeqToneConfig(toneNumber: 5, group: 'H.H Open', instrumentLabel: 'A#2: Open Hi-Hat'),
        StepSeqToneConfig(toneNumber: 6, group: 'Crash', instrumentLabel: 'C#3: Crash Cymbal 1'),
        StepSeqToneConfig(toneNumber: 7, group: 'Ride', instrumentLabel: 'D#3: Ride Cymbal 1'),
        StepSeqToneConfig(toneNumber: 8, group: 'Tom L', instrumentLabel: 'F2: Low Floor Tom'),
        StepSeqToneConfig(toneNumber: 9, group: 'Tom H', instrumentLabel: 'D3: High Tom'),
        StepSeqToneConfig(toneNumber: 10, group: 'Perc 1', instrumentLabel: 'C4: Kendang / Hi Bongo'),
        StepSeqToneConfig(toneNumber: 11, group: 'Perc 2', instrumentLabel: 'F#3: Tambourine'),
        StepSeqToneConfig(toneNumber: 12, group: 'SFX', instrumentLabel: 'C6: SFX Laser / Zapp'),
      ];

  static const List<String> _defaultToneInstrumentLabels = [
    'C2: Acoustic Bass Drum',
    'D2: Acoustic Snare',
    'D#2: Hand Clap',
    'F#2: Closed Hi-Hat',
    'A#2: Open Hi-Hat',
    'C#3: Crash Cymbal 1',
    'D#3: Ride Cymbal 1',
    'F2: Low Floor Tom',
    'D3: High Tom',
    'C4: Kendang / Hi Bongo',
    'F#3: Tambourine',
    'C6: SFX Laser / Zapp',
  ];

  /// Fallback nama instrumen GM Drum standar untuk Tone 01..12.
  static const List<String> _gmFallbackToneNames = [
    'Kick',
    'Snare 1',
    'Snare 2 / Clap',
    'Closed HH',
    'Open HH',
    'Crash',
    'Ride',
    'Low Tom',
    'High Tom',
    'Perc 1',
    'Perc 2',
    'SFX',
  ];

  static List<String> _kitSpecificToneNames(String program) {
    final p = program.toLowerCase();
    if (p.contains('industrial')) {
      return const [
        'Ind. Kick', 'Metal Snare', 'Anvil Clap', 'Noise CHH', 'Trash OHH', 'Clang Crash',
        'Metal Ride', 'Ind. Tom L', 'Ind. Tom H', 'Iron Perc', 'Pipe Hit', 'Mach. SFX',
      ];
    }
    if (p.contains('jazz') || p.contains('brush')) {
      return const [
        'Jazz Kick', 'Brush Snare', 'Rim Shot', 'Jazz CHH', 'Jazz OHH', 'Jazz Crash',
        'Swing Ride', 'Jazz Tom L', 'Jazz Tom H', 'Bongo', 'Shaker', 'Bell SFX',
      ];
    }
    if (p.contains('hip hop') || p.contains('trapper') || p.contains('r&b') || p.contains('jazzy hop')) {
      return const [
        '808 Kick', 'Trap Snare', '808 Clap', 'Trap CHH', 'Trap OHH', 'Crash 1',
        'Ride Bell', '808 Tom L', '808 Tom H', 'Cowbell', 'Rim Perc', 'Vinyl SFX',
      ];
    }
    if (p.contains('edm') ||
        p.contains('bigroom') ||
        p.contains('dubstep') ||
        p.contains('house') ||
        p.contains('tekno') ||
        p.contains('trance') ||
        p.contains('minimal') ||
        p.contains('glitch') ||
        p.contains('electro') ||
        p.contains('moombahton') ||
        p.contains('tropical') ||
        p.contains('synth pop') ||
        p.contains('break')) {
      return const [
        'EDM Kick', 'Clap Snare', 'Electro Clap', 'Dance CHH', 'Dance OHH', 'Dance Crash',
        'Dance Ride', 'Synth Tom L', 'Synth Tom H', 'Shaker', 'Dance Bell', 'Riser SFX',
      ];
    }
    if (p.contains('analog')) {
      return const [
        'Analog BD', 'Analog SD', 'Analog Clap', 'Analog CHH', 'Analog OHH', 'Analog Cym',
        'Analog Ride', 'Analog Tom L', 'Analog Tom H', 'Analog Cow', 'Analog Rim', 'Zapp SFX',
      ];
    }
    if (p.contains('percussion') || p.contains('orch') || p.contains('ethno') || p.contains('nippon')) {
      return const [
        'Orch BD', 'Orch Snare', 'Taiko Rim', 'Shaker', 'Cabasa', 'Orch Crash',
        'Gong', 'Timpani L', 'Timpani H', 'Kendang', 'Conga', 'Bell Tree',
      ];
    }
    if (p.contains('rock') || p.contains('power') || p.contains('wild')) {
      return const [
        'Rock Kick', 'Rock Snare', 'Side Stick', 'Rock CHH', 'Rock OHH', 'Rock Crash',
        'Rock Ride', 'Floor Tom', 'High Tom', 'Tambourine', 'Cowbell', 'Rock SFX',
      ];
    }
    return _gmFallbackToneNames;
  }

  /// Label dinamis kolom kiri `Tone 1–12` pada Grid `3. Edit` mengikuti:
  /// - Mode `Custom Sampler` (Sample Pad 1–16 atau nama file audio lokal),
  /// - Perubahan manual di panel `4. Instrument`,
  /// - `Program` Drum Kit aktif pada panel `1. Basic` (dengan fallback GM Drum standar).
  static ({String shortName, String fullTooltip}) dynamicToneLabel({
    required String program,
    required StepSeqToneConfig tone,
    required StepSeqInstrumentMode mode,
  }) {
    final idx = (tone.toneNumber - 1).clamp(0, 11);
    final toneTag = 'Tone ${tone.toneNumber.toString().padLeft(2, '0')}';
    final noteNum = noteForInstrumentLabel(tone.instrumentLabel);
    final notePrefix = tone.instrumentLabel.contains(':')
        ? tone.instrumentLabel.split(':').first.trim()
        : 'N$noteNum';

    if (mode == StepSeqInstrumentMode.customSampler) {
      if (tone.padSamplerTrigger != null) {
        final padStr = 'Pad ${tone.padSamplerTrigger!.toString().padLeft(2, '0')}';
        return (
          shortName: padStr,
          fullTooltip: '$toneTag · Korg Kross 2 Sample $padStr\nProgram: $program\nTrigger MIDI Note: ${35 + tone.padSamplerTrigger!}',
        );
      }
      if (tone.customSampleName != null && tone.customSampleName!.trim().isNotEmpty) {
        final rawName = tone.customSampleName!.trim();
        final clean = rawName.replaceFirst(RegExp(r'\.(wav|ogg|mp3)$', caseSensitive: false), '');
        return (
          shortName: clean.isEmpty ? rawName : clean,
          fullTooltip: '$toneTag · Custom Audio: $rawName\nProgram: $program\nPath: ${tone.customSamplePath ?? "-"}',
        );
      }
    }

    // Jika pengguna mengganti instrumen secara manual di panel 4. Instrument, ikuti nama instrumen baru tersebut
    final isCustomized = tone.instrumentLabel != _defaultToneInstrumentLabels[idx];
    final String resolvedName;
    if (isCustomized) {
      resolvedName = tone.instrumentLabel.contains(':')
          ? tone.instrumentLabel.split(':').last.trim()
          : tone.instrumentLabel;
    } else {
      resolvedName = _kitSpecificToneNames(program)[idx];
    }

    return (
      shortName: resolvedName,
      fullTooltip: '$toneTag · $resolvedName\nProgram: $program\nMIDI Note: $notePrefix (#$noteNum)',
    );
  }

  static Map<int, int> _repeat16(Map<int, int> bar, {int bars = 4}) {
    final out = <int, int>{};
    for (int b = 0; b < bars; b++) {
      bar.forEach((step, vel) {
        final idx = b * 16 + step;
        if (idx >= 0 && idx < 64) out[idx] = vel;
      });
    }
    return out;
  }

  static final List<StepSeqGenrePreset> genrePresets = [
    StepSeqGenrePreset(
      id: 'pop_straight',
      code: 'P01',
      genre: 'Pop',
      name: 'Pop Straight 8th Groove',
      program: '000: Rock Kit',
      resolution: '1/16',
      length: 4,
      stepsPerBeat: 'x4',
      swing: 0,
      accent: 112,
      notes: {
        0: _repeat16({0: 118, 6: 96, 8: 112, 10: 100}),
        1: _repeat16({4: 116, 12: 120}),
        2: _repeat16({0: 102, 2: 86, 4: 100, 6: 84, 8: 102, 10: 86, 12: 100, 14: 84}),
        3: _repeat16({14: 92}),
      },
    ),
    StepSeqGenrePreset(
      id: 'pop_funk',
      code: 'P02',
      genre: 'Pop',
      name: 'Pop Funk Syncopated',
      program: '009: Basic Kit 1',
      resolution: '1/16',
      length: 4,
      stepsPerBeat: 'x4',
      swing: 12,
      accent: 115,
      notes: {
        0: _repeat16({0: 120, 7: 98, 10: 114}),
        1: _repeat16({4: 118, 9: 48, 12: 122, 15: 46}),
        2: _repeat16({0: 100, 1: 72, 2: 96, 3: 70, 4: 104, 6: 90, 8: 100, 10: 94, 12: 104, 14: 90}),
        4: _repeat16({4: 88, 12: 94}),
      },
    ),
    StepSeqGenrePreset(
      id: 'rock_driving',
      code: 'R01',
      genre: 'Rock',
      name: 'Rock Driving 4/4',
      program: '007: Power Kit 1',
      resolution: '1/16',
      length: 4,
      stepsPerBeat: 'x4',
      swing: 0,
      accent: 122,
      notes: {
        0: _repeat16({0: 124, 3: 102, 8: 120, 10: 112}),
        1: _repeat16({4: 126, 12: 126}),
        2: _repeat16({0: 110, 2: 96, 4: 108, 6: 94, 8: 110, 10: 96, 12: 108, 14: 98}),
        8: {0: 122},
      },
    ),
    StepSeqGenrePreset(
      id: 'rock_halftime',
      code: 'R02',
      genre: 'Rock',
      name: 'Rock Arena Half-Time',
      program: '008: Power Kit 2',
      resolution: '1/16',
      length: 4,
      stepsPerBeat: 'x4',
      swing: 0,
      accent: 120,
      notes: {
        0: _repeat16({0: 124, 6: 108, 10: 112, 14: 98}),
        1: _repeat16({8: 127}),
        9: _repeat16({0: 105, 4: 94, 8: 108, 12: 94}),
        5: {14: 104, 15: 114, 30: 106, 31: 118},
      },
    ),
    StepSeqGenrePreset(
      id: 'dangdut_koplo',
      code: 'D01',
      genre: 'Dangdut',
      name: 'Dangdut Koplo Kendang',
      program: '036: Percussion Kit',
      resolution: '1/16',
      length: 4,
      stepsPerBeat: 'x4',
      swing: 6,
      accent: 118,
      notes: {
        0: _repeat16({0: 122, 6: 112, 8: 118, 11: 108, 14: 110}),
        1: _repeat16({4: 110, 12: 116}),
        2: _repeat16({0: 96, 2: 88, 4: 98, 6: 88, 8: 96, 10: 88, 12: 98, 14: 90}),
        10: _repeat16({0: 118, 3: 104, 6: 114, 8: 120, 10: 108, 12: 116, 14: 112, 15: 100}),
      },
    ),
    StepSeqGenrePreset(
      id: 'dangdut_klasik',
      code: 'D02',
      genre: 'Dangdut',
      name: 'Dangdut Klasik Tabla',
      program: '037: Orch&Ethno Kit',
      resolution: '1/16',
      length: 4,
      stepsPerBeat: 'x4',
      swing: 4,
      accent: 112,
      notes: {
        0: _repeat16({0: 116, 7: 102, 8: 112}),
        1: _repeat16({4: 104, 12: 108}),
        10: _repeat16({0: 114, 2: 92, 6: 108, 8: 116, 11: 96, 14: 106}),
        2: _repeat16({2: 84, 6: 84, 10: 84, 14: 84}),
      },
    ),
    StepSeqGenrePreset(
      id: 'worship_ballad',
      code: 'W01',
      genre: 'Worship / Ballad',
      name: 'Worship Slow 4/4',
      program: '001: Rock Kit Mono',
      resolution: '1/16',
      length: 4,
      stepsPerBeat: 'x4',
      swing: 0,
      accent: 104,
      notes: {
        0: _repeat16({0: 104, 10: 92}),
        1: _repeat16({4: 96, 12: 102}),
        2: _repeat16({0: 78, 2: 64, 4: 80, 6: 64, 8: 78, 10: 66, 12: 82, 14: 68}),
        8: {0: 96},
      },
    ),
    StepSeqGenrePreset(
      id: 'worship_anthem',
      code: 'W02',
      genre: 'Worship / Ballad',
      name: 'Worship Anthemic Tom Build',
      program: '007: Power Kit 1',
      resolution: '1/16',
      length: 4,
      stepsPerBeat: 'x4',
      swing: 0,
      accent: 118,
      notes: {
        0: _repeat16({0: 120, 4: 110, 8: 118, 12: 112}),
        5: _repeat16({0: 104, 2: 92, 4: 106, 6: 94, 8: 108, 10: 96, 12: 110, 14: 100}),
        6: _repeat16({3: 88, 7: 92, 11: 96, 15: 102}),
        1: _repeat16({4: 114, 12: 118}),
      },
    ),
    StepSeqGenrePreset(
      id: 'jazz_swing',
      code: 'J01',
      genre: 'Jazz',
      name: 'Jazz Swing Ride',
      program: '003: Jazz Kit',
      resolution: '1/12',
      length: 4,
      stepsPerBeat: 'x4',
      swing: 45,
      accent: 102,
      notes: {
        9: _repeat16({0: 104, 4: 98, 7: 84, 8: 104, 12: 98, 15: 84}),
        2: _repeat16({4: 92, 12: 94}),
        0: _repeat16({0: 72, 10: 68}),
        1: _repeat16({6: 58, 14: 62}),
      },
    ),
    StepSeqGenrePreset(
      id: 'jazz_bossa',
      code: 'J02',
      genre: 'Jazz',
      name: 'Jazz Bossa Nova',
      program: '005: Jazz/Brush Kit',
      resolution: '1/16',
      length: 4,
      stepsPerBeat: 'x4',
      swing: 0,
      accent: 98,
      notes: {
        0: _repeat16({0: 96, 3: 82, 4: 94, 7: 82, 8: 96, 11: 82, 12: 94, 15: 82}),
        1: _repeat16({0: 88, 3: 86, 6: 88, 10: 86, 12: 88}),
        2: _repeat16({0: 76, 2: 68, 4: 76, 6: 68, 8: 76, 10: 68, 12: 76, 14: 68}),
      },
    ),
    StepSeqGenrePreset(
      id: 'edm_four',
      code: 'E01',
      genre: 'EDM',
      name: 'EDM Four-on-the-Floor',
      program: '023: Nu EDM Kit',
      resolution: '1/16',
      length: 4,
      stepsPerBeat: 'x4',
      swing: 0,
      accent: 124,
      notes: {
        0: _repeat16({0: 127, 4: 124, 8: 127, 12: 124}),
        4: _repeat16({4: 118, 12: 120}),
        2: _repeat16({2: 96, 6: 96, 10: 96, 14: 96}),
        3: _repeat16({2: 108, 10: 108}),
      },
    ),
    StepSeqGenrePreset(
      id: 'edm_future',
      code: 'E02',
      genre: 'EDM',
      name: 'EDM Future Bass',
      program: '032: Analog Kit',
      resolution: '1/16',
      length: 4,
      stepsPerBeat: 'x4',
      swing: 8,
      accent: 122,
      notes: {
        0: _repeat16({0: 126, 6: 110, 10: 118}),
        1: _repeat16({8: 124}),
        4: _repeat16({8: 116}),
        2: _repeat16({0: 90, 2: 86, 4: 92, 6: 84, 8: 94, 10: 88, 12: 96, 13: 80, 14: 90, 15: 76}),
      },
    ),
    StepSeqGenrePreset(
      id: 'hiphop_boombap',
      code: 'H01',
      genre: 'Hip-Hop',
      name: 'Hip-Hop Boom Bap 90s',
      program: '013: Hip Hop Kit 1',
      resolution: '1/16',
      length: 4,
      stepsPerBeat: 'x4',
      swing: 32,
      accent: 118,
      notes: {
        0: _repeat16({0: 124, 7: 104, 10: 120}),
        1: _repeat16({4: 122, 12: 124}),
        2: _repeat16({0: 96, 2: 82, 4: 98, 6: 80, 8: 96, 10: 84, 12: 98, 14: 86}),
        11: {14: 88},
      },
    ),
    StepSeqGenrePreset(
      id: 'hiphop_trap',
      code: 'H02',
      genre: 'Hip-Hop',
      name: 'Hip-Hop Trap Hi-Hat Roll',
      program: '015: Trapper Kit',
      resolution: '1/16',
      length: 4,
      stepsPerBeat: 'x4',
      swing: 0,
      accent: 124,
      notes: {
        0: _repeat16({0: 127, 6: 114, 10: 120}),
        1: _repeat16({8: 125}),
        4: _repeat16({8: 114}),
        2: _repeat16({0: 98, 2: 90, 4: 96, 6: 88, 8: 100, 10: 92, 11: 82, 12: 96, 13: 84, 14: 90, 15: 78}),
      },
    ),
  ];

  static const List<String> presetGenres = [
    'All',
    'Pop',
    'Rock',
    'Dangdut',
    'Worship / Ballad',
    'Jazz',
    'EDM',
    'Hip-Hop',
  ];
}

/// Model state lengkap Step Sequencer `12 × 64` (dipakai terpisah oleh `Combi` dan `Prog`).
class StepSeqData {
  bool play; // Play / Mute
  bool running; // Playhead LED aktif
  String program; // 000 GM Standard Kit .. 008 GM SFX Kit
  int volume; // 0..127
  int pan; // 0 = RND, 1..63 = L001..L063, 64 = C064, 65..127 = R065..R127 (Combi)
  int detune; // -50..+50 cents (Prog)
  String bus1; // Prog BUS 1
  String bus2; // Prog BUS 2
  String resolution; // 1/48..1/4
  int length; // 1..24
  String stepsPerBeat; // x1, x2, x4

  // MOD
  int velocity; // 1..127
  int swing; // -100..+100
  int accent; // 0..127

  // Variation A, B, Fill -> masing-masing 12 tone (0..11 = Tone 01..12) × 64 step (0 = N/A, 1..127 = Velocity)
  StepSeqVariation activeVariation;
  StepSeqSoundSource soundSource;
  StepSeqInstrumentMode instrumentMode;
  final Map<StepSeqVariation, List<List<int>>> variationGrids;
  final List<StepSeqToneConfig> tones;

  // Undo/Redo, Bar Clipboard & Selection Clipboard
  final List<List<List<int>>> _undoStack = [];
  final List<List<List<int>>> _redoStack = [];
  List<List<int>>? _barClipboard; // 12 × 16
  List<({int dTone, int dStep, int vel})>? _selectionClipboard;
  int _selectionClipboardWidth = 1;

  StepSeqData({
    this.play = true,
    this.running = false,
    this.program = '000: Rock Kit',
    this.volume = 110,
    this.pan = 64,
    this.detune = 0,
    this.bus1 = 'L/R',
    this.bus2 = 'IFX1',
    this.resolution = '1/16',
    this.length = 4,
    this.stepsPerBeat = 'x4',
    this.velocity = 100,
    this.swing = 0,
    this.accent = 112,
    this.activeVariation = StepSeqVariation.a,
    this.soundSource = StepSeqSoundSource.korgMidiOut,
    this.instrumentMode = StepSeqInstrumentMode.korgKross2,
  })  : tones = StepSeqCatalog.defaultTones(),
        variationGrids = {
          StepSeqVariation.a: List.generate(12, (_) => List.filled(64, 0)),
          StepSeqVariation.b: List.generate(12, (_) => List.filled(64, 0)),
          StepSeqVariation.fill: List.generate(12, (_) => List.filled(64, 0)),
        } {
    applyPreset(StepSeqCatalog.genrePresets.first, recordHistory: false);
    // Inisialisasi Variation B & Fill agar langsung berguna saat berpindah variasi
    _seedVariationBAndFill();
  }

  void _seedVariationBAndFill() {
    final gridB = variationGrids[StepSeqVariation.b]!;
    final gridA = variationGrids[StepSeqVariation.a]!;
    for (int r = 0; r < 12; r++) {
      for (int s = 0; s < 64; s++) {
        gridB[r][s] = gridA[r][s];
      }
      if (r == 3) {
        for (int s = 6; s < 64; s += 8) {
          gridB[r][s] = 96;
        }
      }
    }
    final gridFill = variationGrids[StepSeqVariation.fill]!;
    for (int s = 0; s < 16; s++) {
      if (s % 4 == 0) gridFill[0][s] = 120;
      if (s >= 8 && s < 12) gridFill[7][s] = 100 + (s - 8) * 5;
      if (s >= 12 && s < 14) gridFill[6][s] = 112;
      if (s >= 14) gridFill[5][s] = 122;
      if (s == 15) gridFill[8][s] = 124;
    }
  }

  List<List<int>> get activeGrid => variationGrids[activeVariation]!;

  int get activeStepCount =>
      (length.clamp(1, 64) * StepSeqCatalog.stepsPerBeatMultiplier(stepsPerBeat)).clamp(1, 64);

  bool get canUndo => _undoStack.isNotEmpty;
  bool get canRedo => _redoStack.isNotEmpty;
  bool get hasCopiedBar => _barClipboard != null;
  bool get hasCopiedSelection => _selectionClipboard != null && _selectionClipboard!.isNotEmpty;

  static List<List<int>> _cloneGrid(List<List<int>> g) =>
      List.generate(g.length, (r) => List<int>.from(g[r]));

  void pushUndoSnapshot() {
    _undoStack.add(_cloneGrid(activeGrid));
    if (_undoStack.length > 30) {
      _undoStack.removeAt(0);
    }
    _redoStack.clear();
  }

  bool undo() {
    if (_undoStack.isEmpty) return false;
    _redoStack.add(_cloneGrid(activeGrid));
    variationGrids[activeVariation] = _undoStack.removeLast();
    return true;
  }

  bool redo() {
    if (_redoStack.isEmpty) return false;
    _undoStack.add(_cloneGrid(activeGrid));
    variationGrids[activeVariation] = _redoStack.removeLast();
    return true;
  }

  void setCellVelocity(int toneIdx, int stepIdx, int vel, {bool recordHistory = true}) {
    if (toneIdx < 0 || toneIdx >= 12 || stepIdx < 0 || stepIdx >= 64) return;
    final clamped = vel <= 0 ? 0 : vel.clamp(1, 127);
    if (activeGrid[toneIdx][stepIdx] == clamped) return;
    if (recordHistory) pushUndoSnapshot();
    activeGrid[toneIdx][stepIdx] = clamped;
  }

  void applyRamp(int toneIdx, int startStep, int endStep, int startVel, int endVel) {
    if (toneIdx < 0 || toneIdx >= 12) return;
    pushUndoSnapshot();
    final a = startStep.clamp(0, 63);
    final b = endStep.clamp(0, 63);
    final lo = math.min(a, b);
    final hi = math.max(a, b);
    final span = math.max(1, hi - lo);
    for (int s = lo; s <= hi; s++) {
      final frac = (s - lo) / span;
      final v = (a <= b ? (startVel + (endVel - startVel) * frac) : (endVel + (startVel - endVel) * frac))
          .round()
          .clamp(1, 127);
      activeGrid[toneIdx][s] = v;
    }
  }

  void clearRow(int toneIdx) {
    if (toneIdx < 0 || toneIdx >= 12) return;
    pushUndoSnapshot();
    for (int s = 0; s < 64; s++) {
      activeGrid[toneIdx][s] = 0;
    }
  }

  void clearAll() {
    pushUndoSnapshot();
    for (int r = 0; r < 12; r++) {
      for (int s = 0; s < 64; s++) {
        activeGrid[r][s] = 0;
      }
    }
  }

  void copyBar(int barIndex) {
    final start = (barIndex.clamp(0, 3)) * 16;
    _barClipboard = List.generate(12, (r) => activeGrid[r].sublist(start, start + 16));
  }

  bool pasteBar(int barIndex) {
    if (_barClipboard == null) return false;
    pushUndoSnapshot();
    final start = (barIndex.clamp(0, 3)) * 16;
    for (int r = 0; r < 12; r++) {
      for (int s = 0; s < 16; s++) {
        activeGrid[r][start + s] = _barClipboard![r][s];
      }
    }
    return true;
  }

  void duplicateBar(int sourceBarIndex) {
    copyBar(sourceBarIndex);
    final nextBar = (sourceBarIndex + 1).clamp(0, 3);
    pasteBar(nextBar);
  }

  void shiftSteps(int delta) {
    pushUndoSnapshot();
    final n = activeStepCount;
    final shift = ((delta % n) + n) % n;
    for (int r = 0; r < 12; r++) {
      final copy = activeGrid[r].sublist(0, n);
      for (int s = 0; s < n; s++) {
        activeGrid[r][(s + shift) % n] = copy[s];
      }
    }
  }

  // --- Operasi Seleksi Blok (Tool Select & Pintasan Keyboard) ---

  /// Salin sel-sel yang terpilih relatif terhadap sudut kiri-bawah seleksi (`minTone`, `minStep`).
  bool copySelection(Set<(int, int)> selectedCells) {
    if (selectedCells.isEmpty) return false;
    int minTone = 11;
    int minStep = 63;
    int maxStep = 0;
    for (final (t, s) in selectedCells) {
      if (t < minTone) minTone = t;
      if (s < minStep) minStep = s;
      if (s > maxStep) maxStep = s;
    }
    _selectionClipboard = [
      for (final (t, s) in selectedCells)
        (dTone: t - minTone, dStep: s - minStep, vel: activeGrid[t][s]),
    ];
    _selectionClipboardWidth = (maxStep - minStep + 1).clamp(1, 64);
    return true;
  }

  /// Tempel hasil `copySelection` mulai dari titik tujuan `(anchorTone, anchorStep)`.
  /// Mengembalikan himpunan sel baru yang ditempel.
  Set<(int, int)> pasteSelection(int anchorTone, int anchorStep) {
    final clip = _selectionClipboard;
    if (clip == null || clip.isEmpty) return {};
    pushUndoSnapshot();
    final pasted = <(int, int)>{};
    for (final item in clip) {
      final t = anchorTone + item.dTone;
      final s = anchorStep + item.dStep;
      if (t >= 0 && t < 12 && s >= 0 && s < 64) {
        activeGrid[t][s] = item.vel.clamp(0, 127);
        pasted.add((t, s));
      }
    }
    return pasted;
  }

  /// Duplikasi blok terpilih tepat di sebelah kanan rentang step blok tersebut.
  Set<(int, int)> duplicateSelection(Set<(int, int)> selectedCells) {
    if (!copySelection(selectedCells)) return {};
    int minTone = 11;
    int minStep = 63;
    for (final (t, s) in selectedCells) {
      if (t < minTone) minTone = t;
      if (s < minStep) minStep = s;
    }
    final targetStep = (minStep + _selectionClipboardWidth).clamp(0, 63);
    return pasteSelection(minTone, targetStep);
  }

  /// Hapus (set ke `0` / `N/A`) seluruh note pada sel terpilih.
  bool deleteSelection(Set<(int, int)> selectedCells) {
    if (selectedCells.isEmpty) return false;
    pushUndoSnapshot();
    for (final (t, s) in selectedCells) {
      if (t >= 0 && t < 12 && s >= 0 && s < 64) {
        activeGrid[t][s] = 0;
      }
    }
    return true;
  }

  /// Geser note pada sel terpilih secara horizontal (`dStep`: -1/+1) atau vertikal (`dTone`: +1/-1).
  /// Mengembalikan himpunan sel baru setelah digeser.
  Set<(int, int)> shiftSelection(
    Set<(int, int)> selectedCells, {
    int dTone = 0,
    int dStep = 0,
  }) {
    if (selectedCells.isEmpty || (dTone == 0 && dStep == 0)) return selectedCells;
    pushUndoSnapshot();
    final snapshot = <(int, int), int>{
      for (final (t, s) in selectedCells) (t, s): activeGrid[t][s],
    };
    for (final (t, s) in selectedCells) {
      activeGrid[t][s] = 0;
    }
    final moved = <(int, int)>{};
    final limitSteps = activeStepCount;
    snapshot.forEach((pos, vel) {
      final nt = (pos.$1 + dTone).clamp(0, 11);
      final ns = dStep != 0
          ? ((pos.$2 + dStep) % limitSteps + limitSteps) % limitSteps
          : pos.$2.clamp(0, 63);
      activeGrid[nt][ns] = vel;
      moved.add((nt, ns));
    });
    return moved;
  }

  /// Ubah velocity seluruh note aktif dalam seleksi secara serentak (`setVelocity` atau `delta`).
  bool batchVelocitySelection(
    Set<(int, int)> selectedCells, {
    int? setVelocity,
    int? delta,
    bool includeEmpty = false,
  }) {
    if (selectedCells.isEmpty) return false;
    pushUndoSnapshot();
    for (final (t, s) in selectedCells) {
      if (t < 0 || t >= 12 || s < 0 || s >= 64) continue;
      final cur = activeGrid[t][s];
      if (cur <= 0 && !includeEmpty) continue;
      final base = cur <= 0 ? velocity : cur;
      final next = setVelocity ?? (base + (delta ?? 0));
      activeGrid[t][s] = next.clamp(1, 127);
    }
    return true;
  }

  void applyPreset(StepSeqGenrePreset preset, {bool recordHistory = true}) {
    if (recordHistory) pushUndoSnapshot();
    program = StepSeqCatalog.normalizeProgramName(preset.program);
    resolution = preset.resolution;
    length = preset.length.clamp(1, 64);
    stepsPerBeat = preset.stepsPerBeat;
    swing = preset.swing.clamp(-100, 100);
    accent = preset.accent.clamp(0, 127);

    final grid = activeGrid;
    for (int r = 0; r < 12; r++) {
      for (int s = 0; s < 64; s++) {
        grid[r][s] = 0;
      }
    }
    preset.notes.forEach((r, stepMap) {
      if (r >= 0 && r < 12) {
        stepMap.forEach((s, vel) {
          if (s >= 0 && s < 64) {
            grid[r][s] = vel.clamp(1, 127);
          }
        });
      }
    });
  }

  // --- Preset Dinamika ---
  void applyHumanize({int seed = 42}) {
    pushUndoSnapshot();
    final rng = math.Random(seed);
    for (int r = 0; r < 12; r++) {
      for (int s = 0; s < activeStepCount; s++) {
        final v = activeGrid[r][s];
        if (v > 0) {
          final jitter = rng.nextInt(25) - 12;
          activeGrid[r][s] = (v + jitter).clamp(20, 127);
        }
      }
    }
  }

  void applyAccentDownbeat() {
    pushUndoSnapshot();
    final beatSpan = StepSeqCatalog.stepsPerBeatMultiplier(stepsPerBeat);
    for (int r = 0; r < 12; r++) {
      for (int s = 0; s < activeStepCount; s++) {
        final v = activeGrid[r][s];
        if (v > 0) {
          activeGrid[r][s] = (s % beatSpan == 0) ? accent.clamp(80, 127) : (v * 0.78).round().clamp(30, 110);
        }
      }
    }
  }

  void applyCrescendo() {
    pushUndoSnapshot();
    final n = math.max(1, activeStepCount - 1);
    for (int r = 0; r < 12; r++) {
      for (int s = 0; s < activeStepCount; s++) {
        if (activeGrid[r][s] > 0) {
          activeGrid[r][s] = (40 + ((s / n) * 87)).round().clamp(1, 127);
        }
      }
    }
  }

  void applyDecrescendo() {
    pushUndoSnapshot();
    final n = math.max(1, activeStepCount - 1);
    for (int r = 0; r < 12; r++) {
      for (int s = 0; s < activeStepCount; s++) {
        if (activeGrid[r][s] > 0) {
          activeGrid[r][s] = (127 - ((s / n) * 87)).round().clamp(1, 127);
        }
      }
    }
  }

  void applyGhostNotes() {
    pushUndoSnapshot();
    // Tambahkan ghost note lembut pada Snare (Tone 02, idx 1) & Hi-Hat (Tone 03, idx 2)
    for (int s = 0; s < activeStepCount; s++) {
      if (activeGrid[1][s] == 0 && (s % 8 == 7 || s % 8 == 5)) {
        activeGrid[1][s] = 38;
      }
      if (activeGrid[2][s] == 0 && s.isOdd) {
        activeGrid[2][s] = 44;
      }
    }
  }

  void applyFlatVelocity() {
    pushUndoSnapshot();
    final target = velocity.clamp(1, 127);
    for (int r = 0; r < 12; r++) {
      for (int s = 0; s < activeStepCount; s++) {
        if (activeGrid[r][s] > 0) {
          activeGrid[r][s] = target;
        }
      }
    }
  }

  void applyRandomizeVelocity({int seed = 77}) {
    pushUndoSnapshot();
    final rng = math.Random(seed);
    for (int r = 0; r < 12; r++) {
      for (int s = 0; s < activeStepCount; s++) {
        if (activeGrid[r][s] > 0) {
          activeGrid[r][s] = 45 + rng.nextInt(83);
        }
      }
    }
  }

  /// Hitung bitmask 12-bit untuk satu kolom Step (`0..63`): Tone 01 = bit 0 .. Tone 12 = bit 11.
  int stepBitmask(int stepIndex) {
    final s = stepIndex.clamp(0, 63);
    int mask = 0;
    final grid = activeGrid;
    for (int t = 0; t < 12; t++) {
      if (grid[t][s] > 0) {
        mask |= (1 << t);
      }
    }
    return mask & 0x0FFF;
  }

  /// Terapkan bitmask 12-bit RX dari Korg Kross 2 ke satu kolom Step (`0..63`) tanpa menghapus velocity existing yang tetap aktif.
  void applyStepBitmask(int stepIndex, int bitmask12Bit) {
    final s = stepIndex.clamp(0, 63);
    final grid = activeGrid;
    final defaultVel = velocity.clamp(1, 127);
    for (int t = 0; t < 12; t++) {
      final isOn = ((bitmask12Bit >> t) & 0x01) != 0;
      if (isOn) {
        if (grid[t][s] == 0) grid[t][s] = defaultVel;
      } else {
        grid[t][s] = 0;
      }
    }
  }

  Map<String, dynamic> toJson() => {
        'version': 2,
        'play': play,
        'program': program,
        'volume': volume,
        'pan': pan,
        'detune': detune,
        'bus1': bus1,
        'bus2': bus2,
        'resolution': resolution,
        'length': length,
        'stepsPerBeat': stepsPerBeat,
        'velocity': velocity,
        'swing': swing,
        'accent': accent,
        'activeVariation': activeVariation.name,
        'soundSource': soundSource.name,
        'instrumentMode': instrumentMode.name,
        'tones': tones.map((t) => t.toJson()).toList(),
        'variations': {
          for (final entry in variationGrids.entries) entry.key.name: entry.value,
        },
      };

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());

  void loadFromJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Format JSON Step Sequencer tidak valid');
    }
    pushUndoSnapshot();
    play = decoded['play'] as bool? ?? play;
    final p = decoded['program'] as String?;
    if (p != null && p.isNotEmpty) {
      program = StepSeqCatalog.normalizeProgramName(p);
    }
    volume = ((decoded['volume'] as num?)?.toInt() ?? volume).clamp(0, 127);
    pan = ((decoded['pan'] as num?)?.toInt() ?? pan).clamp(0, 127);
    detune = ((decoded['detune'] as num?)?.toInt() ?? detune).clamp(-50, 50);
    final b1 = decoded['bus1'] as String?;
    if (b1 != null && StepSeqCatalog.busOptions.contains(b1)) bus1 = b1;
    final b2 = decoded['bus2'] as String?;
    if (b2 != null && StepSeqCatalog.busOptions.contains(b2)) bus2 = b2;
    final res = decoded['resolution'] as String?;
    if (res != null && StepSeqCatalog.resolutions.contains(res)) resolution = res;
    length = ((decoded['length'] as num?)?.toInt() ?? length).clamp(1, 64);
    final spb = decoded['stepsPerBeat'] as String?;
    if (spb != null && StepSeqCatalog.stepsPerBeatOptions.contains(spb)) stepsPerBeat = spb;
    velocity = ((decoded['velocity'] as num?)?.toInt() ?? velocity).clamp(1, 127);
    swing = ((decoded['swing'] as num?)?.toInt() ?? swing).clamp(-100, 100);
    accent = ((decoded['accent'] as num?)?.toInt() ?? accent).clamp(0, 127);

    final varName = decoded['activeVariation'] as String?;
    if (varName != null) {
      for (final v in StepSeqVariation.values) {
        if (v.name == varName) activeVariation = v;
      }
    }

    final srcName = decoded['soundSource'] as String?;
    if (srcName != null) {
      for (final s in StepSeqSoundSource.values) {
        if (s.name == srcName) soundSource = s;
      }
    }

    final modeName = decoded['instrumentMode'] as String?;
    if (modeName != null) {
      for (final m in StepSeqInstrumentMode.values) {
        if (m.name == modeName) instrumentMode = m;
      }
    }

    final tonesRaw = decoded['tones'] as List<dynamic>?;
    if (tonesRaw != null && tonesRaw.length == 12) {
      for (int i = 0; i < 12; i++) {
        final item = tonesRaw[i];
        if (item is Map<String, dynamic>) {
          tones[i] = StepSeqToneConfig.fromJson(item, i + 1);
        }
      }
    }

    final varsRaw = decoded['variations'] as Map<String, dynamic>?;
    if (varsRaw != null) {
      for (final v in StepSeqVariation.values) {
        final g = varsRaw[v.name] as List<dynamic>?;
        if (g != null && g.length == 12) {
          variationGrids[v] = List.generate(12, (r) {
            final row = g[r] as List<dynamic>;
            return List.generate(64, (s) => s < row.length ? ((row[s] as num).toInt().clamp(0, 127)) : 0);
          });
        }
      }
    }
  }
}

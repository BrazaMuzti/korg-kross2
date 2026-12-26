/// Universal Style Model untuk modul Auto-Accompaniment (Arranger) Korg KROSS 2
/// dalam mode **COMBI 16-Channel** (Linux Desktop & Android USB OTG).
library;

/// 4 grup bagian utama Arranger (Intro, Main Variation, Fill-in & Break, Ending).
enum StyleSectionGroup {
  intro,
  main,
  fillBreak,
  ending,
}

/// 15 section resmi Universal Style Arranger:
/// - **Intro (3):** `intro1`, `intro2`, `intro3`
/// - **Main Variation (4):** `mainA`, `mainB`, `mainC`, `mainD`
/// - **Fill-in & Break (5):** `fillA`, `fillB`, `fillC`, `fillD`, `breakFill`
/// - **Ending (3):** `ending1`, `ending2`, `ending3`
enum StyleSectionId {
  intro1,
  intro2,
  intro3,
  mainA,
  mainB,
  mainC,
  mainD,
  fillA,
  fillB,
  fillC,
  fillD,
  breakFill,
  ending1,
  ending2,
  ending3,
}

extension StyleSectionIdX on StyleSectionId {
  StyleSectionGroup get group => switch (this) {
        StyleSectionId.intro1 || StyleSectionId.intro2 || StyleSectionId.intro3 => StyleSectionGroup.intro,
        StyleSectionId.mainA ||
        StyleSectionId.mainB ||
        StyleSectionId.mainC ||
        StyleSectionId.mainD =>
          StyleSectionGroup.main,
        StyleSectionId.fillA ||
        StyleSectionId.fillB ||
        StyleSectionId.fillC ||
        StyleSectionId.fillD ||
        StyleSectionId.breakFill =>
          StyleSectionGroup.fillBreak,
        StyleSectionId.ending1 || StyleSectionId.ending2 || StyleSectionId.ending3 => StyleSectionGroup.ending,
      };

  String get shortLabel => switch (this) {
        StyleSectionId.intro1 => 'I1',
        StyleSectionId.intro2 => 'I2',
        StyleSectionId.intro3 => 'I3',
        StyleSectionId.mainA => 'A',
        StyleSectionId.mainB => 'B',
        StyleSectionId.mainC => 'C',
        StyleSectionId.mainD => 'D',
        StyleSectionId.fillA => 'FA',
        StyleSectionId.fillB => 'FB',
        StyleSectionId.fillC => 'FC',
        StyleSectionId.fillD => 'FD',
        StyleSectionId.breakFill => 'BRK',
        StyleSectionId.ending1 => 'E1',
        StyleSectionId.ending2 => 'E2',
        StyleSectionId.ending3 => 'E3',
      };

  String get displayName => switch (this) {
        StyleSectionId.intro1 => 'Intro 1',
        StyleSectionId.intro2 => 'Intro 2',
        StyleSectionId.intro3 => 'Intro 3',
        StyleSectionId.mainA => 'Main A',
        StyleSectionId.mainB => 'Main B',
        StyleSectionId.mainC => 'Main C',
        StyleSectionId.mainD => 'Main D',
        StyleSectionId.fillA => 'Fill A',
        StyleSectionId.fillB => 'Fill B',
        StyleSectionId.fillC => 'Fill C',
        StyleSectionId.fillD => 'Fill D',
        StyleSectionId.breakFill => 'Break',
        StyleSectionId.ending1 => 'Ending 1',
        StyleSectionId.ending2 => 'Ending 2',
        StyleSectionId.ending3 => 'Ending 3',
      };

  bool get isIntro => group == StyleSectionGroup.intro;
  bool get isMain => group == StyleSectionGroup.main;
  bool get isFillOrBreak => group == StyleSectionGroup.fillBreak;
  bool get isEnding => group == StyleSectionGroup.ending;
  bool get isOneShot => !isMain;

  /// Fill-in pasangan otomatis untuk Main Variation (`mainA -> fillA`, dst.).
  StyleSectionId get pairedFill => switch (this) {
        StyleSectionId.mainA => StyleSectionId.fillA,
        StyleSectionId.mainB => StyleSectionId.fillB,
        StyleSectionId.mainC => StyleSectionId.fillC,
        StyleSectionId.mainD => StyleSectionId.fillD,
        _ => StyleSectionId.fillA,
      };

  /// Main Variation tujuan setelah Fill selesai (`fillA -> mainA`, dst.).
  StyleSectionId? get pairedMain => switch (this) {
        StyleSectionId.fillA => StyleSectionId.mainA,
        StyleSectionId.fillB => StyleSectionId.mainB,
        StyleSectionId.fillC => StyleSectionId.mainC,
        StyleSectionId.fillD => StyleSectionId.mainD,
        _ => null,
      };
}

/// Asal brand / format file style yang berhasil dideteksi.
enum StyleBrand {
  yamahaSff,
  korgPa,
  roland,
  smfFallback,
  builtIn,
}

extension StyleBrandX on StyleBrand {
  String get label => switch (this) {
        StyleBrand.yamahaSff => 'YAMAHA SFF',
        StyleBrand.korgPa => 'KORG PA',
        StyleBrand.roland => 'ROLAND',
        StyleBrand.smfFallback => 'SMF MIDI',
        StyleBrand.builtIn => 'BUILT-IN',
      };
}

/// Pemetaan resmi 16 Channel MIDI Korg KROSS 2 (Mode `COMBI`, 0-based `0..15`):
/// - `Ch 1–3` (`0..2`): Melodi tangan kanan (tidak disentuh engine arranger).
/// - `Ch 9` (`8`): Percussion (tidak di-transpose).
/// - `Ch 10` (`9`): Drum Kit (tidak di-transpose).
/// - `Ch 11` (`10`): Bass (mengikuti Root Note / Slash Bass akor).
/// - `Ch 12–16` (`11..15`): Rhythm Guitar, Piano Comping, Strings Pad, Brass/Arp (di-transpose sesuai akor).
class Kross2CombiChannelMap {
  Kross2CombiChannelMap._();

  // Right-hand melody channels (0-based 0..2 -> MIDI Ch 1..3) — NEVER touched by StyleEngine
  static const List<int> rightHandChannels = [0, 1, 2];

  // Accompaniment channels (0-based 8..15 -> MIDI Ch 9..16)
  static const int chPercussion = 8; // MIDI Ch 9
  static const int chDrums = 9; // MIDI Ch 10
  static const int chBass = 10; // MIDI Ch 11
  static const int chRhythmGuitar = 11; // MIDI Ch 12
  static const int chPianoComping = 12; // MIDI Ch 13
  static const int chStringsPad = 13; // MIDI Ch 14
  static const int chBrassArp1 = 14; // MIDI Ch 15
  static const int chBrassArp2 = 15; // MIDI Ch 16

  static const List<int> accompanimentChannels = [
    chPercussion,
    chDrums,
    chBass,
    chRhythmGuitar,
    chPianoComping,
    chStringsPad,
    chBrassArp1,
    chBrassArp2,
  ];

  static const List<int> harmonicChannels = [
    chRhythmGuitar,
    chPianoComping,
    chStringsPad,
    chBrassArp1,
    chBrassArp2,
  ];

  static bool isRightHandProtected(int chZeroBased) => chZeroBased >= 0 && chZeroBased <= 2;

  static bool isAccompanimentChannel(int chZeroBased) => chZeroBased >= 8 && chZeroBased <= 15;

  static bool isNonTransposedChannel(int chZeroBased) =>
      chZeroBased == chPercussion || chZeroBased == chDrums;

  static bool isBassChannel(int chZeroBased) => chZeroBased == chBass;

  static bool isHarmonicChannel(int chZeroBased) => chZeroBased >= 11 && chZeroBased <= 15;

  static String roleLabel(int chZeroBased) => switch (chZeroBased) {
        0 => 'Ch 1 · Right 1',
        1 => 'Ch 2 · Right 2',
        2 => 'Ch 3 · Right 3',
        8 => 'Ch 9 · Percussion',
        9 => 'Ch 10 · Drum Kit',
        10 => 'Ch 11 · Bass',
        11 => 'Ch 12 · Rhythm Guitar',
        12 => 'Ch 13 · Piano Comping',
        13 => 'Ch 14 · Strings Pad',
        14 => 'Ch 15 · Brass / Arp 1',
        15 => 'Ch 16 · Brass / Arp 2',
        _ => 'Ch ${chZeroBased + 1}',
      };
}

/// Aturan transposisi nada per channel (diadaptasi dari Yamaha CASM NTR & SRA Core).
enum NoteTranspositionRule {
  bypass, // Percussion & Drum Kit (Ch 9 & 10)
  rootTrans, // Geser relatif terhadap root + wrap di atas HighKey
  rootFixed, // Lipat voicing rapat (Pad / Strings / Comping)
  guitar, // Geser paralel [-5, +6] mempertahankan voicing gitar
}

/// Konfigurasi transposisi dan routing untuk satu channel accompaniment.
class ChannelTranspositionConfig {
  final int sourceChannel; // 0..15 di file asal
  final int targetChannel; // 8..15 di Korg KROSS 2 COMBI
  final int sourceRoot; // 0..11 (default 0 = C)
  final bool sourceChordIsMinor;
  final NoteTranspositionRule ntr;
  final int highKey; // 0..11 (default 7 = G untuk acc, 3 = Eb untuk bass)
  final int noteLowLimit; // 0..127
  final int noteHighLimit; // 0..127
  final String label;

  const ChannelTranspositionConfig({
    required this.sourceChannel,
    required this.targetChannel,
    this.sourceRoot = 0,
    this.sourceChordIsMinor = false,
    this.ntr = NoteTranspositionRule.rootTrans,
    this.highKey = 7,
    this.noteLowLimit = 0,
    this.noteHighLimit = 127,
    this.label = '',
  });

  bool get isNonTransposed =>
      ntr == NoteTranspositionRule.bypass ||
      Kross2CombiChannelMap.isNonTransposedChannel(targetChannel);

  bool get isBass => Kross2CombiChannelMap.isBassChannel(targetChannel);

  factory ChannelTranspositionConfig.defaultForKross2Channel(int chZeroBased) {
    if (Kross2CombiChannelMap.isNonTransposedChannel(chZeroBased)) {
      return ChannelTranspositionConfig(
        sourceChannel: chZeroBased,
        targetChannel: chZeroBased,
        ntr: NoteTranspositionRule.bypass,
        label: Kross2CombiChannelMap.roleLabel(chZeroBased),
      );
    }
    if (Kross2CombiChannelMap.isBassChannel(chZeroBased)) {
      return ChannelTranspositionConfig(
        sourceChannel: chZeroBased,
        targetChannel: chZeroBased,
        ntr: NoteTranspositionRule.rootTrans,
        highKey: 3,
        noteLowLimit: 28,
        noteHighLimit: 60,
        label: Kross2CombiChannelMap.roleLabel(chZeroBased),
      );
    }
    if (chZeroBased == Kross2CombiChannelMap.chRhythmGuitar) {
      return ChannelTranspositionConfig(
        sourceChannel: chZeroBased,
        targetChannel: chZeroBased,
        ntr: NoteTranspositionRule.guitar,
        highKey: 7,
        noteLowLimit: 40,
        noteHighLimit: 88,
        label: Kross2CombiChannelMap.roleLabel(chZeroBased),
      );
    }
    if (chZeroBased == Kross2CombiChannelMap.chStringsPad) {
      return ChannelTranspositionConfig(
        sourceChannel: chZeroBased,
        targetChannel: chZeroBased,
        ntr: NoteTranspositionRule.rootFixed,
        highKey: 7,
        noteLowLimit: 48,
        noteHighLimit: 84,
        label: Kross2CombiChannelMap.roleLabel(chZeroBased),
      );
    }
    return ChannelTranspositionConfig(
      sourceChannel: chZeroBased,
      targetChannel: chZeroBased,
      ntr: NoteTranspositionRule.rootTrans,
      highKey: 7,
      noteLowLimit: 36,
      noteHighLimit: 96,
      label: Kross2CombiChannelMap.roleLabel(chZeroBased),
    );
  }
}

/// Jenis event MIDI di dalam pattern style.
enum StyleEventType {
  noteOn,
  noteOff,
  controlChange,
  programChange,
  pitchBend,
}

/// Sub-track varian akor opsional (khusus Korg Pa CV / Roland / Fill Chord 7).
enum StyleChordVariant {
  any,
  major,
  minor,
  seventh,
}

/// Satu event MIDI ter-quantize pada tick relatif di dalam sebuah section.
class StyleMidiEvent {
  final int tick;
  final int channel; // 0-based (8..15 untuk COMBI Ch 9..16)
  final StyleEventType type;
  final int data1; // note / cc / program / pb lsb
  final int data2; // velocity / cc value / pb msb
  final StyleChordVariant chordVariant;

  const StyleMidiEvent({
    required this.tick,
    required this.channel,
    required this.type,
    required this.data1,
    this.data2 = 0,
    this.chordVariant = StyleChordVariant.any,
  });

  bool get isNoteOn => type == StyleEventType.noteOn && data2 > 0;
  bool get isNoteOff =>
      type == StyleEventType.noteOff || (type == StyleEventType.noteOn && data2 == 0);
}

/// Data lengkap untuk satu section dari 15 section Universal Style.
class StyleSectionData {
  final StyleSectionId id;
  final int lengthTicks;
  final int bars;
  final List<StyleMidiEvent> events;
  final List<StyleMidiEvent> minorEvents;
  final List<StyleMidiEvent> seventhEvents;
  final Map<int, ChannelTranspositionConfig> channelConfigs;

  const StyleSectionData({
    required this.id,
    required this.lengthTicks,
    required this.bars,
    required this.events,
    this.minorEvents = const [],
    this.seventhEvents = const [],
    this.channelConfigs = const {},
  });

  bool get isEmpty => events.isEmpty && minorEvents.isEmpty && seventhEvents.isEmpty;
  bool get hasDedicatedMinorTrack => minorEvents.isNotEmpty;
  bool get hasDedicatedSeventhTrack => seventhEvents.isNotEmpty;

  ChannelTranspositionConfig configForChannel(int chZeroBased) =>
      channelConfigs[chZeroBased] ?? ChannelTranspositionConfig.defaultForKross2Channel(chZeroBased);
}

/// Model Universal Style lintas merek (Yamaha SFF1/SFF2, Korg Pa, Roland STL, SMF, Built-in).
class UniversalStyle {
  final String name;
  final StyleBrand brand;
  final String sourceFormat;
  final int ppq;
  final double defaultBpm;
  final int timeSigNumerator;
  final int timeSigDenominator;
  final bool fillChord7Enabled;
  final List<StyleMidiEvent> setupEvents;
  final Map<StyleSectionId, StyleSectionData> sections;

  const UniversalStyle({
    required this.name,
    required this.brand,
    required this.sourceFormat,
    this.ppq = 480,
    this.defaultBpm = 120.0,
    this.timeSigNumerator = 4,
    this.timeSigDenominator = 4,
    this.fillChord7Enabled = true,
    this.setupEvents = const [],
    required this.sections,
  });

  /// Jumlah tick per beat (quarter-note scaled by denominator).
  int get ticksPerBeat {
    final denom = timeSigDenominator <= 0 ? 4 : timeSigDenominator;
    return ((ppq * 4) / denom).round().clamp(1, 3840);
  }

  /// Jumlah tick per bar utuh.
  int get ticksPerBar => ticksPerBeat * (timeSigNumerator <= 0 ? 4 : timeSigNumerator);

  bool hasSection(StyleSectionId id) {
    final sec = sections[id];
    return sec != null && !sec.isEmpty;
  }

  UniversalStyle copyWith({
    String? name,
    StyleBrand? brand,
    String? sourceFormat,
    int? ppq,
    double? defaultBpm,
    int? timeSigNumerator,
    int? timeSigDenominator,
    bool? fillChord7Enabled,
    List<StyleMidiEvent>? setupEvents,
    Map<StyleSectionId, StyleSectionData>? sections,
  }) {
    return UniversalStyle(
      name: name ?? this.name,
      brand: brand ?? this.brand,
      sourceFormat: sourceFormat ?? this.sourceFormat,
      ppq: ppq ?? this.ppq,
      defaultBpm: defaultBpm ?? this.defaultBpm,
      timeSigNumerator: timeSigNumerator ?? this.timeSigNumerator,
      timeSigDenominator: timeSigDenominator ?? this.timeSigDenominator,
      fillChord7Enabled: fillChord7Enabled ?? this.fillChord7Enabled,
      setupEvents: setupEvents ?? this.setupEvents,
      sections: sections ?? this.sections,
    );
  }

  /// Style bawaan siap panggung (15 section lengkap: Intro 1–3, Main A–D, Fill A–D + Break, Ending 1–3)
  /// lengkap dengan sub-track khusus **Fill Chord 7** pada Fill A–D & Break serta mapping COMBI Ch 9–16.
  factory UniversalStyle.createBuiltInStagePop() {
    const ppq = 480;
    const bar = ppq * 4; // 1920 ticks (4/4)

    List<StyleMidiEvent> notePair(int start, int dur, int ch, int note, int vel,
        {StyleChordVariant variant = StyleChordVariant.any}) {
      return [
        StyleMidiEvent(
          tick: start,
          channel: ch,
          type: StyleEventType.noteOn,
          data1: note,
          data2: vel,
          chordVariant: variant,
        ),
        StyleMidiEvent(
          tick: start + dur,
          channel: ch,
          type: StyleEventType.noteOff,
          data1: note,
          data2: 0,
          chordVariant: variant,
        ),
      ];
    }

    List<StyleMidiEvent> buildMainPattern({required int intensity}) {
      final evs = <StyleMidiEvent>[];
      // Ch 10 (9): Drums (Kick 36, Snare 38, Closed HH 42, Open HH 46, Crash 49)
      for (var beat = 0; beat < 4; beat++) {
        final t = beat * ppq;
        if (beat == 0 || beat == 2 || (intensity >= 3 && beat == 3)) {
          evs.addAll(notePair(t, 120, Kross2CombiChannelMap.chDrums, 36, 98 + intensity * 4));
        }
        if (beat == 1 || beat == 3) {
          evs.addAll(notePair(t, 120, Kross2CombiChannelMap.chDrums, 38, 92 + intensity * 5));
        }
        evs.addAll(notePair(t, 90, Kross2CombiChannelMap.chDrums, 42, 74 + intensity * 4));
        if (intensity >= 2) {
          evs.addAll(notePair(t + ppq ~/ 2, 90, Kross2CombiChannelMap.chDrums, 42, 64 + intensity * 4));
        }
      }
      // Ch 9 (8): Percussion (Shaker 70 / Tambourine 54)
      if (intensity >= 2) {
        for (var step = 0; step < 8; step++) {
          evs.addAll(notePair(step * (ppq ~/ 2), 80, Kross2CombiChannelMap.chPercussion, 70, step.isEven ? 68 : 52));
        }
      }
      // Ch 11 (10): Bass (C2 = 36, G2 = 43)
      evs.addAll(notePair(0, ppq - 40, Kross2CombiChannelMap.chBass, 36, 96));
      evs.addAll(notePair(ppq * 2, ppq - 40, Kross2CombiChannelMap.chBass, 36, 92));
      if (intensity >= 2) {
        evs.addAll(notePair(ppq * 3, ppq - 60, Kross2CombiChannelMap.chBass, 43, 86));
      }
      // Ch 12 (11): Rhythm Guitar (C3, E3, G3 = 48, 52, 55)
      if (intensity >= 2) {
        for (final beat in [0, 1, 2, 3]) {
          final t = beat * ppq + (beat.isOdd ? ppq ~/ 2 : 0);
          if (t + 160 < bar) {
            for (final n in const [48, 52, 55]) {
              evs.addAll(notePair(t, 160, Kross2CombiChannelMap.chRhythmGuitar, n, 72 + intensity * 4));
            }
          }
        }
      }
      // Ch 13 (12): Piano Comping (C4, E4, G4 = 60, 64, 67)
      for (final beat in [0, 2]) {
        for (final n in const [60, 64, 67]) {
          evs.addAll(notePair(beat * ppq, ppq * 2 - 40, Kross2CombiChannelMap.chPianoComping, n, 78 + intensity * 4));
        }
      }
      // Ch 14 (13): Strings Pad sustained whole bar
      if (intensity >= 3) {
        for (final n in const [60, 64, 67, 72]) {
          evs.addAll(notePair(0, bar - 30, Kross2CombiChannelMap.chStringsPad, n, 68 + intensity * 4));
        }
      }
      // Ch 15 (14): Brass / Arp accent on Main D
      if (intensity >= 4) {
        for (final n in const [64, 67, 72]) {
          evs.addAll(notePair(ppq * 3 + ppq ~/ 2, ppq ~/ 2 - 20, Kross2CombiChannelMap.chBrassArp1, n, 92));
        }
      }
      evs.sort((a, b) => a.tick.compareTo(b.tick));
      return evs;
    }

    StyleSectionData buildFill({
      required StyleSectionId id,
      required int tomBase,
      bool isBreak = false,
    }) {
      final base = <StyleMidiEvent>[];
      final seventh = <StyleMidiEvent>[];
      if (isBreak) {
        // Beat 1 hit, then clean break silence until pick-up snare on 4-and
        base.addAll(notePair(0, 180, Kross2CombiChannelMap.chDrums, 49, 108));
        base.addAll(notePair(0, 180, Kross2CombiChannelMap.chDrums, 36, 110));
        base.addAll(notePair(0, ppq - 40, Kross2CombiChannelMap.chBass, 36, 102));
        for (final n in const [60, 64, 67]) {
          base.addAll(notePair(0, ppq - 40, Kross2CombiChannelMap.chPianoComping, n, 94));
        }
        base.addAll(notePair(ppq * 3 + ppq ~/ 2, 120, Kross2CombiChannelMap.chDrums, 38, 102));
        // Dedicated 7th break stab (adds flat-7th Bb4 = 70 on beat 1)
        seventh.addAll(base);
        seventh.addAll(notePair(0, ppq - 40, Kross2CombiChannelMap.chPianoComping, 70, 90,
            variant: StyleChordVariant.seventh));
      } else {
        // Drum roll across beats 3-4 + bass & piano chord anticipation
        base.addAll(notePair(0, 120, Kross2CombiChannelMap.chDrums, 36, 102));
        base.addAll(notePair(ppq, 120, Kross2CombiChannelMap.chDrums, 38, 96));
        for (var i = 0; i < 4; i++) {
          final t = ppq * 2 + i * (ppq ~/ 2);
          base.addAll(notePair(t, 110, Kross2CombiChannelMap.chDrums, tomBase - i * 2, 94 + i * 4));
        }
        base.addAll(notePair(0, ppq * 2 - 40, Kross2CombiChannelMap.chBass, 36, 98));
        base.addAll(notePair(ppq * 2, ppq * 2 - 40, Kross2CombiChannelMap.chBass, 43, 96));
        for (final n in const [60, 64, 67]) {
          base.addAll(notePair(0, ppq * 2 - 40, Kross2CombiChannelMap.chPianoComping, n, 86));
          base.addAll(notePair(ppq * 2, ppq * 2 - 40, Kross2CombiChannelMap.chPianoComping, n, 90));
        }
        // Sub-track khusus Fill Chord 7: menambahkan nada 7th (70 = Bb4 untuk C7) pada transisi fill
        seventh.addAll(base);
        seventh.addAll(notePair(ppq * 2, ppq * 2 - 40, Kross2CombiChannelMap.chPianoComping, 70, 88,
            variant: StyleChordVariant.seventh));
        seventh.addAll(notePair(ppq * 2, ppq * 2 - 40, Kross2CombiChannelMap.chStringsPad, 70, 74,
            variant: StyleChordVariant.seventh));
      }
      base.sort((a, b) => a.tick.compareTo(b.tick));
      seventh.sort((a, b) => a.tick.compareTo(b.tick));
      return StyleSectionData(
        id: id,
        lengthTicks: bar,
        bars: 1,
        events: base,
        seventhEvents: seventh,
      );
    }

    StyleSectionData buildIntroOrEnding({
      required StyleSectionId id,
      required int bars,
      required bool isEnding,
    }) {
      final total = bar * bars;
      final evs = <StyleMidiEvent>[];
      for (var b = 0; b < bars; b++) {
        final baseTick = b * bar;
        final isLast = b == bars - 1;
        if (isEnding && isLast) {
          evs.addAll(notePair(baseTick, 240, Kross2CombiChannelMap.chDrums, 49, 106));
          evs.addAll(notePair(baseTick, 240, Kross2CombiChannelMap.chDrums, 36, 108));
          evs.addAll(notePair(baseTick, bar - 60, Kross2CombiChannelMap.chBass, 36, 98));
          for (final n in const [60, 64, 67, 72]) {
            evs.addAll(notePair(baseTick, bar - 60, Kross2CombiChannelMap.chPianoComping, n, 88));
            evs.addAll(notePair(baseTick, bar - 60, Kross2CombiChannelMap.chStringsPad, n, 80));
          }
        } else {
          for (var beat = 0; beat < 4; beat++) {
            final t = baseTick + beat * ppq;
            evs.addAll(notePair(t, 100, Kross2CombiChannelMap.chDrums, beat == 0 ? 36 : 42, 84));
            if (beat == 1 || beat == 3) {
              evs.addAll(notePair(t, 100, Kross2CombiChannelMap.chDrums, 38, 86));
            }
          }
          evs.addAll(notePair(baseTick, bar - 60, Kross2CombiChannelMap.chBass, 36, 92));
          for (final n in const [60, 64, 67]) {
            evs.addAll(notePair(baseTick, bar - 60, Kross2CombiChannelMap.chPianoComping, n, 80));
          }
        }
      }
      evs.sort((a, b) => a.tick.compareTo(b.tick));
      return StyleSectionData(id: id, lengthTicks: total, bars: bars, events: evs);
    }

    return UniversalStyle(
      name: 'KROSS 2 Worship Pop (Built-in)',
      brand: StyleBrand.builtIn,
      sourceFormat: 'Built-in 15-Section COMBI Style',
      ppq: ppq,
      defaultBpm: 118.0,
      timeSigNumerator: 4,
      timeSigDenominator: 4,
      fillChord7Enabled: true,
      sections: {
        StyleSectionId.intro1: buildIntroOrEnding(id: StyleSectionId.intro1, bars: 1, isEnding: false),
        StyleSectionId.intro2: buildIntroOrEnding(id: StyleSectionId.intro2, bars: 2, isEnding: false),
        StyleSectionId.intro3: buildIntroOrEnding(id: StyleSectionId.intro3, bars: 4, isEnding: false),
        StyleSectionId.mainA: StyleSectionData(
          id: StyleSectionId.mainA,
          lengthTicks: bar,
          bars: 1,
          events: buildMainPattern(intensity: 1),
        ),
        StyleSectionId.mainB: StyleSectionData(
          id: StyleSectionId.mainB,
          lengthTicks: bar,
          bars: 1,
          events: buildMainPattern(intensity: 2),
        ),
        StyleSectionId.mainC: StyleSectionData(
          id: StyleSectionId.mainC,
          lengthTicks: bar,
          bars: 1,
          events: buildMainPattern(intensity: 3),
        ),
        StyleSectionId.mainD: StyleSectionData(
          id: StyleSectionId.mainD,
          lengthTicks: bar,
          bars: 1,
          events: buildMainPattern(intensity: 4),
        ),
        StyleSectionId.fillA: buildFill(id: StyleSectionId.fillA, tomBase: 48),
        StyleSectionId.fillB: buildFill(id: StyleSectionId.fillB, tomBase: 47),
        StyleSectionId.fillC: buildFill(id: StyleSectionId.fillC, tomBase: 50),
        StyleSectionId.fillD: buildFill(id: StyleSectionId.fillD, tomBase: 50),
        StyleSectionId.breakFill: buildFill(id: StyleSectionId.breakFill, tomBase: 48, isBreak: true),
        StyleSectionId.ending1: buildIntroOrEnding(id: StyleSectionId.ending1, bars: 1, isEnding: true),
        StyleSectionId.ending2: buildIntroOrEnding(id: StyleSectionId.ending2, bars: 2, isEnding: true),
        StyleSectionId.ending3: buildIntroOrEnding(id: StyleSectionId.ending3, bars: 4, isEnding: true),
      },
    );
  }
}

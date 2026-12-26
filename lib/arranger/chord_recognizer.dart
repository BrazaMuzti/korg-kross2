/// Real-time Left-Hand Chord Recognizer untuk Universal Style Arranger Korg KROSS 2.
///
/// Diadaptasi dari logika deteksi akor `sra/src/libsracore/sracore_chord.c`:
/// - Membaca Note On / Note Off pada zona tangan kiri (`note <= splitPoint`, default `59` / `B2`).
/// - Mendeteksi Root Note, Slash Bass, dan 9 kualitas akor utama:
///   `Major`, `Minor`, `7th`, `Maj7`, `m7`, `m7b5`, `Sus4`, `Dim`, `Aug`.
library;

/// 9 tipe kualitas akor resmi Arranger.
enum ChordQuality {
  major,
  minor,
  dominant7,
  major7,
  minor7,
  minor7b5,
  sus4,
  dim,
  aug,
}

extension ChordQualityX on ChordQuality {
  String get suffix => switch (this) {
        ChordQuality.major => '',
        ChordQuality.minor => 'm',
        ChordQuality.dominant7 => '7',
        ChordQuality.major7 => 'maj7',
        ChordQuality.minor7 => 'm7',
        ChordQuality.minor7b5 => 'm7b5',
        ChordQuality.sus4 => 'sus4',
        ChordQuality.dim => 'dim',
        ChordQuality.aug => 'aug',
      };

  /// Apakah termasuk keluarga minor (untuk pemilihan sub-track minor / Korg CV2).
  bool get isMinorFamily => switch (this) {
        ChordQuality.minor ||
        ChordQuality.minor7 ||
        ChordQuality.minor7b5 ||
        ChordQuality.dim =>
          true,
        _ => false,
      };

  /// Apakah sudah termasuk keluarga 7th (`7`, `maj7`, `m7`, `m7b5`).
  bool get isSeventhFamily => switch (this) {
        ChordQuality.dominant7 ||
        ChordQuality.major7 ||
        ChordQuality.minor7 ||
        ChordQuality.minor7b5 =>
          true,
        _ => false,
      };

  /// Interval resmi (semitone dari root `0..11`).
  List<int> get intervals => switch (this) {
        ChordQuality.major => const [0, 4, 7],
        ChordQuality.minor => const [0, 3, 7],
        ChordQuality.dominant7 => const [0, 4, 7, 10],
        ChordQuality.major7 => const [0, 4, 7, 11],
        ChordQuality.minor7 => const [0, 3, 7, 10],
        ChordQuality.minor7b5 => const [0, 3, 6, 10],
        ChordQuality.sus4 => const [0, 5, 7],
        ChordQuality.dim => const [0, 3, 6],
        ChordQuality.aug => const [0, 4, 8],
      };

  /// Tabel offset semitone per pitch-class (relatif terhadap pola dasar C Major = 0..11),
  /// diadaptasi dari `CHORD_TABLE[].voicing[12]` pada `sracore_chord.c`.
  ///
  /// Indeks: `0=C, 1=C#, 2=D, 3=Eb, 4=E(3rd), 5=F, 6=F#, 7=G(5th), 8=Ab, 9=A(6th), 10=Bb(b7), 11=B(maj7)`.
  List<int> get voicingOffsets12 => switch (this) {
        ChordQuality.major => const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
        ChordQuality.minor => const [0, 0, 0, 0, -1, 0, 0, 0, 0, 0, 0, 0],
        ChordQuality.dominant7 => const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, -1],
        ChordQuality.major7 => const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0],
        ChordQuality.minor7 => const [0, 0, 0, 0, -1, 0, 0, 0, 0, 0, 0, -1],
        ChordQuality.minor7b5 => const [0, 0, 1, 0, -1, 1, 0, -1, 0, 0, 0, -1],
        ChordQuality.sus4 => const [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0],
        ChordQuality.dim => const [0, 0, 0, 0, -1, 0, 0, -1, 0, 0, 0, 0],
        ChordQuality.aug => const [0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0],
      };
}

/// Hasil deteksi akor lengkap dengan Root, Kualitas, dan Slash Bass.
class RecognizedChord {
  static const List<String> noteNames = [
    'C',
    'C#',
    'D',
    'Eb',
    'E',
    'F',
    'F#',
    'G',
    'Ab',
    'A',
    'Bb',
    'B',
  ];

  final int root; // 0..11
  final int bass; // 0..11
  final ChordQuality quality;

  const RecognizedChord({
    required this.root,
    required this.quality,
    int? bass,
  }) : bass = bass ?? root;

  bool get isSlashChord => (bass % 12) != (root % 12);

  String get rootName => noteNames[((root % 12) + 12) % 12];
  String get bassName => noteNames[((bass % 12) + 12) % 12];

  String get displayName {
    final base = '$rootName${quality.suffix}';
    return isSlashChord ? '$base/$bassName' : base;
  }

  /// Konversi otomatis ke varian **7th** ketika fitur `Fill Chord 7` aktif pada transisi Fill-in:
  /// - `Major` -> `7` (Dominant 7th)
  /// - `Minor` -> `m7`
  /// - `Sus4` -> `7`
  /// - `Dim` -> `m7b5`
  /// - `Aug` -> `7`
  /// - Akor yang sudah bertipe `7`, `maj7`, `m7`, `m7b5` tetap dipertahankan.
  RecognizedChord toSeventhVariant({bool preferMajor7ForMajor = false}) {
    final nextQuality = switch (quality) {
      ChordQuality.major => preferMajor7ForMajor ? ChordQuality.major7 : ChordQuality.dominant7,
      ChordQuality.minor => ChordQuality.minor7,
      ChordQuality.sus4 => ChordQuality.dominant7,
      ChordQuality.dim => ChordQuality.minor7b5,
      ChordQuality.aug => ChordQuality.dominant7,
      ChordQuality.dominant7 ||
      ChordQuality.major7 ||
      ChordQuality.minor7 ||
      ChordQuality.minor7b5 =>
        quality,
    };
    return RecognizedChord(root: root, bass: bass, quality: nextQuality);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RecognizedChord &&
          root == other.root &&
          bass == other.bass &&
          quality == other.quality;

  @override
  int get hashCode => Object.hash(root, bass, quality);

  @override
  String toString() => 'RecognizedChord($displayName)';
}

/// Detektor akor real-time zona tangan kiri (`<= splitPoint`, default MIDI `59` / `B2`)
/// dengan dukungan **Slash Chord** dan **Chord Memory / Hold**.
class ChordRecognizer {
  static const int defaultSplitPoint = 59; // B2

  int splitPoint;
  bool slashChordEnabled;
  bool chordMemoryHold;

  final Set<int> _heldLeftNotes = <int>{};
  RecognizedChord? _lastChord;

  ChordRecognizer({
    this.splitPoint = defaultSplitPoint,
    this.slashChordEnabled = true,
    this.chordMemoryHold = true,
  });

  Set<int> get heldLeftNotes => Set.unmodifiable(_heldLeftNotes);
  bool get hasHeldLeftNotes => _heldLeftNotes.isNotEmpty;
  RecognizedChord? get currentChord => _lastChord;

  /// Cek apakah MIDI note masuk zona akor tangan kiri (`<= splitPoint`).
  bool isInLeftZone(int midiNote) => midiNote >= 0 && midiNote <= splitPoint;

  /// Proses Note On MIDI. Mengembalikan akor terdeteksi jika note berada di zona kiri
  /// dan membentuk/memperbarui akor; mengembalikan `null` jika note di zona kanan.
  RecognizedChord? noteOn(int midiNote, int velocity) {
    if (!isInLeftZone(midiNote)) return null;
    if (velocity <= 0) {
      noteOff(midiNote);
      return _lastChord;
    }
    _heldLeftNotes.add(midiNote);
    final detected = detectFromMidiNotes(_heldLeftNotes, slashChordEnabled: slashChordEnabled);
    if (detected != null) {
      _lastChord = detected;
    }
    return _lastChord;
  }

  /// Proses Note Off MIDI pada zona kiri. Mengembalikan `true` jika seluruh tuts kiri sudah dilepas
  /// (penting untuk trigger `SYNC STOP` dan perilaku `Chord Memory / Hold`).
  bool noteOff(int midiNote) {
    if (!_heldLeftNotes.remove(midiNote)) return false;
    if (_heldLeftNotes.isNotEmpty) {
      final detected = detectFromMidiNotes(_heldLeftNotes, slashChordEnabled: slashChordEnabled);
      if (detected != null) {
        _lastChord = detected;
      }
      return false;
    }
    if (!chordMemoryHold) {
      _lastChord = null;
    }
    return true;
  }

  void setManualChord(RecognizedChord? chord) {
    _lastChord = chord;
  }

  void clearHeldNotes({bool clearChord = false}) {
    _heldLeftNotes.clear();
    if (clearChord) {
      _lastChord = null;
    }
  }

  /// Deteksi statis akor dari kumpulan MIDI note (mendukung inversi, 1/2-finger shortcut,
  /// 3–5 note fingered chords, dan slash chord).
  static RecognizedChord? detectFromMidiNotes(
    Iterable<int> midiNotes, {
    bool slashChordEnabled = true,
  }) {
    final sorted = midiNotes.where((n) => n >= 0 && n <= 127).toSet().toList()..sort();
    if (sorted.isEmpty) return null;

    final lowestPitchClass = sorted.first % 12;
    final pitchClasses = sorted.map((n) => n % 12).toSet().toList()..sort();

    // 1-finger mode: Root Major
    if (pitchClasses.length == 1) {
      return RecognizedChord(root: lowestPitchClass, bass: lowestPitchClass, quality: ChordQuality.major);
    }

    // 2-finger shorthand (umum pada keyboard arranger):
    // - Root + b3 (3 semitone) -> Minor
    // - Root + 3 (4 semitone) -> Major
    // - Root + 4 (5 semitone) -> Sus4 (atau inverted 5th)
    // - Root + 5 (7 semitone) -> Major
    // - Root + b7 (10 semitone) -> Dominant 7th
    // - Root + 7 (11 semitone) -> Maj7
    if (pitchClasses.length == 2) {
      final interval = (pitchClasses[1] - lowestPitchClass + 12) % 12;
      final q = switch (interval) {
        3 => ChordQuality.minor,
        4 => ChordQuality.major,
        5 => ChordQuality.sus4,
        6 => ChordQuality.dim,
        7 => ChordQuality.major,
        8 => ChordQuality.aug,
        10 => ChordQuality.dominant7,
        11 => ChordQuality.major7,
        _ => ChordQuality.major,
      };
      return RecognizedChord(root: lowestPitchClass, bass: lowestPitchClass, quality: q);
    }

    // Daftar kandidat template 4-nada & 3-nada (urutan prioritas untuk disambiguasi inversi)
    const templates4 = <(ChordQuality, List<int>)>[
      (ChordQuality.major7, [0, 4, 7, 11]),
      (ChordQuality.dominant7, [0, 4, 7, 10]),
      (ChordQuality.minor7, [0, 3, 7, 10]),
      (ChordQuality.minor7b5, [0, 3, 6, 10]),
    ];
    const templates3 = <(ChordQuality, List<int>)>[
      (ChordQuality.major, [0, 4, 7]),
      (ChordQuality.minor, [0, 3, 7]),
      (ChordQuality.sus4, [0, 5, 7]),
      (ChordQuality.dim, [0, 3, 6]),
      (ChordQuality.aug, [0, 4, 8]),
    ];

    // 1. Cek kecocokan persis seluruh pitch class sebagai 4-note chord (termasuk inversi)
    if (pitchClasses.length == 4) {
      final exact4 = _matchExactAcrossRoots(pitchClasses, lowestPitchClass, templates4);
      if (exact4 != null) {
        return RecognizedChord(
          root: exact4.root,
          quality: exact4.quality,
          bass: slashChordEnabled ? lowestPitchClass : exact4.root,
        );
      }

      // Cek kasus Slash Chord: nada terendah = bass independen, 3 nada atas membentuk triad!
      // Contoh: E2 + C3 + E3 + G3 atau G2 + D3 + F#3 + A3 (D/G) atau F#2 + D3 + A3 + D4
      final upperSorted = sorted.sublist(1);
      final upperPcs = upperSorted.map((n) => n % 12).toSet().toList()..sort();
      if (upperPcs.length == 3) {
        final upperTriad = _matchExactAcrossRoots(upperPcs, upperSorted.first % 12, templates3);
        if (upperTriad != null) {
          return RecognizedChord(
            root: upperTriad.root,
            quality: upperTriad.quality,
            bass: slashChordEnabled ? lowestPitchClass : upperTriad.root,
          );
        }
      }
    }

    // 2. Cek kecocokan persis 3-note chord (termasuk inversi -> otomatis slash chord jika bass != root)
    if (pitchClasses.length == 3) {
      final exact3 = _matchExactAcrossRoots(pitchClasses, lowestPitchClass, templates3);
      if (exact3 != null) {
        return RecognizedChord(
          root: exact3.root,
          quality: exact3.quality,
          bass: slashChordEnabled ? lowestPitchClass : exact3.root,
        );
      }
      // 3-note shell voicings untuk akor 7th tanpa 5th (root + 3rd + 7th):
      // [0, 4, 10] -> 7th, [0, 4, 11] -> Maj7, [0, 3, 10] -> m7
      const shell7 = <(ChordQuality, List<int>)>[
        (ChordQuality.dominant7, [0, 4, 10]),
        (ChordQuality.major7, [0, 4, 11]),
        (ChordQuality.minor7, [0, 3, 10]),
      ];
      final exactShell = _matchExactAcrossRoots(pitchClasses, lowestPitchClass, shell7);
      if (exactShell != null) {
        return RecognizedChord(
          root: exactShell.root,
          quality: exactShell.quality,
          bass: slashChordEnabled ? lowestPitchClass : exactShell.root,
        );
      }
    }

    // 3. Cek 5+ nada (mis. slash chord di atas akor 7th: bass + 4 nada akor 7th)
    if (pitchClasses.length >= 4) {
      final upperPcs = sorted.sublist(1).map((n) => n % 12).toSet().toList()..sort();
      if (upperPcs.length == 4) {
        final upper4 = _matchExactAcrossRoots(upperPcs, sorted[1] % 12, templates4);
        if (upper4 != null) {
          return RecognizedChord(
            root: upper4.root,
            quality: upper4.quality,
            bass: slashChordEnabled ? lowestPitchClass : upper4.root,
          );
        }
      }
    }

    // 4. Fallback best-score subset matching (untuk chord dengan nada tambahan / 9th / doubling)
    ({int root, ChordQuality quality, int score})? best;
    final allTemplates = [...templates4, ...templates3];
    for (final candidateRoot in pitchClasses) {
      final relSet = pitchClasses.map((pc) => (pc - candidateRoot + 12) % 12).toSet();
      for (final (q, tpl) in allTemplates) {
        final matched = tpl.where(relSet.contains).length;
        if (matched < 3) continue;
        final extra = relSet.length - matched;
        final rootBonus = candidateRoot == lowestPitchClass ? 4 : 0;
        final sizeBonus = tpl.length == 4 && matched == 4 ? 5 : 0;
        final score = matched * 10 + sizeBonus + rootBonus - extra * 3;
        if (best == null || score > best.score) {
          best = (root: candidateRoot, quality: q, score: score);
        }
      }
    }
    if (best != null) {
      return RecognizedChord(
        root: best.root,
        quality: best.quality,
        bass: slashChordEnabled ? lowestPitchClass : best.root,
      );
    }

    return null;
  }

  static ({int root, ChordQuality quality})? _matchExactAcrossRoots(
    List<int> pitchClasses,
    int preferredRoot,
    List<(ChordQuality, List<int>)> templates,
  ) {
    // Cek preferredRoot (nada terendah) terlebih dahulu agar root position menang dari inversi ambigu
    // (contoh: Am7 [A,C,E,G] vs C6, atau Caug [C,E,G#] vs Eaug).
    final orderedRoots = <int>[
      if (pitchClasses.contains(preferredRoot)) preferredRoot,
      ...pitchClasses.where((r) => r != preferredRoot),
    ];
    for (final root in orderedRoots) {
      final rel = pitchClasses.map((pc) => (pc - root + 12) % 12).toSet();
      for (final (quality, tpl) in templates) {
        if (rel.length == tpl.length && tpl.every(rel.contains)) {
          return (root: root, quality: quality);
        }
      }
    }
    return null;
  }

  /// Format nama MIDI note (mis. `59` -> `B2`).
  static String midiNoteName(int midiNote) {
    final n = midiNote.clamp(0, 127);
    final name = RecognizedChord.noteNames[n % 12];
    final octave = (n ~/ 12) - 1;
    return '$name$octave';
  }
}

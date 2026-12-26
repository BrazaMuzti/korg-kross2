import 'dart:convert';
import 'dart:typed_data';

import '../style_model.dart';
import 'smf_binary_reader.dart';
import 'style_parser.dart';

/// Parser **Roland** (`.stl`, `.sty`) yang mendukung:
/// 1. **Roland SMF Marker-based Style** (`.stl`/`.sty` berbasis `MThd` dengan marker
///    `Intro 1–3`, `Original`/`Main A`, `Variation`/`Main B`, `Var 2–3`, `Fill To Orig`,
///    `Fill To Var`, `Break`, `Ending 1–3`, termasuk sub-track `Major`/`Minor`/`7th`).
/// 2. **Roland G-Series / E-Series Binary `.STL`** (magic `G8` / `EV` sebagaimana dianalisis
///    pada `sra/src/libsracore/stl.c` — membaca header, tempo divisor, dan tabel slot 384 entri
///    dengan pembagian `Major / Minor / 7th` untuk 8 part accompaniment!).
class RolandStyleParser implements StyleParser {
  @override
  StyleBrand get brand => StyleBrand.roland;

  @override
  List<String> get supportedExtensions => const ['stl', 'sty'];

  /// Mapping 8 part Roland (`Drums, Bass, Ac1..Ac6`) ke KROSS 2 COMBI Ch 9–16.
  static int mapRolandPartToCombiChannel(int rolandPart) => switch (rolandPart) {
        0 => Kross2CombiChannelMap.chDrums, // Drums -> Ch 10 (9)
        1 => Kross2CombiChannelMap.chBass, // Bass -> Ch 11 (10)
        2 => Kross2CombiChannelMap.chRhythmGuitar, // Ac1 -> Ch 12 (11)
        3 => Kross2CombiChannelMap.chPianoComping, // Ac2 -> Ch 13 (12)
        4 => Kross2CombiChannelMap.chStringsPad, // Ac3 -> Ch 14 (13)
        5 => Kross2CombiChannelMap.chBrassArp1, // Ac4 -> Ch 15 (14)
        6 => Kross2CombiChannelMap.chBrassArp2, // Ac5 -> Ch 16 (15)
        7 => Kross2CombiChannelMap.chPercussion, // Ac6 -> Ch 9 (8)
        _ => Kross2CombiChannelMap.chPianoComping,
      };

  static bool hasRolandBinaryMagic(Uint8List bytes) {
    if (bytes.length < 58) return false;
    final b0 = bytes[0];
    final b1 = bytes[1];
    return (b0 == 0x47 && b1 == 0x38) || // 'G8'
        (b0 == 0x45 && b1 == 0x56); // 'EV'
  }

  @override
  bool canParse(Uint8List bytes, {String? fileName}) {
    if (hasRolandBinaryMagic(bytes)) return true;

    if (SmfBinaryReader.hasMthdHeader(bytes)) {
      final smf = SmfBinaryReader.parse(bytes);
      if (smf != null && smf.findChunk('CASM') == null) {
        for (final m in smf.markers) {
          if (_matchRolandMarker(m.asciiText) != null) return true;
        }
        if (fileName != null && fileName.toLowerCase().endsWith('.stl')) {
          return true;
        }
      }
    }
    return false;
  }

  @override
  UniversalStyle parse(Uint8List bytes, {String? fileName}) {
    if (hasRolandBinaryMagic(bytes)) {
      return _parseRolandBinaryStl(bytes, fileName: fileName);
    }

    final smf = SmfBinaryReader.parse(bytes);
    if (smf == null) {
      throw const StyleParseException('File Roland tidak memiliki header G8/EV maupun MThd valid.');
    }
    return _parseRolandSmf(smf, fileName: fileName);
  }

  /// Parse Roland `.stl`/`.sty` berbasis SMF marker (`Original`, `Variation`, `Fill To Orig`, dst.).
  UniversalStyle _parseRolandSmf(ParsedSmfFile smf, {String? fileName}) {
    final ticksPerBeat = ((smf.ppq * 4) / (smf.timeSigDenom <= 0 ? 4 : smf.timeSigDenom)).round().clamp(1, 3840);
    final ticksPerBar = ticksPerBeat * (smf.timeSigNum <= 0 ? 4 : smf.timeSigNum);

    final spans = <({StyleSectionId section, StyleChordVariant variant, int start, int end})>[];
    ({StyleSectionId section, StyleChordVariant variant, int start})? open;

    for (final m in smf.markers) {
      final matched = _matchRolandMarker(m.asciiText);
      if (matched == null) continue;
      if (open != null) {
        spans.add((section: open.section, variant: open.variant, start: open.start, end: m.absTick));
      }
      open = (section: matched.section, variant: matched.variant, start: m.absTick);
    }
    if (open != null) {
      spans.add((section: open.section, variant: open.variant, start: open.start, end: smf.totalTicks));
    }

    final mainBuckets = <StyleSectionId, List<StyleMidiEvent>>{};
    final minorBuckets = <StyleSectionId, List<StyleMidiEvent>>{};
    final seventhBuckets = <StyleSectionId, List<StyleMidiEvent>>{};
    final bounds = <StyleSectionId, ({int start, int end})>{};

    for (final span in spans) {
      bounds.putIfAbsent(span.section, () => (start: span.start, end: span.end));
      for (final ev in smf.channelEvents) {
        if (ev.absTick < span.start || ev.absTick >= span.end) continue;
        final targetCh = Kross2CombiChannelMap.isAccompanimentChannel(ev.channel)
            ? ev.channel
            : mapRolandPartToCombiChannel(ev.channel % 8);
        final mapped = StyleMidiEvent(
          tick: ev.absTick - span.start,
          channel: targetCh,
          type: ev.type,
          data1: ev.data1,
          data2: ev.data2,
          chordVariant: span.variant,
        );
        switch (span.variant) {
          case StyleChordVariant.minor:
            minorBuckets.putIfAbsent(span.section, () => []).add(mapped);
            break;
          case StyleChordVariant.seventh:
            seventhBuckets.putIfAbsent(span.section, () => []).add(mapped);
            break;
          case StyleChordVariant.any:
          case StyleChordVariant.major:
            mainBuckets.putIfAbsent(span.section, () => []).add(mapped);
            break;
        }
      }
    }

    final sections = <StyleSectionId, StyleSectionData>{};
    for (final entry in bounds.entries) {
      sections[entry.key] = SmfBinaryReader.buildQuantizedSection(
        id: entry.key,
        startTick: entry.value.start,
        endTick: entry.value.end,
        ticksPerBar: ticksPerBar,
        events: mainBuckets[entry.key] ?? const [],
        minorEvents: minorBuckets[entry.key] ?? const [],
        seventhEvents: seventhBuckets[entry.key] ?? const [],
      );
    }

    return UniversalStyle(
      name: smf.trackName ?? _baseName(fileName, 'Roland Style'),
      brand: StyleBrand.roland,
      sourceFormat: 'Roland SMF Style',
      ppq: smf.ppq,
      defaultBpm: smf.bpm,
      timeSigNumerator: smf.timeSigNum,
      timeSigDenominator: smf.timeSigDenom,
      fillChord7Enabled: true,
      sections: sections,
    );
  }

  /// Parse container biner Roland `.STL` (`G8` / `EV`), terinspirasi `sra/src/libsracore/stl.c`.
  UniversalStyle _parseRolandBinaryStl(Uint8List bytes, {String? fileName}) {
    // Header 58 byte: [0..1] magic ('G8'/'EV'), [2..17] nama style, [50..51] tempo divisor LE
    final nameBytes = bytes.sublist(2, 18);
    final rawName = latin1
        .decode(nameBytes, allowInvalid: true)
        .replaceAll(RegExp(r'[\x00-\x1F]'), '')
        .trim();
    final tempoDiv = bytes.length >= 52 ? SmfBinaryReader.readLe16(bytes, 50) : 0;
    final bpm = (tempoDiv >= 2000 && tempoDiv <= 12500)
        ? (500000.0 / tempoDiv).clamp(40.0, 240.0)
        : 120.0;

    const ppq = 120; // Resolusi internal standar Roland .STL (480 tick per bar 4/4)
    const ticksPerBar = ppq * 4;
    const headerSize = 58;
    const tablesEnd = headerSize + 4 * 768; // 3130 bytes

    final mainBuckets = <StyleSectionId, List<StyleMidiEvent>>{};
    final minorBuckets = <StyleSectionId, List<StyleMidiEvent>>{};
    final seventhBuckets = <StyleSectionId, List<StyleMidiEvent>>{};
    final sectionBars = <StyleSectionId, int>{};

    if (bytes.length > tablesEnd) {
      const sentinels = {
        0x0A00418C,
        0x8C0A6F4C,
        0xFFFFFFFF,
        0x004227C8,
        0x0A0074AC,
        0x0A005788,
        0x50617520,
      };

      for (var nr = 0; nr < 384; nr++) {
        final addr = SmfBinaryReader.readLe32(bytes, headerSize + nr * 4);
        if (addr == 0 || sentinels.contains(addr) || addr < tablesEnd || addr + 6 > bytes.length) {
          continue;
        }
        final part = nr ~/ 48; // 0..7
        final within = nr - part * 48;
        final chordIdx = within % 3; // 0=Major, 1=Minor, 2=7th
        final group = within ~/ 3; // 0..15
        final advanced = group > 7;
        final arr = group & 7; // 0=Intro,1=Orig,2=Var,3=Var2,4=FillOrig,5=FillVar,6=FillVar2,7=Ending

        final secId = _mapRolandSlot(arr: arr, advanced: advanced);
        final targetCh = mapRolandPartToCombiChannel(part);
        final variant = switch (chordIdx) {
          1 => StyleChordVariant.minor,
          2 => StyleChordVariant.seventh,
          _ => StyleChordVariant.major,
        };

        final declRaw = SmfBinaryReader.readLe16(bytes, headerSize + 2 * 768 + nr * 2);
        final lo = declRaw & 0xFF;
        final bars = (lo & 1) == 1 ? ((lo + 1) ~/ 2).clamp(1, 16) : 1;
        sectionBars[secId] = bars;

        // Decode 6-byte records hingga end marker (0x8F) atau batas file
        var pos = addr;
        var tick = 0;
        var guard = 0;
        while (pos + 6 <= bytes.length && guard < 1024) {
          guard++;
          final b0 = bytes[pos];
          final b1 = bytes[pos + 1];
          final b2 = bytes[pos + 2];
          final b3 = bytes[pos + 3];
          final b4 = bytes[pos + 4];
          final b5 = bytes[pos + 5];
          pos += 6;

          if (b1 == 0x8F) break; // STL_END_MARKER
          final isSpecial = (b1 & 0x80) != 0;
          tick += b0;

          if (!isSpecial) {
            final note = b2 & 0x7F;
            final vel = b3 & 0x7F;
            final gate = (b4 & 0x7F) + ((b5 & 0x7F) << 7);
            if (vel > 0) {
              final dur = gate > 0 ? gate : 60;
              final onEv = StyleMidiEvent(
                tick: tick,
                channel: targetCh,
                type: StyleEventType.noteOn,
                data1: note,
                data2: vel,
                chordVariant: variant,
              );
              final offEv = StyleMidiEvent(
                tick: tick + dur,
                channel: targetCh,
                type: StyleEventType.noteOff,
                data1: note,
                data2: 0,
                chordVariant: variant,
              );
              final bucket = switch (variant) {
                StyleChordVariant.minor => minorBuckets.putIfAbsent(secId, () => []),
                StyleChordVariant.seventh => seventhBuckets.putIfAbsent(secId, () => []),
                _ => mainBuckets.putIfAbsent(secId, () => []),
              };
              bucket..add(onEv)..add(offEv);
            }
          }
        }
      }
    }

    final sections = <StyleSectionId, StyleSectionData>{};
    for (final entry in sectionBars.entries) {
      final secId = entry.key;
      final bars = entry.value;
      sections[secId] = StyleSectionData(
        id: secId,
        bars: bars,
        lengthTicks: bars * ticksPerBar,
        events: (mainBuckets[secId] ?? [])..sort((a, b) => a.tick.compareTo(b.tick)),
        minorEvents: (minorBuckets[secId] ?? [])..sort((a, b) => a.tick.compareTo(b.tick)),
        seventhEvents: (seventhBuckets[secId] ?? [])..sort((a, b) => a.tick.compareTo(b.tick)),
      );
    }

    return UniversalStyle(
      name: rawName.isNotEmpty ? rawName : _baseName(fileName, 'Roland STL'),
      brand: StyleBrand.roland,
      sourceFormat: 'Roland Binary STL',
      ppq: ppq,
      defaultBpm: bpm,
      timeSigNumerator: 4,
      timeSigDenominator: 4,
      fillChord7Enabled: true,
      sections: sections,
    );
  }

  static StyleSectionId _mapRolandSlot({required int arr, required bool advanced}) {
    if (!advanced) {
      return switch (arr) {
        0 => StyleSectionId.intro1,
        1 => StyleSectionId.mainA,
        2 => StyleSectionId.mainB,
        3 => StyleSectionId.mainC,
        4 => StyleSectionId.fillA,
        5 => StyleSectionId.fillB,
        6 => StyleSectionId.fillC,
        7 => StyleSectionId.ending1,
        _ => StyleSectionId.mainA,
      };
    }
    return switch (arr) {
      0 => StyleSectionId.intro2,
      1 => StyleSectionId.mainC,
      2 => StyleSectionId.mainD,
      3 => StyleSectionId.mainD,
      4 => StyleSectionId.fillC,
      5 => StyleSectionId.fillD,
      6 => StyleSectionId.breakFill,
      7 => StyleSectionId.ending2,
      _ => StyleSectionId.mainC,
    };
  }

  static ({StyleSectionId section, StyleChordVariant variant})? _matchRolandMarker(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower.isEmpty) return null;

    var variant = StyleChordVariant.any;
    var base = lower;
    if (base.endsWith(' 7th') || base.endsWith(' 7') || base.endsWith('_7th')) {
      variant = StyleChordVariant.seventh;
      base = base.replaceAll(RegExp(r'[\s_]+7(th)?$'), '').trim();
    } else if (base.endsWith(' min') || base.endsWith(' minor') || base.endsWith('_min')) {
      variant = StyleChordVariant.minor;
      base = base.replaceAll(RegExp(r'[\s_]+min(or)?$'), '').trim();
    } else if (base.endsWith(' maj') || base.endsWith(' major')) {
      variant = StyleChordVariant.major;
      base = base.replaceAll(RegExp(r'[\s_]+maj(or)?$'), '').trim();
    }

    final sec = switch (base) {
      'intro' || 'intro 1' || 'basic intro' => StyleSectionId.intro1,
      'intro 2' || 'adv intro' => StyleSectionId.intro2,
      'intro 3' => StyleSectionId.intro3,
      'original' || 'basic orig' || 'orig' => StyleSectionId.mainA,
      'variation' || 'basic var' || 'var' => StyleSectionId.mainB,
      'adv orig' || 'variation 2' || 'var 2' => StyleSectionId.mainC,
      'adv var' || 'variation 3' || 'var 3' => StyleSectionId.mainD,
      'fill to orig' || 'fill->original' || 'fill orig' => StyleSectionId.fillA,
      'fill to var' || 'fill->variation' || 'fill var' => StyleSectionId.fillB,
      'adv fill orig' || 'fill->variation2' => StyleSectionId.fillC,
      'adv fill var' => StyleSectionId.fillD,
      'break' || 'break mute' => StyleSectionId.breakFill,
      'ending' || 'ending 1' || 'basic ending' => StyleSectionId.ending1,
      'ending 2' || 'adv ending' => StyleSectionId.ending2,
      'ending 3' => StyleSectionId.ending3,
      _ => null,
    };
    if (sec == null) return null;
    return (section: sec, variant: variant);
  }

  static String _baseName(String? fileName, String fallback) {
    if (fileName == null || fileName.isEmpty) return fallback;
    final last = fileName.split(RegExp(r'[/\\]')).last;
    final dot = last.lastIndexOf('.');
    return dot > 0 ? last.substring(0, dot) : last;
  }
}

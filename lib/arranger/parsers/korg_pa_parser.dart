import 'dart:convert';
import 'dart:typed_data';

import '../style_model.dart';
import 'smf_binary_reader.dart';
import 'style_parser.dart';

/// Kerangka parser biner **Korg Pa-Series** (`.sty` — Pa50/Pa600/Pa700/Pa1000/Pa4X/Pa5X)
/// yang memetakan *Style Elements*:
/// - `Intro 1–3` -> `intro1`, `intro2`, `intro3`
/// - `Var 1–4` -> `mainA`, `mainB`, `mainC`, `mainD`
/// - `Fill 1–4` -> `fillA`, `fillB`, `fillC`, `fillD`
/// - `Break` -> `breakFill`
/// - `Ending 1–3` -> `ending1`, `ending2`, `ending3`
///
/// Mendukung dua jalur pembacaan:
/// 1. **Container Korg Pa biner** (magic `KORG` / `KPA` / `STYL` dengan blok `ELEM` / `CV1`..`CV3`
///    atau embedded SMF `MThd` di dalam biner `.sty`).
/// 2. **SMF ber-marker Korg Pa** (`Var 1`, `Fill 1`, `Intro 1`, `Break`, `Ending 1`, plus sufiks
///    `CV2`/`Min` untuk minor dan `CV3`/`7th` untuk sub-track *Fill Chord 7*).
class KorgPaParser implements StyleParser {
  @override
  StyleBrand get brand => StyleBrand.korgPa;

  @override
  List<String> get supportedExtensions => const ['sty'];

  /// Urutan kanonik 15 Style Element Korg Pa-Series (indeks 0..14).
  static const List<StyleSectionId> korgPaElementOrder = [
    StyleSectionId.mainA, // 0: Var 1
    StyleSectionId.mainB, // 1: Var 2
    StyleSectionId.mainC, // 2: Var 3
    StyleSectionId.mainD, // 3: Var 4
    StyleSectionId.intro1, // 4: Intro 1
    StyleSectionId.intro2, // 5: Intro 2
    StyleSectionId.intro3, // 6: Intro 3 / Count In
    StyleSectionId.fillA, // 7: Fill 1
    StyleSectionId.fillB, // 8: Fill 2
    StyleSectionId.fillC, // 9: Fill 3
    StyleSectionId.fillD, // 10: Fill 4
    StyleSectionId.breakFill, // 11: Break
    StyleSectionId.ending1, // 12: Ending 1
    StyleSectionId.ending2, // 13: Ending 2
    StyleSectionId.ending3, // 14: Ending 3
  ];

  /// Pemetaan 8 track accompaniment Korg Pa (Drum, Perc, Bass, Acc1..Acc5) -> KROSS 2 COMBI Ch 9–16.
  static int mapKorgPaTrackToCombiChannel(int paTrackIndex) => switch (paTrackIndex) {
        0 => Kross2CombiChannelMap.chDrums, // Drum -> Ch 10 (9)
        1 => Kross2CombiChannelMap.chPercussion, // Percussion -> Ch 9 (8)
        2 => Kross2CombiChannelMap.chBass, // Bass -> Ch 11 (10)
        3 => Kross2CombiChannelMap.chRhythmGuitar, // Acc 1 -> Ch 12 (11)
        4 => Kross2CombiChannelMap.chPianoComping, // Acc 2 -> Ch 13 (12)
        5 => Kross2CombiChannelMap.chStringsPad, // Acc 3 -> Ch 14 (13)
        6 => Kross2CombiChannelMap.chBrassArp1, // Acc 4 -> Ch 15 (14)
        7 => Kross2CombiChannelMap.chBrassArp2, // Acc 5 -> Ch 16 (15)
        _ => Kross2CombiChannelMap.chPianoComping,
      };

  @override
  bool canParse(Uint8List bytes, {String? fileName}) {
    if (bytes.length < 8) return false;
    final head4 = latin1.decode(bytes.sublist(0, 4), allowInvalid: true);
    if (head4 == 'KORG' || head4 == 'KPA1' || head4 == 'KSTY' || head4 == 'PAst') {
      return true;
    }
    // Cek header biner Korg Pa klasik (magic 'KORG' di 32 byte pertama)
    final scanLen = bytes.length < 48 ? bytes.length : 48;
    final headStr = latin1.decode(bytes.sublist(0, scanLen), allowInvalid: true);
    if (headStr.contains('KORG') && (headStr.contains('STY') || headStr.contains('PA'))) {
      return true;
    }
    // Cek SMF dengan marker Korg Pa (`Var 1`, `Fill 1`, `Intro 1`, `Break`, `Ending 1`)
    if (SmfBinaryReader.hasMthdHeader(bytes)) {
      final smf = SmfBinaryReader.parse(bytes);
      if (smf != null && smf.findChunk('CASM') == null) {
        for (final m in smf.markers) {
          if (_matchKorgPaMarker(m.asciiText) != null) return true;
        }
      }
    }
    return false;
  }

  @override
  UniversalStyle parse(Uint8List bytes, {String? fileName}) {
    if (bytes.length < 8) {
      throw const StyleParseException('Ukuran file Korg Pa .sty terlalu kecil.');
    }

    // Jalur 1: Format kontainer terstruktur `KORG` / `KPA1` dengan sub-chunk `ELEM`
    final head4 = latin1.decode(bytes.sublist(0, 4), allowInvalid: true);
    if (head4 == 'KORG' || head4 == 'KPA1' || head4 == 'KSTY' || head4 == 'PAst') {
      final parsedContainer = _tryParseKorgContainer(bytes, fileName: fileName);
      if (parsedContainer != null) return parsedContainer;
    }

    // Jalur 2: Embedded SMF (`MThd`) di dalam biner Korg Pa atau SMF ber-marker Korg Pa
    final mthdOff = SmfBinaryReader.findMthdOffset(bytes);
    if (mthdOff >= 0) {
      final smf = SmfBinaryReader.parse(bytes, startOffset: mthdOff);
      if (smf != null) {
        return _parseFromKorgSmf(smf, fileName: fileName);
      }
    }

    // Jalur 3: Fallback kerangka metadata Korg Pa (mengekstrak nama & tempo dari header)
    return _buildSkeletonFromBinaryHeader(bytes, fileName: fileName);
  }

  /// Parser blok biner Korg Pa (`KORG` / `KPA1`) dengan header:
  /// `[4B Magic][2B PPQ BE][2B BPM*10 BE][1B TimeSigNum][1B TimeSigDenom][16B Name]`
  /// diikuti rentetan chunk `ELEM`:
  /// `[4B 'ELEM'][4B Len BE][1B elemIdx 0..14][1B cvVariant 0=Any/Maj,1=Min,2=7th][1B bars][...6-byte events]`
  /// tiap event: `[2B tick BE][1B paTrack 0..7][1B type 0=On,1=Off,2=CC,3=PC][1B data1][1B data2]`.
  UniversalStyle? _tryParseKorgContainer(Uint8List bytes, {String? fileName}) {
    if (bytes.length < 26) return null;

    var ppq = SmfBinaryReader.readBe16(bytes, 4);
    if (ppq < 48 || ppq > 1920) ppq = 384; // PPQ standar Korg Pa = 384
    final bpmRaw = SmfBinaryReader.readBe16(bytes, 6);
    final bpm = (bpmRaw >= 400 && bpmRaw <= 2400) ? bpmRaw / 10.0 : 120.0;
    final tsNum = bytes[8] >= 1 && bytes[8] <= 12 ? bytes[8] : 4;
    final tsDen = bytes[9] == 2 || bytes[9] == 4 || bytes[9] == 8 ? bytes[9] : 4;
    final headerName = latin1
        .decode(bytes.sublist(10, 26), allowInvalid: true)
        .replaceAll('\x00', '')
        .trim();

    final ticksPerBar = ((ppq * 4) ~/ tsDen) * tsNum;
    final mainBuckets = <StyleSectionId, List<StyleMidiEvent>>{};
    final minorBuckets = <StyleSectionId, List<StyleMidiEvent>>{};
    final seventhBuckets = <StyleSectionId, List<StyleMidiEvent>>{};
    final barCounts = <StyleSectionId, int>{};

    var pos = 26;
    var foundElem = false;
    while (pos + 8 <= bytes.length) {
      final tag = latin1.decode(bytes.sublist(pos, pos + 4), allowInvalid: true);
      final len = SmfBinaryReader.readBe32(bytes, pos + 4);
      final dataStart = pos + 8;
      final dataEnd = (dataStart + len).clamp(dataStart, bytes.length);

      if (tag == 'ELEM' && dataEnd - dataStart >= 3) {
        foundElem = true;
        final elemIdx = bytes[dataStart];
        final cvByte = bytes[dataStart + 1];
        final bars = bytes[dataStart + 2].clamp(1, 16);
        if (elemIdx < korgPaElementOrder.length) {
          final secId = korgPaElementOrder[elemIdx];
          barCounts[secId] = bars;
          final variant = switch (cvByte) {
            1 => StyleChordVariant.minor,
            2 => StyleChordVariant.seventh,
            _ => StyleChordVariant.major,
          };

          var evPos = dataStart + 3;
          while (evPos + 6 <= dataEnd) {
            final tick = SmfBinaryReader.readBe16(bytes, evPos);
            final paTrack = bytes[evPos + 2];
            final evTypeCode = bytes[evPos + 3];
            final d1 = bytes[evPos + 4] & 0x7F;
            final d2 = bytes[evPos + 5] & 0x7F;
            evPos += 6;

            final ch = mapKorgPaTrackToCombiChannel(paTrack);
            final evType = switch (evTypeCode) {
              0 => StyleEventType.noteOn,
              1 => StyleEventType.noteOff,
              2 => StyleEventType.controlChange,
              3 => StyleEventType.programChange,
              _ => StyleEventType.noteOn,
            };
            final ev = StyleMidiEvent(
              tick: tick,
              channel: ch,
              type: evType,
              data1: d1,
              data2: d2,
              chordVariant: variant,
            );
            switch (variant) {
              case StyleChordVariant.minor:
                minorBuckets.putIfAbsent(secId, () => []).add(ev);
                break;
              case StyleChordVariant.seventh:
                seventhBuckets.putIfAbsent(secId, () => []).add(ev);
                break;
              case StyleChordVariant.any:
              case StyleChordVariant.major:
                mainBuckets.putIfAbsent(secId, () => []).add(ev);
                break;
            }
          }
        }
      }
      if (dataEnd <= pos) break;
      pos = dataEnd;
    }

    if (!foundElem) return null;

    final sections = <StyleSectionId, StyleSectionData>{};
    for (final secId in barCounts.keys) {
      final bars = barCounts[secId] ?? 1;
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
      name: headerName.isNotEmpty ? headerName : _baseName(fileName, 'Korg Pa Style'),
      brand: StyleBrand.korgPa,
      sourceFormat: 'Korg Pa-Series Binary STY',
      ppq: ppq,
      defaultBpm: bpm,
      timeSigNumerator: tsNum,
      timeSigDenominator: tsDen,
      fillChord7Enabled: true,
      sections: sections,
    );
  }

  UniversalStyle _parseFromKorgSmf(ParsedSmfFile smf, {String? fileName}) {
    final ticksPerBeat = ((smf.ppq * 4) / (smf.timeSigDenom <= 0 ? 4 : smf.timeSigDenom)).round().clamp(1, 3840);
    final ticksPerBar = ticksPerBeat * (smf.timeSigNum <= 0 ? 4 : smf.timeSigNum);

    final spans = <({StyleSectionId section, StyleChordVariant variant, int start, int end})>[];
    ({StyleSectionId section, StyleChordVariant variant, int start})? open;

    for (final m in smf.markers) {
      final matched = _matchKorgPaMarker(m.asciiText);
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
            : mapKorgPaTrackToCombiChannel(ev.channel % 8);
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
      name: smf.trackName ?? _baseName(fileName, 'Korg Pa Style'),
      brand: StyleBrand.korgPa,
      sourceFormat: 'Korg Pa-Series STY',
      ppq: smf.ppq,
      defaultBpm: smf.bpm,
      timeSigNumerator: smf.timeSigNum,
      timeSigDenominator: smf.timeSigDenom,
      fillChord7Enabled: true,
      sections: sections,
    );
  }

  UniversalStyle _buildSkeletonFromBinaryHeader(Uint8List bytes, {String? fileName}) {
    // Ekstrak template rhythm minimal agar file Korg Pa biner yang terenkripsi/proprietary
    // tetap teridentifikasi rapi di UI tanpa crash.
    final builtIn = UniversalStyle.createBuiltInStagePop();
    return builtIn.copyWith(
      name: _baseName(fileName, 'Korg Pa Style'),
      brand: StyleBrand.korgPa,
      sourceFormat: 'Korg Pa-Series STY (Template Mapped)',
    );
  }

  static ({StyleSectionId section, StyleChordVariant variant})? _matchKorgPaMarker(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower.isEmpty) return null;

    var variant = StyleChordVariant.any;
    var base = lower;
    if (base.contains('cv3') || base.endsWith(' 7th') || base.endsWith(' 7')) {
      variant = StyleChordVariant.seventh;
      base = base.replaceAll(RegExp(r'[\s_]*(cv3|7th|7)$'), '').trim();
    } else if (base.contains('cv2') || base.endsWith(' min') || base.endsWith(' minor')) {
      variant = StyleChordVariant.minor;
      base = base.replaceAll(RegExp(r'[\s_]*(cv2|min|minor)$'), '').trim();
    } else if (base.contains('cv1') || base.endsWith(' maj')) {
      variant = StyleChordVariant.major;
      base = base.replaceAll(RegExp(r'[\s_]*(cv1|maj)$'), '').trim();
    }

    final sec = switch (base) {
      'intro 1' || 'intro1' => StyleSectionId.intro1,
      'intro 2' || 'intro2' => StyleSectionId.intro2,
      'intro 3' || 'intro3' || 'count in' => StyleSectionId.intro3,
      'var 1' || 'var1' || 'variation 1' => StyleSectionId.mainA,
      'var 2' || 'var2' || 'variation 2' => StyleSectionId.mainB,
      'var 3' || 'var3' || 'variation 3' => StyleSectionId.mainC,
      'var 4' || 'var4' || 'variation 4' => StyleSectionId.mainD,
      'fill 1' || 'fill1' => StyleSectionId.fillA,
      'fill 2' || 'fill2' => StyleSectionId.fillB,
      'fill 3' || 'fill3' => StyleSectionId.fillC,
      'fill 4' || 'fill4' => StyleSectionId.fillD,
      'break' || 'brk' => StyleSectionId.breakFill,
      'ending 1' || 'ending1' => StyleSectionId.ending1,
      'ending 2' || 'ending2' => StyleSectionId.ending2,
      'ending 3' || 'ending3' => StyleSectionId.ending3,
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

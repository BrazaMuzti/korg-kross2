import 'dart:convert';
import 'dart:typed_data';

import '../style_model.dart';
import 'smf_binary_reader.dart';
import 'style_parser.dart';

/// Parser resmi **Yamaha SFF1 / SFF2** (`.sty`, `.prs`, `.sst`, `.fps`, `.bcs`),
/// diadaptasi dari spesifikasi `sra/src/libsracore/sty.c`:
/// - Membaca `MThd`, `MTrk`, chunk `CASM` (`CSEG` -> `Sdec`, `Ctab`, `Ctb2`),
///   dan Meta Marker bagian (`Intro A–C`, `Main A–D`, `Fill In AA–DD`, `Fill In BA`, `Ending A–C`).
/// - Memetakan channel accompaniment Yamaha (Ch 9–16 / 0-based `8..15`) ke
///   Korg KROSS 2 COMBI Ch 9–16 dan menjaga Ch 1–3 tangan kanan tetap bebas.
class YamahaSffParser implements StyleParser {
  @override
  StyleBrand get brand => StyleBrand.yamahaSff;

  @override
  List<String> get supportedExtensions => const ['sty', 'prs', 'sst', 'fps', 'bcs'];

  static const Set<String> _yamahaExts = {'sty', 'prs', 'sst', 'fps', 'bcs'};

  @override
  bool canParse(Uint8List bytes, {String? fileName}) {
    if (!SmfBinaryReader.hasMthdHeader(bytes)) return false;
    final smf = SmfBinaryReader.parse(bytes);
    if (smf == null) return false;

    // Deteksi kuat: memiliki chunk CASM atau marker SFF1/SFF2/SInt/Main A/Fill In AA
    if (smf.findChunk('CASM') != null) return true;
    for (final m in smf.metaEvents) {
      if (m.metaType != 0x06) continue;
      final txt = m.asciiText;
      if (txt == 'SFF1' ||
          txt == 'SFF2' ||
          txt == 'SInt' ||
          _matchYamahaMarker(txt) != null) {
        return true;
      }
    }

    // Cek ekstensi Yamaha spesifik (.prs/.sst/.fps/.bcs)
    if (fileName != null) {
      final ext = fileName.split('.').last.toLowerCase();
      if (_yamahaExts.contains(ext) && ext != 'sty') return true;
    }
    return false;
  }

  @override
  UniversalStyle parse(Uint8List bytes, {String? fileName}) {
    final smf = SmfBinaryReader.parse(bytes);
    if (smf == null) {
      throw const StyleParseException('Header MThd tidak valid untuk file Yamaha SFF.');
    }

    bool isSff2 = false;
    final markerSpans = <({StyleSectionId section, StyleChordVariant variant, int startTick, int endTick})>[];
    int? setupEndTick;

    // 1. Pindai Meta Marker (`0x06`) untuk menentukan batas setiap section
    final rawMarkers = smf.metaEvents.where((m) => m.metaType == 0x06).toList();
    ({StyleSectionId section, StyleChordVariant variant, int startTick})? openSpan;

    for (final m in rawMarkers) {
      final text = m.asciiText;
      if (text == 'SFF1') {
        isSff2 = false;
        continue;
      }
      if (text == 'SFF2') {
        isSff2 = true;
        continue;
      }
      if (text == 'SInt') {
        continue;
      }

      final matched = _matchYamahaMarker(text);
      if (matched != null) {
        if (openSpan != null) {
          markerSpans.add((
            section: openSpan.section,
            variant: openSpan.variant,
            startTick: openSpan.startTick,
            endTick: m.absTick,
          ));
        }
        setupEndTick ??= m.absTick;
        openSpan = (section: matched.section, variant: matched.variant, startTick: m.absTick);
      } else if (openSpan != null && text.isNotEmpty) {
        // Marker lain (mis. Ending D / Intro D) menutup section yang terbuka
        markerSpans.add((
          section: openSpan.section,
          variant: openSpan.variant,
          startTick: openSpan.startTick,
          endTick: m.absTick,
        ));
        openSpan = null;
      }
    }
    if (openSpan != null) {
      markerSpans.add((
        section: openSpan.section,
        variant: openSpan.variant,
        startTick: openSpan.startTick,
        endTick: smf.totalTicks,
      ));
    }

    // 2. Parse chunk CASM (channel remap, sourceRoot, NTR, HighKey, note limits)
    final casmChunk = smf.findChunk('CASM');
    final casmBySection = <StyleSectionId, Map<int, ChannelTranspositionConfig>>{};
    if (casmChunk != null) {
      _parseCasmChunk(casmChunk.data, casmBySection);
    }

    final ticksPerBeat = ((smf.ppq * 4) / (smf.timeSigDenom <= 0 ? 4 : smf.timeSigDenom)).round().clamp(1, 3840);
    final ticksPerBar = ticksPerBeat * (smf.timeSigNum <= 0 ? 4 : smf.timeSigNum);

    // 3. Setup events sebelum marker pertama (hanya Ch 9–16 / 0-based 8..15)
    final setupLimit = setupEndTick ?? 0;
    final setupEvents = <StyleMidiEvent>[];
    for (final ev in smf.channelEvents) {
      if (ev.absTick >= setupLimit) break;
      if (ev.type == StyleEventType.noteOn || ev.type == StyleEventType.noteOff) continue;
      if (!Kross2CombiChannelMap.isAccompanimentChannel(ev.channel)) continue;
      setupEvents.add(StyleMidiEvent(
        tick: 0,
        channel: ev.channel,
        type: ev.type,
        data1: ev.data1,
        data2: ev.data2,
      ));
    }

    // 4. Kelompokkan event per section & varian akor (termasuk sub-track Fill Chord 7)
    final mainBuckets = <StyleSectionId, List<StyleMidiEvent>>{};
    final minorBuckets = <StyleSectionId, List<StyleMidiEvent>>{};
    final seventhBuckets = <StyleSectionId, List<StyleMidiEvent>>{};
    final spanBounds = <StyleSectionId, ({int start, int end})>{};

    for (final span in markerSpans) {
      final secCasm = casmBySection[span.section] ?? const <int, ChannelTranspositionConfig>{};
      spanBounds.putIfAbsent(span.section, () => (start: span.startTick, end: span.endTick));

      for (final ev in smf.channelEvents) {
        if (ev.absTick < span.startTick || ev.absTick >= span.endTick) continue;
        final cfg = secCasm[ev.channel];
        final targetCh = cfg?.targetChannel ?? ev.channel;
        // Lindungi Ch 1–3 (melodi tangan kanan) dan hanya teruskan Ch 9–16 (COMBI accompaniment)
        if (!Kross2CombiChannelMap.isAccompanimentChannel(targetCh)) continue;

        final relTick = ev.absTick - span.startTick;
        final mapped = StyleMidiEvent(
          tick: relTick,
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

    // 5. Bangun peta 15 section yang ter-quantize ke kelipatan bar
    final sections = <StyleSectionId, StyleSectionData>{};
    for (final entry in spanBounds.entries) {
      final secId = entry.key;
      final bounds = entry.value;
      final cfgByTarget = <int, ChannelTranspositionConfig>{};
      final rawCasm = casmBySection[secId];
      if (rawCasm != null) {
        for (final cfg in rawCasm.values) {
          if (Kross2CombiChannelMap.isAccompanimentChannel(cfg.targetChannel)) {
            cfgByTarget[cfg.targetChannel] = cfg;
          }
        }
      }
      sections[secId] = SmfBinaryReader.buildQuantizedSection(
        id: secId,
        startTick: bounds.start,
        endTick: bounds.end,
        ticksPerBar: ticksPerBar,
        events: mainBuckets[secId] ?? const [],
        minorEvents: minorBuckets[secId] ?? const [],
        seventhEvents: seventhBuckets[secId] ?? const [],
        channelConfigs: cfgByTarget,
      );
    }

    final cleanName = _resolveStyleName(smf.trackName, fileName);
    return UniversalStyle(
      name: cleanName,
      brand: StyleBrand.yamahaSff,
      sourceFormat: isSff2 ? 'Yamaha SFF2' : 'Yamaha SFF1',
      ppq: smf.ppq,
      defaultBpm: smf.bpm,
      timeSigNumerator: smf.timeSigNum,
      timeSigDenominator: smf.timeSigDenom,
      fillChord7Enabled: true,
      setupEvents: setupEvents,
      sections: sections,
    );
  }

  /// Pemetaan marker standar Yamaha SFF1/SFF2 ke 15 [StyleSectionId].
  static ({StyleSectionId section, StyleChordVariant variant})? _matchYamahaMarker(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();

    var variant = StyleChordVariant.any;
    var base = lower;
    if (base.endsWith(' 7th') || base.endsWith('_7th') || base.endsWith(' 7') || base.endsWith('_7')) {
      variant = StyleChordVariant.seventh;
      base = base.replaceAll(RegExp(r'[\s_]+7(th)?$'), '').trim();
    } else if (base.endsWith(' min') || base.endsWith(' minor') || base.endsWith('_min')) {
      variant = StyleChordVariant.minor;
      base = base.replaceAll(RegExp(r'[\s_]+min(or)?$'), '').trim();
    }

    final section = switch (base) {
      'intro a' || 'intro 1' => StyleSectionId.intro1,
      'intro b' || 'intro 2' => StyleSectionId.intro2,
      'intro c' || 'intro 3' => StyleSectionId.intro3,
      'main a' => StyleSectionId.mainA,
      'main b' => StyleSectionId.mainB,
      'main c' => StyleSectionId.mainC,
      'main d' => StyleSectionId.mainD,
      'fill in aa' || 'fill a' => StyleSectionId.fillA,
      'fill in bb' || 'fill b' => StyleSectionId.fillB,
      'fill in cc' || 'fill c' => StyleSectionId.fillC,
      'fill in dd' || 'fill d' => StyleSectionId.fillD,
      'fill in ba' || 'fill in ab' || 'break' => StyleSectionId.breakFill,
      'ending a' || 'ending 1' => StyleSectionId.ending1,
      'ending b' || 'ending 2' => StyleSectionId.ending2,
      'ending c' || 'ending 3' => StyleSectionId.ending3,
      _ => null,
    };
    if (section == null) return null;
    return (section: section, variant: variant);
  }

  /// Parser chunk `CASM` -> `CSEG` -> `Sdec` / `Ctab` / `Ctb2`.
  static void _parseCasmChunk(
    Uint8List data,
    Map<StyleSectionId, Map<int, ChannelTranspositionConfig>> outBySection,
  ) {
    var pos = 0;
    while (pos + 8 <= data.length) {
      final id = latin1.decode(data.sublist(pos, pos + 4), allowInvalid: true);
      final len = SmfBinaryReader.readBe32(data, pos + 4);
      final innerStart = pos + 8;
      final innerEnd = (innerStart + len).clamp(innerStart, data.length);
      if (id == 'CSEG') {
        _parseCseg(Uint8List.sublistView(data, innerStart, innerEnd), outBySection);
      }
      if (innerEnd <= pos) break;
      pos = innerEnd;
    }
  }

  static void _parseCseg(
    Uint8List data,
    Map<StyleSectionId, Map<int, ChannelTranspositionConfig>> outBySection,
  ) {
    var pos = 0;
    final targetSections = <StyleSectionId>{};

    while (pos + 8 <= data.length) {
      final id = latin1.decode(data.sublist(pos, pos + 4), allowInvalid: true);
      final len = SmfBinaryReader.readBe32(data, pos + 4);
      final start = pos + 8;
      final end = (start + len).clamp(start, data.length);
      final inner = Uint8List.sublistView(data, start, end);

      if (id == 'Sdec') {
        final txt = latin1.decode(inner, allowInvalid: true);
        for (final part in txt.split(',')) {
          final m = _matchYamahaMarker(part);
          if (m != null) targetSections.add(m.section);
        }
      } else if ((id == 'Ctab' || id == 'Ctb2') && inner.length >= 10) {
        final isCtb2 = id == 'Ctb2';
        final srcCh = inner[0] & 0x0F;
        final label = latin1.decode(inner.sublist(1, 9), allowInvalid: true).trim();
        final destCh = inner[9] & 0x0F;
        final sourceRoot = inner.length >= 19 ? (inner[18] % 12) : 0;
        final sourceChordType = inner.length >= 20 ? inner[19] : 0;
        final sourceIsMinor = sourceChordType == 0x08 || sourceChordType == 0x0A || sourceChordType == 0x0B;

        NoteTranspositionRule ntr = Kross2CombiChannelMap.isNonTransposedChannel(destCh)
            ? NoteTranspositionRule.bypass
            : NoteTranspositionRule.rootTrans;
        int highKey = Kross2CombiChannelMap.isBassChannel(destCh) ? 3 : 7;
        int noteLow = 0;
        int noteHigh = 127;

        final nttOffset = isCtb2 && inner.length >= 34
            ? 28 // range_mid pada Ctb2 (Table 15)
            : (!isCtb2 && inner.length >= 26 ? 20 : -1);
        if (nttOffset >= 0 && nttOffset + 5 < inner.length) {
          final rawNtr = inner[nttOffset];
          ntr = switch (rawNtr & 0x03) {
            0 => NoteTranspositionRule.rootTrans,
            1 => NoteTranspositionRule.rootFixed,
            2 => NoteTranspositionRule.guitar,
            _ => NoteTranspositionRule.rootTrans,
          };
          if (Kross2CombiChannelMap.isNonTransposedChannel(destCh)) {
            ntr = NoteTranspositionRule.bypass;
          }
          highKey = inner[nttOffset + 2] % 12;
          noteLow = inner[nttOffset + 3] & 0x7F;
          noteHigh = inner[nttOffset + 4] & 0x7F;
        }

        final cfg = ChannelTranspositionConfig(
          sourceChannel: srcCh,
          targetChannel: destCh,
          sourceRoot: sourceRoot,
          sourceChordIsMinor: sourceIsMinor,
          ntr: ntr,
          highKey: highKey,
          noteLowLimit: noteLow <= noteHigh ? noteLow : 0,
          noteHighLimit: noteLow <= noteHigh ? noteHigh : 127,
          label: label.isNotEmpty ? label : Kross2CombiChannelMap.roleLabel(destCh),
        );

        final destinations = targetSections.isEmpty ? StyleSectionId.values : targetSections;
        for (final sec in destinations) {
          outBySection.putIfAbsent(sec, () => {})[srcCh] = cfg;
        }
      }

      if (end <= pos) break;
      pos = end;
    }
  }

  static String _resolveStyleName(String? trackName, String? fileName) {
    if (trackName != null && trackName.isNotEmpty && trackName != 'SFF1' && trackName != 'SFF2') {
      return trackName;
    }
    if (fileName != null && fileName.isNotEmpty) {
      final base = fileName.split(RegExp(r'[/\\]')).last;
      final dot = base.lastIndexOf('.');
      return dot > 0 ? base.substring(0, dot) : base;
    }
    return 'Yamaha Style';
  }
}

import 'dart:typed_data';

import '../style_model.dart';
import 'smf_binary_reader.dart';
import 'style_parser.dart';

/// Parser cadangan untuk file Standard MIDI File (`.mid`, `.midi`, `.smf`) biasa.
///
/// Jika file `.mid` tidak memiliki marker style khusus, seluruh pattern accompaniment
/// dipetakan ke `mainA` (ter-quantize ke kelipatan bar) dengan routing aman ke
/// Korg KROSS 2 COMBI Ch 9–16 (Ch 1–3 melodi tangan kanan tidak pernah disentuh).
class SmfFallbackParser implements StyleParser {
  @override
  StyleBrand get brand => StyleBrand.smfFallback;

  @override
  List<String> get supportedExtensions => const ['mid', 'midi', 'smf'];

  @override
  bool canParse(Uint8List bytes, {String? fileName}) =>
      SmfBinaryReader.hasMthdHeader(bytes);

  @override
  UniversalStyle parse(Uint8List bytes, {String? fileName}) {
    final smf = SmfBinaryReader.parse(bytes);
    if (smf == null) {
      throw const StyleParseException('File bukan Standard MIDI File (MThd) yang valid.');
    }

    final ticksPerBeat =
        ((smf.ppq * 4) / (smf.timeSigDenom <= 0 ? 4 : smf.timeSigDenom)).round().clamp(1, 3840);
    final ticksPerBar = ticksPerBeat * (smf.timeSigNum <= 0 ? 4 : smf.timeSigNum);

    // Remap channel MIDI ke Ch 9–16 COMBI:
    // - Ch 9 & 10 (8 & 9) tetap sebagai Percussion & Drums
    // - Ch 11..16 (10..15) tetap sebagai Bass & Accompaniment
    // - Ch 1..8 (0..7) dari file .mid generik dipetakan ke Ch 11..16 agar Ch 1..3 user tetap bebas!
    int remapToCombi(int srcCh) {
      if (Kross2CombiChannelMap.isAccompanimentChannel(srcCh)) return srcCh;
      return Kross2CombiChannelMap.chBass + (srcCh % 6); // 10..15 (Ch 11..16)
    }

    final events = <StyleMidiEvent>[];
    for (final ev in smf.channelEvents) {
      events.add(StyleMidiEvent(
        tick: ev.absTick,
        channel: remapToCombi(ev.channel),
        type: ev.type,
        data1: ev.data1,
        data2: ev.data2,
      ));
    }

    final endTick = smf.totalTicks > 0 ? smf.totalTicks : ticksPerBar;
    final mainSection = SmfBinaryReader.buildQuantizedSection(
      id: StyleSectionId.mainA,
      startTick: 0,
      endTick: endTick,
      ticksPerBar: ticksPerBar,
      events: events,
    );

    return UniversalStyle(
      name: smf.trackName ?? _baseName(fileName, 'MIDI Pattern'),
      brand: StyleBrand.smfFallback,
      sourceFormat: 'Standard MIDI (SMF Fallback)',
      ppq: smf.ppq,
      defaultBpm: smf.bpm,
      timeSigNumerator: smf.timeSigNum,
      timeSigDenominator: smf.timeSigDenom,
      fillChord7Enabled: true,
      sections: {
        StyleSectionId.mainA: mainSection,
      },
    );
  }

  static String _baseName(String? fileName, String fallback) {
    if (fileName == null || fileName.isEmpty) return fallback;
    final last = fileName.split(RegExp(r'[/\\]')).last;
    final dot = last.lastIndexOf('.');
    return dot > 0 ? last.substring(0, dot) : last;
  }
}

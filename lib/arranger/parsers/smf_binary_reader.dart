import 'dart:convert';
import 'dart:typed_data';

import '../style_model.dart';

/// Event meta SMF yang relevan untuk parser Style (Marker, Tempo, Time Signature, Track Name).
class SmfMetaEvent {
  final int absTick;
  final int metaType;
  final Uint8List data;

  const SmfMetaEvent({
    required this.absTick,
    required this.metaType,
    required this.data,
  });

  String get asciiText => latin1.decode(data, allowInvalid: true).trim();
}

/// Event channel MIDI mentah dari `MTrk` sebelum pemetaan section/channel.
class SmfChannelEvent {
  final int absTick;
  final int channel; // 0..15
  final StyleEventType type;
  final int data1;
  final int data2;

  const SmfChannelEvent({
    required this.absTick,
    required this.channel,
    required this.type,
    required this.data1,
    required this.data2,
  });
}

/// Chunk tambahan non-`MTrk` di level teratas file (mis. `CASM`, `OTSc`, `FNRP`, `MHhd`).
class SmfExtraChunk {
  final String fourCc;
  final Uint8List data;

  const SmfExtraChunk({required this.fourCc, required this.data});
}

/// Hasil decode Standard MIDI File (`MThd` + semua `MTrk` + chunk ekstra).
class ParsedSmfFile {
  final int format;
  final int numTracks;
  final int ppq;
  final String? trackName;
  final double bpm;
  final int timeSigNum;
  final int timeSigDenom;
  final int totalTicks;
  final List<SmfMetaEvent> metaEvents;
  final List<SmfChannelEvent> channelEvents;
  final List<SmfExtraChunk> extraChunks;

  const ParsedSmfFile({
    required this.format,
    required this.numTracks,
    required this.ppq,
    required this.trackName,
    required this.bpm,
    required this.timeSigNum,
    required this.timeSigDenom,
    required this.totalTicks,
    required this.metaEvents,
    required this.channelEvents,
    required this.extraChunks,
  });

  SmfExtraChunk? findChunk(String fourCc) {
    for (final c in extraChunks) {
      if (c.fourCc == fourCc) return c;
    }
    return null;
  }

  List<SmfMetaEvent> get markers =>
      metaEvents.where((m) => m.metaType == 0x06 || m.metaType == 0x01 || m.metaType == 0x07).toList();
}

/// Decoder SMF biner murni Dart (tanpa dependensi eksternal) dengan dukungan:
/// - `MThd` + multi-`MTrk`
/// - Variable-Length Quantity (VLQ) delta time
/// - Running Status
/// - Meta Events (`0x03` Track Name, `0x06` Marker, `0x51` Set Tempo, `0x58` Time Signature)
/// - Chunk kustom seperti `CASM` pada file Yamaha SFF1/SFF2.
class SmfBinaryReader {
  SmfBinaryReader._();

  static bool hasMthdHeader(Uint8List bytes, [int offset = 0]) {
    if (offset < 0 || offset + 14 > bytes.length) return false;
    return bytes[offset] == 0x4D && // M
        bytes[offset + 1] == 0x54 && // T
        bytes[offset + 2] == 0x68 && // h
        bytes[offset + 3] == 0x64; // d
  }

  static int readBe16(Uint8List b, int off) => ((b[off] & 0xFF) << 8) | (b[off + 1] & 0xFF);

  static int readBe32(Uint8List b, int off) =>
      ((b[off] & 0xFF) << 24) |
      ((b[off + 1] & 0xFF) << 16) |
      ((b[off + 2] & 0xFF) << 8) |
      (b[off + 3] & 0xFF);

  static int readLe16(Uint8List b, int off) => (b[off] & 0xFF) | ((b[off + 1] & 0xFF) << 8);

  static int readLe32(Uint8List b, int off) =>
      (b[off] & 0xFF) |
      ((b[off + 1] & 0xFF) << 8) |
      ((b[off + 2] & 0xFF) << 16) |
      ((b[off + 3] & 0xFF) << 24);

  /// Mencari offset pertama header `MThd` di dalam biner (berguna jika dibungkus container).
  static int findMthdOffset(Uint8List bytes) {
    for (var i = 0; i + 14 <= bytes.length; i++) {
      if (hasMthdHeader(bytes, i)) return i;
    }
    return -1;
  }

  /// Parse biner SMF mulai dari [startOffset] (default `0`).
  static ParsedSmfFile? parse(Uint8List bytes, {int startOffset = 0}) {
    if (!hasMthdHeader(bytes, startOffset)) return null;

    final hdrLen = readBe32(bytes, startOffset + 4);
    if (hdrLen < 6 || startOffset + 8 + hdrLen > bytes.length) return null;

    final format = readBe16(bytes, startOffset + 8);
    final numTracks = readBe16(bytes, startOffset + 10);
    final division = readBe16(bytes, startOffset + 12);
    final ppq = (division & 0x8000) == 0 && division > 0 ? division : 480;

    final metaEvents = <SmfMetaEvent>[];
    final channelEvents = <SmfChannelEvent>[];
    final extraChunks = <SmfExtraChunk>[];

    String? trackName;
    double bpm = 120.0;
    bool hasTempo = false;
    int timeSigNum = 4;
    int timeSigDenom = 4;
    bool hasTimeSig = false;
    int maxTick = 0;

    var pos = startOffset + 8 + hdrLen;
    while (pos + 8 <= bytes.length) {
      final fourCc = latin1.decode(bytes.sublist(pos, pos + 4), allowInvalid: true);
      final chunkLen = readBe32(bytes, pos + 4);
      final dataStart = pos + 8;
      final dataEnd = (dataStart + chunkLen).clamp(dataStart, bytes.length);

      if (fourCc == 'MTrk') {
        final trkMax = _parseTrack(
          bytes,
          dataStart,
          dataEnd,
          metaEvents: metaEvents,
          channelEvents: channelEvents,
          onTrackName: (n) => trackName ??= n,
          onTempo: (b) {
            if (!hasTempo) {
              bpm = b;
              hasTempo = true;
            }
          },
          onTimeSig: (numerator, denom) {
            if (!hasTimeSig) {
              timeSigNum = numerator;
              timeSigDenom = denom;
              hasTimeSig = true;
            }
          },
        );
        if (trkMax > maxTick) maxTick = trkMax;
      } else {
        extraChunks.add(
          SmfExtraChunk(
            fourCc: fourCc,
            data: Uint8List.sublistView(bytes, dataStart, dataEnd),
          ),
        );
      }

      if (dataEnd <= pos) break;
      pos = dataEnd;
    }

    metaEvents.sort((a, b) => a.absTick.compareTo(b.absTick));
    channelEvents.sort((a, b) => a.absTick.compareTo(b.absTick));

    return ParsedSmfFile(
      format: format,
      numTracks: numTracks,
      ppq: ppq,
      trackName: trackName,
      bpm: bpm,
      timeSigNum: timeSigNum,
      timeSigDenom: timeSigDenom,
      totalTicks: maxTick,
      metaEvents: metaEvents,
      channelEvents: channelEvents,
      extraChunks: extraChunks,
    );
  }

  static ({int value, int nextPos}) _readVlq(Uint8List b, int pos, int end) {
    var value = 0;
    var count = 0;
    while (pos < end && count < 4) {
      final byte = b[pos++];
      value = (value << 7) | (byte & 0x7F);
      count++;
      if ((byte & 0x80) == 0) break;
    }
    return (value: value, nextPos: pos);
  }

  static int _parseTrack(
    Uint8List bytes,
    int start,
    int end, {
    required List<SmfMetaEvent> metaEvents,
    required List<SmfChannelEvent> channelEvents,
    required void Function(String name) onTrackName,
    required void Function(double bpm) onTempo,
    required void Function(int numerator, int denom) onTimeSig,
  }) {
    var pos = start;
    var absTick = 0;
    var runningStatus = 0;

    while (pos < end) {
      final vlq = _readVlq(bytes, pos, end);
      absTick += vlq.value;
      pos = vlq.nextPos;
      if (pos >= end) break;

      var status = bytes[pos];
      if ((status & 0x80) != 0) {
        pos++;
        if (status < 0xF0) {
          runningStatus = status;
        }
      } else {
        if (runningStatus == 0) break;
        status = runningStatus;
      }

      if (status == 0xFF) {
        if (pos >= end) break;
        final metaType = bytes[pos++];
        final lenVlq = _readVlq(bytes, pos, end);
        pos = lenVlq.nextPos;
        final metaEnd = (pos + lenVlq.value).clamp(pos, end);
        final payload = Uint8List.sublistView(bytes, pos, metaEnd);
        pos = metaEnd;

        metaEvents.add(SmfMetaEvent(absTick: absTick, metaType: metaType, data: payload));

        if (metaType == 0x03 && payload.isNotEmpty) {
          final text = latin1.decode(payload, allowInvalid: true).trim();
          if (text.isNotEmpty) onTrackName(text);
        } else if (metaType == 0x51 && payload.length == 3) {
          final usPerQuarter = ((payload[0] << 16) | (payload[1] << 8) | payload[2]);
          if (usPerQuarter > 0) {
            onTempo((60000000.0 / usPerQuarter).clamp(40.0, 240.0));
          }
        } else if (metaType == 0x58 && payload.length >= 2) {
          final numerator = payload[0].clamp(1, 16);
          final denom = 1 << (payload[1].clamp(0, 4));
          onTimeSig(numerator, denom);
        } else if (metaType == 0x2F) {
          break; // End of track
        }
      } else if (status == 0xF0 || status == 0xF7) {
        final lenVlq = _readVlq(bytes, pos, end);
        pos = (lenVlq.nextPos + lenVlq.value).clamp(lenVlq.nextPos, end);
      } else {
        final msgType = status & 0xF0;
        final ch = status & 0x0F;
        if (msgType == 0xC0 || msgType == 0xD0) {
          if (pos >= end) break;
          final d1 = bytes[pos++] & 0x7F;
          if (msgType == 0xC0) {
            channelEvents.add(SmfChannelEvent(
              absTick: absTick,
              channel: ch,
              type: StyleEventType.programChange,
              data1: d1,
              data2: 0,
            ));
          }
        } else if (msgType == 0x80 || msgType == 0x90 || msgType == 0xA0 || msgType == 0xB0 || msgType == 0xE0) {
          if (pos + 1 >= end) break;
          final d1 = bytes[pos++] & 0x7F;
          final d2 = bytes[pos++] & 0x7F;
          if (msgType == 0x80) {
            channelEvents.add(SmfChannelEvent(
              absTick: absTick,
              channel: ch,
              type: StyleEventType.noteOff,
              data1: d1,
              data2: d2,
            ));
          } else if (msgType == 0x90) {
            channelEvents.add(SmfChannelEvent(
              absTick: absTick,
              channel: ch,
              type: d2 > 0 ? StyleEventType.noteOn : StyleEventType.noteOff,
              data1: d1,
              data2: d2,
            ));
          } else if (msgType == 0xB0) {
            channelEvents.add(SmfChannelEvent(
              absTick: absTick,
              channel: ch,
              type: StyleEventType.controlChange,
              data1: d1,
              data2: d2,
            ));
          } else if (msgType == 0xE0) {
            channelEvents.add(SmfChannelEvent(
              absTick: absTick,
              channel: ch,
              type: StyleEventType.pitchBend,
              data1: d1,
              data2: d2,
            ));
          }
        }
      }
    }
    return absTick;
  }

  /// Helper membangun [StyleSectionData] yang ter-quantize ke kelipatan bar penuh.
  static StyleSectionData buildQuantizedSection({
    required StyleSectionId id,
    required int startTick,
    required int endTick,
    required int ticksPerBar,
    required List<StyleMidiEvent> events,
    List<StyleMidiEvent> minorEvents = const [],
    List<StyleMidiEvent> seventhEvents = const [],
    Map<int, ChannelTranspositionConfig> channelConfigs = const {},
  }) {
    final safeBar = ticksPerBar <= 0 ? 1920 : ticksPerBar;
    final rawSpan = (endTick - startTick).clamp(safeBar, safeBar * 32);
    final bars = ((rawSpan + (safeBar ~/ 2)) ~/ safeBar).clamp(1, 32);
    final lengthTicks = bars * safeBar;

    final sortedMain = List<StyleMidiEvent>.from(events)..sort((a, b) => a.tick.compareTo(b.tick));
    final sortedMinor = List<StyleMidiEvent>.from(minorEvents)..sort((a, b) => a.tick.compareTo(b.tick));
    final sortedSeventh = List<StyleMidiEvent>.from(seventhEvents)..sort((a, b) => a.tick.compareTo(b.tick));

    return StyleSectionData(
      id: id,
      lengthTicks: lengthTicks,
      bars: bars,
      events: sortedMain,
      minorEvents: sortedMinor,
      seventhEvents: sortedSeventh,
      channelConfigs: channelConfigs,
    );
  }
}

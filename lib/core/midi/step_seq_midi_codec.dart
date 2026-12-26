import 'dart:math' as math;
import 'dart:typed_data';

import '../../state/step_sequencer_models.dart';

class StepSeqMidiImportResult {
  final int importedNotes;
  final double? detectedBpm;
  final int maxStepIndex;

  const StepSeqMidiImportResult({
    required this.importedNotes,
    this.detectedBpm,
    required this.maxStepIndex,
  });
}

/// Encoder & Decoder Standard MIDI File (`.mid` SMF Format 0 / 1) untuk pola Step Sequencer `12 × 64`.
class StepSeqMidiCodec {
  StepSeqMidiCodec._();

  static const int defaultPpq = 480;

  /// Ekspor grid aktif `12 × 64` ke byte Standard MIDI File (`.mid`, SMF Format 0, 480 PPQ).
  static Uint8List encode(
    StepSeqData data, {
    double bpm = 120.0,
    int midiChannelZeroBased = 9,
    String trackName = 'Kross2 StepSeq',
  }) {
    final ch = midiChannelZeroBased & 0x0F;
    final denom = StepSeqCatalog.resolutionDenominator(data.resolution);
    final baseStepTicks = math.max(10, (defaultPpq * 4) ~/ denom);
    final swingFrac = (data.swing.clamp(-100, 100) / 100.0) * 0.33;
    final gateTicks = math.max(12, (baseStepTicks * 7) ~/ 10);
    final stepCount = data.activeStepCount.clamp(1, 64);
    final anySolo = data.tones.any((t) => t.solo);

    final events = <({int tick, int order, List<int> bytes})>[];

    // Meta Track Name (tick 0)
    final nameBytes = trackName.codeUnits.where((c) => c >= 32 && c <= 126).toList();
    events.add((tick: 0, order: 0, bytes: [0xFF, 0x03, ..._vlq(nameBytes.length), ...nameBytes]));

    // Meta Set Tempo (microseconds per quarter note)
    final mpqn = (60000000.0 / bpm.clamp(40.0, 300.0)).round().clamp(100000, 2000000);
    events.add((
      tick: 0,
      order: 1,
      bytes: [0xFF, 0x51, 0x03, (mpqn >> 16) & 0xFF, (mpqn >> 8) & 0xFF, mpqn & 0xFF],
    ));

    // Kumpulkan Note On & Note Off untuk seluruh step aktif
    final grid = data.activeGrid;
    int runningTick = 0;
    for (int s = 0; s < stepCount; s++) {
      final stepLenTicks = math.max(
        10,
        (baseStepTicks * (s.isEven ? (1.0 + swingFrac) : (1.0 - swingFrac))).round(),
      );
      for (int t = 0; t < 12; t++) {
        final tone = data.tones[t];
        if (tone.muted) continue;
        if (anySolo && !tone.solo) continue;
        final rawVel = grid[t][s];
        if (rawVel <= 0) continue;

        final vel = rawVel.clamp(1, 127);
        final note = StepSeqCatalog.noteForInstrumentLabel(tone.instrumentLabel).clamp(0, 127);
        events.add((tick: runningTick, order: 2, bytes: [0x90 | ch, note, vel]));
        events.add((tick: runningTick + math.min(gateTicks, stepLenTicks - 1), order: 1, bytes: [0x80 | ch, note, 0x00]));
      }
      runningTick += stepLenTicks;
    }

    // Urutkan kronologis (tick ascending, Note Off sebelum Note On pada tick yang sama)
    events.sort((a, b) {
      final tc = a.tick.compareTo(b.tick);
      if (tc != 0) return tc;
      return a.order.compareTo(b.order);
    });

    final trackBuf = BytesBuilder(copy: false);
    int lastTick = 0;
    for (final ev in events) {
      final delta = math.max(0, ev.tick - lastTick);
      lastTick = ev.tick;
      trackBuf.add(_vlq(delta));
      trackBuf.add(ev.bytes);
    }
    // End of Track
    final tailDelta = math.max(0, runningTick - lastTick);
    trackBuf.add(_vlq(tailDelta));
    trackBuf.add(const [0xFF, 0x2F, 0x00]);
    final trackBytes = trackBuf.toBytes();

    final out = BytesBuilder(copy: false);
    // MThd Header: Format 0, 1 track, PPQ = 480
    out.add(const [0x4D, 0x54, 0x68, 0x64]); // 'MThd'
    out.add(_u32(6));
    out.add(_u16(0)); // Format 0
    out.add(_u16(1)); // 1 track
    out.add(_u16(defaultPpq));
    // MTrk Chunk
    out.add(const [0x4D, 0x54, 0x72, 0x6B]); // 'MTrk'
    out.add(_u32(trackBytes.length));
    out.add(trackBytes);
    return out.toBytes();
  }

  /// Impor Standard MIDI File (`.mid` SMF Format 0 / 1) ke dalam grid aktif `12 × 64`.
  static StepSeqMidiImportResult decodeInto(Uint8List bytes, StepSeqData data) {
    if (bytes.length < 14 ||
        bytes[0] != 0x4D ||
        bytes[1] != 0x54 ||
        bytes[2] != 0x68 ||
        bytes[3] != 0x64) {
      throw const FormatException('File MIDI tidak valid (header MThd tidak ditemukan)');
    }

    final headerLen = _readU32(bytes, 4);
    final trackCount = _readU16(bytes, 10);
    final rawDivision = _readU16(bytes, 12);
    final ppq = (rawDivision & 0x8000) == 0 ? math.max(1, rawDivision) : defaultPpq;

    final denom = StepSeqCatalog.resolutionDenominator(data.resolution);
    final ticksPerStep = math.max(1.0, (ppq * 4.0) / denom);

    // Peta cepat note -> toneIndex (0..11) dari konfigurasi Tone saat ini
    final exactNoteToTone = <int, int>{};
    for (int t = 0; t < data.tones.length && t < 12; t++) {
      final n = StepSeqCatalog.noteForInstrumentLabel(data.tones[t].instrumentLabel);
      exactNoteToTone.putIfAbsent(n, () => t);
    }

    int offset = 8 + headerLen;
    double? detectedBpm;
    final parsedNotes = <({int tick, int note, int vel})>[];

    for (int tr = 0; tr < trackCount && offset + 8 <= bytes.length; tr++) {
      if (bytes[offset] != 0x4D ||
          bytes[offset + 1] != 0x54 ||
          bytes[offset + 2] != 0x72 ||
          bytes[offset + 3] != 0x6B) {
        // Lewati chunk non-MTrk jika ada
        final chunkLen = _readU32(bytes, offset + 4);
        offset += 8 + chunkLen;
        continue;
      }
      final trackLen = _readU32(bytes, offset + 4);
      final trackEnd = math.min(bytes.length, offset + 8 + trackLen);
      int pos = offset + 8;
      int absTick = 0;
      int runningStatus = 0;

      while (pos < trackEnd) {
        final (delta, nextPos) = _readVlq(bytes, pos, trackEnd);
        pos = nextPos;
        absTick += delta;
        if (pos >= trackEnd) break;

        int status = bytes[pos];
        if (status < 0x80) {
          if (runningStatus == 0) break;
          status = runningStatus;
        } else {
          pos++;
          if (status < 0xF0) runningStatus = status;
        }

        if (status == 0xFF) {
          // Meta event
          if (pos >= trackEnd) break;
          final metaType = bytes[pos++];
          final (len, afterLen) = _readVlq(bytes, pos, trackEnd);
          pos = afterLen;
          if (metaType == 0x51 && len == 3 && pos + 3 <= trackEnd) {
            final mpqn = (bytes[pos] << 16) | (bytes[pos + 1] << 8) | bytes[pos + 2];
            if (mpqn > 0) {
              detectedBpm = (60000000.0 / mpqn).clamp(40.0, 300.0);
            }
          }
          pos = math.min(trackEnd, pos + len);
        } else if (status == 0xF0 || status == 0xF7) {
          final (len, afterLen) = _readVlq(bytes, pos, trackEnd);
          pos = math.min(trackEnd, afterLen + len);
        } else {
          final hi = status & 0xF0;
          if (hi == 0xC0 || hi == 0xD0) {
            pos = math.min(trackEnd, pos + 1);
          } else {
            if (pos + 2 > trackEnd) break;
            final d1 = bytes[pos++] & 0x7F;
            final d2 = bytes[pos++] & 0x7F;
            if (hi == 0x90 && d2 > 0) {
              parsedNotes.add((tick: absTick, note: d1, vel: d2));
            }
          }
        }
      }
      offset = trackEnd;
    }

    data.pushUndoSnapshot();
    final grid = data.activeGrid;
    for (int r = 0; r < 12; r++) {
      for (int s = 0; s < 64; s++) {
        grid[r][s] = 0;
      }
    }

    int imported = 0;
    int maxStep = 0;
    for (final n in parsedNotes) {
      final stepIdx = (n.tick / ticksPerStep).round();
      if (stepIdx < 0 || stepIdx >= 64) continue;
      final toneIdx = exactNoteToTone[n.note] ?? _gmDrumNoteToToneIndex(n.note);
      grid[toneIdx][stepIdx] = n.vel.clamp(1, 127);
      imported++;
      if (stepIdx > maxStep) maxStep = stepIdx;
    }

    return StepSeqMidiImportResult(
      importedNotes: imported,
      detectedBpm: detectedBpm,
      maxStepIndex: maxStep,
    );
  }

  /// Pemetaan fallback nada GM Drum ke Tone `01..12` (index `0..11`) mengikuti struktur Korg Kross 2.
  static int _gmDrumNoteToToneIndex(int note) {
    if (note == 35 || note == 36) return 0; // Tone 01: Kick
    if (note == 38 || note == 40) return 1; // Tone 02: Snare 1
    if (note == 37 || note == 39) return 2; // Tone 03: Snare 2 / Rim / Clap
    if (note == 42 || note == 44) return 3; // Tone 04: H.H Close
    if (note == 46) return 4; // Tone 05: H.H Open
    if (note == 49 || note == 52 || note == 55 || note == 57) return 5; // Tone 06: Crash
    if (note == 51 || note == 53 || note == 59) return 6; // Tone 07: Ride
    if (note == 41 || note == 43 || note == 45) return 7; // Tone 08: Tom L
    if (note == 47 || note == 48 || note == 50) return 8; // Tone 09: Tom H
    if (note >= 54 && note <= 64) return 9; // Tone 10: Perc 1
    if (note >= 65 && note <= 79) return 10; // Tone 11: Perc 2
    return 11; // Tone 12: SFX
  }

  static List<int> _vlq(int value) {
    int v = math.max(0, value);
    final out = <int>[v & 0x7F];
    v >>= 7;
    while (v > 0) {
      out.insert(0, (v & 0x7F) | 0x80);
      v >>= 7;
    }
    return out;
  }

  static (int, int) _readVlq(Uint8List bytes, int pos, int end) {
    int value = 0;
    int p = pos;
    for (int i = 0; i < 4 && p < end; i++) {
      final b = bytes[p++];
      value = (value << 7) | (b & 0x7F);
      if ((b & 0x80) == 0) break;
    }
    return (value, p);
  }

  static List<int> _u16(int v) => [(v >> 8) & 0xFF, v & 0xFF];
  static List<int> _u32(int v) => [(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF];

  static int _readU16(Uint8List b, int o) => ((b[o] & 0xFF) << 8) | (b[o + 1] & 0xFF);
  static int _readU32(Uint8List b, int o) =>
      ((b[o] & 0xFF) << 24) | ((b[o + 1] & 0xFF) << 16) | ((b[o + 2] & 0xFF) << 8) | (b[o + 3] & 0xFF);
}

import 'dart:convert';
import 'dart:typed_data';

import '../kross2/kross2_protocol.dart';

/// Hasil parsing paket MIDI CC atau SysEx yang tertangkap oleh fitur `Learn` Mode.
class LearnCapturedPacket {
  final DateTime capturedAt;
  final String kind; // 'SysEx' atau 'CC'
  final String protocolTag; // Mis. 'SysEx 41:18B', 'SysEx 41:17B', 'MIDI CC'
  final int packetLength; // Mis. 17, 18, 3
  final String groupHex; // Mis. '02 00 0B 00' atau 'Ch 1'
  final String indexHex; // Mis. '03' atau 'CC#93 (5D)'
  final int? ccNumber;
  final int? channel; // 1..16 (untuk MIDI CC)
  final int sampleValueDec;
  final String sampleValueHex; // Mis. '0x33'
  final String valueBytesHex; // Mis. '00 00 00 00 33'
  final String rawHex; // Hex mentah lengkap 'F0 42 ... F7'

  const LearnCapturedPacket({
    required this.capturedAt,
    required this.kind,
    required this.protocolTag,
    required this.packetLength,
    required this.groupHex,
    required this.indexHex,
    this.ccNumber,
    this.channel,
    required this.sampleValueDec,
    required this.sampleValueHex,
    required this.valueBytesHex,
    required this.rawHex,
  });

  String get lengthLabel => '$packetLength-byte';

  String get sampleValueSummary => '$sampleValueDec ($sampleValueHex)';

  Map<String, dynamic> toJson() => {
        'captured_at': capturedAt.toIso8601String(),
        'kind': kind,
        'protocol': protocolTag,
        'packet_length': packetLength,
        'group': groupHex,
        'index': indexHex,
        if (ccNumber != null) 'cc_number': ccNumber,
        if (channel != null) 'channel': channel,
        'sample_value_dec': sampleValueDec,
        'sample_value_hex': sampleValueHex,
        'value_bytes_hex': valueBytesHex,
        'raw_hex': rawHex,
      };

  static String _hexByte(int b) =>
      (b & 0xFF).toRadixString(16).padLeft(2, '0').toUpperCase();

  static String _hexBytes(List<int> bytes) => bytes.map(_hexByte).join(' ');

  /// Menguraikan paket RX mentah (MIDI CC atau Korg KROSS 2 SysEx) menjadi [LearnCapturedPacket].
  /// Mengembalikan `null` untuk paket noise (Clock 0xF8, Active Sensing 0xFE, Note On/Off,
  /// Device Inquiry, atau KORG Error 0x24/0x26) agar tidak memicu false capture saat Learn aktif.
  static LearnCapturedPacket? tryParse(Uint8List bytes, {DateTime? now}) {
    if (bytes.isEmpty) return null;
    final ts = now ?? DateTime.now();
    final status = bytes.first;

    // 1. MIDI Control Change (0xB0..0xBF, 3 byte)
    if ((status & 0xF0) == 0xB0 && bytes.length >= 3) {
      final ch = (status & 0x0F) + 1;
      final cc = bytes[1] & 0x7F;
      final val = bytes[2] & 0x7F;
      return LearnCapturedPacket(
        capturedAt: ts,
        kind: 'CC',
        protocolTag: 'MIDI CC',
        packetLength: bytes.length,
        groupHex: 'Ch $ch',
        indexHex: 'CC#${cc.toString().padLeft(2, '0')} (${_hexByte(cc)})',
        ccNumber: cc,
        channel: ch,
        sampleValueDec: val,
        sampleValueHex: '0x${_hexByte(val)}',
        valueBytesHex: _hexByte(val),
        rawHex: _hexBytes(bytes),
      );
    }

    // 2. SysEx (F0 ... F7)
    if (status == 0xF0 && bytes.last == 0xF7 && bytes.length >= 8) {
      // Abaikan Universal Device Inquiry / Reply (0x7E)
      if (bytes[1] == 0x7E) return null;

      final isKross2 = bytes[1] == 0x42 &&
          bytes[3] == 0x00 &&
          bytes[4] == 0x01 &&
          bytes[5] == 0x49;

      if (isKross2) {
        final func = bytes[6];
        // Abaikan KORG Error Reply (0x24/0x26), Mode Request (0x12), dan Dump Besar (0x74/0x75)
        if (func == 0x24 || func == 0x26 || func == 0x12 || func == 0x74 || func == 0x75) {
          return null;
        }

        // SysEx 0x41 Parameter Change:
        // 17-byte (4B val): F0 42 3g 00 01 49 41 [g0 g1 g2 g3] [idx] [v0 v1 v2 v3] F7
        // 18-byte (5B val): F0 42 3g 00 01 49 41 [g0 g1 g2 g3] [idx] [v0 v1 v2 v3 v4] F7
        if (func == 0x41 && bytes.length >= 16) {
          final groupHex = _hexBytes(bytes.sublist(7, 11));
          final indexHex = _hexByte(bytes[11]);
          final valBytes = bytes.sublist(12, bytes.length - 1);
          final int valDec;
          if (valBytes.length >= 5) {
            valDec = Kross2Protocol.decodeSigned32Bit5Byte(
              valBytes[0],
              valBytes[1],
              valBytes[2],
              valBytes[3],
              valBytes[4],
            );
          } else if (valBytes.length == 4) {
            valDec = Kross2Protocol.decodeSigned32Bit5Byte(
              valBytes[0] >= 0x40 ? 0x0F : 0x00,
              valBytes[0],
              valBytes[1],
              valBytes[2],
              valBytes[3],
            );
          } else {
            int acc = 0;
            for (final b in valBytes) {
              acc = (acc << 7) | (b & 0x7F);
            }
            valDec = acc;
          }
          final valHex = valDec >= 0
              ? '0x${valDec.toRadixString(16).padLeft(2, '0').toUpperCase()}'
              : '-0x${(-valDec).toRadixString(16).padLeft(2, '0').toUpperCase()}';
          return LearnCapturedPacket(
            capturedAt: ts,
            kind: 'SysEx',
            protocolTag: 'SysEx 41:${bytes.length}B',
            packetLength: bytes.length,
            groupHex: groupHex,
            indexHex: indexHex,
            sampleValueDec: valDec,
            sampleValueHex: valHex,
            valueBytesHex: _hexBytes(valBytes),
            rawHex: _hexBytes(bytes),
          );
        }

        // SysEx 0x4F Realtime Status (17B / 18B)
        if (func == 0x4F && bytes.length >= 16) {
          final groupHex = _hexBytes(bytes.sublist(7, 11));
          final indexHex = _hexByte(bytes[11]);
          final valBytes = bytes.sublist(12, bytes.length - 1);
          final valDec = valBytes.isNotEmpty ? (valBytes.last & 0x7F) : 0;
          return LearnCapturedPacket(
            capturedAt: ts,
            kind: 'SysEx',
            protocolTag: 'SysEx 4F:${bytes.length}B',
            packetLength: bytes.length,
            groupHex: groupHex,
            indexHex: indexHex,
            sampleValueDec: valDec,
            sampleValueHex: '0x${_hexByte(valDec)}',
            valueBytesHex: _hexBytes(valBytes),
            rawHex: _hexBytes(bytes),
          );
        }

        // SysEx KROSS 2 lainnya (mis. 0x4E Mode Change)
        final payload = bytes.sublist(7, bytes.length - 1);
        final valDec = payload.isNotEmpty ? payload.last : 0;
        return LearnCapturedPacket(
          capturedAt: ts,
          kind: 'SysEx',
          protocolTag: 'SysEx ${_hexByte(func)}:${bytes.length}B',
          packetLength: bytes.length,
          groupHex: payload.length >= 4 ? _hexBytes(payload.sublist(0, 4)) : _hexBytes(payload),
          indexHex: payload.length >= 5 ? _hexByte(payload[4]) : '--',
          sampleValueDec: valDec,
          sampleValueHex: '0x${_hexByte(valDec)}',
          valueBytesHex: _hexBytes(payload),
          rawHex: _hexBytes(bytes),
        );
      }

      // SysEx non-KROSS2 umum (abaikan dump sangat panjang > 64 byte)
      if (bytes.length <= 64) {
        final payload = bytes.sublist(1, bytes.length - 1);
        final valDec = payload.isNotEmpty ? payload.last : 0;
        return LearnCapturedPacket(
          capturedAt: ts,
          kind: 'SysEx',
          protocolTag: 'SysEx:${bytes.length}B',
          packetLength: bytes.length,
          groupHex: payload.length >= 4 ? _hexBytes(payload.sublist(0, 4)) : _hexBytes(payload),
          indexHex: payload.length >= 5 ? _hexByte(payload[4]) : '--',
          sampleValueDec: valDec,
          sampleValueHex: '0x${_hexByte(valDec)}',
          valueBytesHex: _hexBytes(payload),
          rawHex: _hexBytes(bytes),
        );
      }
    }

    return null;
  }
}

/// Satu baris target parameter pada tabel SysEx/CC `Learn` Mode.
class LearnCaptureRow {
  final String id;
  final String sectionPrefix; // Mis. '17-1 IFX1 (S03 Stereo Limiter)'
  final String paramName; // Mis. 'FX Control Trim'
  final String? paramKey; // Key opsional dari skema efek
  final LearnCapturedPacket? captured;

  const LearnCaptureRow({
    required this.id,
    required this.sectionPrefix,
    required this.paramName,
    this.paramKey,
    this.captured,
  });

  bool get isCaptured => captured != null;

  String get fullLabel =>
      sectionPrefix.trim().isEmpty ? paramName : '$sectionPrefix: $paramName';

  LearnCaptureRow copyWith({
    String? sectionPrefix,
    String? paramName,
    String? paramKey,
    LearnCapturedPacket? captured,
    bool clearCaptured = false,
  }) {
    return LearnCaptureRow(
      id: id,
      sectionPrefix: sectionPrefix ?? this.sectionPrefix,
      paramName: paramName ?? this.paramName,
      paramKey: paramKey ?? this.paramKey,
      captured: clearCaptured ? null : (captured ?? this.captured),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'section_prefix': sectionPrefix,
        'param_name': paramName,
        if (paramKey != null) 'param_key': paramKey,
        'captured': captured?.toJson(),
      };
}

/// Helper formatter untuk output cepat Markdown Prompt (format `prompt_prog_fx.md`) & JSON.
class Kross2LearnFormatter {
  static String toMarkdownPrompt({
    required String contextTitle,
    required List<LearnCaptureRow> rows,
  }) {
    final capturedRows = rows.where((r) => r.captured != null).toList();
    final title = contextTitle.trim().isEmpty ? 'PROG -> IFX / MFX' : contextTitle.trim();
    final buf = StringBuffer();
    buf.writeln(
      'Perbarui protokol SysEx / MIDI CC dan UI untuk **$title** pada proyek '
      '`/home/indranm/Proyek/Korg_Kross2/kross2_controller` berdasarkan hasil '
      '*hardware sniffing* langsung dari Korg Kross 2 berikut ini:',
    );
    buf.writeln();

    if (capturedRows.isEmpty) {
      buf.writeln('_(Belum ada paket SysEx/CC yang terekam pada sesi Learn ini.)_');
    } else {
      for (final row in capturedRows) {
        final p = row.captured!;
        if (p.kind == 'CC') {
          buf.writeln(
            '- **${row.fullLabel}:** `${p.rawHex}` '
            '(${p.protocolTag} ${p.lengthLabel}, ${p.groupHex}, ${p.indexHex}, '
            'Sample Val: `${p.sampleValueDec}` / `${p.sampleValueHex}`)',
          );
        } else {
          final tagCode = p.protocolTag.startsWith('SysEx ')
              ? p.protocolTag.substring(6)
              : p.protocolTag;
          buf.writeln(
            '- **${row.fullLabel}:** `${p.rawHex}` '
            '(SysEx `$tagCode`, Grup `${p.groupHex}`, Index `${p.indexHex}`, '
            'Sample Val: `${p.sampleValueDec}` / `${p.sampleValueHex}`)',
          );
        }
      }
    }

    buf.writeln();
    buf.writeln(
      'Perhatikan panjang paket masing-masing parameter (17-byte = 4-byte value, 18-byte = 5-byte value), '
      'pastikan pengiriman TX (aplikasi -> Kross 2) dan pembacaan RX (Kross 2 -> aplikasi) berjalan real-time, '
      'lalu jalankan `flutter analyze` dan `flutter test`.',
    );
    return buf.toString();
  }

  static String toPrettyJson({
    required String contextTitle,
    required List<LearnCaptureRow> rows,
  }) {
    final payload = {
      'context': contextTitle,
      'exported_at': DateTime.now().toIso8601String(),
      'total_rows': rows.length,
      'captured_count': rows.where((r) => r.isCaptured).length,
      'captures': rows.map((r) => r.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }
}

import 'dart:convert';
import 'dart:typed_data';

import 'kross2_protocol.dart';

class Kross2EffectSlot {
  static const List<String> combiControlChOptions = [
    '1',
    '2',
    '3',
    '4',
    '5',
    '6',
    '7',
    '8',
    '9',
    '10',
    '11',
    '12',
    '13',
    '14',
    '15',
    '16',
    'Global Channel',
    'All Routed',
  ];

  final String slot;
  final bool enabled;
  final bool chainNext;
  final int chainTo; // 2..5 (hanya relevan untuk IFX1..IFX4; 0 = otomatis slot berikutnya)
  final int effectTypeId;
  final int pan; // 0..127 (L000..C064..R127, CC#8)
  final String busSelect; // Post-IFX Bus: 'L/R' atau 'Off'
  final String fxControlBus; // 'Off', 'FC1', 'FC2'
  final String controlCh; // Combi IFX1..5 Control Ch: '1'..'16', 'Global Channel', 'All Routed'
  final int send1; // 0..127 (IFX: Send 1 ke MFX1)
  final int send2; // 0..127 (IFX: Send 2 ke MFX2)
  final int returnLevel; // 0..127 (MFX1 Return 1 / MFX2 Return 2)

  const Kross2EffectSlot({
    required this.slot,
    required this.enabled,
    this.chainNext = false,
    this.chainTo = 0,
    required this.effectTypeId,
    this.pan = 64,
    this.busSelect = 'L/R',
    this.fxControlBus = 'Off',
    this.controlCh = 'Global Channel',
    this.send1 = 0,
    this.send2 = 0,
    this.returnLevel = 127,
  });

  Kross2EffectSlot copyWith({
    bool? enabled,
    bool? chainNext,
    int? chainTo,
    int? effectTypeId,
    int? pan,
    String? busSelect,
    String? fxControlBus,
    String? controlCh,
    int? send1,
    int? send2,
    int? returnLevel,
  }) {
    return Kross2EffectSlot(
      slot: slot,
      enabled: enabled ?? this.enabled,
      chainNext: chainNext ?? this.chainNext,
      chainTo: chainTo ?? this.chainTo,
      effectTypeId: effectTypeId ?? this.effectTypeId,
      pan: pan ?? this.pan,
      busSelect: busSelect ?? this.busSelect,
      fxControlBus: fxControlBus ?? this.fxControlBus,
      controlCh: controlCh ?? this.controlCh,
      send1: send1 ?? this.send1,
      send2: send2 ?? this.send2,
      returnLevel: returnLevel ?? this.returnLevel,
    );
  }
}

class ParsedTimbreSnapshot {
  final int timbreNumber; // 1..16
  final String status; // OFF, EXT, INT, EX2
  final int midiChannel; // 1..16
  final int bankId;
  final int programNo;
  final int volume; // 0..127
  final int pan; // 0..127
  final int bottomKey;
  final int topKey;

  const ParsedTimbreSnapshot({
    required this.timbreNumber,
    required this.status,
    required this.midiChannel,
    required this.bankId,
    required this.programNo,
    required this.volume,
    required this.pan,
    required this.bottomKey,
    required this.topKey,
  });
}

class ParsedBankDump {
  final int objType; // 0x00=Prog Bank, 0x01=Combi Bank, 0x03=Global, 0x08=Favorites
  final int bankIndex;
  final List<String> names;

  const ParsedBankDump({
    required this.objType,
    required this.bankIndex,
    required this.names,
  });
}

class ParsedProgramDump {
  final String patchName;
  final int categoryIndex;
  final int? sw1AssignIndex;
  final int? sw2AssignIndex;
  final bool? sw1On;
  final bool? sw2On;
  final bool? sw1Momentary;
  final bool? sw2Momentary;
  final List<Kross2EffectSlot> ifx;
  final List<Kross2EffectSlot> mfx;
  final int unpackedLength;

  const ParsedProgramDump({
    required this.patchName,
    required this.categoryIndex,
    this.sw1AssignIndex,
    this.sw2AssignIndex,
    this.sw1On,
    this.sw2On,
    this.sw1Momentary,
    this.sw2Momentary,
    required this.ifx,
    required this.mfx,
    required this.unpackedLength,
  });
}

class ParsedCombiDump {
  final String patchName;
  final List<Kross2EffectSlot> ifx;
  final List<Kross2EffectSlot> mfx;
  final List<ParsedTimbreSnapshot> timbres;

  const ParsedCombiDump({
    required this.patchName,
    required this.ifx,
    required this.mfx,
    required this.timbres,
  });
}

class ParsedSeqDump {
  final String songName;
  final List<Kross2EffectSlot> ifx;
  final List<Kross2EffectSlot> mfx;
  final List<ParsedTimbreSnapshot> tracks;
  final int unpackedLength;

  const ParsedSeqDump({
    required this.songName,
    required this.ifx,
    required this.mfx,
    required this.tracks,
    required this.unpackedLength,
  });
}

/// Parser balasan SysEx dari Korg KROSS 2 (Current Program & Current Combination).
class Kross2SysExParser {
  Kross2SysExParser._();

  static const _statusNames = {0: 'OFF', 1: 'EXT', 2: 'INT', 3: 'EX2'};

  static bool isKross2SysEx(Uint8List raw) {
    return raw.length >= 8 &&
        raw.first == 0xF0 &&
        raw.last == 0xF7 &&
        raw[1] == Kross2Protocol.korgManufacturerId &&
        raw[3] == 0x00 &&
        raw[4] == 0x01 &&
        raw[5] == 0x49;
  }

  static Uint8List _unpackCurrentDump0x75(Uint8List raw) {
    // Terverifikasi langsung dari hardware KROSS 2:
    // F0 42 3g 00 01 49 75 [type: 00=Prog, 01=Combi] [25] <7-bit packed data mulai offset 9> F7
    return Kross2Protocol.unpackKorg7Bit(
      Uint8List.sublistView(raw, 9, raw.length - 1),
    );
  }

  static Uint8List _unpackBankDump0x73(Uint8List raw) {
    // Terverifikasi dari latest_global.syx:
    // F0 42 3g 00 01 49 73 [objType] [bank] [00] [00] [25] <7-bit packed data mulai offset 12> F7
    return Kross2Protocol.unpackKorg7Bit(
      Uint8List.sublistView(raw, 12, raw.length - 1),
    );
  }

  static String _extractPrintableName(Uint8List unpacked, {int start = 0}) {
    if (unpacked.length < start + 24) return '';
    final rawName = ascii.decode(unpacked.sublist(start, start + 24), allowInvalid: true);
    final cleaned = rawName.replaceAll(RegExp(r'[^\x20-\x7E]'), '').trim();
    return cleaned;
  }

  /// Membedah balasan SysEx `0x75 00 25` Current Program Dump (2456B dari KROSS 2).
  static ParsedProgramDump? tryParseCurrentProgram(Uint8List raw) {
    if (!isKross2SysEx(raw)) return null;
    if (raw[6] != Kross2Protocol.funcCurrentDumpData || raw[7] != 0x00 || raw.length <= 16) {
      return null;
    }

    final unpacked = _unpackCurrentDump0x75(raw);
    if (unpacked.length < 28) return null;

    final name = _extractPrintableName(unpacked);
    final catIdx = unpacked.length > 24 ? (unpacked[24] & 0x0F) : 0;

    final ifx = <Kross2EffectSlot>[];
    if (unpacked.length >= 0x058 + 5 * 0x4C) {
      for (int i = 0; i < 5; i++) {
        final base = 0x058 + i * 0x4C;
        final flags = unpacked[base + 1];
        ifx.add(Kross2EffectSlot(
          slot: 'IFX${i + 1}',
          enabled: (flags & 0x40) != 0,
          chainNext: (flags & 0x80) != 0,
          effectTypeId: unpacked[base],
          pan: unpacked[base + 4],
          send1: unpacked[base + 6],
          send2: unpacked[base + 7],
        ));
      }
    }

    final mfx = <Kross2EffectSlot>[];
    if (unpacked.length >= 0x220) {
      mfx.add(Kross2EffectSlot(
        slot: 'MFX1',
        enabled: (unpacked[0x1D5] & 0x40) != 0,
        effectTypeId: unpacked[0x1D4],
      ));
      mfx.add(Kross2EffectSlot(
        slot: 'MFX2',
        enabled: (unpacked[0x219] & 0x40) != 0,
        effectTypeId: unpacked[0x218],
      ));
    }

    int? sw1Assign;
    int? sw2Assign;
    bool? sw1On;
    bool? sw2On;
    bool? sw1Mom;
    bool? sw2Mom;
    if (unpacked.length > 0x04FB) {
      final bSw1 = unpacked[0x04FA];
      final bSw2 = unpacked[0x04FB];
      sw1Assign = (bSw1 & 0x1F).clamp(0, 5);
      // Bit 6 pada KROSS 2: 0 = Toggle, 1 = Momentary
      sw1Mom = (bSw1 & 0x40) != 0;
      sw1On = (bSw1 & 0x80) != 0;
      sw2Assign = (bSw2 & 0x1F).clamp(0, 5);
      sw2Mom = (bSw2 & 0x40) != 0;
      sw2On = (bSw2 & 0x80) != 0;
    }

    return ParsedProgramDump(
      patchName: name.isEmpty ? 'Current Program' : name,
      categoryIndex: catIdx,
      sw1AssignIndex: sw1Assign,
      sw2AssignIndex: sw2Assign,
      sw1On: sw1On,
      sw2On: sw2On,
      sw1Momentary: sw1Mom,
      sw2Momentary: sw2Mom,
      ifx: ifx,
      mfx: mfx,
      unpackedLength: unpacked.length,
    );
  }

  /// Parser ringan untuk mengekstrak nama patch/combi ASCII dari header SysEx `0x75 Current Dump Data`
  /// (baik 2273B Program maupun 2456B Combi).
  static String? tryExtractCurrentDumpName(Uint8List raw) {
    if (!isKross2SysEx(raw)) return null;
    if (raw[6] != Kross2Protocol.funcCurrentDumpData || raw.length <= 16) {
      return null;
    }
    final unpacked = _unpackCurrentDump0x75(raw);
    final name = _extractPrintableName(unpacked);
    return name.isEmpty ? null : name;
  }

  /// Membedah balasan SysEx `0x75 01 25` Current Combination Dump (2273B/2456B dari KROSS 2).
  static ParsedCombiDump? tryParseCurrentCombi(Uint8List raw) {
    if (!isKross2SysEx(raw)) return null;
    if (raw[6] != Kross2Protocol.funcCurrentDumpData || raw[7] != 0x01) {
      return null;
    }
    if (raw.length <= 16) return null;

    final unpacked = _unpackCurrentDump0x75(raw);
    if (unpacked.length < 24) return null;

    final name = _extractPrintableName(unpacked);

    final ifx = <Kross2EffectSlot>[];
    if (unpacked.length >= 0x058 + 5 * 0x4C) {
      for (int i = 0; i < 5; i++) {
        final base = 0x058 + i * 0x4C;
        final flags = unpacked[base + 1];
        ifx.add(Kross2EffectSlot(
          slot: 'IFX${i + 1}',
          enabled: (flags & 0x40) != 0,
          chainNext: (flags & 0x80) != 0,
          effectTypeId: unpacked[base],
          pan: unpacked[base + 4],
          send1: unpacked[base + 6],
          send2: unpacked[base + 7],
        ));
      }
    }

    final mfx = <Kross2EffectSlot>[];
    if (unpacked.length >= 0x220) {
      mfx.add(Kross2EffectSlot(
        slot: 'MFX1',
        enabled: (unpacked[0x1D5] & 0x40) != 0,
        effectTypeId: unpacked[0x1D4],
      ));
      mfx.add(Kross2EffectSlot(
        slot: 'MFX2',
        enabled: (unpacked[0x219] & 0x40) != 0,
        effectTypeId: unpacked[0x218],
      ));
    }

    final timbres = <ParsedTimbreSnapshot>[];
    if (unpacked.length >= 0x4FC + 16 * 0x2C) {
      for (int t = 0; t < 16; t++) {
        final off = 0x4FC + t * 0x2C;
        final statusCh = unpacked[off + 2];
        final statusCode = (statusCh >> 4) & 0x07;
        timbres.add(ParsedTimbreSnapshot(
          timbreNumber: t + 1,
          status: _statusNames[statusCode] ?? 'OFF',
          midiChannel: (statusCh & 0x0F) + 1,
          bankId: unpacked[off + 1],
          programNo: unpacked[off],
          volume: unpacked[off + 5],
          pan: unpacked[off + 14],
          topKey: unpacked[off + 30],
          bottomKey: unpacked[off + 31],
        ));
      }
    }

    return ParsedCombiDump(
      patchName: name,
      ifx: ifx,
      mfx: mfx,
      timbres: timbres,
    );
  }

  /// Membedah balasan SysEx `0x75 02 25` Current Sequencer Dump dari KROSS 2.
  static ParsedSeqDump? tryParseCurrentSeq(Uint8List raw) {
    if (!isKross2SysEx(raw)) return null;
    if (raw[6] != Kross2Protocol.funcCurrentDumpData || raw[7] != 0x02 || raw.length <= 16) {
      return null;
    }

    final unpacked = _unpackCurrentDump0x75(raw);
    if (unpacked.length < 24) return null;

    final name = _extractPrintableName(unpacked);

    final ifx = <Kross2EffectSlot>[];
    if (unpacked.length >= 0x058 + 5 * 0x4C) {
      for (int i = 0; i < 5; i++) {
        final base = 0x058 + i * 0x4C;
        final flags = unpacked[base + 1];
        ifx.add(Kross2EffectSlot(
          slot: 'IFX${i + 1}',
          enabled: (flags & 0x40) != 0,
          chainNext: (flags & 0x80) != 0,
          effectTypeId: unpacked[base],
          pan: unpacked[base + 4],
          send1: unpacked[base + 6],
          send2: unpacked[base + 7],
        ));
      }
    }

    final mfx = <Kross2EffectSlot>[];
    if (unpacked.length >= 0x220) {
      mfx.add(Kross2EffectSlot(
        slot: 'MFX1',
        enabled: (unpacked[0x1D5] & 0x40) != 0,
        effectTypeId: unpacked[0x1D4],
      ));
      mfx.add(Kross2EffectSlot(
        slot: 'MFX2',
        enabled: (unpacked[0x219] & 0x40) != 0,
        effectTypeId: unpacked[0x218],
      ));
    }

    final tracks = <ParsedTimbreSnapshot>[];
    if (unpacked.length >= 0x4FC + 16 * 0x2C) {
      for (int t = 0; t < 16; t++) {
        final off = 0x4FC + t * 0x2C;
        final statusCh = unpacked[off + 2];
        final statusCode = (statusCh >> 4) & 0x07;
        tracks.add(ParsedTimbreSnapshot(
          timbreNumber: t + 1,
          status: _statusNames[statusCode] ?? 'OFF',
          midiChannel: (statusCh & 0x0F) + 1,
          bankId: unpacked[off + 1],
          programNo: unpacked[off],
          volume: unpacked[off + 5],
          pan: unpacked[off + 14],
          topKey: unpacked[off + 30],
          bottomKey: unpacked[off + 31],
        ));
      }
    }

    return ParsedSeqDump(
      songName: name.isEmpty ? 'Current Song' : name,
      ifx: ifx,
      mfx: mfx,
      tracks: tracks,
      unpackedLength: unpacked.length,
    );
  }

  /// Membedah balasan Bank Dump `0x73` untuk mengekstrak nama Program User (0x00) atau Favorites (0x08).
  static ParsedBankDump? tryParseBankDump(Uint8List raw) {
    if (!isKross2SysEx(raw)) return null;
    if (raw[6] != Kross2Protocol.funcBankDumpData || raw.length <= 20) return null;
    final objType = raw[7];
    final bankIndex = raw[8];
    final unpacked = _unpackBankDump0x73(raw);
    if (unpacked.length < 24) return null;

    final names = <String>[];
    if (objType == 0x00) {
      // Program Bank: tiap program 2140 byte (24 byte pertama = nama ASCII)
      const stride = 2140;
      final count = (unpacked.length ~/ stride).clamp(1, 128);
      for (int i = 0; i < count; i++) {
        final n = _extractPrintableName(unpacked, start: i * stride);
        names.add(n);
      }
    } else if (objType == 0x01) {
      // Combination Bank: tiap combi 1980 byte (24 byte pertama = nama ASCII)
      const stride = 1980;
      final count = (unpacked.length ~/ stride).clamp(1, 128);
      for (int i = 0; i < count; i++) {
        final n = _extractPrintableName(unpacked, start: i * stride);
        names.add(n);
      }
    } else if (objType == 0x08) {
      // Favorites Bank: ekstrak blok 24-byte ASCII nama slot bila tersedia
      final stride = unpacked.length >= 128 * 24 ? (unpacked.length ~/ 128) : 24;
      final count = (unpacked.length ~/ stride).clamp(1, 128);
      for (int i = 0; i < count; i++) {
        final n = _extractPrintableName(unpacked, start: i * stride);
        names.add(n);
      }
    }
    return ParsedBankDump(objType: objType, bankIndex: bankIndex, names: names);
  }
}

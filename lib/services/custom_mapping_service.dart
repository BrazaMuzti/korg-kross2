import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/kross2/kross2_protocol.dart';

enum CustomMappingProtocol { sysex, cc }

/// Pemetaan parameter kustom (SysEx 17B/18B atau MIDI CC) hasil mode **ASSIGN**
/// pada panel `F. IFX` dan `G. MFX` (`Combi` & `Prog`).
class CustomParamMapping {
  final String paramId;
  final String label;
  final CustomMappingProtocol protocol;
  final List<int> groupBytes; // 4 byte Grup (mis. [0x00, 0x00, 0x1A, 0x00])
  final int indexByte; // 1 byte Index
  final int packetLength; // 17 (4-byte value) atau 18 (5-byte value)
  final int functionByte; // 0x41 (Parameter Change) atau 0x4F (Realtime Status)
  final int? ccNumber;
  final int? midiChannel; // 0..15
  final int minValue;
  final int maxValue;
  final bool inverted;

  const CustomParamMapping({
    required this.paramId,
    required this.label,
    required this.protocol,
    this.groupBytes = const [0x00, 0x00, 0x00, 0x00],
    this.indexByte = 0x00,
    this.packetLength = 18,
    this.functionByte = Kross2Protocol.funcParameterChange,
    this.ccNumber,
    this.midiChannel,
    this.minValue = 0,
    this.maxValue = 127,
    this.inverted = false,
  });

  String get groupHex => groupBytes
      .take(4)
      .map((b) => (b & 0x7F).toRadixString(16).toUpperCase().padLeft(2, '0'))
      .join(' ');

  String get indexHex => (indexByte & 0x7F).toRadixString(16).toUpperCase().padLeft(2, '0');

  String get shortSummary {
    if (protocol == CustomMappingProtocol.cc) {
      final ch = ((midiChannel ?? 0) & 0x0F) + 1;
      final cc = (ccNumber ?? 0) & 0x7F;
      return 'CC#$cc · Ch $ch';
    }
    return 'SysEx ${packetLength}B · Grup $groupHex · Index $indexHex';
  }

  int _applyRangeAndInvert(int value) {
    final lo = minValue <= maxValue ? minValue : maxValue;
    final hi = minValue <= maxValue ? maxValue : minValue;
    final clamped = value.clamp(lo, hi);
    return inverted ? (lo + hi - clamped) : clamped;
  }

  /// Bangun paket MIDI/SysEx TX yang cocok dengan aturan hardware Korg Kross 2.
  Uint8List buildTxPacket(int globalCh, int value) {
    final mapped = _applyRangeAndInvert(value);
    if (protocol == CustomMappingProtocol.cc) {
      final ch = (midiChannel ?? globalCh) & 0x0F;
      final cc = (ccNumber ?? 0) & 0x7F;
      return Uint8List.fromList([0xB0 | ch, cc, mapped.clamp(0, 127)]);
    }

    final g = List<int>.generate(4, (i) => i < groupBytes.length ? (groupBytes[i] & 0x7F) : 0);
    final idx = indexByte & 0x7F;

    if (packetLength == 17) {
      // 4-byte value (28-bit 7-bit signed/unsigned)
      final u28 = mapped < 0 ? ((1 << 28) + mapped) : mapped;
      return Kross2Protocol.buildSysEx(
        globalCh,
        functionByte,
        [
          g[0],
          g[1],
          g[2],
          g[3],
          idx,
          (u28 >> 21) & 0x7F,
          (u28 >> 14) & 0x7F,
          (u28 >> 7) & 0x7F,
          u28 & 0x7F,
        ],
      );
    }

    // 18-byte (5-byte signed 32-bit value)
    final v5 = Kross2Protocol.encodeSigned32Bit5Byte(mapped);
    return Kross2Protocol.buildSysEx(
      globalCh,
      functionByte,
      [g[0], g[1], g[2], g[3], idx, v5[0], v5[1], v5[2], v5[3], v5[4]],
    );
  }

  /// Cocokkan paket RX masuk; kembalikan nilai parameter yang sudah didekode jika cocok, atau `null`.
  int? tryMatchRx(Uint8List raw) {
    if (raw.isEmpty) return null;
    if (protocol == CustomMappingProtocol.cc) {
      if (raw.length < 3) return null;
      if ((raw[0] & 0xF0) != 0xB0) return null;
      final ch = raw[0] & 0x0F;
      final cc = raw[1] & 0x7F;
      if (midiChannel != null && ch != (midiChannel! & 0x0F)) return null;
      if (ccNumber == null || cc != (ccNumber! & 0x7F)) return null;
      return _applyRangeAndInvert(raw[2] & 0x7F);
    }

    if (raw.length != packetLength || raw.length < 17) return null;
    if (raw.first != 0xF0 || raw.last != 0xF7) return null;
    if (raw[1] != 0x42 || raw[5] != 0x49 || raw[6] != functionByte) return null;
    if (groupBytes.length < 4) return null;
    if (raw[7] != (groupBytes[0] & 0x7F) ||
        raw[8] != (groupBytes[1] & 0x7F) ||
        raw[9] != (groupBytes[2] & 0x7F) ||
        raw[10] != (groupBytes[3] & 0x7F) ||
        raw[11] != (indexByte & 0x7F)) {
      return null;
    }

    final int decoded;
    if (packetLength == 17) {
      final u28 = ((raw[12] & 0x7F) << 21) |
          ((raw[13] & 0x7F) << 14) |
          ((raw[14] & 0x7F) << 7) |
          (raw[15] & 0x7F);
      decoded = (u28 & (1 << 27)) != 0 ? (u28 - (1 << 28)) : u28;
    } else {
      decoded = Kross2Protocol.decodeSigned32Bit5Byte(
        raw[12],
        raw[13],
        raw[14],
        raw[15],
        raw[16],
      );
    }
    return _applyRangeAndInvert(decoded);
  }

  Map<String, dynamic> toJson() => {
        'paramId': paramId,
        'label': label,
        'protocol': protocol.name,
        'groupBytes': groupBytes,
        'indexByte': indexByte,
        'packetLength': packetLength,
        'functionByte': functionByte,
        'ccNumber': ccNumber,
        'midiChannel': midiChannel,
        'minValue': minValue,
        'maxValue': maxValue,
        'inverted': inverted,
      };

  factory CustomParamMapping.fromJson(Map<String, dynamic> m) {
    final protoRaw = (m['protocol'] as String?) ?? 'sysex';
    final proto = protoRaw == 'cc' ? CustomMappingProtocol.cc : CustomMappingProtocol.sysex;
    final grpList = (m['groupBytes'] as List<dynamic>?)
            ?.map((e) => (e as num).toInt() & 0x7F)
            .toList() ??
        const [0, 0, 0, 0];
    return CustomParamMapping(
      paramId: (m['paramId'] as String?) ?? '',
      label: (m['label'] as String?) ?? '',
      protocol: proto,
      groupBytes: grpList.length == 4 ? grpList : const [0, 0, 0, 0],
      indexByte: ((m['indexByte'] as num?)?.toInt() ?? 0) & 0x7F,
      packetLength: ((m['packetLength'] as num?)?.toInt() ?? 18).clamp(17, 18),
      functionByte: ((m['functionByte'] as num?)?.toInt() ?? Kross2Protocol.funcParameterChange) & 0x7F,
      ccNumber: (m['ccNumber'] as num?)?.toInt(),
      midiChannel: (m['midiChannel'] as num?)?.toInt(),
      minValue: (m['minValue'] as num?)?.toInt() ?? 0,
      maxValue: (m['maxValue'] as num?)?.toInt() ?? 127,
      inverted: m['inverted'] as bool? ?? false,
    );
  }
}

/// Layanan persisten **Custom MIDI & SysEx Learn (`ASSIGN`)** untuk `F. IFX` dan `G. MFX` (`Combi` & `Prog`).
/// Menyimpan & memuat otomatis dari `user_ifx_mfx_mappings.json` lintas Linux, Windows, dan Android.
class CustomMappingService extends ChangeNotifier {
  CustomMappingService._();
  static final CustomMappingService instance = CustomMappingService._();

  static const String defaultFileName = 'user_ifx_mfx_mappings.json';

  final Map<String, CustomParamMapping> _mappings = {};
  String? _customFilePath;
  bool _initialized = false;

  // --- UI Mode ASSIGN & Learning State ---
  bool _assignMode = false;
  String? _learningParamId;
  String? _learningParamLabel;
  int _learningMinValue = 0;
  int _learningMaxValue = 127;
  String? _lastConfirmationMessage;
  CustomParamMapping? _lastCapturedMapping;

  Map<String, CustomParamMapping> get mappings => Map.unmodifiable(_mappings);
  int get mappingCount => _mappings.length;
  bool get isInitialized => _initialized;
  bool get assignMode => _assignMode;
  bool get isLearning => _learningParamId != null;
  String? get learningParamId => _learningParamId;
  String? get learningParamLabel => _learningParamLabel;
  String? get lastConfirmationMessage => _lastConfirmationMessage;
  CustomParamMapping? get lastCapturedMapping => _lastCapturedMapping;

  CustomParamMapping? mappingFor(String paramId) => _mappings[paramId];
  bool hasMapping(String paramId) => _mappings.containsKey(paramId);

  File? resolveStorageFile() {
    if (kIsWeb) return null;
    if (_customFilePath != null && _customFilePath!.isNotEmpty) {
      return File(_customFilePath!);
    }
    try {
      String baseDir;
      if (Platform.isWindows) {
        final appData = Platform.environment['APPDATA'] ?? Platform.environment['USERPROFILE'];
        baseDir = (appData != null && appData.isNotEmpty)
            ? '$appData\\kross2_controller'
            : Directory.systemTemp.path;
      } else if (Platform.isAndroid) {
        final home = Platform.environment['HOME'];
        baseDir = (home != null && home.isNotEmpty)
            ? '$home/kross2_controller'
            : '${Directory.systemTemp.path}/kross2_controller';
      } else {
        final home = Platform.environment['HOME'];
        baseDir = (home != null && home.isNotEmpty)
            ? '$home/.config/kross2_controller'
            : '${Directory.systemTemp.path}/kross2_controller';
      }
      final dir = Directory(baseDir);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      return File('${dir.path}${Platform.pathSeparator}$defaultFileName');
    } catch (_) {
      return null;
    }
  }

  /// Muat otomatis mapping tersimpan dari `user_ifx_mfx_mappings.json` saat aplikasi dijalankan.
  Future<void> init({String? customFilePath}) async {
    if (customFilePath != null) {
      _customFilePath = customFilePath;
    }
    _mappings.clear();
    final file = resolveStorageFile();
    if (file != null && file.existsSync()) {
      try {
        final raw = await file.readAsString();
        if (raw.trim().isNotEmpty) {
          _loadFromJsonInternal(raw, replace: true);
        }
      } catch (_) {
        // File rusak/tidak terbaca diabaikan agar aplikasi tetap aman dibuka
      }
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> _persistToDisk() async {
    final file = resolveStorageFile();
    if (file == null) return;
    try {
      final parent = file.parent;
      if (!parent.existsSync()) parent.createSync(recursive: true);
      await file.writeAsString(exportJson());
    } catch (_) {
      // Abaikan kegagalan I/O pada lingkungan read-only/test
    }
  }

  void toggleAssignMode([bool? enabled]) {
    final next = enabled ?? !_assignMode;
    if (_assignMode == next) return;
    _assignMode = next;
    if (!_assignMode) {
      _learningParamId = null;
      _learningParamLabel = null;
    }
    notifyListeners();
  }

  void startLearning({
    required String paramId,
    required String label,
    int minValue = 0,
    int maxValue = 127,
  }) {
    _learningParamId = paramId;
    _learningParamLabel = label;
    _learningMinValue = minValue;
    _learningMaxValue = maxValue;
    _lastConfirmationMessage = null;
    notifyListeners();
  }

  void cancelLearning() {
    if (_learningParamId == null) return;
    _learningParamId = null;
    _learningParamLabel = null;
    notifyListeners();
  }

  void clearConfirmation() {
    if (_lastConfirmationMessage == null) return;
    _lastConfirmationMessage = null;
    notifyListeners();
  }

  /// Tangkap paket SysEx (17B/18B) atau MIDI CC pertama yang masuk dari Korg Kross 2 saat mode learning aktif.
  CustomParamMapping? captureIncomingMidi(Uint8List raw) {
    final targetId = _learningParamId;
    if (targetId == null || raw.isEmpty) return null;

    CustomParamMapping? captured;
    final label = _learningParamLabel ?? targetId;

    if (raw.first == 0xF0 && raw.last == 0xF7 && (raw.length == 17 || raw.length == 18)) {
      if (raw[1] == 0x42 && raw[5] == 0x49 && (raw[6] == 0x41 || raw[6] == 0x4F)) {
        captured = CustomParamMapping(
          paramId: targetId,
          label: label,
          protocol: CustomMappingProtocol.sysex,
          groupBytes: [raw[7] & 0x7F, raw[8] & 0x7F, raw[9] & 0x7F, raw[10] & 0x7F],
          indexByte: raw[11] & 0x7F,
          packetLength: raw.length,
          functionByte: raw[6] & 0x7F,
          minValue: _learningMinValue,
          maxValue: _learningMaxValue,
        );
      }
    } else if (raw.length >= 3 && (raw[0] & 0xF0) == 0xB0) {
      final cc = raw[1] & 0x7F;
      // Abaikan Bank Select / All Notes Off agar tidak salah tangkap
      if (cc != 0 && cc != 32 && cc != 120 && cc != 123) {
        captured = CustomParamMapping(
          paramId: targetId,
          label: label,
          protocol: CustomMappingProtocol.cc,
          ccNumber: cc,
          midiChannel: raw[0] & 0x0F,
          minValue: _learningMinValue,
          maxValue: _learningMaxValue,
        );
      }
    }

    if (captured == null) return null;

    _mappings[targetId] = captured;
    _lastCapturedMapping = captured;
    _lastConfirmationMessage = 'Tersimpan! $label → ${captured.shortSummary}';
    _learningParamId = null;
    _learningParamLabel = null;
    _persistToDisk();
    notifyListeners();
    return captured;
  }

  /// Cocokkan paket RX masuk terhadap daftar mapping kustom tersimpan (prioritas sebelum default).
  ({String paramId, int value})? matchIncomingRx(Uint8List raw) {
    if (_mappings.isEmpty || raw.isEmpty) return null;
    for (final entry in _mappings.entries) {
      final val = entry.value.tryMatchRx(raw);
      if (val != null) {
        return (paramId: entry.key, value: val);
      }
    }
    return null;
  }

  Future<void> setMapping(CustomParamMapping mapping) async {
    _mappings[mapping.paramId] = mapping;
    await _persistToDisk();
    notifyListeners();
  }

  Future<void> resetParam(String paramId) async {
    if (_mappings.remove(paramId) != null) {
      _lastConfirmationMessage = 'Mapping "$paramId" direset ke default';
      await _persistToDisk();
      notifyListeners();
    }
  }

  Future<void> resetAll() async {
    _mappings.clear();
    _learningParamId = null;
    _learningParamLabel = null;
    _lastConfirmationMessage = 'Seluruh custom mapping IFX/MFX telah direset ke default';
    await _persistToDisk();
    notifyListeners();
  }

  String exportJson() {
    final payload = {
      'version': 1,
      'updatedAt': DateTime.now().toIso8601String(),
      'mappings': _mappings.values.map((m) => m.toJson()).toList(),
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  int _loadFromJsonInternal(String rawJson, {bool replace = false}) {
    final decoded = jsonDecode(rawJson);
    final List<dynamic> list;
    if (decoded is Map<String, dynamic> && decoded['mappings'] is List<dynamic>) {
      list = decoded['mappings'] as List<dynamic>;
    } else if (decoded is List<dynamic>) {
      list = decoded;
    } else {
      throw const FormatException('Format JSON Custom Mapping tidak valid');
    }

    if (replace) _mappings.clear();
    int count = 0;
    for (final item in list) {
      if (item is Map<String, dynamic>) {
        final m = CustomParamMapping.fromJson(item);
        if (m.paramId.isNotEmpty) {
          _mappings[m.paramId] = m;
          count++;
        }
      }
    }
    return count;
  }

  Future<int> importJson(String rawJson, {bool replace = false}) async {
    final count = _loadFromJsonInternal(rawJson, replace: replace);
    _lastConfirmationMessage = 'Berhasil mengimpor $count custom mapping';
    await _persistToDisk();
    notifyListeners();
    return count;
  }

  /// Reset in-memory untuk pengujian unit (tanpa menulis file ke `$HOME`).
  @visibleForTesting
  void resetForTest({String? customFilePath}) {
    _customFilePath = customFilePath;
    _mappings.clear();
    _assignMode = false;
    _learningParamId = null;
    _learningParamLabel = null;
    _lastConfirmationMessage = null;
    _lastCapturedMapping = null;
    _initialized = false;
    notifyListeners();
  }
}

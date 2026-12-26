import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';

import '../diagnostics/kross2_diagnostic_service.dart';
import '../kross2/kross2_protocol.dart';
import '../kross2/kross2_sysex_parser.dart';
import '../../services/custom_mapping_service.dart';

/// Abstraksi koneksi USB-MIDI lintas platform dengan Stream Assembler anti-korupsi
/// (memfilter Real-Time Clock 0xF8 & Active Sensing 0xFE sebelum masuk parser SysEx).
class Kross2MidiService extends ChangeNotifier {
  final MidiCommand _midi = MidiCommand();
  final Kross2MidiStreamAssembler _assembler = Kross2MidiStreamAssembler();

  List<MidiDevice> _devices = [];
  MidiDevice? _connectedDevice;
  int _globalChannel = 0; // 0..15
  bool _isScanning = false;
  bool _isConnecting = false;
  bool _userDisconnected = false;
  bool _sysexVerified = false;
  String _identitySummary = 'Belum diverifikasi';
  String _statusMessage = 'Belum terhubung ke Korg KROSS 2';
  final List<String> _midiLog = [];

  // Antrean pengiriman MIDI dengan pacing 15–30ms agar buffer SysEx KROSS 2 tidak overflow (0x24)
  final Queue<({Uint8List bytes, int delayAfterMs})> _txQueue =
      Queue<({Uint8List bytes, int delayAfterMs})>();
  final Map<int, DateTime> _lastCcSentAt = {};
  final Map<int, DateTime> _lastSysExParamSentAt = {};
  bool _txDraining = false;
  int? _lastHardwareModeId;
  int _txCount = 0;
  int _rxCount = 0;
  String _lastTxHex = '--';
  String _lastRxHex = '--';

  StreamSubscription<MidiDataReceivedEvent>? _rxSub;
  StreamSubscription<MidiSetupChange>? _setupSub;
  Completer<Uint8List?>? _inquiryCompleter;

  final StreamController<ParsedCombiDump> _combiDumpController =
      StreamController<ParsedCombiDump>.broadcast();
  final StreamController<ParsedProgramDump> _programDumpController =
      StreamController<ParsedProgramDump>.broadcast();
  final StreamController<ParsedSeqDump> _seqDumpController =
      StreamController<ParsedSeqDump>.broadcast();
  final StreamController<ParsedBankDump> _bankDumpController =
      StreamController<ParsedBankDump>.broadcast();
  final StreamController<Uint8List> _rawPacketController =
      StreamController<Uint8List>.broadcast();
  final StreamController<int> _txChannelController =
      StreamController<int>.broadcast();

  List<MidiDevice> get devices => List.unmodifiable(_devices);
  MidiDevice? get connectedDevice => _connectedDevice;
  bool get isConnected => _connectedDevice != null;
  bool get isScanning => _isScanning;
  bool get sysexVerified => _sysexVerified;
  String get identitySummary => _identitySummary;
  int get globalChannel => _globalChannel;
  String get statusMessage => _statusMessage;
  int get clockTicksReceived => _assembler.clockTicksReceived;
  int get txCount => _txCount;
  int get rxCount => _rxCount;
  String get lastTxHex => _lastTxHex;
  String get lastRxHex => _lastRxHex;
  List<String> get midiLog => List.unmodifiable(_midiLog);
  Stream<ParsedCombiDump> get onCombiDump => _combiDumpController.stream;
  Stream<ParsedProgramDump> get onProgramDump => _programDumpController.stream;
  Stream<ParsedSeqDump> get onSeqDump => _seqDumpController.stream;
  Stream<ParsedBankDump> get onBankDump => _bankDumpController.stream;
  Stream<Uint8List> get onMidiData => _rawPacketController.stream;
  Stream<int> get onTxChannelActivity => _txChannelController.stream;

  Kross2MidiService() {
    _rxSub = _midi.onMidiDataReceived?.listen((event) {
      _handleIncomingPacket(
        MidiPacket(event.message.generateData(), event.timestamp, event.device),
      );
    });
  }

  void setGlobalChannel(int chZeroBased) {
    _globalChannel = chZeroBased.clamp(0, 15);
    notifyListeners();
  }

  static bool isKorgKrossDevice(MidiDevice d) {
    final up = d.name.toUpperCase();
    return up.contains('KROSS') || up.contains('KORG');
  }

  List<MidiDevice> get krossDevices => _devices.where(isKorgKrossDevice).toList();
  bool get krossDetected => _devices.any(isKorgKrossDevice);

  Future<void> refreshDevices({bool autoConnect = true}) async {
    if (_isScanning) return;
    _isScanning = true;
    notifyListeners();
    MidiDevice? autoTarget;
    try {
      final found = await _midi.devices ?? [];
      _devices = found;
      if (_connectedDevice == null) {
        final auto = found.where(isKorgKrossDevice).toList();
        if (auto.isNotEmpty) {
          // Prioritaskan port 'KROSS2 MIDI 1' atau 'SOUND' jika tersedia
          auto.sort((a, b) {
            int score(String n) {
              final u = n.toUpperCase();
              if (u.contains('KROSS2') && u.contains('MIDI 1')) return 0;
              if (u.contains('KROSS2') && u.contains('SOUND')) return 1;
              if (u.contains('KROSS2')) return 2;
              return 3;
            }
            return score(a.name).compareTo(score(b.name));
          });
          autoTarget = auto.first;
          _statusMessage = 'KROSS 2 terdeteksi: ${autoTarget.name}';
        } else {
          _statusMessage = '${found.length} perangkat MIDI ditemukan';
        }
      }
    } catch (e, st) {
      _statusMessage = 'Gagal scan MIDI: $e';
      Kross2DiagnosticService.instance.logError(source: 'MidiService.refreshDevices', error: e, stackTrace: st);
    } finally {
      _isScanning = false;
      notifyListeners();
    }

    if (autoConnect &&
        !_userDisconnected &&
        _connectedDevice == null &&
        !_isConnecting &&
        autoTarget != null) {
      await connect(autoTarget);
    }
  }

  Future<void> connect(MidiDevice device) async {
    if (_isConnecting) return;
    _isConnecting = true;
    _userDisconnected = false;
    try {
      if (_connectedDevice != null) {
        _midi.disconnectDevice(_connectedDevice!);
      }
      _assembler.reset();
      _sysexVerified = false;
      await _midi.connectToDevice(device);
      _connectedDevice = device;
      _statusMessage = 'Terhubung: ${device.name}';
      _appendLog('CONN -> ${device.name}');
      notifyListeners();

      await testSysExHandshake();
      // Minta dump Current Program (0x74 01) setelah jeda singkat
      requestCurrentProgramDump();
    } catch (e, st) {
      _statusMessage = 'Gagal terhubung: $e';
      Kross2DiagnosticService.instance.logError(source: 'MidiService.connect', error: e, stackTrace: st);
      notifyListeners();
    } finally {
      _isConnecting = false;
    }
  }

  /// Kirim Universal Device Inquiry (F0 7E 7F 06 01 F7) dan tunggu balasan Korg ID.
  Future<bool> testSysExHandshake({Duration timeout = const Duration(seconds: 2)}) async {
    _inquiryCompleter = Completer<Uint8List?>();
    sendRaw(Kross2Protocol.universalDeviceInquiry());

    Uint8List? reply;
    try {
      reply = await _inquiryCompleter!.future.timeout(timeout);
    } catch (_) {
      reply = null;
    } finally {
      _inquiryCompleter = null;
    }

    if (reply != null) {
      final parsed = Kross2Protocol.parseIdentityReply(reply);
      if (parsed != null && parsed.isKorg) {
        _sysexVerified = true;
        _globalChannel = (parsed.globalChannel - 1).clamp(0, 15);
        _identitySummary =
            'KORG Verified (Family ${parsed.familyHex}, Ch ${parsed.globalChannel}, FW ${parsed.firmware})';
        _statusMessage = _identitySummary;
        notifyListeners();
        return true;
      }
    }

    _sysexVerified = false;
    _identitySummary = 'Timeout — cek GLOBAL > MIDI > Enable Exclusive = ON';
    notifyListeners();
    return false;
  }

  void disconnect() {
    if (_connectedDevice != null) {
      _userDisconnected = true;
      _midi.disconnectDevice(_connectedDevice!);
      _appendLog('DISC -> ${_connectedDevice!.name}');
      _connectedDevice = null;
      _sysexVerified = false;
      _statusMessage = 'Koneksi MIDI diputus';
      notifyListeners();
    }
  }

  /// Validasi paket SysEx sebelum TX untuk mencegah `KORG SysEx ERROR: Data Load Error (0x24)`.
  String? _validateSysExForTx(Uint8List bytes) {
    if (bytes.isEmpty) return 'Empty packet';
    if (bytes.first != 0xF0) return null; // Bukan SysEx (mis. CC/PC)
    if (bytes.length < 3 || bytes.last != 0xF7) {
      return 'Invalid SysEx framing (missing F7 or too short)';
    }
    for (var i = 1; i < bytes.length - 1; i++) {
      if (bytes[i] > 0x7F) {
        return 'Non-7-bit SysEx payload byte 0x${bytes[i].toRadixString(16)} at [$i]';
      }
    }
    // Korg Kross 2 Parameter Change (0x41): wajib 17-byte (4B val) atau 18-byte (5B val)
    if (bytes.length >= 8 && bytes[1] == 0x42 && bytes[5] == 0x49 && bytes[6] == 0x41) {
      if (bytes.length != 17 && bytes.length != 18) {
        return 'Invalid 0x41 SysEx length ${bytes.length} (expected 17 or 18)';
      }
      if (bytes[7] == 0x03 && bytes.length != 18) {
        return 'Program 0x41 SysEx must be 18 bytes (got ${bytes.length})';
      }
    }
    return null;
  }

  /// Kirim paket MIDI/SysEx melalui antrean dengan jeda pacing 15–30ms.
  void send(Uint8List bytes, {int delayAfterMs = 15}) {
    if (bytes.isEmpty) return;
    final validationErr = _validateSysExForTx(bytes);
    if (validationErr != null) {
      _appendLog('[TX BLOCKED] $validationErr');
      Kross2DiagnosticService.instance.logMidiTx(bytes, note: 'TX_BLOCKED: $validationErr', isError: true);
      return;
    }
    final hex = _hex(bytes);
    _lastTxHex = hex;
    _txCount++;

    // Deteksi channel MIDI untuk LED aktivitas TX di Channel Bar
    final status = bytes.first;
    if (status >= 0x80 && status <= 0xEF) {
      _txChannelController.add(status & 0x0F);
    } else if (status == 0xF0) {
      _txChannelController.add(_globalChannel);
    }

    if (_connectedDevice == null) {
      _appendLog('[OFFLINE TX] $hex');
      Kross2DiagnosticService.instance.logMidiTx(bytes, note: 'OFFLINE');
      return;
    }

    _txQueue.add((bytes: bytes, delayAfterMs: delayAfterMs));
    _appendLog('TX -> $hex');
    Kross2DiagnosticService.instance.logMidiTx(bytes);
    if (!_txDraining) {
      _drainTxQueue();
    }
  }

  Future<void> _drainTxQueue() async {
    _txDraining = true;
    try {
      while (_txQueue.isNotEmpty) {
        final item = _txQueue.removeFirst();
        final dev = _connectedDevice;
        if (dev == null) {
          _txQueue.clear();
          break;
        }
        try {
          _midi.sendData(item.bytes, deviceId: dev.id);
        } catch (e, st) {
          Kross2DiagnosticService.instance.logError(source: 'MidiService.sendData', error: e, stackTrace: st);
          Kross2DiagnosticService.instance.logMidiTx(item.bytes, note: 'SEND_ERROR: $e', isError: true);
        }
        if (_txQueue.isNotEmpty || item.delayAfterMs > 0) {
          await Future.delayed(Duration(milliseconds: item.delayAfterMs.clamp(5, 100)));
        }
      }
    } finally {
      _txDraining = false;
    }
  }

  void sendRaw(Uint8List bytes, {int delayAfterMs = 15}) =>
      send(bytes, delayAfterMs: delayAfterMs);

  /// Alias pengiriman paket SysEx mentah.
  void sendSysEx(Uint8List bytes, {int delayAfterMs = 18}) =>
      send(bytes, delayAfterMs: delayAfterMs);

  /// Kirim nilai parameter menggunakan override dari [CustomMappingService] jika `paramId` sudah di-assign.
  /// Mengembalikan `true` jika override ditemukan dan paket terkirim; `false` agar pemanggil memakai default.
  bool sendCustomMappedParam(String paramId, int value, {bool bypassThrottle = true}) {
    final mapping = CustomMappingService.instance.mappingFor(paramId);
    if (mapping == null) return false;
    final bytes = mapping.buildTxPacket(_globalChannel, value);
    if (mapping.protocol == CustomMappingProtocol.cc && bytes.length >= 3) {
      sendControlChange(bytes[0] & 0x0F, bytes[1] & 0x7F, bytes[2] & 0x7F, bypassThrottle: bypassThrottle);
    } else {
      sendSysExRealtime(paramId.hashCode & 0x7FFFFFFF, bytes, bypassThrottle: bypassThrottle);
    }
    return true;
  }

  /// Kirim pesan MIDI Note / All Notes Off instan tanpa antrean pacing (untuk Step Sequencer real-time).
  void _sendChannelMessageRealtime(Uint8List bytes) {
    if (bytes.isEmpty) return;
    final hex = _hex(bytes);
    _lastTxHex = hex;
    _txCount++;
    final status = bytes.first;
    if (status >= 0x80 && status <= 0xEF) {
      _txChannelController.add(status & 0x0F);
    }
    if (_connectedDevice == null) {
      _appendLog('[OFFLINE TX] $hex');
      Kross2DiagnosticService.instance.logMidiTx(bytes, note: 'OFFLINE');
      return;
    }
    try {
      _midi.sendData(bytes, deviceId: _connectedDevice!.id);
      _appendLog('TX -> $hex');
      Kross2DiagnosticService.instance.logMidiTx(bytes);
    } catch (e, st) {
      Kross2DiagnosticService.instance.logError(source: 'MidiService.sendNoteRealtime', error: e, stackTrace: st);
      Kross2DiagnosticService.instance.logMidiTx(bytes, note: 'SEND_ERROR: $e', isError: true);
    }
  }

  /// Kirim MIDI Note On (`0x90 + ch`, `note`, `velocity`) real-time tanpa jeda antrean SysEx.
  void sendNoteOn(int channelZeroBased, int note, int velocity) {
    final ch = channelZeroBased & 0x0F;
    _sendChannelMessageRealtime(Uint8List.fromList([
      0x90 | ch,
      note.clamp(0, 127),
      velocity.clamp(0, 127),
    ]));
  }

  /// Kirim MIDI Note Off (`0x80 + ch`, `note`, `velocity`) real-time tanpa jeda antrean SysEx.
  void sendNoteOff(int channelZeroBased, int note, {int velocity = 0}) {
    final ch = channelZeroBased & 0x0F;
    _sendChannelMessageRealtime(Uint8List.fromList([
      0x80 | ch,
      note.clamp(0, 127),
      velocity.clamp(0, 127),
    ]));
  }

  /// Kirim MIDI All Notes Off (`CC#123`, `0xB0 + ch`, `0x7B`, `0x00`) untuk mencegah nada menggantung.
  void sendAllNotesOff(int channelZeroBased) {
    final ch = channelZeroBased & 0x0F;
    _sendChannelMessageRealtime(Uint8List.fromList([
      0xB0 | ch,
      Kross2Protocol.ccAllNotesOff,
      0x00,
    ]));
  }

  /// Kirim SysEx Parameter Change real-time untuk putaran knob (misal Tone Adjust 02 00 15 00)
  /// dengan throttling ringan ~12ms per `paramKey` agar instan tanpa lag antrean.
  void sendSysExRealtime(int paramKey, Uint8List bytes, {bool bypassThrottle = false}) {
    if (bytes.isEmpty) return;
    final validationErr = _validateSysExForTx(bytes);
    if (validationErr != null) {
      _appendLog('[TX BLOCKED] $validationErr');
      Kross2DiagnosticService.instance.logMidiTx(bytes, note: 'TX_BLOCKED: $validationErr', isError: true);
      return;
    }
    final now = DateTime.now();
    if (!bypassThrottle) {
      final prev = _lastSysExParamSentAt[paramKey];
      if (prev != null && now.difference(prev).inMilliseconds < 12) {
        return;
      }
      _lastSysExParamSentAt[paramKey] = now;
    }

    final hex = _hex(bytes);
    _lastTxHex = hex;
    _txCount++;
    _txChannelController.add(_globalChannel);

    if (_connectedDevice == null) {
      _appendLog('[OFFLINE TX] $hex');
      Kross2DiagnosticService.instance.logMidiTx(bytes, note: 'OFFLINE');
      return;
    }
    try {
      _midi.sendData(bytes, deviceId: _connectedDevice!.id);
      _appendLog('TX -> $hex');
      Kross2DiagnosticService.instance.logMidiTx(bytes);
    } catch (e, st) {
      Kross2DiagnosticService.instance.logError(source: 'MidiService.sendSysExRealtime', error: e, stackTrace: st);
      Kross2DiagnosticService.instance.logMidiTx(bytes, note: 'SEND_ERROR: $e', isError: true);
    }
  }

  /// Kirim MIDI CC secara live/real-time dengan throttling ringan ~12ms agar knob responsif
  /// tanpa membanjiri port USB MIDI dan tidak terjebak di belakang antrean dump SysEx.
  void sendControlChange(
    int channelZeroBased,
    int cc,
    int value, {
    int delayAfterMs = 0,
    bool bypassThrottle = false,
  }) {
    final key = ((channelZeroBased & 0x0F) << 8) | (cc & 0x7F);
    final now = DateTime.now();
    if (!bypassThrottle) {
      final prev = _lastCcSentAt[key];
      if (prev != null && now.difference(prev).inMilliseconds < 12) {
        return;
      }
      _lastCcSentAt[key] = now;
    }

    final bytes = Kross2Protocol.controlChange(channelZeroBased, cc, value);
    if (delayAfterMs > 0) {
      send(bytes, delayAfterMs: delayAfterMs);
      return;
    }

    // Jalur live langsung untuk knob & fader real-time
    final hex = _hex(bytes);
    _lastTxHex = hex;
    _txCount++;
    _txChannelController.add(channelZeroBased & 0x0F);

    if (_connectedDevice == null) {
      _appendLog('[OFFLINE TX] $hex');
      Kross2DiagnosticService.instance.logMidiTx(bytes, note: 'OFFLINE');
      return;
    }
    try {
      _midi.sendData(bytes, deviceId: _connectedDevice!.id);
      _appendLog('TX -> $hex');
      Kross2DiagnosticService.instance.logMidiTx(bytes);
    } catch (e, st) {
      Kross2DiagnosticService.instance.logError(source: 'MidiService.sendCC', error: e, stackTrace: st);
      Kross2DiagnosticService.instance.logMidiTx(bytes, note: 'SEND_ERROR: $e', isError: true);
    }
  }

  void sendBankAndProgram({
    required int msb,
    required int lsb,
    required int program,
    int? channelZeroBased,
  }) {
    final ch = channelZeroBased ?? _globalChannel;
    final msgs = Kross2Protocol.bankSelectAndProgramChange(
      channelZeroBased: ch,
      msb: msb,
      lsb: lsb,
      program: program,
    );
    // CC#000 (15ms) -> CC#032 (15ms) -> Program Change (40ms stabilisasi sebelum Dump Request 0x74)
    send(msgs[0], delayAfterMs: 15);
    send(msgs[1], delayAfterMs: 15);
    send(msgs[2], delayAfterMs: 40);
  }

  void switchMode(int modeId, {bool force = false}) {
    // Hindari mengirim 0x4E berulang kali jika hardware sudah di mode tujuan
    if (!force && _lastHardwareModeId == modeId) return;
    _lastHardwareModeId = modeId;
    send(Kross2Protocol.modeChange(_globalChannel, modeId), delayAfterMs: 25);
  }

  void requestCurrentProgramDump() {
    send(Kross2Protocol.currentProgramDumpRequest(_globalChannel), delayAfterMs: 25);
  }

  void requestCurrentCombiDump() {
    send(Kross2Protocol.currentCombiDumpRequest(_globalChannel), delayAfterMs: 25);
  }

  void requestCurrentSeqDump() {
    send(Kross2Protocol.currentSeqDumpRequest(_globalChannel), delayAfterMs: 25);
  }

  void requestGlobalDump() {
    send(Kross2Protocol.globalSettingsDumpRequest(_globalChannel), delayAfterMs: 30);
  }

  void requestUserProgramBankDump({int userBankIndex = 0}) {
    send(Kross2Protocol.userProgramBankDumpRequest(_globalChannel, userBankIndex: userBankIndex), delayAfterMs: 20);
  }

  void requestUserCombiBankDump({int userBankIndex = 0}) {
    send(Kross2Protocol.userCombiBankDumpRequest(_globalChannel, userBankIndex: userBankIndex), delayAfterMs: 20);
  }

  void requestFavoritesBankDump({int bankIndex = 0}) {
    send(Kross2Protocol.favoritesBankDumpRequest(_globalChannel, bankIndex: bankIndex), delayAfterMs: 20);
  }

  void sendTranspose(int semitones) {
    for (final msg in Kross2Protocol.coarseTransposeRpn(_globalChannel, semitones)) {
      sendRaw(msg);
    }
  }

  void sendAllSoundOff() {
    for (int ch = 0; ch < 16; ch++) {
      sendControlChange(ch, Kross2Protocol.ccAllSoundOff, 0, bypassThrottle: true);
      sendControlChange(ch, Kross2Protocol.ccAllNotesOff, 0, bypassThrottle: true);
    }
  }

  /// Kirim Program Change real-time pada channel tertentu (tanpa antrean SysEx).
  void sendProgramChangeRealtime(int channelZeroBased, int program) {
    final ch = channelZeroBased & 0x0F;
    final p = program.clamp(0, 127);
    _sendRealtimeChannelBytes(ch, Uint8List.fromList([0xC0 | ch, p]));
  }

  /// Kirim Pitch Bend 14-bit real-time pada channel tertentu.
  void sendPitchBendRealtime(int channelZeroBased, int lsb, int msb) {
    final ch = channelZeroBased & 0x0F;
    _sendRealtimeChannelBytes(ch, Uint8List.fromList([0xE0 | ch, lsb & 0x7F, msb & 0x7F]));
  }

  /// Matikan semua nada aktif pada satu channel tertentu (CC#123 All Notes Off).
  void sendChannelAllNotesOff(int channelZeroBased) {
    sendControlChange(channelZeroBased & 0x0F, Kross2Protocol.ccAllNotesOff, 0, bypassThrottle: true);
  }

  void _sendRealtimeChannelBytes(int ch, Uint8List bytes) {
    _txCount++;
    _lastTxHex = _hex(bytes);
    _txChannelController.add(ch);
    final dev = _connectedDevice;
    if (dev == null) return;
    try {
      _midi.sendData(bytes, deviceId: dev.id);
    } catch (e, st) {
      Kross2DiagnosticService.instance.logError(source: 'MidiService.realtime', error: e, stackTrace: st);
    }
  }

  void _handleIncomingPacket(MidiPacket packet) {
    if (packet.data.isEmpty) return;

    // Gunakan Stream Assembler untuk memfilter 0xF8 Clock & merakit SysEx utuh
    final messages = _assembler.feed(packet.data);
    for (final data in messages) {
      if (data.isEmpty) continue;
      _rxCount++;
      _lastRxHex = _hex(data);
      _rawPacketController.add(data);
      _appendLog('RX <- $_lastRxHex');
      Kross2DiagnosticService.instance.logMidiRx(data);

      if (data.first == 0xF0 && data.last == 0xF7) {
        // Tangani KORG SysEx Error (0x24 Data Load Error / 0x26) tanpa memicu retry loop
        if (data.length >= 8 && data[1] == 0x42 && data[5] == 0x49 && (data[6] == 0x24 || data[6] == 0x26)) {
          _statusMessage = 'KORG SysEx Error 0x${data[6].toRadixString(16).toUpperCase()} (diabaikan tanpa retry)';
          notifyListeners();
          continue;
        }
        // Cek Universal Identity Reply
        final idReply = Kross2Protocol.parseIdentityReply(data);
        if (idReply != null && _inquiryCompleter != null && !_inquiryCompleter!.isCompleted) {
          _inquiryCompleter!.complete(data);
        }

        final hwEv = Kross2Protocol.parseHardwareEvent(data);
        if (hwEv != null && hwEv.type == 'mode') {
          _lastHardwareModeId = hwEv.value;
        }

        final prog = Kross2SysExParser.tryParseCurrentProgram(data);
        if (prog != null) {
          _statusMessage = 'Sync Prog: ${prog.patchName}';
          _programDumpController.add(prog);
          notifyListeners();
        }

        final combi = Kross2SysExParser.tryParseCurrentCombi(data);
        if (combi != null) {
          _statusMessage = 'Sync Combi: ${combi.patchName}';
          _combiDumpController.add(combi);
          notifyListeners();
        }

        final seq = Kross2SysExParser.tryParseCurrentSeq(data);
        if (seq != null) {
          _statusMessage = 'Sync Seq: ${seq.songName}';
          _seqDumpController.add(seq);
          notifyListeners();
        }

        final bank = Kross2SysExParser.tryParseBankDump(data);
        if (bank != null && bank.names.isNotEmpty) {
          _statusMessage = 'Sync Bank (type 0x${bank.objType.toRadixString(16)}): ${bank.names.length} slot';
          _bankDumpController.add(bank);
          notifyListeners();
        }
      }
    }
  }

  void _appendLog(String entry) {
    final now = DateTime.now();
    final ts =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}:${now.second.toString().padLeft(2, '0')}';
    _midiLog.insert(0, '[$ts] $entry');
    if (_midiLog.length > 100) _midiLog.removeLast();
    notifyListeners();
  }

  String _hex(Uint8List bytes) {
    final limit = bytes.length > 16 ? 16 : bytes.length;
    final head = bytes
        .sublist(0, limit)
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
    return bytes.length > 16 ? '$head ... (${bytes.length}B)' : head;
  }

  @override
  void dispose() {
    _rxSub?.cancel();
    _setupSub?.cancel();
    _combiDumpController.close();
    _programDumpController.close();
    _seqDumpController.close();
    _bankDumpController.close();
    _rawPacketController.close();
    _txChannelController.close();
    if (_connectedDevice != null) {
      _midi.disconnectDevice(_connectedDevice!);
    }
    super.dispose();
  }
}

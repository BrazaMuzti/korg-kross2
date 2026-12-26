import 'dart:collection';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../kross2/kross2_effects_catalog.dart';
import '../kross2/kross2_protocol.dart';
import '../midi/kross2_midi_service.dart';
import 'kross2_learn_models.dart';

export 'kross2_learn_models.dart';

enum MidiLogDirection { tx, rx }

/// Mode tampilan Panel Diagnosis agar pengguna tetap bisa mengoperasikan aplikasi utama:
/// - [closed]: tidak ditampilkan sebagai overlay (buka lewat modal penuh).
/// - [floating]: panel melayang draggable & resizable (atau compact mini-bar di layar kecil).
/// - [dockedRight]: Side Panel split di sisi kanan layar lebar (Desktop/Tablet).
enum DiagnosticOverlayMode { closed, floating, dockedRight }

class MidiFlightRecord {
  final DateTime timestamp;
  final MidiLogDirection direction;
  final Uint8List bytes;
  final String hex;
  final String summary;
  final bool isSysEx;
  final bool isError;
  final String? note;

  const MidiFlightRecord({
    required this.timestamp,
    required this.direction,
    required this.bytes,
    required this.hex,
    required this.summary,
    required this.isSysEx,
    this.isError = false,
    this.note,
  });

  String get formattedTime {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    final ms = timestamp.millisecond.toString().padLeft(3, '0');
    return '$h:$m:$s.$ms';
  }
}

class DiagnosticErrorRecord {
  final DateTime timestamp;
  final String source;
  final String message;
  final String stackTrace;

  const DiagnosticErrorRecord({
    required this.timestamp,
    required this.source,
    required this.message,
    required this.stackTrace,
  });

  String get formattedTime {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}

class HardwareSelfTestResult {
  final DateTime runAt;
  final List<String> detectedPorts;
  final String? connectedPort;
  final bool handshakePassed;
  final int? latencyMs;
  final String identitySummary;
  final String recommendation;

  const HardwareSelfTestResult({
    required this.runAt,
    required this.detectedPorts,
    required this.connectedPort,
    required this.handshakePassed,
    required this.latencyMs,
    required this.identitySummary,
    required this.recommendation,
  });
}

/// Singleton Diagnostic & Automated Error Reporter untuk Korg KROSS 2 Controller.
/// - Menangkap FlutterError & PlatformDispatcher uncaught errors
/// - MIDI/SysEx Flight Recorder (circular buffer 200 entri dengan decoder ringkas)
/// - Hardware Handshake & Port Audit
/// - Markdown Report Generator + ekspor file ke folder `logs/`.
class Kross2DiagnosticService extends ChangeNotifier {
  Kross2DiagnosticService._();
  static final Kross2DiagnosticService instance = Kross2DiagnosticService._();

  static const int maxMidiBuffer = 200;
  static const int maxErrorBuffer = 80;

  final ListQueue<MidiFlightRecord> _midiBuffer = ListQueue<MidiFlightRecord>();
  final ListQueue<DiagnosticErrorRecord> _errorLogs = ListQueue<DiagnosticErrorRecord>();

  // --- SysEx/CC Learn Mode State ---
  final List<LearnCaptureRow> _learnRows = [];
  String? _activeLearnRowId;
  bool _learnAutoNext = true;
  String _learnContextTitle = '17-1 IFX1 (S03: Stereo Limiter)';
  int _learnRowSeq = 0;

  // --- Shared Float / Split Overlay State (single stream across Full Dialog <-> Float/Split) ---
  DiagnosticOverlayMode _overlayMode = DiagnosticOverlayMode.closed;
  int _overlayTabIndex = 1; // Default ke Tab 2: SysEx/CC Learn saat di-pin
  bool _overlayCollapsed = false;
  Offset? _floatingOffset;
  Size _floatingSize = const Size(520, 560);
  double _dockedWidth = 440;

  HardwareSelfTestResult? _lastSelfTest;
  bool _hasUnreadAlert = false;
  bool _isRunningSelfTest = false;
  DateTime? _lastErrorTime;
  String? _lastErrorLogPath;

  List<MidiFlightRecord> get midiLogs => List.unmodifiable(_midiBuffer);
  List<DiagnosticErrorRecord> get errorLogs => List.unmodifiable(_errorLogs);
  List<LearnCaptureRow> get learnRows => List.unmodifiable(_learnRows);
  String? get activeLearnRowId => _activeLearnRowId;
  bool get isLearnListening => _activeLearnRowId != null;
  bool get learnAutoNext => _learnAutoNext;
  String get learnContextTitle => _learnContextTitle;
  int get learnCapturedCount => _learnRows.where((r) => r.isCaptured).length;
  DiagnosticOverlayMode get overlayMode => _overlayMode;
  bool get isOverlayOpen => _overlayMode != DiagnosticOverlayMode.closed;
  int get overlayTabIndex => _overlayTabIndex;
  bool get overlayCollapsed => _overlayCollapsed;
  Offset? get floatingOffset => _floatingOffset;
  Size get floatingSize => _floatingSize;
  double get dockedWidth => _dockedWidth;

  /// Hex RX terbaru dari stream tunggal [Kross2DiagnosticService] (untuk Mini-Bar / Collapsed Bar).
  String get lastRxHex {
    for (final rec in _midiBuffer) {
      if (rec.direction == MidiLogDirection.rx) return rec.hex;
    }
    return '--';
  }

  /// Ringkasan RX terbaru (mis. `SysEx 0x41 Param` atau `CC#093 = 127`).
  String get lastRxSummary {
    for (final rec in _midiBuffer) {
      if (rec.direction == MidiLogDirection.rx) return rec.summary;
    }
    return 'Menunggu RX MIDI/SysEx...';
  }

  HardwareSelfTestResult? get lastSelfTest => _lastSelfTest;
  bool get hasUnreadAlert => _hasUnreadAlert;
  bool get isRunningSelfTest => _isRunningSelfTest;
  DateTime? get lastErrorTime => _lastErrorTime;
  String? get lastErrorLogPath => _lastErrorLogPath;

  /// Pasang hook global pada FlutterError & PlatformDispatcher.
  void installGlobalErrorHooks() {
    final prevFlutterOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      logError(
        source: 'FlutterError',
        error: details.exception,
        stackTrace: details.stack,
      );
      if (prevFlutterOnError != null) {
        prevFlutterOnError(details);
      } else {
        FlutterError.presentError(details);
      }
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      logError(
        source: 'PlatformDispatcher',
        error: error,
        stackTrace: stack,
      );
      return true;
    };
  }

  void clearUnreadAlert() {
    if (_hasUnreadAlert) {
      _hasUnreadAlert = false;
      notifyListeners();
    }
  }

  void clearMidiLogs() {
    _midiBuffer.clear();
    notifyListeners();
  }

  void clearErrorLogs() {
    _errorLogs.clear();
    _hasUnreadAlert = false;
    notifyListeners();
  }

  void logError({
    required String source,
    required Object error,
    StackTrace? stackTrace,
  }) {
    final stackLines = (stackTrace?.toString() ?? '(no stack trace)')
        .split('\n')
        .take(10)
        .join('\n');
    final rec = DiagnosticErrorRecord(
      timestamp: DateTime.now(),
      source: source,
      message: error.toString(),
      stackTrace: stackLines,
    );
    _errorLogs.addFirst(rec);
    while (_errorLogs.length > maxErrorBuffer) {
      _errorLogs.removeLast();
    }
    _hasUnreadAlert = true;
    _lastErrorTime = rec.timestamp;
    _autoSaveLastErrorLogSync('$source: ${rec.message}');
    try {
      if (SchedulerBinding.instance.schedulerPhase == SchedulerPhase.persistentCallbacks) {
        SchedulerBinding.instance.addPostFrameCallback((_) => notifyListeners());
        return;
      }
    } catch (_) {
      // Fallback untuk pure unit test tanpa Flutter binding.
    }
    notifyListeners();
  }

  void logMidiTx(Uint8List bytes, {String? note, bool isError = false}) {
    _pushMidi(MidiLogDirection.tx, bytes, note: note, isError: isError);
  }

  void logMidiRx(Uint8List bytes, {String? note, bool isError = false}) {
    _tryCaptureLearnRx(bytes);
    _pushMidi(MidiLogDirection.rx, bytes, note: note, isError: isError);
  }

  // =========================================================================
  // SysEx / MIDI CC LEARN MODE (Passive RX Sniffer di Panel Diagnosis)
  // =========================================================================

  void setLearnContextTitle(String title) {
    _learnContextTitle = title.trim();
    notifyListeners();
  }

  void setLearnAutoNext(bool enabled) {
    if (_learnAutoNext == enabled) return;
    _learnAutoNext = enabled;
    notifyListeners();
  }

  LearnCaptureRow addLearnRow({
    required String paramName,
    String? sectionPrefix,
    String? paramKey,
    bool startListening = false,
  }) {
    final cleanName = paramName.trim();
    final row = LearnCaptureRow(
      id: 'learn_${++_learnRowSeq}',
      sectionPrefix: (sectionPrefix ?? _learnContextTitle).trim(),
      paramName: cleanName.isEmpty ? 'Param #${_learnRows.length}' : cleanName,
      paramKey: paramKey,
    );
    _learnRows.add(row);
    if (startListening) {
      _activeLearnRowId = row.id;
    }
    notifyListeners();
    return row;
  }

  /// Muat daftar parameter berurutan dari efek aktif/terpilih (mis. S03: Stereo Limiter pada IFX1).
  void loadEffectLearnQueue({
    required String slotName,
    required bool isMfx,
    required int slotIndex,
    required int effectTypeId,
    bool startFirst = false,
  }) {
    final entry = Kross2Catalog.effectById(effectTypeId);
    final menuCode = isMfx ? '18-${slotIndex + 2}' : '17-${slotIndex + 1}';
    final prefix = '$menuCode $slotName (${entry.code} ${entry.name})';
    _learnContextTitle = prefix;
    _learnRows.clear();
    _activeLearnRowId = null;

    final schema = effectTypeId == 0
        ? const <Map<String, dynamic>>[]
        : Kross2EffectSchemas.schemaForEffectId(effectTypeId);

    if (schema.isEmpty) {
      _learnRows.add(LearnCaptureRow(
        id: 'learn_${++_learnRowSeq}',
        sectionPrefix: prefix,
        paramName: 'Effect Select',
        paramKey: 'effect_select',
      ));
    } else {
      for (final param in schema) {
        final label = (param['label'] as String?) ?? 'Param';
        final key = param['key'] as String?;
        _learnRows.add(LearnCaptureRow(
          id: 'learn_${++_learnRowSeq}',
          sectionPrefix: prefix,
          paramName: label,
          paramKey: key,
        ));
      }
    }

    if (startFirst && _learnRows.isNotEmpty) {
      _activeLearnRowId = _learnRows.first.id;
    }
    notifyListeners();
  }

  /// Katalog preset konteks/menu untuk wide modal selector di tab `2. SysEx/CC Learn`.
  static const List<({String id, String code, String title, String category, String badge})> learnPresetCatalog = [
    (id: '16-1_bus', code: '16-1', title: 'Prog — 16-1 BUS', category: 'IFX/MFX', badge: 'PROG'),
    (id: '16-2_send', code: '16-2', title: 'Prog — 16-2 SEND', category: 'IFX/MFX', badge: 'PROG'),
    (id: '16-3_ifx1', code: '16-3', title: 'Prog — 16-3/4 IFX1 Setup', category: 'IFX/MFX', badge: 'PROG'),
    (id: '18-1_mfx', code: '18-1', title: 'Prog — 18-1 MFX Setup', category: 'IFX/MFX', badge: 'PROG'),
    (id: 'prog_play', code: 'P-A1', title: 'Prog A. Play — Tone / EG / Mixer', category: 'PROG', badge: 'PROG'),
    (id: 'prog_basic', code: 'P-B1', title: 'Prog B. Basic & Scale', category: 'PROG', badge: 'PROG'),
    (id: 'prog_e_step', code: 'P-E', title: 'Prog E. Step (Step Sequencer — Detune & BUS 1/2)', category: 'PROG', badge: 'E. Step'),
    (id: 'combi_mixer', code: 'C-A1', title: 'Combi A. Play — Timbre Mixer', category: 'COMBI', badge: '16 Ch'),
    (id: 'combi_arp', code: 'C-A2', title: 'Combi A. Play — Arp A & B', category: 'ARP', badge: 'COMBI'),
    (id: 'combi_arp_run', code: 'C-RUN', title: 'Run 1–16 (Assign Timbre ke Arpeggiator A & B)', category: 'ARP', badge: '16 Ch'),
    (id: 'combi_arp_scan', code: 'C-SCN', title: 'Combi A. Play — ARP Scan Zone A & B', category: 'ARP', badge: 'COMBI'),
    (id: 'combi_audio_ctrl', code: 'C-AUD', title: 'Combi A. Play — Audio / Controller', category: 'AUDIO/CTRL', badge: 'COMBI'),
    (id: 'combi_realtime', code: 'C-RT', title: 'Combi A. Play — Realtime Controls', category: 'AUDIO/CTRL', badge: 'COMBI'),
    (id: 'combi_timbre', code: 'C-B', title: 'Combi B. Timbre Parameter (All)', category: 'COMBI', badge: '16 Ch'),
    (id: 'combi_b_tone_adjust', code: 'C-B1', title: 'Combi B. Timbre — Tone Adjust', category: 'COMBI', badge: 'B. Timbre'),
    (id: 'combi_b_midi_osc', code: 'C-B2', title: 'Combi B. Timbre — MIDI / OSC', category: 'COMBI', badge: 'B. Timbre'),
    (id: 'combi_b_pitch_other', code: 'C-B3', title: 'Combi B. Timbre — Pitch / Other', category: 'COMBI', badge: 'B. Timbre'),
    (id: 'combi_b_delay', code: 'C-B4', title: 'Combi B. Timbre — Delay', category: 'COMBI', badge: 'B. Timbre'),
    (id: 'combi_midi_filter', code: 'C-B5', title: 'Combi B. Timbre — MIDI Filter', category: 'COMBI', badge: 'B. Timbre'),
    (id: 'combi_c_key_vel', code: 'C-C', title: 'Combi C. Key/Vel Zone', category: 'COMBI', badge: '16 Ch'),
    (id: 'combi_d_drum_track', code: 'C-D', title: 'Combi D. Drum Track', category: 'COMBI', badge: 'COMBI'),
    (id: 'combi_e_step', code: 'C-E', title: 'Combi E. Step (Step Sequencer — Pan & Tone 12–01)', category: 'COMBI', badge: 'E. Step'),
    (id: 'step_seq_bitmask', code: 'S-BM', title: 'Step Seq (Step 1–64 / Tone Bitmask)', category: 'COMBI', badge: '64 Step'),
    (id: 'dkit_ifx_patch', code: 'DKIT', title: 'DKit IFX Patch (IFX1–IFX5)', category: 'IFX/MFX', badge: 'IFX'),
    (id: 'combi_f_ifx', code: 'C-F1', title: 'Combi F. IFX — Setup, Routing & Control Ch', category: 'IFX/MFX', badge: 'COMBI'),
    (id: 'combi_f_ifx_timbre', code: 'C-F2', title: 'Combi F. IFX — Timbre 1–16 Bus / Send / DKit Patch', category: 'IFX/MFX', badge: '16 Ch'),
    (id: 'combi_g_mfx', code: 'C-G', title: 'Combi G. MFX', category: 'IFX/MFX', badge: 'COMBI'),
    (id: 'global_basic', code: 'GLB', title: 'Global — Basic, Tuning & MIDI', category: 'GLOBAL', badge: 'GLOBAL'),
  ];

  static const List<String> learnPresetCategories = [
    'ALL',
    'PROG',
    'COMBI',
    'ARP',
    'AUDIO/CTRL',
    'IFX/MFX',
    'GLOBAL',
  ];

  /// Muat preset daftar parameter Routing (16-1 BUS, 16-2 SEND, 16-3/4 IFX, 18-1 MFX) & Combi/Global.
  void loadRoutingLearnPreset(String presetId) {
    _learnRows.clear();
    _activeLearnRowId = null;
    late final String prefix;
    late final List<String> params;

    switch (presetId) {
      case '16-1_bus':
        prefix = '16-1 BUS';
        params = ['Bus Select', 'FX Control Bus', 'Use Drum Kit Setting'];
        break;
      case '16-2_send':
        prefix = '16-2 SEND';
        params = [
          'OSC1 Send 1 to MFX1',
          'OSC1 Send 2 to MFX2',
          'OSC2 Send 1 to MFX1',
          'OSC2 Send 2 to MFX2',
        ];
        break;
      case '16-3_ifx1':
        prefix = '16-3/4 IFX1 Setup';
        params = [
          'Effect Select',
          'On/Off',
          'Pan',
          'Bus Select',
          'Send 1 (MFX1)',
          'Send 2 (MFX2)',
          'FX Control Bus',
          'Chain On/Off',
          'Chain To',
        ];
        break;
      case 'combi_mixer':
        prefix = 'Combi A. Play — Timbre Mixer';
        params = [
          'Timbre 1 Status (INT/OFF/EXT)',
          'Timbre 1 Program Select',
          'Timbre 1 Volume',
          'Timbre 1 Pan',
          'Timbre 1 Mute',
          'Timbre 1 Solo',
          'Pad Sampler On/Off',
          'Step Seq On/Off',
        ];
        break;
      case 'combi_arp':
        prefix = 'Combi A. Play — Arp A & B';
        params = [
          'Arp A Run',
          'Arp B Run',
          'Arp A Pattern',
          'Arp B Pattern',
          'Arp A Resolution',
          'Arp B Resolution',
          'Arp Gate',
          'Arp Velocity',
          'Arp Swing',
          'Arp Sort',
          'Arp Latch',
          'Arp Key Sync',
          'Arp Keyboard',
        ];
        break;
      case 'prog_play':
        prefix = 'Prog A. Play — Main';
        params = [
          'SW1 On/Off',
          'SW2 On/Off',
          'Tone Cutoff',
          'Tone Resonance',
          'Tone EG Int',
          'Tone Vel. Int',
          'EG Attack',
          'EG Decay',
          'EG Sustain',
          'EG Release',
        ];
        break;
      case 'prog_basic':
        prefix = 'Prog B. Basic & Scale';
        params = [
          'Oscillator Mode',
          'Voice Assign (Poly/Mono)',
          'Hold',
          'Scale Type',
          'Scale Key',
          'Scale Random',
          'Unison On/Off',
        ];
        break;
      case 'combi_arp_run':
        prefix = 'Combi A. Play — Run 1–16 (Assign Timbre ke Arpeggiator A & B)';
        params = [
          for (int ch = 1; ch <= 16; ch++) 'Timbre ${ch.toString().padLeft(2, '0')} Run A/B',
        ];
        break;
      case 'combi_arp_scan':
        prefix = 'Combi A. Play — ARP Scan Zone A & B';
        params = [
          'Scan Zone A Bottom Key',
          'Scan Zone A Top Key',
          'Scan Zone A Bottom Velocity',
          'Scan Zone A Top Velocity',
          'Scan Zone B Bottom Key',
          'Scan Zone B Top Key',
          'Scan Zone B Bottom Velocity',
          'Scan Zone B Top Velocity',
        ];
        break;
      case 'combi_audio_ctrl':
        prefix = 'Combi A. Play — Audio / Controller';
        params = [
          'Use Global Audio In Setting',
          'Active Input (LINE / MIC)',
          'LINE Play/Mute',
          'LINE Level',
          'LINE Pan (Audio In - Line Global)',
          'LINE Send 1 (MFX1)',
          'LINE Send 2 (MFX2)',
          'LINE Bus Select',
          'LINE FX Control Bus',
          'MIC Play/Mute',
          'MIC Level',
          'MIC Pan',
          'MIC Send 1 (MFX1)',
          'MIC Send 2 (MFX2)',
          'MIC Bus Select',
          'MIC FX Control Bus',
          'SW1 On/Off',
          'SW1 Assign',
          'SW1 Mode',
          'SW2 On/Off',
          'SW2 Assign',
          'SW2 Mode',
          'Realtime Control Group',
          'Octave (Off / -1)',
        ];
        break;
      case 'combi_b_tone_adjust':
        prefix = 'Combi B. Timbre — Tone Adjust';
        params = [
          'Scale Type',
          'Scale Key',
          'Scale Random',
          'Tone Cutoff',
          'Tone Resonance',
          'Tone EG Intensity',
          'Tone Vel. Intensity',
          'EG Attack',
          'EG Decay',
          'EG Sustain',
          'EG Release',
        ];
        break;
      case 'combi_b_midi_osc':
        prefix = 'Combi B. Timbre — MIDI / OSC';
        params = [
          'Volume',
          'Pan',
          'Play / Mute',
          'Status (INT/OFF/EXT)',
          'MIDI Ch',
          'Bank MSB',
          'Bank LSB',
          'Force OSC Mode',
          'OSC Select',
          'Portamento',
        ];
        break;
      case 'combi_b_pitch_other':
        prefix = 'Combi B. Timbre — Pitch / Other';
        params = [
          'Transpose',
          'Detune',
          'Bend Range',
        ];
        break;
      case 'combi_b_delay':
        prefix = 'Combi B. Timbre — Delay';
        params = [
          'Delay Time [ms]',
          'Tempo Sync',
          'Base Note',
          'Note Times',
        ];
        break;
      case 'combi_midi_filter':
        prefix = 'Combi B. Timbre — MIDI Filter';
        params = [
          'Program Change',
          'After Touch',
          'Damper',
          'Portamento SW',
          'Pitch Bend',
          'JS / AMS',
          'Mod Wheel',
          'Ribbon',
          'SW1',
          'SW2',
          'Foot Pedal',
          'Foot Switch',
          'Other CC',
        ];
        break;
      case 'combi_c_key_vel':
        prefix = 'Combi C. Key/Vel Zone';
        params = [
          'Timbre 01 Key Bottom',
          'Timbre 01 Key Top',
          'Timbre 01 Key Bottom Slope',
          'Timbre 01 Key Top Slope',
          'Timbre 01 Vel Bottom',
          'Timbre 01 Vel Top',
          'Timbre 01 Vel Bottom Slope',
          'Timbre 01 Vel Top Slope',
        ];
        break;
      case 'combi_d_drum_track':
        prefix = 'Combi D. Drum Track';
        params = [
          'Drum Track On/Off',
          'Drum Pattern No.',
          'Drum Pattern Shift',
          'MIDI Out Ch',
          'Trigger Mode',
          'Trigger Sync',
          'Trigger Latch',
          'Zone Keyboard Bottom',
          'Zone Keyboard Top',
          'Zone Velocity Bottom',
          'Zone Velocity Top',
        ];
        break;
      case 'prog_e_step':
        prefix = 'Prog E. Step (Step Sequencer)';
        params = [
          'Play / Mute',
          'Step Seq Run On/Off',
          'Program (000–008 GM Drum Kit)',
          'Volume (0–127)',
          'Detune (-50..+50)',
          'BUS 1 Select',
          'BUS 2 Select',
          'Resolution (1/48..1/4)',
          'Length (1–24)',
          'Steps per beat (x1/x2/x4)',
          'MOD Velocity (1–127)',
          'MOD Swing (-100..+100)',
          'MOD Accent (0–127)',
          'Variation (A / B / Fill)',
          'Tone 01 Mute',
          'Tone 01 Solo',
          'Tone 01 Group / ALL',
          'Tone 01 Instrument Select (ALL)',
        ];
        break;
      case 'combi_e_step':
        prefix = 'Combi E. Step (Step Sequencer)';
        params = [
          'Play / Mute',
          'Step Seq Run On/Off',
          'Program (000–055 Drum Kit)',
          'Volume (0–127)',
          'Pan (RND / L001–C064–R127)',
          'Resolution (1/48..1/4)',
          'Length (1–64)',
          'Steps per beat (x1/x2/x4)',
          'MOD Velocity (1–127)',
          'MOD Swing (-100..+100)',
          'MOD Accent (0–127)',
          'Variation (A / B / Fill)',
          'Tone 01 Mute',
          'Tone 01 Solo',
          'Tone 01 Group / ALL',
          'Tone 01 Instrument Select',
        ];
        break;
      case 'step_seq_bitmask':
        prefix = 'Step Seq (Step 1–64 / Tone Bitmask)';
        params = [
          for (int s = 1; s <= 64; s++)
            () {
              final linear = 0x1B + ((s - 1) * 3);
              final hi = ((linear >> 7) & 0x7F).toRadixString(16).toUpperCase().padLeft(2, '0');
              final lo = (linear & 0x7F).toRadixString(16).toUpperCase().padLeft(2, '0');
              return 'Step ${s.toString().padLeft(2, '0')} Bitmask (08 $hi $lo)';
            }(),
        ];
        break;
      case 'dkit_ifx_patch':
        prefix = 'DKit IFX Patch (IFX1–IFX5)';
        params = [
          'Bus Select (DKit)',
          'DKit IFX1 Patch (L/R, IFX1–IFX5, Off)',
          'DKit IFX2 Patch (L/R, IFX1–IFX5, Off)',
          'DKit IFX3 Patch (L/R, IFX1–IFX5, Off)',
          'DKit IFX4 Patch (L/R, IFX1–IFX5, Off)',
          'DKit IFX5 Patch (L/R, IFX1–IFX5, Off)',
        ];
        break;
      case 'combi_f_ifx':
        prefix = 'Combi F. IFX — Setup, Routing & Control Ch';
        params = [
          'Timbre 01 Bus Select (DKit/L/R/IFX1-5/Off)',
          'Timbre 01 Ctrl Bus (Off/FC1/FC2)',
          'Timbre 01 Send 1 (MFX1)',
          'Timbre 01 Send 2 (MFX2)',
          'Timbre 01 DKit IFX1 Patch',
          'Timbre 01 DKit IFX2 Patch',
          'Timbre 01 DKit IFX3 Patch',
          'Timbre 01 DKit IFX4 Patch',
          'Timbre 01 DKit IFX5 Patch',
          'IFX1 Effect Select',
          'IFX1 On/Off',
          'IFX1 Chain On/Off',
          'IFX1 Chain To',
          'IFX1 Pan',
          'IFX1 Bus Select',
          'IFX1 FX Control Bus',
          'IFX1 Control Ch (1–16 / Global / All Routed)',
          'IFX1 Send 1 (MFX1)',
          'IFX1 Send 2 (MFX2)',
          'IFX2 Control Ch',
          'IFX3 Control Ch',
          'IFX4 Control Ch',
          'IFX5 Control Ch',
        ];
        break;
      case 'combi_f_ifx_timbre':
        prefix = 'Combi F. IFX — Timbre 1–16 Routing & DKit Patch';
        params = [
          for (int ch = 1; ch <= 16; ch++) 'Timbre ${ch.toString().padLeft(2, '0')} Bus Select',
          'Timbre 01 Ctrl Bus (Off/FC1/FC2)',
          'Timbre 01 Send 1 (000–127)',
          'Timbre 01 Send 2 (000–127)',
          'Timbre 01 DKit IFX1–5 Patch',
        ];
        break;
      case 'combi_g_mfx':
        prefix = 'Combi G. MFX';
        params = [
          'MFX1 Effect Select',
          'MFX1 On/Off',
          'MFX1 Return 1',
          'MFX2 Effect Select',
          'MFX2 On/Off',
          'MFX2 Return 2',
          'Master FX Chain On/Off',
          'Chain Direction',
          'Chain Level',
        ];
        break;
      case 'global_basic':
        prefix = 'Global — Basic, Tuning & MIDI';
        params = [
          'Master Tune',
          'Key Transpose',
          'Velocity Curve',
          'MIDI Global Channel',
          'Local Control',
          'MIDI Clock',
          'Enable Exclusive',
        ];
        break;
      case 'combi_realtime':
        prefix = 'Combi A. Play — Realtime Controls';
        params = [
          'Velocity (Normal / Light Touch)',
          'Octave On/Off',
          'Tone Cutoff',
          'Tone Resonance',
          'Tone Attack',
          'Tone Release',
          'Master FX On/Off',
          'Insert FX Level',
          'MFX2 / Reverb Level',
          'Audio In On/Off',
          'Audio In MIC / LINE',
          'Audio In Gain',
          'Audio In MFX2 / Reverb',
          'Vocoder Preset',
          'FX Control',
          'Tempo',
          'ARP-Gate',
        ];
        break;
      case 'combi_timbre':
        prefix = 'Combi B. Timbre Parameter';
        params = [
          'Scale Type',
          'Scale Key',
          'Scale Random',
          'Tone Cutoff',
          'Tone Resonance',
          'Tone EG Intensity',
          'EG Attack',
          'Force OSC Mode',
          'OSC Select',
          'Portamento',
          'Transpose',
          'Detune',
          'Bend Range',
          'Delay Time [ms]',
          'MIDI Filter Program Change',
        ];
        break;
      case '18-1_mfx':
      default:
        prefix = '18-1 MFX Setup';
        params = [
          'MFX1 Effect Select',
          'MFX1 On/Off',
          'MFX1 Return 1',
          'MFX2 Effect Select',
          'MFX2 On/Off',
          'MFX2 Return 2',
          'Master FX Chain On/Off',
          'Chain Level',
        ];
        break;
    }

    _learnContextTitle = prefix;
    for (final name in params) {
      _learnRows.add(LearnCaptureRow(
        id: 'learn_${++_learnRowSeq}',
        sectionPrefix: prefix,
        paramName: name,
      ));
    }
    notifyListeners();
  }

  void toggleLearnForRow(String rowId) {
    if (_activeLearnRowId == rowId) {
      _activeLearnRowId = null;
    } else if (_learnRows.any((r) => r.id == rowId)) {
      _activeLearnRowId = rowId;
    }
    notifyListeners();
  }

  void startLearnNextUncaptured() {
    if (_learnRows.isEmpty) return;
    final next = _learnRows.cast<LearnCaptureRow?>().firstWhere(
          (r) => r != null && !r.isCaptured,
          orElse: () => _learnRows.first,
        );
    _activeLearnRowId = next?.id;
    notifyListeners();
  }

  void stopLearnListening() {
    if (_activeLearnRowId == null) return;
    _activeLearnRowId = null;
    notifyListeners();
  }

  /// Toggle cepat LEARN untuk Compact Mini-Bar (HP) atau Collapsed Bar (Desktop):
  /// - Jika sedang listening -> matikan.
  /// - Jika idle & ada baris -> lanjutkan pada baris pertama yang belum terekam.
  /// - Jika daftar kosong -> otomatis buat baris `Param #1` dan langsung aktifkan LEARN.
  void toggleQuickLearn() {
    if (_activeLearnRowId != null) {
      stopLearnListening();
      return;
    }
    if (_learnRows.isEmpty) {
      addLearnRow(paramName: 'Param #1', startListening: true);
      return;
    }
    startLearnNextUncaptured();
  }

  // =========================================================================
  // PIN / FLOAT / SPLIT OVERLAY CONTROLS
  // =========================================================================

  void pinAsFloating({int? tabIndex}) {
    if (tabIndex != null) _overlayTabIndex = tabIndex.clamp(0, 3);
    _overlayMode = DiagnosticOverlayMode.floating;
    _overlayCollapsed = false;
    notifyListeners();
  }

  void pinAsDockedRight({int? tabIndex}) {
    if (tabIndex != null) _overlayTabIndex = tabIndex.clamp(0, 3);
    _overlayMode = DiagnosticOverlayMode.dockedRight;
    _overlayCollapsed = false;
    notifyListeners();
  }

  void toggleOverlayLayoutMode() {
    if (_overlayMode == DiagnosticOverlayMode.dockedRight) {
      _overlayMode = DiagnosticOverlayMode.floating;
    } else {
      _overlayMode = DiagnosticOverlayMode.dockedRight;
    }
    _overlayCollapsed = false;
    notifyListeners();
  }

  void closeOverlay({bool stopLearn = true}) {
    if (stopLearn) {
      _activeLearnRowId = null;
    }
    if (_overlayMode == DiagnosticOverlayMode.closed && !_overlayCollapsed) return;
    _overlayMode = DiagnosticOverlayMode.closed;
    _overlayCollapsed = false;
    notifyListeners();
  }

  void setOverlayTabIndex(int index) {
    final clamped = index.clamp(0, 3);
    if (_overlayTabIndex == clamped) return;
    _overlayTabIndex = clamped;
    notifyListeners();
  }

  void setOverlayCollapsed(bool collapsed) {
    if (_overlayCollapsed == collapsed) return;
    _overlayCollapsed = collapsed;
    notifyListeners();
  }

  void updateFloatingOffset(Offset offset) {
    _floatingOffset = offset;
    notifyListeners();
  }

  void updateFloatingSize(Size size) {
    _floatingSize = Size(
      size.width.clamp(340.0, 960.0),
      size.height.clamp(280.0, 760.0),
    );
    notifyListeners();
  }

  void updateDockedWidth(double width) {
    _dockedWidth = width.clamp(320.0, 680.0);
    notifyListeners();
  }

  void clearLearnRowCapture(String rowId) {
    final idx = _learnRows.indexWhere((r) => r.id == rowId);
    if (idx < 0) return;
    _learnRows[idx] = _learnRows[idx].copyWith(clearCaptured: true);
    notifyListeners();
  }

  void removeLearnRow(String rowId) {
    if (_activeLearnRowId == rowId) _activeLearnRowId = null;
    _learnRows.removeWhere((r) => r.id == rowId);
    notifyListeners();
  }

  void clearLearnCapturesOnly() {
    _activeLearnRowId = null;
    for (int i = 0; i < _learnRows.length; i++) {
      _learnRows[i] = _learnRows[i].copyWith(clearCaptured: true);
    }
    notifyListeners();
  }

  void clearAllLearnRows() {
    _activeLearnRowId = null;
    _learnRows.clear();
    notifyListeners();
  }

  bool _tryCaptureLearnRx(Uint8List bytes) {
    final activeId = _activeLearnRowId;
    if (activeId == null) return false;
    final idx = _learnRows.indexWhere((r) => r.id == activeId);
    if (idx < 0) {
      _activeLearnRowId = null;
      return false;
    }

    final parsed = LearnCapturedPacket.tryParse(bytes);
    if (parsed == null) return false;

    _learnRows[idx] = _learnRows[idx].copyWith(captured: parsed);

    if (_learnAutoNext) {
      String? nextId;
      for (int i = idx + 1; i < _learnRows.length; i++) {
        if (!_learnRows[i].isCaptured) {
          nextId = _learnRows[i].id;
          break;
        }
      }
      _activeLearnRowId = nextId;
    } else {
      _activeLearnRowId = null;
    }
    return true;
  }

  String generateLearnMarkdownPrompt() => Kross2LearnFormatter.toMarkdownPrompt(
        contextTitle: _learnContextTitle,
        rows: _learnRows,
      );

  String generateLearnJson() => Kross2LearnFormatter.toPrettyJson(
        contextTitle: _learnContextTitle,
        rows: _learnRows,
      );

  /// Simpan hasil capture Learn Mode ke `logs/kross2_learn_YYYYMMDD_HHMMSS.json`.
  Future<String?> saveLearnJsonToFile({String? baseDir}) async {
    if (kIsWeb) return null;
    final jsonContent = generateLearnJson();
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
    final dirPath = baseDir ?? '${Directory.current.path}/logs';
    final dir = Directory(dirPath);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final filePath = '$dirPath/kross2_learn_$stamp.json';
    await File(filePath).writeAsString(jsonContent);
    return filePath;
  }

  void _pushMidi(
    MidiLogDirection dir,
    Uint8List bytes, {
    String? note,
    bool isError = false,
  }) {
    if (bytes.isEmpty) return;
    final isSysEx = bytes.first == 0xF0;
    final decoded = decodeMidiSummary(bytes);
    final korgErr = isSysEx && bytes.length >= 8 && bytes[1] == 0x42 && (bytes[6] == 0x24 || bytes[6] == 0x26);
    final flaggedError = isError || korgErr;

    final rec = MidiFlightRecord(
      timestamp: DateTime.now(),
      direction: dir,
      bytes: Uint8List.fromList(bytes),
      hex: formatHex(bytes),
      summary: decoded,
      isSysEx: isSysEx,
      isError: flaggedError,
      note: note,
    );

    _midiBuffer.addFirst(rec);
    while (_midiBuffer.length > maxMidiBuffer) {
      _midiBuffer.removeLast();
    }
    if (flaggedError) {
      _hasUnreadAlert = true;
      _lastErrorTime = rec.timestamp;
      _autoSaveLastErrorLogSync('MIDI/SysEx Error: ${rec.summary} (${rec.hex})');
    }
    notifyListeners();
  }

  /// Lokasi file `logs/last_error.log` lokal untuk Auto-Save Error / Bug Log.
  File? _resolveLastErrorLogFile() {
    if (kIsWeb) return null;
    try {
      final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
      final dirPath = (home != null && home.isNotEmpty)
          ? '$home/.config/kross2_controller/logs'
          : '${Directory.current.path}/logs';
      final dir = Directory(dirPath);
      if (!dir.existsSync()) dir.createSync(recursive: true);
      return File('${dir.path}/last_error.log');
    } catch (_) {
      return null;
    }
  }

  /// Menyusun teks lengkap ringkasan error terakhir + 100 baris terakhir lalu lintas MIDI/SysEx.
  String buildLastErrorLogText({String? triggerReason}) {
    final buf = StringBuffer();
    buf.writeln('=== KORG KROSS 2 CONTROLLER — AUTO-SAVED ERROR LOG ===');
    buf.writeln('Timestamp : ${DateTime.now().toIso8601String()}');
    buf.writeln('Platform  : ${Platform.operatingSystem} (${Platform.operatingSystemVersion})');
    if (triggerReason != null && triggerReason.isNotEmpty) {
      buf.writeln('Trigger   : $triggerReason');
    }
    buf.writeln('');
    buf.writeln('--- RUNTIME & PROTOCOL ERRORS (${_errorLogs.length}) ---');
    if (_errorLogs.isEmpty) {
      buf.writeln('(Belum ada runtime exception)');
    } else {
      for (final err in _errorLogs.take(15)) {
        buf.writeln('[${err.formattedTime}] [${err.source}] ${err.message}');
        buf.writeln(err.stackTrace);
        buf.writeln('');
      }
    }
    final recentMidi = _midiBuffer.take(100).toList();
    buf.writeln('--- LAST ${recentMidi.length} MIDI / SYSEX TRAFFIC LINES ---');
    for (final rec in recentMidi) {
      final dir = rec.direction == MidiLogDirection.tx ? 'TX ->' : 'RX <-';
      final errTag = rec.isError ? ' [ERR]' : '';
      final noteTag = (rec.note != null && rec.note!.isNotEmpty) ? ' (${rec.note})' : '';
      buf.writeln('[${rec.formattedTime}] $dir$errTag ${rec.summary}$noteTag | ${rec.hex}');
    }
    return buf.toString();
  }

  /// Menulis `logs/last_error.log` secara sinkron & aman saat terjadi crash/error MIDI.
  String? _autoSaveLastErrorLogSync(String reason) {
    final file = _resolveLastErrorLogFile();
    if (file == null) return null;
    try {
      file.writeAsStringSync(buildLastErrorLogText(triggerReason: reason));
      _lastErrorLogPath = file.path;
      return file.path;
    } catch (_) {
      return null;
    }
  }

  /// Ekspor paksa `logs/last_error.log` dan kembalikan path + kontennya.
  Future<({String? path, String content})> exportLastErrorLog() async {
    final content = buildLastErrorLogText(triggerReason: 'Manual Export');
    final file = _resolveLastErrorLogFile();
    if (file != null) {
      try {
        await file.writeAsString(content);
        _lastErrorLogPath = file.path;
        notifyListeners();
        return (path: file.path, content: content);
      } catch (_) {}
    }
    return (path: null, content: content);
  }

  static String formatHex(Uint8List bytes, {int maxBytes = 24}) {
    final limit = bytes.length > maxBytes ? maxBytes : bytes.length;
    final head = bytes
        .sublist(0, limit)
        .map((b) => b.toRadixString(16).padLeft(2, '0').toUpperCase())
        .join(' ');
    return bytes.length > maxBytes ? '$head ... (${bytes.length}B)' : head;
  }

  /// Terjemahan singkat pesan MIDI/SysEx Korg KROSS 2 untuk Flight Recorder.
  static String decodeMidiSummary(Uint8List bytes) {
    if (bytes.isEmpty) return 'Empty';
    final status = bytes.first;

    if (status == 0xF0) {
      if (bytes.length >= 6 && bytes[1] == 0x7E && bytes[3] == 0x06 && bytes[4] == 0x01) {
        return 'Universal Device Inquiry';
      }
      if (bytes.length >= 15 && bytes[1] == 0x7E && bytes[3] == 0x06 && bytes[4] == 0x02) {
        final id = Kross2Protocol.parseIdentityReply(bytes);
        return id != null ? 'Identity Reply (KORG=${id.isKorg}, Fam ${id.familyHex})' : 'Identity Reply';
      }
      if (bytes.length >= 8 && bytes[1] == 0x42 && bytes[3] == 0x00 && bytes[4] == 0x01 && bytes[5] == 0x49) {
        final func = bytes[6];
        switch (func) {
          case 0x12:
            return 'SysEx 0x12 Mode Request';
          case 0x24:
            return 'KORG SysEx ERROR: Data Load Error (0x24)';
          case 0x26:
            return 'KORG SysEx ERROR: Format Error (0x26)';
          case 0x41:
            final ev = Kross2Protocol.parseHardwareEvent(bytes);
            if (ev != null) return 'SysEx 0x41 Param (${ev.type}=${ev.value})';
            return 'SysEx 0x41 Param Change';
          case 0x4E:
            final modeHex = bytes.length >= 8 ? bytes[7].toRadixString(16).padLeft(2, '0').toUpperCase() : '??';
            return 'SysEx 0x4E Mode Change (0x$modeHex)';
          case 0x4F:
            final ev = Kross2Protocol.parseHardwareEvent(bytes);
            return ev != null ? 'SysEx 0x4F RT Status (${ev.type}=${ev.value})' : 'SysEx 0x4F RT Status';
          case 0x74:
            final t = bytes.length >= 8 ? bytes[7] : -1;
            const labels = {0: 'Combi', 1: 'Prog', 2: 'Seq', 3: 'Global'};
            return 'SysEx 0x74 Current Dump Req (${labels[t] ?? "0x${t.toRadixString(16)}"})';
          case 0x75:
            return 'SysEx 0x75 Current Dump Data (${bytes.length}B)';
        }
      }
      return 'SysEx (${bytes.length}B)';
    }

    final ch = (status & 0x0F) + 1;
    final kind = status & 0xF0;
    if (kind == 0xB0 && bytes.length >= 3) {
      return 'CC#${bytes[1].toString().padLeft(3, '0')} = ${bytes[2]} (Ch $ch)';
    }
    if (kind == 0xC0 && bytes.length >= 2) {
      return 'Program Change #${bytes[1]} (Ch $ch)';
    }
    if (kind == 0x90 && bytes.length >= 3) {
      return 'Note On ${Kross2Protocol.noteNumberToName(bytes[1])} vel=${bytes[2]} (Ch $ch)';
    }
    if (kind == 0x80 && bytes.length >= 3) {
      return 'Note Off ${Kross2Protocol.noteNumberToName(bytes[1])} (Ch $ch)';
    }
    return 'MIDI 0x${status.toRadixString(16).toUpperCase()} (${bytes.length}B)';
  }

  /// Audit Port MIDI & Handshake Inquiry ke Korg KROSS 2 (mengukur latensi ms).
  Future<HardwareSelfTestResult> runHardwareSelfTest(Kross2MidiService midi) async {
    _isRunningSelfTest = true;
    notifyListeners();
    try {
      await midi.refreshDevices(autoConnect: !midi.isConnected);
      final ports = midi.devices.map((d) => '${d.name} [${d.id}]').toList();
      final sw = Stopwatch()..start();
      bool ok = false;
      if (midi.isConnected) {
        ok = await midi.testSysExHandshake(timeout: const Duration(seconds: 2));
      }
      sw.stop();

      String rec;
      if (!midi.isConnected) {
        rec = ports.isEmpty
            ? 'Tidak ada port MIDI terdeteksi. Cek kabel USB/OTG atau jalankan tools/kross2_diag_cli.py.'
            : 'Perangkat MIDI terdeteksi (${ports.length}), namun belum terhubung ke KROSS2.';
      } else if (!ok) {
        rec = 'Port terhubung namun Inquiry timeout. Pastikan di KROSS 2: GLOBAL -> MIDI -> Enable Exclusive = ON.';
      } else {
        rec = 'Koneksi USB-MIDI & SysEx dua arah ke KORG KROSS 2 sehat (${sw.elapsedMilliseconds} ms).';
      }

      _lastSelfTest = HardwareSelfTestResult(
        runAt: DateTime.now(),
        detectedPorts: ports,
        connectedPort: midi.connectedDevice?.name,
        handshakePassed: ok,
        latencyMs: midi.isConnected ? sw.elapsedMilliseconds : null,
        identitySummary: midi.identitySummary,
        recommendation: rec,
      );
      return _lastSelfTest!;
    } catch (e, st) {
      logError(source: 'HardwareSelfTest', error: e, stackTrace: st);
      _lastSelfTest = HardwareSelfTestResult(
        runAt: DateTime.now(),
        detectedPorts: const [],
        connectedPort: midi.connectedDevice?.name,
        handshakePassed: false,
        latencyMs: null,
        identitySummary: 'Error: $e',
        recommendation: 'Terjadi error saat audit MIDI. Periksa log exception.',
      );
      return _lastSelfTest!;
    } finally {
      _isRunningSelfTest = false;
      notifyListeners();
    }
  }

  /// Menghasilkan laporan Markdown terstruktur siap-analisis.
  String generateMarkdownReport({
    required Kross2MidiService midi,
    required Map<String, dynamic> editorSnapshot,
    Size? screenSize,
  }) {
    final now = DateTime.now().toIso8601String();
    final buf = StringBuffer();
    buf.writeln('# KORG KROSS 2 Controller — Diagnostic Report');
    buf.writeln();
    buf.writeln('## 1. Waktu & Info Platform');
    buf.writeln('- **Timestamp:** `$now`');
    buf.writeln('- **Platform:** `${kIsWeb ? "Web" : Platform.operatingSystem}` (`${kIsWeb ? "-" : Platform.operatingSystemVersion}`)');
    buf.writeln('- **Dart Runtime:** `${kIsWeb ? "Web" : Platform.version.split(" ").first}`');
    if (screenSize != null) {
      buf.writeln('- **Resolusi Layar:** `${screenSize.width.round()} x ${screenSize.height.round()}`');
    }
    buf.writeln();

    buf.writeln('## 2. Status Koneksi MIDI & Hardware Self-Test');
    buf.writeln('- **Terhubung:** `${midi.isConnected}`');
    buf.writeln('- **Port Aktif:** `${midi.connectedDevice?.name ?? "(none)"}`');
    buf.writeln('- **Global Channel:** `Ch ${midi.globalChannel + 1}`');
    buf.writeln('- **SysEx Verified:** `${midi.sysexVerified}` (${midi.identitySummary})');
    buf.writeln('- **Total TX / RX:** `${midi.txCount}` / `${midi.rxCount}` (Clock 0xF8: `${midi.clockTicksReceived}`)');
    if (_lastSelfTest != null) {
      final st = _lastSelfTest!;
      buf.writeln('- **Self-Test Terakhir:** `${st.runAt.toIso8601String()}` | Handshake: `${st.handshakePassed}` | Latensi: `${st.latencyMs ?? "-"} ms`');
      buf.writeln('- **Port Terdeteksi (${st.detectedPorts.length}):** ${st.detectedPorts.isEmpty ? "none" : st.detectedPorts.join(", ")}');
      buf.writeln('- **Rekomendasi:** ${st.recommendation}');
    }
    buf.writeln();

    buf.writeln('## 3. State Editor Aktif');
    editorSnapshot.forEach((k, v) {
      buf.writeln('- **$k:** `$v`');
    });
    buf.writeln();

    buf.writeln('## 4. Runtime Exceptions Terbaru (${_errorLogs.length})');
    if (_errorLogs.isEmpty) {
      buf.writeln('_Tidak ada runtime exception tercatat._');
    } else {
      for (final err in _errorLogs.take(15)) {
        buf.writeln('### `[${err.formattedTime}]` ${err.source}');
        buf.writeln('```text');
        buf.writeln(err.message);
        buf.writeln(err.stackTrace);
        buf.writeln('```');
      }
    }
    buf.writeln();

    buf.writeln('## 5. Kronologi 50 Lalu Lintas MIDI/SysEx Terakhir');
    if (_midiBuffer.isEmpty) {
      buf.writeln('_Belum ada lalu lintas MIDI/SysEx terekam._');
    } else {
      buf.writeln('| Waktu | Arah | Ringkasan | Hex |');
      buf.writeln('|---|---|---|---|');
      for (final rec in _midiBuffer.take(50)) {
        final dir = rec.direction == MidiLogDirection.tx ? 'TX ->' : 'RX <-';
        final noteSuffix = rec.note != null ? ' (${rec.note})' : '';
        buf.writeln('| `${rec.formattedTime}` | `$dir` | ${rec.summary}$noteSuffix | `${rec.hex}` |');
      }
    }

    return buf.toString();
  }

  /// Simpan laporan diagnostik ke file `logs/kross2_diag_YYYYMMDD_HHMMSS.md`.
  Future<String> saveReportToFile(String markdownReport, {String? baseDir}) async {
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
    final dirPath = baseDir ?? '${Directory.current.path}/logs';
    final dir = Directory(dirPath);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }
    final filePath = '$dirPath/kross2_diag_$stamp.md';
    await File(filePath).writeAsString(markdownReport);
    return filePath;
  }
}

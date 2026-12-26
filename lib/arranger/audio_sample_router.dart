import 'package:audioplayers/audioplayers.dart';

import 'midi_output_router.dart';

/// 3 mode fleksibel sumber & routing Audio Sampling / Backing Track:
/// - `kross2Hardware`: Hanya mengirim MIDI Trigger ke 16 Sample Pad Korg Kross 2.
/// - `appInternal`: Memutar audio/sample (`WAV`, `OGG`, `MP3`, `FLAC`) langsung dari speaker/headphone perangkat.
/// - `hybrid`: Style MIDI keluar di Korg Kross 2, sedangkan backing track / drone pad / one-shot sample
///   keluar dari aplikasi (bisa diarahkan ke *Line In* Korg Kross 2).
enum StyleAudioRoutingMode {
  kross2Hardware,
  appInternal,
  hybrid,
}

extension StyleAudioRoutingModeX on StyleAudioRoutingMode {
  String get shortLabel => switch (this) {
        StyleAudioRoutingMode.kross2Hardware => 'Kross 2',
        StyleAudioRoutingMode.appInternal => 'App',
        StyleAudioRoutingMode.hybrid => 'Hybrid',
      };

  String get description => switch (this) {
        StyleAudioRoutingMode.kross2Hardware => 'MIDI Trigger ke 16 Sample Pad Korg Kross 2',
        StyleAudioRoutingMode.appInternal => 'Audio WAV/OGG/MP3/FLAC keluar dari Speaker/Headphone App',
        StyleAudioRoutingMode.hybrid => 'Style MIDI di Kross 2 + Sample/Backing Audio dari App (Line In)',
      };
}

/// Representasi satu dari 16 Sample Pad (`WAV`, `OGG`, `MP3`, `FLAC` + MIDI Trigger KROSS 2).
class SamplePadSlot {
  final int index; // 0..15 (Pad 1..16)
  final String label;
  final String? filePath;
  final int hardwareMidiNote; // Default MIDI note trigger untuk Sample Pad KROSS 2 (36..51)
  final double volume; // 0.0..1.0
  final bool loop;
  final bool isPlaying;

  const SamplePadSlot({
    required this.index,
    required this.label,
    this.filePath,
    required this.hardwareMidiNote,
    this.volume = 0.85,
    this.loop = false,
    this.isPlaying = false,
  });

  bool get hasAudioFile => filePath != null && filePath!.isNotEmpty;

  SamplePadSlot copyWith({
    String? label,
    String? filePath,
    bool clearFilePath = false,
    int? hardwareMidiNote,
    double? volume,
    bool? loop,
    bool? isPlaying,
  }) {
    return SamplePadSlot(
      index: index,
      label: label ?? this.label,
      filePath: clearFilePath ? null : (filePath ?? this.filePath),
      hardwareMidiNote: hardwareMidiNote ?? this.hardwareMidiNote,
      volume: volume ?? this.volume,
      loop: loop ?? this.loop,
      isPlaying: isPlaying ?? this.isPlaying,
    );
  }
}

/// Arsitektur Audio Sampling & Routing Fleksibel untuk 16 Sample Pad & Backing Track
/// (`WAV`, `OGG`, `MP3`, `FLAC`) lintas platform (Linux, Windows, Android).
class AudioSampleRouter {
  static const List<String> supportedAudioExtensions = ['wav', 'ogg', 'mp3', 'flac'];

  final MidiOutputRouter midiRouter;
  final int hardwarePadMidiChannel; // Default Ch 10 (0-based 9) untuk KROSS 2 Pad Trigger
  final bool enablePlatformAudio;

  StyleAudioRoutingMode _mode;
  final List<SamplePadSlot> _pads;
  final Map<int, AudioPlayer> _players = <int, AudioPlayer>{};

  /// Hook opsional untuk pengujian unit test (tanpa hardware audio).
  void Function(int padIndex, StyleAudioRoutingMode mode, String action)? onSampleActionForTest;

  AudioSampleRouter(
    this.midiRouter, {
    StyleAudioRoutingMode initialMode = StyleAudioRoutingMode.hybrid,
    this.hardwarePadMidiChannel = 9,
    this.enablePlatformAudio = true,
  })  : _mode = initialMode,
        _pads = List<SamplePadSlot>.generate(
          16,
          (i) => SamplePadSlot(
            index: i,
            label: 'PAD ${i + 1}',
            hardwareMidiNote: 36 + i,
          ),
        );

  StyleAudioRoutingMode get mode => _mode;
  List<SamplePadSlot> get pads => List.unmodifiable(_pads);

  void setMode(StyleAudioRoutingMode nextMode) {
    _mode = nextMode;
  }

  void assignSampleFile(int padIndex, {required String filePath, String? label, bool? loop}) {
    if (padIndex < 0 || padIndex >= _pads.length) return;
    final cleanLabel = label ??
        filePath
            .split(RegExp(r'[/\\]'))
            .last
            .replaceAll(RegExp(r'\.(wav|ogg|mp3|flac)$', caseSensitive: false), '');
    _pads[padIndex] = _pads[padIndex].copyWith(
      filePath: filePath,
      label: cleanLabel.isNotEmpty ? cleanLabel : 'PAD ${padIndex + 1}',
      loop: loop,
    );
  }

  void setPadVolume(int padIndex, double volume) {
    if (padIndex < 0 || padIndex >= _pads.length) return;
    final v = volume.clamp(0.0, 1.0);
    _pads[padIndex] = _pads[padIndex].copyWith(volume: v);
    _players[padIndex]?.setVolume(v);
  }

  void togglePadLoop(int padIndex) {
    if (padIndex < 0 || padIndex >= _pads.length) return;
    final next = !_pads[padIndex].loop;
    _pads[padIndex] = _pads[padIndex].copyWith(loop: next);
    _players[padIndex]?.setReleaseMode(next ? ReleaseMode.loop : ReleaseMode.stop);
  }

  /// Picu Sample Pad (1..16) sesuai mode routing aktif (`kross2Hardware` / `appInternal` / `hybrid`).
  Future<void> triggerPad(int padIndex, {int velocity = 112}) async {
    if (padIndex < 0 || padIndex >= _pads.length) return;
    final pad = _pads[padIndex];

    switch (_mode) {
      case StyleAudioRoutingMode.kross2Hardware:
        midiRouter.sendNoteOn(hardwarePadMidiChannel, pad.hardwareMidiNote, velocity);
        _pads[padIndex] = pad.copyWith(isPlaying: true);
        onSampleActionForTest?.call(padIndex, _mode, 'MIDI_PAD_TRIGGER:${pad.hardwareMidiNote}');
        break;

      case StyleAudioRoutingMode.appInternal:
      case StyleAudioRoutingMode.hybrid:
        // Di mode App Internal & Hybrid: audio/sample keluar lewat speaker/headphone perangkat
        // (di mode Hybrid, Style MIDI tetap keluar di Korg Kross 2 sementara sample/backing track lewat App -> Line In).
        if (pad.hasAudioFile) {
          _pads[padIndex] = pad.copyWith(isPlaying: true);
          onSampleActionForTest?.call(padIndex, _mode, 'APP_AUDIO_PLAY:${pad.filePath}');
          await _playLocalFile(pad);
        } else if (_mode == StyleAudioRoutingMode.hybrid) {
          // Fallback cerdas pada mode Hybrid: jika pad belum diisi file audio, kirim MIDI pad trigger
          midiRouter.sendNoteOn(hardwarePadMidiChannel, pad.hardwareMidiNote, velocity);
          _pads[padIndex] = pad.copyWith(isPlaying: true);
          onSampleActionForTest?.call(padIndex, _mode, 'HYBRID_MIDI_FALLBACK:${pad.hardwareMidiNote}');
        }
        break;
    }
  }

  Future<void> stopPad(int padIndex) async {
    if (padIndex < 0 || padIndex >= _pads.length) return;
    final pad = _pads[padIndex];
    _pads[padIndex] = pad.copyWith(isPlaying: false);

    if (_mode == StyleAudioRoutingMode.kross2Hardware || !pad.hasAudioFile) {
      midiRouter.sendNoteOff(hardwarePadMidiChannel, pad.hardwareMidiNote);
    }
    final player = _players[padIndex];
    if (player != null) {
      try {
        await player.stop();
      } catch (_) {}
    }
    onSampleActionForTest?.call(padIndex, _mode, 'STOP');
  }

  Future<void> stopAllPads() async {
    for (var i = 0; i < _pads.length; i++) {
      if (_pads[i].isPlaying) {
        await stopPad(i);
      }
    }
  }

  Future<void> _playLocalFile(SamplePadSlot pad) async {
    if (!enablePlatformAudio) return;
    final path = pad.filePath;
    if (path == null || path.isEmpty) return;
    try {
      final player = _players.putIfAbsent(pad.index, () => AudioPlayer());
      await player.setReleaseMode(pad.loop ? ReleaseMode.loop : ReleaseMode.stop);
      await player.setVolume(pad.volume);
      await player.play(DeviceFileSource(path));
    } catch (_) {
      // Aman di lingkungan headless / tanpa audio daemon (mis. unit test)
    }
  }

  void dispose() {
    for (final p in _players.values) {
      try {
        p.dispose();
      } catch (_) {}
    }
    _players.clear();
  }
}

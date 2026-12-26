import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Ambient Drone Pad Player (12 Kunci Nada C..B) dengan sintesis WAV prosedural
/// bawaan (tanpa file sampel eksternal) dan fade-in / fade-out halus untuk panggung ibadah.
class AmbientDroneEngine extends ChangeNotifier {
  static const List<String> keys = [
    'C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B',
  ];

  // Frekuensi dasar oktaf 2 (C2..B2) agar drone hangat & tidak bertabrakan dengan vokal
  static const Map<String, double> _baseFreqHz = {
    'C': 65.41,
    'C#': 69.30,
    'D': 73.42,
    'Eb': 77.78,
    'E': 82.41,
    'F': 87.31,
    'F#': 92.50,
    'G': 98.00,
    'Ab': 103.83,
    'A': 110.00,
    'Bb': 116.54,
    'B': 123.47,
  };

  final AudioPlayer _player = AudioPlayer();
  final Map<String, Uint8List> _wavCache = {};

  String? _activeKey;
  double _volume = 0.65; // 0.0..1.0
  double _shimmer = 0.45; // 0.0..1.0 (keseimbangan harmonik atas)
  bool _isFading = false;
  Timer? _fadeTimer;

  String? get activeKey => _activeKey;
  bool get isPlaying => _activeKey != null;
  double get volume => _volume;
  double get shimmer => _shimmer;
  bool get isFading => _isFading;

  Future<void> toggleKey(String key) async {
    if (_activeKey == key) {
      await stopWithFade();
      return;
    }
    await playKeyWithFade(key);
  }

  Future<void> playKeyWithFade(String key, {int fadeMs = 1400}) async {
    _fadeTimer?.cancel();
    if (_activeKey != null) {
      await _rampVolume(_volume, 0.0, 500);
      await _player.stop();
    }

    _activeKey = key;
    notifyListeners();

    final wavBytes = _wavCache.putIfAbsent(
      '$key:${(_shimmer * 10).round()}',
      () => _generateWarmPadWav(_baseFreqHz[key] ?? 65.41, _shimmer),
    );

    try {
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.setVolume(0.0);
      await _player.play(BytesSource(wavBytes));
      await _rampVolume(0.0, _volume, fadeMs);
    } catch (e) {
      debugPrint('AmbientDroneEngine error: $e');
    }
  }

  Future<void> stopWithFade({int fadeMs = 1200}) async {
    if (_activeKey == null) return;
    _fadeTimer?.cancel();
    await _rampVolume(_volume, 0.0, fadeMs);
    try {
      await _player.stop();
    } catch (_) {}
    _activeKey = null;
    notifyListeners();
  }

  Future<void> setVolume(double newVolume) async {
    _volume = newVolume.clamp(0.0, 1.0);
    if (_activeKey != null && !_isFading) {
      try {
        await _player.setVolume(_volume);
      } catch (_) {}
    }
    notifyListeners();
  }

  void setShimmer(double newShimmer) {
    _shimmer = newShimmer.clamp(0.0, 1.0);
    notifyListeners();
  }

  Future<void> _rampVolume(double from, double to, int durationMs) async {
    _isFading = true;
    notifyListeners();
    const steps = 20;
    final stepMs = (durationMs / steps).round().clamp(15, 200);
    for (int i = 1; i <= steps; i++) {
      final t = i / steps;
      final v = from + (to - from) * t;
      try {
        await _player.setVolume(v.clamp(0.0, 1.0));
      } catch (_) {}
      await Future.delayed(Duration(milliseconds: stepMs));
    }
    _isFading = false;
    notifyListeners();
  }

  /// Sintesis loop WAV 16-bit PCM mono 22050 Hz (4 detik, loop seamless fase penuh):
  /// Sub-octave + Root + Perfect 5th + Octave + Warm 9th dengan modulasi LFO halus.
  Uint8List _generateWarmPadWav(double rootHz, double shimmer) {
    const sampleRate = 22050;
    const durationSec = 4;
    const numSamples = sampleRate * durationSec;
    final pcm = Int16List(numSamples);

    // Pastikan setiap frekuensi kelipatan bulat 1/durationSec agar loop tanpa klik
    double snapLoop(double hz) => (hz * durationSec).round() / durationSec;

    final fRoot = snapLoop(rootHz);
    final fOct = snapLoop(rootHz * 2.0);
    final fFifth = snapLoop(rootHz * 3.0);
    final fOct2 = snapLoop(rootHz * 4.0);
    final fNinth = snapLoop(rootHz * 4.5);
    final lfoFreq = 0.5; // 2 siklus penuh dalam 4 detik

    for (int i = 0; i < numSamples; i++) {
      final t = i / sampleRate;
      final lfo = 0.85 + 0.15 * math.sin(2 * math.pi * lfoFreq * t);
      final sample =
          0.36 * math.sin(2 * math.pi * fRoot * t) +
          0.28 * math.sin(2 * math.pi * fOct * t) +
          0.18 * math.sin(2 * math.pi * fFifth * t) * lfo +
          (0.12 * shimmer) * math.sin(2 * math.pi * fOct2 * t) +
          (0.08 * shimmer) * math.sin(2 * math.pi * fNinth * t) * lfo;

      pcm[i] = (sample.clamp(-0.95, 0.95) * 32767).round();
    }

    return _encodePcm16Wav(pcm, sampleRate);
  }

  Uint8List _encodePcm16Wav(Int16List samples, int sampleRate) {
    final dataSize = samples.length * 2;
    final byteData = ByteData(44 + dataSize);

    void writeAscii(int offset, String text) {
      for (int i = 0; i < text.length; i++) {
        byteData.setUint8(offset + i, text.codeUnitAt(i));
      }
    }

    writeAscii(0, 'RIFF');
    byteData.setUint32(4, 36 + dataSize, Endian.little);
    writeAscii(8, 'WAVE');
    writeAscii(12, 'fmt ');
    byteData.setUint32(16, 16, Endian.little); // PCM header size
    byteData.setUint16(20, 1, Endian.little); // AudioFormat = PCM
    byteData.setUint16(22, 1, Endian.little); // Mono
    byteData.setUint32(24, sampleRate, Endian.little);
    byteData.setUint32(28, sampleRate * 2, Endian.little); // ByteRate
    byteData.setUint16(32, 2, Endian.little); // BlockAlign
    byteData.setUint16(34, 16, Endian.little); // BitsPerSample
    writeAscii(36, 'data');
    byteData.setUint32(40, dataSize, Endian.little);

    for (int i = 0; i < samples.length; i++) {
      byteData.setInt16(44 + i * 2, samples[i], Endian.little);
    }
    return byteData.buffer.asUint8List();
  }

  @override
  void dispose() {
    _fadeTimer?.cancel();
    _player.dispose();
    super.dispose();
  }
}

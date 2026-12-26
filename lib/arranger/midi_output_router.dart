import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';

import '../core/kross2/kross2_protocol.dart';
import '../core/midi/kross2_midi_service.dart';

/// Target keluaran MIDI untuk modul **STYLE Arranger**:
/// - `korgKross2`: Kirim Note/CC/PC ke port USB MIDI / Android USB OTG Korg Kross 2 via [Kross2MidiService].
/// - `generalMidi`: Kirim ke synth General MIDI lokal (Linux: FluidSynth/PipeWire MIDI,
///   Windows: Microsoft GS Wavetable Synth, Android: hook internal SF2/FluidSynth/Oboe).
enum StyleMidiTarget {
  korgKross2,
  generalMidi,
}

extension StyleMidiTargetX on StyleMidiTarget {
  String get shortLabel => switch (this) {
        StyleMidiTarget.korgKross2 => 'Korg Kross 2',
        StyleMidiTarget.generalMidi => 'General MIDI',
      };

  String get platformHint {
    if (this == StyleMidiTarget.korgKross2) {
      return 'USB MIDI / Android USB OTG (KORG KROSS 2)';
    }
    if (kIsWeb) return 'Web General MIDI';
    if (Platform.isLinux) return 'Linux FluidSynth / PipeWire MIDI';
    if (Platform.isWindows) return 'Windows Microsoft GS Wavetable Synth';
    if (Platform.isAndroid) return 'Android Internal SF2 / FluidSynth / Oboe Hook';
    return 'Local General MIDI Synth';
  }
}

/// Interface/hook opsional untuk mesin synth General MIDI internal
/// (khususnya Android SF2 / FluidSynth / Oboe FFI atau pengujian unit test).
abstract class LocalGeneralMidiSynthHook {
  String get engineName;
  bool get isReady;

  void sendNoteOn(int channel, int note, int velocity);
  void sendNoteOff(int channel, int note, {int velocity = 0});
  void sendControlChange(int channel, int cc, int value);
  void sendProgramChange(int channel, int program);
  void sendPitchBend(int channel, int lsb, int msb);
  void sendRawBytes(Uint8List bytes);
}

/// Multi-Target MIDI Output Router yang menjaga isolasi channel Style Arranger (`Ch 9–16` + Upper virtual)
/// dari editor `COMBI` / `PROG` / `SEQ`.
class MidiOutputRouter {
  final Kross2MidiService kross2Midi;
  final MidiCommand _midiCommand = MidiCommand();

  StyleMidiTarget _target;
  LocalGeneralMidiSynthHook? _gmHook;
  MidiDevice? _generalMidiDevice;

  MidiOutputRouter(
    this.kross2Midi, {
    StyleMidiTarget initialTarget = StyleMidiTarget.korgKross2,
    LocalGeneralMidiSynthHook? generalMidiHook,
  })  : _target = initialTarget,
        _gmHook = generalMidiHook;

  StyleMidiTarget get target => _target;
  LocalGeneralMidiSynthHook? get generalMidiHook => _gmHook;
  MidiDevice? get connectedGeneralMidiDevice => _generalMidiDevice;

  String get activeTargetDescription {
    if (_target == StyleMidiTarget.korgKross2) {
      return kross2Midi.connectedDevice?.name ?? 'Korg Kross 2 (Offline)';
    }
    if (_gmHook != null && _gmHook!.isReady) {
      return _gmHook!.engineName;
    }
    if (_generalMidiDevice != null) {
      return _generalMidiDevice!.name;
    }
    return _target.platformHint;
  }

  void setGeneralMidiHook(LocalGeneralMidiSynthHook? hook) {
    _gmHook = hook;
  }

  /// Ubah target MIDI output secara live; otomatis memilih port GM lokal bila tersedia.
  Future<void> setTarget(StyleMidiTarget next) async {
    if (_target == next) return;
    _target = next;
    if (next == StyleMidiTarget.generalMidi) {
      await ensureGeneralMidiConnected();
    }
  }

  /// Cari & hubungkan synth General MIDI lokal (FluidSynth / PipeWire / TiMidity / Microsoft GS Wavetable).
  Future<bool> ensureGeneralMidiConnected() async {
    if (_gmHook != null && _gmHook!.isReady) return true;
    if (_generalMidiDevice != null) return true;
    try {
      final devices = await _midiCommand.devices ?? const <MidiDevice>[];
      final gmCandidate = _pickBestGeneralMidiDevice(devices);
      if (gmCandidate == null) return false;
      await _midiCommand.connectToDevice(gmCandidate);
      _generalMidiDevice = gmCandidate;
      return true;
    } catch (_) {
      return false;
    }
  }

  static MidiDevice? _pickBestGeneralMidiDevice(List<MidiDevice> devices) {
    const preferredKeywords = [
      'FLUIDSYNTH',
      'FLUID',
      'PIPEWIRE',
      'TIMIDITY',
      'MICROSOFT GS WAVETABLE',
      'WAVETABLE',
      'GENERAL MIDI',
      'SYNTH',
    ];
    for (final kw in preferredKeywords) {
      for (final d in devices) {
        final up = d.name.toUpperCase();
        if (up.contains(kw) && !Kross2MidiService.isKorgKrossDevice(d)) {
          return d;
        }
      }
    }
    for (final d in devices) {
      if (!Kross2MidiService.isKorgKrossDevice(d)) return d;
    }
    return null;
  }

  void sendNoteOn(int channelZeroBased, int note, int velocity) {
    final ch = channelZeroBased & 0x0F;
    final n = note.clamp(0, 127);
    final v = velocity.clamp(0, 127);
    if (_target == StyleMidiTarget.korgKross2) {
      kross2Midi.sendNoteOn(ch, n, v);
      return;
    }
    if (_gmHook != null) {
      _gmHook!.sendNoteOn(ch, n, v);
      return;
    }
    _sendRawToGmDevice(Uint8List.fromList([0x90 | ch, n, v]));
  }

  void sendNoteOff(int channelZeroBased, int note, {int velocity = 0}) {
    final ch = channelZeroBased & 0x0F;
    final n = note.clamp(0, 127);
    final v = velocity.clamp(0, 127);
    if (_target == StyleMidiTarget.korgKross2) {
      kross2Midi.sendNoteOff(ch, n, velocity: v);
      return;
    }
    if (_gmHook != null) {
      _gmHook!.sendNoteOff(ch, n, velocity: v);
      return;
    }
    _sendRawToGmDevice(Uint8List.fromList([0x80 | ch, n, v]));
  }

  void sendControlChange(int channelZeroBased, int cc, int value) {
    final ch = channelZeroBased & 0x0F;
    final c = cc & 0x7F;
    final v = value.clamp(0, 127);
    if (_target == StyleMidiTarget.korgKross2) {
      kross2Midi.sendControlChange(ch, c, v, bypassThrottle: true);
      return;
    }
    if (_gmHook != null) {
      _gmHook!.sendControlChange(ch, c, v);
      return;
    }
    _sendRawToGmDevice(Uint8List.fromList([0xB0 | ch, c, v]));
  }

  void sendProgramChange(int channelZeroBased, int program) {
    final ch = channelZeroBased & 0x0F;
    final p = program.clamp(0, 127);
    if (_target == StyleMidiTarget.korgKross2) {
      kross2Midi.sendProgramChangeRealtime(ch, p);
      return;
    }
    if (_gmHook != null) {
      _gmHook!.sendProgramChange(ch, p);
      return;
    }
    _sendRawToGmDevice(Uint8List.fromList([0xC0 | ch, p]));
  }

  void sendPitchBend(int channelZeroBased, int lsb, int msb) {
    final ch = channelZeroBased & 0x0F;
    if (_target == StyleMidiTarget.korgKross2) {
      kross2Midi.sendPitchBendRealtime(ch, lsb, msb);
      return;
    }
    if (_gmHook != null) {
      _gmHook!.sendPitchBend(ch, lsb & 0x7F, msb & 0x7F);
      return;
    }
    _sendRawToGmDevice(Uint8List.fromList([0xE0 | ch, lsb & 0x7F, msb & 0x7F]));
  }

  /// Kirim MIDI Real-Time Clock (`0xF8`), Start (`0xFA`), atau Stop (`0xFC`).
  void sendRealtimeStatusByte(int statusByte) {
    final pkt = Uint8List.fromList([statusByte & 0xFF]);
    if (_target == StyleMidiTarget.korgKross2) {
      kross2Midi.sendRaw(pkt, delayAfterMs: 0);
      return;
    }
    if (_gmHook != null) {
      _gmHook!.sendRawBytes(pkt);
      return;
    }
    _sendRawToGmDevice(pkt);
  }

  /// Kirim Universal Real-Time MIDI Scale/Octave Tuning 1-Byte (`F0 7F 7F 08 08 [chMask 3B] [12x offsets] F7`)
  /// untuk Scale / Quarter-Tone Tuning (C–B, `-64..+63 cents`).
  void sendScaleTuning12(List<int> centsOffsets12) {
    if (centsOffsets12.length != 12) return;
    final encoded = centsOffsets12.map((c) => (64 + c).clamp(0, 127)).toList();
    final pkt = Uint8List.fromList([
      0xF0,
      0x7F,
      0x7F,
      0x08,
      0x08,
      0x03, // channel mask bits 14..15
      0x7F, // channel mask bits 7..13
      0x7F, // channel mask bits 0..6
      ...encoded,
      0xF7,
    ]);
    if (_target == StyleMidiTarget.korgKross2) {
      kross2Midi.sendSysEx(pkt, delayAfterMs: 12);
      return;
    }
    if (_gmHook != null) {
      _gmHook!.sendRawBytes(pkt);
      return;
    }
    _sendRawToGmDevice(pkt);
  }

  /// Kirim `CC#123` (All Notes Off) pada satu channel.
  void sendChannelAllNotesOff(int channelZeroBased) {
    sendControlChange(channelZeroBased, Kross2Protocol.ccAllNotesOff, 0);
  }

  void _sendRawToGmDevice(Uint8List bytes) {
    final dev = _generalMidiDevice;
    if (dev == null) return;
    try {
      _midiCommand.sendData(bytes, deviceId: dev.id);
    } catch (_) {}
  }

  void dispose() {
    final dev = _generalMidiDevice;
    if (dev != null) {
      try {
        _midiCommand.disconnectDevice(dev);
      } catch (_) {}
      _generalMidiDevice = null;
    }
  }
}

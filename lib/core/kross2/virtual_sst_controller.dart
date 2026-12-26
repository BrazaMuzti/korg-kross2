import 'dart:async';

import '../midi/kross2_midi_service.dart';
import 'kross2_protocol.dart';

/// Smart Crossfade / Virtual SST (Smooth Sound Transition).
///
/// Korg KROSS 2 tidak memiliki hardware SST penuh saat berpindah Program/Combi.
/// Controller ini melakukan transisi halus secara virtual melalui MIDI:
///   1. Menurunkan Expression (CC#11) secara bertahap (fade-out) atau menahan layer.
///   2. Mengirimkan Bank Select (CC#0 + CC#32) + Program Change (PC).
///   3. Menaikkan kembali Expression (CC#11) ke nilai target (fade-in halus).
class VirtualSstController {
  final Kross2MidiService midi;
  bool enabled = true;
  int fadeDurationMs = 420;
  bool holdSustainDuringSwitch = false;
  bool _isTransitioning = false;

  VirtualSstController(this.midi);

  bool get isTransitioning => _isTransitioning;

  Future<void> switchPatchSmooth({
    required int msb,
    required int lsb,
    required int program,
    required String mode, // 'PROG' atau 'COMBI'
    int? channelZeroBased,
  }) async {
    final ch = channelZeroBased ?? midi.globalChannel;

    if (!enabled) {
      midi.switchMode(
        mode == 'COMBI'
            ? Kross2Protocol.modeCombi
            : Kross2Protocol.modeProgram,
      );
      await Future.delayed(const Duration(milliseconds: 25));
      midi.sendBankAndProgram(
        msb: msb,
        lsb: lsb,
        program: program,
        channelZeroBased: ch,
      );
      await Future.delayed(const Duration(milliseconds: 45));
      if (mode == 'COMBI') {
        midi.requestCurrentCombiDump();
      } else if (mode == 'SEQ') {
        midi.requestCurrentSeqDump();
      } else {
        midi.requestCurrentProgramDump();
      }
      return;
    }

    if (_isTransitioning) return;
    _isTransitioning = true;

    try {
      const steps = 10;
      final stepDelay = Duration(
        milliseconds: (fadeDurationMs ~/ 2 ~/ steps).clamp(8, 80),
      );

      if (holdSustainDuringSwitch) {
        midi.sendControlChange(ch, Kross2Protocol.ccDamper, 127);
      }

      // 1. Smooth Fade-Out Expression (127 -> 0)
      for (int s = steps; s >= 0; s--) {
        final expr = ((s / steps) * 127).round().clamp(0, 127);
        midi.sendControlChange(ch, Kross2Protocol.ccExpression, expr);
        await Future.delayed(stepDelay);
      }

      // 2. Pindah Mode + Bank Select + Program Change
      midi.switchMode(
        mode == 'COMBI'
            ? Kross2Protocol.modeCombi
            : Kross2Protocol.modeProgram,
      );
      await Future.delayed(const Duration(milliseconds: 30));
      midi.sendBankAndProgram(
        msb: msb,
        lsb: lsb,
        program: program,
        channelZeroBased: ch,
      );
      await Future.delayed(const Duration(milliseconds: 45));
      if (mode == 'COMBI') {
        midi.requestCurrentCombiDump();
      } else if (mode == 'SEQ') {
        midi.requestCurrentSeqDump();
      } else {
        midi.requestCurrentProgramDump();
      }

      if (holdSustainDuringSwitch) {
        midi.sendControlChange(ch, Kross2Protocol.ccDamper, 0);
      }

      // 3. Smooth Fade-In Expression (0 -> 127)
      for (int s = 1; s <= steps; s++) {
        final expr = ((s / steps) * 127).round().clamp(0, 127);
        midi.sendControlChange(ch, Kross2Protocol.ccExpression, expr);
        await Future.delayed(stepDelay);
      }
    } finally {
      _isTransitioning = false;
    }
  }
}

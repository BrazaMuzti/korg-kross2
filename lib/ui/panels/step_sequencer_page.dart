import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/midi/step_seq_midi_codec.dart';
import '../../state/kross2_editor_state.dart';
import '../widgets/collapsible_panel.dart';
import '../widgets/knobs_and_graphs.dart';
import '../widgets/multi_column_picker.dart';

const List<Color> _kStepToneColors = [
  Color(0xFF00E5FF), // Tone 01
  Color(0xFFFF5252), // Tone 02
  Color(0xFFFFC107), // Tone 03
  Color(0xFFFFAB40), // Tone 04
  Color(0xFFE040FB), // Tone 05
  Color(0xFF40C4FF), // Tone 06
  Color(0xFF69F0AE), // Tone 07
  Color(0xFF00E676), // Tone 08
  Color(0xFFFFD740), // Tone 09
  Color(0xFFEA80FC), // Tone 10
  Color(0xFFFF7043), // Tone 11
  Color(0xFF82B1FF), // Tone 12
];

/// Halaman terpadu **Menu `Combi` & `Prog` → `E. Step` (Step Sequencer 12 × 64)**.
///
/// Layout:
/// - **Baris Atas Terpadu (1 Baris Horizontal)**: `1. Basic` | `2. MOD` | `5. Preset Genre, Dinamika & Save / Load JSON`
/// - **`3. Edit (Grid Interaktif Tone 12–01 × Step 1–64)`**: Tool `Select` (marquee box, multi-select,
///   Copy/Paste/Duplicate/Delete, Shift Left/Right/Up/Down, Batch Velocity), `Draw`, `Erase`, `Line/Ramp`,
///   double-tap quick toggle/editor, klik kanan context menu, serta pintasan keyboard Desktop (`Ctrl+C/V/D/Z`, `Delete`, `Shift`, `Ctrl`).
/// - **`4. Instrument (Tone 12–01)`**: Grid responsif **6 kolom** di layar lebar (2–3 kolom di HP/Portrait).
class StepSequencerPage extends StatefulWidget {
  final bool isCombi;

  const StepSequencerPage({super.key, this.isCombi = false});

  @override
  State<StepSequencerPage> createState() => _StepSequencerPageState();
}

class _StepSequencerPageState extends State<StepSequencerPage> {
  static const double _kHeaderH = 30.0;
  static const double _kRowH = 26.0;
  static const double _kCellW = 24.0;

  StepSeqTool _tool = StepSeqTool.select;
  int _selectedToneIdx = 0; // 0..11 (Tone 01..12)
  int _selectedStepIdx = 0; // 0..63 (Step 1..64)
  int _selectedBarIdx = 0; // 0..3
  final Set<(int, int)> _selectedCells = {(0, 0)};

  // Drag / Marquee / Ramp state
  Offset? _pointerDownLocalPos;
  bool _isDraggingGrid = false;
  bool _suppressNextTap = false;
  Offset? _marqueeStart;
  Offset? _marqueeCurrent;
  int? _dragLockToneIdx;
  bool _dragHistoryPushed = false;
  int? _rampStartStep;
  int? _rampToneIdx;
  Offset? _lastDoubleTapLocalPos;

  int _playheadStep = -1;
  Timer? _playheadTimer;
  String? _statusMessage;
  Kross2EditorState? _editorRef;
  (int, int)? _lastDragPreviewCell;
  final List<AudioPlayer> _samplerPlayers = [];
  int _samplerPoolCursor = 0;

  final FocusNode _focusNode = FocusNode(debugLabel: 'StepSeqGridFocus');
  final ScrollController _gridHeaderH = ScrollController();
  final ScrollController _gridBodyH = ScrollController();
  bool _syncingGridH = false;

  @override
  void initState() {
    super.initState();
    _gridHeaderH.addListener(() => _syncH(_gridHeaderH, _gridBodyH));
    _gridBodyH.addListener(() => _syncH(_gridBodyH, _gridHeaderH));
  }

  void _syncH(ScrollController src, ScrollController dst) {
    if (!src.hasClients || !dst.hasClients || _syncingGridH) return;
    _syncingGridH = true;
    final target = src.offset.clamp(0.0, dst.position.maxScrollExtent);
    if ((dst.offset - target).abs() > 0.5) dst.jumpTo(target);
    _syncingGridH = false;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _editorRef = context.read<Kross2EditorState>();
  }

  @override
  void dispose() {
    _playheadTimer?.cancel();
    for (final p in _samplerPlayers) {
      p.dispose();
    }
    _samplerPlayers.clear();
    final ed = _editorRef;
    if (ed != null) {
      final data = ed.stepSeqFor(isCombi: widget.isCombi);
      if (data.running) {
        data.running = false;
        ed.sendStepSeqAllNotesOff();
      }
    }
    _focusNode.dispose();
    _gridHeaderH.dispose();
    _gridBodyH.dispose();
    super.dispose();
  }

  (int toneIdx, int stepIdx) _cellFromLocalOffset(Offset pos) {
    final rowFromTop = (pos.dy / _kRowH).floor().clamp(0, 11);
    final toneIdx = 11 - rowFromTop; // Baris teratas = Tone 12 (idx 11), terbawah = Tone 01 (idx 0)
    final stepIdx = (pos.dx / _kCellW).floor().clamp(0, 63);
    return (toneIdx, stepIdx);
  }

  Set<(int, int)> _effectiveSelection() =>
      _selectedCells.isEmpty ? {(_selectedToneIdx, _selectedStepIdx)} : Set<(int, int)>.from(_selectedCells);

  Future<void> _playLocalSampleFile(String path, double volume01) async {
    try {
      if (!File(path).existsSync()) return;
      if (_samplerPlayers.length < 6) {
        _samplerPlayers.add(AudioPlayer());
      }
      final player = _samplerPlayers[_samplerPoolCursor % _samplerPlayers.length];
      _samplerPoolCursor++;
      await player.stop();
      await player.setVolume(volume01.clamp(0.05, 1.0));
      await player.play(DeviceFileSource(path));
    } catch (_) {
      // Abaikan jika backend audio tidak tersedia (misal headless test)
    }
  }

  void _triggerToneSound(
    Kross2EditorState editor,
    StepSeqData data,
    int toneIdx,
    int velocity, {
    int durationMs = 60,
  }) {
    if (velocity <= 0 || toneIdx < 0 || toneIdx >= data.tones.length) return;
    final tone = data.tones[toneIdx];
    if (data.soundSource == StepSeqSoundSource.customAppSampler) {
      if (tone.padSamplerTrigger != null) {
        editor.sendStepSeqPadTrigger(
          padNumber: tone.padSamplerTrigger!,
          velocity: velocity,
          durationMs: durationMs,
        );
        return;
      }
      if (tone.customSamplePath != null && tone.customSamplePath!.isNotEmpty) {
        final vol = (velocity / 127.0) * (data.volume / 127.0);
        unawaited(_playLocalSampleFile(tone.customSamplePath!, vol));
        return;
      }
    }
    final note = StepSeqCatalog.noteForInstrumentLabel(tone.instrumentLabel);
    editor.sendStepSeqNoteHit(note: note, velocity: velocity, durationMs: durationMs);
  }

  void _previewToneNote(Kross2EditorState editor, StepSeqData data, int toneIdx, int velocity) {
    _triggerToneSound(editor, data, toneIdx, velocity, durationMs: 60);
  }

  void _firePlaybackStep(Kross2EditorState editor, StepSeqData data, int stepIdx, int stepMs) {
    if (!data.play) return;
    final anySolo = data.tones.any((t) => t.solo);
    final beatSpan = StepSeqCatalog.stepsPerBeatMultiplier(data.stepsPerBeat);
    final isDownbeat = stepIdx % beatSpan == 0;
    final gateMs = math.min(60, (stepMs * 0.8).round()).clamp(20, 60);

    for (int t = 0; t < 12; t++) {
      final tone = data.tones[t];
      if (tone.muted || (anySolo && !tone.solo)) continue;
      final rawVel = data.activeGrid[t][stepIdx];
      if (rawVel <= 0) continue;
      final accentedVel = isDownbeat
          ? (rawVel + ((data.accent - 64) * 0.25).round()).clamp(1, 127)
          : rawVel;
      _triggerToneSound(editor, data, t, accentedVel, durationMs: gateMs);
    }
  }

  void _scheduleNextPlaybackTick(Kross2EditorState editor, StepSeqData data, int currentStep) {
    final stepMs = StepSeqCatalog.stepDurationMs(
      bpm: editor.tempoBpm,
      resolution: data.resolution,
      swing: data.swing,
      stepIndex: currentStep,
    );
    _firePlaybackStep(editor, data, currentStep, stepMs);
    _playheadTimer?.cancel();
    _playheadTimer = Timer(Duration(milliseconds: stepMs), () {
      if (!mounted || !data.running || !data.play) {
        _playheadTimer?.cancel();
        return;
      }
      final nextStep = (currentStep + 1) % data.activeStepCount;
      setState(() => _playheadStep = nextStep);
      _scheduleNextPlaybackTick(editor, data, nextStep);
    });
  }

  void _stopPlaybackEngine(Kross2EditorState editor, StepSeqData data, {bool notify = true}) {
    _playheadTimer?.cancel();
    _playheadTimer = null;
    data.running = false;
    _playheadStep = -1;
    editor.sendStepSeqAllNotesOff();
    if (notify) {
      editor.notifyStepSeqChanged(isCombi: widget.isCombi);
    }
    if (mounted) setState(() {});
  }

  void _togglePlayhead(Kross2EditorState editor, StepSeqData data) {
    if (data.running) {
      _stopPlaybackEngine(editor, data);
      return;
    }
    data.running = true;
    if (!data.play) data.play = true;
    _playheadStep = 0;
    editor.notifyStepSeqChanged(isCombi: widget.isCombi);
    setState(() {});
    _scheduleNextPlaybackTick(editor, data, 0);
  }

  // --- Aksi Seleksi (Toolbar, Context Menu & Keyboard Shortcuts) ---

  void _doCopySelection(StepSeqData data) {
    final sel = _effectiveSelection();
    if (data.copySelection(sel)) {
      setState(() => _statusMessage = '${sel.length} sel disalin (Ctrl+C)');
    }
  }

  void _doPasteSelection(Kross2EditorState editor, StepSeqData data) {
    final pasted = data.pasteSelection(_selectedToneIdx, _selectedStepIdx);
    if (pasted.isNotEmpty) {
      setState(() {
        _selectedCells
          ..clear()
          ..addAll(pasted);
        _statusMessage = '${pasted.length} sel ditempel (Ctrl+V)';
      });
      editor.notifyStepSeqChanged(
        isCombi: widget.isCombi,
        sendStepBitmaskSteps: pasted.map((e) => e.$2),
      );
    }
  }

  void _doDuplicateSelection(Kross2EditorState editor, StepSeqData data) {
    final dup = data.duplicateSelection(_effectiveSelection());
    if (dup.isNotEmpty) {
      setState(() {
        _selectedCells
          ..clear()
          ..addAll(dup);
        final first = dup.first;
        _selectedToneIdx = first.$1;
        _selectedStepIdx = first.$2;
        _selectedBarIdx = _selectedStepIdx ~/ 16;
        _statusMessage = '${dup.length} sel diduplikasi (Ctrl+D)';
      });
      editor.notifyStepSeqChanged(
        isCombi: widget.isCombi,
        sendStepBitmaskSteps: dup.map((e) => e.$2),
      );
    }
  }

  void _doDeleteSelection(Kross2EditorState editor, StepSeqData data) {
    final sel = _effectiveSelection();
    if (data.deleteSelection(sel)) {
      setState(() => _statusMessage = '${sel.length} sel dihapus (Delete)');
      editor.notifyStepSeqChanged(
        isCombi: widget.isCombi,
        sendStepBitmaskSteps: sel.map((e) => e.$2),
      );
    }
  }

  void _doShiftSelection(
    Kross2EditorState editor,
    StepSeqData data, {
    int dTone = 0,
    int dStep = 0,
  }) {
    final sel = _effectiveSelection();
    final moved = data.shiftSelection(sel, dTone: dTone, dStep: dStep);
    setState(() {
      _selectedCells
        ..clear()
        ..addAll(moved);
      _selectedToneIdx = (_selectedToneIdx + dTone).clamp(0, 11);
      if (dStep != 0) {
        final n = data.activeStepCount;
        _selectedStepIdx = ((_selectedStepIdx + dStep) % n + n) % n;
        _selectedBarIdx = _selectedStepIdx ~/ 16;
      }
      _statusMessage = dTone != 0
          ? 'Tone digeser ${dTone > 0 ? "naik" : "turun"} (${moved.length} sel)'
          : 'Step digeser ${dStep > 0 ? "kanan" : "kiri"} (${moved.length} sel)';
    });
    editor.notifyStepSeqChanged(
      isCombi: widget.isCombi,
      sendStepBitmaskSteps: [...sel.map((e) => e.$2), ...moved.map((e) => e.$2)],
    );
  }

  void _doUndo(Kross2EditorState editor, StepSeqData data) {
    if (data.undo()) {
      editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendAllActiveBitmasks: true);
      setState(() => _statusMessage = 'Undo (Ctrl+Z)');
    }
  }

  void _doRedo(Kross2EditorState editor, StepSeqData data) {
    if (data.redo()) {
      editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendAllActiveBitmasks: true);
      setState(() => _statusMessage = 'Redo');
    }
  }

  KeyEventResult _handleKeyEvent(KeyEvent event, Kross2EditorState editor, StepSeqData data) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final ctrl = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;

    if (ctrl) {
      if (key == LogicalKeyboardKey.keyC) {
        _doCopySelection(data);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyV) {
        _doPasteSelection(editor, data);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyD) {
        _doDuplicateSelection(editor, data);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyZ) {
        if (shift) {
          _doRedo(editor, data);
        } else {
          _doUndo(editor, data);
        }
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyY) {
        _doRedo(editor, data);
        return KeyEventResult.handled;
      }
    }

    if (key == LogicalKeyboardKey.delete || key == LogicalKeyboardKey.backspace) {
      _doDeleteSelection(editor, data);
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowLeft ||
        key == LogicalKeyboardKey.arrowRight ||
        key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowDown) {
      final dTone = key == LogicalKeyboardKey.arrowUp ? 1 : (key == LogicalKeyboardKey.arrowDown ? -1 : 0);
      final dStep = key == LogicalKeyboardKey.arrowRight ? 1 : (key == LogicalKeyboardKey.arrowLeft ? -1 : 0);
      setState(() {
        _selectedToneIdx = (_selectedToneIdx + dTone).clamp(0, 11);
        _selectedStepIdx = (_selectedStepIdx + dStep).clamp(0, 63);
        _selectedBarIdx = _selectedStepIdx ~/ 16;
        if (shift) {
          _selectedCells.add((_selectedToneIdx, _selectedStepIdx));
        } else {
          _selectedCells
            ..clear()
            ..add((_selectedToneIdx, _selectedStepIdx));
        }
      });
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  // --- Interaksi Grid: Tap, Double-Tap, Marquee/Draw/Erase Drag, Context Menu ---

  void _handleGridTapUp(TapUpDetails details, Kross2EditorState editor, StepSeqData data) {
    if (_suppressNextTap) {
      _suppressNextTap = false;
      return;
    }
    _focusNode.requestFocus();
    final (toneIdx, stepIdx) = _cellFromLocalOffset(details.localPosition);
    final ctrl = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;

    if (ctrl) {
      setState(() {
        final pair = (toneIdx, stepIdx);
        if (_selectedCells.contains(pair) && _selectedCells.length > 1) {
          _selectedCells.remove(pair);
        } else {
          _selectedCells.add(pair);
        }
        _selectedToneIdx = toneIdx;
        _selectedStepIdx = stepIdx;
        _selectedBarIdx = stepIdx ~/ 16;
      });
      return;
    }

    if (shift) {
      final minT = math.min(_selectedToneIdx, toneIdx);
      final maxT = math.max(_selectedToneIdx, toneIdx);
      final minS = math.min(_selectedStepIdx, stepIdx);
      final maxS = math.max(_selectedStepIdx, stepIdx);
      setState(() {
        _selectedCells.clear();
        for (int t = minT; t <= maxT; t++) {
          for (int s = minS; s <= maxS; s++) {
            _selectedCells.add((t, s));
          }
        }
        _selectedToneIdx = toneIdx;
        _selectedStepIdx = stepIdx;
        _selectedBarIdx = stepIdx ~/ 16;
      });
      return;
    }

    setState(() {
      _selectedToneIdx = toneIdx;
      _selectedStepIdx = stepIdx;
      _selectedBarIdx = stepIdx ~/ 16;
      _selectedCells
        ..clear()
        ..add((toneIdx, stepIdx));
    });

    switch (_tool) {
      case StepSeqTool.select:
        break;
      case StepSeqTool.draw:
        final current = data.activeGrid[toneIdx][stepIdx];
        final nextVel = current > 0 ? 0 : data.velocity;
        data.setCellVelocity(toneIdx, stepIdx, nextVel);
        if (nextVel > 0) {
          _previewToneNote(editor, data, toneIdx, nextVel);
        }
        editor.notifyStepSeqChanged(
          isCombi: widget.isCombi,
          sendStepBitmaskSteps: [stepIdx],
        );
        break;
      case StepSeqTool.erase:
        data.setCellVelocity(toneIdx, stepIdx, 0);
        editor.notifyStepSeqChanged(
          isCombi: widget.isCombi,
          sendStepBitmaskSteps: [stepIdx],
        );
        break;
      case StepSeqTool.ramp:
        if (_rampStartStep == null) {
          setState(() {
            _rampStartStep = stepIdx;
            _rampToneIdx = toneIdx;
            _statusMessage = 'Ramp: klik step akhir pada Tone ${(toneIdx + 1).toString().padLeft(2, '0')}';
          });
        } else {
          final targetTone = _rampToneIdx ?? toneIdx;
          final a = math.min(_rampStartStep!, stepIdx);
          final b = math.max(_rampStartStep!, stepIdx);
          data.applyRamp(targetTone, _rampStartStep!, stepIdx, 40, data.velocity.clamp(60, 127));
          setState(() {
            _rampStartStep = null;
            _rampToneIdx = null;
            _statusMessage = 'Line/Ramp Velocity diterapkan pada Tone ${(targetTone + 1).toString().padLeft(2, '0')}';
          });
          editor.notifyStepSeqChanged(
            isCombi: widget.isCombi,
            sendStepBitmaskSteps: [for (int s = a; s <= b; s++) s],
          );
        }
        break;
    }
  }

  Future<void> _handleGridDoubleTap(Kross2EditorState editor, StepSeqData data) async {
    _focusNode.requestFocus();
    final pos = _lastDoubleTapLocalPos;
    if (pos == null) return;
    final (toneIdx, stepIdx) = _cellFromLocalOffset(pos);
    setState(() {
      _selectedToneIdx = toneIdx;
      _selectedStepIdx = stepIdx;
      _selectedBarIdx = stepIdx ~/ 16;
      _selectedCells
        ..clear()
        ..add((toneIdx, stepIdx));
    });

    final curVel = data.activeGrid[toneIdx][stepIdx];
    if (_tool == StepSeqTool.select && curVel > 0) {
      await _openSingleCellVelocityDialog(context, editor, data, toneIdx, stepIdx);
    } else {
      final nextVel = curVel > 0 ? 0 : data.velocity;
      data.setCellVelocity(toneIdx, stepIdx, nextVel);
      if (nextVel > 0) {
        _previewToneNote(editor, data, toneIdx, nextVel);
      }
      editor.notifyStepSeqChanged(
        isCombi: widget.isCombi,
        sendStepBitmaskSteps: [stepIdx],
      );
    }
  }

  void _beginGridDrag(Offset localPosition, Kross2EditorState editor, StepSeqData data) {
    _focusNode.requestFocus();
    final (toneIdx, stepIdx) = _cellFromLocalOffset(localPosition);
    _dragLockToneIdx = toneIdx;
    _dragHistoryPushed = false;
    _lastDragPreviewCell = null;

    if (_tool == StepSeqTool.select) {
      setState(() {
        _marqueeStart = localPosition;
        _marqueeCurrent = localPosition;
        _selectedToneIdx = toneIdx;
        _selectedStepIdx = stepIdx;
        _selectedBarIdx = stepIdx ~/ 16;
        if (!HardwareKeyboard.instance.isControlPressed) {
          _selectedCells.clear();
        }
        _selectedCells.add((toneIdx, stepIdx));
      });
    } else if (_tool == StepSeqTool.draw) {
      data.pushUndoSnapshot();
      _dragHistoryPushed = true;
      data.setCellVelocity(toneIdx, stepIdx, data.velocity, recordHistory: false);
      _lastDragPreviewCell = (toneIdx, stepIdx);
      _previewToneNote(editor, data, toneIdx, data.velocity);
      editor.notifyStepSeqChanged(
        isCombi: widget.isCombi,
        sendStepBitmaskSteps: [stepIdx],
      );
    } else if (_tool == StepSeqTool.erase) {
      data.pushUndoSnapshot();
      _dragHistoryPushed = true;
      data.setCellVelocity(toneIdx, stepIdx, 0, recordHistory: false);
      editor.notifyStepSeqChanged(
        isCombi: widget.isCombi,
        sendStepBitmaskSteps: [stepIdx],
      );
    } else if (_tool == StepSeqTool.ramp) {
      setState(() {
        _rampStartStep = stepIdx;
        _rampToneIdx = toneIdx;
      });
    }
  }

  void _updateGridDrag(Offset localPosition, Kross2EditorState editor, StepSeqData data) {
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final (rawTone, stepIdx) = _cellFromLocalOffset(localPosition);
    final toneIdx = (shift && _dragLockToneIdx != null && _tool != StepSeqTool.select)
        ? _dragLockToneIdx!
        : rawTone;

    if (_tool == StepSeqTool.select && _marqueeStart != null) {
      final (startT, startS) = _cellFromLocalOffset(_marqueeStart!);
      final minT = math.min(startT, rawTone);
      final maxT = math.max(startT, rawTone);
      final minS = math.min(startS, stepIdx);
      final maxS = math.max(startS, stepIdx);
      setState(() {
        _marqueeCurrent = localPosition;
        _selectedToneIdx = rawTone;
        _selectedStepIdx = stepIdx;
        _selectedBarIdx = stepIdx ~/ 16;
        _selectedCells.clear();
        for (int t = minT; t <= maxT; t++) {
          for (int s = minS; s <= maxS; s++) {
            _selectedCells.add((t, s));
          }
        }
      });
    } else if (_tool == StepSeqTool.draw) {
      if (!_dragHistoryPushed) {
        data.pushUndoSnapshot();
        _dragHistoryPushed = true;
      }
      final cell = (toneIdx, stepIdx);
      final wasEmpty = data.activeGrid[toneIdx][stepIdx] == 0;
      data.setCellVelocity(toneIdx, stepIdx, data.velocity, recordHistory: false);
      if (wasEmpty && _lastDragPreviewCell != cell) {
        _lastDragPreviewCell = cell;
        _previewToneNote(editor, data, toneIdx, data.velocity);
      }
      setState(() {
        _selectedToneIdx = toneIdx;
        _selectedStepIdx = stepIdx;
      });
      editor.notifyStepSeqChanged(
        isCombi: widget.isCombi,
        sendStepBitmaskSteps: [stepIdx],
      );
    } else if (_tool == StepSeqTool.erase) {
      if (!_dragHistoryPushed) {
        data.pushUndoSnapshot();
        _dragHistoryPushed = true;
      }
      data.setCellVelocity(toneIdx, stepIdx, 0, recordHistory: false);
      setState(() {
        _selectedToneIdx = toneIdx;
        _selectedStepIdx = stepIdx;
      });
      editor.notifyStepSeqChanged(
        isCombi: widget.isCombi,
        sendStepBitmaskSteps: [stepIdx],
      );
    } else if (_tool == StepSeqTool.ramp) {
      setState(() {
        _selectedStepIdx = stepIdx;
      });
    }
  }

  void _endGridDrag(Kross2EditorState editor, StepSeqData data) {
    if (_tool == StepSeqTool.ramp && _rampStartStep != null && _rampToneIdx != null) {
      final a = math.min(_rampStartStep!, _selectedStepIdx);
      final b = math.max(_rampStartStep!, _selectedStepIdx);
      data.applyRamp(_rampToneIdx!, _rampStartStep!, _selectedStepIdx, 40, data.velocity.clamp(60, 127));
      editor.notifyStepSeqChanged(
        isCombi: widget.isCombi,
        sendStepBitmaskSteps: [for (int s = a; s <= b; s++) s],
      );
    }
    setState(() {
      _marqueeStart = null;
      _marqueeCurrent = null;
      _dragLockToneIdx = null;
      _dragHistoryPushed = false;
      if (_tool == StepSeqTool.ramp) {
        _rampStartStep = null;
        _rampToneIdx = null;
      }
    });
  }

  Future<void> _showGridContextMenu(
    BuildContext context,
    TapUpDetails details,
    Kross2EditorState editor,
    StepSeqData data,
  ) async {
    final (toneIdx, stepIdx) = _cellFromLocalOffset(details.localPosition);
    if (!_selectedCells.contains((toneIdx, stepIdx))) {
      setState(() {
        _selectedToneIdx = toneIdx;
        _selectedStepIdx = stepIdx;
        _selectedCells
          ..clear()
          ..add((toneIdx, stepIdx));
      });
    }
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    final pos = details.globalPosition;
    final picked = await showMenu<String>(
      context: context,
      color: const Color(0xFF141C2B),
      position: RelativeRect.fromRect(
        Rect.fromLTWH(pos.dx, pos.dy, 1, 1),
        Offset.zero & (overlay?.size ?? const Size(1280, 800)),
      ),
      items: [
        const PopupMenuItem(value: 'edit_vel', child: Text('Edit Velocity Sel')),
        const PopupMenuItem(value: 'batch_vel', child: Text('Batch Velocity (Seleksi)')),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'copy', child: Text('Copy (Ctrl+C)')),
        PopupMenuItem(value: 'paste', enabled: data.hasCopiedSelection, child: const Text('Paste (Ctrl+V)')),
        const PopupMenuItem(value: 'dup', child: Text('Duplicate (Ctrl+D)')),
        const PopupMenuItem(value: 'del', child: Text('Delete (Del)')),
        const PopupMenuDivider(),
        const PopupMenuItem(value: 'shift_l', child: Text('Shift Left (← Step)')),
        const PopupMenuItem(value: 'shift_r', child: Text('Shift Right (Step →)')),
        const PopupMenuItem(value: 'shift_u', child: Text('Shift Up (↑ Tone)')),
        const PopupMenuItem(value: 'shift_d', child: Text('Shift Down (↓ Tone)')),
      ],
    );
    if (!context.mounted || picked == null) return;
    switch (picked) {
      case 'edit_vel':
        await _openSingleCellVelocityDialog(context, editor, data, toneIdx, stepIdx);
        break;
      case 'batch_vel':
        await _openBatchVelocityDialog(context, editor, data);
        break;
      case 'copy':
        _doCopySelection(data);
        break;
      case 'paste':
        _doPasteSelection(editor, data);
        break;
      case 'dup':
        _doDuplicateSelection(editor, data);
        break;
      case 'del':
        _doDeleteSelection(editor, data);
        break;
      case 'shift_l':
        _doShiftSelection(editor, data, dStep: -1);
        break;
      case 'shift_r':
        _doShiftSelection(editor, data, dStep: 1);
        break;
      case 'shift_u':
        _doShiftSelection(editor, data, dTone: 1);
        break;
      case 'shift_d':
        _doShiftSelection(editor, data, dTone: -1);
        break;
    }
  }

  Future<void> _openSingleCellVelocityDialog(
    BuildContext context,
    Kross2EditorState editor,
    StepSeqData data,
    int toneIdx,
    int stepIdx,
  ) async {
    int current = data.activeGrid[toneIdx][stepIdx];
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          void apply(int v) {
            final next = v.clamp(0, 127);
            setModal(() => current = next);
            data.setCellVelocity(toneIdx, stepIdx, next);
            editor.notifyStepSeqChanged(
              isCombi: widget.isCombi,
              sendStepBitmaskSteps: [stepIdx],
            );
          }

          return AlertDialog(
            key: const ValueKey('step_cell_vel_dialog'),
            backgroundColor: const Color(0xFF101521),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Color(0xFF00E5FF)),
            ),
            title: Text(
              'Tone ${(toneIdx + 1).toString().padLeft(2, '0')} · Step ${stepIdx + 1}',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  current <= 0 ? 'N/A (Off)' : 'Velocity: ${current.toString().padLeft(3, '0')}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFFFFC107)),
                ),
                Slider(
                  min: 0,
                  max: 127,
                  value: current.toDouble(),
                  activeColor: const Color(0xFFFFC107),
                  onChanged: (v) => apply(v.round()),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    OutlinedButton(onPressed: () => apply(0), child: const Text('N/A')),
                    OutlinedButton(onPressed: () => apply(current - 10), child: const Text('-10')),
                    OutlinedButton(onPressed: () => apply(current + 10), child: const Text('+10')),
                    OutlinedButton(onPressed: () => apply(127), child: const Text('127')),
                  ],
                ),
              ],
            ),
            actions: [
              FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('OK')),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openBatchVelocityDialog(
    BuildContext context,
    Kross2EditorState editor,
    StepSeqData data,
  ) async {
    final sel = _effectiveSelection();
    int targetVel = data.velocity.clamp(1, 127);
    bool includeEmpty = false;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          key: const ValueKey('step_batch_vel_dialog'),
          backgroundColor: const Color(0xFF101521),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFFFFC107)),
          ),
          title: Text(
            'Batch Velocity (${sel.length} sel terpilih)',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Set Velocity: ${targetVel.toString().padLeft(3, '0')}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFFFFC107)),
              ),
              Slider(
                min: 1,
                max: 127,
                value: targetVel.toDouble(),
                activeColor: const Color(0xFFFFC107),
                onChanged: (v) => setModal(() => targetVel = v.round()),
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Termasuk sel kosong (N/A)', style: TextStyle(fontSize: 11.5)),
                value: includeEmpty,
                onChanged: (v) => setModal(() => includeEmpty = v ?? false),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  OutlinedButton(
                    onPressed: () {
                      data.batchVelocitySelection(sel, delta: -15, includeEmpty: includeEmpty);
                      editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                      Navigator.of(ctx).pop();
                    },
                    child: const Text('Offset -15'),
                  ),
                  OutlinedButton(
                    onPressed: () {
                      data.batchVelocitySelection(sel, delta: 15, includeEmpty: includeEmpty);
                      editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                      Navigator.of(ctx).pop();
                    },
                    child: const Text('Offset +15'),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
            FilledButton(
              key: const ValueKey('step_batch_vel_apply_btn'),
              onPressed: () {
                data.batchVelocitySelection(sel, setVelocity: targetVel, includeEmpty: includeEmpty);
                editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                Navigator.of(ctx).pop();
                setState(() => _statusMessage = 'Batch Velocity -> $targetVel (${sel.length} sel)');
              },
              child: const Text('Terapkan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openGenrePresetPicker(BuildContext context, Kross2EditorState editor, StepSeqData data) async {
    final picked = await showMultiColumnPicker<String>(
      context: context,
      title: 'Step Sequencer Presets (Genre & Instrumen)',
      categories: StepSeqCatalog.presetGenres,
      items: StepSeqCatalog.genrePresets
          .map((p) => PickerGridItem<String>(
                value: p.id,
                code: p.code,
                title: p.name,
                category: p.genre,
                badge: '${p.resolution} · ${p.stepsPerBeat}',
              ))
          .toList(),
      onSelectLive: (id) {
        final preset = StepSeqCatalog.genrePresets.firstWhere((p) => p.id == id);
        data.applyPreset(preset);
        editor.notifyStepSeqChanged(
          isCombi: widget.isCombi,
          sendProgram: true,
          sendResolution: true,
          sendLength: true,
          sendStepsPerBeat: true,
          sendModSwing: true,
          sendModAccent: true,
          sendAllActiveBitmasks: true,
        );
      },
    );
    if (picked != null && mounted) {
      final preset = StepSeqCatalog.genrePresets.firstWhere((p) => p.id == picked);
      setState(() => _statusMessage = 'Preset dimuat: ${preset.genre} — ${preset.name}');
    }
  }

  Directory _presetDirectory() {
    final home = Platform.environment['HOME'] ?? Directory.systemTemp.path;
    return Directory('$home/.kross2_step_presets');
  }

  Future<void> _openSaveJsonDialog(BuildContext context, StepSeqData data) async {
    final nameCtrl = TextEditingController(
      text: 'step_${widget.isCombi ? "combi" : "prog"}_${DateTime.now().millisecondsSinceEpoch % 10000}',
    );
    final jsonStr = data.toPrettyJson();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('step_seq_save_dialog'),
        backgroundColor: const Color(0xFF101521),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFF00E5FF)),
        ),
        title: const Text('Save Step Sequencer Pattern (JSON)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const ValueKey('step_seq_save_name_field'),
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama File Preset (.json)',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Lokasi lokal: ${_presetDirectory().path}',
                style: const TextStyle(fontSize: 10, color: Colors.white54),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: jsonStr));
              if (!ctx.mounted) return;
              Navigator.of(ctx).pop();
              setState(() => _statusMessage = 'JSON pola Step Sequencer disalin ke clipboard');
            },
            child: const Text('Copy JSON'),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.save, size: 15),
            label: const Text('Simpan File'),
            onPressed: () async {
              final safeName = nameCtrl.text.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
              final fileName = safeName.isEmpty ? 'step_pattern' : safeName;
              try {
                final dir = _presetDirectory();
                if (!dir.existsSync()) dir.createSync(recursive: true);
                final file = File('${dir.path}/$fileName.json');
                await file.writeAsString(jsonStr);
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                setState(() => _statusMessage = 'Tersimpan: ${file.path}');
              } catch (e) {
                await Clipboard.setData(ClipboardData(text: jsonStr));
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                setState(() => _statusMessage = 'Disalin ke clipboard (gagal tulis file: $e)');
              }
            },
          ),
        ],
      ),
    );
    nameCtrl.dispose();
  }

  Future<void> _openLoadJsonDialog(BuildContext context, Kross2EditorState editor, StepSeqData data) async {
    final jsonCtrl = TextEditingController();
    final dir = _presetDirectory();
    final files = dir.existsSync()
        ? dir
            .listSync()
            .whereType<File>()
            .where((f) => f.path.toLowerCase().endsWith('.json'))
            .toList()
        : <File>[];

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('step_seq_load_dialog'),
        backgroundColor: const Color(0xFF101521),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFFFFC107)),
        ),
        title: const Text('Load Step Sequencer Pattern (JSON)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (files.isNotEmpty) ...[
                  const Text('File Tersimpan Lokal:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFFFC107))),
                  const SizedBox(height: 4),
                  ...files.take(8).map((f) {
                    final base = f.uri.pathSegments.last;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.description, size: 16, color: Color(0xFF00E5FF)),
                      title: Text(base, style: const TextStyle(fontSize: 11.5)),
                      onTap: () async {
                        try {
                          final raw = await f.readAsString();
                          data.loadFromJsonString(raw);
                          editor.notifyStepSeqChanged(
                            isCombi: widget.isCombi,
                            sendProgram: true,
                            sendVolume: true,
                            sendPan: true,
                            sendResolution: true,
                            sendLength: true,
                            sendStepsPerBeat: true,
                            sendModVelocity: true,
                            sendModSwing: true,
                            sendModAccent: true,
                            sendAllActiveBitmasks: true,
                          );
                          if (!ctx.mounted) return;
                          Navigator.of(ctx).pop();
                          setState(() => _statusMessage = 'Pattern dimuat: $base');
                        } catch (e) {
                          if (!ctx.mounted) return;
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text('Gagal memuat JSON: $e')),
                          );
                        }
                      },
                    );
                  }),
                  const Divider(),
                ],
                const Text('Atau Tempel JSON Pola:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                TextField(
                  key: const ValueKey('step_seq_load_json_field'),
                  controller: jsonCtrl,
                  maxLines: 5,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 10.5),
                  decoration: const InputDecoration(
                    hintText: '{"version": 1, ...}',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.folder, size: 14),
            label: const Text('Browse .json...'),
            onPressed: () async {
              try {
                final res = await FilePicker.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: const ['json'],
                );
                if (res.isEmpty) return;
                final path = res.first.path;
                if (path == null) return;
                final raw = await File(path).readAsString();
                data.loadFromJsonString(raw);
                editor.notifyStepSeqChanged(
                  isCombi: widget.isCombi,
                  sendProgram: true,
                  sendVolume: true,
                  sendPan: true,
                  sendResolution: true,
                  sendLength: true,
                  sendStepsPerBeat: true,
                  sendModVelocity: true,
                  sendModSwing: true,
                  sendModAccent: true,
                  sendAllActiveBitmasks: true,
                );
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                setState(() => _statusMessage = 'JSON dimuat: ${File(path).uri.pathSegments.last}');
              } catch (e) {
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text('Gagal membaca file JSON: $e')),
                );
              }
            },
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.file_open, size: 15),
            label: const Text('Muat JSON'),
            onPressed: () {
              try {
                data.loadFromJsonString(jsonCtrl.text);
                editor.notifyStepSeqChanged(
                  isCombi: widget.isCombi,
                  sendProgram: true,
                  sendVolume: true,
                  sendPan: true,
                  sendResolution: true,
                  sendLength: true,
                  sendStepsPerBeat: true,
                  sendModVelocity: true,
                  sendModSwing: true,
                  sendModAccent: true,
                  sendAllActiveBitmasks: true,
                );
                Navigator.of(ctx).pop();
                setState(() => _statusMessage = 'Pola JSON berhasil dimuat');
              } catch (e) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text('Format JSON tidak valid: $e')),
                );
              }
            },
          ),
        ],
      ),
    );
    jsonCtrl.dispose();
  }

  Future<void> _openSaveMidiDialog(BuildContext context, Kross2EditorState editor, StepSeqData data) async {
    final nameCtrl = TextEditingController(
      text: 'step_${widget.isCombi ? "combi" : "prog"}_${DateTime.now().millisecondsSinceEpoch % 10000}',
    );
    final midiBytes = StepSeqMidiCodec.encode(
      data,
      bpm: editor.tempoBpm,
      midiChannelZeroBased: editor.stepSeqMidiOutChannel,
    );

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('step_seq_save_midi_dialog'),
        backgroundColor: const Color(0xFF101521),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFF00E676)),
        ),
        title: const Text('Save Step Sequencer Pattern (MIDI .mid)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const ValueKey('step_seq_save_midi_name_field'),
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nama File MIDI (.mid)',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Format SMF 0 · ${editor.tempoBpm.round()} BPM · Ch ${editor.stepSeqMidiOutChannel + 1} · ${midiBytes.length} byte\nLokasi lokal: ${_presetDirectory().path}',
                style: const TextStyle(fontSize: 10, color: Colors.white54),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton.icon(
            key: const ValueKey('step_seq_save_midi_confirm_btn'),
            icon: const Icon(Icons.music_note, size: 15),
            label: const Text('Simpan .mid'),
            onPressed: () async {
              final safeName = nameCtrl.text.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
              final fileName = safeName.isEmpty ? 'step_pattern' : safeName;
              try {
                final dir = _presetDirectory();
                if (!dir.existsSync()) dir.createSync(recursive: true);
                final file = File('${dir.path}/$fileName.mid');
                await file.writeAsBytes(midiBytes);
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
                setState(() => _statusMessage = 'MIDI tersimpan: ${file.path}');
              } catch (e) {
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text('Gagal menyimpan MIDI: $e')),
                );
              }
            },
          ),
        ],
      ),
    );
    nameCtrl.dispose();
  }

  Future<void> _openLoadMidiDialog(BuildContext context, Kross2EditorState editor, StepSeqData data) async {
    final dir = _presetDirectory();
    final files = dir.existsSync()
        ? dir
            .listSync()
            .whereType<File>()
            .where((f) {
              final lo = f.path.toLowerCase();
              return lo.endsWith('.mid') || lo.endsWith('.midi');
            })
            .toList()
        : <File>[];

    Future<void> importFile(BuildContext ctx, File f) async {
      try {
        final bytes = await f.readAsBytes();
        final res = StepSeqMidiCodec.decodeInto(bytes, data);
        editor.notifyStepSeqChanged(
          isCombi: widget.isCombi,
          sendAllActiveBitmasks: true,
        );
        if (!ctx.mounted) return;
        Navigator.of(ctx).pop();
        final base = f.uri.pathSegments.last;
        setState(() => _statusMessage = 'MIDI dimuat: $base (${res.importedNotes} note)');
      } catch (e) {
        if (!ctx.mounted) return;
        ScaffoldMessenger.of(ctx).showSnackBar(
          SnackBar(content: Text('Gagal mengimpor MIDI: $e')),
        );
      }
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('step_seq_load_midi_dialog'),
        backgroundColor: const Color(0xFF101521),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFF00E676)),
        ),
        title: const Text('Load Step Sequencer Pattern (MIDI .mid)', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (files.isNotEmpty) ...[
                  const Text('File MIDI Tersimpan Lokal:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF00E676))),
                  const SizedBox(height: 4),
                  ...files.take(10).map((f) {
                    final base = f.uri.pathSegments.last;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.audiotrack, size: 16, color: Color(0xFF00E676)),
                      title: Text(base, style: const TextStyle(fontSize: 11.5)),
                      onTap: () => importFile(ctx, f),
                    );
                  }),
                ] else
                  const Text(
                    'Belum ada file .mid tersimpan di folder lokal.\nGunakan tombol Browse .mid... untuk memilih file MIDI dari perangkat.',
                    style: TextStyle(fontSize: 11, color: Colors.white60),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Batal'),
          ),
          FilledButton.icon(
            key: const ValueKey('step_seq_browse_midi_btn'),
            icon: const Icon(Icons.folder_open, size: 15),
            label: const Text('Browse .mid...'),
            onPressed: () async {
              try {
                final picked = await FilePicker.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: const ['mid', 'midi'],
                );
                if (picked.isEmpty) return;
                final path = picked.first.path;
                if (path == null || !ctx.mounted) return;
                await importFile(ctx, File(path));
              } catch (e) {
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text('Gagal memilih file MIDI: $e')),
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _pickCustomAudioSample(Kross2EditorState editor, StepSeqToneConfig tone) async {
    try {
      final res = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['wav', 'ogg', 'mp3'],
      );
      if (res.isEmpty) return;
      final file = res.first;
      if (file.path == null) return;
      tone.customSamplePath = file.path;
      tone.customSampleName = file.name;
      tone.padSamplerTrigger = null; // Prioritaskan file audio lokal saat baru dipilih
      editor.notifyStepSeqChanged(isCombi: widget.isCombi);
      if (mounted) {
        setState(() => _statusMessage = 'T${tone.toneNumber.toString().padLeft(2, '0')} Sampler: ${file.name}');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Gagal memilih audio sample: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final data = editor.stepSeqFor(isCombi: widget.isCombi);
    final modeTag = widget.isCombi ? 'COMBI' : 'PROG';
    final selVel = data.activeGrid[_selectedToneIdx][_selectedStepIdx];

    // Panel 1: Basic
    final basicPanel = CollapsiblePanel(
      key: const ValueKey('step_seq_basic_panel'),
      panelId: 'step_seq_basic_${widget.isCombi ? "c" : "p"}',
      title: '1. Basic ($modeTag Step Sequencer)',
      icon: Icons.play_circle_outline,
      accentColor: const Color(0xFF00E5FF),
      headerTrailing: Wrap(
        spacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Indikator Auto-Detect Hardware RX (PLAYING / STOPPED)
          Container(
            key: const ValueKey('step_seq_hw_status_badge'),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: editor.stepSeqHardwareRunning
                  ? const Color(0xFF00E676).withValues(alpha: 0.2)
                  : const Color(0xFF141B29),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: editor.stepSeqHardwareRunning
                    ? const Color(0xFF00E676)
                    : const Color(0xFF2B3852),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: editor.stepSeqHardwareRunning
                        ? const Color(0xFF00E676)
                        : Colors.white24,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  editor.stepSeqHardwareRunning ? 'PLAYING' : 'STOPPED',
                  style: TextStyle(
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                    color: editor.stepSeqHardwareRunning
                        ? const Color(0xFF00E676)
                        : Colors.white54,
                  ),
                ),
              ],
            ),
          ),
          FilterChip(
            key: const ValueKey('step_seq_play_mute_btn'),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            selected: data.play,
            selectedColor: const Color(0xFF00E676),
            backgroundColor: const Color(0xFF4A1A22),
            label: Text(
              data.play ? 'PLAY' : 'MUTE',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w900,
                color: data.play ? Colors.black : const Color(0xFFFF8A80),
              ),
            ),
            onSelected: (v) {
              data.play = v;
              if (!v && data.running) {
                _stopPlaybackEngine(editor, data, notify: false);
              }
              editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendPlayToggle: true);
            },
          ),
          FilterChip(
            key: const ValueKey('step_seq_run_led_btn'),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            selected: data.running,
            selectedColor: const Color(0xFFFFC107),
            backgroundColor: const Color(0xFF1A2233),
            label: Text(
              data.running ? 'STOP ■' : 'PLAY ▶',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w900,
                color: data.running ? Colors.black : Colors.white70,
              ),
            ),
            onSelected: (_) => _togglePlayhead(editor, data),
          ),
        ],
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _StepDropdown<String>(
            key: const ValueKey('step_seq_program_dropdown'),
            label: 'Program',
            value: StepSeqCatalog.gmDrumPrograms.contains(data.program)
                ? data.program
                : StepSeqCatalog.gmDrumPrograms.first,
            items: StepSeqCatalog.gmDrumPrograms,
            itemLabel: (v) => v,
            onChanged: (v) {
              data.program = v;
              editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendProgram: true);
            },
          ),
          RotaryKnob(
            key: const ValueKey('step_seq_volume_knob'),
            label: 'Volume',
            min: 0,
            max: 127,
            defaultValue: 110,
            size: 42,
            accentColor: const Color(0xFF00E676),
            value: data.volume.toDouble(),
            onChanged: (v) {
              data.volume = v.round();
              editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendVolume: true);
            },
          ),
          if (widget.isCombi)
            RotaryKnob(
              key: const ValueKey('step_seq_combi_pan_knob'),
              label: 'Pan',
              min: 0,
              max: 127,
              defaultValue: 64,
              markerValue: 64,
              size: 42,
              accentColor: const Color(0xFF00E5FF),
              value: data.pan.toDouble(),
              valueFormatter: (v) => StepSeqCatalog.formatCombiPan(v.round()),
              onChanged: (v) {
                data.pan = v.round();
                editor.notifyStepSeqChanged(isCombi: true, sendPan: true);
              },
            )
          else ...[
            RotaryKnob(
              key: const ValueKey('step_seq_prog_detune_knob'),
              label: 'Detune',
              min: -50,
              max: 50,
              defaultValue: 0,
              markerValue: 0,
              size: 42,
              accentColor: const Color(0xFF7C4DFF),
              value: data.detune.toDouble(),
              valueFormatter: (v) {
                final r = v.round();
                return r > 0 ? '+$r' : '$r';
              },
              onChanged: (v) {
                data.detune = v.round();
                editor.notifyStepSeqChanged(isCombi: false, sendDetune: true);
              },
            ),
            _StepDropdown<String>(
              key: const ValueKey('step_seq_prog_bus1_dropdown'),
              label: 'BUS 1',
              value: StepSeqCatalog.busOptions.contains(data.bus1) ? data.bus1 : 'L/R',
              items: StepSeqCatalog.busOptions,
              itemLabel: (v) => v,
              onChanged: (v) {
                data.bus1 = v;
                editor.notifyStepSeqChanged(isCombi: false, sendBus1: true);
              },
            ),
            _StepDropdown<String>(
              key: const ValueKey('step_seq_prog_bus2_dropdown'),
              label: 'BUS 2',
              value: StepSeqCatalog.busOptions.contains(data.bus2) ? data.bus2 : 'IFX1',
              items: StepSeqCatalog.busOptions,
              itemLabel: (v) => v,
              onChanged: (v) {
                data.bus2 = v;
                editor.notifyStepSeqChanged(isCombi: false);
              },
            ),
          ],
          _StepDropdown<String>(
            key: const ValueKey('step_seq_resolution_dropdown'),
            label: 'Resolution',
            value: StepSeqCatalog.resolutions.contains(data.resolution) ? data.resolution : '1/16',
            items: StepSeqCatalog.resolutions,
            itemLabel: (v) => v,
            onChanged: (v) {
              data.resolution = v;
              editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendResolution: true);
            },
          ),
          RotaryKnob(
            key: const ValueKey('step_seq_length_knob'),
            label: 'Length',
            min: 1,
            max: 64,
            defaultValue: 4,
            size: 42,
            accentColor: const Color(0xFFFFC107),
            value: data.length.clamp(1, 64).toDouble(),
            valueFormatter: (v) => '${v.round()}',
            onChanged: (v) {
              data.length = v.round().clamp(1, 64);
              editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendLength: true);
            },
          ),
          _StepDropdown<String>(
            key: const ValueKey('step_seq_midi_out_ch_dropdown'),
            label: 'MIDI Out Ch',
            value: CombiDrumTrackConfig.midiOutChannelOptions.contains(editor.combiDrumTrack.midiOutCh)
                ? editor.combiDrumTrack.midiOutCh
                : '10',
            items: CombiDrumTrackConfig.midiOutChannelOptions,
            itemLabel: (v) => v,
            onChanged: (v) => editor.updateCombiDrumTrack(midiOutCh: v),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Steps/Beat (${data.activeStepCount})',
                style: const TextStyle(fontSize: 9, color: Colors.white60, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              SegmentedButton<String>(
                key: const ValueKey('step_seq_spb_segmented'),
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: StepSeqCatalog.stepsPerBeatOptions
                    .map((o) => ButtonSegment<String>(
                          value: o,
                          label: Text(o, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                        ))
                    .toList(),
                selected: {data.stepsPerBeat},
                onSelectionChanged: (s) {
                  data.stepsPerBeat = s.first;
                  editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendStepsPerBeat: true);
                },
              ),
            ],
          ),
          // Tombol Cepat Length: 4, 8, 16, 32, 64
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Length Quick',
                style: TextStyle(fontSize: 9, color: Colors.white60, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Wrap(
                key: const ValueKey('step_seq_length_quick_buttons'),
                spacing: 3,
                runSpacing: 3,
                children: const [4, 8, 16, 32, 64].map((presetLen) {
                  final active = data.length == presetLen;
                  return InkWell(
                    key: ValueKey('step_seq_len_btn_$presetLen'),
                    borderRadius: BorderRadius.circular(5),
                    onTap: () {
                      data.length = presetLen;
                      editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendLength: true);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                      decoration: BoxDecoration(
                        color: active ? const Color(0xFFFFC107) : const Color(0xFF141B29),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: active ? const Color(0xFFFFC107) : const Color(0xFF28354E),
                        ),
                      ),
                      child: Text(
                        '$presetLen',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: active ? Colors.black : Colors.white70,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ],
      ),
    );

    // Panel 2: MOD
    final modPanel = CollapsiblePanel(
      key: const ValueKey('step_seq_mod_panel'),
      panelId: 'step_seq_mod_${widget.isCombi ? "c" : "p"}',
      title: '2. MOD (Velocity - Swing - Accent)',
      icon: Icons.tune,
      accentColor: const Color(0xFFFFC107),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          RotaryKnob(
            key: const ValueKey('step_seq_mod_velocity'),
            label: 'Velocity',
            min: 1,
            max: 127,
            defaultValue: 100,
            size: 44,
            accentColor: const Color(0xFF00E5FF),
            value: data.velocity.toDouble(),
            onChanged: (v) {
              data.velocity = v.round().clamp(1, 127);
              editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendModVelocity: true);
            },
          ),
          RotaryKnob(
            key: const ValueKey('step_seq_mod_swing'),
            label: 'Swing',
            min: -100,
            max: 100,
            defaultValue: 0,
            markerValue: 0,
            size: 44,
            accentColor: const Color(0xFFFFC107),
            value: data.swing.toDouble(),
            valueFormatter: (v) {
              final r = v.round();
              return r > 0 ? '+$r%' : '$r%';
            },
            onChanged: (v) {
              data.swing = v.round().clamp(-100, 100);
              editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendModSwing: true);
            },
          ),
          RotaryKnob(
            key: const ValueKey('step_seq_mod_accent'),
            label: 'Accent',
            min: 0,
            max: 127,
            defaultValue: 112,
            size: 44,
            accentColor: const Color(0xFFFF7043),
            value: data.accent.toDouble(),
            onChanged: (v) {
              data.accent = v.round().clamp(0, 127);
              editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendModAccent: true);
            },
          ),
        ],
      ),
    );

    // Panel 5: Preset Genre, Dinamika & Save / Load JSON (digabung sejajar di baris atas)
    final presetsPanel = CollapsiblePanel(
      key: const ValueKey('step_seq_presets_panel'),
      panelId: 'step_seq_presets_${widget.isCombi ? "c" : "p"}',
      title: '5. Preset Genre, Dinamika & Save / Load JSON',
      icon: Icons.auto_awesome,
      accentColor: const Color(0xFFFFC107),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              FilledButton.icon(
                key: const ValueKey('step_seq_genre_preset_btn'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: const Color(0xFF00E5FF),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
                icon: const Icon(Icons.library_music, size: 14),
                label: const Text('Preset Genre...', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900)),
                onPressed: () => _openGenrePresetPicker(context, editor, data),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('step_seq_save_json_btn'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                ),
                icon: const Icon(Icons.save_alt, size: 14),
                label: const Text('Save JSON', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                onPressed: () => _openSaveJsonDialog(context, data),
              ),
              OutlinedButton.icon(
                key: const ValueKey('step_seq_load_json_btn'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                ),
                icon: const Icon(Icons.folder_open, size: 14),
                label: const Text('Load JSON', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                onPressed: () => _openLoadJsonDialog(context, editor, data),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('step_seq_save_midi_btn'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: const Color(0xFF00E676).withValues(alpha: 0.2),
                  foregroundColor: const Color(0xFF69F0AE),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                ),
                icon: const Icon(Icons.music_note, size: 14),
                label: const Text('Save MIDI', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                onPressed: () => _openSaveMidiDialog(context, editor, data),
              ),
              OutlinedButton.icon(
                key: const ValueKey('step_seq_load_midi_btn'),
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: const Color(0xFF69F0AE),
                  side: BorderSide(color: const Color(0xFF00E676).withValues(alpha: 0.5)),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                ),
                icon: const Icon(Icons.file_upload, size: 14),
                label: const Text('Load MIDI', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                onPressed: () => _openLoadMidiDialog(context, editor, data),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _DynChip(
                key: const ValueKey('step_dyn_humanize'),
                label: 'Humanize',
                onTap: () {
                  data.applyHumanize();
                  editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                  setState(() => _statusMessage = 'Dinamika Humanize diterapkan');
                },
              ),
              _DynChip(
                key: const ValueKey('step_dyn_accent_downbeat'),
                label: 'Accent Downbeat',
                onTap: () {
                  data.applyAccentDownbeat();
                  editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                  setState(() => _statusMessage = 'Dinamika Accent Downbeat diterapkan');
                },
              ),
              _DynChip(
                key: const ValueKey('step_dyn_crescendo'),
                label: 'Crescendo',
                onTap: () {
                  data.applyCrescendo();
                  editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                  setState(() => _statusMessage = 'Dinamika Crescendo diterapkan');
                },
              ),
              _DynChip(
                key: const ValueKey('step_dyn_decrescendo'),
                label: 'Decrescendo',
                onTap: () {
                  data.applyDecrescendo();
                  editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                  setState(() => _statusMessage = 'Dinamika Decrescendo diterapkan');
                },
              ),
              _DynChip(
                key: const ValueKey('step_dyn_ghost'),
                label: 'Ghost Notes',
                onTap: () {
                  data.applyGhostNotes();
                  editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                  setState(() => _statusMessage = 'Ghost Notes ditambahkan');
                },
              ),
              _DynChip(
                key: const ValueKey('step_dyn_flat'),
                label: 'Flat Velocity',
                onTap: () {
                  data.applyFlatVelocity();
                  editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                  setState(() => _statusMessage = 'Velocity diratakan ke ${data.velocity}');
                },
              ),
              _DynChip(
                key: const ValueKey('step_dyn_random'),
                label: 'Randomize Velocity',
                onTap: () {
                  data.applyRandomizeVelocity();
                  editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                  setState(() => _statusMessage = 'Velocity diacak');
                },
              ),
            ],
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 4),
            Text(
              _statusMessage!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 9.5, color: Color(0xFF00E676), fontWeight: FontWeight.w700),
            ),
          ],
        ],
      ),
    );

    return Focus(
      focusNode: _focusNode,
      onKeyEvent: (_, event) => _handleKeyEvent(event, editor, data),
      child: ListView(
        key: ValueKey('step_seq_page_${widget.isCombi ? "combi" : "prog"}'),
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 14),
        children: [
          // BARIS ATAS TERPADU (1 Baris Horizontal): 1. Basic | 2. MOD | 5. Preset Genre, Dinamika & Save / Load JSON
          LayoutBuilder(
            key: const ValueKey('step_seq_top_row'),
            builder: (_, box) {
              if (box.maxWidth >= 980) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: basicPanel),
                    const SizedBox(width: 6),
                    Expanded(flex: 3, child: modPanel),
                    const SizedBox(width: 6),
                    Expanded(flex: 4, child: presetsPanel),
                  ],
                );
              }
              return SingleChildScrollView(
                key: const ValueKey('step_seq_top_row_scroll'),
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 380, child: basicPanel),
                    const SizedBox(width: 6),
                    SizedBox(width: 230, child: modPanel),
                    const SizedBox(width: 6),
                    SizedBox(width: 320, child: presetsPanel),
                  ],
                ),
              );
            },
          ),

          // 3. EDIT PANEL (Tabel Grafik Interaktif 12 × 64 + Play/Stop + Sound Source + Select/Shortcut Toolbar + Arrow Inspector)
          CollapsiblePanel(
            key: const ValueKey('step_seq_edit_panel'),
            panelId: 'step_seq_edit_${widget.isCombi ? "c" : "p"}',
            title: '3. Edit (Grid Interaktif Tone 12–01 × Step 1–64)',
            icon: Icons.grid_on,
            accentColor: const Color(0xFF00E676),
            headerTrailing: Wrap(
              spacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(
                  key: const ValueKey('step_seq_edit_play_btn'),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  selected: data.running,
                  selectedColor: const Color(0xFF00E676),
                  backgroundColor: const Color(0xFF14222A),
                  label: Text(
                    data.running ? 'STOP ■' : 'PLAY ▶',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: data.running ? Colors.black : const Color(0xFF69F0AE),
                    ),
                  ),
                  onSelected: (_) => _togglePlayhead(editor, data),
                ),
                for (final v in StepSeqVariation.values)
                  ChoiceChip(
                    key: ValueKey('step_seq_var_${v.name}'),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    selected: data.activeVariation == v,
                    selectedColor: v == StepSeqVariation.fill ? const Color(0xFFFF7043) : const Color(0xFF00E5FF),
                    backgroundColor: const Color(0xFF141B29),
                    label: Text(
                      v == StepSeqVariation.fill ? 'FILL' : 'VAR ${v.name.toUpperCase()}',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w900,
                        color: data.activeVariation == v ? Colors.black : Colors.white70,
                      ),
                    ),
                    onSelected: (_) {
                      data.activeVariation = v;
                      editor.notifyStepSeqChanged(
                        isCombi: widget.isCombi,
                        sendAllActiveBitmasks: true,
                      );
                    },
                  ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Toolbar Alat, Sumber Suara Playback & Operasi Seleksi / Pintasan
                Wrap(
                  spacing: 5,
                  runSpacing: 5,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // Pemilih Sumber Suara Per-Sesi: Korg Kross 2 MIDI Out vs Custom App Sampler
                    Container(
                      key: const ValueKey('step_seq_sound_source_selector'),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF121A2A),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: data.soundSource == StepSeqSoundSource.customAppSampler
                              ? const Color(0xFFE040FB).withValues(alpha: 0.7)
                              : const Color(0xFF00E5FF).withValues(alpha: 0.55),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.volume_up, size: 12, color: Colors.white60),
                          const SizedBox(width: 4),
                          DropdownButtonHideUnderline(
                            child: DropdownButton<StepSeqSoundSource>(
                              key: const ValueKey('step_seq_sound_source_dropdown'),
                              isDense: true,
                              dropdownColor: const Color(0xFF151D2C),
                              value: data.soundSource,
                              items: const [
                                DropdownMenuItem(
                                  value: StepSeqSoundSource.korgMidiOut,
                                  child: Text('Korg Kross 2 MIDI Out', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                                ),
                                DropdownMenuItem(
                                  value: StepSeqSoundSource.customAppSampler,
                                  child: Text('Custom App Sampler', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                                ),
                              ],
                              onChanged: (v) {
                                if (v == null) return;
                                data.soundSource = v;
                                if (v == StepSeqSoundSource.customAppSampler) {
                                  data.instrumentMode = StepSeqInstrumentMode.customSampler;
                                }
                                editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(width: 1, height: 22, color: const Color(0xFF28354E)),
                    _ToolChip(
                      key: const ValueKey('step_tool_select'),
                      icon: Icons.select_all,
                      label: 'Select',
                      active: _tool == StepSeqTool.select,
                      onTap: () => setState(() {
                        _tool = StepSeqTool.select;
                        _rampStartStep = null;
                      }),
                    ),
                    _ToolChip(
                      key: const ValueKey('step_tool_draw'),
                      icon: Icons.edit,
                      label: 'Draw',
                      active: _tool == StepSeqTool.draw,
                      onTap: () => setState(() {
                        _tool = StepSeqTool.draw;
                        _rampStartStep = null;
                      }),
                    ),
                    _ToolChip(
                      key: const ValueKey('step_tool_erase'),
                      icon: Icons.auto_fix_off,
                      label: 'Erase',
                      active: _tool == StepSeqTool.erase,
                      onTap: () => setState(() {
                        _tool = StepSeqTool.erase;
                        _rampStartStep = null;
                      }),
                    ),
                    _ToolChip(
                      key: const ValueKey('step_tool_ramp'),
                      icon: Icons.show_chart,
                      label: _rampStartStep == null ? 'Line/Ramp' : 'Ramp (${_rampStartStep! + 1}->?)',
                      active: _tool == StepSeqTool.ramp,
                      accent: const Color(0xFFFFC107),
                      onTap: () => setState(() {
                        _tool = StepSeqTool.ramp;
                        _rampStartStep = null;
                      }),
                    ),
                    // Divider ringan
                    Container(width: 1, height: 22, color: const Color(0xFF28354E)),
                    // Aksi Seleksi Blok (Copy, Paste, Duplicate, Delete, Shift L/R/U/D, Batch Velocity)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF132236),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.5)),
                      ),
                      child: Text(
                        'Sel: ${_selectedCells.length}',
                        key: const ValueKey('step_selection_count_badge'),
                        style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF)),
                      ),
                    ),
                    _CompactToolbarBtn(
                      key: const ValueKey('step_sel_copy_btn'),
                      label: 'Copy',
                      tooltip: 'Copy Seleksi (Ctrl+C)',
                      onTap: () => _doCopySelection(data),
                    ),
                    _CompactToolbarBtn(
                      key: const ValueKey('step_sel_paste_btn'),
                      label: 'Paste',
                      tooltip: 'Paste Seleksi (Ctrl+V)',
                      onTap: data.hasCopiedSelection ? () => _doPasteSelection(editor, data) : null,
                    ),
                    _CompactToolbarBtn(
                      key: const ValueKey('step_sel_dup_btn'),
                      label: 'Dup',
                      tooltip: 'Duplicate Seleksi (Ctrl+D)',
                      onTap: () => _doDuplicateSelection(editor, data),
                    ),
                    _CompactToolbarBtn(
                      key: const ValueKey('step_sel_del_btn'),
                      label: 'Delete',
                      tooltip: 'Hapus Seleksi (Del)',
                      danger: true,
                      onTap: () => _doDeleteSelection(editor, data),
                    ),
                    _CompactToolbarBtn(
                      key: const ValueKey('step_sel_shift_left_btn'),
                      label: '←Step',
                      tooltip: 'Geser Seleksi ke Kiri 1 Step',
                      onTap: () => _doShiftSelection(editor, data, dStep: -1),
                    ),
                    _CompactToolbarBtn(
                      key: const ValueKey('step_sel_shift_right_btn'),
                      label: 'Step→',
                      tooltip: 'Geser Seleksi ke Kanan 1 Step',
                      onTap: () => _doShiftSelection(editor, data, dStep: 1),
                    ),
                    _CompactToolbarBtn(
                      key: const ValueKey('step_sel_shift_up_btn'),
                      label: '↑Tone',
                      tooltip: 'Geser Seleksi Naik 1 Tone',
                      onTap: () => _doShiftSelection(editor, data, dTone: 1),
                    ),
                    _CompactToolbarBtn(
                      key: const ValueKey('step_sel_shift_down_btn'),
                      label: '↓Tone',
                      tooltip: 'Geser Seleksi Turun 1 Tone',
                      onTap: () => _doShiftSelection(editor, data, dTone: -1),
                    ),
                    _CompactToolbarBtn(
                      key: const ValueKey('step_sel_batch_vel_btn'),
                      label: 'Batch Vel',
                      tooltip: 'Ubah Velocity Semua Note Terpilih',
                      accent: const Color(0xFFFFC107),
                      onTap: () => _openBatchVelocityDialog(context, editor, data),
                    ),
                    // Clear, Undo/Redo & Bar Utilities
                    _CompactToolbarBtn(
                      key: const ValueKey('step_clear_row_btn'),
                      label: 'Clr T${(_selectedToneIdx + 1).toString().padLeft(2, '0')}',
                      onTap: () {
                        data.clearRow(_selectedToneIdx);
                        editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendAllActiveBitmasks: true);
                      },
                    ),
                    _CompactToolbarBtn(
                      key: const ValueKey('step_clear_all_btn'),
                      label: 'Clr All',
                      danger: true,
                      onTap: () {
                        data.clearAll();
                        editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendAllActiveBitmasks: true);
                      },
                    ),
                    IconButton(
                      key: const ValueKey('step_undo_btn'),
                      tooltip: 'Undo (Ctrl+Z)',
                      visualDensity: VisualDensity.compact,
                      onPressed: data.canUndo ? () => _doUndo(editor, data) : null,
                      icon: const Icon(Icons.undo, size: 16),
                    ),
                    IconButton(
                      key: const ValueKey('step_redo_btn'),
                      tooltip: 'Redo (Ctrl+Y)',
                      visualDensity: VisualDensity.compact,
                      onPressed: data.canRedo ? () => _doRedo(editor, data) : null,
                      icon: const Icon(Icons.redo, size: 16),
                    ),
                    _CompactToolbarBtn(
                      key: const ValueKey('step_copy_bar_btn'),
                      label: 'Copy B${_selectedBarIdx + 1}',
                      onTap: () {
                        data.copyBar(_selectedBarIdx);
                        setState(() => _statusMessage = 'Bar ${_selectedBarIdx + 1} disalin');
                      },
                    ),
                    _CompactToolbarBtn(
                      key: const ValueKey('step_paste_bar_btn'),
                      label: 'Paste B${_selectedBarIdx + 1}',
                      onTap: data.hasCopiedBar
                          ? () {
                              data.pasteBar(_selectedBarIdx);
                              editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendAllActiveBitmasks: true);
                              setState(() => _statusMessage = 'Bar ditempel ke Bar ${_selectedBarIdx + 1}');
                            }
                          : null,
                    ),
                    _CompactToolbarBtn(
                      key: const ValueKey('step_dup_bar_btn'),
                      label: 'Dup Bar',
                      onTap: () {
                        data.duplicateBar(_selectedBarIdx);
                        editor.notifyStepSeqChanged(isCombi: widget.isCombi, sendAllActiveBitmasks: true);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // Mode Navigasi Tombol Panah & Inspector Sel + Hint Shortcut
                Container(
                  key: const ValueKey('step_cell_inspector_bar'),
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A0E16),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF28354E)),
                  ),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _MiniArrowBtn(
                            key: const ValueKey('step_nav_up'),
                            icon: Icons.keyboard_arrow_up,
                            onTap: () => setState(() {
                              _selectedToneIdx = (_selectedToneIdx + 1).clamp(0, 11);
                              _selectedCells
                                ..clear()
                                ..add((_selectedToneIdx, _selectedStepIdx));
                            }),
                          ),
                          _MiniArrowBtn(
                            key: const ValueKey('step_nav_down'),
                            icon: Icons.keyboard_arrow_down,
                            onTap: () => setState(() {
                              _selectedToneIdx = (_selectedToneIdx - 1).clamp(0, 11);
                              _selectedCells
                                ..clear()
                                ..add((_selectedToneIdx, _selectedStepIdx));
                            }),
                          ),
                          _MiniArrowBtn(
                            key: const ValueKey('step_nav_left'),
                            icon: Icons.keyboard_arrow_left,
                            onTap: () => setState(() {
                              _selectedStepIdx = (_selectedStepIdx - 1).clamp(0, 63);
                              _selectedBarIdx = _selectedStepIdx ~/ 16;
                              _selectedCells
                                ..clear()
                                ..add((_selectedToneIdx, _selectedStepIdx));
                            }),
                          ),
                          _MiniArrowBtn(
                            key: const ValueKey('step_nav_right'),
                            icon: Icons.keyboard_arrow_right,
                            onTap: () => setState(() {
                              _selectedStepIdx = (_selectedStepIdx + 1).clamp(0, 63);
                              _selectedBarIdx = _selectedStepIdx ~/ 16;
                              _selectedCells
                                ..clear()
                                ..add((_selectedToneIdx, _selectedStepIdx));
                            }),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF141B29),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Tone ${(_selectedToneIdx + 1).toString().padLeft(2, '0')} · Step = ${_selectedStepIdx + 1} · Velocity = ${selVel <= 0 ? 'N/A' : selVel.toString().padLeft(3, '0')}',
                          key: const ValueKey('step_inspector_summary_text'),
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF00E5FF),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 140,
                        height: 28,
                        child: Slider(
                          key: const ValueKey('step_inspector_vel_slider'),
                          min: 0,
                          max: 127,
                          value: selVel.toDouble(),
                          activeColor: const Color(0xFFFFC107),
                          onChanged: (v) {
                            data.setCellVelocity(_selectedToneIdx, _selectedStepIdx, v.round());
                            editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                          },
                        ),
                      ),
                      OutlinedButton(
                        key: const ValueKey('step_inspector_na_btn'),
                        style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                        onPressed: () {
                          data.setCellVelocity(_selectedToneIdx, _selectedStepIdx, selVel > 0 ? 0 : data.velocity);
                          editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                        },
                        child: Text(selVel > 0 ? 'Set N/A' : 'Set ${data.velocity}', style: const TextStyle(fontSize: 10)),
                      ),
                      const Text(
                        '2×Klik: Toggle/Vel · Drag: Box/Draw · Shift: Rentang · Ctrl: Multi · Ctrl+C/V/D/Z · Del',
                        style: TextStyle(fontSize: 9, color: Colors.white54),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),

                // Tabel Grafik Interaktif 12 × 64 (Sticky Kiri Tone 12–01 + Sticky Header Step 1–64 + Playhead LED + Marquee Box)
                _buildSticky12x64Grid(context, editor, data),
              ],
            ),
          ),

          // 4. INSTRUMENT & CUSTOM SAMPLER PANEL (Mode Korg Kross 2 vs Mode Custom Sampler)
          CollapsiblePanel(
            key: const ValueKey('step_seq_instrument_panel'),
            panelId: 'step_seq_inst_${widget.isCombi ? "c" : "p"}',
            title: data.instrumentMode == StepSeqInstrumentMode.customSampler
                ? '4. Instrument — Panel Custom Sampler (Audio Lokal & 16 Sample Pad)'
                : (widget.isCombi
                    ? '4. Instrument (Tone 12–01 · Korg Kross 2 GROUP / ALL)'
                    : '4. Instrument (Tone 12–01 · Instrument Select Aktif Jika Group = ALL)'),
            icon: data.instrumentMode == StepSeqInstrumentMode.customSampler ? Icons.graphic_eq : Icons.music_note,
            accentColor: const Color(0xFFE040FB),
            headerTrailing: Wrap(
              spacing: 4,
              children: [
                ChoiceChip(
                  key: const ValueKey('step_inst_mode_korg'),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  selected: data.instrumentMode == StepSeqInstrumentMode.korgKross2,
                  selectedColor: const Color(0xFF00E5FF),
                  backgroundColor: const Color(0xFF141B29),
                  label: Text(
                    'Korg Kross 2',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: data.instrumentMode == StepSeqInstrumentMode.korgKross2 ? Colors.black : Colors.white70,
                    ),
                  ),
                  onSelected: (_) {
                    data.instrumentMode = StepSeqInstrumentMode.korgKross2;
                    editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                  },
                ),
                ChoiceChip(
                  key: const ValueKey('step_inst_mode_sampler'),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  selected: data.instrumentMode == StepSeqInstrumentMode.customSampler,
                  selectedColor: const Color(0xFFE040FB),
                  backgroundColor: const Color(0xFF141B29),
                  label: Text(
                    'Custom Sampler',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: data.instrumentMode == StepSeqInstrumentMode.customSampler ? Colors.black : Colors.white70,
                    ),
                  ),
                  onSelected: (_) {
                    data.instrumentMode = StepSeqInstrumentMode.customSampler;
                    data.soundSource = StepSeqSoundSource.customAppSampler;
                    editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                  },
                ),
              ],
            ),
            child: LayoutBuilder(
              key: const ValueKey('step_seq_instrument_grid'),
              builder: (_, box) {
                final w = box.maxWidth;
                final cols = w >= 960 ? 6 : (w >= 640 ? 4 : (w >= 460 ? 3 : 2));
                const spacing = 6.0;
                final cardW = ((w - spacing * (cols - 1)) / cols).clamp(110.0, 420.0);

                if (data.instrumentMode == StepSeqInstrumentMode.customSampler) {
                  return Wrap(
                    key: const ValueKey('step_seq_custom_sampler_panel'),
                    spacing: spacing,
                    runSpacing: spacing,
                    children: List.generate(12, (idx) {
                      final toneIdx = 11 - idx; // 12 -> 01
                      final tone = data.tones[toneIdx];
                      final col = _kStepToneColors[toneIdx];
                      final isRxActive = editor.stepSeqActiveRxTones.contains(toneIdx);
                      final hasSample = tone.customSamplePath != null && tone.customSamplePath!.isNotEmpty;

                      return SizedBox(
                        key: ValueKey('step_inst_row_${tone.toneNumber}'),
                        width: cardW,
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: isRxActive
                                ? const Color(0xFF00E676).withValues(alpha: 0.14)
                                : const Color(0xFF0D121E),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isRxActive
                                  ? const Color(0xFF00E676)
                                  : (hasSample || tone.padSamplerTrigger != null
                                      ? const Color(0xFFE040FB).withValues(alpha: 0.7)
                                      : const Color(0xFF23304A)),
                              width: (isRxActive || hasSample || tone.padSamplerTrigger != null) ? 1.3 : 0.8,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 3.5,
                                    height: 14,
                                    margin: const EdgeInsets.only(right: 4),
                                    decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(2)),
                                  ),
                                  Text(
                                    'T${tone.toneNumber.toString().padLeft(2, '0')} · ${StepSeqCatalog.nativeGroupForTone(tone.toneNumber)}',
                                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: col),
                                  ),
                                  const Spacer(),
                                  InkWell(
                                    key: ValueKey('step_sampler_play_${tone.toneNumber}'),
                                    onTap: () => _triggerToneSound(editor, data, toneIdx, data.velocity, durationMs: 80),
                                    borderRadius: BorderRadius.circular(4),
                                    child: const Padding(
                                      padding: EdgeInsets.all(2),
                                      child: Icon(Icons.play_arrow, size: 15, color: Color(0xFF00E676)),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              // Tombol Pilih File Audio Lokal (.wav / .ogg / .mp3)
                              Row(
                                children: [
                                  Expanded(
                                    child: InkWell(
                                      key: ValueKey('step_sampler_pick_${tone.toneNumber}'),
                                      onTap: () => _pickCustomAudioSample(editor, tone),
                                      borderRadius: BorderRadius.circular(5),
                                      child: Container(
                                        height: 24,
                                        padding: const EdgeInsets.symmetric(horizontal: 5),
                                        alignment: Alignment.centerLeft,
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF141B29),
                                          borderRadius: BorderRadius.circular(5),
                                          border: Border.all(
                                            color: hasSample ? const Color(0xFF00E676) : const Color(0xFF2A3752),
                                          ),
                                        ),
                                        child: Text(
                                          hasSample ? (tone.customSampleName ?? 'Audio File') : 'Pilih .wav/.ogg/.mp3',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            color: hasSample ? const Color(0xFF69F0AE) : Colors.white54,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (hasSample) ...[
                                    const SizedBox(width: 3),
                                    InkWell(
                                      onTap: () {
                                        tone.customSamplePath = null;
                                        tone.customSampleName = null;
                                        editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                                      },
                                      child: const Icon(Icons.close, size: 14, color: Colors.white54),
                                    ),
                                  ],
                                ],
                              ),
                              const SizedBox(height: 4),
                              // Dropdown Trigger 16 Sample Pad Korg Kross 2
                              Container(
                                height: 24,
                                padding: const EdgeInsets.symmetric(horizontal: 5),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF141B29),
                                  borderRadius: BorderRadius.circular(5),
                                  border: Border.all(
                                    color: tone.padSamplerTrigger != null
                                        ? const Color(0xFFFFC107)
                                        : const Color(0xFF2A3752),
                                  ),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<int?>(
                                    key: ValueKey('step_sampler_pad_${tone.toneNumber}'),
                                    isDense: true,
                                    isExpanded: true,
                                    dropdownColor: const Color(0xFF151D2C),
                                    value: tone.padSamplerTrigger,
                                    items: [
                                      const DropdownMenuItem<int?>(
                                        value: null,
                                        child: Text(
                                          'Pad Trigger: Off (Audio Lokal)',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 9.5, color: Colors.white60),
                                        ),
                                      ),
                                      for (int p = 1; p <= 16; p++)
                                        DropdownMenuItem<int?>(
                                          value: p,
                                          child: Text(
                                            'Kross 2 Sample Pad ${p.toString().padLeft(2, '0')}',
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFFFFC107),
                                            ),
                                          ),
                                        ),
                                    ],
                                    onChanged: (v) {
                                      tone.padSamplerTrigger = v;
                                      editor.notifyStepSeqChanged(isCombi: widget.isCombi);
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  );
                }

                // Mode Korg Kross 2: GROUP (Native Kross 2) / ALL + Instrument Select
                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: List.generate(12, (idx) {
                    final toneIdx = 11 - idx; // 12 -> 01
                    final tone = data.tones[toneIdx];
                    final col = _kStepToneColors[toneIdx];
                    final instrumentEnabled = widget.isCombi || tone.group == 'ALL';
                    final nativeGroupOptions = StepSeqCatalog.kross2GroupOptionsForTone(tone.toneNumber);
                    final effectiveGroup = nativeGroupOptions.contains(tone.group)
                        ? tone.group
                        : (tone.group == 'ALL' ? 'ALL' : nativeGroupOptions.first);
                    final options = StepSeqCatalog.instrumentLabelsForGroup(effectiveGroup);
                    final currentValue = options.contains(tone.instrumentLabel)
                        ? tone.instrumentLabel
                        : options.first;

                    final isRxActive = editor.stepSeqActiveRxTones.contains(toneIdx);

                    return SizedBox(
                      key: ValueKey('step_inst_row_${tone.toneNumber}'),
                      width: cardW,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: isRxActive
                              ? const Color(0xFF00E676).withValues(alpha: 0.14)
                              : const Color(0xFF0D121E),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isRxActive
                                ? const Color(0xFF00E676)
                                : (_selectedToneIdx == toneIdx
                                    ? col
                                    : const Color(0xFF23304A)),
                            width: (isRxActive || _selectedToneIdx == toneIdx) ? 1.4 : 0.8,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Baris atas kartu: Tone 12..01 + Native Kross 2 GROUP / ALL dropdown
                            Row(
                              children: [
                                Container(
                                  width: 3.5,
                                  height: 14,
                                  margin: const EdgeInsets.only(right: 4),
                                  decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(2)),
                                ),
                                Text(
                                  'T${tone.toneNumber.toString().padLeft(2, '0')}',
                                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: col),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Container(
                                    height: 24,
                                    padding: const EdgeInsets.symmetric(horizontal: 5),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF141B29),
                                      borderRadius: BorderRadius.circular(5),
                                      border: Border.all(color: const Color(0xFF2A3752)),
                                    ),
                                    child: DropdownButtonHideUnderline(
                                      child: DropdownButton<String>(
                                        key: ValueKey('step_inst_group_${tone.toneNumber}'),
                                        isDense: true,
                                        isExpanded: true,
                                        dropdownColor: const Color(0xFF151D2C),
                                        value: effectiveGroup,
                                        items: nativeGroupOptions
                                            .map((g) => DropdownMenuItem(
                                                  value: g,
                                                  child: Text(
                                                    g == 'ALL' ? 'ALL' : '$g (Group)',
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
                                                  ),
                                                ))
                                            .toList(),
                                        onChanged: (v) {
                                          if (v == null) return;
                                          tone.group = v;
                                          final nextOpts = StepSeqCatalog.instrumentLabelsForGroup(v);
                                          if (!nextOpts.contains(tone.instrumentLabel)) {
                                            tone.instrumentLabel = nextOpts.first;
                                          }
                                          editor.notifyStepSeqChanged(
                                            isCombi: widget.isCombi,
                                            sendToneGroupIdx: toneIdx,
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            // Baris bawah kartu: Instrument Select (Note: Nama Instrument)
                            Container(
                              height: 26,
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              decoration: BoxDecoration(
                                color: instrumentEnabled ? const Color(0xFF141B29) : const Color(0xFF10131C),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(
                                  color: instrumentEnabled ? col.withValues(alpha: 0.55) : const Color(0xFF1E2534),
                                ),
                              ),
                              child: DropdownButtonHideUnderline(
                                child: DropdownButton<String>(
                                  key: ValueKey('step_inst_select_${tone.toneNumber}'),
                                  isDense: true,
                                  isExpanded: true,
                                  dropdownColor: const Color(0xFF151D2C),
                                  value: currentValue,
                                  items: options
                                      .map((opt) => DropdownMenuItem(
                                            value: opt,
                                            child: Text(
                                              opt,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color: instrumentEnabled ? Colors.white : Colors.white38,
                                              ),
                                            ),
                                          ))
                                      .toList(),
                                  onChanged: instrumentEnabled
                                      ? (v) {
                                          if (v == null) return;
                                          tone.instrumentLabel = v;
                                          editor.notifyStepSeqChanged(
                                            isCombi: widget.isCombi,
                                            sendToneInstrumentIdx: toneIdx,
                                          );
                                        }
                                      : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSticky12x64Grid(BuildContext context, Kross2EditorState editor, StepSeqData data) {
    final activeSteps = data.activeStepCount;
    final anySolo = data.tones.any((t) => t.solo);
    const double gridTotalW = 64 * _kCellW;
    const double gridTotalH = 12 * _kRowH;

    return LayoutBuilder(
      builder: (_, box) {
        final double leftColW = box.maxWidth < 520 ? 108.0 : 136.0;
        return Container(
          decoration: BoxDecoration(
            color: const Color(0xFF0A0E16),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF23304A)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              // Sticky Header: Tone 12–01 | Step 1..64 + Playhead LED
              SizedBox(
                height: _kHeaderH,
                child: Row(
                  children: [
                    Container(
                      width: leftColW,
                      height: _kHeaderH,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.centerLeft,
                      decoration: const BoxDecoration(
                        color: Color(0xFF131A29),
                        border: Border(
                          right: BorderSide(color: Color(0xFF28354E), width: 1.2),
                          bottom: BorderSide(color: Color(0xFF28354E), width: 1.2),
                        ),
                      ),
                      child: const Text(
                        'Tone · M/S',
                        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF)),
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _gridHeaderH,
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: List.generate(64, (s) {
                            final isPlayhead = _playheadStep == s;
                            final isBarStart = s % 16 == 0;
                            final isBeatStart = s % 4 == 0;
                            final isSelectedCol = _selectedStepIdx == s;
                            final isActiveRange = s < activeSteps;
                            return Container(
                              key: ValueKey('step_grid_hdr_${s + 1}'),
                              width: _kCellW,
                              height: _kHeaderH,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: isPlayhead
                                    ? const Color(0xFFFFC107)
                                    : (isSelectedCol
                                        ? const Color(0xFF1B2B45)
                                        : (isBarStart ? const Color(0xFF172034) : const Color(0xFF111725))),
                                border: Border(
                                  left: BorderSide(
                                    color: isBarStart
                                        ? const Color(0xFF00E5FF).withValues(alpha: 0.65)
                                        : (isBeatStart ? const Color(0xFF2D3B56) : const Color(0xFF1B2335)),
                                    width: isBarStart ? 1.3 : 0.6,
                                  ),
                                  bottom: const BorderSide(color: Color(0xFF28354E), width: 1.2),
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 5,
                                    height: 5,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isPlayhead
                                          ? Colors.black
                                          : (isBeatStart && isActiveRange
                                              ? const Color(0xFF00E676).withValues(alpha: 0.65)
                                              : Colors.transparent),
                                    ),
                                  ),
                                  Text(
                                    '${s + 1}',
                                    style: TextStyle(
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w900,
                                      color: isPlayhead
                                          ? Colors.black
                                          : (isActiveRange ? Colors.white70 : Colors.white24),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Body: Sticky Left Tone 12..01 + 64-Step Interactive Canvas & Marquee Box
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Sticky Left Column: Tone 12..01 + Mute / Solo
                  SizedBox(
                    width: leftColW,
                    child: Column(
                      children: List.generate(12, (idx) {
                        final toneIdx = 11 - idx; // 11 -> 0 (Tone 12..01)
                        final tone = data.tones[toneIdx];
                        final col = _kStepToneColors[toneIdx];
                        final isSelRow = _selectedToneIdx == toneIdx;
                        final isRxActive = editor.stepSeqActiveRxTones.contains(toneIdx);
                        final dynLabel = StepSeqCatalog.dynamicToneLabel(
                          program: data.program,
                          tone: tone,
                          mode: data.instrumentMode,
                        );

                        return Tooltip(
                          message: dynLabel.fullTooltip,
                          waitDuration: const Duration(milliseconds: 350),
                          child: GestureDetector(
                            onTap: () => setState(() {
                              _selectedToneIdx = toneIdx;
                              _selectedCells
                                ..clear()
                                ..add((toneIdx, _selectedStepIdx));
                            }),
                            child: Container(
                              key: ValueKey('step_grid_tone_label_${tone.toneNumber}'),
                              height: _kRowH,
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              decoration: BoxDecoration(
                                color: isRxActive
                                    ? const Color(0xFF00E676).withValues(alpha: 0.24)
                                    : (isSelRow ? const Color(0xFF17253B) : const Color(0xFF101624)),
                                border: const Border(
                                  right: BorderSide(color: Color(0xFF28354E), width: 1.2),
                                  bottom: BorderSide(color: Color(0xFF1A2233), width: 0.6),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    tone.toneNumber.toString().padLeft(2, '0'),
                                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: col),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      dynLabel.shortName,
                                      key: ValueKey('step_grid_tone_name_${tone.toneNumber}'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 8.5, color: Colors.white70),
                                    ),
                                  ),
                                  _MiniMSBtn(
                                    key: ValueKey('step_tone_mute_${tone.toneNumber}'),
                                    label: 'M',
                                    active: tone.muted,
                                    activeColor: const Color(0xFFFF5252),
                                    onTap: () {
                                      tone.muted = !tone.muted;
                                      editor.notifyStepSeqChanged(
                                        isCombi: widget.isCombi,
                                        sendToneMuteIdx: toneIdx,
                                      );
                                    },
                                  ),
                                  const SizedBox(width: 2),
                                  _MiniMSBtn(
                                    key: ValueKey('step_tone_solo_${tone.toneNumber}'),
                                    label: 'S',
                                    active: tone.solo,
                                    activeColor: const Color(0xFFFFC107),
                                    onTap: () {
                                      tone.solo = !tone.solo;
                                      editor.notifyStepSeqChanged(
                                        isCombi: widget.isCombi,
                                        sendToneSoloIdx: toneIdx,
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),

                  // 64-Step Scrollable Matrix dengan Scrollbar, Marquee Box, Drag Draw/Erase, Double-Tap & Context Menu
                  Expanded(
                    child: Listener(
                      onPointerSignal: (signal) {
                        if (signal is PointerScrollEvent && _gridBodyH.hasClients) {
                          final delta = signal.scrollDelta.dx != 0
                              ? signal.scrollDelta.dx
                              : (HardwareKeyboard.instance.isShiftPressed ? signal.scrollDelta.dy : 0.0);
                          if (delta != 0) {
                            final next = (_gridBodyH.offset + delta)
                                .clamp(0.0, _gridBodyH.position.maxScrollExtent);
                            _gridBodyH.jumpTo(next);
                          }
                        }
                      },
                      child: Scrollbar(
                        controller: _gridBodyH,
                        thumbVisibility: true,
                        interactive: true,
                        child: SingleChildScrollView(
                          controller: _gridBodyH,
                          scrollDirection: Axis.horizontal,
                          physics: const NeverScrollableScrollPhysics(),
                          child: Listener(
                            onPointerDown: (e) {
                              if (e.kind == PointerDeviceKind.mouse && e.buttons != kPrimaryMouseButton) return;
                              _pointerDownLocalPos = e.localPosition;
                              _isDraggingGrid = false;
                              _suppressNextTap = false;
                            },
                            onPointerMove: (e) {
                              final down = _pointerDownLocalPos;
                              if (down == null) return;
                              if (!_isDraggingGrid && (e.localPosition - down).distance >= 6.0) {
                                _isDraggingGrid = true;
                                _suppressNextTap = true;
                                _beginGridDrag(down, editor, data);
                              }
                              if (_isDraggingGrid) {
                                _updateGridDrag(e.localPosition, editor, data);
                              }
                            },
                            onPointerUp: (_) {
                              if (_isDraggingGrid) {
                                _endGridDrag(editor, data);
                              }
                              _pointerDownLocalPos = null;
                              _isDraggingGrid = false;
                            },
                            onPointerCancel: (_) {
                              if (_isDraggingGrid) {
                                _endGridDrag(editor, data);
                              }
                              _pointerDownLocalPos = null;
                              _isDraggingGrid = false;
                            },
                            child: GestureDetector(
                              key: const ValueKey('step_grid_interactive_surface'),
                              behavior: HitTestBehavior.opaque,
                              onTapUp: (d) => _handleGridTapUp(d, editor, data),
                              onDoubleTapDown: _tool == StepSeqTool.select
                                  ? (d) => _lastDoubleTapLocalPos = d.localPosition
                                  : null,
                              onDoubleTap: _tool == StepSeqTool.select
                                  ? () => _handleGridDoubleTap(editor, data)
                                  : null,
                              onSecondaryTapUp: (d) => _showGridContextMenu(context, d, editor, data),
                              child: SizedBox(
                              width: gridTotalW,
                              height: gridTotalH,
                              child: Stack(
                                children: [
                                  Column(
                                    children: List.generate(12, (idx) {
                                      final toneIdx = 11 - idx; // Tone 12..01
                                      final tone = data.tones[toneIdx];
                                      final col = _kStepToneColors[toneIdx];
                                      final rowMuted = tone.muted || (anySolo && !tone.solo);

                                      return Row(
                                        children: List.generate(64, (s) {
                                          final vel = data.activeGrid[toneIdx][s];
                                          final isActiveRange = s < activeSteps;
                                          final isPlayhead = _playheadStep == s;
                                          final isSelectedCell = _selectedCells.contains((toneIdx, s));
                                          final isCursor = _selectedToneIdx == toneIdx && _selectedStepIdx == s;
                                          final isBarStart = s % 16 == 0;
                                          final isBeatStart = s % 4 == 0;

                                          return Container(
                                            key: ValueKey('step_cell_${tone.toneNumber}_${s + 1}'),
                                            width: _kCellW,
                                            height: _kRowH,
                                            padding: const EdgeInsets.all(2),
                                            decoration: BoxDecoration(
                                              color: isSelectedCell
                                                  ? const Color(0xFF00E5FF).withValues(alpha: 0.22)
                                                  : (isPlayhead
                                                      ? const Color(0xFFFFC107).withValues(alpha: 0.16)
                                                      : (!isActiveRange
                                                          ? const Color(0xFF070A10)
                                                          : (isBeatStart ? const Color(0xFF101726) : const Color(0xFF0C111C)))),
                                              border: Border(
                                                left: BorderSide(
                                                  color: isCursor
                                                      ? Colors.white
                                                      : (isSelectedCell
                                                          ? const Color(0xFF00E5FF)
                                                          : (isBarStart
                                                              ? const Color(0xFF00E5FF).withValues(alpha: 0.45)
                                                              : (isBeatStart ? const Color(0xFF26334A) : const Color(0xFF161E2E)))),
                                                  width: isCursor ? 1.4 : (isBarStart ? 1.2 : 0.5),
                                                ),
                                                bottom: BorderSide(
                                                  color: isSelectedCell ? const Color(0xFF00E5FF) : const Color(0xFF172030),
                                                  width: isSelectedCell ? 1.0 : 0.6,
                                                ),
                                                top: isCursor
                                                    ? const BorderSide(color: Colors.white, width: 1.4)
                                                    : (isSelectedCell
                                                        ? const BorderSide(color: Color(0xFF00E5FF), width: 0.8)
                                                        : BorderSide.none),
                                                right: isCursor
                                                    ? const BorderSide(color: Colors.white, width: 1.4)
                                                    : (isSelectedCell
                                                        ? const BorderSide(color: Color(0xFF00E5FF), width: 0.8)
                                                        : BorderSide.none),
                                              ),
                                            ),
                                            child: vel > 0
                                                ? Align(
                                                    alignment: Alignment.bottomCenter,
                                                    child: FractionallySizedBox(
                                                      heightFactor: (vel / 127.0).clamp(0.22, 1.0),
                                                      widthFactor: 1.0,
                                                      child: Container(
                                                        decoration: BoxDecoration(
                                                          color: rowMuted
                                                              ? Colors.white24
                                                              : (isActiveRange ? col : col.withValues(alpha: 0.3)),
                                                          borderRadius: BorderRadius.circular(2.5),
                                                        ),
                                                      ),
                                                    ),
                                                  )
                                                : const SizedBox.shrink(),
                                          );
                                        }),
                                      );
                                    }),
                                  ),
                                  // Marquee Box saat Select + Drag
                                  if (_marqueeStart != null && _marqueeCurrent != null)
                                    Positioned.fromRect(
                                      rect: Rect.fromPoints(_marqueeStart!, _marqueeCurrent!).intersect(
                                        const Rect.fromLTWH(0, 0, gridTotalW, gridTotalH),
                                      ),
                                      child: IgnorePointer(
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF00E5FF).withValues(alpha: 0.16),
                                            border: Border.all(color: const Color(0xFF00E5FF), width: 1.4),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _StepDropdown<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<T> items;
  final String Function(T) itemLabel;
  final ValueChanged<T> onChanged;

  const _StepDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 9, color: Colors.white60, fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFF0A0E16),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: const Color(0xFF28354E)),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              isDense: true,
              dropdownColor: const Color(0xFF151D2C),
              value: value,
              items: items
                  .map((it) => DropdownMenuItem<T>(
                        value: it,
                        child: Text(
                          itemLabel(it),
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                        ),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) onChanged(v);
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _ToolChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Color accent;
  final VoidCallback onTap;

  const _ToolChip({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    this.accent = const Color(0xFF00E5FF),
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      selected: active,
      selectedColor: accent,
      backgroundColor: const Color(0xFF141B29),
      avatar: Icon(icon, size: 13, color: active ? Colors.black : accent),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: active ? Colors.black : Colors.white70,
        ),
      ),
      onSelected: (_) => onTap(),
    );
  }
}

class _CompactToolbarBtn extends StatelessWidget {
  final String label;
  final String? tooltip;
  final bool danger;
  final Color? accent;
  final VoidCallback? onTap;

  const _CompactToolbarBtn({
    super.key,
    required this.label,
    this.tooltip,
    this.danger = false,
    this.accent,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = danger
        ? const Color(0xFFFF8A80)
        : (accent ?? Colors.white);
    final btn = OutlinedButton(
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        minimumSize: const Size(0, 28),
        foregroundColor: fg,
        side: BorderSide(
          color: onTap == null
              ? Colors.white12
              : (accent ?? (danger ? const Color(0xFFFF5252) : const Color(0xFF2B3A57)))
                  .withValues(alpha: 0.7),
        ),
      ),
      onPressed: onTap,
      child: Text(label, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
    );
    return tooltip != null ? Tooltip(message: tooltip!, child: btn) : btn;
  }
}

class _DynChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _DynChip({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      label: Text(label, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700)),
      onPressed: onTap,
    );
  }
}

class _MiniArrowBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _MiniArrowBtn({super.key, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(5),
      child: Container(
        width: 24,
        height: 24,
        margin: const EdgeInsets.only(right: 2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFF172034),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: const Color(0xFF2D3C5C)),
        ),
        child: Icon(icon, size: 16, color: const Color(0xFF00E5FF)),
      ),
    );
  }
}

class _MiniMSBtn extends StatelessWidget {
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  const _MiniMSBtn({
    super.key,
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(3),
      child: Container(
        width: 16,
        height: 16,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? activeColor : const Color(0xFF182032),
          borderRadius: BorderRadius.circular(3),
          border: Border.all(color: active ? activeColor : const Color(0xFF2B3854), width: 0.7),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 8.5,
            fontWeight: FontWeight.w900,
            color: active ? Colors.black : Colors.white54,
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import 'control_magnifier.dart';

/// Pembungkus double-click / double-tap reset ke nilai default untuk semua tombol Fader & Slider,
/// dilengkapi dukungan opsional overlay kaca pembesar ([ControlMagnifierController]) saat disentuh/digeser.
/// Menggunakan [Listener] pasif (`HitTestBehavior.translucent`) agar tidak bentrok dengan
/// gesture drag/tap bawaan [Slider] di Gesture Arena (stabil di Desktop mouse maupun sentuh HP).
class DoubleTapResetWrapper extends StatefulWidget {
  final VoidCallback onReset;
  final Widget child;
  final String? tooltip;
  final String? magnifierLabel;
  final String? magnifierValueText;
  final Color magnifierColor;

  const DoubleTapResetWrapper({
    super.key,
    required this.onReset,
    required this.child,
    this.tooltip,
    this.magnifierLabel,
    this.magnifierValueText,
    this.magnifierColor = const Color(0xFF00E5FF),
  });

  @override
  State<DoubleTapResetWrapper> createState() => _DoubleTapResetWrapperState();
}

class _DoubleTapResetWrapperState extends State<DoubleTapResetWrapper> {
  final ControlMagnifierController _magnifier = ControlMagnifierController();
  DateTime? _lastTapTime;
  Offset? _lastTapPosition;
  bool _pointerActive = false;
  Offset _lastPointerGlobal = Offset.zero;

  bool get _hasMagnifier =>
      widget.magnifierLabel != null && widget.magnifierValueText != null;

  @override
  void didUpdateWidget(covariant DoubleTapResetWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pointerActive && _hasMagnifier && _magnifier.isShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pointerActive && _hasMagnifier) {
          _magnifier.update(
            globalPosition: _lastPointerGlobal,
            label: widget.magnifierLabel!,
            valueText: widget.magnifierValueText!,
            accentColor: widget.magnifierColor,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _magnifier.dispose();
    super.dispose();
  }

  void _handlePointerDown(PointerDownEvent event) {
    _pointerActive = true;
    _lastPointerGlobal = event.position;
    if (_hasMagnifier) {
      _magnifier.show(
        context: context,
        globalPosition: event.position,
        label: widget.magnifierLabel!,
        valueText: widget.magnifierValueText!,
        accentColor: widget.magnifierColor,
      );
    }
    final now = DateTime.now();
    final pos = event.position;
    if (_lastTapTime != null && _lastTapPosition != null) {
      final elapsedMs = now.difference(_lastTapTime!).inMilliseconds;
      final dist = (pos - _lastTapPosition!).distance;
      if (elapsedMs > 0 && elapsedMs <= 340 && dist <= 28.0) {
        _lastTapTime = null;
        _lastTapPosition = null;
        // Jalankan sesudah event tap bawaan Slider agar nilai langsung terkunci kembali ke default.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.onReset();
        });
        return;
      }
    }
    _lastTapTime = now;
    _lastTapPosition = pos;
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (!_pointerActive) return;
    _lastPointerGlobal = event.position;
    if (_hasMagnifier) {
      _magnifier.update(
        globalPosition: event.position,
        label: widget.magnifierLabel!,
        valueText: widget.magnifierValueText!,
        accentColor: widget.magnifierColor,
      );
    }
  }

  void _handlePointerEnd() {
    _pointerActive = false;
    _magnifier.hide();
  }

  @override
  Widget build(BuildContext context) {
    final content = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _handlePointerDown,
      onPointerMove: _handlePointerMove,
      onPointerUp: (_) => _handlePointerEnd(),
      onPointerCancel: (_) => _handlePointerEnd(),
      child: widget.child,
    );
    if (widget.tooltip == null) return content;
    return Tooltip(
      message: widget.tooltip!,
      waitDuration: const Duration(milliseconds: 650),
      child: content,
    );
  }
}

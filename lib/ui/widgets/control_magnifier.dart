import 'dart:ui';

import 'package:flutter/material.dart';

/// Overlay kaca pembesar (magnifier bubble) mengambang di atas jari/kontrol
/// saat pengguna menekan & menggeser Knob, Fader, atau Slider di layar sentuh.
///
/// Menggunakan [OverlayEntry] pada root overlay agar tidak pernah terpotong
/// oleh [ClipRect], [CollapsiblePanel], atau viewport scroll.
class ControlMagnifierController {
  OverlayEntry? _entry;
  Offset _globalPosition = Offset.zero;
  String _label = '';
  String _valueText = '';
  Color _accentColor = const Color(0xFF00E5FF);

  bool get isShowing => _entry != null;

  void show({
    required BuildContext context,
    required Offset globalPosition,
    required String label,
    required String valueText,
    Color accentColor = const Color(0xFF00E5FF),
  }) {
    _globalPosition = globalPosition;
    _label = label;
    _valueText = valueText;
    _accentColor = accentColor;

    if (_entry != null) {
      _entry!.markNeedsBuild();
      return;
    }

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    _entry = OverlayEntry(
      builder: (overlayCtx) {
        final screen = MediaQuery.of(overlayCtx).size;
        final isWideText = _valueText.length > 5;
        final bubbleW = isWideText ? 96.0 : 76.0;
        final bubbleH = 76.0;
        const fingerOffsetY = 64.0;

        final left = (_globalPosition.dx - bubbleW / 2).clamp(
          8.0,
          (screen.width - bubbleW - 8.0).clamp(8.0, double.infinity),
        );
        final preferTop = _globalPosition.dy - bubbleH - fingerOffsetY + 24.0;
        final top = preferTop >= 10.0
            ? preferTop
            : (_globalPosition.dy + 34.0).clamp(
                10.0,
                (screen.height - bubbleH - 10.0).clamp(10.0, double.infinity),
              );

        return Positioned(
          left: left,
          top: top,
          child: IgnorePointer(
            child: Material(
              color: Colors.transparent,
              child: _MagnifierBubble(
                label: _label,
                valueText: _valueText,
                accentColor: _accentColor,
                width: bubbleW,
                height: bubbleH,
                isCircle: !isWideText,
              ),
            ),
          ),
        );
      },
    );
    overlay.insert(_entry!);
  }

  void update({
    required Offset globalPosition,
    required String valueText,
    String? label,
    Color? accentColor,
  }) {
    _globalPosition = globalPosition;
    _valueText = valueText;
    if (label != null) _label = label;
    if (accentColor != null) _accentColor = accentColor;
    _entry?.markNeedsBuild();
  }

  void hide() {
    _entry?.remove();
    _entry = null;
  }

  void dispose() {
    hide();
  }
}

class _MagnifierBubble extends StatelessWidget {
  final String label;
  final String valueText;
  final Color accentColor;
  final double width;
  final double height;
  final bool isCircle;

  const _MagnifierBubble({
    required this.label,
    required this.valueText,
    required this.accentColor,
    required this.width,
    required this.height,
    required this.isCircle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('control_magnifier_overlay'),
      width: width,
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
      decoration: BoxDecoration(
        shape: isCircle ? BoxShape.circle : BoxShape.rectangle,
        borderRadius: isCircle ? null : BorderRadius.circular(38),
        gradient: RadialGradient(
          center: const Alignment(-0.25, -0.3),
          radius: 0.95,
          colors: [
            const Color(0xFF1D2940).withValues(alpha: 0.96),
            const Color(0xFF0A0F1A).withValues(alpha: 0.96),
          ],
        ),
        border: Border.all(color: accentColor, width: 2.0),
        boxShadow: [
          BoxShadow(
            color: accentColor.withValues(alpha: 0.32),
            blurRadius: 14,
            spreadRadius: 1,
          ),
          const BoxShadow(
            color: Colors.black87,
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: accentColor,
              fontSize: 9.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              valueText,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w900,
                height: 1.05,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pembungkus [Slider] untuk menampilkan kaca pembesar real-time saat disentuh/digeser.
class MagnifierSliderWrapper extends StatefulWidget {
  final String label;
  final String valueText;
  final Color accentColor;
  final Widget child;

  const MagnifierSliderWrapper({
    super.key,
    required this.label,
    required this.valueText,
    this.accentColor = const Color(0xFF00E5FF),
    required this.child,
  });

  @override
  State<MagnifierSliderWrapper> createState() => _MagnifierSliderWrapperState();
}

class _MagnifierSliderWrapperState extends State<MagnifierSliderWrapper> {
  final ControlMagnifierController _magnifier = ControlMagnifierController();
  bool _pointerActive = false;
  Offset _lastGlobal = Offset.zero;

  @override
  void didUpdateWidget(covariant MagnifierSliderWrapper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_pointerActive && _magnifier.isShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _pointerActive) {
          _magnifier.update(
            globalPosition: _lastGlobal,
            label: widget.label,
            valueText: widget.valueText,
            accentColor: widget.accentColor,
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

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        _pointerActive = true;
        _lastGlobal = e.position;
        _magnifier.show(
          context: context,
          globalPosition: e.position,
          label: widget.label,
          valueText: widget.valueText,
          accentColor: widget.accentColor,
        );
      },
      onPointerMove: (e) {
        if (!_pointerActive) return;
        _lastGlobal = e.position;
        _magnifier.update(
          globalPosition: e.position,
          label: widget.label,
          valueText: widget.valueText,
          accentColor: widget.accentColor,
        );
      },
      onPointerUp: (_) {
        _pointerActive = false;
        _magnifier.hide();
      },
      onPointerCancel: (_) {
        _pointerActive = false;
        _magnifier.hide();
      },
      child: widget.child,
    );
  }
}

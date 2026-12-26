import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../data/models/voice_models.dart';
import '../../../ui/widgets/control_magnifier.dart';
import '../../../ui/widgets/double_tap_reset_wrapper.dart';

/// Fader volume vertikal besar yang dioptimalkan untuk layar sentuh panggung (Dark Mode kontras tinggi)
/// dengan overlay kaca pembesar real-time saat digeser.
class VerticalLayerFader extends StatefulWidget {
  final TimbreLayerState layer;
  final bool anySoloActive;
  final ValueChanged<int> onVolumeChanged;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleSolo;

  const VerticalLayerFader({
    super.key,
    required this.layer,
    required this.anySoloActive,
    required this.onVolumeChanged,
    required this.onToggleMute,
    required this.onToggleSolo,
  });

  @override
  State<VerticalLayerFader> createState() => _VerticalLayerFaderState();
}

class _VerticalLayerFaderState extends State<VerticalLayerFader> {
  final ControlMagnifierController _magnifier = ControlMagnifierController();

  @override
  void dispose() {
    _magnifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final layer = widget.layer;
    final isAudible = widget.anySoloActive ? (layer.solo && !layer.muted) : !layer.muted;
    final accent = isAudible ? const Color(0xFF00E5FF) : const Color(0xFF546E7A);
    final fraction = (layer.volume / 127.0).clamp(0.0, 1.0);

    return Container(
      width: 78,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF141923),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: layer.solo
              ? const Color(0xFFFFC107)
              : isAudible
                  ? const Color(0xFF263248)
                  : const Color(0xFF1C2230),
          width: layer.solo ? 1.8 : 1.0,
        ),
      ),
      child: Column(
        children: [
          // Header nomor timbre & MIDI Channel
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'T${layer.timbreNumber.toString().padLeft(2, '0')}',
                style: TextStyle(
                  color: accent,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2636),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'C${layer.midiChannel}',
                  style: const TextStyle(color: Colors.white60, fontSize: 9),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          // Label layer
          Text(
            layer.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          // Nilai angka volume
          Text(
            '${layer.volume}',
            style: TextStyle(
              color: isAudible ? Colors.white : Colors.white38,
              fontSize: 13,
              fontWeight: FontWeight.bold,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 6),
          // Track fader vertikal sentuh langsung
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final height = constraints.maxHeight;
                int handleTouch(double localY, Offset globalPos, {bool showOverlay = true}) {
                  final normalized = 1.0 - (localY / height).clamp(0.0, 1.0);
                  final vol = (normalized * 127).round();
                  widget.onVolumeChanged(vol);
                  if (showOverlay) {
                    _magnifier.show(
                      context: context,
                      globalPosition: globalPos,
                      label: 'T${layer.timbreNumber.toString().padLeft(2, '0')} Vol',
                      valueText: '$vol',
                      accentColor: accent,
                    );
                  }
                  return vol;
                }

                return DoubleTapResetWrapper(
                  tooltip: 'Double-klik untuk reset volume ke default (100)',
                  onReset: () => widget.onVolumeChanged(100),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragStart: (d) => handleTouch(d.localPosition.dy, d.globalPosition),
                    onVerticalDragUpdate: (d) => handleTouch(d.localPosition.dy, d.globalPosition),
                    onVerticalDragEnd: (_) => _magnifier.hide(),
                    onVerticalDragCancel: _magnifier.hide,
                    onTapDown: (d) => handleTouch(d.localPosition.dy, d.globalPosition),
                    onTapUp: (_) => _magnifier.hide(),
                    onTapCancel: _magnifier.hide,
                    child: Center(
                    child: Container(
                      width: 34,
                      height: height,
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A0D14),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFF28344A)),
                      ),
                      child: Stack(
                        alignment: Alignment.bottomCenter,
                        children: [
                          // Bar isi volume menyala
                          FractionallySizedBox(
                            heightFactor: fraction,
                            widthFactor: 1.0,
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(9),
                                gradient: LinearGradient(
                                  begin: Alignment.bottomCenter,
                                  end: Alignment.topCenter,
                                  colors: isAudible
                                      ? [
                                          const Color(0xFF0277BD),
                                          const Color(0xFF00E5FF),
                                        ]
                                      : [
                                          const Color(0xFF263238),
                                          const Color(0xFF455A64),
                                        ],
                                ),
                              ),
                            ),
                          ),
                          // Handle / Thumb fader
                          Positioned(
                            bottom: (fraction * (height - 22)).clamp(0.0, height - 22),
                            left: 2,
                            right: 2,
                            child: Container(
                              height: 22,
                              decoration: BoxDecoration(
                                color: const Color(0xFFECEFF1),
                                borderRadius: BorderRadius.circular(6),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Colors.black54,
                                    blurRadius: 4,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: Container(
                                  width: 18,
                                  height: 2.5,
                                  color: const Color(0xFF263238),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          // Tombol Mute & Solo ukuran ramah jari
          Row(
            children: [
              Expanded(
                child: _StageMiniButton(
                  label: 'M',
                  active: layer.muted,
                  activeColor: const Color(0xFFFF3D57),
                  onTap: widget.onToggleMute,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: _StageMiniButton(
                  label: 'S',
                  active: layer.solo,
                  activeColor: const Color(0xFFFFC107),
                  onTap: widget.onToggleSolo,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StageMiniButton extends StatelessWidget {
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  const _StageMiniButton({
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? activeColor : const Color(0xFF1F2636),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.black : Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}

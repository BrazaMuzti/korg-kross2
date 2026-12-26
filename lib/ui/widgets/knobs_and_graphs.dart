import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/kross2/kross2_protocol.dart';
import '../../core/kross2/kross2_sysex_parser.dart';
import '../../state/kross2_editor_state.dart';
import 'control_magnifier.dart';

/// Rotary Knob studio interaktif dengan gestur 2-arah (atas-bawah & kiri-kanan),
/// Fine Adjustment (Shift / FINE), dan live MIDI throttling ringan (~12ms) agar tidak banjir port USB.
class RotaryKnob extends StatefulWidget {
  final String label;
  final double value;
  final double min;
  final double max;
  final double? defaultValue;
  final double size;
  final Color accentColor;
  final String Function(double)? valueFormatter;
  final ValueChanged<double> onChanged;
  /// Penanda titik (misal unity 64 / 0x40) yang digambar sebagai garis kecil di lingkar knob.
  final double? markerValue;

  const RotaryKnob({
    super.key,
    required this.label,
    required this.value,
    this.min = 0,
    this.max = 127,
    this.defaultValue,
    this.size = 54,
    this.accentColor = const Color(0xFF00E5FF),
    this.valueFormatter,
    required this.onChanged,
    this.markerValue,
  });

  @override
  State<RotaryKnob> createState() => _RotaryKnobState();
}

class _RotaryKnobState extends State<RotaryKnob> {
  final ControlMagnifierController _magnifier = ControlMagnifierController();
  DateTime _lastEmit = DateTime.fromMillisecondsSinceEpoch(0);
  bool _isDragging = false;
  double _accumulatedValue = 0.0;
  int? _lastEmittedRounded;
  /// Axis lock per-gesture: null = belum terkunci, true = horizontal (dx), false = vertikal (-dy).
  bool? _lockedHorizontal;
  double _axisAccumDx = 0.0;
  double _axisAccumDy = 0.0;

  @override
  void dispose() {
    _magnifier.dispose();
    super.dispose();
  }

  String _formatVal(double v) =>
      widget.valueFormatter != null ? widget.valueFormatter!(v) : v.round().toString();

  void _emitValue(double nextVal, {bool force = false}) {
    final now = DateTime.now();
    final isContinuous = (widget.max - widget.min) <= 10.0;
    final rounded = nextVal.round();

    if (force) {
      _lastEmit = now;
      _lastEmittedRounded = rounded;
      widget.onChanged(nextVal);
      return;
    }

    // Hindari spam MIDI jika nilai step belum berubah (kecuali range kontinu kecil)
    if (!isContinuous && _lastEmittedRounded == rounded) return;
    if (now.difference(_lastEmit).inMilliseconds >= 12) {
      _lastEmit = now;
      _lastEmittedRounded = rounded;
      widget.onChanged(nextVal);
    }
  }

  @override
  Widget build(BuildContext context) {
    bool isFine = false;
    try {
      isFine = context.read<Kross2EditorState>().isFineActive;
    } catch (_) {
      isFine = false;
    }
    // Drag Lock: selama sedang digeser, pakai akumulator lokal agar tidak tertarik balik oleh RX MIDI
    final displayVal = _isDragging ? _accumulatedValue : widget.value;
    final normalized =
        ((displayVal - widget.min) / (widget.max - widget.min).clamp(0.0001, double.infinity))
            .clamp(0.0, 1.0);
    final text = _formatVal(displayVal);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (details) {
        _isDragging = true;
        _lockedHorizontal = null;
        _axisAccumDx = 0.0;
        _axisAccumDy = 0.0;
        _accumulatedValue = widget.value.clamp(widget.min, widget.max);
        _lastEmittedRounded = _accumulatedValue.round();
        _magnifier.show(
          context: context,
          globalPosition: details.globalPosition,
          label: widget.label,
          valueText: _formatVal(_accumulatedValue),
          accentColor: widget.accentColor,
        );
      },
      onPanUpdate: (details) {
        final dx = details.delta.dx;
        final dy = details.delta.dy;

        // Dominant axis lock: tentukan sumbu dominan sekali setelah gerak >= 4px agar halus tanpa jitter
        if (_lockedHorizontal == null) {
          _axisAccumDx += dx.abs();
          _axisAccumDy += dy.abs();
          if (_axisAccumDx >= 4.0 || _axisAccumDy >= 4.0) {
            _lockedHorizontal = _axisAccumDx > _axisAccumDy;
          }
        }
        final rawDelta = _lockedHorizontal != null
            ? (_lockedHorizontal! ? dx : -dy)
            : (dx.abs() > dy.abs() ? dx : -dy);

        // Deadzone mikro untuk meredam jitter sentuhan/mouse
        if (rawDelta.abs() < 0.35) {
          _magnifier.update(
            globalPosition: details.globalPosition,
            valueText: _formatVal(_accumulatedValue),
          );
          return;
        }

        final fineFactor = isFine ? 0.12 : 1.0;
        final stepDelta = rawDelta * (widget.max - widget.min) * fineFactor / 150.0;
        _accumulatedValue = (_accumulatedValue + stepDelta).clamp(widget.min, widget.max);
        _emitValue(_accumulatedValue);
        _magnifier.update(
          globalPosition: details.globalPosition,
          valueText: _formatVal(_accumulatedValue),
        );
        setState(() {});
      },
      onPanEnd: (_) {
        _magnifier.hide();
        _lockedHorizontal = null;
        if (_isDragging) {
          _emitValue(_accumulatedValue, force: true);
          setState(() => _isDragging = false);
        }
      },
      onPanCancel: () {
        _magnifier.hide();
        _lockedHorizontal = null;
        if (_isDragging) {
          setState(() => _isDragging = false);
        }
      },
      onDoubleTap: () {
        final reset = widget.defaultValue ?? ((widget.min + widget.max) / 2.0);
        _accumulatedValue = reset.clamp(widget.min, widget.max);
        _emitValue(_accumulatedValue, force: true);
      },
      child: SizedBox(
        width: widget.size + 16,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: widget.size,
              height: widget.size,
              child: CustomPaint(
                painter: _RotaryKnobPainter(
                  normalized: normalized,
                  accentColor: widget.accentColor,
                  markerNormalized: widget.markerValue == null || widget.max == widget.min
                      ? null
                      : ((widget.markerValue! - widget.min) / (widget.max - widget.min)).clamp(0.0, 1.0),
                ),
                child: Center(
                  child: Text(
                    text,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RotaryKnobPainter extends CustomPainter {
  final double normalized;
  final Color accentColor;
  final double? markerNormalized;
  _RotaryKnobPainter({required this.normalized, required this.accentColor, this.markerNormalized});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 4;
    const startAngle = 0.75 * math.pi;
    const sweepFull = 1.5 * math.pi;

    canvas.drawCircle(center, radius - 3, Paint()..color = const Color(0xFF0C1018));
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepFull,
      false,
      Paint()
        ..color = const Color(0xFF263248)
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepFull * normalized,
      false,
      Paint()
        ..color = accentColor
        ..strokeWidth = 4.0
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke,
    );
    final angle = startAngle + sweepFull * normalized;
    final dot = Offset(
      center.dx + math.cos(angle) * (radius - 7),
      center.dy + math.sin(angle) * (radius - 7),
    );
    canvas.drawCircle(dot, 2.4, Paint()..color = Colors.white);
    if (markerNormalized != null) {
      final mAngle = startAngle + sweepFull * markerNormalized!;
      final p1 = Offset(center.dx + math.cos(mAngle) * (radius + 1), center.dy + math.sin(mAngle) * (radius + 1));
      final p2 = Offset(center.dx + math.cos(mAngle) * (radius + 5), center.dy + math.sin(mAngle) * (radius + 5));
      canvas.drawLine(p1, p2, Paint()
        ..color = const Color(0xFFFFD54F)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round);
    }
  }

  @override
  bool shouldRepaint(covariant _RotaryKnobPainter old) =>
      old.normalized != normalized || old.accentColor != accentColor || old.markerNormalized != markerNormalized;
}

/// Grafik Kurva Filter (LPF / HPF / BPF / BEF + Resonance peak).
class FilterCurveGraph extends StatelessWidget {
  final String filterType;
  final int frequency;
  final int resonance;
  final double height;
  final Color color;

  const FilterCurveGraph({
    super.key,
    required this.filterType,
    required this.frequency,
    required this.resonance,
    this.height = 76,
    this.color = const Color(0xFF00E5FF),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF0A0D14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF232F46)),
      ),
      child: CustomPaint(
        painter: _FilterCurvePainter(
          filterType: filterType,
          freqNorm: (frequency / 99.0).clamp(0.05, 0.95),
          resNorm: (resonance / 99.0).clamp(0.0, 1.0),
          color: color,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _FilterCurvePainter extends CustomPainter {
  final String filterType;
  final double freqNorm;
  final double resNorm;
  final Color color;

  _FilterCurvePainter({
    required this.filterType,
    required this.freqNorm,
    required this.resNorm,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final baseLine = h * 0.56;
    final peakBoost = resNorm * (h * 0.42);
    final path = Path();

    for (int i = 0; i <= 48; i++) {
      final t = i / 48.0;
      double yNorm;
      final dist = t - freqNorm;
      final resBell = math.exp(-(dist * dist) / 0.0045) * peakBoost;

      if (filterType.contains('HPF')) {
        final pass = 1.0 / (1.0 + math.exp(-16.0 * (t - freqNorm)));
        yNorm = h - 6 - pass * (h - baseLine) - resBell;
      } else if (filterType.contains('BPF')) {
        final band = math.exp(-(dist * dist) / 0.018);
        yNorm = h - 6 - band * (h - baseLine * 0.85) - resBell * 0.7;
      } else if (filterType.contains('BEF')) {
        final notch = 1.0 - math.exp(-(dist * dist) / 0.012);
        yNorm = h - 6 - notch * (h - baseLine);
      } else {
        final pass = 1.0 / (1.0 + math.exp(16.0 * (t - freqNorm)));
        yNorm = h - 6 - pass * (h - baseLine) - resBell;
      }
      final y = yNorm.clamp(5.0, h - 4.0);
      if (i == 0) {
        path.moveTo(0, y);
      } else {
        path.lineTo(t * w, y);
      }
    }

    final fill = Path.from(path)..lineTo(w, h)..lineTo(0, h)..close();
    canvas.drawPath(fill, Paint()..color = Color.fromRGBO(color.red, color.green, color.blue, 0.16));
    canvas.drawPath(path, Paint()..color = color..strokeWidth = 2.0..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(covariant _FilterCurvePainter old) =>
      old.filterType != filterType || old.freqNorm != freqNorm || old.resNorm != resNorm;
}

/// Grafik Kurva Envelope Interaktif dengan:
/// - **Hold-to-Edit** (tahan 100–1000ms hingga titik menyala baru bisa digeser)
/// - **Fine Shift Precision** (langkah halus saat Shift/FINE aktif)
/// - **Kurva Segmen Real-Time** (`0 Linear` hingga `10 Exp/Log`) untuk Attack, Decay, Slope, Release!
class AdsrEnvelopeGraph extends StatefulWidget {
  final EnvelopeState eg;
  final double height;
  final Color color;
  final bool bipolar;
  final bool interactive;
  final VoidCallback? onChanged;

  const AdsrEnvelopeGraph({
    super.key,
    required this.eg,
    this.height = 84,
    this.color = const Color(0xFF7C4DFF),
    this.bipolar = false,
    this.interactive = false,
    this.onChanged,
  });

  @override
  State<AdsrEnvelopeGraph> createState() => _AdsrEnvelopeGraphState();
}

class _AdsrEnvelopeGraphState extends State<AdsrEnvelopeGraph> {
  int? _armedNode; // 0:Start, 1:Attack, 2:Break, 3:Sustain, 5:Release
  Timer? _holdTimer;
  Offset? _lastPointer;

  List<Offset> _computePoints(Size size) {
    final w = size.width;
    final h = size.height;
    final eg = widget.eg;
    double mapY(int lvl) {
      if (widget.bipolar) {
        final norm = ((lvl + 99) / 198.0).clamp(0.0, 1.0);
        return h - 8 - norm * (h - 16);
      }
      final norm = (lvl.clamp(0, 99) / 99.0).clamp(0.0, 1.0);
      return h - 8 - norm * (h - 16);
    }

    final x0 = 10.0;
    final x1 = x0 + (0.04 + (eg.attackTime / 99.0) * 0.20) * w;
    final x2 = x1 + (0.04 + (eg.decayTime / 99.0) * 0.18) * w;
    final x3 = x2 + (0.04 + (eg.slopeTime / 99.0) * 0.18) * w;
    final x4 = (x3 + 0.12 * w).clamp(x3 + 8, w * 0.78);
    final x5 = (x4 + (0.04 + (eg.releaseTime / 99.0) * 0.20) * w).clamp(x4 + 8, w - 10);

    return [
      Offset(x0, mapY(eg.startLevel)),
      Offset(x1, mapY(eg.attackLevel)),
      Offset(x2, mapY(eg.breakLevel)),
      Offset(x3, mapY(eg.sustainLevel)),
      Offset(x4, mapY(eg.sustainLevel)),
      Offset(x5, mapY(eg.releaseLevel)),
    ];
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editor = context.read<Kross2EditorState>();

    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        color: const Color(0xFF0A0D14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: _armedNode != null ? const Color(0xFF00E5FF) : const Color(0xFF232F46),
          width: _armedNode != null ? 1.5 : 1.0,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          final pts = _computePoints(size);

          Widget canvasWidget = CustomPaint(
            painter: _EnvelopePainter(
              eg: widget.eg,
              pts: pts,
              color: widget.color,
              bipolar: widget.bipolar,
              armedNode: _armedNode,
            ),
            child: widget.interactive
                ? Align(
                    alignment: Alignment.topRight,
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Text(
                        _armedNode != null
                            ? 'ACTIVE NODE (Geser${editor.isFineActive ? " FINE" : ""})'
                            : 'Tahan ${editor.holdToEditMs}ms pada titik untuk edit',
                        style: TextStyle(
                          fontSize: 9,
                          color: _armedNode != null ? const Color(0xFF00E5FF) : Colors.white38,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  )
                : const SizedBox.expand(),
          );

          if (!widget.interactive) return canvasWidget;

          return Listener(
            onPointerDown: (ev) {
              _holdTimer?.cancel();
              _lastPointer = ev.localPosition;
              int? nearest;
              double bestDist = 26.0;
              for (final idx in [0, 1, 2, 3, 5]) {
                final d = (pts[idx] - ev.localPosition).distance;
                if (d < bestDist) {
                  bestDist = d;
                  nearest = idx;
                }
              }
              if (nearest != null) {
                final targetIdx = nearest;
                _holdTimer = Timer(Duration(milliseconds: editor.holdToEditMs), () {
                  if (mounted) setState(() => _armedNode = targetIdx);
                });
              }
            },
            onPointerMove: (ev) {
              if (_armedNode == null) {
                if (_lastPointer != null && (ev.localPosition - _lastPointer!).distance > 12) {
                  _holdTimer?.cancel();
                }
                return;
              }
              final fine = editor.isFineActive ? 0.2 : 1.0;
              final dx = ev.delta.dx * fine;
              final dy = -ev.delta.dy * fine;
              final eg = widget.eg;
              final minLvl = widget.bipolar ? -99 : 0;

              switch (_armedNode) {
                case 0:
                  eg.startLevel = (eg.startLevel + dy).round().clamp(minLvl, 99);
                  break;
                case 1:
                  eg.attackTime = (eg.attackTime + dx).round().clamp(0, 99);
                  eg.attackLevel = (eg.attackLevel + dy).round().clamp(minLvl, 99);
                  break;
                case 2:
                  eg.decayTime = (eg.decayTime + dx).round().clamp(0, 99);
                  eg.breakLevel = (eg.breakLevel + dy).round().clamp(minLvl, 99);
                  break;
                case 3:
                  eg.slopeTime = (eg.slopeTime + dx).round().clamp(0, 99);
                  eg.sustainLevel = (eg.sustainLevel + dy).round().clamp(0, 99);
                  break;
                case 5:
                  eg.releaseTime = (eg.releaseTime + dx).round().clamp(0, 99);
                  eg.releaseLevel = (eg.releaseLevel + dy).round().clamp(minLvl, 99);
                  break;
              }
              setState(() {});
              widget.onChanged?.call();
            },
            onPointerUp: (_) {
              _holdTimer?.cancel();
              if (_armedNode != null) setState(() => _armedNode = null);
            },
            onPointerCancel: (_) {
              _holdTimer?.cancel();
              if (_armedNode != null) setState(() => _armedNode = null);
            },
            child: canvasWidget,
          );
        },
      ),
    );
  }
}

class _EnvelopePainter extends CustomPainter {
  final EnvelopeState eg;
  final List<Offset> pts;
  final Color color;
  final bool bipolar;
  final int? armedNode;

  _EnvelopePainter({
    required this.eg,
    required this.pts,
    required this.color,
    required this.bipolar,
    this.armedNode,
  });

  void _addCurvedSegment(Path path, Offset a, Offset b, int curve0to10) {
    if (curve0to10 == 0) {
      path.lineTo(b.dx, b.dy);
      return;
    }
    // Curve 1..10 melengkungkan segmen secara eksponensial/logaritmik
    final bend = (curve0to10 / 10.0) * 0.48;
    final ctrlX = a.dx + (b.dx - a.dx) * (0.5 - bend * 0.6);
    final ctrlY = b.dy + (a.dy - b.dy) * (0.5 - bend);
    path.quadraticBezierTo(ctrlX, ctrlY, b.dx, b.dy);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (bipolar) {
      canvas.drawLine(
        Offset(0, size.height / 2),
        Offset(size.width, size.height / 2),
        Paint()..color = const Color(0xFF263248)..strokeWidth = 1,
      );
    }

    final path = Path()..moveTo(pts[0].dx, pts[0].dy);
    _addCurvedSegment(path, pts[0], pts[1], eg.attackCurve);
    _addCurvedSegment(path, pts[1], pts[2], eg.decayCurve);
    _addCurvedSegment(path, pts[2], pts[3], eg.slopeCurve);
    path.lineTo(pts[4].dx, pts[4].dy);
    _addCurvedSegment(path, pts[4], pts[5], eg.releaseCurve);

    final baseY = bipolar ? size.height / 2 : size.height - 4;
    final fill = Path.from(path)
      ..lineTo(pts.last.dx, baseY)
      ..lineTo(pts.first.dx, baseY)
      ..close();

    canvas.drawPath(fill, Paint()..color = Color.fromRGBO(color.red, color.green, color.blue, 0.18));
    canvas.drawPath(path, Paint()..color = color..strokeWidth = 2.2..style = PaintingStyle.stroke);

    for (int i = 0; i < pts.length; i++) {
      final isArmed = armedNode == i;
      if (isArmed) {
        canvas.drawCircle(pts[i], 9, Paint()..color = const Color.fromRGBO(0, 229, 255, 0.35));
      }
      canvas.drawCircle(
        pts[i],
        isArmed ? 4.5 : 2.5,
        Paint()..color = isArmed ? const Color(0xFF00E5FF) : Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _EnvelopePainter old) => true;
}

/// Grafik Gelombang LFO (18 Waveform KROSS 2 + respons real-time Shape -99..+99 & Start Phase).
class LfoWaveformGraph extends StatelessWidget {
  final String waveform;
  final int frequency;
  final int shape; // -99..+99
  final int startPhase; // -180..+180
  final double height;
  final Color color;

  const LfoWaveformGraph({
    super.key,
    required this.waveform,
    required this.frequency,
    this.shape = 0,
    this.startPhase = 0,
    this.height = 54,
    this.color = const Color(0xFFFFC107),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF0A0D14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF232F46)),
      ),
      child: CustomPaint(
        painter: _LfoWavePainter(
          waveform: waveform,
          cycles: 1.5 + (frequency / 99.0) * 3.0,
          shapeNorm: (shape / 99.0).clamp(-1.0, 1.0),
          phaseOffset: (startPhase / 360.0),
          color: color,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _LfoWavePainter extends CustomPainter {
  final String waveform;
  final double cycles;
  final double shapeNorm;
  final double phaseOffset;
  final Color color;

  _LfoWavePainter({
    required this.waveform,
    required this.cycles,
    required this.shapeNorm,
    required this.phaseOffset,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final mid = h / 2;
    final amp = h * 0.37;
    final path = Path();
    // Shape warping exponent: shape = 0 -> linear (1.0), +99 -> convex, -99 -> concave
    final power = math.pow(2.5, -shapeNorm).toDouble();

    for (int i = 0; i <= 96; i++) {
      final t = i / 96.0;
      final phase = ((t * cycles) + phaseOffset) % 1.0;
      final p = phase < 0 ? phase + 1.0 : phase;
      double v;
      if (waveform.contains('Square')) {
        final duty = (0.5 + shapeNorm * 0.38).clamp(0.1, 0.9);
        v = p < duty ? 1.0 : -1.0;
      } else if (waveform.contains('Step Triangle')) {
        final steps = waveform.contains('6') ? 6 : 4;
        final tri = p < 0.5 ? (p * 2.0) : (2.0 - p * 2.0);
        v = ((tri * steps).floor() / steps) * 2.0 - 1.0;
      } else if (waveform.contains('Step Saw')) {
        final steps = waveform.contains('6') ? 6 : 4;
        v = 1.0 - 2.0 * ((p * steps).floor() / steps);
      } else if (waveform.contains('Exp. Saw')) {
        final base = waveform.contains('Up') ? p : (1.0 - p);
        v = math.pow(base, 2.2 * power).toDouble() * 2.0 - 1.0;
      } else if (waveform.contains('Saw')) {
        v = 1.0 - 2.0 * math.pow(p, power).toDouble();
      } else if (waveform.contains('Sine')) {
        final s = math.sin(p * 2.0 * math.pi);
        v = (s >= 0 ? 1.0 : -1.0) * math.pow(s.abs(), power).toDouble();
      } else if (waveform.contains('Guitar')) {
        v = math.pow(math.sin(p * math.pi), 1.6 * power).toDouble();
      } else if (waveform.contains('Random')) {
        final seed = waveform.contains('1') ? 12.9 : (waveform.contains('2') ? 37.2 : 71.5);
        if (waveform.contains('Continuous')) {
          v = (math.sin(t * cycles * 5.0 + seed) * 0.6 + math.cos(t * cycles * 11.3) * 0.4);
        } else {
          final stepIdx = (t * cycles * 4).floor();
          v = math.sin(stepIdx * seed) * 0.9;
        }
      } else if (waveform.contains('Exp. Triangle')) {
        final tri = p < 0.5 ? (p * 2.0) : (2.0 - p * 2.0);
        v = math.pow(tri, 2.0 * power).toDouble() * 2.0 - 1.0;
      } else {
        // Triangle default + Shape symmetry
        final peak = (0.5 + shapeNorm * 0.4).clamp(0.08, 0.92);
        v = p < peak
            ? (p / peak) * 2.0 - 1.0
            : (1.0 - (p - peak) / (1.0 - peak)) * 2.0 - 1.0;
      }
      final y = mid - v.clamp(-1.0, 1.0) * amp;
      if (i == 0) {
        path.moveTo(0, y);
      } else {
        path.lineTo(t * w, y);
      }
    }
    canvas.drawLine(Offset(0, mid), Offset(w, mid), Paint()..color = const Color(0xFF1F2A3E));
    canvas.drawPath(path, Paint()..color = color..strokeWidth = 1.9..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(covariant _LfoWavePainter old) =>
      old.waveform != waveform ||
      old.cycles != cycles ||
      old.shapeNorm != shapeNorm ||
      old.phaseOffset != phaseOffset;
}

/// Thumbnail grafik mini pola Arpeggio.
class ArpPatternThumbnail extends StatelessWidget {
  final List<int> steps;
  final double width;
  final double height;

  const ArpPatternThumbnail({super.key, required this.steps, this.width = 44, this.height = 18});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF0A0D14),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFF28354E)),
      ),
      child: CustomPaint(painter: _ArpThumbPainter(steps)),
    );
  }
}

class _ArpThumbPainter extends CustomPainter {
  final List<int> steps;
  _ArpThumbPainter(this.steps);

  @override
  void paint(Canvas canvas, Size size) {
    if (steps.isEmpty) return;
    final cellW = size.width / steps.length;
    final paint = Paint()..color = const Color(0xFF00E5FF);
    for (int i = 0; i < steps.length; i++) {
      final norm = (steps[i].clamp(0, 11)) / 11.0;
      final y = size.height - 2 - norm * (size.height - 4);
      canvas.drawRect(Rect.fromLTWH(i * cellW + 0.4, y - 1.5, math.max(1.4, cellW - 0.8), 2.5), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ArpThumbPainter old) => old.steps != steps;
}

/// Grafik Interaktif Velocity Split/Crossfade (MS1–MS4) dengan Hold-to-Edit handle!
class VelocityZoneVisualizer extends StatefulWidget {
  final List<MultisampleZone> zones;
  final VoidCallback? onChanged;

  const VelocityZoneVisualizer({super.key, required this.zones, this.onChanged});

  @override
  State<VelocityZoneVisualizer> createState() => _VelocityZoneVisualizerState();
}

class _VelocityZoneVisualizerState extends State<VelocityZoneVisualizer> {
  static const _zoneColors = [
    Color(0xFF00E5FF),
    Color(0xFF7C4DFF),
    Color(0xFFFFC107),
    Color(0xFF00E676),
  ];

  int? _armedZone;
  bool _draggingTop = true;
  Timer? _holdTimer;

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editor = context.read<Kross2EditorState>();

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0D14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _armedZone != null ? const Color(0xFF00E5FF) : const Color(0xFF25324B),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Vel 1', style: TextStyle(fontSize: 9.5, color: Colors.white54)),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  _armedZone != null
                      ? 'Geser MS${_armedZone! + 1} ${_draggingTop ? "Top" : "Bottom"}'
                      : 'Velocity Split / Crossfade (Tahan ${editor.holdToEditMs}ms)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 9.5,
                    color: _armedZone != null ? const Color(0xFF00E5FF) : Colors.white70,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Text('127', style: TextStyle(fontSize: 9.5, color: Colors.white54)),
            ],
          ),
          const SizedBox(height: 6),
          ...widget.zones.asMap().entries.map((entry) {
            final idx = entry.key;
            final z = entry.value;
            final col = _zoneColors[idx % _zoneColors.length];
            final leftFrac = ((z.zoneBottom - 1) / 126.0).clamp(0.0, 1.0);
            final widthFrac = ((z.zoneTop - z.zoneBottom + 1) / 127.0).clamp(0.04, 1.0);

            return Padding(
              padding: const EdgeInsets.only(bottom: 5),
              child: LayoutBuilder(
                builder: (context, c) {
                  return Listener(
                    onPointerDown: (ev) {
                      _holdTimer?.cancel();
                      final tapVel = ((ev.localPosition.dx / c.maxWidth) * 126 + 1).round();
                      final pickTop = (tapVel - z.zoneTop).abs() <= (tapVel - z.zoneBottom).abs();
                      _holdTimer = Timer(Duration(milliseconds: editor.holdToEditMs), () {
                        if (mounted) {
                          setState(() {
                            _armedZone = idx;
                            _draggingTop = pickTop;
                          });
                        }
                      });
                    },
                    onPointerMove: (ev) {
                      if (_armedZone != idx) return;
                      final vel = ((ev.localPosition.dx / c.maxWidth) * 126 + 1).round().clamp(1, 127);
                      if (_draggingTop) {
                        z.zoneTop = vel.clamp(z.zoneBottom, 127);
                      } else {
                        z.zoneBottom = vel.clamp(1, z.zoneTop);
                        z.bottomVel = z.zoneBottom;
                      }
                      setState(() {});
                      widget.onChanged?.call();
                    },
                    onPointerUp: (_) {
                      _holdTimer?.cancel();
                      if (_armedZone != null) setState(() => _armedZone = null);
                    },
                    child: Stack(
                      children: [
                        Container(
                          height: 20,
                          width: c.maxWidth,
                          decoration: BoxDecoration(
                            color: const Color(0xFF141A26),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        if (z.enabled)
                          Positioned(
                            left: leftFrac * c.maxWidth,
                            width: (widthFrac * c.maxWidth).clamp(28.0, c.maxWidth),
                            top: 0,
                            bottom: 0,
                            child: Container(
                              alignment: Alignment.centerLeft,
                              padding: const EdgeInsets.symmetric(horizontal: 5),
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Color.fromRGBO(col.red, col.green, col.blue, z.crossfade > 0 ? 0.15 : 0.38),
                                    Color.fromRGBO(col.red, col.green, col.blue, 0.42),
                                  ],
                                ),
                                border: Border.all(
                                  color: _armedZone == idx ? Colors.white : col,
                                  width: _armedZone == idx ? 1.6 : 1.0,
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'MS${idx + 1}: ${z.zoneBottom}–${z.zoneTop}${z.crossfade > 0 ? " (XF:${z.crossfade})" : ""}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// Grafik Piano Tuts Penuh (C-1 .. G9) dengan 5 Kurva Zona Musikal
/// (`OSC1`, `OSC2`, `Hold`, `Arp`, `DrTrk`) yang dapat digeser langsung (Hold-to-Edit)!
class PianoKeyZoneVisualizer extends StatefulWidget {
  const PianoKeyZoneVisualizer({super.key});

  @override
  State<PianoKeyZoneVisualizer> createState() => _PianoKeyZoneVisualizerState();
}

class _PianoKeyZoneVisualizerState extends State<PianoKeyZoneVisualizer> {
  int? _armedLane;
  bool _dragHigh = true;
  Timer? _holdTimer;

  @override
  void dispose() {
    _holdTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final lanes = [
      (label: 'OSC1', lo: editor.osc1KeyBottom, hi: editor.osc1KeyTop, color: const Color(0xFF00E5FF)),
      (label: 'OSC2', lo: editor.osc2KeyBottom, hi: editor.osc2KeyTop, color: const Color(0xFF7C4DFF)),
      (label: 'Hold', lo: editor.holdBottom, hi: editor.holdTop, color: const Color(0xFF00E676)),
      (label: 'Arp', lo: editor.arpZoneBottom, hi: editor.arpZoneTop, color: const Color(0xFFFFC107)),
      (label: 'DrTrk', lo: editor.drumKeyBottom, hi: editor.drumKeyTop, color: const Color(0xFFFF5252)),
    ];

    void applyLane(int laneIdx, int note, bool high) {
      switch (laneIdx) {
        case 0:
          editor.updateBasic(osc1Bottom: high ? null : note, osc1Top: high ? note : null);
          break;
        case 1:
          editor.updateBasic(osc2Bottom: high ? null : note, osc2Top: high ? note : null);
          break;
        case 2:
          editor.updateBasic(holdBottom: high ? null : note, holdTop: high ? note : null);
          break;
        case 3:
          editor.updateBasic(arpBottom: high ? null : note, arpTop: high ? note : null);
          break;
        case 4:
          editor.updateDrumTrack(keyBottom: high ? null : note, keyTop: high ? note : null);
          break;
      }
    }

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF090D15),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _armedLane != null ? const Color(0xFF00E5FF) : const Color(0xFF25324B),
        ),
      ),
      child: Column(
        children: [
          // 5 Jalur Kurva Zona Musikal
          ...lanes.asMap().entries.map((entry) {
            final idx = entry.key;
            final lane = entry.value;
            return SizedBox(
              height: 28,
              child: Row(
                children: [
                  SizedBox(
                    width: 44,
                    child: Text(
                      lane.label,
                      style: TextStyle(
                        color: lane.color,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (ctx, c) {
                        return Listener(
                          onPointerDown: (ev) {
                            _holdTimer?.cancel();
                            final tapNote = ((ev.localPosition.dx / c.maxWidth) * 127).round().clamp(0, 127);
                            final pickHi = (tapNote - lane.hi).abs() <= (tapNote - lane.lo).abs();
                            _holdTimer = Timer(Duration(milliseconds: editor.holdToEditMs), () {
                              if (mounted) {
                                setState(() {
                                  _armedLane = idx;
                                  _dragHigh = pickHi;
                                });
                              }
                            });
                          },
                          onPointerMove: (ev) {
                            if (_armedLane != idx) return;
                            final note = ((ev.localPosition.dx / c.maxWidth) * 127).round().clamp(0, 127);
                            applyLane(idx, note, _dragHigh);
                          },
                          onPointerUp: (_) {
                            _holdTimer?.cancel();
                            if (_armedLane != null) setState(() => _armedLane = null);
                          },
                          child: CustomPaint(
                            painter: _MusicalZoneArcPainter(
                              lo: lane.lo,
                              hi: lane.hi,
                              color: lane.color,
                              armed: _armedLane == idx,
                              labelText:
                                  '${Kross2Protocol.noteNumberToName(lane.lo)} — ${Kross2Protocol.noteNumberToName(lane.hi)}',
                            ),
                            child: const SizedBox.expand(),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 4),
          // Tuts Piano Penuh C-1 sampai G9 (128 note)
          Row(
            children: [
              const SizedBox(width: 40),
              Expanded(
                child: SizedBox(
                  height: 30,
                  child: CustomPaint(
                    painter: _FullPianoKeysPainter(),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(left: 44, top: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('C-1', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white70)),
                Text('C2', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white70)),
                Text('C4 (Middle)', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF))),
                Text('C6', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white70)),
                Text('G9', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white70)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MusicalZoneArcPainter extends CustomPainter {
  final int lo;
  final int hi;
  final Color color;
  final bool armed;
  final String labelText;

  _MusicalZoneArcPainter({
    required this.lo,
    required this.hi,
    required this.color,
    required this.armed,
    required this.labelText,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final x1 = (lo / 127.0) * size.width;
    final x2 = (hi / 127.0) * size.width;
    final midX = (x1 + x2) / 2;

    // Garis lengkung / slur musikal estetis
    final path = Path()
      ..moveTo(x1, size.height - 3)
      ..quadraticBezierTo(midX, 1, x2, size.height - 3);

    canvas.drawPath(
      path,
      Paint()
        ..color = armed ? Colors.white : color
        ..strokeWidth = armed ? 2.6 : 1.9
        ..style = PaintingStyle.stroke,
    );

    canvas.drawCircle(Offset(x1, size.height - 3), armed ? 4 : 2.6, Paint()..color = color);
    canvas.drawCircle(Offset(x2, size.height - 3), armed ? 4 : 2.6, Paint()..color = color);

    final tp = TextPainter(
      text: TextSpan(
        text: labelText,
        style: TextStyle(
          color: armed ? Colors.white : color,
          fontSize: 12.0,
          fontWeight: FontWeight.w900,
          shadows: const [Shadow(color: Colors.black, blurRadius: 3)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset((midX - tp.width / 2).clamp(2.0, math.max(2.0, size.width - tp.width - 2)), 2));
  }

  @override
  bool shouldRepaint(covariant _MusicalZoneArcPainter old) =>
      old.lo != lo || old.hi != hi || old.armed != armed;
}

class _FullPianoKeysPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final whitePaint = Paint()..color = const Color(0xFFE0E6EE);
    final borderPaint = Paint()
      ..color = const Color(0xFF1F293A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;
    final blackPaint = Paint()..color = const Color(0xFF0E131D);

    // 75 tuts putih dalam rentang C-1..G9 (0..127)
    const totalWhite = 75;
    final whiteW = size.width / totalWhite;
    int whiteIdx = 0;
    final blackX = <double>[];

    for (int n = 0; n <= 127; n++) {
      final pc = n % 12;
      final isBlack = pc == 1 || pc == 3 || pc == 6 || pc == 8 || pc == 10;
      if (!isBlack) {
        final rect = Rect.fromLTWH(whiteIdx * whiteW, 0, whiteW, size.height);
        canvas.drawRect(rect, whitePaint);
        canvas.drawRect(rect, borderPaint);
        whiteIdx++;
      } else {
        blackX.add(whiteIdx * whiteW - whiteW * 0.32);
      }
    }
    for (final bx in blackX) {
      canvas.drawRect(Rect.fromLTWH(bx, 0, whiteW * 0.64, size.height * 0.62), blackPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Diagram visual Routing IFX 1–5 & MFX 1–2.
class IfxRoutingDiagram extends StatelessWidget {
  final List<Kross2EffectSlot> ifxSlots;
  final List<Kross2EffectSlot> mfxSlots;

  const IfxRoutingDiagram({super.key, required this.ifxSlots, required this.mfxSlots});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _node('OSC 1/2', true, const Color(0xFF263248)),
          const Icon(Icons.arrow_right_alt, color: Colors.white54, size: 18),
          ...ifxSlots.map((fx) => Row(
                children: [
                  _node('${fx.slot}\n#${fx.effectTypeId}', fx.enabled,
                      fx.enabled ? const Color(0xFF00E5FF) : const Color(0xFF37474F)),
                  Icon(fx.chainNext ? Icons.link : Icons.arrow_right_alt,
                      color: fx.chainNext ? const Color(0xFF00E5FF) : Colors.white38, size: 16),
                ],
              )),
          _node('L/R + MFX1/2\n(${mfxSlots.where((m) => m.enabled).length}/2 ON)', true, const Color(0xFFFFC107)),
        ],
      ),
    );
  }

  Widget _node(String label, bool active, Color borderColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: active ? const Color(0xFF101826) : const Color(0xFF0B0E14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor, width: active ? 1.4 : 0.8),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(color: active ? Colors.white : Colors.white38, fontSize: 10, fontWeight: FontWeight.w800),
      ),
    );
  }
}

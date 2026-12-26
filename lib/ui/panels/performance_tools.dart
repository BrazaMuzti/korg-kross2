import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/audio/ambient_drone_engine.dart';
import '../../core/kross2/kross2_effects_catalog.dart';
import '../../features/stage_worship/widgets/ambient_drone_sheet.dart';
import '../../state/kross2_editor_state.dart';
import '../widgets/double_tap_reset_wrapper.dart';
import '../widgets/collapsible_panel.dart';

/// 3. Floating / Collapsible Dock untuk Modul Kontrol Khusus & Sensor:
///    - Auto Sustain & Smart Sustain Engine (dengan Checklist Channel MIDI 1–16)
///    - Dual XY-Pads (neon trail, Hold/Spring-back, X/Y CC/SysEx target)
///    - Android Gyroscope Controller (sensors_plus + Desktop Sim, Calibrate, Deadzone)
class PerformanceToolsDock extends StatelessWidget {
  const PerformanceToolsDock({super.key});

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final drone = context.watch<AmbientDroneEngine>();

    final sustainOpen = !editor.isCollapsed('sustain_panel', defaultCollapsed: true);
    final xyOpen = !editor.isCollapsed('xypad_panel', defaultCollapsed: true);
    final gyroOpen = !editor.isCollapsed('gyro_panel', defaultCollapsed: true);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Expanded Floating Panels
        if (sustainOpen || xyOpen || gyroOpen)
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.44,
            ),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF0E131F),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF00E5FF), width: 1.1),
                boxShadow: const [
                  BoxShadow(color: Colors.black87, blurRadius: 14, offset: Offset(0, -4)),
                ],
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (sustainOpen) _AutoSmartSustainPanel(editor: editor),
                    if (xyOpen) _DualXyPadsPanel(editor: editor),
                    if (gyroOpen) _GyroControllerPanel(editor: editor),
                  ],
                ),
              ),
            ),
          ),

        // Floating Mini Pill Bar (selalu hemat tempat & bisa di-minimize ke 1 baris pill)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          color: const Color(0xFF0A0E16),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FloatingPill(
                  icon: Icons.music_note,
                  label: editor.autoSustainOn
                      ? '${editor.smartSustainOn ? "SMART" : "AUTO"} SUST (${editor.autoSustainRemainingSec}s)'
                      : 'SUSTAIN',
                  active: editor.autoSustainOn || sustainOpen,
                  color: const Color(0xFF00E676),
                  onTap: () => editor.toggleCollapse('sustain_panel', defaultCollapsed: true),
                ),
                const SizedBox(width: 6),
                _FloatingPill(
                  icon: Icons.control_camera,
                  label: 'DUAL XY-PADS',
                  active: xyOpen,
                  color: const Color(0xFF00E5FF),
                  onTap: () => editor.toggleCollapse('xypad_panel', defaultCollapsed: true),
                ),
                const SizedBox(width: 6),
                _FloatingPill(
                  icon: (editor.gyroEnabled && gyroOpen)
                      ? Icons.screen_lock_rotation
                      : Icons.screen_rotation,
                  label: editor.gyroEnabled ? 'GYRO LIVE' : 'GYRO CTRL',
                  active: editor.gyroEnabled || gyroOpen,
                  color: const Color(0xFF7C4DFF),
                  onTap: () => editor.toggleCollapse('gyro_panel', defaultCollapsed: true),
                ),
                const SizedBox(width: 6),
                _FloatingPill(
                  icon: Icons.waves,
                  label: drone.isPlaying ? 'DRONE ${drone.activeKey}' : 'DRONE PAD',
                  active: drone.isPlaying,
                  color: const Color(0xFFFFC107),
                  onTap: () => showModalBottomSheet<void>(
                    context: context,
                    backgroundColor: Colors.transparent,
                    builder: (_) => const AmbientDroneSheet(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FloatingPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  const _FloatingPill({
    required this.icon,
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active
              ? Color.fromRGBO(color.red, color.green, color.blue, 0.22)
              : const Color(0xFF151C2B),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: active ? color : const Color(0xFF28354E)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: active ? color : Colors.white60),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: active ? Colors.white : Colors.white70,
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// 1. AUTO SUSTAIN & SMART SUSTAIN PANEL (Selective Channel 1–16)
// =============================================================================

class _AutoSmartSustainPanel extends StatelessWidget {
  final Kross2EditorState editor;
  const _AutoSmartSustainPanel({required this.editor});

  @override
  Widget build(BuildContext context) {
    return CollapsiblePanel(
      panelId: 'sustain_panel',
      title: 'Auto Sustain & Smart Sustain Engine (CC#64)',
      subtitle: 'Repedal otomatis saat akor baru terdeteksi · Pulses: ${editor.smartPulseCount}',
      icon: Icons.music_note,
      accentColor: const Color(0xFF00E676),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                label: Text(
                  editor.autoSustainOn
                      ? 'Auto Sustain: ON (${editor.autoSustainRemainingSec}s)'
                      : 'Auto Sustain: OFF',
                ),
                selected: editor.autoSustainOn,
                selectedColor: const Color(0xFF00E676),
                labelStyle: TextStyle(
                  color: editor.autoSustainOn ? Colors.black : Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 11.5,
                ),
                onSelected: editor.setAutoSustain,
              ),
              FilterChip(
                label: Text(editor.smartSustainOn ? 'Smart Sustain: ON' : 'Smart Sustain: OFF'),
                selected: editor.smartSustainOn,
                selectedColor: const Color(0xFF00E5FF),
                labelStyle: TextStyle(
                  color: editor.smartSustainOn ? Colors.black : Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 11.5,
                ),
                onSelected: editor.setSmartSustain,
              ),
              OutlinedButton.icon(
                onPressed: editor.triggerSmartSustainRepedal,
                icon: const Icon(Icons.bolt, size: 15),
                label: const Text('Test Repedal', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
          Row(
            children: [
              const Text('Auto-Release:', style: TextStyle(fontSize: 11, color: Colors.white70)),
              Expanded(
                child: DoubleTapResetWrapper(
                  tooltip: 'Double-klik untuk reset Auto-Release (10 dtk)',
                  onReset: () => editor.setAutoSustainTimeoutSec(10),
                  child: Slider(
                    min: 5,
                    max: 30,
                    divisions: 25,
                    value: editor.autoSustainTimeoutSec.toDouble(),
                    activeColor: const Color(0xFFFFC107),
                    label: '${editor.autoSustainTimeoutSec} dtk',
                    onChanged: (v) => editor.setAutoSustainTimeoutSec(v.round()),
                  ),
                ),
              ),
              Text(
                '${editor.autoSustainTimeoutSec}s (Anti-Panic)',
                style: const TextStyle(fontSize: 10.5, color: Color(0xFFFFC107), fontWeight: FontWeight.w700),
              ),
            ],
          ),
          Row(
            children: [
              const Text('Repedal Gap:', style: TextStyle(fontSize: 11, color: Colors.white70)),
              Expanded(
                child: DoubleTapResetWrapper(
                  tooltip: 'Double-klik untuk reset Repedal Gap (28 ms)',
                  onReset: () => editor.setSmartSustainGapMs(28),
                  child: Slider(
                    min: 10,
                    max: 120,
                    value: editor.smartSustainGapMs.toDouble(),
                    activeColor: const Color(0xFF00E676),
                    onChanged: (v) => editor.setSmartSustainGapMs(v.round()),
                  ),
                ),
              ),
              Text('${editor.smartSustainGapMs} ms', style: const TextStyle(fontSize: 11)),
            ],
          ),
          const Text(
            'Channel Selector Sustain (contoh: aktifkan hanya Ch 2 & 3 untuk Strings/Pad, Ch 1 Piano tetap kering):',
            style: TextStyle(fontSize: 10.5, color: Colors.white60),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: List.generate(16, (ch) {
              final checked = editor.sustainChannels[ch];
              return GestureDetector(
                onTap: () => editor.toggleSustainChannel(ch),
                child: Container(
                  width: 40,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: checked ? const Color(0xFF00E676) : const Color(0xFF0B0F17),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: checked ? Colors.white : const Color(0xFF28354E),
                    ),
                  ),
                  child: Text(
                    'C${ch + 1}',
                    style: TextStyle(
                      color: checked ? Colors.black : Colors.white60,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 2. DUAL XY-PADS PANEL (Neon Trail, Hold / Spring-back, X/Y CC/SysEx Assign)
// =============================================================================

class _DualXyPadsPanel extends StatelessWidget {
  final Kross2EditorState editor;
  const _DualXyPadsPanel({required this.editor});

  @override
  Widget build(BuildContext context) {
    return CollapsiblePanel(
      panelId: 'xypad_panel',
      title: 'Dual XY-Pads (Neon Trail · Hold / Spring-Back)',
      icon: Icons.control_camera,
      accentColor: const Color(0xFF00E5FF),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final sideBySide = constraints.maxWidth > 540;
          final pad1 = _SingleXyPadWidget(
            editor: editor,
            pad: editor.xyPad1,
            color: const Color(0xFF00E5FF),
          );
          final pad2 = _SingleXyPadWidget(
            editor: editor,
            pad: editor.xyPad2,
            color: const Color(0xFF7C4DFF),
          );
          if (sideBySide) {
            return Row(
              children: [
                Expanded(child: pad1),
                const SizedBox(width: 10),
                Expanded(child: pad2),
              ],
            );
          }
          return Column(
            children: [
              pad1,
              const SizedBox(height: 10),
              pad2,
            ],
          );
        },
      ),
    );
  }
}

class _SingleXyPadWidget extends StatelessWidget {
  final Kross2EditorState editor;
  final XyPadState pad;
  final Color color;

  const _SingleXyPadWidget({
    required this.editor,
    required this.pad,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0F17),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF26334D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${pad.id} (X:${(pad.x * 127).round()} Y:${(pad.y * 127).round()})',
                style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w900),
              ),
              const Spacer(),
              FilterChip(
                visualDensity: VisualDensity.compact,
                label: const Text('Hold', style: TextStyle(fontSize: 10)),
                selected: pad.holdMode,
                onSelected: (v) => editor.configureXyPad(pad, holdMode: v),
              ),
              const SizedBox(width: 4),
              FilterChip(
                visualDensity: VisualDensity.compact,
                label: const Text('Spring', style: TextStyle(fontSize: 10)),
                selected: pad.springBack,
                onSelected: (v) => editor.configureXyPad(pad, springBack: v),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 130,
            child: LayoutBuilder(
              builder: (context, c) {
                void handlePos(Offset local) {
                  final nx = (local.dx / c.maxWidth).clamp(0.0, 1.0);
                  final ny = 1.0 - (local.dy / c.maxHeight).clamp(0.0, 1.0);
                  editor.updateXyPad(pad, nx, ny);
                }

                return GestureDetector(
                  onPanStart: (d) => handlePos(d.localPosition),
                  onPanUpdate: (d) => handlePos(d.localPosition),
                  onPanEnd: (_) => editor.releaseXyPad(pad),
                  onTapDown: (d) => handlePos(d.localPosition),
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF06090F),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: color, width: 1.0),
                    ),
                    child: CustomPaint(
                      painter: _XyPadPainter(pad: pad, color: color),
                      child: const SizedBox.expand(),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  isDense: true,
                  value: Kross2Catalog.assignableMidiTargets.contains(pad.xTarget)
                      ? pad.xTarget
                      : Kross2Catalog.assignableMidiTargets.first,
                  dropdownColor: const Color(0xFF151D2C),
                  items: Kross2Catalog.assignableMidiTargets
                      .map((e) => DropdownMenuItem(value: e, child: Text('X: $e', style: const TextStyle(fontSize: 10))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) editor.configureXyPad(pad, xTarget: v);
                  },
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: DropdownButton<String>(
                  isExpanded: true,
                  isDense: true,
                  value: Kross2Catalog.assignableMidiTargets.contains(pad.yTarget)
                      ? pad.yTarget
                      : Kross2Catalog.assignableMidiTargets.first,
                  dropdownColor: const Color(0xFF151D2C),
                  items: Kross2Catalog.assignableMidiTargets
                      .map((e) => DropdownMenuItem(value: e, child: Text('Y: $e', style: const TextStyle(fontSize: 10))))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) editor.configureXyPad(pad, yTarget: v);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _XyPadPainter extends CustomPainter {
  final XyPadState pad;
  final Color color;

  _XyPadPainter({required this.pad, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = const Color(0xFF1B2436)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(size.width / 2, 0), Offset(size.width / 2, size.height), gridPaint);
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), gridPaint);

    // Neon trail
    for (int i = 1; i < pad.trail.length; i++) {
      final alpha = (i / pad.trail.length).clamp(0.1, 0.9);
      final p0 = Offset(pad.trail[i - 1].x * size.width, (1 - pad.trail[i - 1].y) * size.height);
      final p1 = Offset(pad.trail[i].x * size.width, (1 - pad.trail[i].y) * size.height);
      canvas.drawLine(
        p0,
        p1,
        Paint()
          ..color = Color.fromRGBO(color.red, color.green, color.blue, alpha)
          ..strokeWidth = 3.0 * alpha
          ..strokeCap = StrokeCap.round,
      );
    }

    final pos = Offset(pad.x * size.width, (1 - pad.y) * size.height);
    canvas.drawCircle(
      pos,
      14,
      Paint()..color = Color.fromRGBO(color.red, color.green, color.blue, 0.25),
    );
    canvas.drawCircle(pos, 6.5, Paint()..color = color);
    canvas.drawCircle(pos, 2.5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _XyPadPainter old) => true;
}

// =============================================================================
// 3. ANDROID GYROSCOPE CONTROLLER (+ Linux Desktop Simulation Sliders)
// =============================================================================

class _GyroControllerPanel extends StatefulWidget {
  final Kross2EditorState editor;
  const _GyroControllerPanel({required this.editor});

  @override
  State<_GyroControllerPanel> createState() => _GyroControllerPanelState();
}

class _GyroControllerPanelState extends State<_GyroControllerPanel> {
  bool _orientationLocked = false;
  Orientation? _lockedOrientation;

  void _syncOrientationLock() {
    final shouldLock = widget.editor.gyroEnabled;
    if (shouldLock && !_orientationLocked) {
      final size = MediaQuery.maybeSizeOf(context);
      final isLandscape = size != null && size.width > size.height;
      final lockedOrientations = isLandscape
          ? const <DeviceOrientation>[
              DeviceOrientation.landscapeLeft,
              DeviceOrientation.landscapeRight,
            ]
          : const <DeviceOrientation>[
              DeviceOrientation.portraitUp,
              DeviceOrientation.portraitDown,
            ];
      _orientationLocked = true;
      _lockedOrientation = isLandscape ? Orientation.landscape : Orientation.portrait;
      SystemChrome.setPreferredOrientations(lockedOrientations);
    } else if (!shouldLock && _orientationLocked) {
      _orientationLocked = false;
      _lockedOrientation = null;
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncOrientationLock();
  }

  @override
  void didUpdateWidget(covariant _GyroControllerPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncOrientationLock();
  }

  @override
  void dispose() {
    if (_orientationLocked) {
      _orientationLocked = false;
      _lockedOrientation = null;
      SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editor = widget.editor;
    final isLocked = editor.gyroEnabled && _orientationLocked;
    final lockAxisLabel = _lockedOrientation == Orientation.landscape
        ? 'Landscape'
        : (_lockedOrientation == Orientation.portrait ? 'Portrait' : '');

    return CollapsiblePanel(
      panelId: 'gyro_panel',
      title: 'Android Gyroscope / Tilt MIDI Controller',
      subtitle: editor.gyroSimulationMode
          ? 'Mode Simulasi Desktop Aktif (Linux/Windows)'
          : 'Sensor Android sensors_plus Aktif',
      icon: isLocked ? Icons.screen_lock_rotation : Icons.screen_rotation,
      accentColor: const Color(0xFF7C4DFF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                key: const ValueKey('gyro_enable_chip'),
                label: Text(editor.gyroEnabled ? 'Gyro: ENABLED' : 'Gyro: DISABLED'),
                selected: editor.gyroEnabled,
                selectedColor: const Color(0xFF7C4DFF),
                onSelected: (enabled) {
                  editor.setGyroEnabled(enabled);
                  _syncOrientationLock();
                },
              ),
              if (isLocked)
                Tooltip(
                  message: 'Rotasi layar dikunci otomatis saat Gyroscope aktif ($lockAxisLabel)',
                  child: Container(
                    key: const ValueKey('gyro_orientation_lock_badge'),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFC107).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFFFFC107).withValues(alpha: 0.8),
                        width: 0.9,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.screen_lock_rotation,
                          size: 13,
                          color: Color(0xFFFFC107),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            lockAxisLabel.isNotEmpty
                                ? 'Orientation Locked ($lockAxisLabel)'
                                : 'Orientation Locked',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFFFD54F),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              FilledButton.tonalIcon(
                onPressed: editor.calibrateGyroCenter,
                icon: const Icon(Icons.my_location, size: 15),
                label: const Text('Calibrate Center', style: TextStyle(fontSize: 11)),
              ),
              FilterChip(
                label: const Text('Desktop Sim', style: TextStyle(fontSize: 11)),
                selected: editor.gyroSimulationMode,
                onSelected: editor.setGyroSimulationMode,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              // Live Tilt Reticle
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: const Color(0xFF080B12),
                  borderRadius: BorderRadius.circular(36),
                  border: Border.all(color: const Color(0xFF7C4DFF)),
                ),
                child: CustomPaint(
                  painter: _GyroReticlePainter(
                    dx: editor.gyroDeltaRoll,
                    dy: editor.gyroDeltaPitch,
                    deadzone: editor.gyroDeadzone,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  children: [
                    Row(
                      children: [
                        const Text('Deadzone:', style: TextStyle(fontSize: 11, color: Colors.white70)),
                        Expanded(
                          child: DoubleTapResetWrapper(
                            tooltip: 'Double-klik untuk reset Deadzone (8%)',
                            onReset: () => editor.setGyroDeadzone(0.08),
                            child: Slider(
                              min: 0.0,
                              max: 0.35,
                              value: editor.gyroDeadzone,
                              activeColor: const Color(0xFF7C4DFF),
                              onChanged: editor.setGyroDeadzone,
                            ),
                          ),
                        ),
                        Text('${(editor.gyroDeadzone * 100).round()}%', style: const TextStyle(fontSize: 11)),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            isDense: true,
                            value: Kross2Catalog.assignableMidiTargets.contains(editor.gyroXTarget)
                                ? editor.gyroXTarget
                                : Kross2Catalog.assignableMidiTargets.first,
                            dropdownColor: const Color(0xFF151D2C),
                            items: Kross2Catalog.assignableMidiTargets
                                .map((e) => DropdownMenuItem(
                                      value: e,
                                      child: Text(
                                        'Roll X: $e',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 10),
                                      ),
                                    ))
                                .toList(),
                            onChanged: (v) => editor.setGyroTargets(xTarget: v),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: DropdownButton<String>(
                            isExpanded: true,
                            isDense: true,
                            value: Kross2Catalog.assignableMidiTargets.contains(editor.gyroYTarget)
                                ? editor.gyroYTarget
                                : Kross2Catalog.assignableMidiTargets.first,
                            dropdownColor: const Color(0xFF151D2C),
                            items: Kross2Catalog.assignableMidiTargets
                                .map((e) => DropdownMenuItem(
                                      value: e,
                                      child: Text(
                                        'Pitch Y: $e',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 10),
                                      ),
                                    ))
                                .toList(),
                            onChanged: (v) => editor.setGyroTargets(yTarget: v),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (editor.gyroSimulationMode) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const SizedBox(width: 64, child: Text('Sim Roll X', style: TextStyle(fontSize: 10.5))),
                Expanded(
                  child: DoubleTapResetWrapper(
                    tooltip: 'Double-klik untuk reset Sim Roll X (0.0)',
                    onReset: () => editor.simulateGyro(roll: 0.0),
                    child: Slider(
                      min: -1.0,
                      max: 1.0,
                      value: editor.gyroRoll,
                      onChanged: (v) => editor.simulateGyro(roll: v),
                    ),
                  ),
                ),
              ],
            ),
            Row(
              children: [
                const SizedBox(width: 64, child: Text('Sim Pitch Y', style: TextStyle(fontSize: 10.5))),
                Expanded(
                  child: DoubleTapResetWrapper(
                    tooltip: 'Double-klik untuk reset Sim Pitch Y (0.0)',
                    onReset: () => editor.simulateGyro(pitch: 0.0),
                    child: Slider(
                      min: -1.0,
                      max: 1.0,
                      value: editor.gyroPitch,
                      onChanged: (v) => editor.simulateGyro(pitch: v),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _GyroReticlePainter extends CustomPainter {
  final double dx;
  final double dy;
  final double deadzone;

  _GyroReticlePainter({
    required this.dx,
    required this.dy,
    required this.deadzone,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 4;
    canvas.drawCircle(
      c,
      r * deadzone,
      Paint()
        ..color = const Color(0xFF33415C)
        ..style = PaintingStyle.stroke,
    );
    final dot = Offset(c.dx + dx * r * 0.85, c.dy - dy * r * 0.85);
    canvas.drawLine(c, dot, Paint()..color = const Color(0xFF7C4DFF)..strokeWidth = 2);
    canvas.drawCircle(dot, 5, Paint()..color = const Color(0xFF00E5FF));
  }

  @override
  bool shouldRepaint(covariant _GyroReticlePainter old) => true;
}

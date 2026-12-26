import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/kross2_stage_controller.dart';
import '../../ui/widgets/double_tap_reset_wrapper.dart';

/// Mode 2: Deep Factory Editor (Filter, kurva ADSR interaktif, Arp/StepSeq, dan IFX 1-5 / MFX 1-2).
class DeepEditorScreen extends StatelessWidget {
  const DeepEditorScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final stage = context.watch<Kross2StageController>();

    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          const TabBar(
            indicatorColor: Color(0xFF00E5FF),
            labelColor: Color(0xFF00E5FF),
            unselectedLabelColor: Colors.white60,
            tabs: [
              Tab(icon: Icon(Icons.graphic_eq), text: 'Filter & ADSR'),
              Tab(icon: Icon(Icons.auto_fix_high), text: 'IFX / MFX'),
              Tab(icon: Icon(Icons.grid_view), text: 'Arp & StepSeq'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _FilterAdsrTab(stage: stage),
                _EffectsRoutingTab(stage: stage),
                _ArpStepSeqTab(stage: stage),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterAdsrTab extends StatelessWidget {
  final Kross2StageController stage;
  const _FilterAdsrTab({required this.stage});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Kurva ADSR Visual Interaktif
        Container(
          height: 150,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFF141923),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFF263248)),
          ),
          child: CustomPaint(
            painter: _AdsrCurvePainter(
              attack: stage.attack / 127.0,
              decay: stage.decay / 127.0,
              sustain: stage.sustain / 127.0,
              release: stage.release / 127.0,
            ),
            child: const Align(
              alignment: Alignment.topRight,
              child: Text(
                'AMP / FILTER EG (ADSR)',
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        _ParamSlider(
          label: 'Filter Cutoff (CC#74)',
          value: stage.cutoff,
          color: const Color(0xFF00E5FF),
          onChanged: (v) => stage.updateSynthParam(cutoff: v),
        ),
        _ParamSlider(
          label: 'Filter Resonance (CC#71)',
          value: stage.resonance,
          color: const Color(0xFF00E5FF),
          onChanged: (v) => stage.updateSynthParam(resonance: v),
        ),
        const Divider(height: 24),
        _ParamSlider(
          label: 'Attack (CC#73)',
          value: stage.attack,
          color: const Color(0xFF7C4DFF),
          onChanged: (v) => stage.updateSynthParam(attack: v),
        ),
        _ParamSlider(
          label: 'Decay (CC#75)',
          value: stage.decay,
          color: const Color(0xFF7C4DFF),
          onChanged: (v) => stage.updateSynthParam(decay: v),
        ),
        _ParamSlider(
          label: 'Sustain (SysEx 0x41)',
          value: stage.sustain,
          color: const Color(0xFF7C4DFF),
          onChanged: (v) => stage.updateSynthParam(sustain: v),
        ),
        _ParamSlider(
          label: 'Release (CC#72)',
          value: stage.release,
          color: const Color(0xFF7C4DFF),
          onChanged: (v) => stage.updateSynthParam(release: v),
        ),
      ],
    );
  }
}

class _EffectsRoutingTab extends StatelessWidget {
  final Kross2StageController stage;
  const _EffectsRoutingTab({required this.stage});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        const Text(
          'Insert Effects (IFX 1 – IFX 5)',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...stage.ifxSlots.asMap().entries.map((entry) {
          final i = entry.key;
          final fx = entry.value;
          return Card(
            color: const Color(0xFF141923),
            child: SwitchListTile(
              title: Text('${fx.slot}  ·  Effect Type #${fx.effectTypeId}'),
              subtitle: Text(
                'Chain: ${fx.chainNext ? "-> Next IFX" : "Direct"} · Pan ${fx.pan} · MFX1:${fx.send1} MFX2:${fx.send2}',
                style: const TextStyle(fontSize: 12, color: Colors.white60),
              ),
              value: fx.enabled,
              activeColor: const Color(0xFF00E5FF),
              onChanged: (_) => stage.toggleIfx(i),
            ),
          );
        }),
        const SizedBox(height: 14),
        const Text(
          'Master Effects (MFX 1 – MFX 2)',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        ...stage.mfxSlots.asMap().entries.map((entry) {
          final i = entry.key;
          final fx = entry.value;
          return Card(
            color: const Color(0xFF141923),
            child: SwitchListTile(
              title: Text('${fx.slot}  ·  Effect Type #${fx.effectTypeId}'),
              value: fx.enabled,
              activeColor: const Color(0xFFFFC107),
              onChanged: (_) => stage.toggleMfx(i),
            ),
          );
        }),
        const SizedBox(height: 12),
        _ParamSlider(
          label: 'MFX1 Send (CC#93 Chorus/Delay)',
          value: stage.mfx1Send,
          color: const Color(0xFFFFC107),
          onChanged: (v) => stage.updateSynthParam(mfx1Send: v),
        ),
        _ParamSlider(
          label: 'MFX2 Send (CC#91 Reverb)',
          value: stage.mfx2Send,
          color: const Color(0xFFFFC107),
          onChanged: (v) => stage.updateSynthParam(mfx2Send: v),
        ),
      ],
    );
  }
}

class _ArpStepSeqTab extends StatelessWidget {
  final Kross2StageController stage;
  const _ArpStepSeqTab({required this.stage});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Card(
          color: const Color(0xFF141923),
          child: SwitchListTile(
            title: const Text('Arpeggiator / SW1 (CC#80)'),
            subtitle: const Text('Aktifkan pola arpeggio pada patch aktif'),
            value: stage.arpOn,
            activeColor: const Color(0xFF00E5FF),
            onChanged: (_) => stage.toggleArp(),
          ),
        ),
        Card(
          color: const Color(0xFF141923),
          child: SwitchListTile(
            title: const Text('Step Sequencer / SW2 (CC#81)'),
            subtitle: const Text('Kontrol pemicu Step Sequencer / Switch 2'),
            value: stage.stepSeqOn,
            activeColor: const Color(0xFF7C4DFF),
            onChanged: (_) => stage.toggleStepSeq(),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          color: const Color(0xFF141923),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Virtual SST Transition Speed',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                DoubleTapResetWrapper(
                  tooltip: 'Double-klik untuk reset SST Transition Speed (450 ms)',
                  onReset: () => stage.setSstFadeMs(450),
                  child: Slider(
                    min: 120,
                    max: 1500,
                    divisions: 23,
                    value: stage.sstFadeMs.toDouble(),
                    label: '${stage.sstFadeMs} ms',
                    onChanged: (v) => stage.setSstFadeMs(v.round()),
                  ),
                ),
                Text(
                  'Durasi crossfade Expression CC#11: ${stage.sstFadeMs} ms',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ParamSlider extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final ValueChanged<int> onChanged;

  const _ParamSlider({
    required this.label,
    required this.value,
    required this.color,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 170,
          child: Text(label, style: const TextStyle(fontSize: 13)),
        ),
        Expanded(
          child: DoubleTapResetWrapper(
            tooltip: 'Double-klik untuk reset $label (64)',
            onReset: () => onChanged(64),
            child: Slider(
              min: 0,
              max: 127,
              value: value.toDouble(),
              activeColor: color,
              onChanged: (v) => onChanged(v.round()),
            ),
          ),
        ),
        SizedBox(
          width: 34,
          child: Text(
            '$value',
            textAlign: TextAlign.right,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}

class _AdsrCurvePainter extends CustomPainter {
  final double attack;
  final double decay;
  final double sustain;
  final double release;

  _AdsrCurvePainter({
    required this.attack,
    required this.decay,
    required this.sustain,
    required this.release,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final ax = (0.04 + attack * 0.24) * w;
    final dx = ax + (0.06 + decay * 0.24) * w;
    final sy = h - (sustain * (h - 20)) - 10;
    final sx = (dx + 0.18 * w).clamp(dx + 16, w * 0.74);
    final rx = (sx + (0.05 + release * 0.24) * w).clamp(sx + 10, w);

    final path = Path()
      ..moveTo(0, h - 8)
      ..lineTo(ax, 12)
      ..lineTo(dx, sy)
      ..lineTo(sx, sy)
      ..lineTo(rx, h - 8);

    final fillPath = Path.from(path)
      ..lineTo(0, h - 8)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..color = const Color.fromRGBO(0, 229, 255, 0.18)
        ..style = PaintingStyle.fill,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF00E5FF)
        ..strokeWidth = 2.8
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _AdsrCurvePainter oldDelegate) =>
      oldDelegate.attack != attack ||
      oldDelegate.decay != decay ||
      oldDelegate.sustain != sustain ||
      oldDelegate.release != release;
}

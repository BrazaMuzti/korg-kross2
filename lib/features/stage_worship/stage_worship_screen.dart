import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/audio/ambient_drone_engine.dart';
import '../../core/midi/kross2_midi_service.dart';
import '../../state/kross2_stage_controller.dart';
import 'widgets/ambient_drone_sheet.dart';
import 'widgets/qr_setlist_dialog.dart';
import 'widgets/vertical_layer_fader.dart';

/// Mode 1: Stage & Worship View — Dark Mode kontras tinggi untuk performa panggung live.
class StageWorshipScreen extends StatefulWidget {
  const StageWorshipScreen({super.key});

  @override
  State<StageWorshipScreen> createState() => _StageWorshipScreenState();
}

class _StageWorshipScreenState extends State<StageWorshipScreen> {
  bool _showAll16Layers = false;

  @override
  Widget build(BuildContext context) {
    final stage = context.watch<Kross2StageController>();
    final midi = context.watch<Kross2MidiService>();
    final drone = context.watch<AmbientDroneEngine>();

    final visibleIndices = _showAll16Layers
        ? List<int>.generate(16, (i) => i)
        : List<int>.generate(8, (i) => i);
    final anySolo = stage.layers.any((l) => l.solo);

    return Column(
      children: [
        // 1. Performance Header: Active Patch + Quick Stage Actions
        _PerformanceControlBar(
          stage: stage,
          midi: midi,
          drone: drone,
          showAll16: _showAll16Layers,
          onToggleShowAll16: () =>
              setState(() => _showAll16Layers = !_showAll16Layers),
          onOpenDrone: () => showModalBottomSheet<void>(
            context: context,
            backgroundColor: Colors.transparent,
            builder: (_) => const AmbientDroneSheet(),
          ),
          onOpenQr: () => showDialog<void>(
            context: context,
            barrierDismissible: true,
            builder: (_) => const QrSetlistDialog(),
          ),
        ),

        // 2. Large Setlist / Favorites Quick-Recall Pads
        SizedBox(
          height: 82,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            scrollDirection: Axis.horizontal,
            itemCount: stage.setlist.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final item = stage.setlist[index];
              final selected = index == stage.activeSetlistIndex;
              return InkWell(
                onTap: () => stage.selectSetlistItem(index),
                borderRadius: BorderRadius.circular(14),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 175,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: selected
                        ? const Color(0xFF00E5FF)
                        : const Color(0xFF171D2B),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: selected
                          ? Colors.white
                          : const Color(0xFF28344A),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: selected
                                  ? Colors.black26
                                  : const Color(0xFF253047),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${item.mode} ${item.bankCode}',
                              style: TextStyle(
                                color: selected ? Colors.black : const Color(0xFF00E5FF),
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            'Key ${item.keySignature} · ${item.bpm}',
                            style: TextStyle(
                              color: selected ? Colors.black87 : Colors.white60,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: selected ? Colors.black : Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),

        // 3. Bank Fader Volume Vertikal (16 Timbre / Layer Real-Time)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: visibleIndices.length,
              itemBuilder: (context, idx) {
                final layerIdx = visibleIndices[idx];
                final layer = stage.layers[layerIdx];
                return VerticalLayerFader(
                  layer: layer,
                  anySoloActive: anySolo,
                  onVolumeChanged: (v) => stage.setLayerVolume(layerIdx, v),
                  onToggleMute: () => stage.toggleLayerMute(layerIdx),
                  onToggleSolo: () => stage.toggleLayerSolo(layerIdx),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _PerformanceControlBar extends StatelessWidget {
  final Kross2StageController stage;
  final Kross2MidiService midi;
  final AmbientDroneEngine drone;
  final bool showAll16;
  final VoidCallback onToggleShowAll16;
  final VoidCallback onOpenDrone;
  final VoidCallback onOpenQr;

  const _PerformanceControlBar({
    required this.stage,
    required this.midi,
    required this.drone,
    required this.showAll16,
    required this.onToggleShowAll16,
    required this.onOpenDrone,
    required this.onOpenQr,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF141923),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF253047)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              // Active Patch Display
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${stage.activeMode} · ${stage.activeBankCode}',
                      style: const TextStyle(
                        color: Color(0xFF00E5FF),
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      stage.activePatchName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              // Virtual SST Toggle
              FilterChip(
                label: const Text('Virtual SST'),
                selected: stage.virtualSstEnabled,
                selectedColor: const Color(0xFF00E5FF),
                labelStyle: TextStyle(
                  color: stage.virtualSstEnabled ? Colors.black : Colors.white70,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
                onSelected: stage.setVirtualSst,
              ),
              const SizedBox(width: 6),
              // Ambient Drone Button
              FilledButton.tonalIcon(
                onPressed: onOpenDrone,
                icon: const Icon(Icons.waves, size: 16),
                label: Text(
                  drone.isPlaying ? 'PAD ${drone.activeKey}' : 'DRONE',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: drone.isPlaying
                      ? const Color(0xFF7C4DFF)
                      : const Color(0xFF1F283B),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Second row: Transpose, Octave, Tap Tempo, 8/16 Layer Toggle, Sync, QR, Panic
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _StepperPill(
                label: 'TRANS',
                valueText:
                    '${stage.transpose >= 0 ? '+' : ''}${stage.transpose}',
                onMinus: () => stage.setTranspose(stage.transpose - 1),
                onPlus: () => stage.setTranspose(stage.transpose + 1),
                onReset: () => stage.setTranspose(0),
              ),
              _StepperPill(
                label: 'OCT',
                valueText: '${stage.octave >= 0 ? '+' : ''}${stage.octave}',
                onMinus: () => stage.setOctave(stage.octave - 1),
                onPlus: () => stage.setOctave(stage.octave + 1),
                onReset: () => stage.setOctave(0),
              ),
              // Tap Tempo
              FilledButton(
                onPressed: stage.registerTapTempo,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1F283B),
                  foregroundColor: const Color(0xFFFFC107),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                child: Text(
                  'TAP ${stage.bpm} BPM',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
              OutlinedButton(
                onPressed: onToggleShowAll16,
                child: Text(showAll16 ? '16 LAYERS' : '8 LAYERS'),
              ),
              IconButton.filledTonal(
                tooltip: 'Sync Current Combi dari KROSS 2 (SysEx 74 01)',
                onPressed: midi.requestCurrentCombiDump,
                icon: const Icon(Icons.sync, size: 18),
              ),
              IconButton.filledTonal(
                tooltip: 'Bagikan Setlist via QR / JSON',
                onPressed: onOpenQr,
                icon: const Icon(Icons.qr_code_2, size: 18),
              ),
              FilledButton(
                onPressed: midi.sendAllSoundOff,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFFF3D57),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: const Text(
                  'PANIC',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepperPill extends StatelessWidget {
  final String label;
  final String valueText;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final VoidCallback onReset;

  const _StepperPill({
    required this.label,
    required this.valueText,
    required this.onMinus,
    required this.onPlus,
    required this.onReset,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF0E121B),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF263248)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onMinus,
            icon: const Icon(Icons.remove, size: 16),
          ),
          GestureDetector(
            onDoubleTap: onReset,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                '$label $valueText',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: onPlus,
            icon: const Icon(Icons.add, size: 16),
          ),
        ],
      ),
    );
  }
}

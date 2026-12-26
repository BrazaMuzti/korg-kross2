import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/kross2/kross2_effects_catalog.dart';
import '../../core/kross2/kross2_protocol.dart';
import '../../data/repositories/voice_database_repository.dart';
import '../../state/kross2_editor_state.dart';
import '../widgets/collapsible_panel.dart';
import '../widgets/knobs_and_graphs.dart';
import '../widgets/multi_column_picker.dart';

/// Page C: OSC / PITCH — Persistent Header (OSC1 & OSC2 × MS1..MS4 berdampingan 2 kolom padat)
/// + Sub-tabs Multi-Kolom dalam satu alur scroll tunggal tanpa bentrok.
class OscPitchPage extends StatelessWidget {
  const OscPitchPage({super.key});

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final subIdx = editor.subTabIndexFor(EditorPageId.oscPitch);

    return ListView(
      padding: const EdgeInsets.all(6),
      children: [
        // Persistent Header: OSC1 & OSC2 berdampingan (2 kolom padat di Portrait maupun Landscape)
        CollapsiblePanel(
          panelId: 'c_persistent_header',
          title: 'OSC1 & OSC2 MULTISAMPLE SLOTS (MS1–MS4 · Mode: ${editor.oscMode})',
          icon: Icons.waves,
          contentPadding: const EdgeInsets.fromLTRB(5, 0, 5, 5),
          child: LayoutBuilder(
            builder: (ctx, c) {
              final isNarrow = c.maxWidth < 540;
              final osc2Active = editor.oscMode == 'Double';
              final o1 = _OscHeaderSlotTable(
                editor: editor,
                osc: editor.osc1,
                accent: const Color(0xFF00E5FF),
                isActive: true,
                compact: isNarrow,
              );
              final o2 = _OscHeaderSlotTable(
                editor: editor,
                osc: editor.osc2,
                accent: const Color(0xFF7C4DFF),
                isActive: osc2Active,
                compact: isNarrow,
              );
              return Row(
                key: const ValueKey('prog_c_osc_header_row'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: o1),
                  SizedBox(width: isNarrow ? 4 : 6),
                  Expanded(child: o2),
                ],
              );
            },
          ),
        ),
        if (subIdx == 0)
          _DualOscMultisampleView(editor: editor)
        else if (subIdx == 1)
          _DualOscPitchView(editor: editor)
        else
          _TabC5PitchEg(editor: editor),
      ],
    );
  }
}

String _normalizeBankName(String raw) {
  if (raw == 'KG4S') return 'KG4 S';
  if (Kross2Protocol.multisampleBanks.contains(raw)) return raw;
  if (raw == 'Stereo') return 'RomS';
  return 'RomM';
}

class _OscHeaderSlotTable extends StatelessWidget {
  final Kross2EditorState editor;
  final OscState osc;
  final Color accent;
  final bool isActive;
  final bool compact;

  const _OscHeaderSlotTable({
    required this.editor,
    required this.osc,
    required this.accent,
    this.isActive = true,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final db = context.watch<VoiceDatabaseRepository>();
    return Opacity(
      opacity: isActive ? 1.0 : 0.62,
      child: Container(
        padding: EdgeInsets.all(compact ? 4 : 6),
        decoration: BoxDecoration(
          color: const Color(0xFF0A0E16),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: accent, width: isActive ? 0.9 : 0.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'OSC${osc.oscNumber}',
                  style: TextStyle(color: accent, fontSize: compact ? 9.5 : 10.5, fontWeight: FontWeight.w900),
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: isActive ? accent.withValues(alpha: 0.18) : const Color(0xFF1A2233),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      isActive ? 'ACTIVE' : 'OFF',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.w800,
                        color: isActive ? accent : Colors.white54,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            ...osc.zones.asMap().entries.map((entry) {
              final i = entry.key;
              final z = entry.value;
              final bankLabel = _normalizeBankName(z.bank);
              return Padding(
                padding: const EdgeInsets.only(bottom: 2.5),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => editor.updateOscMultisample(
                        oscNumber: osc.oscNumber,
                        msIndex: i,
                        enabled: !z.enabled,
                      ),
                      child: Container(
                        width: compact ? 24 : 32,
                        height: 20,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: z.enabled ? accent : const Color(0xFF1F2736),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          compact ? '${i + 1}' : 'MS${i + 1}',
                          style: TextStyle(
                            color: z.enabled ? Colors.black : Colors.white54,
                            fontSize: 9,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: compact ? 2.5 : 4),
                    if (!compact) ...[
                      Container(
                        height: 20,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF151C2B),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: const Color(0xFF2B3852)),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: bankLabel,
                            isDense: true,
                            dropdownColor: const Color(0xFF151D2C),
                            style: const TextStyle(fontSize: 9, color: Colors.white70, fontWeight: FontWeight.w700),
                            items: Kross2Protocol.multisampleBanks
                                .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                                .toList(),
                            onChanged: (v) {
                              if (v != null) {
                                editor.updateOscMultisample(
                                  oscNumber: osc.oscNumber,
                                  msIndex: i,
                                  bank: v,
                                );
                              }
                            },
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(4),
                        onTap: () async {
                          final filteredMs = db.multisamplesForBank(bankLabel);
                          await showMultiColumnPicker<int>(
                            context: context,
                            title: 'Pilih Multisample OSC${osc.oscNumber} MS${i + 1} ($bankLabel)',
                            selectedValue: z.msNumber,
                            categories: db.multisampleCategories,
                            items: filteredMs
                                .map((m) => PickerGridItem<int>(
                                      value: m.number,
                                      code: m.number.toString().padLeft(4, '0'),
                                      title: m.name,
                                      category: m.category,
                                      badge: m.bank,
                                    ))
                                .toList(),
                            onSelectLive: (picked) {
                              final match = filteredMs.firstWhere((m) => m.number == picked);
                              editor.updateOscMultisample(
                                oscNumber: osc.oscNumber,
                                msIndex: i,
                                msNumber: match.number,
                                msName: match.name,
                              );
                            },
                          );
                        },
                        child: Container(
                          height: 20,
                          padding: const EdgeInsets.symmetric(horizontal: 5),
                          alignment: Alignment.centerLeft,
                          decoration: BoxDecoration(
                            color: const Color(0xFF141A26),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: const Color(0xFF28354E)),
                          ),
                          child: Text(
                            compact
                                ? z.name
                                : '${z.msNumber.toString().padLeft(4, '0')} ${z.name}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: compact ? 9.5 : 10,
                              color: z.enabled ? Colors.white : Colors.white38,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

// =============================================================================
// TAB 1: OSC1 & OSC2 MULTISAMPLE (Selalu 2 Kolom Berdampingan: Kiri OSC1 | Kanan OSC2)
// =============================================================================

class _DualOscMultisampleView extends StatelessWidget {
  final Kross2EditorState editor;
  const _DualOscMultisampleView({required this.editor});

  @override
  Widget build(BuildContext context) {
    final osc2Active = editor.oscMode == 'Double';

    return LayoutBuilder(
      builder: (_, c) {
        final isNarrow = c.maxWidth < 560;
        final left = _OscMultisampleColumn(
          editor: editor,
          osc: editor.osc1,
          isActive: true,
          compact: isNarrow,
        );
        final right = _OscMultisampleColumn(
          editor: editor,
          osc: editor.osc2,
          isActive: osc2Active,
          compact: isNarrow,
        );
        return Row(
          key: const ValueKey('prog_c_osc_ms_row'),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            SizedBox(width: isNarrow ? 5 : 8),
            Expanded(child: right),
          ],
        );
      },
    );
  }
}

class _OscMultisampleColumn extends StatelessWidget {
  final Kross2EditorState editor;
  final OscState osc;
  final bool isActive;
  final bool compact;
  const _OscMultisampleColumn({
    required this.editor,
    required this.osc,
    this.isActive = true,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final db = context.watch<VoiceDatabaseRepository>();
    final accent = osc.oscNumber == 1 ? const Color(0xFF00E5FF) : const Color(0xFF7C4DFF);
    final grpHex = osc.oscNumber == 2 ? '03 00 13 00' : '03 00 03 00';

    final colVisualizer = CollapsiblePanel(
      panelId: 'c_vel_graph_${osc.oscNumber}',
      title: 'OSC${osc.oscNumber} Velocity Split / Crossfade Visualizer ($grpHex)',
      icon: Icons.bar_chart,
      accentColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VelocityZoneVisualizer(
            zones: osc.zones,
            onChanged: () => editor.updateOscMultisample(
              oscNumber: osc.oscNumber,
              msIndex: 0,
              bottomVel: osc.zones[0].zoneBottom,
            ),
          ),
          const SizedBox(height: 8),
          _MasterVelocityZoneVisualizer(
            bottom: osc.masterZoneBottom,
            top: osc.masterZoneTop,
            accent: accent,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RotaryKnob(
                label: 'Zone Bottom',
                value: osc.masterZoneBottom.toDouble(),
                min: 1,
                max: 127,
                defaultValue: 1,
                size: 44,
                accentColor: const Color(0xFF00E676),
                valueFormatter: (v) => v.round().toString().padLeft(3, '0'),
                onChanged: (v) => editor.updateOscMasterZone(
                  oscNumber: osc.oscNumber,
                  zoneBottom: v.round(),
                ),
              ),
              RotaryKnob(
                label: 'Zone Top',
                value: osc.masterZoneTop.toDouble(),
                min: 1,
                max: 127,
                defaultValue: 127,
                size: 44,
                accentColor: accent,
                valueFormatter: (v) => v.round().toString().padLeft(3, '0'),
                onChanged: (v) => editor.updateOscMasterZone(
                  oscNumber: osc.oscNumber,
                  zoneTop: v.round(),
                ),
              ),
              Text(
                'Range: ${osc.masterZoneBottom.toString().padLeft(3, '0')} – ${osc.masterZoneTop.toString().padLeft(3, '0')}',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: accent),
              ),
            ],
          ),
        ],
      ),
    );

    final layersPanel = CollapsiblePanel(
      panelId: 'c_ms_setup_${osc.oscNumber}',
      title: 'Multisample Layers MS1–MS4 ($grpHex)',
      icon: Icons.layers,
      accentColor: accent,
      child: Column(
        children: osc.zones.asMap().entries.map((entry) {
          final i = entry.key;
          final z = entry.value;
          final bankLabel = _normalizeBankName(z.bank);
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF0B0F17),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: z.enabled ? accent.withValues(alpha: 0.65) : const Color(0xFF232F46),
              ),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    'MS${i + 1}',
                    style: TextStyle(
                      color: z.enabled ? Colors.black : Colors.white70,
                      fontWeight: FontWeight.w900,
                      fontSize: 11,
                    ),
                  ),
                  selected: z.enabled,
                  selectedColor: accent,
                  backgroundColor: const Color(0xFF1A2233),
                  onSelected: (v) => editor.updateOscMultisample(
                    oscNumber: osc.oscNumber,
                    msIndex: i,
                    enabled: v,
                  ),
                ),
                _Drop(
                  label: 'Bank',
                  value: bankLabel,
                  items: Kross2Protocol.multisampleBanks,
                  onChanged: (v) => editor.updateOscMultisample(
                    oscNumber: osc.oscNumber,
                    msIndex: i,
                    bank: v,
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () async {
                    final filteredMs = db.multisamplesForBank(bankLabel);
                    await showMultiColumnPicker<int>(
                      context: context,
                      title: 'Pilih Multisample OSC${osc.oscNumber} MS${i + 1} ($bankLabel)',
                      selectedValue: z.msNumber,
                      categories: db.multisampleCategories,
                      items: filteredMs
                          .map((m) => PickerGridItem<int>(
                                value: m.number,
                                code: m.number.toString().padLeft(4, '0'),
                                title: m.name,
                                category: m.category,
                                badge: m.bank,
                              ))
                          .toList(),
                      onSelectLive: (picked) {
                        final match = filteredMs.firstWhere((m) => m.number == picked);
                        editor.updateOscMultisample(
                          oscNumber: osc.oscNumber,
                          msIndex: i,
                          msNumber: match.number,
                          msName: match.name,
                        );
                      },
                    );
                  },
                  child: Container(
                    constraints: BoxConstraints(
                      minWidth: compact ? 80 : 135,
                      maxWidth: compact ? 132 : 210,
                    ),
                    padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: compact ? 4 : 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141A26),
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: const Color(0xFF28354E)),
                    ),
                    child: Text(
                      '${z.msNumber.toString().padLeft(4, '0')}: ${z.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: compact ? 9.5 : 10.5, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                FilterChip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    'Rev',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: z.reverse ? Colors.black : Colors.white70,
                    ),
                  ),
                  selected: z.reverse,
                  selectedColor: const Color(0xFFFFC107),
                  backgroundColor: const Color(0xFF1A2233),
                  onSelected: (v) => editor.updateOscMultisample(
                    oscNumber: osc.oscNumber,
                    msIndex: i,
                    reverse: v,
                  ),
                ),
                RotaryKnob(
                  label: 'Level',
                  value: z.level.toDouble(),
                  min: 0,
                  max: 127,
                  defaultValue: 127,
                  size: 42,
                  accentColor: accent,
                  onChanged: (v) => editor.updateOscMultisample(
                    oscNumber: osc.oscNumber,
                    msIndex: i,
                    level: v.round(),
                  ),
                ),
                if (i < 3) ...[
                  RotaryKnob(
                    label: 'Bottom Vel',
                    value: z.bottomVel.toDouble(),
                    min: 1,
                    max: 127,
                    size: 42,
                    accentColor: const Color(0xFF00E676),
                    onChanged: (v) => editor.updateOscMultisample(
                      oscNumber: osc.oscNumber,
                      msIndex: i,
                      bottomVel: v.round(),
                    ),
                  ),
                  RotaryKnob(
                    label: 'Xfade',
                    value: z.crossfade.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 0,
                    size: 42,
                    valueFormatter: (v) => v.round() == 0 ? 'Off' : '${v.round()}',
                    onChanged: (v) => editor.updateOscMultisample(
                      oscNumber: osc.oscNumber,
                      msIndex: i,
                      crossfade: v.round(),
                    ),
                  ),
                  _Drop(
                    label: 'Curve',
                    value: z.curve,
                    items: Kross2Protocol.msVelocityCurves,
                    onChanged: (v) => editor.updateOscMultisample(
                      oscNumber: osc.oscNumber,
                      msIndex: i,
                      curve: v,
                    ),
                  ),
                ],
              ],
            ),
          );
        }).toList(),
      ),
    );

    return Opacity(
      opacity: isActive ? 1.0 : 0.62,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          colVisualizer,
          const SizedBox(height: 8),
          layersPanel,
        ],
      ),
    );
  }
}

class _MasterVelocityZoneVisualizer extends StatelessWidget {
  final int bottom;
  final int top;
  final Color accent;
  const _MasterVelocityZoneVisualizer({
    required this.bottom,
    required this.top,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final leftFrac = ((bottom - 1) / 126.0).clamp(0.0, 1.0);
    final rightFrac = ((top - 1) / 126.0).clamp(leftFrac, 1.0);
    return LayoutBuilder(
      builder: (_, c) {
        final w = c.maxWidth;
        final x1 = leftFrac * w;
        final x2 = rightFrac * w;
        return Container(
          height: 22,
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFF0A0F1A),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFF25324B)),
          ),
          child: Stack(
            children: [
              Positioned(
                left: x1,
                width: (x2 - x1).clamp(8.0, w),
                top: 2,
                bottom: 2,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [const Color(0xFF00E676).withValues(alpha: 0.75), accent.withValues(alpha: 0.85)],
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Center(
                child: Text(
                  'VEL ${bottom.toString().padLeft(3, '0')} .. ${top.toString().padLeft(3, '0')}',
                  style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Colors.white),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// =============================================================================
// TAB 2: OSC1 & OSC2 PITCH (2 Kolom Berdampingan: Kiri OSC1 Pitch | Kanan OSC2 Pitch)
// =============================================================================

class _DualOscPitchView extends StatelessWidget {
  final Kross2EditorState editor;
  const _DualOscPitchView({required this.editor});

  @override
  Widget build(BuildContext context) {
    final osc2Active = editor.oscMode == 'Double';
    final left = _OscPitchColumn(editor: editor, osc: editor.osc1, isActive: true);
    final right = _OscPitchColumn(editor: editor, osc: editor.osc2, isActive: osc2Active);
    final osc = editor.osc1;

    // 4 Panel Tunggal (tanpa duplikat) pada grup 03 00 06 00:
    final singlePitchEgMod = CollapsiblePanel(
      panelId: 'c_pitch_eg_mod_single',
      title: 'Pitch EG Modulation (03 00 06 00)',
      icon: Icons.show_chart,
      accentColor: const Color(0xFF00E676),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          RotaryKnob(
            label: 'EG Int',
            value: osc.pitchEgInt,
            min: -12.0,
            max: 12.0,
            defaultValue: 0.0,
            size: 46,
            accentColor: const Color(0xFF00E676),
            valueFormatter: (v) => '${v >= 0 ? "+" : ""}${v.toStringAsFixed(2)}',
            onChanged: (v) {
              osc.pitchEgInt = double.parse(v.toStringAsFixed(2));
              editor.updateOscPitchGroupParam(paramIndex: 0x06, value: (osc.pitchEgInt * 100).round());
            },
          ),
          _Drop(
            label: 'AMS',
            value: osc.pitchEgAms,
            items: Kross2Catalog.amsSources,
            onChanged: (v) {
              osc.pitchEgAms = v;
              editor.updateOscPitchGroupParam(paramIndex: 0x07, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
            },
          ),
          RotaryKnob(
            label: 'AMS Int',
            value: osc.pitchEgAmsInt,
            min: -12.0,
            max: 12.0,
            defaultValue: 0.0,
            size: 46,
            accentColor: const Color(0xFF00E676),
            valueFormatter: (v) => '${v >= 0 ? "+" : ""}${v.toStringAsFixed(2)}',
            onChanged: (v) {
              osc.pitchEgAmsInt = double.parse(v.toStringAsFixed(2));
              editor.updateOscPitchGroupParam(paramIndex: 0x08, value: (osc.pitchEgAmsInt * 100).round());
            },
          ),
        ],
      ),
    );

    final singleLfo1 = CollapsiblePanel(
      panelId: 'c_pitch_lfo1_single',
      title: 'LFO1 Pitch Modulation (03 00 06 00)',
      icon: Icons.waves,
      accentColor: const Color(0xFFFFC107),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          RotaryKnob(
            label: 'LFO1 Int',
            value: osc.lfo1Int,
            min: -12,
            max: 12,
            defaultValue: 0,
            size: 44,
            accentColor: const Color(0xFFFFC107),
            valueFormatter: (v) => '${v >= 0 ? "+" : ""}${v.toStringAsFixed(2)}',
            onChanged: (v) {
              osc.lfo1Int = double.parse(v.toStringAsFixed(2));
              editor.updateOscPitchGroupParam(paramIndex: 0x09, value: (osc.lfo1Int * 100).round());
            },
          ),
          RotaryKnob(
            label: 'JS-Y / MW',
            value: osc.lfo1MwInt,
            min: -12,
            max: 12,
            defaultValue: 2,
            size: 44,
            accentColor: const Color(0xFFFFC107),
            valueFormatter: (v) => '${v >= 0 ? "+" : ""}${v.toStringAsFixed(2)}',
            onChanged: (v) {
              osc.lfo1MwInt = double.parse(v.toStringAsFixed(2));
              editor.updateOscPitchGroupParam(paramIndex: 0x13, value: (osc.lfo1MwInt * 100).round());
            },
          ),
          _Drop(
            label: 'AMS',
            value: osc.lfo1Ams,
            items: Kross2Catalog.amsSources,
            onChanged: (v) {
              osc.lfo1Ams = v;
              editor.updateOscPitchGroupParam(paramIndex: 0x15, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
            },
          ),
          RotaryKnob(
            label: 'AMS Int',
            value: osc.lfo1AmsInt,
            min: -12,
            max: 12,
            defaultValue: 0,
            size: 44,
            valueFormatter: (v) => '${v >= 0 ? "+" : ""}${v.toStringAsFixed(2)}',
            onChanged: (v) {
              osc.lfo1AmsInt = double.parse(v.toStringAsFixed(2));
              editor.updateOscPitchGroupParam(paramIndex: 0x16, value: (osc.lfo1AmsInt * 100).round());
            },
          ),
        ],
      ),
    );

    final singleLfo2 = CollapsiblePanel(
      panelId: 'c_pitch_lfo2_single',
      title: 'LFO2 Pitch Modulation (03 00 06 00)',
      icon: Icons.waves,
      accentColor: const Color(0xFF00E5FF),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          RotaryKnob(
            label: 'LFO2 Int',
            value: osc.lfo2Int,
            min: -12,
            max: 12,
            defaultValue: 0,
            size: 44,
            accentColor: const Color(0xFF00E5FF),
            valueFormatter: (v) => '${v >= 0 ? "+" : ""}${v.toStringAsFixed(2)}',
            onChanged: (v) {
              osc.lfo2Int = double.parse(v.toStringAsFixed(2));
              editor.updateOscPitchGroupParam(paramIndex: 0x0A, value: (osc.lfo2Int * 100).round());
            },
          ),
          RotaryKnob(
            label: 'JS-Y / MW',
            value: osc.lfo2MwInt,
            min: -12,
            max: 12,
            defaultValue: 0,
            size: 44,
            accentColor: const Color(0xFF00E5FF),
            valueFormatter: (v) => '${v >= 0 ? "+" : ""}${v.toStringAsFixed(2)}',
            onChanged: (v) {
              osc.lfo2MwInt = double.parse(v.toStringAsFixed(2));
              editor.updateOscPitchGroupParam(paramIndex: 0x14, value: (osc.lfo2MwInt * 100).round());
            },
          ),
          _Drop(
            label: 'AMS',
            value: osc.lfo2Ams,
            items: Kross2Catalog.amsSources,
            onChanged: (v) {
              osc.lfo2Ams = v;
              editor.updateOscPitchGroupParam(paramIndex: 0x17, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
            },
          ),
          RotaryKnob(
            label: 'AMS Int',
            value: osc.lfo2AmsInt,
            min: -12,
            max: 12,
            defaultValue: 0,
            size: 44,
            valueFormatter: (v) => '${v >= 0 ? "+" : ""}${v.toStringAsFixed(2)}',
            onChanged: (v) {
              osc.lfo2AmsInt = double.parse(v.toStringAsFixed(2));
              editor.updateOscPitchGroupParam(paramIndex: 0x18, value: (osc.lfo2AmsInt * 100).round());
            },
          ),
        ],
      ),
    );

    final singlePortamento = CollapsiblePanel(
      panelId: 'c_porta_single',
      title: 'Portamento (03 00 06 00)',
      icon: Icons.trending_up,
      accentColor: const Color(0xFF7C4DFF),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilterChip(
            visualDensity: VisualDensity.compact,
            label: Text(
              editor.basicPortamentoEnable ? 'Enable: ON' : 'Enable: OFF',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: editor.basicPortamentoEnable ? Colors.black : Colors.white70,
              ),
            ),
            selected: editor.basicPortamentoEnable,
            selectedColor: const Color(0xFFFFC107),
            backgroundColor: const Color(0xFF1A2233),
            onSelected: (v) => editor.updateBasic(basicPortamentoEnable: v),
          ),
          FilterChip(
            visualDensity: VisualDensity.compact,
            label: Text(
              'Fingered',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: editor.basicPortamentoFingered ? Colors.black : Colors.white70,
              ),
            ),
            selected: editor.basicPortamentoFingered,
            selectedColor: const Color(0xFF00E5FF),
            backgroundColor: const Color(0xFF1A2233),
            onSelected: (v) => editor.updateBasic(basicPortamentoFingered: v),
          ),
          SegmentedButton<String>(
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [
              ButtonSegment(value: 'Rate', label: Text('Rate', style: TextStyle(fontSize: 10))),
              ButtonSegment(value: 'Time', label: Text('Time', style: TextStyle(fontSize: 10))),
            ],
            selected: {osc.portamentoMode},
            onSelectionChanged: (s) {
              osc.portamentoMode = s.first;
              editor.updateOscPitchGroupParam(paramIndex: 0x0D, value: s.first == 'Rate' ? 0 : 1, realtime: false);
            },
          ),
          RotaryKnob(
            label: 'Time',
            value: editor.basicPortamentoTime.toDouble(),
            min: 0,
            max: 127,
            defaultValue: 24,
            size: 46,
            accentColor: const Color(0xFF00E5FF),
            onChanged: (v) => editor.updateBasic(basicPortamentoTime: v.round()),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (_, c) {
        final isNarrow = c.maxWidth < 560;
        return Column(
          children: [
            Row(
              key: const ValueKey('prog_c_osc_pitch_row'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: left),
                SizedBox(width: isNarrow ? 5 : 8),
                Expanded(child: right),
              ],
            ),
            const SizedBox(height: 6),
            if (c.maxWidth >= 680) ...[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: singlePitchEgMod),
                  const SizedBox(width: 6),
                  Expanded(child: singlePortamento),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: singleLfo1),
                  const SizedBox(width: 6),
                  Expanded(child: singleLfo2),
                ],
              ),
            ] else ...[
              singlePitchEgMod,
              singleLfo1,
              singleLfo2,
              singlePortamento,
            ],
          ],
        );
      },
    );
  }
}

class _OscPitchColumn extends StatelessWidget {
  final Kross2EditorState editor;
  final OscState osc;
  final bool isActive;
  const _OscPitchColumn({
    required this.editor,
    required this.osc,
    this.isActive = true,
  });

  static String _formatSigned(double v) {
    final i = v.round();
    return i > 0 ? '+$i' : '$i';
  }

  @override
  Widget build(BuildContext context) {
    final accent = osc.oscNumber == 1 ? const Color(0xFF00E5FF) : const Color(0xFF7C4DFF);
    final grpHex = osc.oscNumber == 2 ? '03 00 16 00' : '03 00 06 00';

    // Baris 1 Kolom 1: Program Pitch & Bend Range (OSC1: 03 00 06 00 | OSC2: 03 00 16 00)
    final r1Col1ProgramBend = CollapsiblePanel(
      panelId: 'c_prog_pitch_bend_${osc.oscNumber}',
      title: 'Program Pitch & Bend Range (OSC${osc.oscNumber})',
      icon: Icons.tune,
      accentColor: const Color(0xFFFFC107),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          RotaryKnob(
            label: 'Master Trans',
            value: (osc.oscNumber == 1 ? editor.basicTranspose : osc.progTranspose).toDouble(),
            min: -12,
            max: 12,
            defaultValue: 0,
            markerValue: 0,
            size: 46,
            accentColor: const Color(0xFFFFC107),
            valueFormatter: _formatSigned,
            onChanged: (v) => editor.updateOscProgramPitchBend(
              oscNumber: osc.oscNumber,
              transpose: v.round(),
            ),
          ),
          RotaryKnob(
            label: 'Master Tune',
            value: (osc.oscNumber == 1 ? editor.basicTune : osc.progTune).toDouble(),
            min: -50,
            max: 50,
            defaultValue: 0,
            markerValue: 0,
            size: 46,
            accentColor: const Color(0xFFFFC107),
            valueFormatter: _formatSigned,
            onChanged: (v) => editor.updateOscProgramPitchBend(
              oscNumber: osc.oscNumber,
              tune: v.round(),
            ),
          ),
          RotaryKnob(
            label: 'JS (+X) Bend',
            value: (osc.oscNumber == 1 ? editor.basicJsBendUp : osc.progJsBendUp).toDouble(),
            min: -24,
            max: 24,
            defaultValue: 2,
            markerValue: 0,
            size: 46,
            accentColor: const Color(0xFF00E676),
            valueFormatter: _formatSigned,
            onChanged: (v) => editor.updateOscProgramPitchBend(
              oscNumber: osc.oscNumber,
              jsBendUp: v.round(),
            ),
          ),
          RotaryKnob(
            label: 'JS (-X) Bend',
            value: (osc.oscNumber == 1 ? editor.basicJsBendDown : osc.progJsBendDown).toDouble(),
            min: -24,
            max: 24,
            defaultValue: -2,
            markerValue: 0,
            size: 46,
            accentColor: const Color(0xFFFF5252),
            valueFormatter: _formatSigned,
            onChanged: (v) => editor.updateOscProgramPitchBend(
              oscNumber: osc.oscNumber,
              jsBendDown: v.round(),
            ),
          ),
        ],
      ),
    );

    // Baris 1 Kolom 2: OSC1 / OSC2 Pitch
    final r1Col2OscPitch = CollapsiblePanel(
      panelId: 'c_pitch_base_${osc.oscNumber}',
      title: 'OSC${osc.oscNumber} Pitch ($grpHex)',
      icon: Icons.graphic_eq,
      accentColor: accent,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          RotaryKnob(
            label: 'Slope',
            value: osc.pitchSlope,
            min: -1.0,
            max: 2.0,
            defaultValue: 1.0,
            size: 44,
            accentColor: accent,
            valueFormatter: (v) => '${v >= 0 ? "+" : ""}${v.toStringAsFixed(1)}',
            onChanged: (v) {
              osc.pitchSlope = double.parse(v.toStringAsFixed(1));
              editor.updateOscPitchGroupParam(paramIndex: 0x05, value: (osc.pitchSlope * 10).round());
            },
          ),
          RotaryKnob(
            label: 'Freq Ofs',
            value: osc.freqOfsHz,
            min: -10.0,
            max: 10.0,
            defaultValue: 0.0,
            size: 44,
            accentColor: accent,
            valueFormatter: (v) => v.toStringAsFixed(1),
            onChanged: (v) => editor.updateOscTuning(oscNumber: osc.oscNumber, freqOfsHz: v),
          ),
          RotaryKnob(
            label: 'Ribbon #16',
            value: osc.ribbonCc16.toDouble(),
            min: -12,
            max: 12,
            defaultValue: 0,
            size: 44,
            valueFormatter: _formatSigned,
            onChanged: (v) {
              osc.ribbonCc16 = v.round();
              editor.updateOscPitchGroupParam(paramIndex: 0x11, value: osc.ribbonCc16);
            },
          ),
          RotaryKnob(
            label: 'Bend (+)',
            value: osc.bendUp.toDouble(),
            min: -60,
            max: 12,
            defaultValue: 2,
            size: 44,
            onChanged: (v) {
              osc.bendUp = v.round();
              editor.updateOscProgramPitchBend(oscNumber: osc.oscNumber, jsBendUp: osc.bendUp);
            },
          ),
          RotaryKnob(
            label: 'Bend (-)',
            value: osc.bendDown.toDouble(),
            min: -60,
            max: 12,
            defaultValue: -2,
            size: 44,
            onChanged: (v) {
              osc.bendDown = v.round();
              editor.updateOscProgramPitchBend(oscNumber: osc.oscNumber, jsBendDown: osc.bendDown);
            },
          ),
          _Drop(
            label: 'AMS',
            value: osc.pitchAms,
            items: Kross2Catalog.amsSources,
            onChanged: (v) {
              osc.pitchAms = v;
              editor.updateOscPitchGroupParam(paramIndex: 0x03, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
            },
          ),
          RotaryKnob(
            label: 'AMS Int',
            value: osc.pitchAmsInt,
            min: -12.0,
            max: 12.0,
            defaultValue: 0.0,
            size: 44,
            valueFormatter: (v) => '${v >= 0 ? "+" : ""}${v.toStringAsFixed(0)}',
            onChanged: (v) {
              osc.pitchAmsInt = double.parse(v.toStringAsFixed(2));
              editor.updateOscPitchGroupParam(paramIndex: 0x04, value: (osc.pitchAmsInt * 100).round());
            },
          ),
        ],
      ),
    );

    final colTuning = CollapsiblePanel(
      panelId: 'c_tuning_pitch_${osc.oscNumber}',
      title: 'OSC${osc.oscNumber} Tuning ($grpHex)',
      icon: Icons.music_note,
      accentColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<int>(
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: const [
                ButtonSegment(value: -2, label: Text("-2 [32']", style: TextStyle(fontSize: 9.5))),
                ButtonSegment(value: -1, label: Text("-1 [16']", style: TextStyle(fontSize: 9.5))),
                ButtonSegment(value: 0, label: Text("+0 [8']", style: TextStyle(fontSize: 9.5))),
                ButtonSegment(value: 1, label: Text("+1 [4']", style: TextStyle(fontSize: 9.5))),
                ButtonSegment(value: 2, label: Text("+2 [2']", style: TextStyle(fontSize: 9.5))),
              ],
              selected: {osc.octave.clamp(-2, 2)},
              onSelectionChanged: (s) => editor.updateOscTuning(
                oscNumber: osc.oscNumber,
                octave: s.first,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RotaryKnob(
                label: 'Transpose',
                value: osc.transpose.toDouble(),
                min: -12,
                max: 12,
                defaultValue: 0,
                markerValue: 0,
                accentColor: accent,
                valueFormatter: _formatSigned,
                onChanged: (v) => editor.updateOscTuning(
                  oscNumber: osc.oscNumber,
                  transpose: v.round(),
                ),
              ),
              RotaryKnob(
                label: 'Fine Tune',
                value: osc.tune.clamp(-50, 50).toDouble(),
                min: -50,
                max: 50,
                defaultValue: 0,
                markerValue: 0,
                accentColor: accent,
                valueFormatter: _formatSigned,
                onChanged: (v) => editor.updateOscTuning(
                  oscNumber: osc.oscNumber,
                  fineTune: v.round(),
                ),
              ),
              RotaryKnob(
                label: 'Freq Ofs Hz',
                value: osc.freqOfsHz,
                min: -10.0,
                max: 10.0,
                defaultValue: 0.0,
                markerValue: 0.0,
                accentColor: accent,
                valueFormatter: (v) => v.toStringAsFixed(1),
                onChanged: (v) => editor.updateOscTuning(
                  oscNumber: osc.oscNumber,
                  freqOfsHz: v,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return Opacity(
      opacity: isActive ? 1.0 : 0.62,
      child: Column(
        children: [
          colTuning,
          const SizedBox(height: 8),
          r1Col1ProgramBend,
          const SizedBox(height: 8),
          r1Col2OscPitch,
        ],
      ),
    );
  }
}

// =============================================================================
// TAB C5: PITCH EG (Layout 3 Kolom Panel)
// =============================================================================

class _TabC5PitchEg extends StatelessWidget {
  final Kross2EditorState editor;
  const _TabC5PitchEg({required this.editor});

  @override
  Widget build(BuildContext context) {
    final eg = editor.pitchEg;

    // Kolom 1: Kurva Interaktif (Hold-to-Edit) & Segment Curves (0–10)
    final col1Curve = CollapsiblePanel(
      panelId: 'c5_pitch_eg_curve',
      title: 'Pitch EG — Kurva Interaktif & Segment Curves (0–10)',
      icon: Icons.show_chart,
      historyGroupKey: 'c5_pitcheg',
      child: Column(
        children: [
          AdsrEnvelopeGraph(
            eg: eg,
            height: 130,
            bipolar: true,
            interactive: true,
            color: const Color(0xFF00E5FF),
            onChanged: () => editor.updatePitchEgParam(paramIndex: 0x02, value: eg.attackLevel),
          ),
          const Divider(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              RotaryKnob(label: 'Atk Curve', value: eg.attackCurve.toDouble(), min: 0, max: 10, defaultValue: 0, size: 44, accentColor: const Color(0xFFFFC107), valueFormatter: (v) => v.round() == 0 ? 'Lin' : 'C${v.round()}', onChanged: (v) { eg.attackCurve = v.round(); editor.updatePitchEgParam(paramIndex: 0x14, value: eg.attackCurve); }),
              RotaryKnob(label: 'Dcy Curve', value: eg.decayCurve.toDouble(), min: 0, max: 10, defaultValue: 0, size: 44, accentColor: const Color(0xFFFFC107), valueFormatter: (v) => v.round() == 0 ? 'Lin' : 'C${v.round()}', onChanged: (v) { eg.decayCurve = v.round(); editor.updatePitchEgParam(paramIndex: 0x15, value: eg.decayCurve); }),
              RotaryKnob(label: 'Slp Curve', value: eg.slopeCurve.toDouble(), min: 0, max: 10, defaultValue: 0, size: 44, accentColor: const Color(0xFFFFC107), valueFormatter: (v) => v.round() == 0 ? 'Lin' : 'C${v.round()}', onChanged: (v) { eg.slopeCurve = v.round(); editor.updatePitchEgParam(paramIndex: 0x16, value: eg.slopeCurve); }),
              RotaryKnob(label: 'Rel Curve', value: eg.releaseCurve.toDouble(), min: 0, max: 10, defaultValue: 0, size: 44, accentColor: const Color(0xFFFFC107), valueFormatter: (v) => v.round() == 0 ? 'Lin' : 'C${v.round()}', onChanged: (v) { eg.releaseCurve = v.round(); editor.updatePitchEgParam(paramIndex: 0x17, value: eg.releaseCurve); }),
            ],
          ),
        ],
      ),
    );

    // Kolom 2: Level Modulation (AMS1 - Start - Attack - Break - Release)
    final col2LevelMod = CollapsiblePanel(
      panelId: 'c5_level_mod',
      title: 'Level Modulation (AMS1 · Start · Attack · Break)',
      icon: Icons.tune,
      accentColor: const Color(0xFF00E676),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              RotaryKnob(label: 'Start Lvl', value: eg.startLevel.toDouble(), min: -99, max: 99, defaultValue: 0, size: 44, onChanged: (v) { eg.startLevel = v.round(); editor.updatePitchEgParam(paramIndex: 0x00, value: eg.startLevel); }),
              RotaryKnob(label: 'Atk Lvl', value: eg.attackLevel.toDouble(), min: -99, max: 99, defaultValue: 0, size: 44, onChanged: (v) { eg.attackLevel = v.round(); editor.updatePitchEgParam(paramIndex: 0x02, value: eg.attackLevel); }),
              RotaryKnob(label: 'Break Lvl', value: eg.breakLevel.toDouble(), min: -99, max: 99, defaultValue: 0, size: 44, onChanged: (v) { eg.breakLevel = v.round(); editor.updatePitchEgParam(paramIndex: 0x04, value: eg.breakLevel); }),
              RotaryKnob(label: 'Rel Lvl', value: eg.releaseLevel.toDouble(), min: -99, max: 99, defaultValue: 0, size: 44, onChanged: (v) { eg.releaseLevel = v.round(); editor.updatePitchEgParam(paramIndex: 0x07, value: eg.releaseLevel); }),
            ],
          ),
          const Divider(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Drop(label: 'AMS', value: eg.levelModSource, items: Kross2Catalog.amsSources, onChanged: (v) { eg.levelModSource = v; editor.updatePitchEgParam(paramIndex: 0x18, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
              RotaryKnob(label: 'Int/Val', value: eg.egResetThreshold.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, accentColor: const Color(0xFFFF5252), onChanged: (v) { eg.egResetThreshold = v.round(); editor.updatePitchEgParam(paramIndex: 0x19, value: eg.egResetThreshold); }),
              RotaryKnob(label: 'Start', value: eg.levelModStart.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { eg.levelModStart = v.round(); editor.updatePitchEgParam(paramIndex: 0x09, value: eg.levelModStart); }),
              RotaryKnob(label: 'Attack', value: eg.levelModAttack.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { eg.levelModAttack = v.round(); editor.updatePitchEgParam(paramIndex: 0x0A, value: eg.levelModAttack); }),
              RotaryKnob(label: 'Break', value: eg.levelModBreak.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { eg.levelModBreak = v.round(); editor.updatePitchEgParam(paramIndex: 0x0B, value: eg.levelModBreak); }),
            ],
          ),
        ],
      ),
    );

    // Kolom 2b: Level Modulation (AMS2 - Start - Attack - Break)
    final col2LevelMod2 = CollapsiblePanel(
      panelId: 'c5_level_mod2',
      title: 'Level Modulation (AMS2 · Start · Attack · Break)',
      icon: Icons.tune,
      accentColor: const Color(0xFF00E5FF),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _Drop(label: 'AMS2', value: eg.levelMod2Source, items: Kross2Catalog.amsSources, onChanged: (v) { eg.levelMod2Source = v; editor.updatePitchEgParam(paramIndex: 0x0C, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
          RotaryKnob(label: 'Start', value: eg.levelMod2Start.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { eg.levelMod2Start = v.round(); editor.updatePitchEgParam(paramIndex: 0x0D, value: eg.levelMod2Start); }),
          RotaryKnob(label: 'Atk', value: eg.levelMod2Attack.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { eg.levelMod2Attack = v.round(); editor.updatePitchEgParam(paramIndex: 0x0E, value: eg.levelMod2Attack); }),
          RotaryKnob(label: 'Brk', value: eg.levelMod2Break.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { eg.levelMod2Break = v.round(); editor.updatePitchEgParam(paramIndex: 0x0F, value: eg.levelMod2Break); }),
        ],
      ),
    );

    // Kolom 3: Time Modulation & EG Reset
    final col3TimeReset = CollapsiblePanel(
      panelId: 'c5_time_reset',
      title: 'Time Modulation & EG Reset',
      icon: Icons.timer,
      accentColor: const Color(0xFFFF5252),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              RotaryKnob(label: 'Atk Time', value: eg.attackTime.toDouble(), max: 99, size: 44, onChanged: (v) { eg.attackTime = v.round(); editor.updatePitchEgParam(paramIndex: 0x01, value: eg.attackTime); }),
              RotaryKnob(label: 'Dcy Time', value: eg.decayTime.toDouble(), max: 99, size: 44, onChanged: (v) { eg.decayTime = v.round(); editor.updatePitchEgParam(paramIndex: 0x03, value: eg.decayTime); }),
              RotaryKnob(label: 'Slope Tm', value: eg.slopeTime.toDouble(), max: 99, size: 44, onChanged: (v) { eg.slopeTime = v.round(); editor.updatePitchEgParam(paramIndex: 0x05, value: eg.slopeTime); }),
              RotaryKnob(label: 'Rel Time', value: eg.releaseTime.toDouble(), max: 99, size: 44, onChanged: (v) { eg.releaseTime = v.round(); editor.updatePitchEgParam(paramIndex: 0x06, value: eg.releaseTime); }),
            ],
          ),
          const Divider(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Drop(label: 'Time AMS', value: eg.timeModSource, items: Kross2Catalog.amsSources, onChanged: (v) { eg.timeModSource = v; editor.updatePitchEgParam(paramIndex: 0x10, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
              RotaryKnob(label: 'Attack', value: eg.timeModStart.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { eg.timeModStart = v.round(); editor.updatePitchEgParam(paramIndex: 0x11, value: eg.timeModStart); }),
              RotaryKnob(label: 'Decay', value: eg.timeModDecay.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { eg.timeModDecay = v.round(); editor.updatePitchEgParam(paramIndex: 0x12, value: eg.timeModDecay); }),
              RotaryKnob(label: 'Slope', value: eg.timeModSlope.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { eg.timeModSlope = v.round(); editor.updatePitchEgParam(paramIndex: 0x13, value: eg.timeModSlope); }),
            ],
          ),
        ],
      ),
    );

    final col2Stack = Column(
      children: [
        col2LevelMod,
        const SizedBox(height: 8),
        col2LevelMod2,
      ],
    );

    return LayoutBuilder(
      builder: (_, c) {
        if (c.maxWidth >= 900) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: col1Curve),
              const SizedBox(width: 6),
              Expanded(child: col2Stack),
              const SizedBox(width: 6),
              Expanded(child: col3TimeReset),
            ],
          );
        }
        if (c.maxWidth >= 600) {
          return Column(
            children: [
              col1Curve,
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: col2Stack),
                  const SizedBox(width: 6),
                  Expanded(child: col3TimeReset),
                ],
              ),
            ],
          );
        }
        return Column(
          children: [
            col1Curve,
            col2Stack,
            col3TimeReset,
          ],
        );
      },
    );
  }
}

class _Drop extends StatelessWidget {
  final String label;
  final String value;
  final List<String> items;
  final ValueChanged<String> onChanged;
  const _Drop({required this.label, required this.value, required this.items, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final safe = items.contains(value) ? value : items.first;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0E16),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: const Color(0xFF28354E)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$label: ', style: const TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.bold)),
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: safe,
                isDense: true,
                dropdownColor: const Color(0xFF151D2C),
                items: items.map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontSize: 10.5)))).toList(),
                onChanged: (v) {
                  if (v != null) onChanged(v);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

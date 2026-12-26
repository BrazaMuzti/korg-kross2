import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/kross2/kross2_effects_catalog.dart';
import '../../core/kross2/kross2_menu_mapper.dart';
import '../../core/kross2/kross2_protocol.dart';
import '../../state/kross2_editor_state.dart';
import '../widgets/collapsible_panel.dart';
import '../widgets/knobs_and_graphs.dart';

// =============================================================================
// PAGE D: FILTER (Main Overview + Filter 1 [4 Sub-Tabs] + Filter 2 [4 Sub-Tabs])
// =============================================================================

class FilterPage extends StatelessWidget {
  const FilterPage({super.key});

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();

    return IndexedStack(
      index: editor.subTabIndexFor(EditorPageId.filter),
      children: [
        // D1. Main
        _DualOscFilterColumns(
          osc1Child: _FilterOverviewCard(editor: editor, section: editor.filter1, accent: const Color(0xFF00E5FF)),
          osc2Child: _FilterOverviewCard(editor: editor, section: editor.filter2, accent: const Color(0xFF7C4DFF)),
        ),
        // D2. Filter
        _DualOscFilterColumns(
          osc1Child: _FilterSubTabMain(editor: editor, section: editor.filter1, accent: const Color(0xFF00E5FF)),
          osc2Child: _FilterSubTabMain(editor: editor, section: editor.filter2, accent: const Color(0xFF7C4DFF)),
        ),
        // D3. Modulation
        _DualOscFilterColumns(
          osc1Child: _FilterSubTabModulation(editor: editor, section: editor.filter1, accent: const Color(0xFF00E5FF)),
          osc2Child: _FilterSubTabModulation(editor: editor, section: editor.filter2, accent: const Color(0xFF7C4DFF)),
        ),
        // D4. LFO Mod.
        _DualOscFilterColumns(
          osc1Child: _FilterSubTabLfoMod(editor: editor, section: editor.filter1, accent: const Color(0xFF00E5FF)),
          osc2Child: _FilterSubTabLfoMod(editor: editor, section: editor.filter2, accent: const Color(0xFF7C4DFF)),
        ),
        // D5. EG
        _DualOscFilterColumns(
          osc1Child: _FilterSubTabEg(editor: editor, section: editor.filter1, accent: const Color(0xFF00E5FF)),
          osc2Child: _FilterSubTabEg(editor: editor, section: editor.filter2, accent: const Color(0xFF7C4DFF)),
        ),
      ],
    );
  }
}

/// Tata letak 2 kolom berdampingan: OSC1 (Filter 1) di kiri & OSC2 (Filter 2) di kanan dengan VerticalDivider.
class _DualOscFilterColumns extends StatelessWidget {
  final Widget osc1Child;
  final Widget osc2Child;
  const _DualOscFilterColumns({required this.osc1Child, required this.osc2Child});

  Widget _oscHeader(String label, Color color) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _oscHeader('OSC1 · Filter 1 (03 00 08 / 09 / 0A / 0B)', const Color(0xFF00E5FF)),
        osc1Child,
      ],
    );
    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _oscHeader('OSC2 · Filter 2 (03 00 18 / 19 / 1A / 1B)', const Color(0xFF7C4DFF)),
        osc2Child,
      ],
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(8),
      child: LayoutBuilder(
        builder: (_, c) {
          if (c.maxWidth >= 600) {
            return IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: left),
                  const VerticalDivider(width: 16, thickness: 1, color: Color(0xFF232F46)),
                  Expanded(child: right),
                ],
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              left,
              const Divider(height: 20, color: Color(0xFF232F46)),
              right,
            ],
          );
        },
      ),
    );
  }
}

class _FilterOverviewCard extends StatelessWidget {
  final Kross2EditorState editor;
  final FilterSectionState section;
  final Color accent;
  const _FilterOverviewCard({
    required this.editor,
    required this.section,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final n = section.filterNumber;
    final bEnabled = Kross2MenuMapper.isFilterBEnabled(section.routing);

    return CollapsiblePanel(
      panelId: 'd_overview_f$n',
      title: 'Filter $n Overview (${n == 2 ? "03 00 12 00" : "03 00 02 00"})',
      icon: Icons.filter_alt,
      accentColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Drop(
            label: 'Routing',
            value: section.routing,
            items: Kross2Catalog.filterRoutings,
            onChanged: (v) => editor.commitFilterRouting(filterNumber: n, routing: v),
          ),
          const SizedBox(height: 8),
          const Text(
            'Filter EG (S · A · B · S · R)',
            style: TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          AdsrEnvelopeGraph(
            eg: section.eg,
            height: 92,
            color: accent,
            interactive: true,
            onChanged: () => editor.commitFilterEg(
              filterNumber: n,
              paramIndex: 0x01,
              value: section.eg.attackTime,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _OverviewFilterFcBox(
                  label: 'Filter A',
                  unit: section.filterA,
                  color: accent,
                  enabled: true,
                  onTypeChanged: (v) {
                    section.filterA.type = v;
                    editor.commitFilterUnit(
                      filterNumber: n,
                      paramIndex: 0x00,
                      value: Kross2Catalog.filterTypes.indexOf(v),
                      realtime: false,
                    );
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _OverviewFilterFcBox(
                  label: bEnabled ? 'Filter B' : 'Filter B (Disabled)',
                  unit: section.filterB,
                  color: const Color(0xFFFFC107),
                  enabled: bEnabled,
                  onTypeChanged: (v) {
                    section.filterB.type = v;
                    editor.commitFilterUnit(
                      filterNumber: n,
                      isFilterB: true,
                      paramIndex: 0x00,
                      value: Kross2Catalog.filterTypes.indexOf(v),
                      realtime: false,
                    );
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

class _OverviewFilterFcBox extends StatelessWidget {
  final String label;
  final FilterUnitState unit;
  final Color color;
  final bool enabled;
  final ValueChanged<String> onTypeChanged;

  const _OverviewFilterFcBox({
    required this.label,
    required this.unit,
    required this.color,
    required this.enabled,
    required this.onTypeChanged,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !enabled,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.42,
        child: Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: const Color(0xFF0A0E16),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color, width: 0.7),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w900)),
              const SizedBox(height: 3),
              SizedBox(
                width: double.infinity,
                child: _Drop(
                  label: 'Type',
                  value: unit.type,
                  items: Kross2Catalog.filterTypes,
                  onChanged: onTypeChanged,
                ),
              ),
              const SizedBox(height: 5),
              FilterCurveGraph(
                filterType: unit.type,
                frequency: unit.frequency,
                resonance: unit.resonance,
                height: 52,
                color: color,
              ),
              const SizedBox(height: 2),
              Text(
                'Fc: ${unit.frequency.toString().padLeft(2, '0')} · Res: ${unit.resonance.toString().padLeft(2, '0')}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 9.5, color: Colors.white60, fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sub-tab 1: `Filter1` / `Filter2` (Filter A & Filter B berdampingan).
class _FilterSubTabMain extends StatelessWidget {
  final Kross2EditorState editor;
  final FilterSectionState section;
  final Color accent;
  const _FilterSubTabMain({required this.editor, required this.section, required this.accent});

  @override
  Widget build(BuildContext context) {
    final n = section.filterNumber;
    final bEnabled = Kross2MenuMapper.isFilterBEnabled(section.routing);
    final panelA = _buildFilterPanel(
      title: 'Filter ${n}A',
      unit: section.filterA,
      color: accent,
      enabled: true,
      idxBase: 0x10,
    );
    final panelB = _buildFilterPanel(
      title: bEnabled ? 'Filter ${n}B' : 'Filter ${n}B (Disabled · ${section.routing})',
      unit: section.filterB,
      color: const Color(0xFFFFC107),
      enabled: bEnabled,
      idxBase: 0x20,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Drop(
                label: 'Routing',
                value: section.routing,
                items: Kross2Catalog.filterRoutings,
                onChanged: (v) => editor.commitFilterRouting(filterNumber: n, routing: v),
              ),
              Text(
                bEnabled ? 'Filter A & Filter B Aktif' : 'Mode ${section.routing}: Filter B Nonaktif',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: bEnabled ? const Color(0xFF00E676) : Colors.white54),
              ),
            ],
          ),
        ),
        panelA,
        const SizedBox(height: 8),
        panelB,
      ],
    );
  }

  Widget _buildFilterPanel({
    required String title,
    required FilterUnitState unit,
    required Color color,
    required bool enabled,
    required int idxBase,
  }) {
    final n = section.filterNumber;
    final isB = idxBase == 0x20;
    final outKnobLabel = isB ? 'OSC$n Out, High Pass' : 'OSC$n Out, Low Pass';
    return IgnorePointer(
      ignoring: !enabled,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.42,
        child: CollapsiblePanel(
          panelId: 'd_f${n}_${idxBase}_panel',
          title: title,
          icon: Icons.tune,
          accentColor: color,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Filter', style: TextStyle(fontSize: 10.5, color: Colors.white60, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(unit.bypass ? 'Bypass: ON' : 'Bypass: OFF', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: unit.bypass ? Colors.black : Colors.white70)),
                    selected: unit.bypass,
                    selectedColor: const Color(0xFFFF5252),
                    backgroundColor: const Color(0xFF1A2233),
                    onSelected: (v) {
                      unit.bypass = v;
                      editor.commitFilterUnit(filterNumber: n, isFilterB: isB, paramIndex: 0x01, value: v ? 1 : 0, realtime: false);
                    },
                  ),
                  _Drop(
                    label: 'Type',
                    value: unit.type,
                    items: Kross2Catalog.filterTypes,
                    onChanged: (v) {
                      unit.type = v;
                      editor.commitFilterUnit(filterNumber: n, isFilterB: isB, paramIndex: 0x00, value: Kross2Catalog.filterTypes.indexOf(v), realtime: false);
                    },
                  ),
                  RotaryKnob(label: 'Frequency', value: unit.frequency.toDouble(), max: 99, size: 42, accentColor: color, onChanged: (v) { unit.frequency = v.round(); editor.commitFilterUnit(filterNumber: n, isFilterB: isB, paramIndex: 0x06, value: unit.frequency); }),
                  RotaryKnob(label: 'Input Trim', value: unit.trim.toDouble(), max: 99, size: 42, accentColor: color, onChanged: (v) { unit.trim = v.round(); editor.commitFilterUnit(filterNumber: n, isFilterB: isB, paramIndex: 0x02, value: unit.trim); }),
                ],
              ),
              const Divider(height: 14),
              const Text('Resonance', style: TextStyle(fontSize: 10.5, color: Colors.white60, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  RotaryKnob(label: 'Level', value: unit.resonance.toDouble(), max: 99, size: 42, accentColor: color, onChanged: (v) { unit.resonance = v.round(); editor.commitFilterUnit(filterNumber: n, isFilterB: isB, paramIndex: 0x07, value: unit.resonance); }),
                  _Drop(label: 'AMS Source', value: unit.amsSource, items: Kross2Catalog.amsSources, onChanged: (v) { unit.amsSource = v; editor.commitFilterUnit(filterNumber: n, isFilterB: isB, paramIndex: 0x08, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
                  RotaryKnob(label: 'AMS Int', value: unit.amsIntensity.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 42, accentColor: color, onChanged: (v) { unit.amsIntensity = v.round(); editor.commitFilterUnit(filterNumber: n, isFilterB: isB, paramIndex: 0x09, value: unit.amsIntensity); }),
                ],
              ),
              const Divider(height: 14),
              const Text('Output', style: TextStyle(fontSize: 10.5, color: Colors.white60, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  RotaryKnob(label: outKnobLabel, value: unit.outputLevel.toDouble(), max: 99, size: 42, accentColor: color, onChanged: (v) { unit.outputLevel = v.round(); editor.commitFilterUnit(filterNumber: n, isFilterB: isB, paramIndex: 0x03, value: unit.outputLevel); }),
                  _Drop(label: 'AMS Source', value: unit.outAmsSource, items: Kross2Catalog.amsSources, onChanged: (v) { unit.outAmsSource = v; editor.commitFilterUnit(filterNumber: n, isFilterB: isB, paramIndex: 0x04, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
                  RotaryKnob(label: 'AMS Int', value: unit.outAmsIntensity.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 42, accentColor: color, onChanged: (v) { unit.outAmsIntensity = v.round(); editor.commitFilterUnit(filterNumber: n, isFilterB: isB, paramIndex: 0x05, value: unit.outAmsIntensity); }),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sub-tab 2: `Filter1 Modulation` / `Filter2 Modulation` (Keyboard Track, Filter EG, Filter Modulation).
class _FilterSubTabModulation extends StatelessWidget {
  final Kross2EditorState editor;
  final FilterSectionState section;
  final Color accent;
  const _FilterSubTabModulation({required this.editor, required this.section, required this.accent});

  @override
  Widget build(BuildContext context) {
    final n = section.filterNumber;
    final bEnabled = Kross2MenuMapper.isFilterBEnabled(section.routing);
    final kt = section.keyboardTrack;

    final ktCard = CollapsiblePanel(
      panelId: 'd_f${n}_keytrk',
      title: 'a. Keyboard Track (Break Key · Intensity · Ramp)',
      icon: Icons.piano,
      accentColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _KeyboardTrackCurveGraph(kt: kt, accent: accent),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RotaryKnob(label: 'Low Key', value: kt.lowKey.toDouble(), min: 0, max: kt.centerKey.toDouble(), size: 42, accentColor: accent, valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()), onChanged: (v) { kt.setLowKey(v.round()); editor.commitFilterKeyTrack(filterNumber: n, paramIndex: 0x00, value: kt.lowKey); }),
              RotaryKnob(label: 'Center Key', value: kt.centerKey.toDouble(), min: kt.lowKey.toDouble(), max: kt.highKey.toDouble(), size: 42, accentColor: const Color(0xFFFFC107), valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()), onChanged: (v) { kt.setCenterKey(v.round()); editor.commitFilterKeyTrack(filterNumber: n, paramIndex: 0x01, value: kt.centerKey); }),
              RotaryKnob(label: 'High Key', value: kt.highKey.toDouble(), min: kt.centerKey.toDouble(), max: 127, size: 42, accentColor: accent, valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()), onChanged: (v) { kt.setHighKey(v.round()); editor.commitFilterKeyTrack(filterNumber: n, paramIndex: 0x02, value: kt.highKey); }),
              RotaryKnob(label: 'Int to A', value: kt.intensityToA.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 42, accentColor: accent, onChanged: (v) { kt.intensityToA = v.round(); editor.commitFilterUnit(filterNumber: n, isFilterB: false, paramIndex: 0x0A, value: kt.intensityToA); }),
              Opacity(
                opacity: bEnabled ? 1.0 : 0.4,
                child: IgnorePointer(
                  ignoring: !bEnabled,
                  child: RotaryKnob(label: 'Int to B', value: kt.intensityToB.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 42, accentColor: const Color(0xFFFFC107), onChanged: (v) { kt.intensityToB = v.round(); editor.commitFilterUnit(filterNumber: n, isFilterB: true, paramIndex: 0x0A, value: kt.intensityToB); }),
                ),
              ),
              RotaryKnob(label: 'Bot-Low', value: kt.bottomLow.toDouble(), min: -100, max: 100, defaultValue: 0, size: 42, valueFormatter: (v) => KeyboardTrackConfig.formatRamp(v.round()), onChanged: (v) { kt.bottomLow = v.round(); editor.commitFilterKeyTrack(filterNumber: n, paramIndex: 0x03, value: kt.bottomLow); }),
              RotaryKnob(label: 'Low-Ctr', value: kt.lowCenter.toDouble(), min: -100, max: 100, defaultValue: 0, size: 42, valueFormatter: (v) => KeyboardTrackConfig.formatRamp(v.round()), onChanged: (v) { kt.lowCenter = v.round(); editor.commitFilterKeyTrack(filterNumber: n, paramIndex: 0x04, value: kt.lowCenter); }),
              RotaryKnob(label: 'Ctr-High', value: kt.centerHigh.toDouble(), min: -100, max: 100, defaultValue: 0, size: 42, valueFormatter: (v) => KeyboardTrackConfig.formatRamp(v.round()), onChanged: (v) { kt.centerHigh = v.round(); editor.commitFilterKeyTrack(filterNumber: n, paramIndex: 0x05, value: kt.centerHigh); }),
              RotaryKnob(label: 'High-Top', value: kt.highTop.toDouble(), min: -100, max: 100, defaultValue: 0, size: 42, valueFormatter: (v) => KeyboardTrackConfig.formatRamp(v.round()), onChanged: (v) { kt.highTop = v.round(); editor.commitFilterKeyTrack(filterNumber: n, paramIndex: 0x06, value: kt.highTop); }),
            ],
          ),
        ],
      ),
    );

    final egModCard = CollapsiblePanel(
      panelId: 'd_f${n}_egmod',
      title: 'b. Filter EG (Modulation)',
      icon: Icons.show_chart,
      accentColor: accent,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          RotaryKnob(label: 'Vel to A', value: section.velToA.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 42, accentColor: accent, onChanged: (v) { section.velToA = v.round(); editor.commitFilterUnit(filterNumber: n, paramIndex: 0x10, value: section.velToA); }),
          RotaryKnob(label: 'Int to A', value: section.intToA.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 42, accentColor: accent, onChanged: (v) { section.intToA = v.round(); editor.commitFilterUnit(filterNumber: n, paramIndex: 0x0F, value: section.intToA); }),
          Opacity(
            opacity: bEnabled ? 1.0 : 0.4,
            child: IgnorePointer(
              ignoring: !bEnabled,
              child: Wrap(
                spacing: 8,
                children: [
                  RotaryKnob(label: 'Vel to B', value: section.velToB.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 42, accentColor: const Color(0xFFFFC107), onChanged: (v) { section.velToB = v.round(); editor.commitFilterUnit(filterNumber: n, isFilterB: true, paramIndex: 0x10, value: section.velToB); }),
                  RotaryKnob(label: 'Int to B', value: section.intToB.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 42, accentColor: const Color(0xFFFFC107), onChanged: (v) { section.intToB = v.round(); editor.commitFilterUnit(filterNumber: n, isFilterB: true, paramIndex: 0x0F, value: section.intToB); }),
                ],
              ),
            ),
          ),
          _Drop(label: 'AMS Source', value: section.egAmsSource, items: Kross2Catalog.amsSources, onChanged: (v) { section.egAmsSource = v; editor.commitFilterCommon(filterNumber: n, paramIndex: 0x01, value: Kross2Catalog.amsSources.indexOf(v)); }),
          RotaryKnob(label: 'AMS Int A', value: section.egAmsIntToA.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 42, onChanged: (v) { section.egAmsIntToA = v.round(); editor.commitFilterUnit(filterNumber: n, isFilterB: false, paramIndex: 0x17, value: section.egAmsIntToA); }),
          Opacity(
            opacity: bEnabled ? 1.0 : 0.4,
            child: IgnorePointer(
              ignoring: !bEnabled,
              child: RotaryKnob(label: 'AMS Int B', value: section.egAmsIntToB.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 42, onChanged: (v) { section.egAmsIntToB = v.round(); editor.commitFilterUnit(filterNumber: n, isFilterB: true, paramIndex: 0x17, value: section.egAmsIntToB); }),
            ),
          ),
        ],
      ),
    );

    final filterModCard = CollapsiblePanel(
      panelId: 'd_f${n}_mod',
      title: 'c. Filter Modulation (Filter A & Filter B)',
      icon: Icons.tune,
      accentColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _filterModRow('Filter A', section.filterA, true, n, 0x50),
          const Divider(height: 12),
          _filterModRow(bEnabled ? 'Filter B' : 'Filter B (Disabled)', section.filterB, bEnabled, n, 0x54),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ktCard,
        const SizedBox(height: 8),
        egModCard,
        const SizedBox(height: 8),
        filterModCard,
      ],
    );
  }

  Widget _filterModRow(String label, FilterUnitState u, bool enabled, int filterNo, int baseIdx) {
    final isB = baseIdx != 0x50;
    return IgnorePointer(
      ignoring: !enabled,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.42,
        child: Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('$label:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: enabled ? accent : Colors.white54)),
            _Drop(label: 'AMS1', value: u.modAms1Source, items: Kross2Catalog.amsSources, onChanged: (v) { u.modAms1Source = v; editor.commitFilterUnit(filterNumber: filterNo, isFilterB: isB, paramIndex: 0x0B, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
            RotaryKnob(label: 'AMS1 Int', value: u.modAms1Intensity.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, onChanged: (v) { u.modAms1Intensity = v.round(); editor.commitFilterUnit(filterNumber: filterNo, isFilterB: isB, paramIndex: 0x0C, value: u.modAms1Intensity); }),
            _Drop(label: 'AMS2', value: u.modAms2Source, items: Kross2Catalog.amsSources, onChanged: (v) { u.modAms2Source = v; editor.commitFilterUnit(filterNumber: filterNo, isFilterB: isB, paramIndex: 0x0D, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
            RotaryKnob(label: 'AMS2 Int', value: u.modAms2Intensity.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, onChanged: (v) { u.modAms2Intensity = v.round(); editor.commitFilterUnit(filterNumber: filterNo, isFilterB: isB, paramIndex: 0x0E, value: u.modAms2Intensity); }),
          ],
        ),
      ),
    );
  }
}

class _KeyboardTrackCurveGraph extends StatelessWidget {
  final KeyboardTrackConfig kt;
  final Color accent;
  const _KeyboardTrackCurveGraph({required this.kt, required this.accent});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 54,
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFF0A0E16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF232F46)),
      ),
      child: CustomPaint(
        painter: _KeyboardTrackPainter(kt: kt, accent: accent),
      ),
    );
  }
}

class _KeyboardTrackPainter extends CustomPainter {
  final KeyboardTrackConfig kt;
  final Color accent;
  const _KeyboardTrackPainter({required this.kt, required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height * 0.5;
    final gridPaint = Paint()..color = Colors.white12..strokeWidth = 0.8;
    canvas.drawLine(Offset(0, midY), Offset(size.width, midY), gridPaint);

    final xLow = (kt.lowKey / 127.0) * size.width;
    final xCtr = (kt.centerKey / 127.0) * size.width;
    final xHigh = (kt.highKey / 127.0) * size.width;

    final yLow = midY - (kt.lowCenter / 100.0) * (size.height * 0.35);
    final yBot = yLow - (kt.bottomLow / 100.0) * (size.height * 0.25);
    final yHigh = midY - (kt.centerHigh / 100.0) * (size.height * 0.35);
    final yTop = yHigh - (kt.highTop / 100.0) * (size.height * 0.25);

    final path = Path()
      ..moveTo(0, yBot.clamp(4.0, size.height - 4.0))
      ..lineTo(xLow, yLow.clamp(4.0, size.height - 4.0))
      ..lineTo(xCtr, midY)
      ..lineTo(xHigh, yHigh.clamp(4.0, size.height - 4.0))
      ..lineTo(size.width, yTop.clamp(4.0, size.height - 4.0));

    canvas.drawPath(
      path,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
    for (final pt in [Offset(xLow, yLow.clamp(4.0, size.height - 4.0)), Offset(xCtr, midY), Offset(xHigh, yHigh.clamp(4.0, size.height - 4.0))]) {
      canvas.drawCircle(pt, 3.5, Paint()..color = const Color(0xFFFFC107));
    }
  }

  @override
  bool shouldRepaint(covariant _KeyboardTrackPainter old) => true;
}

/// Sub-tab 3: `Filter1 LFO Mod.` / `Filter2 LFO Mod.` (3 Panel Berdampingan: LFO1, LFO2, Common LFO).
class _FilterSubTabLfoMod extends StatelessWidget {
  final Kross2EditorState editor;
  final FilterSectionState section;
  final Color accent;
  const _FilterSubTabLfoMod({required this.editor, required this.section, required this.accent});

  @override
  Widget build(BuildContext context) {
    final n = section.filterNumber;
    final bEnabled = Kross2MenuMapper.isFilterBEnabled(section.routing);
    final p1 = _lfoModPanel(section.lfo1Mod, accent, bEnabled, n, 0);
    final p2 = _lfoModPanel(section.lfo2Mod, const Color(0xFF00E5FF), bEnabled, n, 1);
    final p3 = _lfoModPanel(section.commonLfoMod, const Color(0xFFFFC107), bEnabled, n, 2);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        p1,
        const SizedBox(height: 8),
        p2,
        const SizedBox(height: 8),
        p3,
      ],
    );
  }

  Widget _lfoModPanel(FilterLfoModConfig cfg, Color color, bool bEnabled, int filterNo, int lfoSlot) {
    return CollapsiblePanel(
      panelId: 'd_f${filterNo}_lfo_${cfg.label}',
      title: cfg.label,
      icon: Icons.waves,
      accentColor: color,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          RotaryKnob(label: 'Int to A', value: cfg.intToA.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, accentColor: color, onChanged: (v) { cfg.intToA = v.round(); editor.commitFilterUnit(filterNumber: filterNo, isFilterB: false, paramIndex: 0x11 + lfoSlot, value: cfg.intToA); }),
          RotaryKnob(label: 'JS-Y->A', value: cfg.jsYIntToA.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, accentColor: color, onChanged: (v) { cfg.jsYIntToA = v.round(); editor.commitFilterUnit(filterNumber: filterNo, isFilterB: false, paramIndex: 0x14 + lfoSlot, value: cfg.jsYIntToA); }),
          Opacity(
            opacity: bEnabled ? 1.0 : 0.4,
            child: IgnorePointer(
              ignoring: !bEnabled,
              child: Wrap(
                spacing: 8,
                children: [
                  RotaryKnob(label: 'Int to B', value: cfg.intToB.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, accentColor: const Color(0xFFFFC107), onChanged: (v) { cfg.intToB = v.round(); editor.commitFilterUnit(filterNumber: filterNo, isFilterB: true, paramIndex: 0x11 + lfoSlot, value: cfg.intToB); }),
                  RotaryKnob(label: 'JS-Y->B', value: cfg.jsYIntToB.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, accentColor: const Color(0xFFFFC107), onChanged: (v) { cfg.jsYIntToB = v.round(); editor.commitFilterUnit(filterNumber: filterNo, isFilterB: true, paramIndex: 0x14 + lfoSlot, value: cfg.jsYIntToB); }),
                ],
              ),
            ),
          ),
          _Drop(label: 'AMS Source', value: cfg.amsSource, items: Kross2Catalog.amsSources, onChanged: (v) { cfg.amsSource = v; editor.commitFilterCommon(filterNumber: filterNo, paramIndex: 0x02 + lfoSlot, value: Kross2Catalog.amsSources.indexOf(v)); }),
          RotaryKnob(label: 'AMS Int A', value: cfg.amsIntToA.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, onChanged: (v) { cfg.amsIntToA = v.round(); editor.commitFilterUnit(filterNumber: filterNo, isFilterB: false, paramIndex: 0x18 + lfoSlot, value: cfg.amsIntToA); }),
          Opacity(
            opacity: bEnabled ? 1.0 : 0.4,
            child: IgnorePointer(
              ignoring: !bEnabled,
              child: RotaryKnob(label: 'AMS Int B', value: cfg.amsIntToB.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, onChanged: (v) { cfg.amsIntToB = v.round(); editor.commitFilterUnit(filterNumber: filterNo, isFilterB: true, paramIndex: 0x18 + lfoSlot, value: cfg.amsIntToB); }),
            ),
          ),
        ],
      ),
    );
  }
}

/// Sub-tab 4: `Filter1 EG` / `Filter2 EG` (4 Panel: Envelope, Level Mod, Time Mod [AMS1..3], EG Reset).
class _FilterSubTabEg extends StatelessWidget {
  final Kross2EditorState editor;
  final FilterSectionState section;
  final Color accent;
  const _FilterSubTabEg({required this.editor, required this.section, required this.accent});

  static const List<String> _curveItems = ['0L', '1', '2', '3', '4', '5', '6', '7', '8', '9', '10'];

  @override
  Widget build(BuildContext context) {
    final n = section.filterNumber;
    final eg = section.eg;

    final envPanel = CollapsiblePanel(
      panelId: 'd_f${n}_eg_env',
      title: 'a. Envelope (Level · Time · Curve)',
      icon: Icons.show_chart,
      accentColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdsrEnvelopeGraph(
            eg: eg,
            height: 110,
            color: accent,
            interactive: true,
            onChanged: () => editor.commitFilterEg(filterNumber: n, paramIndex: 0x01, value: eg.attackTime),
          ),
          const SizedBox(height: 8),
          const Text('Level (Bipolar)', style: TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              RotaryKnob(label: 'Start', value: eg.startLevel.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, accentColor: accent, onChanged: (v) { eg.startLevel = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x00, value: eg.startLevel); }),
              RotaryKnob(label: 'Attack', value: eg.attackLevel.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, accentColor: accent, onChanged: (v) { eg.attackLevel = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x02, value: eg.attackLevel); }),
              RotaryKnob(label: 'Break', value: eg.breakLevel.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, accentColor: accent, onChanged: (v) { eg.breakLevel = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x04, value: eg.breakLevel); }),
              RotaryKnob(label: 'Sustain', value: eg.sustainLevel.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, accentColor: accent, onChanged: (v) { eg.sustainLevel = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x06, value: eg.sustainLevel); }),
              RotaryKnob(label: 'Release', value: eg.releaseLevel.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, accentColor: accent, onChanged: (v) { eg.releaseLevel = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x08, value: eg.releaseLevel); }),
            ],
          ),
          const Divider(height: 12),
          const Text('Time (00–99)', style: TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              RotaryKnob(label: 'Attack', value: eg.attackTime.toDouble(), max: 99, size: 40, accentColor: accent, onChanged: (v) { eg.attackTime = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x01, value: eg.attackTime); }),
              RotaryKnob(label: 'Decay', value: eg.decayTime.toDouble(), max: 99, size: 40, accentColor: accent, onChanged: (v) { eg.decayTime = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x03, value: eg.decayTime); }),
              RotaryKnob(label: 'Slope', value: eg.slopeTime.toDouble(), max: 99, size: 40, accentColor: accent, onChanged: (v) { eg.slopeTime = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x05, value: eg.slopeTime); }),
              RotaryKnob(label: 'Release', value: eg.releaseTime.toDouble(), max: 99, size: 40, accentColor: accent, onChanged: (v) { eg.releaseTime = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x07, value: eg.releaseTime); }),
            ],
          ),
          const Divider(height: 12),
          const Text('Curve (0L · 1–10)', style: TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _Drop(label: 'Attack', value: _curveItems[eg.attackCurve.clamp(0, 10)], items: _curveItems, onChanged: (v) { eg.attackCurve = _curveItems.indexOf(v); editor.commitFilterEg(filterNumber: n, paramIndex: 0x1E, value: eg.attackCurve, realtime: false); }),
              _Drop(label: 'Decay', value: _curveItems[eg.decayCurve.clamp(0, 10)], items: _curveItems, onChanged: (v) { eg.decayCurve = _curveItems.indexOf(v); editor.commitFilterEg(filterNumber: n, paramIndex: 0x1F, value: eg.decayCurve, realtime: false); }),
              _Drop(label: 'Slope', value: _curveItems[eg.slopeCurve.clamp(0, 10)], items: _curveItems, onChanged: (v) { eg.slopeCurve = _curveItems.indexOf(v); editor.commitFilterEg(filterNumber: n, paramIndex: 0x20, value: eg.slopeCurve, realtime: false); }),
              _Drop(label: 'Release', value: _curveItems[eg.releaseCurve.clamp(0, 10)], items: _curveItems, onChanged: (v) { eg.releaseCurve = _curveItems.indexOf(v); editor.commitFilterEg(filterNumber: n, paramIndex: 0x21, value: eg.releaseCurve, realtime: false); }),
            ],
          ),
        ],
      ),
    );

    final lvlModPanel = CollapsiblePanel(
      panelId: 'd_f${n}_eg_lvlmod',
      title: 'b. Level Modulation',
      icon: Icons.tune,
      accentColor: const Color(0xFF00E676),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _Drop(label: 'AMS Source', value: eg.levelModSource, items: Kross2Catalog.amsSources, onChanged: (v) { eg.levelModSource = v; editor.commitFilterEg(filterNumber: n, paramIndex: 0x09, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
          RotaryKnob(label: 'Start', value: eg.levelModStart.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, onChanged: (v) { eg.levelModStart = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x0A, value: eg.levelModStart); }),
          RotaryKnob(label: 'Attack', value: eg.levelModAttack.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, onChanged: (v) { eg.levelModAttack = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x0B, value: eg.levelModAttack); }),
          RotaryKnob(label: 'Break', value: eg.levelModBreak.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 40, onChanged: (v) { eg.levelModBreak = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x0C, value: eg.levelModBreak); }),
        ],
      ),
    );

    final timeModPanel = CollapsiblePanel(
      panelId: 'd_f${n}_eg_timemod',
      title: 'c. Time Modulation (AMS1 · AMS2 · AMS3)',
      icon: Icons.timer,
      accentColor: const Color(0xFFFFC107),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Drop(label: 'AMS1', value: eg.timeModSource, items: Kross2Catalog.amsSources, onChanged: (v) { eg.timeModSource = v; editor.commitFilterEg(filterNumber: n, paramIndex: 0x0D, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
              RotaryKnob(label: 'Attack', value: eg.timeModStart.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.timeModStart = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x0E, value: eg.timeModStart); }),
              RotaryKnob(label: 'Decay', value: eg.timeModDecay.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.timeModDecay = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x0F, value: eg.timeModDecay); }),
              RotaryKnob(label: 'Slope', value: eg.timeModSlope.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.timeModSlope = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x10, value: eg.timeModSlope); }),
              RotaryKnob(label: 'Release', value: eg.timeModRelease.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.timeModRelease = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x11, value: eg.timeModRelease); }),
            ],
          ),
          const Divider(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Drop(label: 'AMS2', value: eg.timeMod2Source, items: Kross2Catalog.amsSources, onChanged: (v) { eg.timeMod2Source = v; editor.commitFilterEg(filterNumber: n, paramIndex: 0x12, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
              RotaryKnob(label: 'Attack', value: eg.timeMod2Attack.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.timeMod2Attack = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x13, value: eg.timeMod2Attack); }),
              RotaryKnob(label: 'Decay', value: eg.timeMod2Decay.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.timeMod2Decay = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x14, value: eg.timeMod2Decay); }),
              RotaryKnob(label: 'Slope', value: eg.timeMod2Slope.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.timeMod2Slope = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x15, value: eg.timeMod2Slope); }),
              RotaryKnob(label: 'Release', value: eg.timeMod2Release.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.timeMod2Release = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x16, value: eg.timeMod2Release); }),
            ],
          ),
          const Divider(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Drop(label: 'AMS3', value: eg.timeMod3Source, items: Kross2Catalog.amsSources, onChanged: (v) { eg.timeMod3Source = v; editor.commitFilterEg(filterNumber: n, paramIndex: 0x17, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
              RotaryKnob(label: 'Attack', value: eg.timeMod3Attack.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.timeMod3Attack = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x18, value: eg.timeMod3Attack); }),
              RotaryKnob(label: 'Decay', value: eg.timeMod3Decay.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.timeMod3Decay = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x19, value: eg.timeMod3Decay); }),
              RotaryKnob(label: 'Slope', value: eg.timeMod3Slope.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.timeMod3Slope = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x1A, value: eg.timeMod3Slope); }),
              RotaryKnob(label: 'Release', value: eg.timeMod3Release.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.timeMod3Release = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x1B, value: eg.timeMod3Release); }),
            ],
          ),
        ],
      ),
    );

    final resetPanel = CollapsiblePanel(
      panelId: 'd_f${n}_eg_reset',
      title: 'd. EG Reset',
      icon: Icons.restart_alt,
      accentColor: const Color(0xFFFF5252),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _Drop(label: 'AMS Source', value: eg.egResetAms, items: Kross2Catalog.amsSources, onChanged: (v) { eg.egResetAms = v; editor.commitFilterEg(filterNumber: n, paramIndex: 0x1C, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
          RotaryKnob(label: 'Threshold', value: eg.egResetThreshold.toDouble(), min: -99, max: 99, defaultValue: 0, markerValue: 0, size: 42, accentColor: const Color(0xFFFF5252), onChanged: (v) { eg.egResetThreshold = v.round(); editor.commitFilterEg(filterNumber: n, paramIndex: 0x1D, value: eg.egResetThreshold); }),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        envPanel,
        const SizedBox(height: 8),
        lvlModPanel,
        const SizedBox(height: 8),
        timeModPanel,
        const SizedBox(height: 8),
        resetPanel,
      ],
    );
  }
}

// =============================================================================
// PAGE E: AMP (Persistent Interactive Header + 2-Kolom Split Amp 1 | Amp 2)
// =============================================================================

class AmpPage extends StatelessWidget {
  const AmpPage({super.key});

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();

    return ListView(
      padding: const EdgeInsets.all(6),
      children: [
        // Persistent Header: Grafik Interaktif Amp 1 & Amp 2 + Level, Pan (RND/L000..R127), Pan AMS, Use Drum Kit
        CollapsiblePanel(
          panelId: 'e_persistent_header',
          title: 'AMP 1 & AMP 2 — INTERACTIVE EG & LEVEL / PAN HEADER',
          icon: Icons.volume_up,
          accentColor: const Color(0xFF00E676),
          contentPadding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
          child: LayoutBuilder(
            builder: (ctx, c) {
              final h1 = _AmpHeaderCard(editor: editor, amp: editor.amp1, color: const Color(0xFF00E676));
              final h2 = _AmpHeaderCard(editor: editor, amp: editor.amp2, color: const Color(0xFFFFC107));
              if (c.maxWidth >= 600) {
                return Row(children: [Expanded(child: h1), const SizedBox(width: 6), Expanded(child: h2)]);
              }
              return Column(children: [h1, const SizedBox(height: 5), h2]);
            },
          ),
        ),
        // 2-Kolom Split (Amp 1 [Mod + EG] | Amp 2 [Mod + EG]) dalam satu alur scroll tanpa bentrok
        LayoutBuilder(
          builder: (ctx, c) {
            final col1 = _AmpColumn(editor: editor, amp: editor.amp1, accent: const Color(0xFF00E676));
            final col2 = _AmpColumn(editor: editor, amp: editor.amp2, accent: const Color(0xFFFFC107));
            if (c.maxWidth >= 720) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: col1),
                  const SizedBox(width: 6),
                  Expanded(child: col2),
                ],
              );
            }
            return editor.subTabIndexFor(EditorPageId.amp) == 0 ? col1 : col2;
          },
        ),
      ],
    );
  }
}

class _AmpHeaderCard extends StatelessWidget {
  final Kross2EditorState editor;
  final AmpSectionState amp;
  final Color color;

  const _AmpHeaderCard({required this.editor, required this.amp, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0E16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color, width: 0.7),
      ),
      child: Column(
        children: [
          AdsrEnvelopeGraph(
            eg: amp.eg,
            height: 54,
            color: color,
            interactive: true,
            onChanged: () => editor.commitAmpEg(ampNumber: amp.ampNumber, paramIndex: 0x01, value: amp.eg.attackTime),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RotaryKnob(
                label: 'Lvl',
                value: amp.level.toDouble(),
                size: 38,
                accentColor: color,
                onChanged: (v) {
                  amp.level = v.round();
                  editor.commitAmpMod(ampNumber: amp.ampNumber, paramIndex: 0x00, value: amp.level);
                },
              ),
              RotaryKnob(
                label: 'Pan',
                value: amp.pan.toDouble(),
                min: -1,
                max: 127,
                defaultValue: 64,
                size: 38,
                accentColor: color,
                valueFormatter: (_) => amp.formattedPan,
                onChanged: (v) {
                  amp.pan = v.round();
                  editor.commitAmpPan(ampNumber: amp.ampNumber, paramIndex: 0x00, value: amp.pan.clamp(0, 127));
                },
              ),
              _Drop(
                label: 'Pan AMS',
                value: amp.panAmsSource,
                items: Kross2Catalog.amsSources,
                onChanged: (v) {
                  amp.panAmsSource = v;
                  editor.commitAmpPan(ampNumber: amp.ampNumber, paramIndex: 0x01, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
                },
              ),
              RotaryKnob(
                label: 'Pan Int',
                value: amp.panAmsIntensity.toDouble(),
                min: -99,
                max: 99,
                defaultValue: 0,
                size: 38,
                onChanged: (v) {
                  amp.panAmsIntensity = v.round();
                  editor.commitAmpPan(ampNumber: amp.ampNumber, paramIndex: 0x02, value: amp.panAmsIntensity);
                },
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                label: const Text('Use DrumKit', style: TextStyle(fontSize: 9.5)),
                selected: amp.useDrumKitSetting,
                onSelected: (v) {
                  amp.useDrumKitSetting = v;
                  editor.commitAmpPan(ampNumber: amp.ampNumber, paramIndex: 0x05, value: v ? 1 : 0, realtime: false);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AmpColumn extends StatelessWidget {
  final Kross2EditorState editor;
  final AmpSectionState amp;
  final Color accent;

  const _AmpColumn({required this.editor, required this.amp, required this.accent});

  @override
  Widget build(BuildContext context) {
    final n = amp.ampNumber;
    return Column(
      children: [
        // 1. Keyboard Track (Low/Center/High + 4 Ramps)
        _KeyboardTrackCard(
          panelId: 'e_a${n}_keytrk',
          title: 'Amp $n — Keyboard Track (Break Key & Ramp)',
          accent: accent,
          kt: amp.keyboardTrack,
          onCommitParam: (paramIndex, value) => editor.commitAmpKeyTrack(
            ampNumber: n,
            paramIndex: paramIndex,
            value: value,
          ),
        ),
        // 2. Amp Modulation (Vel/AMS, LFO1, LFO2)
        CollapsiblePanel(
          panelId: 'e_a${n}_mod',
          title: 'Amp $n — Amp Modulation (Vel/AMS · LFO1 · LFO2)',
          icon: Icons.tune,
          accentColor: accent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  RotaryKnob(label: 'Vel Int', value: amp.velInt.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, accentColor: accent, onChanged: (v) { amp.velInt = v.round(); editor.commitAmpMod(ampNumber: n, paramIndex: 0x01, value: amp.velInt); }),
                  _Drop(label: 'AMS', value: amp.modSource, items: Kross2Catalog.amsSources, onChanged: (v) { amp.modSource = v; editor.commitAmpMod(ampNumber: n, paramIndex: 0x02, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
                  RotaryKnob(label: 'AMS Int', value: amp.modInt.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { amp.modInt = v.round(); editor.commitAmpMod(ampNumber: n, paramIndex: 0x03, value: amp.modInt); }),
                ],
              ),
              const Divider(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('LFO1:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFFFFC107))),
                  RotaryKnob(label: 'Int', value: amp.lfo1Int.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, accentColor: const Color(0xFFFFC107), onChanged: (v) { amp.lfo1Int = v.round(); editor.commitAmpMod(ampNumber: n, paramIndex: 0x04, value: amp.lfo1Int); }),
                  _Drop(label: 'AMS', value: amp.lfo1AmsSource, items: Kross2Catalog.amsSources, onChanged: (v) { amp.lfo1AmsSource = v; editor.commitAmpMod(ampNumber: n, paramIndex: 0x06, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
                  RotaryKnob(label: 'AMS Int', value: amp.lfo1AmsInt.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { amp.lfo1AmsInt = v.round(); editor.commitAmpMod(ampNumber: n, paramIndex: 0x07, value: amp.lfo1AmsInt); }),
                ],
              ),
              const Divider(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('LFO2:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF))),
                  RotaryKnob(label: 'Int', value: amp.lfo2Int.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, accentColor: const Color(0xFF00E5FF), onChanged: (v) { amp.lfo2Int = v.round(); editor.commitAmpMod(ampNumber: n, paramIndex: 0x05, value: amp.lfo2Int); }),
                  _Drop(label: 'AMS', value: amp.lfo2AmsSource, items: Kross2Catalog.amsSources, onChanged: (v) { amp.lfo2AmsSource = v; editor.commitAmpMod(ampNumber: n, paramIndex: 0x08, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
                  RotaryKnob(label: 'AMS Int', value: amp.lfo2AmsInt.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { amp.lfo2AmsInt = v.round(); editor.commitAmpMod(ampNumber: n, paramIndex: 0x09, value: amp.lfo2AmsInt); }),
                ],
              ),
            ],
          ),
        ),
        // 3. Amp EG + Level Mod + Time Mod AMS1, AMS2, AMS3 + EG Reset
        _FullEnvelopeCard(
          panelId: 'e_a${n}_eg',
          title: 'Amp $n — Amp EG (Envelope, Curve 0–10, Level Mod, Time Mod AMS1–3)',
          editor: editor,
          eg: amp.eg,
          color: accent,
          ampNumber: n,
          ampTimeModAms: amp.timeModAms,
        ),
      ],
    );
  }
}

// =============================================================================
// PAGE F: LFO (5 Mini Waveforms Header + 5 Tab Identik Lengkap)
// =============================================================================

class LfoPage extends StatelessWidget {
  const LfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final units = [
      editor.osc1Lfo1,
      editor.osc1Lfo2,
      editor.osc2Lfo1,
      editor.osc2Lfo2,
      editor.commonLfo,
    ];

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: CollapsiblePanel(
            panelId: 'f_persistent_header',
            title: 'LFO OVERVIEW (OSC1 LFO1/2 · OSC2 LFO1/2 · Common LFO)',
            icon: Icons.waves,
            accentColor: const Color(0xFFFFC107),
            contentPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(
              children: units.map((u) {
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Column(
                      children: [
                        Text(u.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9, color: Colors.white70)),
                        const SizedBox(height: 2),
                        LfoWaveformGraph(
                          waveform: u.waveform,
                          frequency: u.frequency,
                          shape: u.shape,
                          startPhase: u.randomPhase ? 0 : u.startPhase,
                          height: 36,
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: editor.subTabIndexFor(EditorPageId.lfo),
            children: units.asMap().entries.map((e) => _LfoFullEditorTab(editor: editor, unit: e.value, idx: e.key)).toList(),
          ),
        ),
      ],
    );
  }
}

class _LfoFullEditorTab extends StatelessWidget {
  final Kross2EditorState editor;
  final LfoUnitState unit;
  final int idx;
  const _LfoFullEditorTab({required this.editor, required this.unit, required this.idx});

  @override
  Widget build(BuildContext context) {
    final isCommon = idx == 4;
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        // 1. Oscillator / Waveform Setup dengan Live Shape Visualizer
        CollapsiblePanel(
          panelId: 'f_u${idx}_wave',
          title: isCommon
              ? '${unit.title} — Waveform, Frequency, Phase, Shape & Reset AMS (03 00 02 00)'
              : '${unit.title} — Waveform, Frequency, Phase, Shape, Fade & Delay',
          icon: Icons.waves,
          accentColor: const Color(0xFFFFC107),
          child: Column(
            children: [
              LfoWaveformGraph(
                waveform: unit.waveform,
                frequency: unit.frequency,
                shape: unit.shape,
                startPhase: unit.randomPhase ? 0 : unit.startPhase,
                height: 92,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Drop(
                    label: 'Waveform',
                    value: unit.waveform,
                    items: Kross2Catalog.lfoWaveforms,
                    onChanged: (v) {
                      unit.waveform = v;
                      editor.commitLfoParam(lfoSlot: idx, paramIndex: 0x00, value: Kross2Catalog.lfoWaveforms.indexOf(v), realtime: false);
                    },
                  ),
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(unit.stop ? 'Stop: ON' : 'Stop: OFF', style: const TextStyle(fontSize: 10)),
                    selected: unit.stop,
                    selectedColor: const Color(0xFFFF5252),
                    onSelected: (v) {
                      unit.stop = v;
                      editor.commitLfoParam(lfoSlot: idx, paramIndex: 0x01, value: v ? 1 : 0, realtime: false);
                    },
                  ),
                  if (!isCommon)
                    FilterChip(
                      visualDensity: VisualDensity.compact,
                      label: const Text('Key Sync', style: TextStyle(fontSize: 10)),
                      selected: unit.keySync,
                      onSelected: (v) {
                        unit.keySync = v;
                        editor.commitLfoParam(lfoSlot: idx, paramIndex: 0x02, value: v ? 1 : 0, realtime: false);
                      },
                    ),
                  RotaryKnob(label: 'Freq', value: unit.frequency.toDouble(), max: 99, size: 46, accentColor: const Color(0xFFFFC107), onChanged: (v) { unit.frequency = v.round(); editor.commitLfoParam(lfoSlot: idx, paramIndex: isCommon ? 0x02 : 0x03, value: unit.frequency); }),
                  RotaryKnob(
                    label: 'Phase',
                    value: unit.startPhase.toDouble(),
                    min: -180,
                    max: 180,
                    defaultValue: 0,
                    size: 46,
                    valueFormatter: (v) => unit.randomPhase ? 'RND' : '${v.round()}°',
                    onChanged: (v) {
                      unit.randomPhase = false;
                      unit.startPhase = v.round();
                      editor.commitLfoParam(lfoSlot: idx, paramIndex: isCommon ? 0x03 : 0x04, value: unit.startPhase);
                    },
                  ),
                  RotaryKnob(label: 'Shape', value: unit.shape.toDouble(), min: -99, max: 99, defaultValue: 0, size: 46, accentColor: const Color(0xFF00E5FF), onChanged: (v) { unit.shape = v.round(); editor.commitLfoParam(lfoSlot: idx, paramIndex: isCommon ? 0x04 : 0x05, value: unit.shape); }),
                  _Drop(label: 'Shape AMS', value: unit.shapeAmsSource, items: Kross2Catalog.amsSources, onChanged: (v) { unit.shapeAmsSource = v; editor.commitLfoParam(lfoSlot: idx, paramIndex: isCommon ? 0x05 : 0x06, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
                  RotaryKnob(label: 'Shape Int', value: unit.shapeAmsInt.toDouble(), min: -99, max: 99, defaultValue: 0, size: 44, onChanged: (v) { unit.shapeAmsInt = v.round(); editor.commitLfoParam(lfoSlot: idx, paramIndex: isCommon ? 0x06 : 0x07, value: unit.shapeAmsInt); }),
                  RotaryKnob(label: 'Offset', value: unit.offset.toDouble(), min: -99, max: 99, defaultValue: 0, size: 44, onChanged: (v) { unit.offset = v.round(); editor.commitLfoParam(lfoSlot: idx, paramIndex: isCommon ? 0x07 : 0x08, value: unit.offset); }),
                  if (isCommon)
                    _Drop(
                      label: 'Reset AMS',
                      value: unit.resetAmsSource,
                      items: Kross2Catalog.amsSources,
                      onChanged: (v) {
                        unit.resetAmsSource = v;
                        editor.commitLfoParam(lfoSlot: idx, paramIndex: 0x08, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
                      },
                    ),
                  if (!isCommon) ...[
                    RotaryKnob(label: 'Delay', value: unit.delay.toDouble(), max: 99, size: 44, onChanged: (v) { unit.delay = v.round(); editor.commitLfoParam(lfoSlot: idx, paramIndex: 0x09, value: unit.delay); }),
                    RotaryKnob(label: 'Fade', value: unit.fade.toDouble(), max: 99, size: 44, onChanged: (v) { unit.fade = v.round(); editor.commitLfoParam(lfoSlot: idx, paramIndex: 0x0A, value: unit.fade); }),
                  ],
                ],
              ),
            ],
          ),
        ),

        // 2. Frequency Modulation (AMS1 + IntMod, dan AMS2 untuk OSC1/2 LFO)
        CollapsiblePanel(
          panelId: 'f_u${idx}_fmod',
          title: isCommon
              ? '${unit.title} — Frequency Modulation (AMS1 + IntMod)'
              : '${unit.title} — Frequency Modulation (AMS1 + IntMod & AMS2)',
          icon: Icons.tune,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Drop(label: 'AMS1', value: unit.freqAms1Source, items: Kross2Catalog.amsSources, onChanged: (v) { unit.freqAms1Source = v; editor.commitLfoParam(lfoSlot: idx, paramIndex: isCommon ? 0x09 : 0x0B, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
                  RotaryKnob(label: 'Int1', value: unit.freqAms1Int.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { unit.freqAms1Int = v.round(); editor.commitLfoParam(lfoSlot: idx, paramIndex: isCommon ? 0x0A : 0x0C, value: unit.freqAms1Int); }),
                  _Drop(label: 'IntMod', value: unit.freqAms1IntModSource, items: Kross2Catalog.amsSources, onChanged: (v) { unit.freqAms1IntModSource = v; editor.commitLfoParam(lfoSlot: idx, paramIndex: isCommon ? 0x0B : 0x0D, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
                  RotaryKnob(label: 'IM Int', value: unit.freqAms1IntModInt.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { unit.freqAms1IntModInt = v.round(); editor.commitLfoParam(lfoSlot: idx, paramIndex: isCommon ? 0x0C : 0x0E, value: unit.freqAms1IntModInt); }),
                ],
              ),
              if (!isCommon) ...[
                const Divider(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _Drop(label: 'AMS2', value: unit.freqAms2Source, items: Kross2Catalog.amsSources, onChanged: (v) { unit.freqAms2Source = v; editor.commitLfoParam(lfoSlot: idx, paramIndex: 0x0F, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
                    RotaryKnob(label: 'Int2', value: unit.freqAms2Int.toDouble(), min: -99, max: 99, defaultValue: 0, size: 42, onChanged: (v) { unit.freqAms2Int = v.round(); editor.commitLfoParam(lfoSlot: idx, paramIndex: 0x10, value: unit.freqAms2Int); }),
                  ],
                ),
              ],
            ],
          ),
        ),

        // 3. Frequency MIDI / Tempo Sync (Base Note 1/1..1/32, Times 01..32)
        CollapsiblePanel(
          panelId: 'f_u${idx}_sync',
          title: '${unit.title} — Frequency MIDI / Tempo Sync',
          icon: Icons.sync,
          accentColor: const Color(0xFF00E5FF),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                label: Text(unit.midiSync ? 'MIDI Tempo Sync: ON' : 'MIDI Tempo Sync: OFF'),
                selected: unit.midiSync,
                selectedColor: const Color(0xFF00E5FF),
                onSelected: (v) { unit.midiSync = v; editor.commitLfoParam(lfoSlot: idx, paramIndex: isCommon ? 0x0D : 0x11, value: v ? 1 : 0, realtime: false); },
              ),
              _Drop(
                label: 'Base Note',
                value: unit.baseNote,
                items: Kross2Catalog.lfoBaseNotes,
                onChanged: (v) { unit.baseNote = v; editor.commitLfoParam(lfoSlot: idx, paramIndex: isCommon ? 0x0E : 0x12, value: Kross2Catalog.lfoBaseNotes.indexOf(v), realtime: false); },
              ),
              RotaryKnob(
                label: 'Times',
                value: unit.times.toDouble(),
                min: 1,
                max: 32,
                defaultValue: 1,
                size: 46,
                valueFormatter: (v) => v.round().toString().padLeft(2, '0'),
                onChanged: (v) { unit.times = v.round(); editor.commitLfoParam(lfoSlot: idx, paramIndex: isCommon ? 0x0F : 0x13, value: unit.times); },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// REUSABLE KEYBOARD TRACK CARD (Validasi Low <= Center <= High) & FULL ENVELOPE CARD
// =============================================================================

class _KeyboardTrackCard extends StatelessWidget {
  final String panelId;
  final String title;
  final Color accent;
  final KeyboardTrackConfig kt;
  final void Function(int paramIndex, int value) onCommitParam;

  const _KeyboardTrackCard({
    required this.panelId,
    required this.title,
    required this.accent,
    required this.kt,
    required this.onCommitParam,
  });

  @override
  Widget build(BuildContext context) {
    return CollapsiblePanel(
      panelId: panelId,
      title: title,
      icon: Icons.piano,
      accentColor: accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            children: [
              RotaryKnob(
                label: 'Low Key',
                value: kt.lowKey.toDouble(),
                min: 0,
                max: kt.centerKey.toDouble(),
                size: 44,
                accentColor: accent,
                valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()),
                onChanged: (v) { kt.setLowKey(v.round()); onCommitParam(0x00, kt.lowKey); },
              ),
              RotaryKnob(
                label: 'Center Key',
                value: kt.centerKey.toDouble(),
                min: kt.lowKey.toDouble(),
                max: kt.highKey.toDouble(),
                size: 44,
                accentColor: const Color(0xFFFFC107),
                valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()),
                onChanged: (v) { kt.setCenterKey(v.round()); onCommitParam(0x01, kt.centerKey); },
              ),
              RotaryKnob(
                label: 'High Key',
                value: kt.highKey.toDouble(),
                min: kt.centerKey.toDouble(),
                max: 127,
                size: 44,
                accentColor: accent,
                valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()),
                onChanged: (v) { kt.setHighKey(v.round()); onCommitParam(0x02, kt.highKey); },
              ),
            ],
          ),
          const Divider(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              RotaryKnob(label: 'Bot-Low', value: kt.bottomLow.toDouble(), min: -100, max: 100, defaultValue: 0, size: 42, valueFormatter: (v) => KeyboardTrackConfig.formatRamp(v.round()), onChanged: (v) { kt.bottomLow = v.round(); onCommitParam(0x03, kt.bottomLow); }),
              RotaryKnob(label: 'Low-Ctr', value: kt.lowCenter.toDouble(), min: -100, max: 100, defaultValue: 0, size: 42, valueFormatter: (v) => KeyboardTrackConfig.formatRamp(v.round()), onChanged: (v) { kt.lowCenter = v.round(); onCommitParam(0x04, kt.lowCenter); }),
              RotaryKnob(label: 'Ctr-Hi', value: kt.centerHigh.toDouble(), min: -100, max: 100, defaultValue: 0, size: 42, valueFormatter: (v) => KeyboardTrackConfig.formatRamp(v.round()), onChanged: (v) { kt.centerHigh = v.round(); onCommitParam(0x05, kt.centerHigh); }),
              RotaryKnob(label: 'Hi-Top', value: kt.highTop.toDouble(), min: -100, max: 100, defaultValue: 0, size: 42, valueFormatter: (v) => KeyboardTrackConfig.formatRamp(v.round()), onChanged: (v) { kt.highTop = v.round(); onCommitParam(0x06, kt.highTop); }),
            ],
          ),
        ],
      ),
    );
  }
}

class _FullEnvelopeCard extends StatelessWidget {
  final String panelId;
  final String title;
  final Kross2EditorState editor;
  final EnvelopeState eg;
  final Color color;
  final int ampNumber;
  final List<AmpTimeModAms>? ampTimeModAms;

  const _FullEnvelopeCard({
    required this.panelId,
    required this.title,
    required this.editor,
    required this.eg,
    required this.color,
    required this.ampNumber,
    this.ampTimeModAms,
  });

  @override
  Widget build(BuildContext context) {
    return CollapsiblePanel(
      panelId: panelId,
      title: title,
      icon: Icons.show_chart,
      accentColor: color,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdsrEnvelopeGraph(
            eg: eg,
            height: 108,
            color: color,
            interactive: true,
            onChanged: () => editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x01, value: eg.attackTime),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              RotaryKnob(label: 'Start', value: eg.startLevel.toDouble(), max: 99, size: 42, accentColor: color, onChanged: (v) { eg.startLevel = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x00, value: eg.startLevel); }),
              RotaryKnob(label: 'AtkTm', value: eg.attackTime.toDouble(), max: 99, size: 42, accentColor: color, onChanged: (v) { eg.attackTime = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x01, value: eg.attackTime); }),
              RotaryKnob(label: 'AtkLvl', value: eg.attackLevel.toDouble(), max: 99, size: 42, accentColor: color, onChanged: (v) { eg.attackLevel = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x02, value: eg.attackLevel); }),
              RotaryKnob(label: 'DcyTm', value: eg.decayTime.toDouble(), max: 99, size: 42, accentColor: color, onChanged: (v) { eg.decayTime = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x03, value: eg.decayTime); }),
              RotaryKnob(label: 'Break', value: eg.breakLevel.toDouble(), max: 99, size: 42, accentColor: color, onChanged: (v) { eg.breakLevel = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x04, value: eg.breakLevel); }),
              RotaryKnob(label: 'SlpTm', value: eg.slopeTime.toDouble(), max: 99, size: 42, accentColor: color, onChanged: (v) { eg.slopeTime = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x05, value: eg.slopeTime); }),
              RotaryKnob(label: 'Sustain', value: eg.sustainLevel.toDouble(), max: 99, size: 42, accentColor: color, onChanged: (v) { eg.sustainLevel = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x06, value: eg.sustainLevel); }),
              RotaryKnob(label: 'RelTm', value: eg.releaseTime.toDouble(), max: 99, size: 42, accentColor: color, onChanged: (v) { eg.releaseTime = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x07, value: eg.releaseTime); }),
            ],
          ),
          const SizedBox(height: 6),
          // Curves 0..10
          Wrap(
            spacing: 8,
            children: [
              RotaryKnob(label: 'AtkCrv', value: eg.attackCurve.toDouble(), max: 10, size: 38, accentColor: const Color(0xFFFFC107), valueFormatter: (v) => v.round() == 0 ? 'Lin' : 'C${v.round()}', onChanged: (v) { eg.attackCurve = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x1D, value: eg.attackCurve, realtime: false); }),
              RotaryKnob(label: 'DcyCrv', value: eg.decayCurve.toDouble(), max: 10, size: 38, accentColor: const Color(0xFFFFC107), valueFormatter: (v) => v.round() == 0 ? 'Lin' : 'C${v.round()}', onChanged: (v) { eg.decayCurve = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x1E, value: eg.decayCurve, realtime: false); }),
              RotaryKnob(label: 'SlpCrv', value: eg.slopeCurve.toDouble(), max: 10, size: 38, accentColor: const Color(0xFFFFC107), valueFormatter: (v) => v.round() == 0 ? 'Lin' : 'C${v.round()}', onChanged: (v) { eg.slopeCurve = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x1F, value: eg.slopeCurve, realtime: false); }),
              RotaryKnob(label: 'RelCrv', value: eg.releaseCurve.toDouble(), max: 10, size: 38, accentColor: const Color(0xFFFFC107), valueFormatter: (v) => v.round() == 0 ? 'Lin' : 'C${v.round()}', onChanged: (v) { eg.releaseCurve = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x20, value: eg.releaseCurve, realtime: false); }),
            ],
          ),
          const Divider(height: 12),
          // Level Mod (AMS, Start, Attack, Break)
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Drop(label: 'Lvl AMS', value: eg.levelModSource, items: Kross2Catalog.amsSources, onChanged: (v) { eg.levelModSource = v; editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x08, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
              RotaryKnob(label: 'Start', value: eg.levelModStart.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.levelModStart = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x09, value: eg.levelModStart); }),
              RotaryKnob(label: 'Attack', value: eg.levelModAttack.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.levelModAttack = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x0A, value: eg.levelModAttack); }),
              RotaryKnob(label: 'Break', value: eg.levelModBreak.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, onChanged: (v) { eg.levelModBreak = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x0B, value: eg.levelModBreak); }),
            ],
          ),
          const Divider(height: 12),
          // Time Modulation (AMS1: 0C..10, AMS2: 11..15, AMS3: 16..1A)
          if (ampTimeModAms != null)
            ...ampTimeModAms!.asMap().entries.map((entry) {
              final base = 0x0C + entry.key * 5;
              final tm = entry.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _Drop(label: 'Time ${tm.label}', value: tm.source, items: Kross2Catalog.amsSources, onChanged: (v) { tm.source = v; editor.commitAmpEg(ampNumber: ampNumber, paramIndex: base, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
                    RotaryKnob(label: 'Attack', value: tm.start.toDouble(), min: -99, max: 99, defaultValue: 0, size: 36, onChanged: (v) { tm.start = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: base + 1, value: tm.start); }),
                    RotaryKnob(label: 'Decay', value: tm.decay.toDouble(), min: -99, max: 99, defaultValue: 0, size: 36, onChanged: (v) { tm.decay = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: base + 2, value: tm.decay); }),
                    RotaryKnob(label: 'Slope', value: tm.slope.toDouble(), min: -99, max: 99, defaultValue: 0, size: 36, onChanged: (v) { tm.slope = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: base + 3, value: tm.slope); }),
                    RotaryKnob(label: 'Release', value: tm.release.toDouble(), min: -99, max: 99, defaultValue: 0, size: 36, onChanged: (v) { tm.release = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: base + 4, value: tm.release); }),
                  ],
                ),
              );
            }),
          const Divider(height: 12),
          // EG Reset (1B, 1C)
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Drop(label: 'EG Reset AMS', value: eg.egResetAms, items: Kross2Catalog.amsSources, onChanged: (v) { eg.egResetAms = v; editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x1B, value: Kross2Catalog.amsSources.indexOf(v), realtime: false); }),
              RotaryKnob(label: 'Thresh', value: eg.egResetThreshold.toDouble(), min: -99, max: 99, defaultValue: 0, size: 38, accentColor: const Color(0xFFFF5252), onChanged: (v) { eg.egResetThreshold = v.round(); editor.commitAmpEg(ampNumber: ampNumber, paramIndex: 0x1C, value: eg.egResetThreshold); }),
            ],
          ),
        ],
      ),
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

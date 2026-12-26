import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/kross2/kross2_effects_catalog.dart';
import '../../core/kross2/kross2_protocol.dart';
import '../../data/repositories/voice_database_repository.dart';
import '../../state/kross2_editor_state.dart';
import '../widgets/collapsible_panel.dart';
import '../widgets/knobs_and_graphs.dart';
import '../widgets/multi_column_picker.dart';
import 'play_page.dart';

/// Page B: BASIC — Persistent Header (OSC Mode/Scale + Grafik Piano C-1..G9 dengan 5 Kurva Zona)
/// + Sub-tabs Multi-Kolom: B1. Prog Basic (3 Kolom), B2. Note On (2 Kolom), B3. ARP (Expanded), B4. Drum Track (3 Kolom).
class BasicPage extends StatelessWidget {
  const BasicPage({super.key});

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final subIdx = editor.subTabIndexFor(EditorPageId.basic);

    return ListView(
      padding: const EdgeInsets.all(6),
      children: [
        // Persistent Header (selalu tampil di atas semua sub-tab B1–B4, satu alur scroll tunggal)
        CollapsiblePanel(
          panelId: 'b_persistent_header',
          title: 'BASIC — ${editor.oscMode} · ${editor.scaleType} (${editor.scaleKey}) · Key/Scan/Trigger Zones',
          icon: Icons.piano,
          contentPadding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
          child: const PianoKeyZoneVisualizer(),
        ),
        if (subIdx == 0)
          _TabB1ProgBasic(editor: editor)
        else if (subIdx == 1)
          _TabB2NoteOn(editor: editor)
        else if (subIdx == 2)
          const ArpCompactEditorSection(
            panelId: 'b3_arp_shared',
            expandedMatrix: true,
          )
        else
          _TabB4DrumTrack(editor: editor),
      ],
    );
  }
}

/// B1. Prog Basic — Pasangan Padat 2 Kolom (Portrait & Landscape):
/// - Baris 1: 1. Program Basic & Voice Assign + 3. Unison
/// - Baris 2: 2. Note-on / Hold & Damper Zone + 4. SCALE
class _TabB1ProgBasic extends StatelessWidget {
  final Kross2EditorState editor;
  const _TabB1ProgBasic({required this.editor});

  static const _keys = Kross2Protocol.basicScaleKeys;

  @override
  Widget build(BuildContext context) {
    final isPoly = editor.voiceMode == 'Poly';

    return LayoutBuilder(
      builder: (_, c) {
        final isNarrow = c.maxWidth < 540;
        final knobSz = isNarrow ? 36.0 : 46.0;

        final cardProgramBasic = CollapsiblePanel(
          panelId: 'b1_prog_basic_voice',
          title: '1. Program Basic & Voice Assign',
          icon: Icons.tune,
          accentColor: const Color(0xFF00E5FF),
          headerTrailing: FilterChip(
            visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            label: Text(
              editor.holdOn ? 'HOLD:ON' : 'HOLD:OFF',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: editor.holdOn ? Colors.black : Colors.white70,
              ),
            ),
            selected: editor.holdOn,
            selectedColor: const Color(0xFF00E676),
            backgroundColor: const Color(0xFF1A2233),
            onSelected: (v) => editor.updateBasic(holdOn: v),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Oscillator Mode',
                style: TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: SegmentedButton<String>(
                  style: const ButtonStyle(
                    visualDensity: VisualDensity(horizontal: -3, vertical: -3),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  segments: const [
                    ButtonSegment(value: 'Single', label: Text('Single', style: TextStyle(fontSize: 10.5))),
                    ButtonSegment(value: 'Double', label: Text('Double', style: TextStyle(fontSize: 10.5))),
                    ButtonSegment(value: 'Drums', label: Text('Drums', style: TextStyle(fontSize: 10.5))),
                  ],
                  selected: {editor.oscMode},
                  onSelectionChanged: (s) => editor.updateBasic(oscMode: s.first),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Voice Assign Mode',
                style: TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: SegmentedButton<String>(
                  style: const ButtonStyle(
                    visualDensity: VisualDensity(horizontal: -3, vertical: -3),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  segments: const [
                    ButtonSegment(value: 'Poly', label: Text('Poly', style: TextStyle(fontSize: 10.5))),
                    ButtonSegment(value: 'Mono', label: Text('Mono', style: TextStyle(fontSize: 10.5))),
                  ],
                  selected: {editor.voiceMode},
                  onSelectionChanged: (s) => editor.updateBasic(voiceMode: s.first),
                ),
              ),
              const SizedBox(height: 6),
              if (isPoly)
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilterChip(
                      visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: Text(
                        'Poly Legato',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: editor.polyLegato ? Colors.black : Colors.white,
                        ),
                      ),
                      selected: editor.polyLegato,
                      selectedColor: const Color(0xFF00E5FF),
                      backgroundColor: const Color(0xFF1A2233),
                      onSelected: (v) => editor.updateBasic(polyLegato: v),
                    ),
                    FilterChip(
                      visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: Text(
                        'Single Trigger',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: editor.singleTrigger ? Colors.black : Colors.white,
                        ),
                      ),
                      selected: editor.singleTrigger,
                      selectedColor: const Color(0xFF00E676),
                      backgroundColor: const Color(0xFF1A2233),
                      onSelected: (v) => editor.updateBasic(singleTrigger: v),
                    ),
                  ],
                )
              else
                Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilterChip(
                      visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: Text(
                        'Legato',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: editor.monoLegato ? Colors.black : Colors.white,
                        ),
                      ),
                      selected: editor.monoLegato,
                      selectedColor: const Color(0xFFFFC107),
                      backgroundColor: const Color(0xFF1A2233),
                      onSelected: (v) => editor.updateBasic(monoLegato: v),
                    ),
                    FilterChip(
                      visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: Text(
                        'Single Trig',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: editor.singleTrigger ? Colors.black : Colors.white,
                        ),
                      ),
                      selected: editor.singleTrigger,
                      selectedColor: const Color(0xFF00E676),
                      backgroundColor: const Color(0xFF1A2233),
                      onSelected: (v) => editor.updateBasic(singleTrigger: v),
                    ),
                    _DropdownBox(
                      label: 'Priority',
                      value: editor.priority,
                      items: Kross2Protocol.basicMonoPriorities,
                      onChanged: (v) => editor.updateBasic(priority: v),
                    ),
                    _DropdownBox(
                      label: 'Legato',
                      value: editor.monoMode,
                      items: Kross2Protocol.basicMonoLegatoModes,
                      onChanged: (v) => editor.updateBasic(monoMode: v),
                    ),
                  ],
                ),
            ],
          ),
        );

        final cardScale = CollapsiblePanel(
          panelId: 'b1_scale',
          title: '4. SCALE (03 00 00 00)',
          icon: Icons.music_note,
          accentColor: const Color(0xFFFFC107),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _DropdownBox(
                label: 'Type',
                value: editor.scaleType,
                items: Kross2Catalog.scaleTypes,
                onChanged: (v) => editor.updateBasic(scaleType: v),
              ),
              _DropdownBox(
                label: 'Key',
                value: editor.scaleKey,
                items: _keys,
                onChanged: (v) => editor.updateBasic(scaleKey: v),
              ),
              RotaryKnob(
                label: 'Random',
                value: editor.scaleRandom.toDouble(),
                min: 0,
                max: 7,
                defaultValue: 0,
                size: knobSz,
                accentColor: const Color(0xFF00E676),
                onChanged: (v) => editor.updateBasic(scaleRandom: v.round()),
              ),
            ],
          ),
        );

        final cardUnison = CollapsiblePanel(
          panelId: 'b1_unison',
          title: '3. Unison (03 00 00 00)',
          icon: Icons.layers,
          accentColor: const Color(0xFF7C4DFF),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FilterChip(
                visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(
                  editor.unisonOn ? 'Unison: ON' : 'Unison: OFF',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: editor.unisonOn ? Colors.black : Colors.white,
                  ),
                ),
                selected: editor.unisonOn,
                selectedColor: const Color(0xFF7C4DFF),
                backgroundColor: const Color(0xFF1A2233),
                onSelected: (v) => editor.updateBasic(unisonOn: v),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: isNarrow ? 4 : 8,
                runSpacing: 5,
                children: [
                  RotaryKnob(
                    label: 'Voices',
                    value: editor.unisonVoices.toDouble(),
                    min: 2,
                    max: 6,
                    defaultValue: 2,
                    size: knobSz,
                    accentColor: const Color(0xFF7C4DFF),
                    onChanged: (v) => editor.updateBasic(unisonVoices: v.round()),
                  ),
                  RotaryKnob(
                    label: 'Detune',
                    value: editor.unisonDetune.toDouble(),
                    min: 0,
                    max: 99,
                    defaultValue: 15,
                    size: knobSz,
                    accentColor: const Color(0xFF7C4DFF),
                    valueFormatter: (v) => v.round().toString().padLeft(2, '0'),
                    onChanged: (v) => editor.updateBasic(unisonDetune: v.round()),
                  ),
                  RotaryKnob(
                    label: 'Thick',
                    value: editor.unisonThickness.toDouble(),
                    min: 0,
                    max: 9,
                    defaultValue: 0,
                    size: knobSz,
                    accentColor: const Color(0xFF7C4DFF),
                    valueFormatter: (v) => v.round() == 0 ? 'Off' : '${v.round()}',
                    onChanged: (v) => editor.updateBasic(unisonThickness: v.round()),
                  ),
                ],
              ),
            ],
          ),
        );

        final cardNoteOnHold = CollapsiblePanel(
          panelId: 'b1_note_on_hold',
          title: '2. Note-on / Hold & Damper Zone',
          icon: Icons.pan_tool,
          accentColor: const Color(0xFF00E676),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 5,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilterChip(
                    visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    label: Text(
                      editor.holdOn ? 'Hold: ON' : 'Hold: OFF',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: editor.holdOn ? Colors.black : Colors.white,
                      ),
                    ),
                    selected: editor.holdOn,
                    selectedColor: const Color(0xFF00E676),
                    backgroundColor: const Color(0xFF1A2233),
                    onSelected: (v) => editor.updateBasic(holdOn: v),
                  ),
                  FilterChip(
                    visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    label: Text(
                      editor.enableHalfDamper ? 'Half-Damper: ON' : 'Half-Damper: OFF',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: editor.enableHalfDamper ? Colors.black : Colors.white,
                      ),
                    ),
                    selected: editor.enableHalfDamper,
                    selectedColor: const Color(0xFF00E5FF),
                    backgroundColor: const Color(0xFF1A2233),
                    onSelected: (v) => editor.updateBasic(halfDamper: v),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: isNarrow ? 4 : 10,
                runSpacing: 5,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  RotaryKnob(
                    label: 'Hold Bot',
                    value: editor.holdBottom.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 0,
                    size: knobSz,
                    accentColor: const Color(0xFF00E676),
                    valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()),
                    onChanged: (v) => editor.updateBasic(holdBottom: v.round()),
                  ),
                  RotaryKnob(
                    label: 'Hold Top',
                    value: editor.holdTop.toDouble(),
                    min: 0,
                    max: 127,
                    defaultValue: 127,
                    size: knobSz,
                    accentColor: const Color(0xFF00E676),
                    valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()),
                    onChanged: (v) => editor.updateBasic(holdTop: v.round()),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B0F17),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF23304A)),
                    ),
                    child: Text(
                      '${Kross2Protocol.noteNumberToName(editor.holdBottom)} → ${Kross2Protocol.noteNumberToName(editor.holdTop)}',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF00E676),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );

        // Gabungkan berpasangan secara padat baik di Portrait (HP/Tablet) maupun Landscape:
        // 1. Program Basic & Voice Assign + 3. Unison
        // 2. Note-on / Hold & Damper Zone + 4. SCALE
        return Column(
          children: [
            Row(
              key: const ValueKey('prog_b1_pair_basic_unison_row'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cardProgramBasic),
                const SizedBox(width: 5),
                Expanded(child: cardUnison),
              ],
            ),
            Row(
              key: const ValueKey('prog_b1_pair_noteon_scale_row'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cardNoteOnHold),
                const SizedBox(width: 5),
                Expanded(child: cardScale),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// B2. Note On — Layout 2 Kolom Sejajar (Kiri: OSC1 & OSC2 Key Zone | Kanan: Hold & Ringkasan Visual).
class _TabB2NoteOn extends StatelessWidget {
  final Kross2EditorState editor;
  const _TabB2NoteOn({required this.editor});

  @override
  Widget build(BuildContext context) {
    final leftCol = CollapsiblePanel(
      panelId: 'b2_osc_zones',
      title: 'OSC1 & OSC2 Key Zone & Note-On Control',
      icon: Icons.table_chart,
      child: Column(
        children: [
          _NoteOnRow(
            label: 'OSC1',
            color: const Color(0xFF00E5FF),
            bottomNote: editor.osc1KeyBottom,
            topNote: editor.osc1KeyTop,
            delayMs: editor.osc1DelayMs,
            mode: editor.osc1NoteOnMode,
            onBottom: (v) => editor.updateBasic(osc1Bottom: v),
            onTop: (v) => editor.updateBasic(osc1Top: v),
            onDelay: (v) => editor.updateBasic(osc1Delay: v),
            onMode: (v) => editor.updateBasic(osc1Mode: v),
          ),
          const SizedBox(height: 8),
          _NoteOnRow(
            label: 'OSC2',
            color: const Color(0xFF7C4DFF),
            bottomNote: editor.osc2KeyBottom,
            topNote: editor.osc2KeyTop,
            delayMs: editor.osc2DelayMs,
            mode: editor.osc2NoteOnMode,
            onBottom: (v) => editor.updateBasic(osc2Bottom: v),
            onTop: (v) => editor.updateBasic(osc2Top: v),
            onDelay: (v) => editor.updateBasic(osc2Delay: v),
            onMode: (v) => editor.updateBasic(osc2Mode: v),
          ),
        ],
      ),
    );

    final rightCol = CollapsiblePanel(
      panelId: 'b2_hold',
      title: 'Hold Zone, Half-Damper & Ringkasan',
      icon: Icons.pan_tool,
      accentColor: const Color(0xFF00E676),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                label: Text(editor.holdOn ? 'Hold: ON' : 'Hold: OFF'),
                selected: editor.holdOn,
                selectedColor: const Color(0xFF00E676),
                onSelected: (v) => editor.updateBasic(holdOn: v),
              ),
              FilterChip(
                label: const Text('Enable Half-Damper'),
                selected: editor.enableHalfDamper,
                onSelected: (v) => editor.updateBasic(halfDamper: v),
              ),
              RotaryKnob(
                label: 'Bottom',
                value: editor.holdBottom.toDouble(),
                size: 46,
                accentColor: const Color(0xFF00E676),
                valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()),
                onChanged: (v) => editor.updateBasic(holdBottom: v.round()),
              ),
              RotaryKnob(
                label: 'Top',
                value: editor.holdTop.toDouble(),
                size: 46,
                accentColor: const Color(0xFF00E676),
                valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()),
                onChanged: (v) => editor.updateBasic(holdTop: v.round()),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF0B0F17),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF23304A)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Ringkasan Rentang Zona Aktif', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white70)),
                const SizedBox(height: 4),
                Text(
                  'OSC1: ${Kross2Protocol.noteNumberToName(editor.osc1KeyBottom)} – ${Kross2Protocol.noteNumberToName(editor.osc1KeyTop)} (Delay ${editor.osc1DelayMs >= 5001 ? "KeyOff" : "${editor.osc1DelayMs.toString().padLeft(4, '0')}ms"} · ${editor.osc1NoteOnMode})',
                  style: const TextStyle(fontSize: 10.5, color: Color(0xFF00E5FF)),
                ),
                Text(
                  'OSC2: ${Kross2Protocol.noteNumberToName(editor.osc2KeyBottom)} – ${Kross2Protocol.noteNumberToName(editor.osc2KeyTop)} (Delay ${editor.osc2DelayMs >= 5001 ? "KeyOff" : "${editor.osc2DelayMs.toString().padLeft(4, '0')}ms"} · ${editor.osc2NoteOnMode})',
                  style: const TextStyle(fontSize: 10.5, color: Color(0xFF7C4DFF)),
                ),
                Text(
                  'Hold: ${editor.holdOn ? "ON" : "OFF"} (${Kross2Protocol.noteNumberToName(editor.holdBottom)} – ${Kross2Protocol.noteNumberToName(editor.holdTop)}) · Half-Damper: ${editor.enableHalfDamper ? "ON" : "OFF"}',
                  style: const TextStyle(fontSize: 10.5, color: Color(0xFF00E676)),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (_, c) {
        if (c.maxWidth >= 680) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 55, child: leftCol),
              const SizedBox(width: 6),
              Expanded(flex: 45, child: rightCol),
            ],
          );
        }
        return Column(children: [leftCol, rightCol]);
      },
    );
  }
}

class _NoteOnRow extends StatelessWidget {
  final String label;
  final Color color;
  final int bottomNote;
  final int topNote;
  final int delayMs;
  final String mode;
  final ValueChanged<int> onBottom;
  final ValueChanged<int> onTop;
  final ValueChanged<int> onDelay;
  final ValueChanged<String> onMode;

  const _NoteOnRow({
    required this.label,
    required this.color,
    required this.bottomNote,
    required this.topNote,
    required this.delayMs,
    required this.mode,
    required this.onBottom,
    required this.onTop,
    required this.onDelay,
    required this.onMode,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0F17),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color, width: 0.8),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 13)),
          RotaryKnob(
            label: 'Bottom',
            value: bottomNote.toDouble(),
            size: 44,
            accentColor: color,
            valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()),
            onChanged: (v) => onBottom(v.round()),
          ),
          RotaryKnob(
            label: 'Top',
            value: topNote.toDouble(),
            size: 44,
            accentColor: color,
            valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()),
            onChanged: (v) => onTop(v.round()),
          ),
          RotaryKnob(
            label: 'Delay [ms]',
            value: delayMs.toDouble(),
            min: 0,
            max: 5001,
            defaultValue: 0,
            size: 46,
            accentColor: color,
            valueFormatter: (v) {
              final ms = v.round();
              return ms >= 5001 ? 'KeyOff' : ms.toString().padLeft(4, '0');
            },
            onChanged: (v) => onDelay(v.round()),
          ),
          FilterChip(
            visualDensity: VisualDensity.compact,
            label: Text(
              'KeyOff',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: delayMs >= 5001 ? Colors.black : Colors.white70,
              ),
            ),
            selected: delayMs >= 5001,
            selectedColor: color,
            backgroundColor: const Color(0xFF1A2233),
            onSelected: (v) => onDelay(v ? 5001 : 0),
          ),
          _DropdownBox(
            label: 'Mode',
            value: mode,
            items: const ['Key', 'Key+Damper'],
            onChanged: onMode,
          ),
        ],
      ),
    );
  }
}

/// B4. Drum Track — Layout 3 Kolom Sejajar (Pattern & Trigger | Program | Zone & Bus).
class _TabB4DrumTrack extends StatelessWidget {
  final Kross2EditorState editor;
  const _TabB4DrumTrack({required this.editor});

  static const _busOpts = ['L/R', 'IFX1', 'IFX2', 'IFX3', 'IFX4', 'IFX5', 'Off'];
  static const _ifxTargets = ['IFX1', 'IFX2', 'IFX3', 'IFX4', 'IFX5'];

  @override
  Widget build(BuildContext context) {
    final db = context.watch<VoiceDatabaseRepository>();

    final col1PatternTrigger = CollapsiblePanel(
      panelId: 'b4_pattern_trigger',
      title: '1. Drum Pattern & Trigger',
      icon: Icons.album,
      accentColor: const Color(0xFFFFC107),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () async {
              await showMultiColumnPicker<int>(
                context: context,
                title: 'Pilih Drum Pattern (000: Off + 772 Presets)',
                selectedValue: editor.drumPatternNo,
                items: db.drumPatterns
                    .map((d) => PickerGridItem<int>(
                          value: d.number,
                          code: d.code,
                          title: d.name,
                          category: d.category,
                        ))
                    .toList(),
                onSelectLive: (picked) {
                  final match = db.drumPatterns.firstWhere((d) => d.number == picked);
                  editor.updateDrumTrack(
                    patternNo: match.number,
                    patternName: '${match.code}: ${match.name}',
                  );
                },
              );
            },
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF0A0E16),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFFC107)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      editor.drumPatternName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.grid_view, size: 15, color: Color(0xFFFFC107)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RotaryKnob(
                label: 'Shift',
                value: editor.drumShift.toDouble(),
                min: -24,
                max: 24,
                defaultValue: 0,
                size: 46,
                accentColor: const Color(0xFFFFC107),
                onChanged: (v) => editor.updateDrumTrack(shift: v.round()),
              ),
              _DropdownBox(
                label: 'Trigger',
                value: editor.drumTriggerMode,
                items: const ['Start Immediately', 'Wait KBD Trigger'],
                onChanged: (v) => editor.updateDrumTrack(triggerMode: v),
              ),
              FilterChip(
                label: const Text('Sync', style: TextStyle(fontSize: 11)),
                selected: editor.drumSync,
                onSelected: (v) => editor.updateDrumTrack(sync: v),
              ),
              FilterChip(
                label: const Text('Latch', style: TextStyle(fontSize: 11)),
                selected: editor.drumLatch,
                onSelected: (v) => editor.updateDrumTrack(latch: v),
              ),
            ],
          ),
        ],
      ),
    );

    final col2Program = CollapsiblePanel(
      panelId: 'b4_program_col',
      title: '2. Drum Track Program (000–062)',
      icon: Icons.library_music,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              FilterChip(
                label: Text(editor.drumProgPlay ? 'PLAY' : 'MUTE'),
                selected: editor.drumProgPlay,
                selectedColor: const Color(0xFF00E676),
                onSelected: (v) => editor.updateDrumTrack(progPlay: v),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () async {
                    await showMultiColumnPicker<int>(
                      context: context,
                      title: 'Pilih Drum Track Program (62 Presets)',
                      selectedValue: editor.drumProgIndex,
                      items: db.drumPrograms
                          .map((dp) => PickerGridItem<int>(
                                value: dp.number,
                                code: dp.bankCode,
                                title: dp.name,
                                category: dp.subCategory,
                              ))
                          .toList(),
                      onSelectLive: (picked) {
                        final match = db.drumPrograms.firstWhere((d) => d.number == picked);
                        editor.updateDrumTrack(
                          progIndex: match.number,
                          progName: '${match.bankCode}: ${match.name}',
                        );
                      },
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0E16),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF00E5FF)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            editor.drumProgName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const Icon(Icons.grid_view, size: 14, color: Color(0xFF00E5FF)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              RotaryKnob(
                label: 'Volume',
                value: editor.drumProgVolume.toDouble(),
                size: 50,
                onChanged: (v) => editor.updateDrumTrack(progVolume: v.round()),
              ),
              RotaryKnob(
                label: 'Detune',
                value: editor.drumProgDetune.toDouble(),
                min: -1200,
                max: 1200,
                defaultValue: 0,
                size: 50,
                onChanged: (v) => editor.updateDrumTrack(progDetune: v.round()),
              ),
            ],
          ),
        ],
      ),
    );

    final col3ZoneBus = CollapsiblePanel(
      panelId: 'b4_zone_bus_col',
      title: '3. Zone, Bus & IFX Patch (1–5)',
      icon: Icons.alt_route,
      accentColor: const Color(0xFF7C4DFF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              RotaryKnob(label: 'KBD Bot', value: editor.drumKeyBottom.toDouble(), size: 42, valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()), onChanged: (v) => editor.updateDrumTrack(keyBottom: v.round())),
              RotaryKnob(label: 'KBD Top', value: editor.drumKeyTop.toDouble(), size: 42, valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()), onChanged: (v) => editor.updateDrumTrack(keyTop: v.round())),
              RotaryKnob(label: 'Vel Bot', value: editor.drumVelBottom.toDouble(), size: 42, onChanged: (v) => editor.updateDrumTrack(velBottom: v.round())),
              RotaryKnob(label: 'Vel Top', value: editor.drumVelTop.toDouble(), size: 42, onChanged: (v) => editor.updateDrumTrack(velTop: v.round())),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _DropdownBox(label: 'Bus', value: editor.drumBusSelect, items: _busOpts, onChanged: (v) => editor.updateDrumTrack(busSelect: v)),
              _DropdownBox(label: 'FX Ctrl', value: editor.drumFxCtrlBus, items: const ['Off', 'FC1', 'FC2'], onChanged: (v) => editor.updateDrumTrack(fxCtrlBus: v)),
              RotaryKnob(label: 'Send 1', value: editor.drumMfxSend1.toDouble(), size: 40, onChanged: (v) => editor.updateDrumTrack(send1: v.round())),
              RotaryKnob(label: 'Send 2', value: editor.drumMfxSend2.toDouble(), size: 40, onChanged: (v) => editor.updateDrumTrack(send2: v.round())),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: List.generate(
              5,
              (i) => _DropdownBox(
                label: 'IFX${i + 1}=',
                value: editor.drumIfxPatch[i],
                items: _ifxTargets,
                onChanged: (v) => editor.updateDrumTrack(ifxPatchIdx: i, ifxPatchTarget: v),
              ),
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (_, c) {
        if (c.maxWidth >= 900) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: col1PatternTrigger),
              const SizedBox(width: 6),
              Expanded(child: col2Program),
              const SizedBox(width: 6),
              Expanded(child: col3ZoneBus),
            ],
          );
        }
        return Column(children: [col1PatternTrigger, col2Program, col3ZoneBus]);
      },
    );
  }
}

class _DropdownBox extends StatelessWidget {
  final String label;
  final String value;
  final List<String> items;
  final ValueChanged<String> onChanged;
  const _DropdownBox({required this.label, required this.value, required this.items, required this.onChanged});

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
            Text('$label ', style: const TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.bold)),
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: safe,
                isDense: true,
                dropdownColor: const Color(0xFF151D2C),
                items: items
                    .map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontSize: 10.5))))
                    .toList(),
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

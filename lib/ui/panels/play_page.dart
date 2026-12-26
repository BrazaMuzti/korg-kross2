import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/kross2/kross2_protocol.dart';
import '../../core/kross2/kross2_effects_catalog.dart';
import '../../data/repositories/voice_database_repository.dart';
import '../../state/kross2_editor_state.dart';
import '../widgets/collapsible_panel.dart';
import '../widgets/knobs_and_graphs.dart';
import '../widgets/multi_column_picker.dart';

/// Page A: PLAY — Overview Mini Grid + A1. Main, A2. Audio/Controller, A3. Realtime Controls.
/// Menggunakan satu alur scroll vertikal tunggal agar tidak ada konflik scroll antara panel & layar utama.
class PlayPage extends StatelessWidget {
  const PlayPage({super.key});

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final subIdx = editor.subTabIndexFor(EditorPageId.play);

    return ListView(
      padding: const EdgeInsets.all(6),
      children: [
        CollapsiblePanel(
          panelId: 'play_overview',
          title: 'PLAY OVERVIEW (Tap kartu untuk lompat ke halaman edit)',
          icon: Icons.grid_view_rounded,
          contentPadding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
          child: _PlayOverviewGrid(editor: editor),
        ),
        if (subIdx == 0)
          _TabMain(editor: editor)
        else if (subIdx == 1)
          PlayAudioControllerTab(editor: editor, embeddedInScroll: true)
        else
          PlayRealtimeControlsTab(editor: editor, embeddedInScroll: true),
      ],
    );
  }
}

class _PlayOverviewGrid extends StatelessWidget {
  final Kross2EditorState editor;
  const _PlayOverviewGrid({required this.editor});

  @override
  Widget build(BuildContext context) {
    final cards = [
      _OverviewCard(
        title: '1. OSC Mode / Pitch EG / Drum',
        active: editor.drumTrackOn,
        onToggle: editor.toggleDrumTrack,
        onTap: () => editor.setActivePage(EditorPageId.basic),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Mode: ${editor.oscMode}', style: const TextStyle(fontSize: 10, color: Color(0xFF00E5FF))),
            const SizedBox(height: 3),
            AdsrEnvelopeGraph(eg: editor.pitchEg, height: 34, bipolar: true, color: const Color(0xFF00E5FF)),
          ],
        ),
      ),
      _OverviewCard(
        title: '2. OSC / Pitch (MS1–4)',
        active: editor.osc1Play || editor.osc2Play,
        onTap: () => editor.setActivePage(EditorPageId.oscPitch),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('MS1: ${editor.osc1.zones[0].name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10)),
            Text('MS2: ${editor.osc1.zones[1].name}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.white70)),
            Text('Bank: ${editor.osc1.zones[0].bank} · 496 MS', style: const TextStyle(fontSize: 9.5, color: Color(0xFF7C4DFF))),
          ],
        ),
      ),
      _OverviewCard(
        title: '3. Filter 1 & Filter 2',
        active: true,
        onTap: () => editor.setActivePage(EditorPageId.filter),
        body: Row(
          children: [
            Expanded(
              child: FilterCurveGraph(
                filterType: editor.filter1.filterA.type,
                frequency: editor.filter1.filterA.frequency,
                resonance: editor.filter1.filterA.resonance,
                height: 44,
              ),
            ),
            const SizedBox(width: 4),
            Expanded(
              child: FilterCurveGraph(
                filterType: editor.filter2.filterA.type,
                frequency: editor.filter2.filterA.frequency,
                resonance: editor.filter2.filterA.resonance,
                height: 44,
                color: const Color(0xFF7C4DFF),
              ),
            ),
          ],
        ),
      ),
      _OverviewCard(
        title: '4. Filter EG (F1 & F2)',
        active: true,
        onTap: () => editor.setActivePage(EditorPageId.filter),
        body: Row(
          children: [
            Expanded(child: AdsrEnvelopeGraph(eg: editor.filter1.eg, height: 44, color: const Color(0xFF00E5FF))),
            const SizedBox(width: 4),
            Expanded(child: AdsrEnvelopeGraph(eg: editor.filter2.eg, height: 44, color: const Color(0xFF7C4DFF))),
          ],
        ),
      ),
      _OverviewCard(
        title: '5. Amp EG (Amp 1 & 2)',
        active: true,
        onTap: () => editor.setActivePage(EditorPageId.amp),
        body: Row(
          children: [
            Expanded(child: AdsrEnvelopeGraph(eg: editor.amp1.eg, height: 44, color: const Color(0xFF00E676))),
            const SizedBox(width: 4),
            Expanded(child: AdsrEnvelopeGraph(eg: editor.amp2.eg, height: 44, color: const Color(0xFFFFC107))),
          ],
        ),
      ),
      _OverviewCard(
        title: '6. LFO (OSC 1 & 2)',
        active: true,
        onTap: () => editor.setActivePage(EditorPageId.lfo),
        body: Row(
          children: [
            Expanded(child: LfoWaveformGraph(waveform: editor.osc1Lfo1.waveform, frequency: editor.osc1Lfo1.frequency, height: 44)),
            const SizedBox(width: 4),
            Expanded(child: LfoWaveformGraph(waveform: editor.osc2Lfo1.waveform, frequency: editor.osc2Lfo1.frequency, height: 44, color: const Color(0xFF00E5FF))),
          ],
        ),
      ),
      _OverviewCard(
        title: '7. Common / AMS / ARP',
        active: editor.arpOn,
        onToggle: editor.toggleArp,
        onTap: () => editor.setActivePage(EditorPageId.amsMix),
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LfoWaveformGraph(waveform: editor.commonLfo.waveform, frequency: editor.commonLfo.frequency, height: 22, color: const Color(0xFF7C4DFF)),
            const SizedBox(height: 3),
            Text(
              'AMS: ${editor.osc1AmsMix1.mixerType} · ARP: ${editor.arpResolution}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 9.5, color: Colors.white70),
            ),
          ],
        ),
      ),
      _OverviewCard(
        title: '8. IFX (1–5) & MFX (1–2)',
        active: editor.ifxAllOn || editor.mfxAllOn,
        onToggle: () => editor.toggleIfxAll(!editor.ifxAllOn),
        onTap: () => editor.setActivePage(EditorPageId.ifx),
        body: Wrap(
          spacing: 3,
          runSpacing: 3,
          children: [
            ...editor.ifxSlots.map((f) => _FxDot(label: f.slot, on: f.enabled, color: const Color(0xFF00E5FF))),
            ...editor.mfxSlots.map((f) => _FxDot(label: f.slot, on: f.enabled, color: const Color(0xFFFFC107))),
          ],
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900 ? 4 : 2;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: cards.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 5,
            mainAxisSpacing: 5,
            mainAxisExtent: 92,
          ),
          itemBuilder: (_, i) => cards[i],
        );
      },
    );
  }
}

class _OverviewCard extends StatelessWidget {
  final String title;
  final bool active;
  final VoidCallback? onToggle;
  final VoidCallback onTap;
  final Widget body;

  const _OverviewCard({
    required this.title,
    required this.active,
    this.onToggle,
    required this.onTap,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: const Color(0xFF0D121C),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: active ? const Color(0xFF28435E) : const Color(0xFF1F2736)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                ),
                if (onToggle != null)
                  GestureDetector(
                    onTap: onToggle,
                    child: Container(
                      width: 24,
                      height: 14,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active ? const Color(0xFF00E5FF) : const Color(0xFF253047),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        active ? 'ON' : 'OFF',
                        style: TextStyle(color: active ? Colors.black : Colors.white54, fontSize: 8, fontWeight: FontWeight.w900),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Expanded(
              child: ClipRect(child: body),
            ),
          ],
        ),
      ),
    );
  }
}

class _FxDot extends StatelessWidget {
  final String label;
  final bool on;
  final Color color;
  const _FxDot({required this.label, required this.on, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: on ? Color.fromRGBO(color.red, color.green, color.blue, 0.22) : const Color(0xFF161D2B),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: on ? color : const Color(0xFF2B3548), width: 0.8),
      ),
      child: Text(label, style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: on ? Colors.white : Colors.white38)),
    );
  }
}

// =============================================================================
// TAB A1. MAIN
// =============================================================================

class _TabMain extends StatelessWidget {
  final Kross2EditorState editor;
  const _TabMain({required this.editor});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (ctx, c) {
        final isWideLandscape = c.maxWidth >= 900;
        final isNarrowPortrait = c.maxWidth < 540;
        final knobSz = isNarrowPortrait ? 36.0 : 46.0;

        final assignPanel = CollapsiblePanel(
          panelId: 'a1_sw_panel',
          title: isNarrowPortrait
              ? 'Panel Assign (SW1 & SW2)'
              : 'Panel Assign (SW1 & SW2 · Activation · Assign 0–5 · Mode Momentary/Toggle)',
          icon: Icons.toggle_on,
          child: Wrap(
            spacing: isNarrowPortrait ? 4 : 10,
            runSpacing: isNarrowPortrait ? 5 : 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _SwChannelControlRow(
                swName: 'SW1',
                isOn: editor.sw1On,
                assignIndex: editor.sw1AssignIndex,
                assignOptions: Kross2Catalog.sw1Assignments,
                mode: editor.sw1Mode,
                accentColor: const Color(0xFF00E5FF),
                compact: isNarrowPortrait,
                onChangedOn: (v) => editor.updateSw(sw1On: v),
                onSelectAssign: (idx) => editor.updateSw(sw1AssignIndex: idx),
                onSelectMode: (m) => editor.updateSw(sw1Mode: m),
              ),
              _SwChannelControlRow(
                swName: 'SW2',
                isOn: editor.sw2On,
                assignIndex: editor.sw2AssignIndex,
                assignOptions: Kross2Catalog.sw2Assignments,
                mode: editor.sw2Mode,
                accentColor: const Color(0xFFFFC107),
                compact: isNarrowPortrait,
                onChangedOn: (v) => editor.updateSw(sw2On: v),
                onSelectAssign: (idx) => editor.updateSw(sw2AssignIndex: idx),
                onSelectMode: (m) => editor.updateSw(sw2Mode: m),
              ),
            ],
          ),
        );

        final tonePanel = CollapsiblePanel(
          panelId: 'a1_tone_card',
          title: 'Tone Adjust (-64..+64)',
          icon: Icons.tune,
          historyGroupKey: 'a1_tone',
          child: Wrap(
            spacing: isNarrowPortrait ? 4 : 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceEvenly,
            children: [
              RotaryKnob(
                label: 'Cutoff',
                min: -64,
                max: 64,
                defaultValue: 0,
                size: knobSz,
                value: editor.toneCutoff.toDouble(),
                valueFormatter: _fmtBipolar,
                onChanged: (v) => editor.updateTone(cutoff: v.round()),
              ),
              RotaryKnob(
                label: 'Resonance',
                min: -64,
                max: 64,
                defaultValue: 0,
                size: knobSz,
                value: editor.toneResonance.toDouble(),
                valueFormatter: _fmtBipolar,
                onChanged: (v) => editor.updateTone(resonance: v.round()),
              ),
              RotaryKnob(
                label: 'EG Int',
                min: -64,
                max: 64,
                defaultValue: 0,
                size: knobSz,
                value: editor.toneEgInt.toDouble(),
                valueFormatter: _fmtBipolar,
                onChanged: (v) => editor.updateTone(egInt: v.round()),
              ),
              RotaryKnob(
                label: 'Vel. Int',
                min: -64,
                max: 64,
                defaultValue: 0,
                size: knobSz,
                value: editor.toneVelInt.toDouble(),
                valueFormatter: _fmtBipolar,
                onChanged: (v) => editor.updateTone(velInt: v.round()),
              ),
            ],
          ),
        );

        final egPanel = CollapsiblePanel(
          panelId: 'a1_eg_card',
          title: 'EG Adjust (-64..+64)',
          icon: Icons.show_chart,
          accentColor: const Color(0xFF7C4DFF),
          historyGroupKey: 'a1_eg',
          child: Wrap(
            spacing: isNarrowPortrait ? 4 : 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceEvenly,
            children: [
              RotaryKnob(
                label: 'Attack',
                min: -64,
                max: 64,
                defaultValue: 0,
                size: knobSz,
                value: editor.egAdjAttack.toDouble(),
                accentColor: const Color(0xFF7C4DFF),
                valueFormatter: _fmtBipolar,
                onChanged: (v) => editor.updateEgAdjust(attack: v.round()),
              ),
              RotaryKnob(
                label: 'Decay',
                min: -64,
                max: 64,
                defaultValue: 0,
                size: knobSz,
                value: editor.egAdjDecay.toDouble(),
                accentColor: const Color(0xFF7C4DFF),
                valueFormatter: _fmtBipolar,
                onChanged: (v) => editor.updateEgAdjust(decay: v.round()),
              ),
              RotaryKnob(
                label: 'Sustain',
                min: -64,
                max: 64,
                defaultValue: 0,
                size: knobSz,
                value: editor.egAdjSustain.toDouble(),
                accentColor: const Color(0xFF7C4DFF),
                valueFormatter: _fmtBipolar,
                onChanged: (v) => editor.updateEgAdjust(sustain: v.round()),
              ),
              RotaryKnob(
                label: 'Release',
                min: -64,
                max: 64,
                defaultValue: 0,
                size: knobSz,
                value: editor.egAdjRelease.toDouble(),
                accentColor: const Color(0xFF7C4DFF),
                valueFormatter: _fmtBipolar,
                onChanged: (v) => editor.updateEgAdjust(release: v.round()),
              ),
            ],
          ),
        );

        final mixerPanel = CollapsiblePanel(
          panelId: 'a1_mixer_card',
          title: isNarrowPortrait
              ? 'Mixer (OSC1/2 · Drum · Step)'
              : 'Mixer (OSC1 · OSC2 · Drum Track · Step Seq)',
          icon: Icons.equalizer,
          accentColor: const Color(0xFF00E676),
          historyGroupKey: 'a1_mixer',
          child: Wrap(
            spacing: isNarrowPortrait ? 4 : 8,
            runSpacing: 5,
            alignment: WrapAlignment.spaceEvenly,
            children: [
              _MiniMixerStrip(label: 'OSC1', active: editor.osc1Play, level: editor.osc1Level, compact: isNarrowPortrait, onToggle: () => editor.updateMainMixer(osc1Play: !editor.osc1Play), onLevel: (v) => editor.updateMainMixer(osc1Level: v)),
              _MiniMixerStrip(label: 'OSC2', active: editor.osc2Play, level: editor.osc2Level, compact: isNarrowPortrait, onToggle: () => editor.updateMainMixer(osc2Play: !editor.osc2Play), onLevel: (v) => editor.updateMainMixer(osc2Level: v)),
              _MiniMixerStrip(label: 'DRUM', active: editor.drumMixPlay, level: editor.drumTrackLevel, compact: isNarrowPortrait, onToggle: () => editor.updateMainMixer(drumPlay: !editor.drumMixPlay), onLevel: (v) => editor.updateMainMixer(drumLevel: v)),
              _MiniMixerStrip(label: 'STEP', active: editor.stepSeqMixPlay, level: editor.stepSeqLevel, compact: isNarrowPortrait, onToggle: () => editor.updateMainMixer(stepSeqPlay: !editor.stepSeqMixPlay), onLevel: (v) => editor.updateMainMixer(stepSeqLevel: v)),
            ],
          ),
        );

        return Column(
          children: [
            if (isWideLandscape) ...[
              assignPanel,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: tonePanel),
                  const SizedBox(width: 6),
                  Expanded(child: egPanel),
                  const SizedBox(width: 6),
                  Expanded(child: mixerPanel),
                ],
              ),
            ] else ...[
              // Mode Portrait: Gabungkan berpasangan padat berdampingan:
              // 1. Panel Assign (SW1 & SW2) + Mixer (OSC1 - OSC2 - Drum Track - Step Seq)
              Row(
                key: const ValueKey('prog_a1_portrait_assign_mixer_row'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: assignPanel),
                  const SizedBox(width: 5),
                  Expanded(child: mixerPanel),
                ],
              ),
              // 2. Tone Adjust (-64..+64) + EG Adjust (-64..+64)
              Row(
                key: const ValueKey('prog_a1_portrait_tone_eg_row'),
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: tonePanel),
                  const SizedBox(width: 5),
                  Expanded(child: egPanel),
                ],
              ),
            ],
            // Arp (1 Baris Horizontal Compact + Popup 1285 Preset + 12x64 Matrix dengan LOCK/UNLOCK)
            const ArpCompactEditorSection(panelId: 'a1_arp_section'),
          ],
        );
      },
    );
  }
}

String _fmtBipolar(double v) {
  final n = v.round();
  return n > 0 ? '+$n' : '$n';
}

/// Komponen Arpeggiator 1 Baris Horizontal Compact + Matriks 12×64 (dipakai di Tab A1 & Tab B3!).
class ArpCompactEditorSection extends StatelessWidget {
  final String panelId;
  final bool expandedMatrix;
  const ArpCompactEditorSection({
    super.key,
    required this.panelId,
    this.expandedMatrix = false,
  });

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final db = context.watch<VoiceDatabaseRepository>();
    final thumbSteps =
        Kross2Catalog.arpPresets[editor.arpPatternNumber.abs() % Kross2Catalog.arpPresets.length].steps;

    return CollapsiblePanel(
      panelId: panelId,
      title: 'Arpeggiator (1279 Presets) & 12×64 Step Matrix',
      icon: Icons.piano,
      accentColor: const Color(0xFF00E5FF),
      historyGroupKey: 'a1_arp',
      headerTrailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: editor.toggleArp,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: editor.arpOn ? const Color(0xFF00E5FF) : const Color(0xFF1A2233),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: editor.arpOn ? const Color(0xFF00E5FF) : const Color(0xFF28354E),
                  width: 0.8,
                ),
              ),
              child: Text(
                editor.arpOn ? 'ARP: ON' : 'ARP: OFF',
                style: TextStyle(
                  color: editor.arpOn ? Colors.black : Colors.white70,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => editor.updateArp(locked: !editor.arpMatrixLocked),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: editor.arpMatrixLocked ? const Color(0xFF3A231A) : const Color(0xFF103528),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: editor.arpMatrixLocked ? const Color(0xFFFFC107) : const Color(0xFF00E676),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    editor.arpMatrixLocked ? Icons.lock : Icons.lock_open,
                    size: 11,
                    color: editor.arpMatrixLocked ? const Color(0xFFFFC107) : const Color(0xFF00E676),
                  ),
                  const SizedBox(width: 3),
                  Text(
                    editor.arpMatrixLocked ? 'LOCK' : 'UNLOCK',
                    style: TextStyle(
                      color: editor.arpMatrixLocked ? const Color(0xFFFFC107) : const Color(0xFF00E676),
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1 Baris Horizontal Compact: Pattern + Res + Oct + Gate/Vel/Swing + Sort/Latch/KeySync/Keyboard
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Pattern Button -> Multi-Column Grid (1285 presets: UP..RANDOM + 0000..1279)
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () async {
                    await showMultiColumnPicker<int>(
                      context: context,
                      title: 'Pilih Arpeggio Pattern (0000–1279)',
                      selectedValue: editor.arpPatternNumber,
                      items: db.arpPatterns
                          .map((p) => PickerGridItem<int>(
                                value: p.number,
                                code: p.code,
                                title: p.name,
                                category: p.category,
                                badge: '${p.length}st',
                                leading: ArpPatternThumbnail(
                                  width: 28,
                                  height: 16,
                                  steps: Kross2Catalog
                                      .arpPresets[p.number.abs() % Kross2Catalog.arpPresets.length]
                                      .steps,
                                ),
                              ))
                          .toList(),
                      onSelectLive: (picked) {
                        final match = db.arpPatterns.firstWhere((p) => p.number == picked);
                        editor.updateArp(
                          patternNumber: match.number,
                          patternName: '${match.code}: ${match.name}',
                        );
                      },
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0E16),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF00E5FF), width: 0.9),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ArpPatternThumbnail(steps: thumbSteps),
                        const SizedBox(width: 6),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 160),
                          child: Text(
                            editor.arpPatternName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.grid_view, size: 14, color: Color(0xFF00E5FF)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _SimpleDropdown(
                  label: 'Res',
                  value: editor.arpResolution,
                  items: Kross2Protocol.arpResolutionOrder,
                  onChanged: (v) => editor.updateArp(resolution: v),
                ),
                const SizedBox(width: 6),
                SegmentedButton<int>(
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  segments: const [
                    ButtonSegment(value: 1, label: Text('1o', style: TextStyle(fontSize: 10))),
                    ButtonSegment(value: 2, label: Text('2o', style: TextStyle(fontSize: 10))),
                    ButtonSegment(value: 3, label: Text('3o', style: TextStyle(fontSize: 10))),
                    ButtonSegment(value: 4, label: Text('4o', style: TextStyle(fontSize: 10))),
                  ],
                  selected: {editor.arpOctave},
                  onSelectionChanged: (s) => editor.updateArp(octave: s.first),
                ),
                const SizedBox(width: 8),
                RotaryKnob(label: 'Gate', value: editor.arpGate.toDouble(), min: -64, max: 63, defaultValue: 0, markerValue: 0, size: 40, valueFormatter: _fmtBipolar, onChanged: (v) => editor.updateArp(gate: v.round())),
                RotaryKnob(label: 'Vel', value: editor.arpVelocity.toDouble(), min: -64, max: 63, defaultValue: 0, markerValue: 0, size: 40, valueFormatter: _fmtBipolar, onChanged: (v) => editor.updateArp(velocity: v.round())),
                RotaryKnob(label: 'Swing', value: editor.arpSwing.toDouble(), min: -64, max: 63, defaultValue: 0, markerValue: 0, size: 40, valueFormatter: _fmtBipolar, onChanged: (v) => editor.updateArp(swing: v.round())),
                const SizedBox(width: 6),
                _TinyToggleChip(label: 'Sort', active: editor.arpSort, onTap: () => editor.updateArp(sort: !editor.arpSort)),
                _TinyToggleChip(label: 'Latch', active: editor.arpLatch, onTap: () => editor.updateArp(latch: !editor.arpLatch)),
                _TinyToggleChip(label: 'KeySync', active: editor.arpKeySync, onTap: () => editor.updateArp(keySync: !editor.arpKeySync)),
                _TinyToggleChip(label: 'KBD', active: editor.arpKeyboard, onTap: () => editor.updateArp(keyboard: !editor.arpKeyboard)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // 12x64 Interactive Matrix tanpa nested vertical scroll agar drag vertikal tetap menggulir layar utama
          LayoutBuilder(
            builder: (context, constraints) {
              final cellW = expandedMatrix ? 24.0 : 20.0;
              final cellH = expandedMatrix ? 22.0 : 18.0;
              return Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFF090D15),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: editor.arpMatrixLocked ? const Color(0xFF25324B) : const Color(0xFF00E676),
                  ),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            const SizedBox(width: 34),
                            ...List.generate(64, (col) {
                              final isBeat = col % 4 == 0;
                              return SizedBox(
                                width: cellW + 2,
                                child: Text(
                                  isBeat ? '${col + 1}' : '·',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    color: isBeat ? const Color(0xFF00E5FF) : Colors.white24,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                        const SizedBox(height: 3),
                        ...List.generate(12, (row) {
                          return Row(
                            children: [
                              SizedBox(
                                width: 34,
                                child: Text(
                                  'T${(12 - row).toString().padLeft(2, '0')}',
                                  style: const TextStyle(fontSize: 9.5, color: Colors.white60, fontWeight: FontWeight.w700),
                                ),
                              ),
                              ...List.generate(64, (col) {
                                final active = editor.arpMatrix[row][col];
                                final beatShade = (col ~/ 4).isEven;
                                return GestureDetector(
                                  onTap: () => editor.toggleArpCell(row, col),
                                  child: Container(
                                    width: cellW,
                                    height: cellH,
                                    margin: const EdgeInsets.all(1),
                                    decoration: BoxDecoration(
                                      color: active
                                          ? const Color(0xFF00E5FF)
                                          : (beatShade ? const Color(0xFF161F30) : const Color(0xFF101522)),
                                      borderRadius: BorderRadius.circular(3.5),
                                      border: active
                                          ? Border.all(color: Colors.white70, width: 0.6)
                                          : null,
                                    ),
                                  ),
                                );
                              }),
                            ],
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// TAB A2. AUDIO / CONTROLLER (Header Global Audio In + 2 Kolom LINE & MIC)
// =============================================================================

class PlayAudioControllerTab extends StatelessWidget {
  final Kross2EditorState editor;
  final bool embeddedInScroll;
  const PlayAudioControllerTab({
    super.key,
    required this.editor,
    this.embeddedInScroll = false,
  });

  static const _busOpts = Kross2Protocol.audioInBusOptions;
  static const _fxCtrlOpts = Kross2Protocol.audioInFxCtrlOptions;
  static const _rtGroups = ['TONE 1', 'TONE 2', 'EFFECT', 'AUDIO IN 1', 'AUDIO IN 2', 'TEMPO'];

  static String _formatPan(double v) {
    final p = v.round().clamp(0, 127);
    if (p == 64) return 'C064';
    if (p < 64) return 'L${p.toString().padLeft(3, '0')}';
    return 'R${p.toString().padLeft(3, '0')}';
  }

  Widget _buildFxCtrlSelector({
    required String value,
    required Color accentColor,
    required ValueChanged<String> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'FX Control Bus',
          style: TextStyle(fontSize: 9.5, color: Colors.white60, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 3),
        Wrap(
          spacing: 4,
          children: _fxCtrlOpts.map((opt) {
            final selected = value == opt;
            return ChoiceChip(
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              label: Text(
                opt,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.black : Colors.white70,
                ),
              ),
              selected: selected,
              selectedColor: accentColor,
              backgroundColor: const Color(0xFF151C2C),
              onSelected: (_) => onChanged(opt),
            );
          }).toList(),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final isGlobal = editor.useGlobalAudioIn;
    final isMicActive = !isGlobal && editor.audioInSelectMic;
    final isLineActive = !isGlobal && !editor.audioInSelectMic;

    final globalHeader = CollapsiblePanel(
      panelId: 'a2_audio_global_header',
      title: 'Global Audio In Setting (02 00 01 00)',
      icon: Icons.settings_input_component,
      accentColor: const Color(0xFF00E5FF),
      headerTrailing: FilterChip(
        visualDensity: VisualDensity.compact,
        label: Text(
          isGlobal ? 'G-SET: ON' : 'G-SET: OFF',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: isGlobal ? Colors.black : Colors.white,
          ),
        ),
        selected: isGlobal,
        selectedColor: const Color(0xFF00E5FF),
        backgroundColor: const Color(0xFF1E2638),
        onSelected: (v) => editor.updateAudioIn(useGlobal: v),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Switch(
                value: isGlobal,
                activeThumbColor: const Color(0xFF00E5FF),
                onChanged: (v) => editor.updateAudioIn(useGlobal: v),
              ),
              const SizedBox(width: 4),
              const Flexible(
                child: Text(
                  'Use Global Audio In Setting',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          if (!isGlobal) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF121826),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Active Input:',
                    style: TextStyle(fontSize: 11, color: Colors.white70, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(Icons.cable, size: 14, color: isLineActive ? Colors.black : const Color(0xFF00E676)),
                    label: Text(
                      'LINE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: isLineActive ? Colors.black : Colors.white70,
                      ),
                    ),
                    selected: isLineActive,
                    selectedColor: const Color(0xFF00E676),
                    backgroundColor: const Color(0xFF1A2233),
                    onSelected: (_) => editor.updateAudioIn(selectMic: false),
                  ),
                  const SizedBox(width: 6),
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(Icons.mic, size: 14, color: isMicActive ? Colors.black : const Color(0xFFFFC107)),
                    label: Text(
                      'MIC',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: isMicActive ? Colors.black : Colors.white70,
                      ),
                    ),
                    selected: isMicActive,
                    selectedColor: const Color(0xFFFFC107),
                    backgroundColor: const Color(0xFF1A2233),
                    onSelected: (_) => editor.updateAudioIn(selectMic: true),
                  ),
                ],
              ),
            ),
          ] else
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF00E5FF).withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.35)),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.public, size: 14, color: Color(0xFF00E5FF)),
                  SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      'Mengikuti Global Setting — matikan G-Set untuk memilih jalur lokal LINE / MIC',
                      style: TextStyle(fontSize: 11, color: Color(0xFF80F2FF)),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );

    final col1Line = CollapsiblePanel(
      panelId: 'a2_audio_line',
      title: isLineActive
          ? 'Audio In — LINE (02 00 13 00) • AKTIF'
          : (isGlobal ? 'Audio In — LINE (Global)' : 'Audio In — LINE (02 00 13 00)'),
      icon: Icons.cable,
      accentColor: const Color(0xFF00E676),
      headerTrailing: FilterChip(
        visualDensity: VisualDensity.compact,
        label: Text(
          editor.linePlay ? 'PLAY' : 'MUTE',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: editor.linePlay ? Colors.black : Colors.white70,
          ),
        ),
        selected: editor.linePlay,
        selectedColor: const Color(0xFF00E676),
        backgroundColor: const Color(0xFF3A1D24),
        onSelected: (v) => editor.updateAudioIn(linePlay: v),
      ),
      child: Opacity(
        opacity: isGlobal ? 0.65 : 1.0,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                RotaryKnob(
                  label: 'Level',
                  value: editor.lineLevel.toDouble(),
                  size: 50,
                  accentColor: const Color(0xFF00E676),
                  onChanged: (v) => editor.updateAudioIn(lineLevel: v.round()),
                ),
                RotaryKnob(
                  key: const ValueKey('audio_in_line_pan_knob'),
                  label: 'Pan',
                  value: editor.linePan.toDouble(),
                  defaultValue: 64,
                  markerValue: 64,
                  size: 50,
                  accentColor: const Color(0xFF69F0AE),
                  valueFormatter: _formatPan,
                  onChanged: (v) => editor.updateAudioIn(linePan: v.round()),
                ),
                RotaryKnob(
                  label: 'Send 1 (MFX1)',
                  value: editor.lineSend1.toDouble(),
                  size: 50,
                  accentColor: const Color(0xFF00E5FF),
                  onChanged: (v) => editor.updateAudioIn(lineSend1: v.round()),
                ),
                RotaryKnob(
                  label: 'Send 2 (MFX2)',
                  value: editor.lineSend2.toDouble(),
                  size: 50,
                  accentColor: const Color(0xFF7C4DFF),
                  onChanged: (v) => editor.updateAudioIn(lineSend2: v.round()),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                _SimpleDropdown(
                  label: 'Bus Select',
                  value: editor.lineBus,
                  items: _busOpts,
                  onChanged: (v) => editor.updateAudioIn(lineBus: v),
                ),
                _buildFxCtrlSelector(
                  value: editor.lineFxCtrlBus,
                  accentColor: const Color(0xFF00E676),
                  onChanged: (v) => editor.updateAudioIn(lineFxCtrlBus: v),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    final col2Mic = CollapsiblePanel(
      panelId: 'a2_audio_mic',
      title: isMicActive
          ? 'Audio In — MIC (02 00 14 00) • AKTIF'
          : (isGlobal ? 'Audio In — MIC (Global)' : 'Audio In — MIC (02 00 14 00)'),
      icon: Icons.mic,
      accentColor: const Color(0xFFFFC107),
      headerTrailing: FilterChip(
        visualDensity: VisualDensity.compact,
        label: Text(
          editor.micPlay ? 'PLAY' : 'MUTE',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            color: editor.micPlay ? Colors.black : Colors.white70,
          ),
        ),
        selected: editor.micPlay,
        selectedColor: const Color(0xFFFFC107),
        backgroundColor: const Color(0xFF3A1D24),
        onSelected: (v) => editor.updateAudioIn(micPlay: v),
      ),
      child: Opacity(
        opacity: isGlobal ? 0.65 : 1.0,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // Referensi visual HW Analog Preamp (konsisten dengan panel fisik Korg KROSS 2)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RotaryKnob(
                      label: 'MIC Gain / Trim',
                      value: editor.micGainRef.toDouble(),
                      size: 50,
                      accentColor: const Color(0xFFFF8A65),
                      onChanged: (v) => editor.updateAudioIn(micGainRef: v.round()),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFF8A65).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFFFF8A65).withValues(alpha: 0.45)),
                      ),
                      child: const Text(
                        'HW Analog Preamp',
                        style: TextStyle(fontSize: 8.5, color: Color(0xFFFFAB91), fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                RotaryKnob(
                  label: 'Level',
                  value: editor.micLevel.toDouble(),
                  size: 50,
                  accentColor: const Color(0xFFFFC107),
                  onChanged: (v) => editor.updateAudioIn(micLevel: v.round()),
                ),
                RotaryKnob(
                  label: 'Pan',
                  value: editor.micPan.toDouble(),
                  defaultValue: 64,
                  markerValue: 64,
                  size: 50,
                  accentColor: const Color(0xFFFFD54F),
                  valueFormatter: _formatPan,
                  onChanged: (v) => editor.updateAudioIn(micPan: v.round()),
                ),
                RotaryKnob(
                  label: 'Send 1 (MFX1)',
                  value: editor.micSend1.toDouble(),
                  size: 50,
                  accentColor: const Color(0xFF00E5FF),
                  onChanged: (v) => editor.updateAudioIn(micSend1: v.round()),
                ),
                RotaryKnob(
                  label: 'Send 2 (MFX2)',
                  value: editor.micSend2.toDouble(),
                  size: 50,
                  accentColor: const Color(0xFF7C4DFF),
                  onChanged: (v) => editor.updateAudioIn(micSend2: v.round()),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                _SimpleDropdown(
                  label: 'Bus Select',
                  value: editor.micBus,
                  items: _busOpts,
                  onChanged: (v) => editor.updateAudioIn(micBus: v),
                ),
                _buildFxCtrlSelector(
                  value: editor.micFxCtrlBus,
                  accentColor: const Color(0xFFFFC107),
                  onChanged: (v) => editor.updateAudioIn(micFxCtrlBus: v),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    final col3Ctrl = CollapsiblePanel(
      panelId: 'a2_controller',
      title: 'Controller (SW1, SW2 & Realtime Group)',
      icon: Icons.gamepad,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SwChannelControlRow(
            swName: 'SW1',
            isOn: editor.sw1On,
            assignIndex: editor.sw1AssignIndex,
            assignOptions: Kross2Catalog.sw1Assignments,
            mode: editor.sw1Mode,
            accentColor: const Color(0xFF00E5FF),
            onChangedOn: (v) => editor.updateSw(sw1On: v),
            onSelectAssign: (idx) => editor.updateSw(sw1AssignIndex: idx),
            onSelectMode: (m) => editor.updateSw(sw1Mode: m),
          ),
          const SizedBox(height: 8),
          _SwChannelControlRow(
            swName: 'SW2',
            isOn: editor.sw2On,
            assignIndex: editor.sw2AssignIndex,
            assignOptions: Kross2Catalog.sw2Assignments,
            mode: editor.sw2Mode,
            accentColor: const Color(0xFFFFC107),
            onChangedOn: (v) => editor.updateSw(sw2On: v),
            onSelectAssign: (idx) => editor.updateSw(sw2AssignIndex: idx),
            onSelectMode: (m) => editor.updateSw(sw2Mode: m),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _SimpleDropdown(
                label: 'Realtime Control',
                value: editor.realtimeControlGroup,
                items: _rtGroups,
                onChanged: (v) => editor.updateAudioIn(realtimeGroup: v),
              ),
              // Tombol Octave dengan pilihan Off dan (-1)
              Container(
                key: const ValueKey('audio_ctrl_octave_selector'),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF0A0E16),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF28354E)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Octave: ',
                      style: TextStyle(fontSize: 10.5, color: Colors.white60, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 4),
                    ChoiceChip(
                      key: const ValueKey('audio_ctrl_octave_off'),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: Text(
                        'Off',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: !editor.rtOctaveOn ? Colors.black : Colors.white70,
                        ),
                      ),
                      selected: !editor.rtOctaveOn,
                      selectedColor: const Color(0xFF00E5FF),
                      backgroundColor: const Color(0xFF151C2C),
                      onSelected: (_) => editor.updateRealtimeControls(octaveOn: false),
                    ),
                    const SizedBox(width: 4),
                    ChoiceChip(
                      key: const ValueKey('audio_ctrl_octave_minus1'),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: Text(
                        '(-1)',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: editor.rtOctaveOn ? Colors.black : Colors.white70,
                        ),
                      ),
                      selected: editor.rtOctaveOn,
                      selectedColor: const Color(0xFFFFC107),
                      backgroundColor: const Color(0xFF151C2C),
                      onSelected: (_) => editor.updateRealtimeControls(octaveOn: true),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final col4Auto = CollapsiblePanel(
      panelId: 'a2_automation',
      title: 'Automation (4 Knobs)',
      icon: Icons.auto_graph,
      accentColor: const Color(0xFF7C4DFF),
      historyGroupKey: 'a2_automation',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          RotaryKnob(label: 'Cutoff', value: editor.autoCutoff.toDouble(), accentColor: const Color(0xFF7C4DFF), onChanged: (v) => editor.updateAutomation(cutoff: v.round())),
          RotaryKnob(label: 'Resonance', value: editor.autoResonance.toDouble(), accentColor: const Color(0xFF7C4DFF), onChanged: (v) => editor.updateAutomation(resonance: v.round())),
          RotaryKnob(label: 'EG Int', value: editor.autoEgInt.toDouble(), accentColor: const Color(0xFF7C4DFF), onChanged: (v) => editor.updateAutomation(egInt: v.round())),
          RotaryKnob(label: 'Release', value: editor.autoRelease.toDouble(), accentColor: const Color(0xFF7C4DFF), onChanged: (v) => editor.updateAutomation(release: v.round())),
          RotaryKnob(label: 'Attack', value: editor.autoAttack.toDouble(), accentColor: const Color(0xFF00E5FF), onChanged: (v) => editor.updateAutomation(attack: v.round())),
          RotaryKnob(label: 'Decay', value: editor.autoDecay.toDouble(), accentColor: const Color(0xFF00E5FF), onChanged: (v) => editor.updateAutomation(decay: v.round())),
          RotaryKnob(label: 'Sustain', value: editor.autoSustain.toDouble(), accentColor: const Color(0xFF00E5FF), onChanged: (v) => editor.updateAutomation(sustain: v.round())),
          RotaryKnob(
            label: 'Pan',
            value: editor.autoPan.toDouble(),
            defaultValue: 64,
            markerValue: 64,
            accentColor: const Color(0xFFFFC107),
            valueFormatter: (v) {
              final p = v.round();
              if (p == 64) return 'C064';
              return p < 64 ? 'L${p.toString().padLeft(3, '0')}' : 'R${p.toString().padLeft(3, '0')}';
            },
            onChanged: (v) => editor.updateAutomation(pan: v.round()),
          ),
        ],
      ),
    );

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        globalHeader,
        const SizedBox(height: 6),
        LayoutBuilder(
          builder: (ctx, c) {
            if (c.maxWidth >= 640) {
              return Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: col1Line),
                      const SizedBox(width: 6),
                      Expanded(child: col2Mic),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: col3Ctrl),
                      const SizedBox(width: 6),
                      Expanded(child: col4Auto),
                    ],
                  ),
                ],
              );
            }
            return Column(
              children: [
                col1Line,
                col2Mic,
                col3Ctrl,
                col4Auto,
              ],
            );
          },
        ),
      ],
    );

    if (embeddedInScroll) return content;
    return ListView(
      padding: const EdgeInsets.all(6),
      children: [content],
    );
  }
}

// =============================================================================
// TAB A3. REALTIME CONTROLS (Tone, Effect, Audio In)
// =============================================================================

class PlayRealtimeControlsTab extends StatelessWidget {
  final Kross2EditorState editor;
  final bool embeddedInScroll;
  const PlayRealtimeControlsTab({
    super.key,
    required this.editor,
    this.embeddedInScroll = false,
  });

  @override
  Widget build(BuildContext context) {
    final isLightTouch = editor.rtVelocityMode == 'Light' || editor.rtVelocityMode == 'Light Touch';

    final toneCol = CollapsiblePanel(
      panelId: 'a3_tone_section',
      title: '1. Tone (CC#74 · CC#71 · CC#73 · CC#72 · 0x4F)',
      icon: Icons.tune,
      historyGroupKey: 'a3_tone',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  isLightTouch ? 'Velocity: Light Touch (ON)' : 'Velocity: Normal Touch (OFF)',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: isLightTouch ? Colors.black : Colors.white70,
                  ),
                ),
                selected: isLightTouch,
                selectedColor: const Color(0xFF00E5FF),
                onSelected: (v) => editor.updateRealtimeControls(
                  velocityMode: v ? 'Light' : 'Normal',
                ),
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  editor.rtOctaveOn ? 'Octave: ON' : 'Octave: OFF',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: editor.rtOctaveOn ? Colors.black : Colors.white70,
                  ),
                ),
                selected: editor.rtOctaveOn,
                selectedColor: const Color(0xFF00E5FF),
                onSelected: (v) => editor.updateRealtimeControls(octaveOn: v),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              RotaryKnob(
                label: 'Cutoff',
                size: 54,
                value: editor.rtCutoff.toDouble(),
                onChanged: (v) => editor.updateRealtimeControls(cutoff: v.round()),
              ),
              RotaryKnob(
                label: 'Resonance',
                size: 54,
                value: editor.rtResonance.toDouble(),
                onChanged: (v) => editor.updateRealtimeControls(resonance: v.round()),
              ),
              RotaryKnob(
                label: 'Attack',
                size: 54,
                accentColor: const Color(0xFF7C4DFF),
                value: editor.rtAttack.toDouble(),
                onChanged: (v) => editor.updateRealtimeControls(attack: v.round()),
              ),
              RotaryKnob(
                label: 'Release',
                size: 54,
                accentColor: const Color(0xFF7C4DFF),
                value: editor.rtRelease.toDouble(),
                onChanged: (v) => editor.updateRealtimeControls(release: v.round()),
              ),
            ],
          ),
        ],
      ),
    );

    final fxCol = CollapsiblePanel(
      panelId: 'a3_effect_section',
      title: '2. Effect (0x4F: 03 Insert FX · 04 MFX2/Rev)',
      icon: Icons.auto_fix_high,
      accentColor: const Color(0xFFFFC107),
      historyGroupKey: 'a3_fx',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FilterChip(
            visualDensity: VisualDensity.compact,
            label: Text(editor.rtMasterFxOn ? 'Master FX: ON' : 'Master FX: OFF'),
            selected: editor.rtMasterFxOn,
            selectedColor: const Color(0xFFFFC107),
            onSelected: (v) => editor.updateRealtimeControls(masterFxOn: v),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              RotaryKnob(
                label: 'Insert FX',
                size: 56,
                accentColor: const Color(0xFFFFC107),
                value: editor.rtInsertFx.toDouble(),
                onChanged: (v) => editor.updateRealtimeControls(insertFx: v.round()),
              ),
              RotaryKnob(
                label: 'MFX2 / Reverb',
                size: 56,
                accentColor: const Color(0xFFFFC107),
                value: editor.rtMfx2Reverb.toDouble(),
                onChanged: (v) => editor.updateRealtimeControls(mfx2Reverb: v.round()),
              ),
            ],
          ),
        ],
      ),
    );

    final fxCtrlTitle = Kross2Protocol.vocoderFxControlTitle(editor.rtVocoderPreset);

    final audioCol = CollapsiblePanel(
      panelId: 'a3_audio_section',
      title: '3. Audio IN & Vocoder / ARP (0x4F · CC#01)',
      icon: Icons.mic,
      accentColor: const Color(0xFF00E676),
      historyGroupKey: 'a3_audio',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                visualDensity: VisualDensity.compact,
                label: Text(editor.rtAudioInOn ? 'Audio In: ON' : 'Audio In: OFF'),
                selected: editor.rtAudioInOn,
                selectedColor: const Color(0xFF00E676),
                onSelected: (v) => editor.updateRealtimeControls(audioInOn: v),
              ),
              SegmentedButton<bool>(
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(value: true, label: Text('MIC')),
                  ButtonSegment(value: false, label: Text('LINE')),
                ],
                selected: {editor.rtAudioIsMic},
                onSelectionChanged: (s) => editor.updateRealtimeControls(audioIsMic: s.first),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RotaryKnob(
                label: 'Gain',
                size: 56,
                accentColor: const Color(0xFF00E676),
                value: editor.rtAudioGain.toDouble(),
                valueFormatter: (v) => Kross2Protocol.formatAudioGainLabel(v.round()),
                onChanged: (v) => editor.updateRealtimeControls(audioGain: v.round()),
              ),
              RotaryKnob(
                label: 'MFX2 / Reverb',
                size: 56,
                accentColor: const Color(0xFF00E676),
                value: editor.rtAudioMfx2Reverb.toDouble(),
                onChanged: (v) => editor.updateRealtimeControls(audioMfx2Reverb: v.round()),
              ),
              RotaryKnob(
                label: fxCtrlTitle,
                size: 56,
                accentColor: const Color(0xFF00E5FF),
                value: editor.rtFxControl.toDouble(),
                valueFormatter: (v) =>
                    Kross2Protocol.formatVocoderFxControlValue(editor.rtVocoderPreset, v.round()),
                onChanged: (v) => editor.updateRealtimeControls(fxControl: v.round()),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _SimpleDropdown(
            label: 'Vocoder Preset',
            value: Kross2Protocol.vocoderPresets.contains(editor.rtVocoderPreset)
                ? editor.rtVocoderPreset
                : 'Off',
            items: Kross2Protocol.vocoderPresets,
            onChanged: (v) => editor.updateRealtimeControls(vocoderPreset: v),
          ),
          const Divider(height: 18, color: Colors.white12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(
                  backgroundColor: editor.tapFlashActive
                      ? const Color(0xFF00E5FF)
                      : const Color(0xFF1F2B42),
                  foregroundColor: editor.tapFlashActive
                      ? Colors.black
                      : const Color(0xFF00E5FF),
                ),
                onPressed: editor.tapTempo,
                icon: const Icon(Icons.touch_app, size: 16),
                label: const Text('TAP', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
              RotaryKnob(
                label: 'Tempo',
                size: 54,
                min: 40,
                max: 300,
                defaultValue: 120,
                accentColor: const Color(0xFF00E5FF),
                value: editor.tempoBpm,
                valueFormatter: (v) => v.toStringAsFixed(2),
                onChanged: (v) => editor.setTempoBpm(v),
              ),
              RotaryKnob(
                label: 'ARP-Gate',
                size: 54,
                min: -64,
                max: 63,
                defaultValue: 0,
                markerValue: 0,
                accentColor: const Color(0xFFFFC107),
                value: (editor.mode == 'COMBI' ? editor.combiArpGate : editor.arpGate).toDouble(),
                valueFormatter: _fmtBipolar,
                onChanged: (v) => editor.mode == 'COMBI'
                    ? editor.updateCombiArpMaster(gate: v.round())
                    : editor.updateArp(gate: v.round()),
              ),
            ],
          ),
        ],
      ),
    );

    final body = LayoutBuilder(
      builder: (_, c) {
        if (c.maxWidth >= 860) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: toneCol),
              const SizedBox(width: 6),
              Expanded(child: fxCol),
              const SizedBox(width: 6),
              Expanded(child: audioCol),
            ],
          );
        }
        return Column(children: [toneCol, fxCol, audioCol]);
      },
    );

    if (embeddedInScroll) return body;
    return ListView(
      padding: const EdgeInsets.all(6),
      children: [body],
    );
  }
}

class _MiniMixerStrip extends StatelessWidget {
  final String label;
  final bool active;
  final int level;
  final bool compact;
  final VoidCallback onToggle;
  final ValueChanged<int> onLevel;

  const _MiniMixerStrip({
    required this.label,
    required this.active,
    required this.level,
    this.compact = false,
    required this.onToggle,
    required this.onLevel,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: compact ? 50 : 58,
      child: Column(
        children: [
          GestureDetector(
            onTap: onToggle,
            child: Container(
              padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 6, vertical: 2.5),
              decoration: BoxDecoration(
                color: active ? const Color(0xFF00E676) : const Color(0xFFFF5252),
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                active ? 'PLAY' : 'MUTE',
                style: TextStyle(color: active ? Colors.black : Colors.white, fontSize: compact ? 8 : 9, fontWeight: FontWeight.w900),
              ),
            ),
          ),
          const SizedBox(height: 3),
          RotaryKnob(
            label: label,
            value: level.toDouble(),
            min: 0,
            max: 127,
            defaultValue: 127,
            markerValue: 64,
            size: compact ? 32 : 40,
            accentColor: active ? const Color(0xFF00E676) : Colors.white38,
            onChanged: (v) => onLevel(v.round()),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _MixerQuickLevelChip(label: '64', selected: level == 64, onTap: () => onLevel(64)),
              const SizedBox(width: 3),
              _MixerQuickLevelChip(label: '127', selected: level == 127, onTap: () => onLevel(127)),
            ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tombol cepat level Mixer: 64 (0x40, unity) atau 127 (0x7F, maksimum).
class _MixerQuickLevelChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _MixerQuickLevelChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFFFFD54F) : const Color(0xFF1A2233),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: const Color(0xFF3A4A66)),
        ),
        child: Text(
          label,
          style: TextStyle(color: selected ? Colors.black : Colors.white70, fontSize: 8.5, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

class _TinyToggleChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _TinyToggleChip({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: FilterChip(
        visualDensity: VisualDensity.compact,
        label: Text(label, style: const TextStyle(fontSize: 10.5)),
        selected: active,
        selectedColor: const Color(0xFF00E5FF),
        labelStyle: TextStyle(color: active ? Colors.black : Colors.white70, fontWeight: FontWeight.bold),
        onSelected: (_) => onTap(),
      ),
    );
  }
}

/// Baris 3-Kontrol Terpadu untuk SW1 / SW2:
/// 1. Tombol Aktivasi (mendukung Toggle klik-kunci & Momentary tahan-ON / lepas-OFF)
/// 2. Selector Assign (0..5 -> SysEx 02 00 01 00 06/07)
/// 3. Selector Mode (Momentary=00 / Toggle=01 -> SysEx 02 00 01 00 0A/0B)
class _SwChannelControlRow extends StatelessWidget {
  final String swName;
  final bool isOn;
  final int assignIndex;
  final List<String> assignOptions;
  final String mode; // 'Toggle' atau 'Momentary'
  final Color accentColor;
  final bool compact;
  final ValueChanged<bool> onChangedOn;
  final ValueChanged<int> onSelectAssign;
  final ValueChanged<String> onSelectMode;

  const _SwChannelControlRow({
    required this.swName,
    required this.isOn,
    required this.assignIndex,
    required this.assignOptions,
    required this.mode,
    required this.accentColor,
    this.compact = false,
    required this.onChangedOn,
    required this.onSelectAssign,
    required this.onSelectMode,
  });

  @override
  Widget build(BuildContext context) {
    final isMomentary = mode == 'Momentary';

    return Container(
      width: compact ? double.infinity : null,
      padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 8, vertical: compact ? 4 : 6),
      decoration: BoxDecoration(
        color: const Color(0xFF0C111C),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isOn ? accentColor : const Color(0xFF23304A),
          width: isOn ? 1.3 : 0.9,
        ),
      ),
      child: Wrap(
        spacing: compact ? 4 : 6,
        runSpacing: compact ? 4 : 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // 1. Tombol Aktivasi ON/OFF (Toggle vs Momentary)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: isMomentary ? null : () => onChangedOn(!isOn),
            onTapDown: isMomentary ? (_) => onChangedOn(true) : null,
            onTapUp: isMomentary ? (_) => onChangedOn(false) : null,
            onTapCancel: isMomentary ? () => onChangedOn(false) : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 90),
              padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 10, vertical: compact ? 4 : 6),
              decoration: BoxDecoration(
                color: isOn ? accentColor : const Color(0xFF192233),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: accentColor, width: 1.0),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isMomentary ? Icons.touch_app : Icons.power_settings_new,
                    size: compact ? 11 : 13,
                    color: isOn ? Colors.black : accentColor,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    '$swName: ${isOn ? "ON" : "OFF"}',
                    style: TextStyle(
                      fontSize: compact ? 9.5 : 11,
                      fontWeight: FontWeight.w900,
                      color: isOn ? Colors.black : Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 2. Selector Assign (0..5)
          _SwAssignBrowseButton(
            label: 'Assign',
            currentIndex: assignIndex,
            options: assignOptions,
            accentColor: accentColor,
            compact: compact,
            onSelectIndex: onSelectAssign,
          ),

          // 3. Tombol Selector Mode (Toggle=00 / Momentary=01)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: SegmentedButton<String>(
              style: ButtonStyle(
                visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: WidgetStateProperty.all(
                  TextStyle(fontSize: compact ? 9 : 10, fontWeight: FontWeight.w800),
                ),
              ),
              segments: [
                ButtonSegment(value: 'Toggle', label: Text(compact ? 'Tgl' : 'Toggle')),
                ButtonSegment(value: 'Momentary', label: Text(compact ? 'Mom' : 'Momentary')),
              ],
              selected: {isMomentary ? 'Momentary' : 'Toggle'},
              onSelectionChanged: (s) => onSelectMode(s.first),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tombol & Popup Browse Preset Assign SW1 / SW2 (tepat 6 opsi resmi Korg KROSS 2: 0..5).
/// Mengirim SysEx live saat diklik dan tetap terbuka sampai tombol BACK ditekan.
class _SwAssignBrowseButton extends StatelessWidget {
  final String label;
  final int currentIndex;
  final List<String> options;
  final Color accentColor;
  final bool compact;
  final ValueChanged<int> onSelectIndex;

  const _SwAssignBrowseButton({
    required this.label,
    required this.currentIndex,
    required this.options,
    required this.accentColor,
    this.compact = false,
    required this.onSelectIndex,
  });

  @override
  Widget build(BuildContext context) {
    final safeIdx = currentIndex.clamp(0, options.length - 1);
    final currentText = options[safeIdx];

    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: () async {
        await showMultiColumnPicker<int>(
          context: context,
          title: '$label (0–5 · Resmi KORG KROSS 2)',
          selectedValue: safeIdx,
          items: List.generate(
            options.length,
            (i) => PickerGridItem<int>(
              value: i,
              code: '0$i',
              title: options[i],
              category: 'Controller',
              badge: 'SysEx 0x0$i',
            ),
          ),
          onSelectLive: (pickedIdx) {
            onSelectIndex(pickedIdx);
          },
        );
      },
      child: Container(
        constraints: BoxConstraints(maxWidth: compact ? 136 : 240),
        padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10, vertical: compact ? 4 : 6),
        decoration: BoxDecoration(
          color: const Color(0xFF0A0E16),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: accentColor, width: 0.9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!compact)
              Text(
                '$label: ',
                style: const TextStyle(fontSize: 10.5, color: Colors.white60, fontWeight: FontWeight.bold),
              ),
            Flexible(
              child: Text(
                '$safeIdx: $currentText',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: compact ? 9.5 : 11.5, color: accentColor, fontWeight: FontWeight.w900),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.grid_view_rounded, size: compact ? 12 : 14, color: accentColor),
          ],
        ),
      ),
    );
  }
}

class _SimpleDropdown extends StatelessWidget {
  final String label;
  final String value;
  final List<String> items;
  final ValueChanged<String> onChanged;
  const _SimpleDropdown({required this.label, required this.value, required this.items, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final safeVal = items.contains(value) ? value : items.first;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0E16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF28354E)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$label ', style: const TextStyle(fontSize: 11, color: Colors.white60, fontWeight: FontWeight.bold)),
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: safeVal,
                isDense: true,
                dropdownColor: const Color(0xFF151D2C),
                items: items.map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontSize: 11.5)))).toList(),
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

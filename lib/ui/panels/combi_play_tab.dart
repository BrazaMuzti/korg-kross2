import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/kross2/kross2_effects_catalog.dart';
import '../../core/kross2/kross2_protocol.dart';
import '../../data/repositories/voice_database_repository.dart';
import '../../state/kross2_editor_state.dart';
import '../widgets/browse_prog_dialog.dart';
import '../widgets/collapsible_panel.dart';
import '../widgets/knobs_and_graphs.dart';
import '../widgets/multi_column_picker.dart';
import '../widgets/reaper_16ch_mixer.dart';
import 'play_page.dart';

/// Menu Combi -> Tab `A. Play` dengan 4 sub-tab (dikendalikan dari 1 baris navigasi terpadu Combi):
/// 0. `16 Timbre Live Mixer` (Mini Monitor Ringkas + 16-Ch Responsif + Select Program / Pad Sampler / Step)
/// 1. `Arp` (Arpeggiator Pattern A & B + Run 1-16 A/B + Gate/Velocity/Swing)
/// 2. `Audio / Controller` (identik dengan Menu Prog -> A. Play -> A2. Audio / Controller)
/// 3. `Realtime Controls` (identik dengan Menu Prog -> A. Play -> A3. Realtime Controls)
class CombiPlayTab extends StatelessWidget {
  final Kross2EditorState editor;
  final int subTabIndex;

  const CombiPlayTab({
    super.key,
    required this.editor,
    this.subTabIndex = 0,
  });

  static const List<String> subTabLabels = [
    '16 Timbre Live Mixer',
    'Arp',
    'Audio / Controller',
    'Realtime Controls',
  ];

  @override
  Widget build(BuildContext context) {
    return IndexedStack(
      index: subTabIndex.clamp(0, 3),
      children: [
        _CombiMixerSubTab(editor: editor),
        CombiArpSubTab(editor: editor),
        PlayAudioControllerTab(editor: editor),
        PlayRealtimeControlsTab(editor: editor),
      ],
    );
  }
}

// =============================================================================
// SUB-TAB 1: 16 TIMBRE LIVE MIXER + MINI MONITOR RINGKAS
// =============================================================================

class _CombiMixerSubTab extends StatelessWidget {
  final Kross2EditorState editor;

  const _CombiMixerSubTab({required this.editor});

  void _cycleStatus(int timbreIndex) {
    final t = editor.combiTimbres[timbreIndex];
    const next = {'INT': 'EXT', 'EXT': 'OFF', 'OFF': 'INT'};
    editor.updateCombiTimbre(timbreIndex, status: next[t.status] ?? 'INT');
  }

  void _openProgramPicker(BuildContext context, int timbreIndex) {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => BrowseProgDialog(targetTimbreIndex: timbreIndex),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final isLandscape = screen.width > screen.height;
    final desktop = ReaperSixteenChannelMixer.isDesktopPlatform;

    Widget buildMixer(BuildContext ctx) {
      return ReaperSixteenChannelMixer(
        channels: editor.combiTimbres,
        keyPrefix: 'combi',
        channelPrefix: 'T',
        accentColor: const Color(0xFF00E5FF),
        headerTitle: '16 Timbre Live Mixer (Status INT/OFF/EXT - Volume - Pan - Mute/Solo)',
        onCycleStatus: _cycleStatus,
        onSelectProgram: (i) => _openProgramPicker(ctx, i),
        onTogglePadSampler: (i) => editor.updateCombiTimbre(
          i,
          padSamplerOn: !editor.combiTimbres[i].padSamplerOn,
        ),
        onToggleStepSeq: (i) => editor.updateCombiTimbre(
          i,
          stepSeqOn: !editor.combiTimbres[i].stepSeqOn,
        ),
        onPanChanged: (i, p) => editor.updateCombiTimbre(i, pan: p),
        onVolumeChanged: (i, v) => editor.updateCombiTimbre(i, volume: v),
        onToggleMute: (i) => editor.updateCombiTimbre(
          i,
          muted: !editor.combiTimbres[i].muted,
        ),
        onToggleSolo: (i) => editor.updateCombiTimbre(
          i,
          solo: !editor.combiTimbres[i].solo,
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final singleScreenLandscape =
            constraints.maxWidth >= 680 && isLandscape && constraints.hasBoundedHeight;

        if (singleScreenLandscape) {
          final ultraShort = constraints.maxHeight < 290;
          final padH = desktop ? 4.0 : 5.0;
          final padV = desktop ? 3.0 : (ultraShort ? 2.5 : 4.0);
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
            child: Column(
              children: [
                _CombiMiniStatusMonitor(
                  editor: editor,
                  compactOneLine: true,
                  ultraCompact: ultraShort || desktop,
                ),
                SizedBox(height: desktop ? 3 : (ultraShort ? 2 : 4)),
                Expanded(child: buildMixer(context)),
              ],
            ),
          );
        }

        return ListView(
          padding: EdgeInsets.all(desktop ? 5 : 6),
          children: [
            _CombiMiniStatusMonitor(editor: editor),
            const SizedBox(height: 6),
            buildMixer(context),
          ],
        );
      },
    );
  }
}

/// Mini Monitor Ringkas di atas 16 Timbre Live Mixer:
/// Menampilkan status real-time Timbre Mixer, ARP A & ARP B (Pat, Res, Oct), dan IFX1–5 & MFX.
class _CombiMiniStatusMonitor extends StatelessWidget {
  final Kross2EditorState editor;
  final bool compactOneLine;
  final bool ultraCompact;

  const _CombiMiniStatusMonitor({
    required this.editor,
    this.compactOneLine = false,
    this.ultraCompact = false,
  });

  @override
  Widget build(BuildContext context) {
    final activeInt = editor.combiTimbres.where((t) => t.status == 'INT' && !t.muted).length;
    final activeExt = editor.combiTimbres.where((t) => t.status == 'EXT').length;
    final mutedCount = editor.combiTimbres.where((t) => t.muted).length;
    final soloCount = editor.combiTimbres.where((t) => t.solo).length;
    final samplerCount = editor.combiTimbres.where((t) => t.padSamplerOn).length;
    final stepCount = editor.combiTimbres.where((t) => t.stepSeqOn).length;

    if (compactOneLine) {
      // 1 baris ultra-padat untuk mode Landscape 1-Screen Reaper Mixer (Windows/Linux & Android Landscape)
      final activeIfxCount = editor.ifxSlots.where((f) => f.enabled).length;
      final activeMfxCount = editor.mfxSlots.where((f) => f.enabled).length;
      return Container(
        key: const ValueKey('combi_unified_mini_monitor'),
        width: double.infinity,
        padding: EdgeInsets.symmetric(
          horizontal: ultraCompact ? 5 : 6,
          vertical: ultraCompact ? 2.5 : 3.5,
        ),
        decoration: BoxDecoration(
          color: const Color(0xFF0E1422),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF253452)),
        ),
        child: Row(
          children: [
            // 1. Timbre Mixer summary
            Expanded(
              flex: 34,
              child: Container(
                key: const ValueKey('combi_monitor_timbre'),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF0A0F1B),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.equalizer, size: 11, color: Color(0xFF00E5FF)),
                    const SizedBox(width: 4),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _MonitorChip(label: 'INT:$activeInt', color: const Color(0xFF00E676)),
                            const SizedBox(width: 3),
                            _MonitorChip(label: 'EXT:$activeExt', color: const Color(0xFF00E5FF)),
                            const SizedBox(width: 3),
                            _MonitorChip(label: 'M:$mutedCount', color: const Color(0xFFFF5252)),
                            const SizedBox(width: 3),
                            _MonitorChip(label: 'S:$soloCount', color: const Color(0xFFFFC107)),
                            if (samplerCount > 0) ...[
                              const SizedBox(width: 3),
                              _MonitorChip(label: 'P:$samplerCount', color: const Color(0xFFE040FB)),
                            ],
                            if (stepCount > 0) ...[
                              const SizedBox(width: 3),
                              _MonitorChip(label: 'St:$stepCount', color: const Color(0xFF7C4DFF)),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
            // 2. ARP A & ARP B summary
            Expanded(
              flex: 34,
              child: Container(
                key: const ValueKey('combi_monitor_arp'),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF0A0F1B),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFFFFC107).withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.waves, size: 11, color: Color(0xFFFFC107)),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        'A:${editor.combiArpA.run ? "ON" : "off"} ${editor.combiArpA.resolution} O${editor.combiArpA.octave}  ·  B:${editor.combiArpB.run ? "ON" : "off"} ${editor.combiArpB.resolution} O${editor.combiArpB.octave}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFFFD54F),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
            // 3. IFX1–5 & MFX summary
            Expanded(
              flex: 32,
              child: Container(
                key: const ValueKey('combi_monitor_fx'),
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF0A0F1B),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.35)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.auto_fix_high, size: 11, color: Color(0xFF00E676)),
                    const SizedBox(width: 4),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _MonitorFxPill(
                              label: 'IFX $activeIfxCount/5',
                              active: activeIfxCount > 0,
                              color: const Color(0xFF00E5FF),
                            ),
                            const SizedBox(width: 3),
                            _MonitorFxPill(
                              label: 'MFX $activeMfxCount/2',
                              active: activeMfxCount > 0,
                              color: const Color(0xFFFFC107),
                            ),
                            for (final f in editor.ifxSlots.where((s) => s.enabled).take(2)) ...[
                              const SizedBox(width: 3),
                              _MonitorFxPill(
                                label: '${f.slot}:${Kross2Catalog.effectById(f.effectTypeId).code}',
                                active: true,
                                color: const Color(0xFF00E5FF),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    final timbreCard = _MiniMonitorCard(
      key: const ValueKey('combi_monitor_timbre'),
      title: 'Timbre Mixer',
      icon: Icons.equalizer,
      accent: const Color(0xFF00E5FF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _MonitorChip(label: 'INT:$activeInt', color: const Color(0xFF00E676)),
              _MonitorChip(label: 'EXT:$activeExt', color: const Color(0xFF00E5FF)),
              _MonitorChip(label: 'M:$mutedCount', color: const Color(0xFFFF5252)),
              _MonitorChip(label: 'S:$soloCount', color: const Color(0xFFFFC107)),
              if (samplerCount > 0)
                _MonitorChip(label: 'PAD:$samplerCount', color: const Color(0xFFE040FB)),
              if (stepCount > 0)
                _MonitorChip(label: 'STEP:$stepCount', color: const Color(0xFF7C4DFF)),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 22,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: editor.combiTimbres.map((t) {
                final ratio = t.muted || t.status == 'OFF' ? 0.08 : (t.volume / 127.0).clamp(0.1, 1.0);
                final barColor = t.solo
                    ? const Color(0xFFFFC107)
                    : t.padSamplerOn
                        ? const Color(0xFFE040FB)
                        : (t.muted || t.status == 'OFF')
                            ? Colors.white24
                            : const Color(0xFF00E5FF);
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: FractionallySizedBox(
                      heightFactor: ratio,
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        decoration: BoxDecoration(
                          color: barColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );

    final arpCard = _MiniMonitorCard(
      key: const ValueKey('combi_monitor_arp'),
      title: 'ARP A & ARP B',
      icon: Icons.waves,
      accent: const Color(0xFFFFC107),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ArpMonitorSummaryRow(unit: editor.combiArpA, accent: const Color(0xFF00E5FF)),
          const SizedBox(height: 4),
          _ArpMonitorSummaryRow(unit: editor.combiArpB, accent: const Color(0xFFFFC107)),
        ],
      ),
    );

    final fxCard = _MiniMonitorCard(
      key: const ValueKey('combi_monitor_fx'),
      title: 'IFX1–5 & MFX',
      icon: Icons.auto_fix_high,
      accent: const Color(0xFF00E676),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final f in editor.ifxSlots)
                _MonitorFxPill(
                  label: '${f.slot}:${Kross2Catalog.effectById(f.effectTypeId).code}',
                  active: f.enabled,
                  color: const Color(0xFF00E5FF),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final f in editor.mfxSlots)
                _MonitorFxPill(
                  label: '${f.slot}:${Kross2Catalog.effectById(f.effectTypeId).code}',
                  active: f.enabled,
                  color: const Color(0xFFFFC107),
                ),
            ],
          ),
        ],
      ),
    );

    return Container(
      key: const ValueKey('combi_unified_mini_monitor'),
      width: double.infinity,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1422),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF253452)),
      ),
      child: LayoutBuilder(
        builder: (_, box) {
          if (box.maxWidth >= 820) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 34, child: timbreCard),
                const SizedBox(width: 6),
                Expanded(flex: 33, child: arpCard),
                const SizedBox(width: 6),
                Expanded(flex: 33, child: fxCard),
              ],
            );
          }
          // Mode Portrait: Gabungkan 'Timbre Mixer' + 'ARP A & ARP B' + 'IFX1-5 & MFX' dalam 1 panel padat
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: timbreCard),
                  const SizedBox(width: 5),
                  Expanded(child: arpCard),
                ],
              ),
              const SizedBox(height: 5),
              fxCard,
            ],
          );
        },
      ),
    );
  }
}

class _MiniMonitorCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accent;
  final Widget child;

  const _MiniMonitorCard({
    super.key,
    required this.title,
    required this.icon,
    required this.accent,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0F1B),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: accent),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: accent,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
  }
}

class _ArpMonitorSummaryRow extends StatelessWidget {
  final CombiArpUnitConfig unit;
  final Color accent;

  const _ArpMonitorSummaryRow({required this.unit, required this.accent});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          decoration: BoxDecoration(
            color: unit.run ? accent : const Color(0xFF1A2233),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            'ARP ${unit.id}',
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w900,
              color: unit.run ? Colors.black : Colors.white54,
            ),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            '${unit.patternName} · ${unit.resolution} · O${unit.octave}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 9, color: accent, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _MonitorChip extends StatelessWidget {
  final String label;
  final Color color;

  const _MonitorChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.5), width: 0.8),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}

class _MonitorFxPill extends StatelessWidget {
  final String label;
  final bool active;
  final Color color;

  const _MonitorFxPill({required this.label, required this.active, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: active ? color.withValues(alpha: 0.2) : const Color(0xFF151C2B),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: active ? color : const Color(0xFF28354E),
          width: 0.8,
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 8.5,
          fontWeight: FontWeight.w800,
          color: active ? Colors.white : Colors.white38,
        ),
      ),
    );
  }
}

// =============================================================================
// SUB-TAB 2: ARP (ARPEGGIATOR PATTERN A & B)
// =============================================================================

class CombiArpSubTab extends StatelessWidget {
  final Kross2EditorState editor;

  const CombiArpSubTab({super.key, required this.editor});

  static String _fmtSigned(double v) {
    final n = v.round();
    return n > 0 ? '+$n' : '$n';
  }

  /// Susun daftar 1285 pola Arpeggiator (`Preset: UP`, `Preset: Down`, `Preset: ALT1`,
  /// `Preset: ALT2`, `Preset: Random`, serta `0000: InitArpPattern` – `1279: InitArpPattern` / DB).
  List<PickerGridItem<int>> _buildArpPatternItems(VoiceDatabaseRepository db) {
    final dbByNum = {for (final p in db.arpPatterns) p.number: p};
    final items = <PickerGridItem<int>>[];

    const presets = [
      (-5, 'UP', 'Preset: UP'),
      (-4, 'DOWN', 'Preset: Down'),
      (-3, 'ALT1', 'Preset: ALT1'),
      (-2, 'ALT2', 'Preset: ALT2'),
      (-1, 'RANDOM', 'Preset: Random'),
    ];
    for (final p in presets) {
      items.add(
        PickerGridItem<int>(
          value: p.$1,
          code: p.$2,
          title: p.$3,
          category: 'Preset',
          badge: '16st',
          leading: ArpPatternThumbnail(
            width: 28,
            height: 16,
            steps: Kross2Catalog.arpPresets[(p.$1 + 5).clamp(0, 4)].steps,
          ),
        ),
      );
    }

    for (int i = 0; i <= 1279; i++) {
      final dbItem = dbByNum[i];
      final code = i.toString().padLeft(4, '0');
      final name = dbItem != null ? dbItem.name : 'InitArpPattern';
      final cat = dbItem != null && dbItem.category.isNotEmpty ? dbItem.category : 'Init';
      final len = dbItem?.length ?? 16;
      items.add(
        PickerGridItem<int>(
          value: i,
          code: code,
          title: '$code: $name',
          category: cat,
          badge: '${len}st',
          leading: ArpPatternThumbnail(
            width: 28,
            height: 16,
            steps: Kross2Catalog.arpPresets[i % Kross2Catalog.arpPresets.length].steps,
          ),
        ),
      );
    }
    return items;
  }

  Future<void> _pickArpPattern(BuildContext context, CombiArpUnitConfig unit) async {
    final db = context.read<VoiceDatabaseRepository>();
    final items = _buildArpPatternItems(db);
    await showMultiColumnPicker<int>(
      context: context,
      title: 'Arpeggiator ${unit.id} Pattern (Preset & 0000–1279)',
      selectedValue: unit.patternNumber,
      items: items,
      onSelectLive: (picked) {
        final match = items.firstWhere((it) => it.value == picked);
        editor.updateCombiArpUnit(
          unit.id,
          patternNumber: match.value,
          patternName: match.title,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final runACount = editor.combiTimbres.where((t) => t.arpRunA).length;
    final runBCount = editor.combiTimbres.where((t) => t.arpRunB).length;

    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        // 1. Monitor Pattern A & B + Master Knobs (Gate, Velocity, Swing)
        CollapsiblePanel(
          panelId: 'combi_arp_monitor_master',
          title: 'Monitor Pattern A & B · Master Arp Control (Gate · Velocity · Swing)',
          icon: Icons.waves,
          accentColor: const Color(0xFF00E5FF),
          child: LayoutBuilder(
            builder: (_, box) {
              final monA = _ArpPatternMonitorBox(
                unit: editor.combiArpA,
                assignedCount: runACount,
                accent: const Color(0xFF00E5FF),
                onToggleRun: () => editor.updateCombiArpUnit('A', run: !editor.combiArpA.run),
              );
              final monB = _ArpPatternMonitorBox(
                unit: editor.combiArpB,
                assignedCount: runBCount,
                accent: const Color(0xFFFFC107),
                onToggleRun: () => editor.updateCombiArpUnit('B', run: !editor.combiArpB.run),
              );
              final knobs = Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  RotaryKnob(
                    label: 'Gate',
                    min: -64,
                    max: 63,
                    defaultValue: 0,
                    markerValue: 0,
                    size: 48,
                    accentColor: const Color(0xFF00E5FF),
                    value: editor.combiArpGate.toDouble(),
                    valueFormatter: _fmtSigned,
                    onChanged: (v) => editor.updateCombiArpMaster(gate: v.round()),
                  ),
                  RotaryKnob(
                    label: 'Velocity',
                    min: -64,
                    max: 63,
                    defaultValue: 0,
                    markerValue: 0,
                    size: 48,
                    accentColor: const Color(0xFFFFC107),
                    value: editor.combiArpVelocity.toDouble(),
                    valueFormatter: _fmtSigned,
                    onChanged: (v) => editor.updateCombiArpMaster(velocity: v.round()),
                  ),
                  RotaryKnob(
                    label: 'Swing',
                    min: -64,
                    max: 63,
                    defaultValue: 0,
                    markerValue: 0,
                    size: 48,
                    accentColor: const Color(0xFF00E676),
                    value: editor.combiArpSwing.toDouble(),
                    valueFormatter: _fmtSigned,
                    onChanged: (v) => editor.updateCombiArpMaster(swing: v.round()),
                  ),
                ],
              );

              if (box.maxWidth >= 820) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(flex: 35, child: monA),
                    const SizedBox(width: 8),
                    Expanded(flex: 35, child: monB),
                    const SizedBox(width: 10),
                    Expanded(flex: 30, child: Center(child: knobs)),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  monA,
                  const SizedBox(height: 6),
                  monB,
                  const SizedBox(height: 10),
                  Center(child: knobs),
                ],
              );
            },
          ),
        ),

        // 2. Run 1–16 dengan tombol A dan B
        CollapsiblePanel(
          panelId: 'combi_arp_run_1_16',
          title: 'Run 1–16 (Assign Timbre ke Arpeggiator A & B)',
          icon: Icons.grid_on,
          accentColor: const Color(0xFFFFC107),
          child: LayoutBuilder(
            builder: (_, box) {
              final cols = box.maxWidth >= 960
                  ? 8
                  : (box.maxWidth >= 520 ? 4 : 2);
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: editor.combiTimbres.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 6,
                  mainAxisSpacing: 6,
                  mainAxisExtent: 56,
                ),
                itemBuilder: (_, i) {
                  final t = editor.combiTimbres[i];
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0C1018),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: (t.arpRunA || t.arpRunB)
                            ? const Color(0xFF00E5FF).withValues(alpha: 0.65)
                            : const Color(0xFF232F46),
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Text(
                              t.timbreNumber.toString().padLeft(2, '0'),
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF00E5FF),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                t.programName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 9, color: Colors.white60),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                key: ValueKey('combi_arp_run_a_${t.timbreNumber}'),
                                onTap: () => editor.toggleCombiTimbreArpRun(i, runA: !t.arpRunA),
                                child: Container(
                                  height: 22,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: t.arpRunA ? const Color(0xFF00E5FF) : const Color(0xFF1A2233),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    'A',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900,
                                      color: t.arpRunA ? Colors.black : Colors.white60,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: GestureDetector(
                                key: ValueKey('combi_arp_run_b_${t.timbreNumber}'),
                                onTap: () => editor.toggleCombiTimbreArpRun(i, runB: !t.arpRunB),
                                child: Container(
                                  height: 22,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: t.arpRunB ? const Color(0xFFFFC107) : const Color(0xFF1A2233),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    'B',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w900,
                                      color: t.arpRunB ? Colors.black : Colors.white60,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),

        // 3. Arpeggiator A & Arpeggiator B Detail Panels
        LayoutBuilder(
          builder: (_, box) {
            final cardA = _CombiArpUnitCard(
              unit: editor.combiArpA,
              accent: const Color(0xFF00E5FF),
              onPickPattern: () => _pickArpPattern(context, editor.combiArpA),
              onUpdate: ({
                bool? run,
                String? resolution,
                int? octave,
                bool? sort,
                bool? latch,
                bool? keySync,
                bool? keyboard,
              }) =>
                  editor.updateCombiArpUnit(
                    'A',
                    run: run,
                    resolution: resolution,
                    octave: octave,
                    sort: sort,
                    latch: latch,
                    keySync: keySync,
                    keyboard: keyboard,
                  ),
            );
            final cardB = _CombiArpUnitCard(
              unit: editor.combiArpB,
              accent: const Color(0xFFFFC107),
              onPickPattern: () => _pickArpPattern(context, editor.combiArpB),
              onUpdate: ({
                bool? run,
                String? resolution,
                int? octave,
                bool? sort,
                bool? latch,
                bool? keySync,
                bool? keyboard,
              }) =>
                  editor.updateCombiArpUnit(
                    'B',
                    run: run,
                    resolution: resolution,
                    octave: octave,
                    sort: sort,
                    latch: latch,
                    keySync: keySync,
                    keyboard: keyboard,
                  ),
            );
            if (box.maxWidth >= 780) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: cardA),
                  const SizedBox(width: 8),
                  Expanded(child: cardB),
                ],
              );
            }
            return Column(children: [cardA, cardB]);
          },
        ),

        // 4. Panel ARP Scan Zone (Grafik Piano dengan 2 garis rentang horizontal Top A/Bottom A & Top B/Bottom B)
        _ArpScanZonePianoPanel(
          arpA: editor.combiArpA,
          arpB: editor.combiArpB,
        ),

        // 5. Panel Scan Zone A & B (Top Key, Bottom Key, Top Velocity, Bottom Velocity)
        _ScanZoneABControlsPanel(editor: editor),
      ],
    );
  }
}

class _ArpPatternMonitorBox extends StatelessWidget {
  final CombiArpUnitConfig unit;
  final int assignedCount;
  final Color accent;
  final VoidCallback onToggleRun;

  const _ArpPatternMonitorBox({
    required this.unit,
    required this.assignedCount,
    required this.accent,
    required this.onToggleRun,
  });

  @override
  Widget build(BuildContext context) {
    final steps = Kross2Catalog.arpPresets[unit.patternNumber.abs() % Kross2Catalog.arpPresets.length].steps;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: unit.run ? accent.withValues(alpha: 0.12) : const Color(0xFF0C1018),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: unit.run ? accent : const Color(0xFF28354E),
          width: unit.run ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        children: [
          GestureDetector(
            key: ValueKey('combi_arp_monitor_toggle_${unit.id}'),
            onTap: onToggleRun,
            child: Container(
              constraints: const BoxConstraints(minWidth: 52, minHeight: 42),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: unit.run ? accent : const Color(0xFF1A2233),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'ARP ${unit.id}',
                    style: TextStyle(
                      fontSize: 10,
                      height: 1.1,
                      fontWeight: FontWeight.w900,
                      color: unit.run ? Colors.black : Colors.white70,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    unit.run ? 'ACTIVE' : 'OFF',
                    style: TextStyle(
                      fontSize: 8.5,
                      height: 1.1,
                      fontWeight: FontWeight.w900,
                      color: unit.run ? Colors.black87 : Colors.white38,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  unit.patternName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  'Res ${unit.resolution} · Oct ${unit.octave} · Timbres: $assignedCount',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 9.5, color: accent, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          ArpPatternThumbnail(width: 44, height: 24, steps: steps),
        ],
      ),
    );
  }
}

class _CombiArpUnitCard extends StatelessWidget {
  final CombiArpUnitConfig unit;
  final Color accent;
  final VoidCallback onPickPattern;
  final void Function({
    bool? run,
    String? resolution,
    int? octave,
    bool? sort,
    bool? latch,
    bool? keySync,
    bool? keyboard,
  }) onUpdate;

  const _CombiArpUnitCard({
    required this.unit,
    required this.accent,
    required this.onPickPattern,
    required this.onUpdate,
  });

  @override
  Widget build(BuildContext context) {
    final steps = Kross2Catalog.arpPresets[unit.patternNumber.abs() % Kross2Catalog.arpPresets.length].steps;

    return CollapsiblePanel(
      panelId: 'combi_arp_unit_${unit.id}',
      title: 'Arpeggiator ${unit.id}',
      icon: Icons.piano,
      accentColor: accent,
      headerTrailing: FilterChip(
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        selected: unit.run,
        selectedColor: accent,
        backgroundColor: const Color(0xFF1A2233),
        label: Text(
          unit.run ? 'RUN: ON' : 'RUN: OFF',
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w900,
            color: unit.run ? Colors.black : Colors.white70,
          ),
        ),
        onSelected: (v) => onUpdate(run: v),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Pattern Selector (Wide Modal Grid)
          const Text(
            'Pattern (Preset: UP/Down/ALT1/ALT2/Random · 0000–1279)',
            style: TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          InkWell(
            key: ValueKey('combi_arp_pattern_btn_${unit.id}'),
            borderRadius: BorderRadius.circular(8),
            onTap: onPickPattern,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF0A0E16),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: accent.withValues(alpha: 0.75)),
              ),
              child: Row(
                children: [
                  ArpPatternThumbnail(width: 34, height: 18, steps: steps),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      unit.patternName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.grid_view_rounded, size: 16, color: accent),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Resolution (1/4 – 1/48) & Octave (1–4)
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Resolution (1/48–1/4)',
                    style: TextStyle(fontSize: 9.5, color: Colors.white60, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0E16),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF28354E)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        key: ValueKey('combi_arp_res_${unit.id}'),
                        isDense: true,
                        dropdownColor: const Color(0xFF151D2C),
                        value: Kross2Catalog.combiArpResolutions.contains(unit.resolution)
                            ? unit.resolution
                            : '1/16',
                        items: Kross2Catalog.combiArpResolutions
                            .map((r) => DropdownMenuItem(
                                  value: r,
                                  child: Text(r, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) onUpdate(resolution: v);
                        },
                      ),
                    ),
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Octave',
                    style: TextStyle(fontSize: 9.5, color: Colors.white60, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 3),
                  SegmentedButton<int>(
                    style: const ButtonStyle(visualDensity: VisualDensity.compact),
                    segments: const [
                      ButtonSegment(value: 1, label: Text('1', style: TextStyle(fontSize: 10.5))),
                      ButtonSegment(value: 2, label: Text('2', style: TextStyle(fontSize: 10.5))),
                      ButtonSegment(value: 3, label: Text('3', style: TextStyle(fontSize: 10.5))),
                      ButtonSegment(value: 4, label: Text('4', style: TextStyle(fontSize: 10.5))),
                    ],
                    selected: {unit.octave},
                    onSelectionChanged: (s) => onUpdate(octave: s.first),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Toggles: Sort, Latch, Key Sync, Keyboard
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _ArpToggleChip(
                key: ValueKey('combi_arp_sort_${unit.id}'),
                label: 'Sort',
                active: unit.sort,
                accent: accent,
                onTap: () => onUpdate(sort: !unit.sort),
              ),
              _ArpToggleChip(
                key: ValueKey('combi_arp_latch_${unit.id}'),
                label: 'Latch',
                active: unit.latch,
                accent: accent,
                onTap: () => onUpdate(latch: !unit.latch),
              ),
              _ArpToggleChip(
                key: ValueKey('combi_arp_keysync_${unit.id}'),
                label: 'Key Sync',
                active: unit.keySync,
                accent: accent,
                onTap: () => onUpdate(keySync: !unit.keySync),
              ),
              _ArpToggleChip(
                key: ValueKey('combi_arp_keyboard_${unit.id}'),
                label: 'Keyboard',
                active: unit.keyboard,
                accent: accent,
                onTap: () => onUpdate(keyboard: !unit.keyboard),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ArpToggleChip extends StatelessWidget {
  final String label;
  final bool active;
  final Color accent;
  final VoidCallback onTap;

  const _ArpToggleChip({
    super.key,
    required this.label,
    required this.active,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      selected: active,
      selectedColor: accent,
      backgroundColor: const Color(0xFF151C2C),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: active ? Colors.black : Colors.white70,
        ),
      ),
      onSelected: (_) => onTap(),
    );
  }
}

// =============================================================================
// PANEL ARP SCAN ZONE (GRAFIK PIANO + 2 GARIS RENTANG HORIZONTAL A & B)
// =============================================================================

class _ArpScanZonePianoPanel extends StatelessWidget {
  final CombiArpUnitConfig arpA;
  final CombiArpUnitConfig arpB;

  const _ArpScanZonePianoPanel({
    required this.arpA,
    required this.arpB,
  });

  @override
  Widget build(BuildContext context) {
    return CollapsiblePanel(
      key: const ValueKey('combi_arp_scan_zone_panel'),
      panelId: 'combi_arp_scan_zone',
      title: 'ARP Scan Zone (Top A / Bottom A · Top B / Bottom B)',
      icon: Icons.piano,
      accentColor: const Color(0xFF00E5FF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ScanZoneRangeBar(
            label: 'Top A / Bottom A',
            bottomKey: arpA.scanBottomKey,
            topKey: arpA.scanTopKey,
            accent: const Color(0xFF00E5FF),
          ),
          const SizedBox(height: 5),
          _ScanZoneRangeBar(
            label: 'Top B / Bottom B',
            bottomKey: arpB.scanBottomKey,
            topKey: arpB.scanTopKey,
            accent: const Color(0xFFFFC107),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 62,
            width: double.infinity,
            child: CustomPaint(
              painter: _ArpScanPianoPainter(
                bottomA: arpA.scanBottomKey,
                topA: arpA.scanTopKey,
                bottomB: arpB.scanBottomKey,
                topB: arpB.scanTopKey,
              ),
            ),
          ),
          const SizedBox(height: 4),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('C-1', style: TextStyle(fontSize: 9, color: Colors.white54)),
              Text('C1', style: TextStyle(fontSize: 9, color: Colors.white54)),
              Text('C3', style: TextStyle(fontSize: 9, color: Colors.white54)),
              Text('C4', style: TextStyle(fontSize: 9, color: Color(0xFF00E5FF), fontWeight: FontWeight.w800)),
              Text('C6', style: TextStyle(fontSize: 9, color: Colors.white54)),
              Text('G9', style: TextStyle(fontSize: 9, color: Colors.white54)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScanZoneRangeBar extends StatelessWidget {
  final String label;
  final int bottomKey;
  final int topKey;
  final Color accent;

  const _ScanZoneRangeBar({
    required this.label,
    required this.bottomKey,
    required this.topKey,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final bNote = Kross2Protocol.noteNumberToName(bottomKey);
    final tNote = Kross2Protocol.noteNumberToName(topKey);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: accent),
            ),
            const Spacer(),
            Text(
              '$bNote – $tNote',
              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: accent),
            ),
          ],
        ),
        const SizedBox(height: 2),
        LayoutBuilder(
          builder: (_, box) {
            final w = box.maxWidth;
            final left = (bottomKey.clamp(0, 127) / 127.0) * w;
            final right = (topKey.clamp(0, 127) / 127.0) * w;
            final barW = (right - left).clamp(8.0, w);
            return Container(
              height: 10,
              width: w,
              decoration: BoxDecoration(
                color: const Color(0xFF0A0E16),
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: const Color(0xFF23304A), width: 0.7),
              ),
              child: Stack(
                children: [
                  Positioned(
                    left: left.clamp(0.0, (w - barW).clamp(0.0, w)),
                    top: 1,
                    bottom: 1,
                    width: barW,
                    child: Container(
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }
}

class _ArpScanPianoPainter extends CustomPainter {
  final int bottomA;
  final int topA;
  final int bottomB;
  final int topB;

  const _ArpScanPianoPainter({
    required this.bottomA,
    required this.topA,
    required this.bottomB,
    required this.topB,
  });

  static bool _isBlackKey(int note) {
    const blacks = {1, 3, 6, 8, 10};
    return blacks.contains(note % 12);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final whiteKeys = <int>[];
    for (int n = 0; n <= 127; n++) {
      if (!_isBlackKey(n)) whiteKeys.add(n);
    }
    final keyW = size.width / whiteKeys.length;
    final whitePaint = Paint()..color = const Color(0xFFE7ECF5);
    final borderPaint = Paint()
      ..color = const Color(0xFF263248)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.6;
    final blackPaint = Paint()..color = const Color(0xFF121722);

    // Draw white keys
    for (int i = 0; i < whiteKeys.length; i++) {
      final rect = Rect.fromLTWH(i * keyW, 0, keyW, size.height);
      canvas.drawRect(rect, whitePaint);
      canvas.drawRect(rect, borderPaint);
    }

    // Overlay zone A & B translucent bands on piano keys
    double xForNote(int note) => (note.clamp(0, 127) / 127.0) * size.width;
    final rectA = Rect.fromLTRB(
      xForNote(bottomA),
      size.height * 0.56,
      xForNote(topA).clamp(xForNote(bottomA) + 4, size.width),
      size.height * 0.76,
    );
    final rectB = Rect.fromLTRB(
      xForNote(bottomB),
      size.height * 0.78,
      xForNote(topB).clamp(xForNote(bottomB) + 4, size.width),
      size.height * 0.96,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rectA, const Radius.circular(3)),
      Paint()..color = const Color(0xFF00E5FF).withValues(alpha: 0.82),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rectB, const Radius.circular(3)),
      Paint()..color = const Color(0xFFFFC107).withValues(alpha: 0.85),
    );

    // Draw black keys on top half
    int whiteIdx = 0;
    for (int n = 0; n <= 127; n++) {
      if (!_isBlackKey(n)) {
        whiteIdx++;
      } else {
        final cx = whiteIdx * keyW;
        final bw = keyW * 0.66;
        final rect = Rect.fromLTWH(cx - bw / 2, 0, bw, size.height * 0.54);
        canvas.drawRect(rect, blackPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ArpScanPianoPainter old) =>
      old.bottomA != bottomA ||
      old.topA != topA ||
      old.bottomB != bottomB ||
      old.topB != topB;
}

// =============================================================================
// PANEL SCAN ZONE A & B (TOP KEY, BOTTOM KEY, TOP VELOCITY, BOTTOM VELOCITY)
// =============================================================================

class _ScanZoneABControlsPanel extends StatelessWidget {
  final Kross2EditorState editor;

  const _ScanZoneABControlsPanel({required this.editor});

  Widget _buildZoneCard(CombiArpUnitConfig unit, Color accent) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0C1018),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Scan Zone ${unit.id}',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: accent),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              RotaryKnob(
                label: 'Bottom Key',
                min: 0,
                max: 127,
                defaultValue: 0,
                size: 46,
                accentColor: accent,
                value: unit.scanBottomKey.toDouble(),
                valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()),
                onChanged: (v) => editor.updateCombiArpUnit(unit.id, scanBottomKey: v.round()),
              ),
              RotaryKnob(
                label: 'Top Key',
                min: 0,
                max: 127,
                defaultValue: 127,
                size: 46,
                accentColor: accent,
                value: unit.scanTopKey.toDouble(),
                valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()),
                onChanged: (v) => editor.updateCombiArpUnit(unit.id, scanTopKey: v.round()),
              ),
              RotaryKnob(
                label: 'Bottom Velocity',
                min: 1,
                max: 127,
                defaultValue: 1,
                size: 46,
                accentColor: accent,
                value: unit.scanBottomVelocity.toDouble(),
                onChanged: (v) => editor.updateCombiArpUnit(unit.id, scanBottomVelocity: v.round()),
              ),
              RotaryKnob(
                label: 'Top Velocity',
                min: 1,
                max: 127,
                defaultValue: 127,
                size: 46,
                accentColor: accent,
                value: unit.scanTopVelocity.toDouble(),
                onChanged: (v) => editor.updateCombiArpUnit(unit.id, scanTopVelocity: v.round()),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CollapsiblePanel(
      key: const ValueKey('combi_scan_zone_ab_panel'),
      panelId: 'combi_arp_scan_zone_ab',
      title: 'Scan Zone A & B (Top Key · Bottom Key · Top Velocity · Bottom Velocity)',
      icon: Icons.tune,
      accentColor: const Color(0xFFFFC107),
      child: LayoutBuilder(
        builder: (_, box) {
          final cardA = _buildZoneCard(editor.combiArpA, const Color(0xFF00E5FF));
          final cardB = _buildZoneCard(editor.combiArpB, const Color(0xFFFFC107));
          if (box.maxWidth >= 660) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: cardA),
                const SizedBox(width: 8),
                Expanded(child: cardB),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              cardA,
              const SizedBox(height: 8),
              cardB,
            ],
          );
        },
      ),
    );
  }
}

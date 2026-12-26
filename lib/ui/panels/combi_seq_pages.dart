import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_info.dart';
import '../../core/kross2/kross2_protocol.dart';
import '../../core/midi/kross2_midi_service.dart';
import '../../state/kross2_editor_state.dart';
import '../widgets/about_app_dialog.dart';
import '../widgets/browse_prog_dialog.dart';
import '../widgets/collapsible_panel.dart';
import '../widgets/knobs_and_graphs.dart';
import '../widgets/reaper_16ch_mixer.dart';
import 'combi_key_vel_drum_tabs.dart';
import 'combi_play_tab.dart';
import 'combi_timbre_parameter_tab.dart';
import 'deep_edit_pages.dart';
import 'play_page.dart';

const List<String> _kCombiMainTabLabels = [
  'A. Play',
  'B. Timbre',
  'C. Key/Vel Zone',
  'D. Drum Track',
  'E. Step',
  'F. IFX',
  'G. MFX',
];

const List<String> _kSeqMainTabLabels = [
  'A. Play',
  'B. Track Edit / Event',
  'C. Key / Vel Zone',
  'D. Drum Track',
  'E. Step',
  'F. IFX',
  'G. MFX',
];

const List<String> _kSeqPlaySubTabLabels = [
  'A1. Track Mixer',
  'A2. Loop / Pattern',
  'A3. Realtime Controls',
];

// =============================================================================
// MODE COMBI (16-Timbre Live Multi-Timbral Performance — Navigasi 1 Baris Terpadu)
// =============================================================================

class CombiModePage extends StatefulWidget {
  const CombiModePage({super.key});

  @override
  State<CombiModePage> createState() => _CombiModePageState();
}

class _CombiModePageState extends State<CombiModePage> {
  int _mainTabIndex = 0; // 0=A.Play, 1=B.Timbre, 2=C.Key/Vel, 3=D.Drum, 4=E.Step, 5=F.IFX, 6=G.MFX
  int _playSubTabIndex = 0; // 0..3
  int _timbreSubTabIndex = 0; // 0..4

  List<String> _subTabsForMain(int mainIdx) => switch (mainIdx) {
        0 => CombiPlayTab.subTabLabels,
        1 => CombiTimbreParameterTab.subTabLabels,
        5 => IfxPage.combiSubTabLabels,
        _ => const [],
      };

  int _activeSubForMain(int mainIdx, Kross2EditorState editor) => switch (mainIdx) {
        0 => _playSubTabIndex,
        1 => _timbreSubTabIndex,
        5 => editor.subTabIndexFor(EditorPageId.ifx),
        _ => 0,
      };

  void _selectSubForMain(int mainIdx, int subIdx, Kross2EditorState editor) {
    setState(() {
      _mainTabIndex = mainIdx;
      if (mainIdx == 0) {
        _playSubTabIndex = subIdx;
      } else if (mainIdx == 1) {
        _timbreSubTabIndex = subIdx;
      }
    });
    if (mainIdx == 5) {
      editor.setActiveSubTab(subIdx, page: EditorPageId.ifx);
    }
  }

  Widget _buildDivider({bool accent = false}) {
    return Container(
      height: 20,
      width: 1.5,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      color: accent
          ? const Color(0xFFFFC107).withValues(alpha: 0.55)
          : const Color(0xFF00E5FF).withValues(alpha: 0.38),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();

    return Column(
      children: [
        // 1 Baris Horizontal Scrollable Terpadu: Tab Utama A–G sejajar dengan Sub-Tab Aktif
        Container(
          key: const ValueKey('combi_unified_nav_bar'),
          height: ReaperSixteenChannelMixer.isDesktopPlatform ? 32 : 35,
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Color(0xFF0B0F18),
            border: Border(bottom: BorderSide(color: Color(0xFF1E2638))),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (int m = 0; m < _kCombiMainTabLabels.length; m++) ...[
                  if (m > 0) const SizedBox(width: 4),
                  ChoiceChip(
                    key: ValueKey('combi_main_tab_$m'),
                    label: Text(
                      _kCombiMainTabLabels[m],
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _mainTabIndex == m ? Colors.black : Colors.white70,
                      ),
                    ),
                    selected: _mainTabIndex == m,
                    selectedColor: const Color(0xFF00E5FF),
                    backgroundColor: const Color(0xFF141A26),
                    visualDensity: const VisualDensity(horizontal: -2, vertical: -3),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onSelected: (_) => setState(() => _mainTabIndex = m),
                  ),
                  if (_mainTabIndex == m && _subTabsForMain(m).isNotEmpty) ...[
                    _buildDivider(accent: true),
                    for (int s = 0; s < _subTabsForMain(m).length; s++) ...[
                      if (s > 0) const SizedBox(width: 4),
                      ChoiceChip(
                        key: ValueKey('combi_sub_tab_${m}_$s'),
                        label: Text(
                          _subTabsForMain(m)[s],
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: _activeSubForMain(m, editor) == s ? Colors.black : const Color(0xFFB8C4DA),
                          ),
                        ),
                        selected: _activeSubForMain(m, editor) == s,
                        selectedColor: const Color(0xFFFFC107),
                        backgroundColor: const Color(0xFF182032),
                        side: BorderSide(
                          color: _activeSubForMain(m, editor) == s
                              ? const Color(0xFFFFC107)
                              : const Color(0xFF28354E),
                        ),
                        visualDensity: const VisualDensity(horizontal: -2, vertical: -3),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onSelected: (_) => _selectSubForMain(m, s, editor),
                      ),
                    ],
                    if (m < _kCombiMainTabLabels.length - 1) _buildDivider(),
                  ],
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: switch (_mainTabIndex) {
            0 => CombiPlayTab(editor: editor, subTabIndex: _playSubTabIndex),
            1 => CombiTimbreParameterTab(editor: editor, subTabIndex: _timbreSubTabIndex),
            2 => CombiKeyVelZoneTab(editor: editor),
            3 => CombiDrumTrackTab(editor: editor),
            4 => const StepSeqPage(isCombi: true),
            5 => const IfxPage(isCombi: true, hideInlineSubTabBar: true),
            _ => const MfxPage(isCombi: true),
          },
        ),
      ],
    );
  }
}

/// Tab Key / Vel Zone untuk Mode SEQ (16 Track terisolasi dari Combi).
class _KeyVelZone16Tab extends StatelessWidget {
  final Kross2EditorState editor;
  const _KeyVelZone16Tab({required this.editor});

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('seq_key_vel_zone_tab'),
      padding: const EdgeInsets.all(8),
      children: [
        CollapsiblePanel(
          panelId: 'seq_key_vel_16',
          title: 'C. Key / Vel Zone (TR01–TR16 · C-1..G9 & Vel 1..127)',
          icon: Icons.piano,
          accentColor: const Color(0xFFFFC107),
          child: Column(
            children: editor.seqMixerTracks.map((t) {
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF0B0F17),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFF232F46)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text('TR${t.timbreNumber.toString().padLeft(2, '0')} ${t.programName}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFFFC107))),
                        const Spacer(),
                        Text(
                          'Key: ${Kross2Protocol.noteNumberToName(t.keyBottom)}–${Kross2Protocol.noteNumberToName(t.keyTop)}  |  Vel: ${t.velBottom}–${t.velTop}',
                          style: const TextStyle(fontSize: 10, color: Colors.white70),
                        ),
                      ],
                    ),
                    RangeSlider(
                      min: 0,
                      max: 127,
                      values: RangeValues(t.keyBottom.toDouble(), t.keyTop.toDouble()),
                      activeColor: const Color(0xFF00E5FF),
                      onChanged: (r) {
                        t.keyBottom = r.start.round();
                        t.keyTop = r.end.round();
                        editor.commitDeepParam(paramGroup: 4, paramIndex: 120 + t.timbreNumber, value: t.keyTop);
                      },
                    ),
                    RangeSlider(
                      min: 1,
                      max: 127,
                      values: RangeValues(t.velBottom.toDouble(), t.velTop.toDouble()),
                      activeColor: const Color(0xFFFFC107),
                      onChanged: (r) {
                        t.velBottom = r.start.round();
                        t.velTop = r.end.round();
                        editor.commitDeepParam(paramGroup: 4, paramIndex: 140 + t.timbreNumber, value: t.velTop);
                      },
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// MODE SEQ (16-Track MIDI Song Sequencer — Navigasi Abjad & Angka A–G Terpadu)
// =============================================================================

class SeqModePage extends StatefulWidget {
  const SeqModePage({super.key});

  @override
  State<SeqModePage> createState() => _SeqModePageState();
}

class _SeqModePageState extends State<SeqModePage> {
  int _mainTabIndex = 0; // 0=A.Play, 1=B.TrackEdit, 2=C.KeyVel, 3=D.Drum, 4=E.Step, 5=F.IFX, 6=G.MFX
  int _playSubTabIndex = 0; // 0=A1.Track Mixer, 1=A2.Loop/Pattern, 2=A3.Realtime Controls

  List<String> _subTabsForMain(int mainIdx) => switch (mainIdx) {
        0 => _kSeqPlaySubTabLabels,
        5 => IfxPage.combiSubTabLabels,
        _ => const [],
      };

  int _activeSubForMain(int mainIdx, Kross2EditorState editor) => switch (mainIdx) {
        0 => _playSubTabIndex,
        5 => editor.subTabIndexFor(EditorPageId.ifx),
        _ => 0,
      };

  void _selectSubForMain(int mainIdx, int subIdx, Kross2EditorState editor) {
    setState(() {
      _mainTabIndex = mainIdx;
      if (mainIdx == 0) {
        _playSubTabIndex = subIdx;
      }
    });
    if (mainIdx == 5) {
      editor.setActiveSubTab(subIdx, page: EditorPageId.ifx);
    }
  }

  Widget _buildDivider({bool accent = false}) {
    return Container(
      height: 18,
      width: 1.5,
      margin: const EdgeInsets.symmetric(horizontal: 4),
      color: accent
          ? const Color(0xFF00E5FF).withValues(alpha: 0.55)
          : const Color(0xFFFFC107).withValues(alpha: 0.38),
    );
  }

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();

    return Column(
      children: [
        // 1 Baris Horizontal Scrollable Terpadu: A. Play (A1..A3) | B..G
        Container(
          key: const ValueKey('seq_unified_nav_bar'),
          height: ReaperSixteenChannelMixer.isDesktopPlatform ? 32 : 35,
          width: double.infinity,
          decoration: const BoxDecoration(
            color: Color(0xFF0B0F18),
            border: Border(bottom: BorderSide(color: Color(0xFF1E2638))),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (int m = 0; m < _kSeqMainTabLabels.length; m++) ...[
                  if (m > 0) const SizedBox(width: 4),
                  ChoiceChip(
                    key: ValueKey('seq_main_tab_$m'),
                    label: Text(
                      _kSeqMainTabLabels[m],
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: _mainTabIndex == m ? Colors.black : Colors.white70,
                      ),
                    ),
                    selected: _mainTabIndex == m,
                    selectedColor: const Color(0xFFFFC107),
                    backgroundColor: const Color(0xFF141A26),
                    visualDensity: const VisualDensity(horizontal: -2, vertical: -3),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onSelected: (_) => setState(() => _mainTabIndex = m),
                  ),
                  if (_mainTabIndex == m && _subTabsForMain(m).isNotEmpty) ...[
                    _buildDivider(accent: true),
                    for (int s = 0; s < _subTabsForMain(m).length; s++) ...[
                      if (s > 0) const SizedBox(width: 4),
                      ChoiceChip(
                        key: ValueKey('seq_sub_tab_${m}_$s'),
                        label: Text(
                          _subTabsForMain(m)[s],
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: _activeSubForMain(m, editor) == s
                                ? Colors.black
                                : const Color(0xFFB8C4DA),
                          ),
                        ),
                        selected: _activeSubForMain(m, editor) == s,
                        selectedColor: const Color(0xFF00E5FF),
                        backgroundColor: const Color(0xFF182032),
                        side: BorderSide(
                          color: _activeSubForMain(m, editor) == s
                              ? const Color(0xFF00E5FF)
                              : const Color(0xFF28354E),
                        ),
                        visualDensity: const VisualDensity(horizontal: -2, vertical: -3),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onSelected: (_) => _selectSubForMain(m, s, editor),
                      ),
                    ],
                    if (m < _kSeqMainTabLabels.length - 1) _buildDivider(),
                  ],
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: switch (_mainTabIndex) {
            0 => IndexedStack(
                index: _playSubTabIndex.clamp(0, 2),
                children: [
                  _SeqTrackMixerSubTab(editor: editor),
                  _SeqLoopPatternSubTab(editor: editor),
                  PlayRealtimeControlsTab(editor: editor),
                ],
              ),
            1 => _SeqTrackEditEventTab(editor: editor),
            2 => _KeyVelZone16Tab(editor: editor),
            3 => CombiDrumTrackTab(editor: editor),
            4 => const StepSeqPage(isCombi: true),
            5 => const IfxPage(isCombi: true, hideInlineSubTabBar: true),
            _ => const MfxPage(isCombi: true),
          },
        ),
      ],
    );
  }
}

/// SEQ -> A. Play -> A1. Track Mixer:
/// Menggunakan widget & tata letak 1-layar ala Reaper yang identik dengan COMBI 16 Timbre Live Mixer,
/// dengan state `editor.seqMixerTracks` yang sepenuhnya terpisah dari `editor.combiTimbres`.
class _SeqTrackMixerSubTab extends StatelessWidget {
  final Kross2EditorState editor;
  const _SeqTrackMixerSubTab({required this.editor});

  void _cycleStatus(int trackIndex) {
    final tr = editor.seqMixerTracks[trackIndex];
    const next = {'INT': 'EXT', 'EXT': 'OFF', 'OFF': 'INT'};
    editor.updateSeqMixerTrack(trackIndex, status: next[tr.status] ?? 'INT');
  }

  void _openProgramPicker(BuildContext context, int trackIndex) {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => BrowseProgDialog(targetSeqTrackIndex: trackIndex),
    );
  }

  Widget _buildCompactTransportStrip({required bool ultraCompact}) {
    final activeInt =
        editor.seqMixerTracks.where((t) => t.status == 'INT' && !t.muted).length;
    final mutedCount = editor.seqMixerTracks.where((t) => t.muted).length;
    final soloCount = editor.seqMixerTracks.where((t) => t.solo).length;

    return Container(
      key: const ValueKey('seq_compact_transport_bar'),
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: ultraCompact ? 5 : 7,
        vertical: ultraCompact ? 2.5 : 4,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1422),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFFC107).withValues(alpha: 0.45)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Song 000–127 Dropdown ringkas
            Container(
              height: ultraCompact ? 22 : 26,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF0A0E16),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFF28354E)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<int>(
                  value: editor.seqSongNumber,
                  isDense: true,
                  dropdownColor: const Color(0xFF151D2C),
                  items: List.generate(
                    128,
                    (s) => DropdownMenuItem(
                      value: s,
                      child: Text(
                        'S${s.toString().padLeft(3, '0')}: Song ${s + 1}',
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  onChanged: (v) {
                    if (v != null) editor.updateSeqTransport(songNumber: v);
                  },
                ),
              ),
            ),
            const SizedBox(width: 5),
            // Measure : Beat : Tick Counter
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0xFF080C14),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFFC107), width: 0.9),
              ),
              child: Text(
                '${editor.seqMeasure.toString().padLeft(3, '0')}:${editor.seqBeat.toString().padLeft(2, '0')}:${editor.seqTick.toString().padLeft(3, '0')}',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: ultraCompact ? 10.5 : 12,
                  fontWeight: FontWeight.w900,
                  color: const Color(0xFFFFC107),
                ),
              ),
            ),
            const SizedBox(width: 5),
            _SeqTransportMiniBtn(
              icon: Icons.fast_rewind,
              tooltip: 'Locate / Rewind',
              onTap: () => editor.updateSeqTransport(rewind: true),
            ),
            const SizedBox(width: 3),
            _SeqTransportMiniBtn(
              icon: Icons.stop,
              tooltip: 'Stop',
              onTap: () => editor.updateSeqTransport(playing: false, recording: false),
            ),
            const SizedBox(width: 3),
            _SeqTransportMiniBtn(
              icon: editor.seqPlaying ? Icons.pause : Icons.play_arrow,
              label: editor.seqPlaying ? 'PAUSE' : 'PLAY',
              active: editor.seqPlaying,
              activeColor: const Color(0xFF00E676),
              onTap: () => editor.updateSeqTransport(playing: !editor.seqPlaying),
            ),
            const SizedBox(width: 3),
            _SeqTransportMiniBtn(
              icon: Icons.fiber_manual_record,
              label: 'REC',
              active: editor.seqRecording,
              activeColor: const Color(0xFFFF3D57),
              activeTextColor: Colors.white,
              onTap: () => editor.updateSeqTransport(recording: !editor.seqRecording),
            ),
            const SizedBox(width: 3),
            _SeqTransportMiniBtn(
              icon: Icons.loop,
              label: 'LOOP',
              active: editor.seqLoopOn,
              activeColor: const Color(0xFF00E5FF),
              onTap: () => editor.updateSeqTransport(loopOn: !editor.seqLoopOn),
            ),
            const SizedBox(width: 8),
            Text(
              'SEQ · INT:$activeInt · M:$mutedCount · S:$soloCount',
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w800,
                color: Colors.white60,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMixer(BuildContext ctx) {
    return ReaperSixteenChannelMixer(
      channels: editor.seqMixerTracks,
      keyPrefix: 'seq',
      channelPrefix: 'TR',
      accentColor: const Color(0xFFFFC107),
      headerTitle: 'SEQ A1. 16-Track Live Mixer (Terisolasi dari COMBI · INT/EXT/OFF · M/S/Pad/Step)',
      onCycleStatus: _cycleStatus,
      onSelectProgram: (i) => _openProgramPicker(ctx, i),
      onTogglePadSampler: (i) => editor.updateSeqMixerTrack(
        i,
        padSamplerOn: !editor.seqMixerTracks[i].padSamplerOn,
      ),
      onToggleStepSeq: (i) => editor.updateSeqMixerTrack(
        i,
        stepSeqOn: !editor.seqMixerTracks[i].stepSeqOn,
      ),
      onPanChanged: (i, p) => editor.updateSeqMixerTrack(i, pan: p),
      onVolumeChanged: (i, v) => editor.updateSeqMixerTrack(i, volume: v),
      onToggleMute: (i) => editor.updateSeqMixerTrack(
        i,
        muted: !editor.seqMixerTracks[i].muted,
      ),
      onToggleSolo: (i) => editor.updateSeqMixerTrack(
        i,
        solo: !editor.seqMixerTracks[i].solo,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final isLandscape = screen.width > screen.height;
    final desktop = ReaperSixteenChannelMixer.isDesktopPlatform;

    return LayoutBuilder(
      builder: (context, constraints) {
        final singleScreenLandscape =
            constraints.maxWidth >= 680 && isLandscape && constraints.hasBoundedHeight;

        if (singleScreenLandscape) {
          final ultraShort = constraints.maxHeight < 290;
          return Padding(
            padding: EdgeInsets.symmetric(
              horizontal: desktop ? 4 : 5,
              vertical: desktop ? 3 : (ultraShort ? 2.5 : 4),
            ),
            child: Column(
              children: [
                _buildCompactTransportStrip(ultraCompact: ultraShort || desktop),
                SizedBox(height: desktop ? 3 : (ultraShort ? 2 : 4)),
                Expanded(child: _buildMixer(context)),
              ],
            ),
          );
        }

        return ListView(
          padding: EdgeInsets.all(desktop ? 5 : 6),
          children: [
            _buildCompactTransportStrip(ultraCompact: false),
            const SizedBox(height: 6),
            _buildMixer(context),
          ],
        );
      },
    );
  }
}

class _SeqTransportMiniBtn extends StatelessWidget {
  final IconData icon;
  final String? label;
  final String? tooltip;
  final bool active;
  final Color activeColor;
  final Color activeTextColor;
  final VoidCallback onTap;

  const _SeqTransportMiniBtn({
    required this.icon,
    this.label,
    this.tooltip,
    this.active = false,
    this.activeColor = const Color(0xFF00E5FF),
    this.activeTextColor = Colors.black,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final btn = GestureDetector(
      onTap: onTap,
      child: Container(
        height: 24,
        padding: EdgeInsets.symmetric(horizontal: label != null ? 7 : 6),
        decoration: BoxDecoration(
          color: active ? activeColor : const Color(0xFF1A2233),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? Colors.white60 : const Color(0xFF2D3B56),
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: active ? activeTextColor : Colors.white70),
            if (label != null) ...[
              const SizedBox(width: 3),
              Text(
                label!,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                  color: active ? activeTextColor : Colors.white70,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip!, child: btn) : btn;
  }
}

/// SEQ -> A. Play -> A2. Loop / Pattern (Kerangka siap dikembangkan)
class _SeqLoopPatternSubTab extends StatelessWidget {
  final Kross2EditorState editor;
  const _SeqLoopPatternSubTab({required this.editor});

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('seq_loop_pattern_tab'),
      padding: const EdgeInsets.all(8),
      children: [
        CollapsiblePanel(
          panelId: 'seq_loop_pattern_panel',
          title: 'A2. Loop / Pattern Control (Song S${editor.seqSongNumber.toString().padLeft(3, '0')})',
          subtitle: 'Loop Measure, RPPR / Pattern Play & Arpeggiator SEQ',
          icon: Icons.loop,
          accentColor: const Color(0xFF00E5FF),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                label: Text(editor.seqLoopOn ? 'Track Loop: ON' : 'Track Loop: OFF'),
                selected: editor.seqLoopOn,
                selectedColor: const Color(0xFF00E5FF),
                onSelected: (v) => editor.updateSeqTransport(loopOn: v),
              ),
              Chip(
                label: Text(
                  'Position ${editor.seqMeasure.toString().padLeft(3, '0')}:${editor.seqBeat.toString().padLeft(2, '0')}:${editor.seqTick.toString().padLeft(3, '0')}',
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
              ),
              const Text(
                'Siap dihubungkan dengan RPPR / Pattern SysEx & Loop Measure Start–End.',
                style: TextStyle(fontSize: 11, color: Colors.white60),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        const ArpCompactEditorSection(panelId: 'seq_arp'),
      ],
    );
  }
}

/// SEQ -> B. Track Edit / Event (Ringkasan 16 Track SEQ terisolasi dari Combi)
class _SeqTrackEditEventTab extends StatelessWidget {
  final Kross2EditorState editor;
  const _SeqTrackEditEventTab({required this.editor});

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const ValueKey('seq_track_edit_event_tab'),
      padding: const EdgeInsets.all(8),
      children: [
        CollapsiblePanel(
          panelId: 'seq_track_edit_list',
          title: 'B. Track Edit / Event (TR01–TR16 · MIDI Ch & Routing)',
          subtitle: 'State terisolasi dari Combi Timbre 1–16 · Siap untuk Event Edit & Quantize',
          icon: Icons.tune,
          accentColor: const Color(0xFFFFC107),
          child: Column(
            children: [
              for (int i = 0; i < editor.seqMixerTracks.length; i++) ...[
                Builder(
                  builder: (_) {
                    final tr = editor.seqMixerTracks[i];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0C1018),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF232F46)),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 38,
                            child: Text(
                              'TR${tr.timbreNumber.toString().padLeft(2, '0')}',
                              style: const TextStyle(
                                color: Color(0xFFFFC107),
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              '${tr.bankCode} · ${tr.programName}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                          Text(
                            '${tr.status} · Vol ${tr.volume} · Pan ${tr.pan}',
                            style: const TextStyle(fontSize: 10.5, color: Colors.white60),
                          ),
                          const SizedBox(width: 8),
                          DropdownButton<int>(
                            value: tr.midiChannel,
                            isDense: true,
                            underline: const SizedBox.shrink(),
                            dropdownColor: const Color(0xFF151D2C),
                            items: List.generate(
                              16,
                              (c) => DropdownMenuItem(
                                value: c + 1,
                                child: Text('Ch ${c + 1}', style: const TextStyle(fontSize: 10.5)),
                              ),
                            ),
                            onChanged: (v) {
                              if (v != null) {
                                editor.updateSeqMixerTrack(i, midiChannel: v);
                              }
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// MODE GLOBAL / MEDIA SETTINGS
// =============================================================================

class GlobalModePage extends StatelessWidget {
  const GlobalModePage({super.key});

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final midi = context.watch<Kross2MidiService>();

    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        CollapsiblePanel(
          panelId: 'global_basic',
          title: 'GLOBAL — Basic, Tuning & MIDI Settings',
          icon: Icons.settings,
          child: Wrap(
            spacing: 14,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              RotaryKnob(
                label: 'Master Tune',
                value: editor.globalMasterTuneHz,
                min: 430.0,
                max: 450.0,
                defaultValue: 440.0,
                valueFormatter: (v) => '${v.toStringAsFixed(1)}Hz',
                onChanged: (v) => editor.updateGlobalSettings(masterTuneHz: v),
              ),
              FilterChip(
                label: const Text('Local Control ON'),
                selected: editor.globalLocalControl,
                onSelected: (v) => editor.updateGlobalSettings(localControl: v),
              ),
              FilterChip(
                label: const Text('Enable Exclusive (SysEx)'),
                selected: editor.globalEnableExclusive,
                selectedColor: const Color(0xFF00E676),
                onSelected: (v) => editor.updateGlobalSettings(enableExclusive: v),
              ),
              SegmentedButton<String>(
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(value: 'Auto', label: Text('Auto')),
                  ButtonSegment(value: 'Internal', label: Text('Int')),
                  ButtonSegment(value: 'Ext-USB', label: Text('Ext-USB')),
                  ButtonSegment(value: 'Ext-MIDI', label: Text('Ext-MIDI')),
                ],
                selected: {editor.globalMidiClock},
                onSelectionChanged: (s) => editor.updateGlobalSettings(midiClock: s.first),
              ),
            ],
          ),
        ),
        CollapsiblePanel(
          panelId: 'global_media_dump',
          title: 'MEDIA & SysEx Dump Utilities',
          icon: Icons.sd_storage,
          accentColor: const Color(0xFFFFC107),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => midi.sendRaw(Kross2Protocol.globalSettingsDumpRequest(midi.globalChannel)),
                icon: const Icon(Icons.download, size: 16),
                label: const Text('Receive Global Dump (72 03)'),
              ),
              FilledButton.tonalIcon(
                onPressed: midi.requestCurrentProgramDump,
                icon: const Icon(Icons.download, size: 16),
                label: const Text('Receive Current Prog (74 00)'),
              ),
              FilledButton.tonalIcon(
                onPressed: midi.requestCurrentCombiDump,
                icon: const Icon(Icons.download, size: 16),
                label: const Text('Receive Current Combi (74 01)'),
              ),
              FilledButton.icon(
                onPressed: midi.sendAllSoundOff,
                icon: const Icon(Icons.volume_off, size: 16),
                label: const Text('All Sound OFF (CC#120 + CC#123)'),
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFF3D57)),
              ),
            ],
          ),
        ),
        CollapsiblePanel(
          panelId: 'global_about_app',
          title: 'Tentang Aplikasi (${AppInfo.appName} ${AppInfo.appVersion})',
          subtitle: 'Pengembang, Media Sosial, Donasi & Lisensi Open Source',
          icon: Icons.info_outline_rounded,
          accentColor: const Color(0xFF00E5FF),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                key: const ValueKey('global_open_about_btn'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF00E5FF),
                  foregroundColor: Colors.black,
                ),
                onPressed: () => showAboutAppDialog(context),
                icon: const Icon(Icons.info_outline_rounded, size: 16),
                label: const Text('Buka Tentang Aplikasi', style: TextStyle(fontWeight: FontWeight.w900)),
              ),
              const Text(
                '${AppInfo.developerName} · ${AppInfo.developerLocation}',
                style: TextStyle(fontSize: 11.5, color: Colors.white70),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

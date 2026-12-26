import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/diagnostics/kross2_diagnostic_service.dart';
import '../../core/kross2/kross2_protocol.dart';
import '../../core/midi/kross2_midi_service.dart';
import '../../data/repositories/voice_database_repository.dart';
import '../../state/kross2_editor_state.dart';
import '../widgets/browse_prog_dialog.dart';
import '../widgets/collapsible_panel.dart';
import '../widgets/diagnostic_dialog.dart';
import '../widgets/function_dialogs.dart';
import '../widgets/knobs_and_graphs.dart';

/// 1. Top Control Bar (Collapsible) + Channel Icon Bar 1–16 (Nomor Ch, Ikon Instrumen & Nama Voice).
class TopControlBar extends StatelessWidget {
  final VoidCallback onOpenBrowse;
  final VoidCallback onOpenFavorites;
  final VoidCallback onOpenStageView;

  const TopControlBar({
    super.key,
    required this.onOpenBrowse,
    required this.onOpenFavorites,
    required this.onOpenStageView,
  });

  Future<void> _openDensePatchBrowser(
    BuildContext context,
    Kross2EditorState editor,
    VoiceDatabaseRepository db,
  ) async {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const BrowseProgDialog(),
    );
  }

  Future<void> _handleFunctionCommand(
    BuildContext context,
    String cmd,
    Kross2EditorState editor,
    Kross2MidiService midi,
    VoiceDatabaseRepository db,
  ) async {
    String feedback = '';
    switch (cmd) {
      case 'write_prog':
        await showDialog<void>(
          context: context,
          barrierDismissible: true,
          builder: (_) => const WriteProgramDialog(),
        );
        return;
      case 'copy_osc':
        await showDialog<void>(
          context: context,
          barrierDismissible: true,
          builder: (_) => const CopyOscillatorDialog(),
        );
        return;
      case 'swap_osc':
        editor.swapOsc1AndOsc2();
        feedback = 'Swap Oscillator: Seluruh parameter OSC1 <-> OSC2 ditukar & dikirim ke KROSS 2';
        break;
      case 'copy_arp':
        await showDialog<void>(
          context: context,
          barrierDismissible: true,
          builder: (_) => const CopyArpeggiatorDialog(),
        );
        return;
      case 'load':
      case 'save':
      case 'import':
      case 'export':
        feedback = await handleKrossFileAction(action: cmd, editor: editor, db: db);
        break;
      case 'rx_all':
      case 'tx_all':
      case 'rx_all_prog':
      case 'tx_all_prog':
      case 'rx_cur_bank':
      case 'tx_cur_bank':
      case 'rx_cur_prog':
      case 'tx_cur_prog':
        feedback = await editor.runDataSyncUtility(cmd, db);
        break;
      case 'all_sound_off':
        midi.sendAllSoundOff();
        feedback = 'All Sound OFF... CC#120 & CC#123 dikirim ke seluruh 16 channel MIDI';
        break;
    }

    if (feedback.isNotEmpty && context.mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(feedback, style: const TextStyle(fontSize: 12)),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final db = context.watch<VoiceDatabaseRepository>();
    final midi = context.watch<Kross2MidiService>();
    final diag = context.watch<Kross2DiagnosticService>();

    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 3, 6, 2),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final mqSize = MediaQuery.sizeOf(context);
          final isLandscape = mqSize.width > mqSize.height;
          final mergeInOneRow = (isLandscape && constraints.maxWidth >= 680) ||
              constraints.maxWidth >= 820;
          final isCompactBar = constraints.maxWidth < 620;

          final browseCard = InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => _openDensePatchBrowser(context, editor, db),
            child: Container(
              constraints: BoxConstraints(minHeight: isCompactBar ? 34 : 38),
              padding: EdgeInsets.symmetric(
                horizontal: isCompactBar ? 7 : 8,
                vertical: isCompactBar ? 3 : 4,
              ),
              decoration: BoxDecoration(
                color: const Color(0xFF0A0F1A),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF00E5FF), width: 0.9),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF132A3A),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      editor.patchNumber,
                      style: TextStyle(
                        color: const Color(0xFF00E5FF),
                        fontSize: isCompactBar ? 11.5 : 12.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          editor.patchName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: isCompactBar ? 11.5 : 12.5,
                            fontWeight: FontWeight.w900,
                            height: 1.1,
                          ),
                        ),
                        Text(
                          'Browse · ${editor.selectedCategory}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white60, fontSize: 9, height: 1.1),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.grid_view_rounded, color: Color(0xFF00E5FF), size: 15),
                ],
              ),
            ),
          );

          final quickActionItems = <Widget>[
            // 1. Tempo (40.00–300.00 BPM)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: const Color(0xFF0B0F17),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF25324B)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RotaryKnob(
                    label: 'Tempo',
                    value: editor.tempoBpm,
                    min: 40.0,
                    max: 300.0,
                    defaultValue: 120.0,
                    size: 26,
                    accentColor: const Color(0xFFFFC107),
                    valueFormatter: (v) => v.toStringAsFixed(0),
                    onChanged: editor.setTempoBpm,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    editor.tempoBpm.toStringAsFixed(1),
                    style: const TextStyle(
                      color: Color(0xFFFFC107),
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
            // 2. Tap Tempo
            FilledButton.tonal(
              onPressed: editor.tapTempo,
              style: FilledButton.styleFrom(
                visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                backgroundColor: editor.tapFlashActive
                    ? const Color(0xFF00E5FF)
                    : const Color(0xFF1F283B),
                foregroundColor: editor.tapFlashActive ? Colors.black : Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              ),
              child: const Text('Tap', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
            ),
            // 3. Favorite
            FilledButton.tonalIcon(
              onPressed: () {
                midi.switchMode(Kross2Protocol.modeFavorites);
                onOpenFavorites();
              },
              style: FilledButton.styleFrom(
                visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
              ),
              icon: const Icon(Icons.star, size: 13),
              label: const Text('Favorite', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
            ),
            // 4. Function
            PopupMenuButton<String>(
              tooltip: 'FUNCTION Menu',
              color: const Color(0xFF151C2B),
              onSelected: (cmd) => _handleFunctionCommand(context, cmd, editor, midi, db),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'write_prog', child: Text('Write Program...')),
                PopupMenuItem(value: 'copy_osc', child: Text('Copy Oscillator...')),
                PopupMenuItem(value: 'swap_osc', child: Text('Swap Oscillator...')),
                PopupMenuItem(value: 'copy_arp', child: Text('Copy Arpeggiator...')),
                PopupMenuDivider(),
                PopupMenuItem(value: 'load', child: Text('Load...')),
                PopupMenuItem(value: 'save', child: Text('Save...')),
                PopupMenuItem(value: 'import', child: Text('Import...')),
                PopupMenuItem(value: 'export', child: Text('Export...')),
                PopupMenuDivider(),
                PopupMenuItem(value: 'rx_all', child: Text('Receive All...')),
                PopupMenuItem(value: 'tx_all', child: Text('Transmit All...')),
                PopupMenuItem(value: 'rx_all_prog', child: Text('Receive All Prog...')),
                PopupMenuItem(value: 'tx_all_prog', child: Text('Transmit All Prog...')),
                PopupMenuItem(value: 'rx_cur_bank', child: Text('Receive Current Prog Bank...')),
                PopupMenuItem(value: 'tx_cur_bank', child: Text('Transmit Current Prog Bank...')),
                PopupMenuItem(value: 'rx_cur_prog', child: Text('Receive Current Prog...')),
                PopupMenuItem(value: 'tx_cur_prog', child: Text('Transmit Current Prog...')),
                PopupMenuDivider(),
                PopupMenuItem(
                  value: 'all_sound_off',
                  child: Text(
                    'All Sound OFF... (CC#120 & CC#123)',
                    style: TextStyle(color: Color(0xFFFF5252), fontWeight: FontWeight.w800),
                  ),
                ),
              ],
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF1F283B),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.build_circle_outlined, size: 13),
                    SizedBox(width: 3),
                    Text('Function', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
            // 5. Browse
            FilledButton.icon(
              onPressed: () => _openDensePatchBrowser(context, editor, db),
              onLongPress: onOpenBrowse,
              style: FilledButton.styleFrom(
                visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
              ),
              icon: const Icon(Icons.grid_view_rounded, size: 13),
              label: const Text('Browse', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
            ),
            // 6. Stage
            OutlinedButton.icon(
              onPressed: onOpenStageView,
              style: OutlinedButton.styleFrom(
                visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
              ),
              icon: const Icon(Icons.tune, size: 13),
              label: const Text('Stage', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
            ),
          ];

          final actionsStrip = SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (int idx = 0; idx < quickActionItems.length; idx++) ...[
                  if (idx > 0) const SizedBox(width: 4),
                  quickActionItems[idx],
                ],
              ],
            ),
          );

          final mainPanel = CollapsiblePanel(
            panelId: 'top_bar',
            title: '${editor.mode} ${editor.patchNumber} · ${editor.patchName}',
            subtitle:
                '${editor.tempoBpm.toStringAsFixed(1)} BPM · ARP:${editor.arpOn ? "ON" : "OFF"} · DRUM:${editor.drumTrackOn ? "ON" : "OFF"}${editor.isFineActive ? " · FINE" : ""}',
            icon: Icons.dashboard_customize,
            contentPadding: const EdgeInsets.fromLTRB(6, 2, 6, 5),
            headerTrailing: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _DiagnosticAlertButton(
                    hasAlert: diag.hasUnreadAlert,
                    errorCount: diag.errorLogs.length,
                    isLearnActive: diag.isLearnListening,
                    isPinned: diag.isOverlayOpen,
                    onTap: () {
                      final tab = diag.isOverlayOpen ? diag.overlayTabIndex : 0;
                      if (diag.isOverlayOpen) {
                        diag.closeOverlay(stopLearn: false);
                      }
                      showDialog<void>(
                        context: context,
                        barrierDismissible: true,
                        builder: (_) => DiagnosticDialog(initialTabIndex: tab),
                      );
                    },
                  ),
                  const SizedBox(width: 4),
                  Tooltip(
                    message: 'Re-Sync Hardware: ${editor.hardwareSyncStatus}',
                    child: GestureDetector(
                      onTap: editor.isHardwareSyncing ? null : () => editor.syncAllFromHardware(db),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: editor.isHardwareSyncing ? const Color(0xFF132A3A) : const Color(0xFF1D2638),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: editor.isHardwareSyncing ? const Color(0xFF00E5FF) : const Color(0xFF28354E),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.sync,
                              size: 11,
                              color: editor.isHardwareSyncing ? const Color(0xFF00E5FF) : Colors.white70,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              editor.isHardwareSyncing
                                  ? '${(editor.hardwareSyncProgress * 100).round()}%'
                                  : 'SYNC',
                              style: TextStyle(
                                color: editor.isHardwareSyncing ? const Color(0xFF00E5FF) : Colors.white70,
                                fontSize: 8.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  GestureDetector(
                    onTap: () {
                      final tab = diag.isOverlayOpen ? diag.overlayTabIndex : 0;
                      if (diag.isOverlayOpen) {
                        diag.closeOverlay(stopLearn: false);
                      }
                      showDialog<void>(
                        context: context,
                        barrierDismissible: true,
                        builder: (_) => DiagnosticDialog(initialTabIndex: tab),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A0F1A),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: midi.isConnected ? const Color(0xFF00E676) : const Color(0xFF394867),
                          width: 0.9,
                        ),
                      ),
                      child: Text(
                        'TX:${midi.txCount} RX:${midi.rxCount}',
                        style: TextStyle(
                          color: midi.isConnected ? const Color(0xFF00E676) : Colors.white60,
                          fontSize: 8.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  _MiniToggleBadge(
                    label: 'FINE',
                    active: editor.isFineActive,
                    activeColor: const Color(0xFF7C4DFF),
                    onTap: () => editor.setFineModeToggle(!editor.fineModeToggle),
                  ),
                  const SizedBox(width: 3),
                  _MiniToggleBadge(
                    label: 'ARP',
                    active: editor.arpOn,
                    activeColor: const Color(0xFF00E5FF),
                    onTap: editor.toggleArp,
                  ),
                  const SizedBox(width: 3),
                  _MiniToggleBadge(
                    label: 'DRUM',
                    active: editor.drumTrackOn,
                    activeColor: const Color(0xFFFFC107),
                    onTap: editor.toggleDrumTrack,
                  ),
                ],
              ),
            ),
            child: isCompactBar
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      browseCard,
                      const SizedBox(height: 4),
                      actionsStrip,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(flex: 42, child: browseCard),
                      const SizedBox(width: 6),
                      Expanded(
                        flex: 58,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: actionsStrip,
                        ),
                      ),
                    ],
                  ),
          );

          final channelCols = mergeInOneRow
              ? 8
              : (constraints.maxWidth >= 520 ? 8 : 4);
          final channelPanel = CollapsiblePanel(
            panelId: 'channel_icons',
            title: 'MIDI Ch 1–16 (TX: Ch ${editor.activeTxChannel + 1})',
            subtitle: mergeInOneRow ? null : 'Tap=TX · M/S=Mute/Solo',
            icon: Icons.graphic_eq,
            contentPadding: const EdgeInsets.fromLTRB(5, 2, 5, 5),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: channelCols,
                mainAxisSpacing: 3,
                crossAxisSpacing: 3,
                mainAxisExtent: isCompactBar ? 20 : 22,
              ),
              itemCount: editor.channelSlots.length,
              itemBuilder: (_, i) => _buildChannelCard(context, editor, db, i, compact: true),
            ),
          );

          if (mergeInOneRow) {
            return Row(
              key: const ValueKey('top_bar_landscape_merged_row'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 52, child: mainPanel),
                const SizedBox(width: 6),
                Expanded(flex: 48, child: channelPanel),
              ],
            );
          }

          return Column(
            key: const ValueKey('top_bar_portrait_compact_col'),
            mainAxisSize: MainAxisSize.min,
            children: [
              mainPanel,
              channelPanel,
            ],
          );
        },
      ),
    );
  }

  Widget _buildChannelCard(
    BuildContext context,
    Kross2EditorState editor,
    VoiceDatabaseRepository db,
    int i, {
    required bool compact,
  }) {
    final slot = editor.channelSlots[i];
    final isTxCh = editor.activeTxChannel == i;
    return GestureDetector(
      onTap: () => editor.setActiveTxChannel(i),
      onDoubleTap: () {
        editor.setActiveTxChannel(i);
        _openDensePatchBrowser(context, editor, db);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        padding: EdgeInsets.symmetric(horizontal: compact ? 2.5 : 5, vertical: 1.5),
        decoration: BoxDecoration(
          color: slot.solo
              ? const Color(0xFFFFC107)
              : slot.muted
                  ? const Color(0xFF3A1A22)
                  : isTxCh
                      ? const Color(0xFF142A3D)
                      : const Color(0xFF0B0F17),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: slot.active
                ? const Color(0xFF00E676)
                : isTxCh
                    ? const Color(0xFF00E5FF)
                    : slot.muted
                        ? const Color(0xFFFF3D57)
                        : const Color(0xFF28354E),
            width: (isTxCh || slot.active) ? 1.1 : 0.7,
          ),
        ),
        child: Row(
          children: [
            // LED Aktivitas MIDI Real-Time (berkedip saat TX/RX)
            Container(
              width: 4.5,
              height: 4.5,
              margin: const EdgeInsets.only(right: 2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: slot.active
                    ? const Color(0xFF00E676)
                    : (isTxCh ? const Color(0xFF00E5FF) : Colors.white24),
              ),
            ),
            Text(
              '${slot.channel}',
              style: TextStyle(
                color: slot.solo ? Colors.black : Colors.white,
                fontSize: compact ? 8.5 : 9.5,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: Text(
                slot.voiceName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: slot.solo ? Colors.black87 : Colors.white70,
                  fontSize: compact ? 7.5 : 8.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            // Mini Mute (M) & Solo (S) trigger langsung kirim CC#007
            GestureDetector(
              onTap: () => editor.toggleChannelMute(i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 0.5),
                decoration: BoxDecoration(
                  color: slot.muted ? const Color(0xFFFF3D57) : const Color(0xFF1E2636),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Text(
                  'M',
                  style: TextStyle(
                    color: slot.muted ? Colors.white : Colors.white54,
                    fontSize: 7,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 1.5),
            GestureDetector(
              onTap: () => editor.toggleChannelSolo(i),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 0.5),
                decoration: BoxDecoration(
                  color: slot.solo ? Colors.black : const Color(0xFF1E2636),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Text(
                  'S',
                  style: TextStyle(
                    color: slot.solo ? const Color(0xFFFFC107) : Colors.white54,
                    fontSize: 7,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DiagnosticAlertButton extends StatelessWidget {
  final bool hasAlert;
  final int errorCount;
  final bool isLearnActive;
  final bool isPinned;
  final VoidCallback onTap;

  const _DiagnosticAlertButton({
    required this.hasAlert,
    required this.errorCount,
    this.isLearnActive = false,
    this.isPinned = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = (hasAlert || isLearnActive)
        ? const Color(0xFFFF3D57)
        : (isPinned
            ? const Color(0xFF132A3A)
            : (errorCount > 0 ? const Color(0xFFFF9100) : const Color(0xFF1D2638)));
    final fgColor = (hasAlert || errorCount > 0 || isLearnActive)
        ? Colors.white
        : const Color(0xFF00E5FF);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: (hasAlert || isLearnActive)
                ? const Color(0xFFFFC107)
                : (isPinned ? const Color(0xFF00E5FF) : const Color(0xFF28354E)),
            width: (hasAlert || isLearnActive || isPinned) ? 1.2 : 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isLearnActive ? Icons.sensors : Icons.bug_report,
              size: 12,
              color: fgColor,
            ),
            if (errorCount > 0) ...[
              const SizedBox(width: 2),
              Text(
                '$errorCount',
                style: TextStyle(color: fgColor, fontSize: 9, fontWeight: FontWeight.w900),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniToggleBadge extends StatelessWidget {
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  const _MiniToggleBadge({
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: active ? activeColor : const Color(0xFF1D2638),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? Colors.black : Colors.white70,
            fontSize: 9.5,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}

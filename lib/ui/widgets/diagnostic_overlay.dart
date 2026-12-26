import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/diagnostics/kross2_diagnostic_service.dart';
import '../../core/midi/kross2_midi_service.dart';
import 'diagnostic_dialog.dart';

/// Host overlay untuk Panel Diagnosis / Learn RX Real-Time di atas/samping aplikasi utama.
///
/// - **Layar lebar (`>= 760px` / Desktop & Tablet)**:
///   - `DiagnosticOverlayMode.floating`: Floating Overlay (`Stack` + `Positioned`) yang bisa
///     digeser (*draggable*), di-*resize*, dan di-*collapse*.
///   - `DiagnosticOverlayMode.dockedRight`: Side Panel Split di kanan layar dengan divider yang
///     bisa digeser, tanpa menutupi halaman `Prog` / `IFX` / `MFX`.
/// - **Layar kecil (`< 760px` / HP)**:
///   - Panel melayang ringkas (*compact mini-bar*) yang hanya menampilkan tombol **`LEARN`**,
///     **Hex RX terakhir**, serta tombol **Expand** & **Close**.
/// - Menggunakan satu stream RX bersama ([Kross2DiagnosticService] + [Kross2MidiService]) tanpa
///   koneksi ganda saat berpindah antara tampilan penuh [DiagnosticDialog] dan mode Float/Split.
class DiagnosticWorkspaceOverlayHost extends StatelessWidget {
  final Widget child;

  const DiagnosticWorkspaceOverlayHost({super.key, required this.child});

  static const double wideBreakpoint = 760.0;

  void _expandToFullDialog(BuildContext context, Kross2DiagnosticService diag) {
    final tab = diag.overlayTabIndex;
    // Tutup overlay TANPA mematikan Learn listening agar stream & sesi tetap berlanjut mulus.
    diag.closeOverlay(stopLearn: false);
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => DiagnosticDialog(initialTabIndex: tab),
    );
  }

  @override
  Widget build(BuildContext context) {
    final diag = context.watch<Kross2DiagnosticService>();
    if (!diag.isOverlayOpen) return child;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;
        final isWide = maxW >= wideBreakpoint;

        // Layar kecil (HP): selalu tampil sebagai Compact Floating Mini-Bar
        if (!isWide) {
          return Stack(
            children: [
              Positioned.fill(child: child),
              _MobileCompactLearnMiniBar(
                diag: diag,
                viewportWidth: maxW,
                viewportHeight: maxH,
                onExpand: () => _expandToFullDialog(context, diag),
              ),
            ],
          );
        }

        // Layar lebar + Mode Split Side Panel (Docked Right)
        if (diag.overlayMode == DiagnosticOverlayMode.dockedRight) {
          final panelWidth = diag.dockedWidth.clamp(320.0, (maxW * 0.58).clamp(320.0, 680.0));
          return Row(
            children: [
              Expanded(child: child),
              MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: GestureDetector(
                  key: const ValueKey('diag_split_resize_handle'),
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (details) {
                    diag.updateDockedWidth(panelWidth - details.delta.dx);
                  },
                  child: Container(
                    width: 8,
                    color: const Color(0xFF0A0D16),
                    child: Center(
                      child: Container(
                        width: 2,
                        height: 44,
                        decoration: BoxDecoration(
                          color: diag.isLearnListening
                              ? const Color(0xFFFF5252)
                              : const Color(0xFF00E5FF).withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: panelWidth,
                height: maxH,
                child: _DesktopDockedSidePanel(
                  diag: diag,
                  onExpandFull: () => _expandToFullDialog(context, diag),
                ),
              ),
            ],
          );
        }

        // Layar lebar + Mode Floating Overlay (Stack + Positioned draggable & resizable/collapsible)
        return Stack(
          children: [
            Positioned.fill(child: child),
            _DesktopFloatingDiagnosticPanel(
              diag: diag,
              viewportWidth: maxW,
              viewportHeight: maxH,
              onExpandFull: () => _expandToFullDialog(context, diag),
            ),
          ],
        );
      },
    );
  }
}

class _DesktopDockedSidePanel extends StatelessWidget {
  final Kross2DiagnosticService diag;
  final VoidCallback onExpandFull;

  const _DesktopDockedSidePanel({
    required this.diag,
    required this.onExpandFull,
  });

  @override
  Widget build(BuildContext context) {
    final midi = context.watch<Kross2MidiService>();

    return Material(
      key: const ValueKey('diag_docked_side_panel'),
      color: const Color(0xFF0E131F),
      elevation: 8,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: diag.isLearnListening ? const Color(0xFFFF5252) : const Color(0xFF00E5FF),
              width: 1.4,
            ),
          ),
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
              decoration: const BoxDecoration(
                color: Color(0xFF0A0E18),
                border: Border(bottom: BorderSide(color: Color(0xFF1F2A40))),
              ),
              child: Row(
                children: [
                  Icon(
                    diag.isLearnListening ? Icons.sensors : Icons.vertical_split,
                    size: 16,
                    color: diag.isLearnListening ? const Color(0xFFFF5252) : const Color(0xFFFFC107),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Diagnosis · Split Panel',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900),
                        ),
                        Text(
                          'TX:${midi.txCount} RX:${midi.rxCount} · Learn:${diag.learnCapturedCount}/${diag.learnRows.length}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 9.5, color: Colors.white60),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('diag_switch_to_float_btn'),
                    tooltip: 'Ubah ke Floating Overlay',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.picture_in_picture_alt, size: 16, color: Color(0xFF00E5FF)),
                    onPressed: diag.toggleOverlayLayoutMode,
                  ),
                  IconButton(
                    key: const ValueKey('diag_expand_full_btn'),
                    tooltip: 'Buka Tampilan Penuh',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.open_in_full, size: 15, color: Colors.white70),
                    onPressed: onExpandFull,
                  ),
                  IconButton(
                    key: const ValueKey('diag_overlay_close_btn'),
                    tooltip: 'Tutup Panel Diagnosis',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, size: 16, color: Colors.white60),
                    onPressed: () => diag.closeOverlay(stopLearn: true),
                  ),
                ],
              ),
            ),
            Expanded(
              child: DiagnosticConsoleBody(
                key: const ValueKey('diag_split_console_body'),
                initialTabIndex: diag.overlayTabIndex,
                compact: true,
                onTabChanged: diag.setOverlayTabIndex,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopFloatingDiagnosticPanel extends StatelessWidget {
  final Kross2DiagnosticService diag;
  final double viewportWidth;
  final double viewportHeight;
  final VoidCallback onExpandFull;

  const _DesktopFloatingDiagnosticPanel({
    required this.diag,
    required this.viewportWidth,
    required this.viewportHeight,
    required this.onExpandFull,
  });

  @override
  Widget build(BuildContext context) {
    final midi = context.watch<Kross2MidiService>();
    final collapsed = diag.overlayCollapsed;

    final maxPanelW = (viewportWidth - 24).clamp(340.0, 960.0);
    final maxPanelH = (viewportHeight - 24).clamp(260.0, 760.0);
    final panelW = collapsed
        ? 390.0.clamp(300.0, maxPanelW)
        : diag.floatingSize.width.clamp(340.0, maxPanelW);
    final panelH = collapsed
        ? 62.0
        : diag.floatingSize.height.clamp(280.0, maxPanelH);

    final defaultLeft = (viewportWidth - panelW - 16).clamp(8.0, (viewportWidth - panelW).clamp(8.0, double.infinity));
    const defaultTop = 12.0;
    final rawOffset = diag.floatingOffset ?? Offset(defaultLeft, defaultTop);
    final clampedLeft = rawOffset.dx.clamp(8.0, (viewportWidth - panelW - 8.0).clamp(8.0, double.infinity));
    final clampedTop = rawOffset.dy.clamp(8.0, (viewportHeight - panelH - 8.0).clamp(8.0, double.infinity));

    return Positioned(
      left: clampedLeft,
      top: clampedTop,
      width: panelW,
      height: panelH,
      child: Material(
        key: const ValueKey('diag_floating_panel'),
        color: const Color(0xFF0E131F),
        elevation: 16,
        shadowColor: Colors.black.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: diag.isLearnListening ? const Color(0xFFFF5252) : const Color(0xFF00E5FF),
              width: diag.isLearnListening ? 1.8 : 1.3,
            ),
          ),
          child: collapsed
              ? _buildCollapsedFloatingBar(clampedLeft, clampedTop)
              : Stack(
                  children: [
                    Column(
                      children: [
                        // Draggable Header Bar
                        GestureDetector(
                          key: const ValueKey('diag_floating_drag_header'),
                          behavior: HitTestBehavior.opaque,
                          onPanUpdate: (details) {
                            diag.updateFloatingOffset(
                              Offset(clampedLeft + details.delta.dx, clampedTop + details.delta.dy),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
                            decoration: BoxDecoration(
                              color: diag.isLearnListening ? const Color(0xFF291118) : const Color(0xFF0A0E18),
                              border: const Border(bottom: BorderSide(color: Color(0xFF1F2A40))),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.drag_indicator,
                                  size: 16,
                                  color: diag.isLearnListening ? const Color(0xFFFF5252) : Colors.white54,
                                ),
                                const SizedBox(width: 4),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Diagnosis · Floating Learn',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900),
                                      ),
                                      Text(
                                        'TX:${midi.txCount} RX:${midi.rxCount} · Learn:${diag.learnCapturedCount}/${diag.learnRows.length}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 9.5, color: Colors.white60),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  key: const ValueKey('diag_switch_to_split_btn'),
                                  tooltip: 'Dock ke Side Panel (Split)',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.vertical_split, size: 16, color: Color(0xFFFFC107)),
                                  onPressed: diag.toggleOverlayLayoutMode,
                                ),
                                IconButton(
                                  key: const ValueKey('diag_collapse_btn'),
                                  tooltip: 'Perkecil (Collapse)',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.minimize, size: 16, color: Colors.white70),
                                  onPressed: () => diag.setOverlayCollapsed(true),
                                ),
                                IconButton(
                                  key: const ValueKey('diag_expand_full_btn'),
                                  tooltip: 'Buka Tampilan Penuh',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.open_in_full, size: 15, color: Color(0xFF00E5FF)),
                                  onPressed: onExpandFull,
                                ),
                                IconButton(
                                  key: const ValueKey('diag_overlay_close_btn'),
                                  tooltip: 'Tutup Panel Diagnosis',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.close, size: 16, color: Colors.white60),
                                  onPressed: () => diag.closeOverlay(stopLearn: true),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: DiagnosticConsoleBody(
                            key: const ValueKey('diag_floating_console_body'),
                            initialTabIndex: diag.overlayTabIndex,
                            compact: true,
                            onTabChanged: diag.setOverlayTabIndex,
                          ),
                        ),
                      ],
                    ),
                    // Bottom-Right Resize Handle
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.resizeDownRight,
                        child: GestureDetector(
                          key: const ValueKey('diag_floating_resize_handle'),
                          behavior: HitTestBehavior.opaque,
                          onPanUpdate: (details) {
                            diag.updateFloatingSize(
                              Size(panelW + details.delta.dx, panelH + details.delta.dy),
                            );
                          },
                          child: Container(
                            width: 20,
                            height: 20,
                            alignment: Alignment.bottomRight,
                            padding: const EdgeInsets.all(3),
                            child: Icon(
                              Icons.drag_handle,
                              size: 13,
                              color: Colors.white.withValues(alpha: 0.45),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildCollapsedFloatingBar(double clampedLeft, double clampedTop) {
    return GestureDetector(
      key: const ValueKey('diag_collapsed_floating_bar'),
      behavior: HitTestBehavior.opaque,
      onPanUpdate: (details) {
        diag.updateFloatingOffset(
          Offset(clampedLeft + details.delta.dx, clampedTop + details.delta.dy),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            const Icon(Icons.drag_indicator, size: 16, color: Colors.white54),
            const SizedBox(width: 4),
            FilledButton.icon(
              key: const ValueKey('diag_collapsed_learn_btn'),
              style: FilledButton.styleFrom(
                visualDensity: VisualDensity.compact,
                backgroundColor: diag.isLearnListening
                    ? const Color(0xFFFF5252)
                    : const Color(0xFF15293A),
                foregroundColor: diag.isLearnListening
                    ? Colors.white
                    : const Color(0xFF00E5FF),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              ),
              onPressed: diag.toggleQuickLearn,
              icon: Icon(diag.isLearnListening ? Icons.sensors : Icons.radio_button_unchecked, size: 14),
              label: Text(
                diag.isLearnListening ? 'LISTENING' : 'LEARN',
                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'RX (${diag.learnCapturedCount}/${diag.learnRows.length})',
                    style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white54),
                  ),
                  Text(
                    diag.lastRxHex,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF00E5FF),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              key: const ValueKey('diag_uncollapse_btn'),
              tooltip: 'Tampilkan Panel Floating',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.unfold_more, size: 17, color: Color(0xFFFFC107)),
              onPressed: () => diag.setOverlayCollapsed(false),
            ),
            IconButton(
              key: const ValueKey('diag_expand_full_btn'),
              tooltip: 'Buka Tampilan Penuh',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.open_in_full, size: 15, color: Colors.white70),
              onPressed: onExpandFull,
            ),
            IconButton(
              key: const ValueKey('diag_overlay_close_btn'),
              tooltip: 'Tutup',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.close, size: 16, color: Colors.white60),
              onPressed: () => diag.closeOverlay(stopLearn: true),
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact Mini-Bar melayang khusus layar kecil (HP `< 760px`):
/// Hanya menampilkan tombol `LEARN`, Hex RX terakhir, serta tombol `Expand` & `Close`.
class _MobileCompactLearnMiniBar extends StatelessWidget {
  final Kross2DiagnosticService diag;
  final double viewportWidth;
  final double viewportHeight;
  final VoidCallback onExpand;

  const _MobileCompactLearnMiniBar({
    required this.diag,
    required this.viewportWidth,
    required this.viewportHeight,
    required this.onExpand,
  });

  @override
  Widget build(BuildContext context) {
    final barW = (viewportWidth - 16).clamp(240.0, 480.0);
    const barH = 58.0;
    final defaultLeft = ((viewportWidth - barW) / 2).clamp(8.0, double.infinity);
    final defaultTop = (viewportHeight - barH - 12).clamp(8.0, double.infinity);
    final rawOffset = diag.floatingOffset ?? Offset(defaultLeft, defaultTop);
    final left = rawOffset.dx.clamp(8.0, (viewportWidth - barW - 8.0).clamp(8.0, double.infinity));
    final top = rawOffset.dy.clamp(8.0, (viewportHeight - barH - 8.0).clamp(8.0, double.infinity));

    return Positioned(
      left: left,
      top: top,
      width: barW,
      height: barH,
      child: GestureDetector(
        onPanUpdate: (details) {
          diag.updateFloatingOffset(Offset(left + details.delta.dx, top + details.delta.dy));
        },
        child: Material(
          key: const ValueKey('diag_mobile_mini_bar'),
          color: diag.isLearnListening ? const Color(0xFF281118) : const Color(0xFF0E131F),
          elevation: 12,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: diag.isLearnListening ? const Color(0xFFFF5252) : const Color(0xFF00E5FF),
                width: diag.isLearnListening ? 1.6 : 1.2,
              ),
            ),
            child: Row(
              children: [
                FilledButton.icon(
                  key: const ValueKey('diag_mobile_learn_btn'),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: diag.isLearnListening
                        ? const Color(0xFFFF5252)
                        : const Color(0xFF15293A),
                    foregroundColor: diag.isLearnListening
                        ? Colors.white
                        : const Color(0xFF00E5FF),
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  ),
                  onPressed: diag.toggleQuickLearn,
                  icon: Icon(
                    diag.isLearnListening ? Icons.sensors : Icons.radio_button_unchecked,
                    size: 14,
                  ),
                  label: Text(
                    diag.isLearnListening ? 'LISTENING' : 'LEARN',
                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'RX TERAKHIR · ${diag.learnCapturedCount}/${diag.learnRows.length}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Colors.white54),
                      ),
                      Text(
                        diag.lastRxHex,
                        key: const ValueKey('diag_mobile_last_rx_hex'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF00E5FF),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const ValueKey('diag_mobile_expand_btn'),
                  tooltip: 'Buka Diagnosis Penuh',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.open_in_full, size: 16, color: Color(0xFFFFC107)),
                  onPressed: onExpand,
                ),
                IconButton(
                  key: const ValueKey('diag_mobile_close_btn'),
                  tooltip: 'Tutup Mini-Bar',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close, size: 16, color: Colors.white60),
                  onPressed: () => diag.closeOverlay(stopLearn: true),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

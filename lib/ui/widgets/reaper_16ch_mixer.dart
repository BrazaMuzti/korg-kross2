import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../state/kross2_synth_models.dart';
import 'control_magnifier.dart';

/// Widget reusable **16-Channel Live Mixer ala Reaper**:
/// - **Landscape (`width >= 680 && width > height`)**: Seluruh 16 channel muat dalam **1 baris (`Row` × 16 `Expanded`)**
///   tanpa scroll horizontal, dengan fader volume vertikal tinggi + tombol `M`, `S`, `P` (Pad), `St` (Step)
///   sejajar di samping fader.
/// - **Portrait**: Grid responsif 2 kolom (HP) / 4 kolom (Tablet) dengan anatomi strip Reaper yang sama.
/// - Digunakan bersama oleh **Menu COMBI → A. Play → 16 Timbre Live Mixer** dan
///   **Menu SEQ → A. Play → A1. Track Mixer** dengan state terpisah.
class ReaperSixteenChannelMixer extends StatelessWidget {
  final List<CombiTimbreConfig> channels;

  /// Prefix key widget (`'combi'` atau `'seq'`).
  final String keyPrefix;

  /// Prefix nomor channel (`'T'` untuk Timbre Combi, `'TR'` untuk Track SEQ).
  final String channelPrefix;

  /// Warna aksen utama strip aktif.
  final Color accentColor;

  /// Judul header ringkas (opsional; disembunyikan di layar sangat pendek agar fader lega).
  final String? headerTitle;

  final void Function(int index) onCycleStatus;
  final void Function(int index) onSelectProgram;
  final void Function(int index) onTogglePadSampler;
  final void Function(int index) onToggleStepSeq;
  final void Function(int index, int pan) onPanChanged;
  final void Function(int index, int volume) onVolumeChanged;
  final void Function(int index) onToggleMute;
  final void Function(int index) onToggleSolo;

  const ReaperSixteenChannelMixer({
    super.key,
    required this.channels,
    required this.keyPrefix,
    this.channelPrefix = 'T',
    this.accentColor = const Color(0xFF00E5FF),
    this.headerTitle,
    required this.onCycleStatus,
    required this.onSelectProgram,
    required this.onTogglePadSampler,
    required this.onToggleStepSeq,
    required this.onPanChanged,
    required this.onVolumeChanged,
    required this.onToggleMute,
    required this.onToggleSolo,
  });

  static bool get isDesktopPlatform {
    if (kIsWeb) return false;
    try {
      return Platform.isLinux || Platform.isWindows || Platform.isMacOS;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final isLandscapeScreen = screen.width > screen.height;
    final desktop = isDesktopPlatform;

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final singleScreen16 = w >= 680 && isLandscapeScreen;

        if (singleScreen16) {
          final boundedH = constraints.hasBoundedHeight
              ? constraints.maxHeight
              : (desktop ? 380.0 : 280.0);
          final ultraShort = boundedH < 215;
          final showHeader = headerTitle != null && !ultraShort;
          final outerPad = desktop ? 3.0 : 4.0;
          final gap = w >= 1120 ? 3.0 : (w >= 900 ? 2.0 : 1.5);

          return Container(
            key: ValueKey('${keyPrefix}_reaper_16ch_row'),
            height: boundedH,
            padding: EdgeInsets.all(outerPad),
            decoration: BoxDecoration(
              color: const Color(0xFF0A0E17),
              borderRadius: BorderRadius.circular(desktop ? 8 : 10),
              border: Border.all(
                color: accentColor.withValues(alpha: 0.35),
                width: 1.0,
              ),
            ),
            child: Column(
              children: [
                if (showHeader) ...[
                  SizedBox(
                    height: desktop ? 16 : 18,
                    child: Row(
                      children: [
                        Icon(Icons.equalizer, size: 12, color: accentColor),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            headerTitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: desktop ? 9.5 : 10.0,
                              fontWeight: FontWeight.w900,
                              color: accentColor,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                        const Text(
                          '16CH · Drag Fader/Pan · 2×Tap Reset',
                          style: TextStyle(
                            fontSize: 8.5,
                            color: Colors.white38,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(height: desktop ? 2 : 3),
                ],
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (int i = 0; i < channels.length; i++) ...[
                        if (i > 0) SizedBox(width: gap),
                        Expanded(
                          child: _ReaperChannelStrip(
                            channel: channels[i],
                            index: i,
                            keyPrefix: keyPrefix,
                            channelPrefix: channelPrefix,
                            accentColor: accentColor,
                            ultraCompact: w < 1020 || desktop,
                            ultraShort: ultraShort,
                            onCycleStatus: () => onCycleStatus(i),
                            onSelectProgram: () => onSelectProgram(i),
                            onTogglePadSampler: () => onTogglePadSampler(i),
                            onToggleStepSeq: () => onToggleStepSeq(i),
                            onPanChanged: (p) => onPanChanged(i, p),
                            onVolumeChanged: (v) => onVolumeChanged(i, v),
                            onToggleMute: () => onToggleMute(i),
                            onToggleSolo: () => onToggleSolo(i),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        // Mode Portrait (atau layar sangat sempit): Grid 2–4 kolom padat dengan anatomi strip Reaper
        final cols = w >= 600 ? 4 : 2;
        return Container(
          key: ValueKey('${keyPrefix}_reaper_portrait_grid'),
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: const Color(0xFF0A0E17),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: accentColor.withValues(alpha: 0.35),
              width: 1.0,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (headerTitle != null) ...[
                Row(
                  children: [
                    Icon(Icons.equalizer, size: 13, color: accentColor),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        headerTitle!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          color: accentColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
              ],
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: channels.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 5,
                  mainAxisSpacing: 5,
                  mainAxisExtent: 204,
                ),
                itemBuilder: (_, i) => _ReaperChannelStrip(
                  channel: channels[i],
                  index: i,
                  keyPrefix: keyPrefix,
                  channelPrefix: channelPrefix,
                  accentColor: accentColor,
                  ultraCompact: false,
                  ultraShort: false,
                  onCycleStatus: () => onCycleStatus(i),
                  onSelectProgram: () => onSelectProgram(i),
                  onTogglePadSampler: () => onTogglePadSampler(i),
                  onToggleStepSeq: () => onToggleStepSeq(i),
                  onPanChanged: (p) => onPanChanged(i, p),
                  onVolumeChanged: (v) => onVolumeChanged(i, v),
                  onToggleMute: () => onToggleMute(i),
                  onToggleSolo: () => onToggleSolo(i),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ReaperChannelStrip extends StatelessWidget {
  final CombiTimbreConfig channel;
  final int index;
  final String keyPrefix;
  final String channelPrefix;
  final Color accentColor;
  final bool ultraCompact;
  final bool ultraShort;

  final VoidCallback onCycleStatus;
  final VoidCallback onSelectProgram;
  final VoidCallback onTogglePadSampler;
  final VoidCallback onToggleStepSeq;
  final ValueChanged<int> onPanChanged;
  final ValueChanged<int> onVolumeChanged;
  final VoidCallback onToggleMute;
  final VoidCallback onToggleSolo;

  const _ReaperChannelStrip({
    required this.channel,
    required this.index,
    required this.keyPrefix,
    required this.channelPrefix,
    required this.accentColor,
    required this.ultraCompact,
    required this.ultraShort,
    required this.onCycleStatus,
    required this.onSelectProgram,
    required this.onTogglePadSampler,
    required this.onToggleStepSeq,
    required this.onPanChanged,
    required this.onVolumeChanged,
    required this.onToggleMute,
    required this.onToggleSolo,
  });

  String _panShort(int pan) {
    if (pan == 64) return 'C';
    if (pan < 64) return 'L${64 - pan}';
    return 'R${pan - 64}';
  }

  @override
  Widget build(BuildContext context) {
    final t = channel;
    final numStr = t.timbreNumber.toString().padLeft(2, '0');
    final isInt = t.status == 'INT' || t.status == 'PLAY' || t.status == 'REC';
    final isExt = t.status == 'EXT';
    final statusColor = isInt
        ? const Color(0xFF00E676)
        : (isExt ? const Color(0xFFFFC107) : const Color(0xFF253047));
    final borderColor = t.solo
        ? const Color(0xFFFFC107)
        : t.padSamplerOn
            ? const Color(0xFFE040FB)
            : (isInt ? accentColor.withValues(alpha: 0.72) : const Color(0xFF222D44));

    return LayoutBuilder(
      builder: (context, box) {
        final stripW = box.maxWidth;
        final isSlim = stripW < 62;
        final isMicro = stripW < 50;
        final padH = isMicro ? 1.5 : (isSlim ? 2.0 : 4.0);
        final padV = ultraShort ? 2.0 : (ultraCompact ? 3.0 : 4.0);
        final sideColW = isMicro ? 16.5 : (isSlim ? 19.0 : 25.0);
        final progBoxH = ultraShort ? 22.0 : (isSlim ? 26.0 : 32.0);
        final panBarH = ultraShort ? 13.0 : 15.0;

        final statusShort = isSlim
            ? (t.status == 'INT'
                ? 'I'
                : (t.status == 'EXT'
                    ? 'E'
                    : (t.status == 'OFF' ? 'O' : t.status.substring(0, 1))))
            : t.status;

        return Container(
          key: ValueKey('${keyPrefix}_mixer_ch_${t.timbreNumber}'),
          padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
          decoration: BoxDecoration(
            color: t.muted ? const Color(0xFF0A0D14) : const Color(0xFF0E1420),
            borderRadius: BorderRadius.circular(isSlim ? 6 : 8),
            border: Border.all(
              color: borderColor,
              width: (t.solo || t.padSamplerOn) ? 1.2 : 0.85,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Header: Nomor Channel + Status Pill
              SizedBox(
                height: ultraShort ? 13 : 15,
                child: Row(
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          isMicro ? numStr : '$channelPrefix$numStr',
                          style: TextStyle(
                            color: accentColor,
                            fontSize: isSlim ? 8.5 : 9.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 2),
                    GestureDetector(
                      key: ValueKey('${keyPrefix}_status_ch_${t.timbreNumber}'),
                      onTap: onCycleStatus,
                      child: Tooltip(
                        message: 'Status ${t.status} (Tap untuk ganti INT / EXT / OFF)',
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: isSlim ? 3 : 4.5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: statusColor,
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Text(
                            statusShort,
                            style: TextStyle(
                              color: (isInt || isExt) ? Colors.black : Colors.white70,
                              fontSize: isSlim ? 7.5 : 8.0,
                              fontWeight: FontWeight.w900,
                              height: 1.0,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: ultraShort ? 1.5 : 2.5),

              // 2. Select Program ATAU Badge Sampler (jika Pad Sampler ON)
              if (t.padSamplerOn)
                Tooltip(
                  message: '$channelPrefix$numStr: Pad Sampler Aktif',
                  child: Container(
                    key: ValueKey('${keyPrefix}_sampler_badge_ch_${t.timbreNumber}'),
                    height: progBoxH,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE040FB).withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: const Color(0xFFE040FB), width: 0.9),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.apps_rounded, size: 12, color: Color(0xFFE040FB)),
                          if (!isMicro) ...[
                            const SizedBox(width: 2),
                            const Text(
                              'SAMPLER',
                              style: TextStyle(
                                fontSize: 7.5,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFFF3B3FF),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                )
              else
                Tooltip(
                  message: '${t.bankCode} — ${t.programName}\nTap untuk pilih Program',
                  child: InkWell(
                    key: ValueKey('${keyPrefix}_select_prog_ch_${t.timbreNumber}'),
                    borderRadius: BorderRadius.circular(5),
                    onTap: onSelectProgram,
                    child: Container(
                      height: progBoxH,
                      padding: EdgeInsets.symmetric(
                        horizontal: isSlim ? 2.5 : 4.5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141C2D),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: const Color(0xFF28435E), width: 0.8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            t.bankCode,
                            maxLines: 1,
                            overflow: TextOverflow.clip,
                            style: TextStyle(
                              color: accentColor,
                              fontSize: isSlim ? 7.2 : 8.0,
                              fontWeight: FontWeight.w900,
                              height: 1.0,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            t.programName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: isSlim ? 7.5 : 8.5,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              height: 1.05,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              SizedBox(height: ultraShort ? 1.5 : 2.5),

              // 3. Mini Horizontal Pan Bar (Drag kiri/kanan + Double-tap reset ke Center 64 + Magnifier)
              _ReaperMiniPanBar(
                height: panBarH,
                pan: t.pan,
                label: '$channelPrefix$numStr Pan',
                shortText: _panShort(t.pan),
                accentColor: accentColor,
                onChanged: onPanChanged,
              ),
              SizedBox(height: ultraShort ? 2.0 : 3.0),

              // 4. AREA TENGAH REAPER: Fader Volume Vertikal + Kolom Tombol M / S / P / St di sampingnya
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Vertical Fader Volume (penuh tinggi area tengah)
                    Expanded(
                      child: _ReaperVerticalFader(
                        key: ValueKey('${keyPrefix}_fader_ch_${t.timbreNumber}'),
                        value: t.volume,
                        muted: t.muted || t.status == 'OFF',
                        solo: t.solo,
                        accentColor: accentColor,
                        magnifierLabel: '$channelPrefix$numStr Vol',
                        onChanged: onVolumeChanged,
                        onReset: () => onVolumeChanged(100),
                      ),
                    ),
                    SizedBox(width: isSlim ? 1.5 : 3.0),
                    // Samping Fader: Mute (M), Solo (S), Pad (P), Step (St)
                    SizedBox(
                      width: sideColW,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _ReaperSideToggleButton(
                              key: ValueKey('${keyPrefix}_mute_btn_ch_${t.timbreNumber}'),
                              label: 'M',
                              tooltip: 'Mute $channelPrefix$numStr',
                              active: t.muted,
                              activeColor: const Color(0xFFFF3D57),
                              activeTextColor: Colors.black,
                              compact: isSlim,
                              onTap: onToggleMute,
                            ),
                          ),
                          const SizedBox(height: 1.5),
                          Expanded(
                            child: _ReaperSideToggleButton(
                              key: ValueKey('${keyPrefix}_solo_btn_ch_${t.timbreNumber}'),
                              label: 'S',
                              tooltip: 'Solo $channelPrefix$numStr',
                              active: t.solo,
                              activeColor: const Color(0xFFFFC107),
                              activeTextColor: Colors.black,
                              compact: isSlim,
                              onTap: onToggleSolo,
                            ),
                          ),
                          const SizedBox(height: 1.5),
                          Expanded(
                            child: _ReaperSideToggleButton(
                              key: ValueKey('${keyPrefix}_pad_sampler_btn_ch_${t.timbreNumber}'),
                              label: isSlim ? 'P' : 'Pad',
                              tooltip: 'Pad Sampler $channelPrefix$numStr',
                              active: t.padSamplerOn,
                              activeColor: const Color(0xFFE040FB),
                              activeTextColor: Colors.black,
                              compact: isSlim,
                              onTap: onTogglePadSampler,
                            ),
                          ),
                          const SizedBox(height: 1.5),
                          Expanded(
                            child: _ReaperSideToggleButton(
                              key: ValueKey('${keyPrefix}_step_btn_ch_${t.timbreNumber}'),
                              label: isSlim ? 'St' : 'Stp',
                              tooltip: 'Step Sequencer $channelPrefix$numStr',
                              active: t.stepSeqOn,
                              activeColor: const Color(0xFF7C4DFF),
                              activeTextColor: Colors.white,
                              compact: isSlim,
                              onTap: onToggleStepSeq,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: ultraShort ? 1.5 : 2.0),

              // 5. Angka Volume di bawah strip
              SizedBox(
                height: ultraShort ? 11 : 12.5,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    isSlim ? '${t.volume}' : 'Vol ${t.volume}',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: isSlim ? 8.5 : 9.0,
                      fontWeight: FontWeight.w900,
                      color: t.muted
                          ? Colors.white38
                          : (t.solo ? const Color(0xFFFFC107) : Colors.white),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ReaperSideToggleButton extends StatelessWidget {
  final String label;
  final String tooltip;
  final bool active;
  final Color activeColor;
  final Color activeTextColor;
  final bool compact;
  final VoidCallback onTap;

  const _ReaperSideToggleButton({
    super.key,
    required this.label,
    required this.tooltip,
    required this.active,
    required this.activeColor,
    required this.activeTextColor,
    required this.compact,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? activeColor : const Color(0xFF182032),
            borderRadius: BorderRadius.circular(3.5),
            border: Border.all(
              color: active ? Colors.white60 : const Color(0xFF2B3954),
              width: 0.65,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: compact ? 8.0 : 9.0,
                  fontWeight: FontWeight.w900,
                  color: active ? activeTextColor : Colors.white70,
                  height: 1.0,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Horizontal compact Pan bar (0..127, center 64) ala Reaper track pan control.
class _ReaperMiniPanBar extends StatefulWidget {
  final double height;
  final int pan;
  final String label;
  final String shortText;
  final Color accentColor;
  final ValueChanged<int> onChanged;

  const _ReaperMiniPanBar({
    required this.height,
    required this.pan,
    required this.label,
    required this.shortText,
    required this.accentColor,
    required this.onChanged,
  });

  @override
  State<_ReaperMiniPanBar> createState() => _ReaperMiniPanBarState();
}

class _ReaperMiniPanBarState extends State<_ReaperMiniPanBar> {
  final ControlMagnifierController _magnifier = ControlMagnifierController();
  double _dragAccum = 64;

  @override
  void dispose() {
    _magnifier.dispose();
    super.dispose();
  }

  String _formatPan(int p) {
    if (p == 64) return 'C';
    return p < 64 ? 'L${64 - p}' : 'R${p - 64}';
  }

  @override
  Widget build(BuildContext context) {
    final norm = (widget.pan / 127.0).clamp(0.0, 1.0);
    return Tooltip(
      message: '${widget.label}: ${widget.shortText} (Drag kiri/kanan · Double-tap = Center)',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: () => widget.onChanged(64),
        onHorizontalDragStart: (d) {
          _dragAccum = widget.pan.toDouble();
          _magnifier.show(
            context: context,
            globalPosition: d.globalPosition,
            label: widget.label,
            valueText: _formatPan(widget.pan),
            accentColor: widget.accentColor,
          );
        },
        onHorizontalDragUpdate: (d) {
          _dragAccum = (_dragAccum + d.delta.dx * 1.1).clamp(0.0, 127.0);
          final next = _dragAccum.round();
          widget.onChanged(next);
          _magnifier.update(
            globalPosition: d.globalPosition,
            label: widget.label,
            valueText: _formatPan(next),
            accentColor: widget.accentColor,
          );
        },
        onHorizontalDragEnd: (_) => _magnifier.hide(),
        onHorizontalDragCancel: () => _magnifier.hide(),
        child: Container(
          height: widget.height,
          decoration: BoxDecoration(
            color: const Color(0xFF0A0F1A),
            borderRadius: BorderRadius.circular(3.5),
            border: Border.all(color: const Color(0xFF253452), width: 0.7),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Garis tengah (Center 64)
              Container(width: 1, color: Colors.white24),
              // Indikator posisi pan dari center
              LayoutBuilder(
                builder: (_, box) {
                  final centerX = box.maxWidth * 0.5;
                  final targetX = box.maxWidth * norm;
                  final left = targetX < centerX ? targetX : centerX;
                  final width = (targetX - centerX).abs().clamp(2.0, box.maxWidth);
                  return Stack(
                    children: [
                      Positioned(
                        left: left,
                        top: 1,
                        bottom: 1,
                        width: width,
                        child: Container(
                          decoration: BoxDecoration(
                            color: widget.accentColor.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.shortText,
                  style: const TextStyle(
                    fontSize: 7.5,
                    fontWeight: FontWeight.w900,
                    color: Colors.white,
                    height: 1.0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Vertical Volume Fader presisi ala Reaper Mixer:
/// - Track dB groove + level fill + thumb hardware persegi dengan garis tengah
/// - Mendukung drag vertikal halus, tap-to-jump, double-tap reset (100), dan Kaca Pembesar overlay.
class _ReaperVerticalFader extends StatefulWidget {
  final int value; // 0..127
  final bool muted;
  final bool solo;
  final Color accentColor;
  final String magnifierLabel;
  final ValueChanged<int> onChanged;
  final VoidCallback onReset;

  const _ReaperVerticalFader({
    super.key,
    required this.value,
    required this.muted,
    required this.solo,
    required this.accentColor,
    required this.magnifierLabel,
    required this.onChanged,
    required this.onReset,
  });

  @override
  State<_ReaperVerticalFader> createState() => _ReaperVerticalFaderState();
}

class _ReaperVerticalFaderState extends State<_ReaperVerticalFader> {
  final ControlMagnifierController _magnifier = ControlMagnifierController();
  double _dragVal = 100;
  bool _dragging = false;

  @override
  void dispose() {
    _magnifier.dispose();
    super.dispose();
  }

  void _updateFromLocalY(double localY, double height, Offset globalPosition) {
    final usableH = (height - 14).clamp(20.0, 600.0);
    final ratio = (1.0 - ((localY - 7) / usableH)).clamp(0.0, 1.0);
    final next = (ratio * 127.0).round().clamp(0, 127);
    _dragVal = next.toDouble();
    widget.onChanged(next);
    _magnifier.update(
      globalPosition: globalPosition,
      label: widget.magnifierLabel,
      valueText: '$next',
      accentColor: widget.muted ? Colors.white54 : widget.accentColor,
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeColor = widget.muted
        ? Colors.white24
        : (widget.solo ? const Color(0xFFFFC107) : widget.accentColor);

    return LayoutBuilder(
      builder: (context, box) {
        final h = box.maxHeight;
        final ratio = (widget.value / 127.0).clamp(0.0, 1.0);
        const capH = 14.0;
        final trackUsable = (h - capH).clamp(4.0, 1000.0);
        final capTop = (1.0 - ratio) * trackUsable;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onDoubleTap: widget.onReset,
          onTapDown: (d) {
            _magnifier.show(
              context: context,
              globalPosition: d.globalPosition,
              label: widget.magnifierLabel,
              valueText: '${widget.value}',
              accentColor: activeColor,
            );
            _updateFromLocalY(d.localPosition.dy, h, d.globalPosition);
          },
          onTapUp: (_) => _magnifier.hide(),
          onTapCancel: () => _magnifier.hide(),
          onVerticalDragStart: (d) {
            setState(() => _dragging = true);
            _dragVal = widget.value.toDouble();
            _magnifier.show(
              context: context,
              globalPosition: d.globalPosition,
              label: widget.magnifierLabel,
              valueText: '${widget.value}',
              accentColor: activeColor,
            );
          },
          onVerticalDragUpdate: (d) {
            final scale = (127.0 / trackUsable.clamp(45.0, 320.0));
            _dragVal = (_dragVal - d.delta.dy * scale).clamp(0.0, 127.0);
            final next = _dragVal.round();
            widget.onChanged(next);
            _magnifier.update(
              globalPosition: d.globalPosition,
              label: widget.magnifierLabel,
              valueText: '$next',
              accentColor: activeColor,
            );
          },
          onVerticalDragEnd: (_) {
            setState(() => _dragging = false);
            _magnifier.hide();
          },
          onVerticalDragCancel: () {
            setState(() => _dragging = false);
            _magnifier.hide();
          },
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0xFF070A11),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: _dragging ? activeColor : const Color(0xFF1F2B42),
                width: _dragging ? 1.0 : 0.7,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Groove track tengah
                Positioned(
                  top: 6,
                  bottom: 6,
                  child: Container(
                    width: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFF172033),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Colored active level bar dari bawah
                Positioned(
                  bottom: 6,
                  height: (ratio * (h - 12).clamp(0.0, 1000.0)).clamp(0.0, 1000.0),
                  child: Container(
                    width: 4,
                    decoration: BoxDecoration(
                      color: activeColor.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Hardware Reaper Fader Cap
                Positioned(
                  top: capTop,
                  left: 2,
                  right: 2,
                  height: capH,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: _dragging
                            ? [activeColor, activeColor.withValues(alpha: 0.7)]
                            : const [Color(0xFF3E4B64), Color(0xFF232C3F)],
                      ),
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(
                        color: _dragging ? Colors.white : Colors.white38,
                        width: 0.75,
                      ),
                      boxShadow: const [
                        BoxShadow(color: Colors.black87, blurRadius: 2, offset: Offset(0, 1)),
                      ],
                    ),
                    child: Center(
                      child: Container(
                        height: 1.5,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        color: _dragging ? Colors.black : activeColor,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

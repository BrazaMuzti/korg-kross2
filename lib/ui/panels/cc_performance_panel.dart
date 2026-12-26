import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/kross2_editor_state.dart';
import '../widgets/collapsible_panel.dart';
import '../widgets/double_tap_reset_wrapper.dart';
import '../widgets/knobs_and_graphs.dart';

/// Halaman/Panel CC Performance & 16-Channel Mixer sesuai KORG KROSS Parameter Guide:
///   A. Real-Time Tone Adjust & EG Control (CC#74, 71, 79, 75, 70, 72)
///   B. Virtual Expression Controller (JS-Y CC#02, Ribbon CC#16, SW1 CC#80, SW2 CC#81, Porta CC#65)
///   C. 16-Channel Combination & Sequencer Mixer (CC#07 Vol, CC#11 Exp, CC#10 Pan, Mute/Solo)
///   D. Effects & Performance Quick Control (CC#92 IFX Bypass, CC#94 MFX Bypass, CC#93 MFX1, CC#91 MFX2)
class CcPerformancePanel extends StatelessWidget {
  const CcPerformancePanel({super.key});

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();

    final panelA = _ToneEgCcCard(editor: editor);
    final panelB = _VirtualExpressionCard(editor: editor);
    final panelD = _EffectsQuickControlCard(editor: editor);
    final panelC = _Mixer16ChannelCard(editor: editor);

    return Column(
      children: [
        // Live MIDI TX Feedback Bar
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: const BoxDecoration(
            color: Color(0xFF0A0F1A),
            border: Border(bottom: BorderSide(color: Color(0xFF1F2B42))),
          ),
          child: Row(
            children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: editor.ccFeedbackPulse
                      ? const Color(0xFF00E676)
                      : const Color(0xFF1E2D3D),
                  boxShadow: editor.ccFeedbackPulse
                      ? const [BoxShadow(color: Color(0xFF00E676), blurRadius: 8)]
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'MIDI CC Live TX (Ch ${editor.activeTxChannel + 1}): ${editor.lastMidiCcFeedback}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF00E5FF),
                  ),
                ),
              ),
              Text(
                '${editor.patchNumber} · ${editor.patchName}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10.5, color: Colors.white60),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(8),
            children: [
              LayoutBuilder(
                builder: (_, c) {
                  if (c.maxWidth >= 900) {
                    return Column(
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 38, child: panelA),
                            const SizedBox(width: 8),
                            Expanded(flex: 38, child: panelB),
                            const SizedBox(width: 8),
                            Expanded(flex: 24, child: panelD),
                          ],
                        ),
                        const SizedBox(height: 8),
                        panelC,
                      ],
                    );
                  }
                  if (c.maxWidth >= 600) {
                    return Column(
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: panelA),
                            const SizedBox(width: 8),
                            Expanded(child: panelB),
                          ],
                        ),
                        const SizedBox(height: 8),
                        panelD,
                        const SizedBox(height: 8),
                        panelC,
                      ],
                    );
                  }
                  return Column(
                    children: [
                      panelA,
                      const SizedBox(height: 8),
                      panelB,
                      const SizedBox(height: 8),
                      panelD,
                      const SizedBox(height: 8),
                      panelC,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// A. Real-Time Tone Adjust & EG Control (CC#74, 71, 79, 75, 70, 72)
// =============================================================================

class _ToneEgCcCard extends StatelessWidget {
  final Kross2EditorState editor;
  const _ToneEgCcCard({required this.editor});

  @override
  Widget build(BuildContext context) {
    return CollapsiblePanel(
      panelId: 'cc_perf_tone_eg',
      title: 'A. Real-Time Tone & EG (CC#74·71·79·75·70·72)',
      icon: Icons.tune,
      accentColor: const Color(0xFF00E5FF),
      headerTrailing: TextButton.icon(
        style: TextButton.styleFrom(
          visualDensity: VisualDensity.compact,
          foregroundColor: const Color(0xFFFFC107),
        ),
        onPressed: editor.resetToneEgCc,
        icon: const Icon(Icons.refresh, size: 14),
        label: const Text('RESET', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        alignment: WrapAlignment.spaceEvenly,
        children: [
          RotaryKnob(
            label: 'Cutoff #74',
            value: editor.rtCutoff.toDouble(),
            defaultValue: 64,
            markerValue: 64,
            size: 52,
            accentColor: const Color(0xFF00E5FF),
            onChanged: (v) => editor.sendToneEgCc(cutoff: v.round()),
          ),
          RotaryKnob(
            label: 'Reso/HPF #71',
            value: editor.rtResonance.toDouble(),
            defaultValue: 64,
            markerValue: 64,
            size: 52,
            accentColor: const Color(0xFF00E5FF),
            onChanged: (v) => editor.sendToneEgCc(resonance: v.round()),
          ),
          RotaryKnob(
            label: 'EG Int #79',
            value: editor.rtEgInt.toDouble(),
            defaultValue: 64,
            markerValue: 64,
            size: 52,
            accentColor: const Color(0xFF7C4DFF),
            onChanged: (v) => editor.sendToneEgCc(egInt: v.round()),
          ),
          RotaryKnob(
            label: 'Atk/Dcy #75',
            value: editor.autoDecay.toDouble(),
            defaultValue: 64,
            markerValue: 64,
            size: 52,
            accentColor: const Color(0xFF00E676),
            onChanged: (v) => editor.sendToneEgCc(attackDecay: v.round()),
          ),
          RotaryKnob(
            label: 'Sustain #70',
            value: editor.rtSustain.toDouble(),
            defaultValue: 64,
            markerValue: 64,
            size: 52,
            accentColor: const Color(0xFF00E676),
            onChanged: (v) => editor.sendToneEgCc(sustain: v.round()),
          ),
          RotaryKnob(
            label: 'Release #72',
            value: editor.rtRelease.toDouble(),
            defaultValue: 64,
            markerValue: 64,
            size: 52,
            accentColor: const Color(0xFFFFC107),
            onChanged: (v) => editor.sendToneEgCc(release: v.round()),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// B. Virtual Expression Controller (JS-Y CC#02, Ribbon CC#16, SW1/2, Porta)
// =============================================================================

class _VirtualExpressionCard extends StatelessWidget {
  final Kross2EditorState editor;
  const _VirtualExpressionCard({required this.editor});

  @override
  Widget build(BuildContext context) {
    return CollapsiblePanel(
      panelId: 'cc_perf_virtual_expr',
      title: 'B. Virtual Expression (JS-Y #02 · Ribbon #16 · SW1/2 · Porta #65)',
      icon: Icons.gamepad,
      accentColor: const Color(0xFF7C4DFF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Interactive XY Pad (X = Ribbon CC#16, Y = JS-Y CC#02)
              Expanded(
                child: Column(
                  children: [
                    LayoutBuilder(
                      builder: (ctx, c) {
                        final w = c.maxWidth.clamp(120.0, 240.0);
                        const h = 110.0;
                        return GestureDetector(
                          onPanDown: (d) => _updatePad(d.localPosition, w, h),
                          onPanUpdate: (d) => _updatePad(d.localPosition, w, h),
                          onPanEnd: (_) => _releasePad(),
                          onPanCancel: _releasePad,
                          child: Container(
                            width: w,
                            height: h,
                            decoration: BoxDecoration(
                              color: const Color(0xFF080C14),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: const Color(0xFF7C4DFF), width: 1.1),
                            ),
                            child: CustomPaint(
                              painter: _ExprPadPainter(
                                xNorm: editor.ribbonValue / 127.0,
                                yNorm: 1.0 - (editor.jsY / 127.0),
                              ),
                              child: Stack(
                                children: [
                                  Positioned(
                                    left: 6,
                                    top: 4,
                                    child: Text(
                                      'JS-Y #02: ${editor.jsY}',
                                      style: const TextStyle(fontSize: 9.5, color: Color(0xFF00E5FF), fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                  Positioned(
                                    right: 6,
                                    bottom: 4,
                                    child: Text(
                                      'Ribbon #16: ${editor.ribbonValue}',
                                      style: const TextStyle(fontSize: 9.5, color: Color(0xFFFFC107), fontWeight: FontWeight.w800),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      children: [
                        FilterChip(
                          visualDensity: VisualDensity.compact,
                          label: const Text('JS-Y Spring', style: TextStyle(fontSize: 9.5)),
                          selected: editor.jsYSpringBack,
                          onSelected: (v) => editor.updateVirtualExpression(jsYSpringBack: v),
                        ),
                        FilterChip(
                          visualDensity: VisualDensity.compact,
                          label: const Text('Ribbon Spring', style: TextStyle(fontSize: 9.5)),
                          selected: editor.ribbonSpringBack,
                          onSelected: (v) => editor.updateVirtualExpression(ribbonSpringBack: v),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              // Dedicated Sliders for JS-Y & Ribbon
              Column(
                children: [
                  const Text('JS-Y', style: TextStyle(fontSize: 9.5, color: Colors.white70)),
                  SizedBox(
                    height: 92,
                    child: DoubleTapResetWrapper(
                      tooltip: 'Double-klik untuk reset JS-Y (0)',
                      magnifierLabel: 'JS-Y',
                      magnifierValueText: '${editor.jsY}',
                      onReset: () => editor.updateVirtualExpression(jsY: 0),
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: Slider(
                          min: 0,
                          max: 127,
                          value: editor.jsY.toDouble(),
                          activeColor: const Color(0xFF00E5FF),
                          onChanged: (v) => editor.updateVirtualExpression(jsY: v.round()),
                          onChangeEnd: (_) {
                            if (editor.jsYSpringBack) editor.updateVirtualExpression(jsY: 0);
                          },
                        ),
                      ),
                    ),
                  ),
                  Text('${editor.jsY}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                ],
              ),
            ],
          ),
          // Horizontal Ribbon Slider (CC#16)
          Row(
            children: [
              const Text('Ribbon #16:', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
              Expanded(
                child: DoubleTapResetWrapper(
                  tooltip: 'Double-klik untuk reset Ribbon (64)',
                  magnifierLabel: 'Ribbon',
                  magnifierValueText: '${editor.ribbonValue}',
                  magnifierColor: const Color(0xFFFFC107),
                  onReset: () => editor.updateVirtualExpression(ribbon: 64),
                  child: Slider(
                    min: 0,
                    max: 127,
                    value: editor.ribbonValue.toDouble(),
                    activeColor: const Color(0xFFFFC107),
                    onChanged: (v) => editor.updateVirtualExpression(ribbon: v.round()),
                    onChangeEnd: (_) {
                      if (editor.ribbonSpringBack) editor.updateVirtualExpression(ribbon: 64);
                    },
                  ),
                ),
              ),
              Text('${editor.ribbonValue}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
            ],
          ),
          const Divider(height: 12, color: Colors.white12),
          // SW1 (CC#80), SW2 (CC#81), Portamento (CC#65)
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _SwitchTileButton(
                label: 'SW1 (#80)',
                active: editor.sw1On,
                mode: editor.sw1Mode,
                color: const Color(0xFF00E5FF),
                onChanged: (v) => editor.updateSw(sw1On: v),
                onToggleMode: () => editor.updateSw(sw1Mode: editor.sw1Mode == 'Momentary' ? 'Toggle' : 'Momentary'),
              ),
              _SwitchTileButton(
                label: 'SW2 (#81)',
                active: editor.sw2On,
                mode: editor.sw2Mode,
                color: const Color(0xFF00E676),
                onChanged: (v) => editor.updateSw(sw2On: v),
                onToggleMode: () => editor.updateSw(sw2Mode: editor.sw2Mode == 'Momentary' ? 'Toggle' : 'Momentary'),
              ),
              _SwitchTileButton(
                label: 'Porta (#65)',
                active: editor.portaSwOn,
                mode: editor.portaSwMode,
                color: const Color(0xFFFFC107),
                onChanged: (v) => editor.updateVirtualExpression(portaOn: v),
                onToggleMode: () => editor.updateVirtualExpression(
                  portaMode: editor.portaSwMode == 'Momentary' ? 'Toggle' : 'Momentary',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _updatePad(Offset pos, double w, double h) {
    final x = ((pos.dx / w) * 127).round().clamp(0, 127);
    final y = ((1.0 - (pos.dy / h)) * 127).round().clamp(0, 127);
    editor.updateVirtualExpression(ribbon: x, jsY: y);
  }

  void _releasePad() {
    if (editor.jsYSpringBack || editor.ribbonSpringBack) {
      editor.updateVirtualExpression(
        jsY: editor.jsYSpringBack ? 0 : null,
        ribbon: editor.ribbonSpringBack ? 64 : null,
      );
    }
  }
}

class _SwitchTileButton extends StatelessWidget {
  final String label;
  final bool active;
  final String mode;
  final Color color;
  final ValueChanged<bool> onChanged;
  final VoidCallback onToggleMode;

  const _SwitchTileButton({
    required this.label,
    required this.active,
    required this.mode,
    required this.color,
    required this.onChanged,
    required this.onToggleMode,
  });

  @override
  Widget build(BuildContext context) {
    final isMom = mode == 'Momentary';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: isMom ? null : () => onChanged(!active),
          onTapDown: isMom ? (_) => onChanged(true) : null,
          onTapUp: isMom ? (_) => onChanged(false) : null,
          onTapCancel: isMom ? () => onChanged(false) : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: active ? color : const Color(0xFF171E2E),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: active ? Colors.white : color.withValues(alpha: 0.55)),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
                color: active ? Colors.black : Colors.white,
              ),
            ),
          ),
        ),
        const SizedBox(height: 3),
        GestureDetector(
          onTap: onToggleMode,
          child: Text(
            isMom ? 'Momentary' : 'Toggle',
            style: const TextStyle(fontSize: 9, color: Colors.white60, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}

class _ExprPadPainter extends CustomPainter {
  final double xNorm;
  final double yNorm;
  _ExprPadPainter({required this.xNorm, required this.yNorm});

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()..color = const Color(0xFF1B2436)..strokeWidth = 1;
    canvas.drawLine(Offset(size.width / 2, 0), Offset(size.width / 2, size.height), gridPaint);
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), gridPaint);

    final pt = Offset((xNorm * size.width).clamp(6, size.width - 6), (yNorm * size.height).clamp(6, size.height - 6));
    canvas.drawCircle(pt, 10, Paint()..color = const Color(0xFF7C4DFF).withValues(alpha: 0.35));
    canvas.drawCircle(pt, 5, Paint()..color = const Color(0xFF00E5FF));
  }

  @override
  bool shouldRepaint(covariant _ExprPadPainter old) => old.xNorm != xNorm || old.yNorm != yNorm;
}

// =============================================================================
// D. Effects & Performance Quick Control (CC#92, CC#94, CC#93, CC#91)
// =============================================================================

class _EffectsQuickControlCard extends StatelessWidget {
  final Kross2EditorState editor;
  const _EffectsQuickControlCard({required this.editor});

  @override
  Widget build(BuildContext context) {
    return CollapsiblePanel(
      panelId: 'cc_perf_effects_quick',
      title: 'D. Effects Quick Ctrl (CC#92·94·93·91)',
      icon: Icons.auto_fix_high,
      accentColor: const Color(0xFFFFC107),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilterChip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  editor.ccIfxBypass ? 'IFX: BYPASS (#92)' : 'IFX: ACTIVE (#92)',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: editor.ccIfxBypass ? Colors.white : Colors.black,
                  ),
                ),
                selected: !editor.ccIfxBypass,
                selectedColor: const Color(0xFF00E676),
                backgroundColor: const Color(0xFF3A1D24),
                onSelected: (active) => editor.updateEffectsQuickCc(ifxBypass: !active),
              ),
              FilterChip(
                visualDensity: VisualDensity.compact,
                label: Text(
                  editor.ccMfxBypass ? 'MFX: BYPASS (#94)' : 'MFX: ACTIVE (#94)',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: editor.ccMfxBypass ? Colors.white : Colors.black,
                  ),
                ),
                selected: !editor.ccMfxBypass,
                selectedColor: const Color(0xFFFFC107),
                backgroundColor: const Color(0xFF3A1D24),
                onSelected: (active) => editor.updateEffectsQuickCc(mfxBypass: !active),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text('MFX1 #93:', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
              Expanded(
                child: DoubleTapResetWrapper(
                  tooltip: 'Double-klik untuk reset MFX1 Send (40)',
                  onReset: () => editor.updateEffectsQuickCc(mfx1Send: 40),
                  child: Slider(
                    min: 0,
                    max: 127,
                    value: editor.ccMfx1Send.toDouble(),
                    activeColor: const Color(0xFF00E5FF),
                    onChanged: (v) => editor.updateEffectsQuickCc(mfx1Send: v.round()),
                  ),
                ),
              ),
              Text('${editor.ccMfx1Send}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
            ],
          ),
          Row(
            children: [
              const Text('MFX2 #91:', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700)),
              Expanded(
                child: DoubleTapResetWrapper(
                  tooltip: 'Double-klik untuk reset MFX2 Send (64)',
                  onReset: () => editor.updateEffectsQuickCc(mfx2Send: 64),
                  child: Slider(
                    min: 0,
                    max: 127,
                    value: editor.rtMfx2Reverb.toDouble(),
                    activeColor: const Color(0xFFFFC107),
                    onChanged: (v) => editor.updateEffectsQuickCc(mfx2Send: v.round()),
                  ),
                ),
              ),
              Text('${editor.rtMfx2Reverb}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
            ],
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// C. 16-Channel Combination & Sequencer Mixer (CC#07, CC#11, CC#10, Mute/Solo)
// =============================================================================

class _Mixer16ChannelCard extends StatelessWidget {
  final Kross2EditorState editor;
  const _Mixer16ChannelCard({required this.editor});

  @override
  Widget build(BuildContext context) {
    return CollapsiblePanel(
      panelId: 'cc_perf_16ch_mixer',
      title: 'C. 16-Channel Combination & Sequencer Mixer (CC#07 Vol · CC#11 Expr · CC#10 Pan)',
      icon: Icons.equalizer,
      accentColor: const Color(0xFF00E676),
      child: SizedBox(
        height: 295,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: 16,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (_, ch) {
            final slot = editor.channelSlots[ch];
            final isTx = editor.activeTxChannel == ch;
            return Container(
              width: 78,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: isTx ? const Color(0xFF132638) : const Color(0xFF0B0F17),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: slot.muted
                      ? const Color(0xFFFF5252)
                      : (isTx ? const Color(0xFF00E5FF) : const Color(0xFF23304A)),
                  width: isTx ? 1.3 : 0.8,
                ),
              ),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: () => editor.setActiveTxChannel(ch),
                    child: Text(
                      'CH ${ch + 1}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: isTx ? const Color(0xFF00E5FF) : Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _MiniBtn(
                        label: 'M',
                        active: slot.muted,
                        color: const Color(0xFFFF5252),
                        onTap: () => editor.toggleChannelMute(ch),
                      ),
                      const SizedBox(width: 4),
                      _MiniBtn(
                        label: 'S',
                        active: slot.solo,
                        color: const Color(0xFFFFC107),
                        onTap: () => editor.toggleChannelSolo(ch),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  RotaryKnob(
                    label: 'Pan #10',
                    value: slot.pan.toDouble(),
                    defaultValue: 64,
                    markerValue: 64,
                    size: 34,
                    accentColor: const Color(0xFF00E5FF),
                    valueFormatter: (v) {
                      final p = v.round();
                      if (p == 64) return 'C';
                      return p < 64 ? 'L${64 - p}' : 'R${p - 64}';
                    },
                    onChanged: (v) => editor.updateChannelMixerCc(ch, pan: v.round()),
                  ),
                  const SizedBox(height: 3),
                  RotaryKnob(
                    label: 'Exp #11',
                    value: slot.expression.toDouble(),
                    defaultValue: 127,
                    size: 34,
                    accentColor: const Color(0xFF7C4DFF),
                    onChanged: (v) => editor.updateChannelMixerCc(ch, expression: v.round()),
                  ),
                  Expanded(
                    child: DoubleTapResetWrapper(
                      tooltip: 'Double-klik untuk reset Volume Ch ${ch + 1} (100)',
                      magnifierLabel: 'Ch${ch + 1} Vol',
                      magnifierValueText: '${slot.volume}',
                      magnifierColor: const Color(0xFF00E676),
                      onReset: () => editor.updateChannelMixerCc(ch, volume: 100),
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: Slider(
                          min: 0,
                          max: 127,
                          value: slot.volume.toDouble(),
                          activeColor: slot.muted ? Colors.white24 : const Color(0xFF00E676),
                          onChanged: (v) => editor.updateChannelMixerCc(ch, volume: v.round()),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    'Vol ${slot.volume}',
                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF00E676)),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _MiniBtn extends StatelessWidget {
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;
  const _MiniBtn({required this.label, required this.active, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 22,
        height: 18,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? color : const Color(0xFF182032),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w900,
            color: active ? Colors.black : Colors.white70,
          ),
        ),
      ),
    );
  }
}

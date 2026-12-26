import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/kross2/kross2_effects_catalog.dart';
import '../../core/kross2/kross2_protocol.dart';
import '../../state/kross2_editor_state.dart';
import '../widgets/collapsible_panel.dart';
import '../widgets/knobs_and_graphs.dart';
import 'step_sequencer_page.dart';

export 'fx_pages.dart';


// =============================================================================
// PAGE G: AMS MIX / COMMON KEY TRACK (G1..G3 + Header Mini)
// =============================================================================

class AmsMixPage extends StatelessWidget {
  const AmsMixPage({super.key});

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final subIdx = editor.subTabIndexFor(EditorPageId.amsMix);
    return ListView(
      padding: const EdgeInsets.all(6),
      children: [
        _HeaderMiniStrip(
          panelId: 'g_header',
          title: 'AMS MIXER / COMMON KEY TRACK',
          chips: [
            'Mix1: ${editor.osc1AmsMix1.mixerType}',
            'Mix2: ${editor.amsMix2.mixerType}',
            'KTrk1 ${Kross2Protocol.noteNumberToName(editor.commonKeyTrack1.lowKey)}–${Kross2Protocol.noteNumberToName(editor.commonKeyTrack1.highKey)}',
            'KTrk2 ${Kross2Protocol.noteNumberToName(editor.commonKeyTrack2.lowKey)}–${Kross2Protocol.noteNumberToName(editor.commonKeyTrack2.highKey)}',
          ],
        ),
        if (subIdx == 0)
          _DualAmsMixerTab(
            editor: editor,
            leftUnit: editor.osc1AmsMix1,
            leftSlot: 0,
            rightUnit: editor.amsMix2,
            rightSlot: 2,
            idPrefix: 'g1',
          )
        else if (subIdx == 1)
          _DualAmsMixerTab(
            editor: editor,
            leftUnit: editor.osc2AmsMix1,
            leftSlot: 1,
            rightUnit: editor.osc2AmsMix2,
            rightSlot: 3,
            idPrefix: 'g2',
          )
        else
          Column(
            children: [
              _CommonKeyboardTrackCard(
                panelId: 'g3_ckeytrk1',
                title: 'Keyboard Track 1 (Common / OSC1 · 03 00 12 00)',
                kt: editor.commonKeyTrack1,
                ktNumber: 1,
                editor: editor,
                accent: const Color(0xFF00E5FF),
              ),
              _CommonKeyboardTrackCard(
                panelId: 'g3_ckeytrk2',
                title: 'Keyboard Track 2 (Common / OSC1 · 03 00 22 00)',
                kt: editor.commonKeyTrack2,
                ktNumber: 2,
                editor: editor,
                accent: const Color(0xFF7C4DFF),
              ),
            ],
          ),
      ],
    );
  }
}

class _DualAmsMixerTab extends StatelessWidget {
  final Kross2EditorState editor;
  final AmsMixerUnit leftUnit;
  final int leftSlot;
  final AmsMixerUnit rightUnit;
  final int rightSlot;
  final String idPrefix;
  const _DualAmsMixerTab({
    required this.editor,
    required this.leftUnit,
    required this.leftSlot,
    required this.rightUnit,
    required this.rightSlot,
    required this.idPrefix,
  });

  @override
  Widget build(BuildContext context) {
    final leftCard = _AmsMixerCard(editor: editor, unit: leftUnit, id: '${idPrefix}_m1', mixerSlot: leftSlot);
    final rightCard = _AmsMixerCard(editor: editor, unit: rightUnit, id: '${idPrefix}_m2', mixerSlot: rightSlot);
    return LayoutBuilder(
      builder: (_, c) {
        if (c.maxWidth >= 600) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: leftCard),
              const SizedBox(width: 6),
              Expanded(child: rightCard),
            ],
          );
        }
        return Column(children: [leftCard, rightCard]);
      },
    );
  }
}

class _AmsMixerCard extends StatelessWidget {
  final Kross2EditorState editor;
  final AmsMixerUnit unit;
  final String id;
  final int mixerSlot;
  const _AmsMixerCard({required this.editor, required this.unit, required this.id, required this.mixerSlot});

  List<Widget> _buildDynamicControls() {
    const amsASrcIdx = 0x01;
    final txSlot = mixerSlot;
    switch (unit.mixerType) {
      case 'Offset':
        return [
          _SimpleDropdown(
            label: 'AMS A',
            value: unit.amsA,
            items: Kross2Catalog.amsSources,
            onChanged: (v) {
              unit.amsA = v;
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: amsASrcIdx, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
            },
          ),
          RotaryKnob(
            label: 'Offset Amt',
            value: unit.offsetAmount.clamp(-199, 199).toDouble(),
            min: -199,
            max: 199,
            defaultValue: 0,
            size: 46,
            onChanged: (v) {
              unit.offsetAmount = v.round().clamp(-199, 199);
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x06, value: unit.offsetAmount);
            },
          ),
          RotaryKnob(
            label: 'Offset',
            value: unit.offsetValue.clamp(-199, 199).toDouble(),
            min: -199,
            max: 199,
            defaultValue: 0,
            size: 46,
            onChanged: (v) {
              unit.offsetValue = v.round().clamp(-199, 199);
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x05, value: unit.offsetValue);
            },
          ),
        ];
      case 'Smoothing':
        return [
          _SimpleDropdown(
            label: 'AMS A',
            value: unit.amsA,
            items: Kross2Catalog.amsSources,
            onChanged: (v) {
              unit.amsA = v;
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: amsASrcIdx, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
            },
          ),
          RotaryKnob(
            label: 'Attack',
            value: unit.smoothAttack.toDouble(),
            min: 0,
            max: 99,
            defaultValue: 0,
            size: 46,
            onChanged: (v) {
              unit.smoothAttack = v.round();
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x07, value: unit.smoothAttack);
            },
          ),
          RotaryKnob(
            label: 'Decay',
            value: unit.smoothDecay.toDouble(),
            min: 0,
            max: 99,
            defaultValue: 0,
            size: 46,
            onChanged: (v) {
              unit.smoothDecay = v.round();
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x08, value: unit.smoothDecay);
            },
          ),
        ];
      case 'Shape':
        return [
          _SimpleDropdown(
            label: 'AMS A',
            value: unit.amsA,
            items: Kross2Catalog.amsSources,
            onChanged: (v) {
              unit.amsA = v;
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: amsASrcIdx, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
            },
          ),
          RotaryKnob(
            label: 'Shape',
            value: unit.shapeValue.toDouble(),
            min: -99,
            max: 99,
            defaultValue: 0,
            size: 46,
            onChanged: (v) {
              unit.shapeValue = v.round();
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x09, value: unit.shapeValue);
            },
          ),
          _SimpleDropdown(
            label: 'Mode',
            value: unit.shapeMode,
            items: const ['Symmetric', 'Asymmetric'],
            onChanged: (v) {
              unit.shapeMode = v;
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x0A, value: v == 'Asymmetric' ? 1 : 0, realtime: false);
            },
          ),
        ];
      case 'Quantize':
        return [
          _SimpleDropdown(
            label: 'AMS A',
            value: unit.amsA,
            items: Kross2Catalog.amsSources,
            onChanged: (v) {
              unit.amsA = v;
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: amsASrcIdx, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
            },
          ),
          RotaryKnob(
            label: 'Steps',
            value: unit.quantizeSteps.clamp(2, 32).toDouble(),
            min: 2,
            max: 32,
            defaultValue: 4,
            size: 46,
            onChanged: (v) {
              unit.quantizeSteps = v.round().clamp(2, 32);
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x0B, value: unit.quantizeSteps);
            },
          ),
        ];
      case 'Gate Control':
        return [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Below Thresh', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF00E5FF))),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(unit.gateBelowIsAms ? 'Mode: AMS' : 'Mode: Fixed Value', style: const TextStyle(fontSize: 10)),
                    selected: unit.gateBelowIsAms,
                    selectedColor: const Color(0xFF00E5FF).withValues(alpha: 0.25),
                    onSelected: (v) {
                      unit.gateBelowIsAms = v;
                      editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x0F, value: v ? 1 : 0, realtime: false);
                    },
                  ),
                  Opacity(
                    opacity: unit.gateBelowIsAms ? 0.4 : 1.0,
                    child: IgnorePointer(
                      ignoring: unit.gateBelowIsAms,
                      child: RotaryKnob(
                        label: 'Fixed Val',
                        value: unit.gateBelowFixed.toDouble(),
                        min: -99,
                        max: 99,
                        defaultValue: 0,
                        size: 42,
                        onChanged: (v) {
                          unit.gateBelowFixed = v.round();
                          editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x10, value: unit.gateBelowFixed);
                        },
                      ),
                    ),
                  ),
                  Opacity(
                    opacity: unit.gateBelowIsAms ? 1.0 : 0.4,
                    child: IgnorePointer(
                      ignoring: !unit.gateBelowIsAms,
                      child: _SimpleDropdown(
                        label: 'AMS Source',
                        value: unit.gateBelowAms,
                        items: Kross2Catalog.amsSources,
                        onChanged: (v) {
                          unit.gateBelowAms = v;
                          editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x13, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('At & Abv Thresh', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFFFC107))),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(unit.gateAtAbvIsAms ? 'Mode: AMS' : 'Mode: Fixed Value', style: const TextStyle(fontSize: 10)),
                    selected: unit.gateAtAbvIsAms,
                    selectedColor: const Color(0xFFFFC107).withValues(alpha: 0.25),
                    onSelected: (v) {
                      unit.gateAtAbvIsAms = v;
                      editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x11, value: v ? 1 : 0, realtime: false);
                    },
                  ),
                  Opacity(
                    opacity: unit.gateAtAbvIsAms ? 0.4 : 1.0,
                    child: IgnorePointer(
                      ignoring: unit.gateAtAbvIsAms,
                      child: RotaryKnob(
                        label: 'Fixed Val',
                        value: unit.gateAtAbvFixed.toDouble(),
                        min: -99,
                        max: 99,
                        defaultValue: 99,
                        size: 42,
                        onChanged: (v) {
                          unit.gateAtAbvFixed = v.round();
                          editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x12, value: unit.gateAtAbvFixed);
                        },
                      ),
                    ),
                  ),
                  Opacity(
                    opacity: unit.gateAtAbvIsAms ? 1.0 : 0.4,
                    child: IgnorePointer(
                      ignoring: !unit.gateAtAbvIsAms,
                      child: _SimpleDropdown(
                        label: 'AMS Source',
                        value: unit.gateAtAbvAms,
                        items: Kross2Catalog.amsSources,
                        onChanged: (v) {
                          unit.gateAtAbvAms = v;
                          editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x14, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Gate Control', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFFF5252))),
              const SizedBox(height: 4),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _SimpleDropdown(
                    label: 'Source',
                    value: unit.gateSource,
                    items: Kross2Catalog.amsSources,
                    onChanged: (v) {
                      unit.gateSource = v;
                      editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x0C, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
                    },
                  ),
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    label: const Text('Control at note-on only', style: TextStyle(fontSize: 10)),
                    selected: unit.gateNoteOnOnly,
                    selectedColor: const Color(0xFFFF5252),
                    onSelected: (v) {
                      unit.gateNoteOnOnly = v;
                      editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x0D, value: v ? 1 : 0, realtime: false);
                    },
                  ),
                  RotaryKnob(
                    label: 'Threshold',
                    value: unit.gateThreshold.toDouble(),
                    min: -99,
                    max: 99,
                    defaultValue: 0,
                    size: 42,
                    onChanged: (v) {
                      unit.gateThreshold = v.round();
                      editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x0E, value: unit.gateThreshold);
                    },
                  ),
                ],
              ),
            ],
          ),
        ];
      case 'A+B':
      case 'Amt A+B':
      default:
        return [
          _SimpleDropdown(
            label: 'AMS A',
            value: unit.amsA,
            items: Kross2Catalog.amsSources,
            onChanged: (v) {
              unit.amsA = v;
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: amsASrcIdx, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
            },
          ),
          RotaryKnob(
            label: 'Amt A',
            value: unit.amountA.toDouble(),
            min: -99,
            max: 99,
            defaultValue: 0,
            size: 46,
            onChanged: (v) {
              unit.amountA = v.round();
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x02, value: unit.amountA);
            },
          ),
          _SimpleDropdown(
            label: 'AMS B',
            value: unit.amsB,
            items: Kross2Catalog.amsSources,
            onChanged: (v) {
              unit.amsB = v;
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x03, value: Kross2Catalog.amsSources.indexOf(v), realtime: false);
            },
          ),
          RotaryKnob(
            label: 'Amt B',
            value: unit.amountB.toDouble(),
            min: -99,
            max: 99,
            defaultValue: 0,
            size: 46,
            onChanged: (v) {
              unit.amountB = v.round();
              editor.commitAmsMixerParam(mixerSlot: txSlot, paramIndex: 0x04, value: unit.amountB);
            },
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final outLabel = (mixerSlot == 2 || mixerSlot == 3) ? 'AMS Mixer 2 Out' : 'AMS Mixer 1 Out';
    const typeList = Kross2Catalog.amsMixerTypes;
    return CollapsiblePanel(
      panelId: 'ams_$id',
      title: unit.name,
      icon: Icons.merge_type,
      accentColor: const Color(0xFF7C4DFF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _AmsMixerSignalFlowDiagram(unit: unit, outputLabel: outLabel),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _SimpleDropdown(
                label: 'Mixer Type',
                value: unit.mixerType,
                items: typeList,
                onChanged: (v) {
                  unit.mixerType = v;
                  editor.commitAmsMixerParam(mixerSlot: mixerSlot, paramIndex: 0x00, value: typeList.indexOf(v), realtime: false);
                },
              ),
              ..._buildDynamicControls(),
            ],
          ),
        ],
      ),
    );
  }
}

class _CommonKeyboardTrackCard extends StatelessWidget {
  final String panelId;
  final String title;
  final KeyboardTrackConfig kt;
  final int ktNumber;
  final Kross2EditorState editor;
  final Color accent;
  const _CommonKeyboardTrackCard({
    required this.panelId,
    required this.title,
    required this.kt,
    required this.ktNumber,
    required this.editor,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return CollapsiblePanel(
      panelId: panelId,
      title: title,
      icon: Icons.piano,
      accentColor: accent,
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          RotaryKnob(label: 'Low Key', value: kt.lowKey.toDouble(), min: 0, max: kt.centerKey.toDouble(), size: 42, accentColor: accent, valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()), onChanged: (v) { kt.setLowKey(v.round()); editor.commitCommonKeyTrackParam(ktNumber: ktNumber, paramIndex: 0x00, value: kt.lowKey); }),
          RotaryKnob(label: 'Center Key', value: kt.centerKey.toDouble(), min: kt.lowKey.toDouble(), max: kt.highKey.toDouble(), size: 42, accentColor: const Color(0xFFFFC107), valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()), onChanged: (v) { kt.setCenterKey(v.round()); editor.commitCommonKeyTrackParam(ktNumber: ktNumber, paramIndex: 0x01, value: kt.centerKey); }),
          RotaryKnob(label: 'High Key', value: kt.highKey.toDouble(), min: kt.centerKey.toDouble(), max: 127, size: 42, accentColor: accent, valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()), onChanged: (v) { kt.setHighKey(v.round()); editor.commitCommonKeyTrackParam(ktNumber: ktNumber, paramIndex: 0x02, value: kt.highKey); }),
          RotaryKnob(label: 'Bot-Low', value: kt.bottomLow.toDouble(), min: -100, max: 100, defaultValue: 0, size: 42, valueFormatter: (v) => KeyboardTrackConfig.formatRamp(v.round()), onChanged: (v) { kt.bottomLow = v.round(); editor.commitCommonKeyTrackParam(ktNumber: ktNumber, paramIndex: 0x03, value: kt.bottomLow); }),
          RotaryKnob(label: 'Low-Ctr', value: kt.lowCenter.toDouble(), min: -100, max: 100, defaultValue: 0, size: 42, valueFormatter: (v) => KeyboardTrackConfig.formatRamp(v.round()), onChanged: (v) { kt.lowCenter = v.round(); editor.commitCommonKeyTrackParam(ktNumber: ktNumber, paramIndex: 0x04, value: kt.lowCenter); }),
          RotaryKnob(label: 'Ctr-Hi', value: kt.centerHigh.toDouble(), min: -100, max: 100, defaultValue: 0, size: 42, valueFormatter: (v) => KeyboardTrackConfig.formatRamp(v.round()), onChanged: (v) { kt.centerHigh = v.round(); editor.commitCommonKeyTrackParam(ktNumber: ktNumber, paramIndex: 0x05, value: kt.centerHigh); }),
          RotaryKnob(label: 'Hi-Top', value: kt.highTop.toDouble(), min: -100, max: 100, defaultValue: 0, size: 42, valueFormatter: (v) => KeyboardTrackConfig.formatRamp(v.round()), onChanged: (v) { kt.highTop = v.round(); editor.commitCommonKeyTrackParam(ktNumber: ktNumber, paramIndex: 0x06, value: kt.highTop); }),
        ],
      ),
    );
  }
}

class _AmsMixerSignalFlowDiagram extends StatelessWidget {
  final AmsMixerUnit unit;
  final String outputLabel;
  const _AmsMixerSignalFlowDiagram({required this.unit, required this.outputLabel});

  String _fmtAmt(int v) => v >= 0 ? '+$v' : '$v';

  int _previewOutput() {
    return switch (unit.mixerType) {
      'Gate Control' => unit.gateThreshold >= 0 ? unit.gateAtAbvFixed : unit.gateBelowFixed,
      'Offset' => (unit.offsetAmount + unit.offsetValue).clamp(-99, 99),
      'Quantize' => unit.quantizeSteps > 0 ? ((unit.amountA / unit.quantizeSteps).round() * unit.quantizeSteps).clamp(-99, 99) : unit.amountA,
      'Smoothing' => ((unit.amountA * (100 - unit.smoothAttack)) ~/ 100).clamp(-99, 99),
      'Shape' => unit.shapeValue,
      _ => (unit.amountA + unit.amountB).clamp(-99, 99),
    };
  }

  Color _typeColor() => switch (unit.mixerType) {
        'Gate Control' => const Color(0xFFFF5252),
        'Offset' => const Color(0xFFFFC107),
        'Quantize' => const Color(0xFF00E676),
        'Smoothing' => const Color(0xFF00E5FF),
        'Shape' => const Color(0xFFE040FB),
        _ => const Color(0xFF7C4DFF),
      };

  @override
  Widget build(BuildContext context) {
    final typeColor = _typeColor();
    final outVal = _previewOutput();

    Widget inputBox(String tag, String source, String detail, Color accent) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF0A0E16),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: accent.withValues(alpha: 0.55)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(tag, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: accent)),
                Flexible(child: Text(detail, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white70))),
              ],
            ),
            const SizedBox(height: 2),
            Text(source, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white)),
          ],
        ),
      );
    }

    final (topBox, botBox) = switch (unit.mixerType) {
      'Offset' => (
          inputBox('AMS A', unit.amsA, 'Amt ${_fmtAmt(unit.offsetAmount)}', const Color(0xFF00E5FF)),
          inputBox('OFFSET', 'Static Bias', _fmtAmt(unit.offsetValue), const Color(0xFFFFC107)),
        ),
      'Smoothing' => (
          inputBox('AMS A', unit.amsA, 'Atk ${unit.smoothAttack}', const Color(0xFF00E5FF)),
          inputBox('DECAY', 'Release Rate', 'Dcy ${unit.smoothDecay}', const Color(0xFFFFC107)),
        ),
      'Shape' => (
          inputBox('AMS A', unit.amsA, 'Shape ${_fmtAmt(unit.shapeValue)}', const Color(0xFF00E5FF)),
          inputBox('MODE', unit.shapeMode, 'Curve', const Color(0xFFE040FB)),
        ),
      'Quantize' => (
          inputBox('AMS A', unit.amsA, 'Steps ${unit.quantizeSteps}', const Color(0xFF00E5FF)),
          inputBox('QUANTIZE', 'Step Grid', '${unit.quantizeSteps} steps', const Color(0xFF00E676)),
        ),
      'Gate Control' => (
          inputBox('BELOW', unit.gateBelowAms, 'Fix ${_fmtAmt(unit.gateBelowFixed)}', const Color(0xFF00E5FF)),
          inputBox('AT&ABV', unit.gateAtAbvAms, 'Fix ${_fmtAmt(unit.gateAtAbvFixed)} · Thr ${_fmtAmt(unit.gateThreshold)}', const Color(0xFFFFC107)),
        ),
      _ => (
          inputBox('AMS A', unit.amsA, 'Amt ${_fmtAmt(unit.amountA)}', const Color(0xFF00E5FF)),
          inputBox('AMS B', unit.amsB, 'Amt ${_fmtAmt(unit.amountB)}', const Color(0xFFFFC107)),
        ),
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF0D1320),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF232F46)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 4,
            child: Column(
              children: [
                topBox,
                const SizedBox(height: 6),
                botBox,
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Icon(Icons.arrow_forward, size: 16, color: typeColor),
          ),
          Expanded(
            flex: 3,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                color: typeColor.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: typeColor, width: 1.2),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('MIXER TYPE', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: Colors.white60)),
                  const SizedBox(height: 2),
                  Text(unit.mixerType, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: typeColor)),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Icon(Icons.arrow_forward, size: 16, color: typeColor),
          ),
          Expanded(
            flex: 3,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              decoration: BoxDecoration(
                color: const Color(0xFF0A0E16),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.65)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(outputLabel, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF00E676))),
                  const SizedBox(height: 3),
                  Text('Out: ${_fmtAmt(outVal)}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// PAGE H: STEP SEQ (Basic, Mod, Edit Grid, Inst, Bus)
// =============================================================================

class StepSeqPage extends StatelessWidget {
  final bool isCombi;

  const StepSeqPage({super.key, this.isCombi = false});

  @override
  Widget build(BuildContext context) {
    return StepSequencerPage(isCombi: isCombi);
  }
}

// PAGE I (IfxPage) & PAGE J (MfxPage) di-export dari `fx_pages.dart`.


class _HeaderMiniStrip extends StatelessWidget {
  final String panelId;
  final String title;
  final List<String> chips;

  const _HeaderMiniStrip({
    required this.panelId,
    required this.title,
    required this.chips,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: CollapsiblePanel(
        panelId: panelId,
        title: title,
        contentPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: Wrap(
          spacing: 6,
          runSpacing: 4,
          children: chips
              .map(
                (text) => Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0A0E16),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF25324B)),
                  ),
                  child: Text(
                    text,
                    style: const TextStyle(fontSize: 10.5, color: Colors.white70, fontWeight: FontWeight.w700),
                  ),
                ),
              )
              .toList(),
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

  const _SimpleDropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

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
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$label: ',
            style: const TextStyle(fontSize: 11, color: Colors.white60, fontWeight: FontWeight.bold),
          ),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: safeVal,
              isDense: true,
              dropdownColor: const Color(0xFF151D2C),
              items: items
                  .map((e) => DropdownMenuItem(value: e, child: Text(e, style: const TextStyle(fontSize: 11.5))))
                  .toList(),
              onChanged: (v) {
                if (v != null) onChanged(v);
              },
            ),
          ),
        ],
      ),
    );
  }
}

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/kross2/kross2_effects_catalog.dart';
import '../../core/kross2/kross2_menu_mapper.dart';
import '../../core/kross2/kross2_protocol.dart';
import '../../core/kross2/kross2_sysex_parser.dart';
import '../../services/custom_mapping_service.dart';
import '../../state/kross2_editor_state.dart';
import '../widgets/collapsible_panel.dart';
import '../widgets/double_tap_reset_wrapper.dart';
import '../widgets/knobs_and_graphs.dart';
import '../widgets/wide_grid_picker_dialog.dart';
import 'combi_timbre_parameter_tab.dart';

// =============================================================================
// PAGE I: PROG -> TAB IFX (16: P-FX ROUTING & 17: P-IFX)
// =============================================================================

class IfxPage extends StatelessWidget {
  final bool isCombi;
  final bool hideInlineSubTabBar;

  const IfxPage({
    super.key,
    this.isCombi = false,
    this.hideInlineSubTabBar = false,
  });

  static const List<String> combiSubTabLabels = [
    'F1. IFX Setup',
    'F2. IFX1',
    'F3. IFX2',
    'F4. IFX3',
    'F5. IFX4',
    'F6. IFX5',
  ];

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final subIndex = editor.subTabIndexFor(EditorPageId.ifx);

    return Column(
      children: [
        if (!hideInlineSubTabBar && editor.mode != 'PROG')
          _InlineSubTabBar(
            tabs: isCombi ? combiSubTabLabels : EditorPageId.ifx.subTabs,
            selectedIndex: subIndex,
            accent: const Color(0xFF00E5FF),
            onSelected: (i) => editor.setActiveSubTab(i, page: EditorPageId.ifx),
          ),
        _FxAssignToolbar(isCombi: isCombi, isMfx: false),
        Expanded(
          child: IndexedStack(
            index: subIndex,
            children: [
              // I1 / F1. IFX Setup
              SingleChildScrollView(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isCombi) _CombiTimbreIfxRoutingMatrixPanel(editor: editor),
                    LayoutBuilder(
                      builder: (_, constraints) {
                        if (isCombi) {
                          final routingPanel = _IfxRoutingPanel(editor: editor, isCombi: true);
                          final mixerPanel = _IfxSetupGridPanel(editor: editor, isCombi: true);
                          if (constraints.maxWidth >= 960) {
                            return Row(
                              key: const ValueKey('combi_ifx_merged_row'),
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(flex: 5, child: routingPanel),
                                const SizedBox(width: 8),
                                Expanded(flex: 6, child: mixerPanel),
                              ],
                            );
                          }
                          return Column(
                            key: const ValueKey('combi_ifx_stacked_col'),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              routingPanel,
                              mixerPanel,
                            ],
                          );
                        }

                        final leftColumn = Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _IfxRoutingPanel(editor: editor, isCombi: false),
                            _IfxSetupGridPanel(editor: editor, isCombi: false),
                          ],
                        );
                        final rightColumn = _BusSendPanel(editor: editor);

                        if (constraints.maxWidth >= 900) {
                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 7, child: leftColumn),
                              const SizedBox(width: 8),
                              Expanded(flex: 4, child: rightColumn),
                            ],
                          );
                        }
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            leftColumn,
                            rightColumn,
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
              // I2..I6 / F2..F6: Sub-Tab IFX1..IFX5 (17-1 s/d 17-5)
              ...List.generate(
                5,
                (i) => DynamicEffectEditorTab(
                  editor: editor,
                  slot: editor.ifxSlots[i],
                  isMfx: false,
                  isCombi: isCombi,
                  slotIndex: i,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Grid Tabel Sticky `Timbre Channel 1–16` untuk Menu Combi -> `F. IFX` (`F1. IFX Setup`):
/// - Baris atas: Timbre Channel `1–16`
/// - Kolom kiri: `Timbre` (`Bus Select`, `Ctrl Bus`, `Send 1`, `Send 2`) & `DKit IFX Patch` (`IFX1`–`IFX5`).
class _CombiTimbreIfxRoutingMatrixPanel extends StatelessWidget {
  final Kross2EditorState editor;

  const _CombiTimbreIfxRoutingMatrixPanel({required this.editor});

  @override
  Widget build(BuildContext context) {
    final rows = <TimbreMatrixRowSpec>[
      TimbreMatrixRowSpec(
        label: 'Bus Select',
        groupTag: 'TIMBRE',
        accent: const Color(0xFF00E5FF),
        cellBuilder: (_, i, t) => TimbreMatrixSelectCell<String>(
          key: ValueKey('combi_ifx_t_bus_${t.timbreNumber}'),
          value: CombiTimbreConfig.ifxBusSelectOptions.contains(t.ifxBusSelect)
              ? t.ifxBusSelect
              : 'L/R',
          items: CombiTimbreConfig.ifxBusSelectOptions,
          itemLabel: (v) => v,
          accent: const Color(0xFF00E5FF),
          onSelected: (v) => editor.updateCombiTimbre(i, ifxBusSelect: v),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Ctrl Bus',
        groupTag: 'TIMBRE',
        accent: const Color(0xFF7C4DFF),
        cellBuilder: (_, i, t) => TimbreMatrixSelectCell<String>(
          key: ValueKey('combi_ifx_t_ctrl_${t.timbreNumber}'),
          value: CombiTimbreConfig.ifxCtrlBusOptions.contains(t.ifxCtrlBus)
              ? t.ifxCtrlBus
              : 'Off',
          items: CombiTimbreConfig.ifxCtrlBusOptions,
          itemLabel: (v) => v,
          accent: const Color(0xFF7C4DFF),
          onSelected: (v) => editor.updateCombiTimbre(i, ifxCtrlBus: v),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Send 1',
        groupTag: 'TIMBRE',
        accent: const Color(0xFF00E676),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          key: ValueKey('combi_ifx_t_send1_${t.timbreNumber}'),
          value: t.ifxSend1,
          min: 0,
          max: 127,
          valueText: t.ifxSend1.toString().padLeft(3, '0'),
          normalized: t.ifxSend1 / 127.0,
          accent: const Color(0xFF00E676),
          onDragChanged: (v) => editor.updateCombiTimbre(i, ifxSend1: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · Send 1 (000–127)',
            min: 0,
            max: 127,
            initial: t.ifxSend1,
            defaultValue: 0,
            formatter: (v) => v.toString().padLeft(3, '0'),
            onChanged: (v) => editor.updateCombiTimbre(i, ifxSend1: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Send 2',
        groupTag: 'TIMBRE',
        accent: const Color(0xFFFFC107),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          key: ValueKey('combi_ifx_t_send2_${t.timbreNumber}'),
          value: t.ifxSend2,
          min: 0,
          max: 127,
          valueText: t.ifxSend2.toString().padLeft(3, '0'),
          normalized: t.ifxSend2 / 127.0,
          accent: const Color(0xFFFFC107),
          onDragChanged: (v) => editor.updateCombiTimbre(i, ifxSend2: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · Send 2 (000–127)',
            min: 0,
            max: 127,
            initial: t.ifxSend2,
            defaultValue: 0,
            formatter: (v) => v.toString().padLeft(3, '0'),
            onChanged: (v) => editor.updateCombiTimbre(i, ifxSend2: v),
          ),
        ),
      ),
      for (int slotIdx = 0; slotIdx < 5; slotIdx++)
        TimbreMatrixRowSpec(
          label: 'IFX${slotIdx + 1}',
          groupTag: 'DKIT IFX PATCH',
          accent: const Color(0xFFE040FB),
          cellBuilder: (_, i, t) {
            final dkitEnabled = t.ifxBusSelect == 'DKit';
            return TimbreMatrixSelectCell<String>(
              key: ValueKey('combi_ifx_t_dkit_${slotIdx + 1}_${t.timbreNumber}'),
              value: CombiTimbreConfig.dkitIfxPatchOptions.contains(t.dkitIfxPatch[slotIdx])
                  ? t.dkitIfxPatch[slotIdx]
                  : 'IFX${slotIdx + 1}',
              items: CombiTimbreConfig.dkitIfxPatchOptions,
              itemLabel: (v) => v,
              accent: const Color(0xFFE040FB),
              enabled: dkitEnabled,
              disabledTooltip: 'Set Bus Select ke DKit untuk mengaktifkan DKit IFX Patch',
              onSelected: (v) => editor.updateCombiTimbre(
                i,
                dkitIfxPatchSlotIndex: slotIdx,
                dkitIfxPatchTarget: v,
              ),
            );
          },
        ),
    ];

    final dkitActiveTimbres = [
      for (final t in editor.combiTimbres)
        if (t.ifxBusSelect == 'DKit') 'T${t.timbreNumber}',
    ];

    return CollapsiblePanel(
      key: const ValueKey('combi_ifx_timbre_matrix_panel'),
      panelId: 'combi_ifx_timbre_routing_matrix',
      title: 'TIMBRE ROUTING & DKIT IFX PATCH (Ch 1–16)',
      icon: Icons.table_chart,
      accentColor: const Color(0xFF00E5FF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            key: const ValueKey('combi_dkit_patch_status_banner'),
            margin: const EdgeInsets.only(bottom: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: dkitActiveTimbres.isNotEmpty
                  ? const Color(0xFFE040FB).withValues(alpha: 0.14)
                  : const Color(0xFF121826),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: dkitActiveTimbres.isNotEmpty
                    ? const Color(0xFFE040FB).withValues(alpha: 0.65)
                    : const Color(0xFF28354E),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  dkitActiveTimbres.isNotEmpty ? Icons.check_circle : Icons.info_outline,
                  size: 14,
                  color: dkitActiveTimbres.isNotEmpty ? const Color(0xFFE040FB) : Colors.white54,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    dkitActiveTimbres.isNotEmpty
                        ? 'DKit IFX Patch aktif (${dkitActiveTimbres.join(', ')}) · Tujuan: L/R, IFX1–IFX5, Off'
                        : 'Set Bus Select ke DKit untuk mengaktifkan DKit IFX Patch',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: dkitActiveTimbres.isNotEmpty ? const Color(0xFFF3B3FF) : Colors.white60,
                    ),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 416,
            child: TimbreMatrixTable(
              key: const ValueKey('combi_matrix_ifx_timbre'),
              keyPrefix: 'combi_ifx_timbre',
              editor: editor,
              cornerTitle: 'Timbre / DKit',
              rows: rows,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// PAGE J: PROG -> TAB MFX (18: P-MFX -> 18-1 SETUP, 18-2 MFX1, 18-3 MFX2)
// =============================================================================

class MfxPage extends StatelessWidget {
  final bool isCombi;
  const MfxPage({super.key, this.isCombi = false});

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final subIndex = editor.subTabIndexFor(EditorPageId.mfx);

    return Column(
      children: [
        if (editor.mode != 'PROG')
          _InlineSubTabBar(
            tabs: EditorPageId.mfx.subTabs,
            selectedIndex: subIndex,
            accent: const Color(0xFFFFC107),
            onSelected: (i) => editor.setActiveSubTab(i, page: EditorPageId.mfx),
          ),
        _FxAssignToolbar(isCombi: isCombi, isMfx: true),
        Expanded(
          child: IndexedStack(
            index: subIndex,
            children: [
              // J1. MFX Setup (18-1: SETUP)
              ListView(
                padding: const EdgeInsets.all(8),
                children: [
                  _MfxSetupPanel(editor: editor, isCombi: isCombi),
                ],
              ),
              // J2. MFX1 (18-2)
              DynamicEffectEditorTab(
                editor: editor,
                slot: editor.mfxSlots[0],
                isMfx: true,
                isCombi: isCombi,
                slotIndex: 0,
              ),
              // J3. MFX2 (18-3)
              DynamicEffectEditorTab(
                editor: editor,
                slot: editor.mfxSlots[1],
                isMfx: true,
                isCombi: isCombi,
                slotIndex: 1,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// 1. PANEL IFX ROUTING (Toggle On/Off, Category & Effect, Double Size, Visual Signal Flow)
// =============================================================================

class _IfxRoutingPanel extends StatelessWidget {
  final Kross2EditorState editor;
  final bool isCombi;
  const _IfxRoutingPanel({required this.editor, this.isCombi = false});

  @override
  Widget build(BuildContext context) {
    return CollapsiblePanel(
      panelId: 'i_panel_ifx_routing',
      title: '1. IFX ROUTING & VISUAL SIGNAL (16: P-FX ROUTING)',
      icon: Icons.account_tree,
      accentColor: const Color(0xFF00E5FF),
      headerTrailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            editor.ifxAllOn ? 'IFX ALL ON' : 'IFX BYPASS',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: editor.ifxAllOn ? const Color(0xFF00E5FF) : Colors.white38,
            ),
          ),
          const SizedBox(width: 4),
          Switch(
            value: editor.ifxAllOn,
            activeThumbColor: const Color(0xFF00E5FF),
            onChanged: editor.toggleIfxAll,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _ProgSignalFlowDiagram(editor: editor),
          const SizedBox(height: 10),
          for (var i = 0; i < 5; i++) ...[
            _IfxRoutingSlotRow(editor: editor, index: i, isCombi: isCombi),
            if (i < 4) const SizedBox(height: 6),
          ],
        ],
      ),
    );
  }
}

class _ProgSignalFlowDiagram extends StatelessWidget {
  final Kross2EditorState editor;
  const _ProgSignalFlowDiagram({required this.editor});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF090D16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF23304A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.waves, size: 13, color: Color(0xFF00E5FF)),
              SizedBox(width: 5),
              Flexible(
                child: Text(
                  'VISUAL SIGNAL FLOW (REAL-TIME)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.7,
                    color: Color(0xFF00E5FF),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Sources Column: OSC1 & 2, DrumTrack, StepSeq
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _flowSourceChip('OSC1 & 2', editor.progBusSelect, const Color(0xFF00E5FF)),
                    const SizedBox(height: 4),
                    _flowSourceChip('DrumTrack', editor.drumBusSelect, const Color(0xFFFFC107)),
                    const SizedBox(height: 4),
                    _flowSourceChip('StepSeq', editor.stepSeqBus, const Color(0xFF7C4DFF)),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(Icons.double_arrow, size: 18, color: Color(0xFF00E5FF)),
                ),
                // IFX1..IFX5 Chain Row
                for (var i = 0; i < 5; i++) ...[
                  _buildIfxFlowNode(context, i),
                  if (i < 4) _buildChainConnector(i),
                ],
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Icon(Icons.double_arrow, size: 18, color: Color(0xFFFFC107)),
                ),
                // Destination Column: Bus (L/R | Off) & Send (MFX1/2)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF101B29),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.7)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'BUS OUT',
                            style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Color(0xFF00E676)),
                          ),
                          Text(
                            'L/R | Off · FC:${editor.progFxCtrlBus}',
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A1610),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFFC107).withValues(alpha: 0.7)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'SEND → MFX1/2',
                            style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Color(0xFFFFC107)),
                          ),
                          Text(
                            'M1:${editor.mfxSlots[0].enabled ? "ON" : "OFF"}  M2:${(!editor.isMfx2DisabledByDoubleSize && editor.mfxSlots[1].enabled) ? "ON" : "OFF"}',
                            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _flowSourceChip(String title, String bus, Color color) {
    return Container(
      width: 142,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF121826),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: color),
            ),
          ),
          const SizedBox(width: 6),
          Text(bus, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white70)),
        ],
      ),
    );
  }

  Widget _buildIfxFlowNode(BuildContext context, int i) {
    final fx = editor.ifxSlots[i];
    final disabledByDouble = editor.isIfxSlotDisabledByDoubleSize(i);
    final entry = Kross2Catalog.effectById(fx.effectTypeId);
    final isDouble = entry.isDoubleSize;
    final active = !disabledByDouble && fx.enabled && editor.ifxAllOn;
    final targetSlot = editor.effectiveIfxChainTo(i);

    final borderColor = disabledByDouble
        ? const Color(0xFF4A2525)
        : isDouble
            ? const Color(0xFFE040FB)
            : active
                ? const Color(0xFF00E5FF)
                : const Color(0xFF2B374F);

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => editor.setActiveSubTab(i + 1, page: EditorPageId.ifx),
      child: Container(
        width: 106,
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
        decoration: BoxDecoration(
          color: disabledByDouble
              ? const Color(0xFF170F12)
              : active
                  ? const Color(0xFF0F1B2B)
                  : const Color(0xFF0D111B),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: borderColor, width: active || isDouble ? 1.4 : 0.9),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  fx.slot,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: disabledByDouble
                        ? Colors.redAccent.shade100
                        : active
                            ? const Color(0xFF00E5FF)
                            : Colors.white54,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                  decoration: BoxDecoration(
                    color: disabledByDouble
                        ? Colors.red.withValues(alpha: 0.2)
                        : isDouble
                            ? const Color(0xFFE040FB).withValues(alpha: 0.25)
                            : active
                                ? const Color(0xFF00E676).withValues(alpha: 0.2)
                                : Colors.white10,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    disabledByDouble
                        ? 'LOCK'
                        : isDouble
                            ? '2X'
                            : (fx.enabled ? 'ON' : 'OFF'),
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w900,
                      color: disabledByDouble
                          ? Colors.redAccent
                          : isDouble
                              ? const Color(0xFFE040FB)
                              : active
                                  ? const Color(0xFF00E676)
                                  : Colors.white38,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              disabledByDouble ? 'Used by IFX$i' : '${entry.code}: ${entry.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: disabledByDouble ? Colors.white38 : Colors.white,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              disabledByDouble
                  ? 'Double Size'
                  : fx.chainNext && targetSlot > 0
                      ? 'Chain → IFX$targetSlot'
                      : 'Bus:${fx.busSelect} S:${fx.send1}/${fx.send2}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.w700,
                color: fx.chainNext && !disabledByDouble ? const Color(0xFF00E5FF) : Colors.white54,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChainConnector(int i) {
    final fx = editor.ifxSlots[i];
    final disabled = editor.isIfxSlotDisabledByDoubleSize(i);
    final isChained = !disabled && fx.chainNext;
    final target = editor.effectiveIfxChainTo(i);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isChained ? Icons.link : Icons.arrow_right_alt,
            size: 16,
            color: isChained ? const Color(0xFF00E5FF) : Colors.white24,
          ),
          if (isChained && target > 0)
            Text(
              '→$target',
              style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF)),
            ),
        ],
      ),
    );
  }
}

class _IfxRoutingSlotRow extends StatelessWidget {
  final Kross2EditorState editor;
  final int index;
  final bool isCombi;
  const _IfxRoutingSlotRow({required this.editor, required this.index, this.isCombi = false});

  @override
  Widget build(BuildContext context) {
    final fx = editor.ifxSlots[index];
    final disabledByDouble = editor.isIfxSlotDisabledByDoubleSize(index);
    final allowDouble = ProgFxRoutingSchema.canIfxUseDoubleSize(index + 1);
    final categories = Kross2Catalog.categoriesForSlot(
      allowDoubleSize: allowDouble,
      slotName: fx.slot,
    );
    final selectedCat = categories.contains(editor.ifxCategoryFilter(index))
        ? editor.ifxCategoryFilter(index)
        : 'ALL';
    final currentEntry = Kross2Catalog.effectById(fx.effectTypeId);

    return Opacity(
      opacity: disabledByDouble ? 0.45 : 1.0,
      child: IgnorePointer(
        ignoring: disabledByDouble,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: disabledByDouble ? const Color(0xFF150E11) : const Color(0xFF0E1420),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: disabledByDouble
                  ? const Color(0xFF5A2A2A)
                  : currentEntry.isDoubleSize
                      ? const Color(0xFFE040FB).withValues(alpha: 0.7)
                      : fx.enabled
                          ? const Color(0xFF00E5FF).withValues(alpha: 0.45)
                          : const Color(0xFF232F46),
            ),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Slot Badge + Two-Way Synced On/Off Switch
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 112),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Transform.scale(
                      scale: 0.82,
                      child: Switch(
                        value: !disabledByDouble && fx.enabled,
                        activeThumbColor: const Color(0xFF00E5FF),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (v) => editor.updateIfx(index, fx.copyWith(enabled: v), isCombi: isCombi),
                      ),
                    ),
                    Text(
                      fx.slot,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: disabledByDouble ? Colors.redAccent : const Color(0xFF00E5FF),
                      ),
                    ),
                  ],
                ),
              ),
              if (disabledByDouble)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    'DINONAKTIFKAN OTOMATIS — IFX$index memakai efek Double Size',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.redAccent),
                  ),
                )
              else ...[
                // Category Wide Selector Button
                SizedBox(
                  width: 168,
                  child: _WidePickerTriggerButton(
                    label: 'Category',
                    valueText: selectedCat,
                    accent: selectedCat == 'Double Size' ? const Color(0xFFE040FB) : const Color(0xFF00E5FF),
                    onTap: () async {
                      final pickedCat = await showWideGridPickerDialog<String>(
                        context: context,
                        title: 'EFFECT CATEGORY · ${fx.slot}',
                        items: categories
                            .map((c) => WideGridPickerItem<String>(
                                  value: c,
                                  title: c,
                                  subtitle: c == 'Double Size' ? '2x Slot' : 'IFX Filter',
                                  accentColor: c == 'Double Size' ? const Color(0xFFE040FB) : const Color(0xFF00E5FF),
                                ))
                            .toList(),
                        selectedValue: selectedCat,
                        searchHint: 'Cari kategori efek...',
                        accentColor: const Color(0xFF00E5FF),
                        icon: Icons.category,
                      );
                      if (pickedCat != null) {
                        editor.setIfxCategoryFilter(index, pickedCat);
                        final list = Kross2Catalog.effectsForCategory(
                          pickedCat,
                          allowDoubleSize: allowDouble,
                          slotName: fx.slot,
                        );
                        if (pickedCat != 'ALL' && list.isNotEmpty && !list.any((e) => e.id == fx.effectTypeId)) {
                          editor.updateIfx(index, fx.copyWith(effectTypeId: list.first.id), isCombi: isCombi);
                        }
                      }
                    },
                  ),
                ),
                // Effect Wide Grid Selector Button (gaya Browse Prog, S64..S120 digelapkan/disable)
                SizedBox(
                  width: 240,
                  child: _WidePickerTriggerButton(
                    label: 'Effect Select',
                    valueText: currentEntry.displayLabel,
                    accent: currentEntry.isDoubleSize ? const Color(0xFFE040FB) : const Color(0xFF00E5FF),
                    onTap: () async {
                      final pickedId = await showWideEffectPickerDialog(
                        context: context,
                        slotLabel: fx.slot,
                        selectedEffectId: currentEntry.id,
                        isMfx: false,
                        allowDoubleSize: allowDouble,
                        initialCategory: selectedCat,
                        accentColor: const Color(0xFF00E5FF),
                      );
                      if (pickedId != null) {
                        editor.updateIfx(index, fx.copyWith(effectTypeId: pickedId), isCombi: isCombi);
                      }
                    },
                  ),
                ),
                if (currentEntry.isDoubleSize)
                  _SizeTag(label: 'DOUBLE SIZE (Locks IFX${index + 2})', color: const Color(0xFFE040FB)),
                if (!allowDouble)
                  const _SizeTag(label: 'SINGLE ONLY', color: Colors.white54),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: const Color(0xFF00E5FF),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  ),
                  icon: const Icon(Icons.tune, size: 14),
                  label: const Text('Edit Params', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  onPressed: () => editor.setActiveSubTab(index + 1, page: EditorPageId.ifx),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// 2. PANEL BUS SEND (16-1: BUS & 16-2: SEND)
// =============================================================================

class _BusSendPanel extends StatelessWidget {
  final Kross2EditorState editor;
  const _BusSendPanel({required this.editor});

  @override
  Widget build(BuildContext context) {
    final isDrumsMode = editor.isDrumsProgramActive;
    final isDkitBusActive = editor.progBusSelect == 'DKit';
    final directSendsEffective = editor.progBusSelect == 'L/R' || editor.progBusSelect == 'Off';

    return CollapsiblePanel(
      panelId: 'i_panel_bus_send',
      title: '2. BUS & SEND (16–1: BUS & 16–2: SEND)',
      icon: Icons.alt_route,
      accentColor: const Color(0xFF7C4DFF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 170,
                child: _CompactLabeledDropdown<String>(
                  key: const ValueKey('prog_bus_select_dropdown'),
                  label: 'Bus Select',
                  value: ProgFxRoutingSchema.progBusSelectWithDKitOptions.contains(editor.progBusSelect)
                      ? editor.progBusSelect
                      : 'IFX1',
                  items: ProgFxRoutingSchema.progBusSelectWithDKitOptions
                      .map((b) => DropdownMenuItem(value: b, child: Text(b, style: const TextStyle(fontSize: 12))))
                      .toList(),
                  onChanged: (v) => editor.updateProgFxBusSend(busSelect: v),
                ),
              ),
              SizedBox(
                width: 170,
                child: _CompactLabeledDropdown<String>(
                  label: 'FX Control Bus',
                  value: editor.progFxCtrlBus,
                  items: ProgFxRoutingSchema.fxCtrlBusOptions
                      .map((b) => DropdownMenuItem(value: b, child: Text(b, style: const TextStyle(fontSize: 12))))
                      .toList(),
                  onChanged: (v) => editor.updateProgFxBusSend(fxCtrlBus: v),
                ),
              ),
              Opacity(
                opacity: (isDrumsMode || isDkitBusActive) ? 1.0 : 0.45,
                child: FilterChip(
                  visualDensity: VisualDensity.compact,
                  selected: (isDrumsMode || isDkitBusActive) && editor.progUseDrumKitSetting,
                  selectedColor: const Color(0xFFFFC107).withValues(alpha: 0.28),
                  checkmarkColor: const Color(0xFFFFC107),
                  label: Text(
                    (isDrumsMode || isDkitBusActive)
                        ? 'Use Drum Kit Setting: ${editor.progUseDrumKitSetting ? "ON" : "OFF"}'
                        : 'Use Drum Kit Setting (Drums Mode Only)',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  onSelected: (isDrumsMode || isDkitBusActive)
                      ? (v) => editor.updateProgFxBusSend(useDrumKitSetting: v)
                      : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Panel DKit IFX Patch (IFX1–IFX5) — aktif otomatis ketika Bus Select == DKit
          Container(
            key: const ValueKey('prog_dkit_ifx_patch_panel'),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF0A0E17),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isDkitBusActive
                    ? const Color(0xFFE040FB).withValues(alpha: 0.65)
                    : const Color(0xFF232F46),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.grid_view_rounded,
                      size: 14,
                      color: isDkitBusActive ? const Color(0xFFE040FB) : Colors.white38,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'DKIT IFX PATCH (IFX1–IFX5)',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          color: isDkitBusActive ? const Color(0xFFE040FB) : Colors.white54,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isDkitBusActive
                            ? const Color(0xFF00E676).withValues(alpha: 0.2)
                            : const Color(0xFF182032),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        isDkitBusActive ? 'AKTIF (DKit)' : 'NONAKTIF',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          color: isDkitBusActive ? const Color(0xFF00E676) : Colors.white38,
                        ),
                      ),
                    ),
                  ],
                ),
                if (!isDkitBusActive) ...[
                  const SizedBox(height: 4),
                  const Text(
                    'Set Bus Select ke DKit untuk mengaktifkan DKit IFX Patch',
                    key: ValueKey('prog_dkit_patch_hint'),
                    style: TextStyle(fontSize: 10, color: Colors.white54, fontStyle: FontStyle.italic),
                  ),
                ],
                const SizedBox(height: 8),
                Opacity(
                  opacity: isDkitBusActive ? 1.0 : 0.45,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: List.generate(5, (slotIdx) {
                      final cur = ProgFxRoutingSchema.dkitIfxPatchOptions
                              .contains(editor.progDkitIfxPatch[slotIdx])
                          ? editor.progDkitIfxPatch[slotIdx]
                          : 'IFX${slotIdx + 1}';
                      return SizedBox(
                        width: 112,
                        child: _CompactLabeledDropdown<String>(
                          key: ValueKey('prog_dkit_ifx_patch_${slotIdx + 1}'),
                          label: 'IFX${slotIdx + 1} →',
                          value: cur,
                          items: ProgFxRoutingSchema.dkitIfxPatchOptions
                              .map((opt) => DropdownMenuItem(
                                    value: opt,
                                    child: Text(opt, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                                  ))
                              .toList(),
                          onChanged: isDkitBusActive
                              ? (v) {
                                  if (v != null) editor.updateProgDkitIfxPatch(slotIdx, v);
                                }
                              : null,
                        ),
                      );
                    }),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF0A0E17),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: directSendsEffective
                    ? const Color(0xFF7C4DFF).withValues(alpha: 0.55)
                    : const Color(0xFF232F46),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '16–2: SEND TO MASTER FX (CC#93 / CC#91)',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFFB388FF)),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      directSendsEffective
                          ? 'Aktif langsung (Bus = ${editor.progBusSelect})'
                          : 'Bus = ${editor.progBusSelect} (Post-IFX Send dipakai setelah IFX)',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10, color: Colors.white54),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (_, c) {
                    final osc1Box = _OscSendCard(
                      title: 'OSC 1',
                      accent: const Color(0xFF00E5FF),
                      send1: editor.osc1SendToMfx1,
                      send2: editor.osc1SendToMfx2,
                      onSend1Changed: (v) => editor.updateProgFxBusSend(osc1Send1: v),
                      onSend2Changed: (v) => editor.updateProgFxBusSend(osc1Send2: v),
                    );
                    final osc2Box = _OscSendCard(
                      title: 'OSC 2',
                      accent: const Color(0xFFFFC107),
                      send1: editor.osc2SendToMfx1,
                      send2: editor.osc2SendToMfx2,
                      onSend1Changed: (v) => editor.updateProgFxBusSend(osc2Send1: v),
                      onSend2Changed: (v) => editor.updateProgFxBusSend(osc2Send2: v),
                    );
                    if (c.maxWidth >= 560) {
                      return Row(
                        children: [
                          Expanded(child: osc1Box),
                          const SizedBox(width: 10),
                          Expanded(child: osc2Box),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        osc1Box,
                        const SizedBox(height: 8),
                        osc2Box,
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OscSendCard extends StatelessWidget {
  final String title;
  final Color accent;
  final int send1;
  final int send2;
  final ValueChanged<int> onSend1Changed;
  final ValueChanged<int> onSend2Changed;

  const _OscSendCard({
    required this.title,
    required this.accent,
    required this.send1,
    required this.send2,
    required this.onSend1Changed,
    required this.onSend2Changed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF101624),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: accent)),
          const SizedBox(height: 4),
          _CompactIntSlider(
            label: 'Send to MFX1 (CC#93)',
            value: send1,
            min: 0,
            max: 127,
            defaultValue: 40,
            accent: accent,
            onChanged: onSend1Changed,
          ),
          _CompactIntSlider(
            label: 'Send to MFX2 (CC#91)',
            value: send2,
            min: 0,
            max: 127,
            defaultValue: 64,
            accent: accent,
            onChanged: onSend2Changed,
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// 3. PANEL IFX SETUP, IFX1-5 (Gabungan 16-3 & 16-4 dalam satu grid/row per slot)
// =============================================================================

class _IfxSetupGridPanel extends StatelessWidget {
  final Kross2EditorState editor;
  final bool isCombi;
  const _IfxSetupGridPanel({required this.editor, this.isCombi = false});

  @override
  Widget build(BuildContext context) {
    return CollapsiblePanel(
      panelId: 'i_panel_ifx_setup_grid',
      title: 'IFX SETUP & POST-IFX MIXER (16–3 & 16–4 · IFX1–5)',
      icon: Icons.tune,
      accentColor: const Color(0xFF00E676),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: isCombi ? 1116 : 984,
          child: Column(
            children: [
              // Table Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF0A0E17),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFF232F46)),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 90, child: Text('SLOT', style: _gridHeaderStyle)),
                    const SizedBox(width: 78, child: Text('CHAIN', style: _gridHeaderStyle)),
                    const SizedBox(width: 114, child: Text('CHAIN TO', style: _gridHeaderStyle)),
                    const SizedBox(width: 112, child: Text('PAN (CC#8)', style: _gridHeaderStyle)),
                    const SizedBox(width: 94, child: Text('BUS', style: _gridHeaderStyle)),
                    const SizedBox(width: 98, child: Text('FX CTRL BUS', style: _gridHeaderStyle)),
                    if (isCombi)
                      const SizedBox(width: 132, child: Text('CONTROL CH', style: _gridHeaderStyle)),
                    const SizedBox(width: 184, child: Text('SEND 1 (MFX1)', style: _gridHeaderStyle)),
                    const SizedBox(width: 184, child: Text('SEND 2 (MFX2)', style: _gridHeaderStyle)),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              for (var i = 0; i < 5; i++) ...[
                _IfxSetupMixerRow(editor: editor, index: i, isCombi: isCombi),
                if (i < 4) const SizedBox(height: 6),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static const TextStyle _gridHeaderStyle = TextStyle(
    fontSize: 10,
    fontWeight: FontWeight.w900,
    color: Colors.white60,
    letterSpacing: 0.4,
  );
}

class _IfxSetupMixerRow extends StatelessWidget {
  final Kross2EditorState editor;
  final int index;
  final bool isCombi;
  const _IfxSetupMixerRow({required this.editor, required this.index, this.isCombi = false});

  @override
  Widget build(BuildContext context) {
    final fx = editor.ifxSlots[index];
    final disabledByDouble = editor.isIfxSlotDisabledByDoubleSize(index);
    final entry = Kross2Catalog.effectById(fx.effectTypeId);
    final chainTargets = ProgFxRoutingSchema.chainToTargetsFor(index + 1);
    final currentChainTo = editor.effectiveIfxChainTo(index);
    final sendsEnabled = !disabledByDouble && !fx.chainNext;

    Widget buildChainToCell() {
      if (index == 4) {
        return const Text('—', style: TextStyle(fontSize: 11, color: Colors.white30));
      }
      if (index == 3) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFF0A0E16),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: fx.chainNext ? const Color(0xFF00E5FF).withValues(alpha: 0.6) : const Color(0xFF232F46),
            ),
          ),
          child: Text(
            '→ IFX5',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: fx.chainNext ? const Color(0xFF00E5FF) : Colors.white54,
            ),
          ),
        );
      }
      return Opacity(
        opacity: fx.chainNext ? 1.0 : 0.55,
        child: Padding(
          padding: const EdgeInsets.only(right: 6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF0A0E16),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFF28354E)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: currentChainTo,
                isDense: true,
                isExpanded: true,
                dropdownColor: const Color(0xFF151D2C),
                items: chainTargets
                    .map((t) => DropdownMenuItem<int>(
                          value: t,
                          child: Text('→ IFX$t', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) editor.updateIfx(index, fx.copyWith(chainTo: v), isCombi: isCombi);
                },
              ),
            ),
          ),
        ),
      );
    }

    return Opacity(
      opacity: disabledByDouble ? 0.4 : 1.0,
      child: IgnorePointer(
        ignoring: disabledByDouble,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF0E1420),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: disabledByDouble
                  ? const Color(0xFF5A2A2A)
                  : fx.chainNext
                      ? const Color(0xFF00E5FF).withValues(alpha: 0.45)
                      : const Color(0xFF232F46),
            ),
          ),
          child: Row(
            children: [
              // Slot + Code
              SizedBox(
                width: 90,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fx.slot,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        color: disabledByDouble ? Colors.redAccent : const Color(0xFF00E5FF),
                      ),
                    ),
                    Text(
                      disabledByDouble ? 'LOCKED' : entry.code,
                      style: const TextStyle(fontSize: 10, color: Colors.white54, fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              // Chain On/Off (IFX1..4)
              SizedBox(
                width: 78,
                child: index < 4
                    ? FilterChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          fx.chainNext ? 'ON' : 'OFF',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: fx.chainNext ? Colors.black : Colors.white70,
                          ),
                        ),
                        selected: fx.chainNext,
                        selectedColor: const Color(0xFF00E5FF),
                        backgroundColor: const Color(0xFF151D2C),
                        onSelected: (v) => editor.updateIfx(index, fx.copyWith(chainNext: v), isCombi: isCombi),
                      )
                    : const Text('—', style: TextStyle(fontSize: 11, color: Colors.white30)),
              ),
              // Chain To
              SizedBox(width: 114, child: Align(alignment: Alignment.centerLeft, child: buildChainToCell())),
              // Pan (L000..C064..R127, 02 00 0A 00 / 00 00 19 00 [0A..0E]) — digelapkan/disable saat Chain == ON
              SizedBox(
                width: 112,
                child: _AssignableFxControl(
                  paramId: Kross2EditorState.fxSlotFieldParamId(
                    isCombi: isCombi,
                    isMfx: false,
                    slotIndex: index,
                    field: 'pan',
                  ),
                  label: '${fx.slot} Pan',
                  minValue: 0,
                  maxValue: 127,
                  child: Opacity(
                    opacity: sendsEnabled ? 1.0 : 0.35,
                    child: IgnorePointer(
                      ignoring: !sendsEnabled,
                      child: Row(
                        children: [
                          RotaryKnob(
                            key: ValueKey('ifx_pan_${fx.slot}'),
                            label: fx.chainNext ? 'Chain ON' : 'Pan',
                            value: fx.pan.toDouble(),
                            min: 0,
                            max: 127,
                            defaultValue: 64,
                            markerValue: 64,
                            size: 42,
                            accentColor: sendsEnabled ? const Color(0xFF00E676) : Colors.white38,
                            valueFormatter: (v) => Kross2EffectSchemas.formatPan(v.round()),
                            onChanged: (v) => editor.updateIfx(index, fx.copyWith(pan: v.round()), isCombi: isCombi),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // Post-IFX Bus (L/R, Off)
              SizedBox(
                width: 94,
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0E16),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF28354E)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: ProgFxRoutingSchema.postIfxBusOptions.contains(fx.busSelect) ? fx.busSelect : 'L/R',
                        isDense: true,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF151D2C),
                        items: ProgFxRoutingSchema.postIfxBusOptions
                            .map((b) => DropdownMenuItem(value: b, child: Text(b, style: const TextStyle(fontSize: 11.5))))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) editor.updateIfx(index, fx.copyWith(busSelect: v), isCombi: isCombi);
                        },
                      ),
                    ),
                  ),
                ),
              ),
              // FX Control Bus (Off, FC1, FC2)
              SizedBox(
                width: 98,
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0E16),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: const Color(0xFF28354E)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: ProgFxRoutingSchema.fxCtrlBusOptions.contains(fx.fxControlBus)
                            ? fx.fxControlBus
                            : 'Off',
                        isDense: true,
                        isExpanded: true,
                        dropdownColor: const Color(0xFF151D2C),
                        items: ProgFxRoutingSchema.fxCtrlBusOptions
                            .map((b) => DropdownMenuItem(value: b, child: Text(b, style: const TextStyle(fontSize: 11.5))))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) editor.updateIfx(index, fx.copyWith(fxControlBus: v), isCombi: isCombi);
                        },
                      ),
                    ),
                  ),
                ),
              ),
              // Combi Control Ch (1..16, Global Channel, All Routed)
              if (isCombi)
                SizedBox(
                  width: 132,
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0A0E16),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.45)),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          key: ValueKey('ifx_ctrl_ch_${fx.slot}'),
                          value: Kross2EffectSlot.combiControlChOptions.contains(fx.controlCh)
                              ? fx.controlCh
                              : 'Global Channel',
                          isDense: true,
                          isExpanded: true,
                          dropdownColor: const Color(0xFF151D2C),
                          items: Kross2EffectSlot.combiControlChOptions
                              .map((ch) => DropdownMenuItem(
                                    value: ch,
                                    child: Text(
                                      ch,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                                    ),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) editor.updateIfx(index, fx.copyWith(controlCh: v), isCombi: isCombi);
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              // Send 1 (aktif hanya jika Chain == Off, 02 00 0A 00 / 00 00 19 00 [14..18])
              SizedBox(
                width: 184,
                child: _AssignableFxControl(
                  paramId: Kross2EditorState.fxSlotFieldParamId(
                    isCombi: isCombi,
                    isMfx: false,
                    slotIndex: index,
                    field: 'send1',
                  ),
                  label: '${fx.slot} Send 1 (MFX1)',
                  minValue: 0,
                  maxValue: 127,
                  child: Opacity(
                    opacity: sendsEnabled ? 1.0 : 0.35,
                    child: IgnorePointer(
                      ignoring: !sendsEnabled,
                      child: _CompactIntSlider(
                        key: ValueKey('ifx_send1_${fx.slot}'),
                        label: fx.chainNext ? 'Chain ON' : 'S1',
                        value: fx.send1,
                        min: 0,
                        max: 127,
                        accent: const Color(0xFF00E5FF),
                        onChanged: (v) => editor.updateIfx(index, fx.copyWith(send1: v), isCombi: isCombi),
                      ),
                    ),
                  ),
                ),
              ),
              // Send 2 (aktif hanya jika Chain == Off, 02 00 0A 00 / 00 00 19 00 [19..1D])
              SizedBox(
                width: 184,
                child: _AssignableFxControl(
                  paramId: Kross2EditorState.fxSlotFieldParamId(
                    isCombi: isCombi,
                    isMfx: false,
                    slotIndex: index,
                    field: 'send2',
                  ),
                  label: '${fx.slot} Send 2 (MFX2)',
                  minValue: 0,
                  maxValue: 127,
                  child: Opacity(
                    opacity: sendsEnabled ? 1.0 : 0.35,
                    child: IgnorePointer(
                      ignoring: !sendsEnabled,
                      child: _CompactIntSlider(
                        key: ValueKey('ifx_send2_${fx.slot}'),
                        label: fx.chainNext ? 'Chain ON' : 'S2',
                        value: fx.send2,
                        min: 0,
                        max: 127,
                        accent: const Color(0xFFFFC107),
                        onChanged: (v) => editor.updateIfx(index, fx.copyWith(send2: v), isCombi: isCombi),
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
}

// =============================================================================
// PANEL MFX SETUP (18-1: SETUP)
// =============================================================================

class _MfxSetupPanel extends StatelessWidget {
  final Kross2EditorState editor;
  final bool isCombi;
  const _MfxSetupPanel({required this.editor, this.isCombi = false});

  @override
  Widget build(BuildContext context) {
    final mfx1 = editor.mfxSlots[0];
    final mfx2 = editor.mfxSlots[1];
    final mfx2Locked = editor.isMfx2DisabledByDoubleSize;

    return CollapsiblePanel(
      panelId: 'j_panel_mfx_setup',
      title: 'MFX SETUP & MASTER ROUTING (18–1: SETUP)',
      icon: Icons.auto_fix_high,
      accentColor: const Color(0xFFFFC107),
      headerTrailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            editor.mfxAllOn ? 'MFX ALL ON' : 'MFX BYPASS',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: editor.mfxAllOn ? const Color(0xFFFFC107) : Colors.white38,
            ),
          ),
          const SizedBox(width: 4),
          Switch(
            value: editor.mfxAllOn,
            activeThumbColor: const Color(0xFFFFC107),
            onChanged: editor.toggleMfxAll,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Visual Block Routing: L/R => Return 1, 2 => L/Mono, R
          _MfxBlockRoutingDiagram(editor: editor),
          const SizedBox(height: 10),
          // Baris Send 1 -> MFX1 => Return 1
          _MfxSetupSlotRow(
            editor: editor,
            index: 0,
            slot: mfx1,
            isCombi: isCombi,
            sendLabel: 'Send 1 → MFX1',
            returnLabel: 'Return 1',
            allowDoubleSize: ProgFxRoutingSchema.mfx1DoubleSizeAllowed,
            disabled: false,
            accent: const Color(0xFFFFC107),
          ),
          const SizedBox(height: 8),
          // Baris Send 2 -> MFX2 => Return 2
          _MfxSetupSlotRow(
            editor: editor,
            index: 1,
            slot: mfx2,
            isCombi: isCombi,
            sendLabel: 'Send 2 → MFX2',
            returnLabel: 'Return 2',
            allowDoubleSize: ProgFxRoutingSchema.mfx2DoubleSizeAllowed,
            disabled: mfx2Locked,
            disabledReason: 'DINONAKTIFKAN OTOMATIS — MFX1 memakai efek Double Size',
            accent: const Color(0xFF00E5FF),
          ),
          const SizedBox(height: 10),
          // Master FX Chain (MFX1 seri ke MFX2) + Chain Level
          Opacity(
            opacity: mfx2Locked ? 0.42 : 1.0,
            child: IgnorePointer(
              ignoring: mfx2Locked,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E1420),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: (!mfx2Locked && editor.mfxChainOn)
                        ? const Color(0xFFFFC107)
                        : const Color(0xFF232F46),
                  ),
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
                          value: !mfx2Locked && editor.mfxChainOn,
                          activeThumbColor: const Color(0xFFFFC107),
                          onChanged: (v) => editor.updateMfxChain(chainOn: v),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Master FX Chain (MFX1 → MFX2)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white),
                              ),
                              Text(
                                mfx2Locked
                                    ? 'Tidak tersedia saat MFX1 memakai Double Size'
                                    : 'Hubungkan output MFX1 secara seri ke input MFX2',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 10, color: Colors.white54),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    SizedBox(
                      width: 260,
                      child: Opacity(
                        opacity: (!mfx2Locked && editor.mfxChainOn) ? 1.0 : 0.45,
                        child: IgnorePointer(
                          ignoring: mfx2Locked || !editor.mfxChainOn,
                          child: _AssignableFxControl(
                            paramId: Kross2EditorState.fxSlotFieldParamId(
                              isCombi: isCombi,
                              isMfx: true,
                              slotIndex: 0,
                              field: 'chainLevel',
                            ),
                            label: 'MFX Chain Level',
                            minValue: 0,
                            maxValue: 127,
                            child: _CompactIntSlider(
                              label: 'Chain Level',
                              value: editor.mfxChainLevel,
                              min: 0,
                              max: 127,
                              defaultValue: 64,
                              accent: const Color(0xFFFFC107),
                              onChanged: (v) => editor.updateMfxChain(chainLevel: v, isCombi: isCombi),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MfxBlockRoutingDiagram extends StatelessWidget {
  final Kross2EditorState editor;
  const _MfxBlockRoutingDiagram({required this.editor});

  @override
  Widget build(BuildContext context) {
    final mfx1 = editor.mfxSlots[0];
    final mfx2 = editor.mfxSlots[1];
    final mfx1Entry = Kross2Catalog.effectById(mfx1.effectTypeId);
    final mfx2Entry = Kross2Catalog.effectById(mfx2.effectTypeId);
    final mfx2Locked = editor.isMfx2DisabledByDoubleSize;
    final chainActive = !mfx2Locked && editor.mfxChainOn;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF090D16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF2A3248)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.schema, size: 13, color: Color(0xFFFFC107)),
              SizedBox(width: 5),
              Expanded(
                child: Text(
                  'MASTER FX BLOCK ROUTING (L/R ⇒ RETURN 1, 2 ⇒ L/MONO, R)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.6, color: Color(0xFFFFC107)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // L/R Bus Dry + Send 1/2
                Column(
                  children: [
                    _mfxNode('L/R BUS', 'Direct Signal', const Color(0xFF00E676), true),
                    const SizedBox(height: 5),
                    _mfxNode('SEND 1 → MFX1', '${mfx1Entry.code}: ${mfx1Entry.name}',
                        mfx1Entry.isDoubleSize ? const Color(0xFFE040FB) : const Color(0xFFFFC107), mfx1.enabled),
                    const SizedBox(height: 5),
                    _mfxNode(
                      'SEND 2 → MFX2',
                      mfx2Locked ? 'LOCKED (MFX1 2X)' : '${mfx2Entry.code}: ${mfx2Entry.name}',
                      mfx2Locked ? Colors.redAccent : const Color(0xFF00E5FF),
                      !mfx2Locked && mfx2.enabled,
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.double_arrow, size: 18, color: Color(0xFF00E676)),
                      if (chainActive) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFC107).withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: const Color(0xFFFFC107)),
                          ),
                          child: Text(
                            'CHAIN M1→M2 (${editor.mfxChainLevel})',
                            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFFFFC107)),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                // Return 1, 2 Summing Block
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF141B2B),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFFC107), width: 1.3),
                  ),
                  child: Column(
                    children: [
                      const Text('RETURN 1, 2 MIX', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFFFFC107))),
                      const SizedBox(height: 4),
                      Text('Return 1: ${mfx1.returnLevel}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Colors.white)),
                      Text(
                        mfx2Locked ? 'Return 2: —' : 'Return 2: ${mfx2.returnLevel}',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: mfx2Locked ? Colors.white38 : Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.double_arrow, size: 18, color: Color(0xFFFFC107)),
                ),
                // Output L/Mono, R
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D1D1A),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF00E676), width: 1.4),
                  ),
                  child: const Column(
                    children: [
                      Icon(Icons.speaker, size: 16, color: Color(0xFF00E676)),
                      SizedBox(height: 3),
                      Text('OUTPUT', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Colors.white60)),
                      Text('L/Mono, R', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFF00E676))),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _mfxNode(String title, String subtitle, Color color, bool active) {
    return Container(
      width: 195,
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: active ? const Color(0xFF111927) : const Color(0xFF0D1018),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: active ? color : const Color(0xFF283248), width: active ? 1.2 : 0.8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: color)),
                Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: Colors.white)),
              ],
            ),
          ),
          Icon(active ? Icons.check_circle : Icons.pause_circle_outline, size: 14, color: active ? color : Colors.white24),
        ],
      ),
    );
  }
}

class _MfxSetupSlotRow extends StatelessWidget {
  final Kross2EditorState editor;
  final int index;
  final Kross2EffectSlot slot;
  final bool isCombi;
  final String sendLabel;
  final String returnLabel;
  final bool allowDoubleSize;
  final bool disabled;
  final String? disabledReason;
  final Color accent;

  const _MfxSetupSlotRow({
    required this.editor,
    required this.index,
    required this.slot,
    this.isCombi = false,
    required this.sendLabel,
    required this.returnLabel,
    required this.allowDoubleSize,
    required this.disabled,
    this.disabledReason,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final categories = Kross2Catalog.categoriesForSlot(
      allowDoubleSize: allowDoubleSize,
      slotName: slot.slot,
    );
    final selectedCat = categories.contains(editor.mfxCategoryFilter(index))
        ? editor.mfxCategoryFilter(index)
        : 'ALL';
    final currentEntry = Kross2Catalog.effectById(slot.effectTypeId);

    return Opacity(
      opacity: disabled ? 0.45 : 1.0,
      child: IgnorePointer(
        ignoring: disabled,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: disabled ? const Color(0xFF150E11) : const Color(0xFF0E1420),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: disabled
                  ? const Color(0xFF5A2A2A)
                  : currentEntry.isDoubleSize
                      ? const Color(0xFFE040FB)
                      : slot.enabled
                          ? accent.withValues(alpha: 0.55)
                          : const Color(0xFF232F46),
            ),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Switch(
                    value: !disabled && slot.enabled,
                    activeThumbColor: accent,
                    onChanged: (v) => editor.updateMfx(index, slot.copyWith(enabled: v)),
                  ),
                  Text(
                    sendLabel,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: disabled ? Colors.redAccent : accent),
                  ),
                ],
              ),
              if (disabled && disabledReason != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
                  ),
                  child: Text(
                    disabledReason!,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.redAccent),
                  ),
                )
              else ...[
                SizedBox(
                  width: 168,
                  child: _WidePickerTriggerButton(
                    label: 'Category',
                    valueText: selectedCat,
                    accent: selectedCat == 'Double Size' ? const Color(0xFFE040FB) : accent,
                    onTap: () async {
                      final pickedCat = await showWideGridPickerDialog<String>(
                        context: context,
                        title: 'MFX CATEGORY · ${slot.slot}',
                        items: categories
                            .map((c) => WideGridPickerItem<String>(
                                  value: c,
                                  title: c,
                                  subtitle: c == 'Double Size' ? '2x Slot' : 'MFX Filter',
                                  accentColor: c == 'Double Size' ? const Color(0xFFE040FB) : accent,
                                ))
                            .toList(),
                        selectedValue: selectedCat,
                        searchHint: 'Cari kategori efek...',
                        accentColor: accent,
                        icon: Icons.category,
                      );
                      if (pickedCat != null) {
                        editor.setMfxCategoryFilter(index, pickedCat);
                        final list = Kross2Catalog.effectsForCategory(
                          pickedCat,
                          allowDoubleSize: allowDoubleSize,
                          slotName: slot.slot,
                        );
                        if (pickedCat != 'ALL' && list.isNotEmpty && !list.any((e) => e.id == slot.effectTypeId)) {
                          editor.updateMfx(index, slot.copyWith(effectTypeId: list.first.id));
                        }
                      }
                    },
                  ),
                ),
                SizedBox(
                  width: 240,
                  child: _WidePickerTriggerButton(
                    label: 'Effect Select',
                    valueText: currentEntry.displayLabel,
                    accent: currentEntry.isDoubleSize ? const Color(0xFFE040FB) : accent,
                    onTap: () async {
                      final pickedId = await showWideEffectPickerDialog(
                        context: context,
                        slotLabel: slot.slot,
                        selectedEffectId: currentEntry.id,
                        isMfx: true,
                        allowDoubleSize: allowDoubleSize,
                        initialCategory: selectedCat,
                        accentColor: accent,
                      );
                      if (pickedId != null) {
                        editor.updateMfx(index, slot.copyWith(effectTypeId: pickedId));
                      }
                    },
                  ),
                ),
                if (currentEntry.isDoubleSize)
                  const _SizeTag(label: 'DOUBLE SIZE (Locks MFX2 & Chain)', color: Color(0xFFE040FB)),
                if (!allowDoubleSize)
                  const _SizeTag(label: 'SINGLE ONLY', color: Colors.white54),
                SizedBox(
                  width: 220,
                  child: _AssignableFxControl(
                    paramId: Kross2EditorState.fxSlotFieldParamId(
                      isCombi: isCombi,
                      isMfx: true,
                      slotIndex: index,
                      field: 'return',
                    ),
                    label: '${slot.slot} $returnLabel',
                    minValue: 0,
                    maxValue: 127,
                    child: _CompactIntSlider(
                      label: returnLabel,
                      value: slot.returnLevel,
                      min: 0,
                      max: 127,
                      defaultValue: index == 0 ? 100 : 96,
                      accent: accent,
                      onChanged: (v) => editor.updateMfx(index, slot.copyWith(returnLevel: v), isCombi: isCombi),
                    ),
                  ),
                ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: accent,
                  ),
                  icon: const Icon(Icons.tune, size: 14),
                  label: Text('Edit ${slot.slot}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  onPressed: () => editor.setActiveSubTab(index + 1, page: EditorPageId.mfx),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// REUSABLE SUB-TAB & DYNAMIC PARAMETER RENDERER (IFX1-5 [17-1..5] & MFX1-2 [18-2..3])
// =============================================================================

class DynamicEffectEditorTab extends StatelessWidget {
  final Kross2EditorState editor;
  final Kross2EffectSlot slot;
  final bool isMfx;
  final bool isCombi;
  final int slotIndex;

  const DynamicEffectEditorTab({
    super.key,
    required this.editor,
    required this.slot,
    required this.isMfx,
    this.isCombi = false,
    required this.slotIndex,
  });

  @override
  Widget build(BuildContext context) {
    final accent = isMfx ? const Color(0xFFFFC107) : const Color(0xFF00E5FF);
    final isLocked = isMfx
        ? (slotIndex == 1 && editor.isMfx2DisabledByDoubleSize)
        : editor.isIfxSlotDisabledByDoubleSize(slotIndex);
    final allowDouble = isMfx
        ? (slotIndex == 0 ? ProgFxRoutingSchema.mfx1DoubleSizeAllowed : ProgFxRoutingSchema.mfx2DoubleSizeAllowed)
        : ProgFxRoutingSchema.canIfxUseDoubleSize(slotIndex + 1);
    final entry = Kross2Catalog.effectById(slot.effectTypeId);

    void saveSlot(Kross2EffectSlot updated) {
      if (isMfx) {
        editor.updateMfx(slotIndex, updated, isCombi: isCombi);
      } else {
        editor.updateIfx(slotIndex, updated, isCombi: isCombi);
      }
    }

    final categories = Kross2Catalog.categoriesForSlot(
      allowDoubleSize: allowDouble,
      slotName: slot.slot,
    );
    final selectedCat = isMfx
        ? (categories.contains(editor.mfxCategoryFilter(slotIndex)) ? editor.mfxCategoryFilter(slotIndex) : 'ALL')
        : (categories.contains(editor.ifxCategoryFilter(slotIndex)) ? editor.ifxCategoryFilter(slotIndex) : 'ALL');

    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        // Header dengan Toggle On/Off tersinkronisasi dua arah dengan panel Routing/Setup
        CollapsiblePanel(
          panelId: 'fx_hdr_${slot.slot}',
          title: '${slot.slot} — ${entry.displayLabel}',
          icon: Icons.auto_fix_high,
          accentColor: isLocked ? Colors.redAccent : accent,
          headerTrailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isLocked)
                Text(
                  slot.enabled ? 'ON' : 'OFF',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: slot.enabled ? accent : Colors.white38,
                  ),
                ),
              const SizedBox(width: 4),
              Switch(
                value: !isLocked && slot.enabled,
                activeThumbColor: accent,
                onChanged: isLocked ? null : (v) => saveSlot(slot.copyWith(enabled: v)),
              ),
            ],
          ),
          child: isLocked
              ? Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.redAccent.withValues(alpha: 0.6)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.lock, color: Colors.redAccent),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          isMfx
                              ? 'MFX2 dinonaktifkan karena MFX1 sedang menggunakan efek Double Size (${Kross2Catalog.effectNameById(editor.mfxSlots[0].effectTypeId)}).'
                              : '${slot.slot} dinonaktifkan karena IFX$slotIndex sedang menggunakan efek Double Size (${Kross2Catalog.effectNameById(editor.ifxSlots[slotIndex - 1].effectTypeId)}).',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                )
              : Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 172,
                      child: _WidePickerTriggerButton(
                        label: 'Category',
                        valueText: selectedCat,
                        accent: selectedCat == 'Double Size' ? const Color(0xFFE040FB) : accent,
                        onTap: () async {
                          final pickedCat = await showWideGridPickerDialog<String>(
                            context: context,
                            title: 'EFFECT CATEGORY · ${slot.slot}',
                            items: categories
                                .map((c) => WideGridPickerItem<String>(
                                      value: c,
                                      title: c,
                                      subtitle: c == 'Double Size' ? '2x Slot' : (isMfx ? 'MFX Filter' : 'IFX Filter'),
                                      accentColor: c == 'Double Size' ? const Color(0xFFE040FB) : accent,
                                    ))
                                .toList(),
                            selectedValue: selectedCat,
                            searchHint: 'Cari kategori efek...',
                            accentColor: accent,
                            icon: Icons.category,
                          );
                          if (pickedCat != null) {
                            if (isMfx) {
                              editor.setMfxCategoryFilter(slotIndex, pickedCat);
                            } else {
                              editor.setIfxCategoryFilter(slotIndex, pickedCat);
                            }
                            final list = Kross2Catalog.effectsForCategory(
                              pickedCat,
                              allowDoubleSize: allowDouble,
                              slotName: slot.slot,
                            );
                            if (pickedCat != 'ALL' && list.isNotEmpty && !list.any((e) => e.id == slot.effectTypeId)) {
                              saveSlot(slot.copyWith(effectTypeId: list.first.id));
                            }
                          }
                        },
                      ),
                    ),
                    SizedBox(
                      width: 255,
                      child: _WidePickerTriggerButton(
                        label: 'Effect Type',
                        valueText: entry.displayLabel,
                        accent: entry.isDoubleSize ? const Color(0xFFE040FB) : accent,
                        onTap: () async {
                          final pickedId = await showWideEffectPickerDialog(
                            context: context,
                            slotLabel: slot.slot,
                            selectedEffectId: entry.id,
                            isMfx: isMfx,
                            allowDoubleSize: allowDouble,
                            initialCategory: selectedCat,
                            accentColor: accent,
                          );
                          if (pickedId != null) {
                            saveSlot(slot.copyWith(effectTypeId: pickedId));
                          }
                        },
                      ),
                    ),
                    _SizeTag(
                      label: entry.isDoubleSize ? 'DOUBLE SIZE' : 'SINGLE SIZE · ${entry.category}',
                      color: entry.isDoubleSize ? const Color(0xFFE040FB) : accent,
                    ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: Colors.white70,
                        side: const BorderSide(color: Color(0xFF2B374F)),
                      ),
                      icon: const Icon(Icons.refresh, size: 14),
                      label: const Text('Reset Default', style: TextStyle(fontSize: 11)),
                      onPressed: () => editor.resetFxParamsForSlot(slot.slot, entry.id),
                    ),
                  ],
                ),
        ),
        if (!isLocked)
          DynamicEffectParameterRenderer(
            key: ValueKey('${isMfx ? 'mfx' : 'ifx'}_${slot.slot}_${entry.id}'),
            editor: editor,
            slotName: slot.slot,
            isMfx: isMfx,
            isCombi: isCombi,
            slotIndex: slotIndex,
            effectTypeId: entry.id,
            slotEpoch: editor.fxSlotEpoch(slot.slot),
            useGenericFallback: editor.isFxSlotGenericFallback(slot.slot),
            enabled: slot.enabled,
            accent: accent,
          ),
      ],
    );
  }
}

/// *Dynamic Parameter Renderer* berbasis skema JSON/Map (`Kross2EffectSchemas.schemaForEffectId`).
/// Digunakan bersama oleh Sub-Tab `IFX1–5` (`17–1` s/d `17–5`) dan `MFX1–2` (`18–2` & `18–3`).
class DynamicEffectParameterRenderer extends StatelessWidget {
  final Kross2EditorState editor;
  final String slotName;
  final bool isMfx;
  final bool isCombi;
  final int slotIndex;
  final int effectTypeId;
  final int slotEpoch;
  final bool useGenericFallback;
  final bool enabled;
  final Color accent;

  const DynamicEffectParameterRenderer({
    super.key,
    required this.editor,
    required this.slotName,
    required this.isMfx,
    this.isCombi = false,
    required this.slotIndex,
    required this.effectTypeId,
    this.slotEpoch = 0,
    this.useGenericFallback = false,
    required this.enabled,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final entry = Kross2Catalog.effectById(effectTypeId);
    final isVerified = Kross2EffectSchemas.isParamSchemaVerified(effectTypeId);
    final hasRegisteredSchema = Kross2EffectSchemas.hasRegisteredSchema(effectTypeId);
    final effectiveFallback = effectTypeId != 0 && (useGenericFallback || !hasRegisteredSchema);
    final schema = Kross2EffectSchemas.schemaForEffectId(
      effectTypeId,
      forceGenericFallback: effectiveFallback,
    );

    if (schema.isEmpty) {
      return CollapsiblePanel(
        panelId: 'fx_empty_$slotName',
        title: '000: No Effect',
        icon: Icons.block,
        accentColor: Colors.white38,
        child: Text(
          isMfx
              ? 'Master Effect $slotName dalam kondisi No Effect (output muted). Pilih tipe efek di atas untuk mengedit parameter.'
              : 'Insert Effect $slotName dalam kondisi No Effect (bypass stereo dry). Pilih tipe efek (mis. S01: Stereo Compressor) untuk menampilkan parameter.',
          style: const TextStyle(fontSize: 12, color: Colors.white60),
        ),
      );
    }

    final values = editor.fxParamsForSlot(slotName, effectTypeId);
    // Kelompokkan parameter sesuai field `section` pada skema JSON/Map
    final sections = <String, List<Map<String, dynamic>>>{};
    for (final param in schema) {
      final sec = (param['section'] as String?) ?? 'Parameters';
      sections.putIfAbsent(sec, () => []).add(param);
    }

    return Opacity(
      opacity: enabled ? 1.0 : 0.62,
      child: Column(
        key: ValueKey('fx_body_${slotName}_${effectTypeId}_${slotEpoch}_$effectiveFallback'),
        children: [
          if (!isVerified && effectTypeId != 0)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF1F190C),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: effectiveFallback
                      ? const Color(0xFFFF9100).withValues(alpha: 0.75)
                      : const Color(0xFFFFC107).withValues(alpha: 0.55),
                ),
              ),
              child: Wrap(
                spacing: 10,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        effectiveFallback ? Icons.warning_amber_rounded : Icons.info_outline,
                        size: 16,
                        color: const Color(0xFFFFC107),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          effectiveFallback
                              ? 'Mode Fallback Generik (unmapped) · ${entry.code}: Param #0–#${schema.length - 1} (tidak meminjam skema efek lain)'
                              : '${entry.code}: ${entry.name} · Skema parameter belum terverifikasi hardware (verified: false)',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFFFE082),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (hasRegisteredSchema)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: const Color(0xFFFFC107),
                        side: BorderSide(color: const Color(0xFFFFC107).withValues(alpha: 0.6)),
                      ),
                      icon: Icon(
                        effectiveFallback ? Icons.tune : Icons.grid_view_rounded,
                        size: 13,
                      ),
                      label: Text(
                        effectiveFallback ? 'Skema ${entry.code} (Unverified)' : 'Fallback Generik',
                        style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800),
                      ),
                      onPressed: () => editor.setFxSlotGenericFallback(
                        slotName,
                        effectTypeId,
                        !effectiveFallback,
                      ),
                    ),
                ],
              ),
            ),
          ...sections.entries.map((secEntry) {
            final sectionTitle = secEntry.key;
            final params = secEntry.value;
            return CollapsiblePanel(
              panelId: 'fx_sec_${slotName}_${entry.code}_${effectiveFallback ? "fb" : "sch"}_$sectionTitle',
              title: effectiveFallback
                  ? '${entry.code}: ${entry.name} · Fallback Generik (unmapped)'
                  : '${entry.code}: ${entry.name} · $sectionTitle',
              icon: effectiveFallback ? Icons.developer_board : Icons.tune,
              accentColor: effectiveFallback ? const Color(0xFFFFC107) : accent,
              child: LayoutBuilder(
                builder: (_, constraints) {
                  const gap = 8.0;
                  final maxCols = Kross2EffectSchemas.maxColumnsForEffect(
                    effectTypeId,
                    isGenericFallback: effectiveFallback,
                  );
                  final responsiveCols = constraints.maxWidth >= 880
                      ? 4
                      : (constraints.maxWidth >= 640
                          ? 3
                          : (constraints.maxWidth >= 420 ? 2 : 1));
                  final columns = responsiveCols > maxCols ? maxCols : responsiveCols;
                  final itemWidth = (constraints.maxWidth - gap * (columns - 1)) / columns;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: params.map((param) {
                      return SizedBox(
                        width: itemWidth,
                        child: _buildParamWidget(context, param, values),
                      );
                    }).toList(),
                  );
                },
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildParamWidget(BuildContext context, Map<String, dynamic> param, Map<String, dynamic> values) {
    final key = param['key'] as String;
    final label = param['label'] as String;
    final type = param['type'] as String;
    final paramIndex = (param['paramIndex'] as int?) ?? 0;
    final unit = (param['unit'] as String?) ?? '';
    final isUnmapped = param['unmapped'] == true;
    final current = values[key] ?? param['default'];

    void emit(dynamic nextVal) {
      editor.updateFxParam(
        slotName: slotName,
        isMfx: isMfx,
        slotIndex: slotIndex,
        effectTypeId: effectTypeId,
        key: key,
        paramIndex: paramIndex,
        value: nextVal,
        expectedEpoch: slotEpoch,
        isCombi: isCombi,
      );
    }

    final customParamId = Kross2EditorState.fxDynamicParamId(
      isCombi: isCombi,
      isMfx: isMfx,
      slotIndex: slotIndex,
      paramIndex: paramIndex,
    );
    final rawMin = (param['min'] as num?)?.round() ?? 0;
    final rawMax = (param['max'] as num?)?.round() ?? 127;

    return _AssignableFxControl(
      key: ValueKey('assign_wrap_${slotName}_${effectTypeId}_$paramIndex'),
      paramId: customParamId,
      label: '$slotName · $label',
      minValue: rawMin,
      maxValue: rawMax,
      child: Container(
        key: ValueKey('${slotName}_${effectTypeId}_${slotEpoch}_$key'),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFF0B101A),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isUnmapped
                ? const Color(0xFFFFC107).withValues(alpha: 0.45)
                : const Color(0xFF232F46),
          ),
        ),
        child: switch (type) {
        'enum' => _buildEnumControl(
            context: context,
            label: label,
            options: List<String>.from(param['options'] as List),
            selectedIndex: (current is int ? current : 0),
            onChanged: emit,
          ),
        'dmod_source' => _buildDmodControl(
            context: context,
            label: label,
            selected: current is String ? current : 'Off',
            onChanged: emit,
          ),
        'wet_dry' => _buildFormattedIntSlider(
            label: label,
            value: (current is num ? current.toInt() : 100).clamp(0, 100),
            min: 0,
            max: 100,
            defaultValue: (param['default'] as num? ?? 100).toInt().clamp(0, 100),
            formatter: Kross2EffectSchemas.formatWetDry,
            onChanged: emit,
          ),
        'bipolar_wet_dry' => _buildFormattedIntSlider(
            label: label,
            value: (current is num ? current.toInt() : 50).clamp(-100, 100),
            min: -100,
            max: 100,
            defaultValue: (param['default'] as num? ?? 50).toInt().clamp(-100, 100),
            formatter: Kross2EffectSchemas.formatBipolarWetDry,
            onChanged: emit,
          ),
        'pan_lr' => _buildFormattedIntSlider(
            label: label,
            value: (current is num ? current.toInt() : 50).clamp(0, 100),
            min: 0,
            max: 100,
            defaultValue: (param['default'] as num? ?? 50).toInt().clamp(0, 100),
            formatter: Kross2EffectSchemas.formatPanLR,
            onChanged: emit,
          ),
        'note' => _buildFormattedIntSlider(
            label: label,
            value: (current is num ? current.toInt() : 60).clamp(12, 119),
            min: 12,
            max: 119,
            defaultValue: (param['default'] as num? ?? 60).toInt().clamp(12, 119),
            formatter: Kross2Protocol.noteNumberToName,
            onChanged: emit,
          ),
        'freq_index' => _buildFormattedIntSlider(
            label: label,
            value: (current is num ? current.toInt() : 0)
                .clamp((param['min'] as num? ?? 0).toInt(), (param['max'] as num? ?? 98).toInt()),
            min: (param['min'] as num? ?? 0).toInt(),
            max: (param['max'] as num? ?? 98).toInt(),
            defaultValue: (param['default'] as num? ?? 0)
                .toInt()
                .clamp((param['min'] as num? ?? 0).toInt(), (param['max'] as num? ?? 98).toInt()),
            formatter: (raw) => Kross2EffectSchemas.formatFreqIndex(
              raw,
              minRaw: (param['min'] as num? ?? 0).toInt(),
              maxRaw: (param['max'] as num? ?? 98).toInt(),
              minHz: (param['freqMin'] as num? ?? 20.0).toDouble(),
              maxHz: (param['freqMax'] as num? ?? 12000.0).toDouble(),
              stepHz: (param['freqStepHz'] as num?)?.toDouble(),
            ),
            onChanged: emit,
          ),
        'freq_hz' => _buildFormattedDoubleSlider(
            label: label,
            value: (current is num ? current.toDouble() : 500.0),
            min: (param['min'] as num).toDouble(),
            max: (param['max'] as num).toDouble(),
            defaultValue: (param['default'] as num? ?? (param['min'] as num)).toDouble(),
            divisions: 200,
            formatter: Kross2EffectSchemas.formatFreqHz,
            onChanged: emit,
          ),
        'bpm' => _buildFormattedDoubleSlider(
            label: label,
            value: (current is num ? current.toDouble() : 39.0),
            min: (param['min'] as num? ?? 39.0).toDouble(),
            max: (param['max'] as num? ?? 300.0).toDouble(),
            defaultValue: (param['default'] as num? ?? 39.0).toDouble(),
            divisions: 261,
            formatter: Kross2EffectSchemas.formatBpm,
            onChanged: (v) => emit(v.roundToDouble()),
          ),
        'ratio' => _buildFormattedIntSlider(
            label: label,
            value: (current is num ? current.toInt() : 30).clamp(0, 131),
            min: 0,
            max: 131,
            defaultValue: (param['default'] as num? ?? 30).toInt().clamp(0, 131),
            formatter: Kross2EffectSchemas.formatRatio,
            onChanged: emit,
          ),
        'double' => _buildDoubleSliderControl(
            label: label,
            value: (current is num ? current.toDouble() : 0.0),
            min: (param['min'] as num).toDouble(),
            max: (param['max'] as num).toDouble(),
            defaultValue: (param['default'] as num? ?? 0.0).toDouble(),
            step: ((param['step'] as num?) ?? 0.5).toDouble(),
            unit: unit,
            onChanged: emit,
          ),
        'bool' => Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white),
                ),
              ),
              const SizedBox(width: 6),
              Switch(
                value: current == true,
                activeThumbColor: accent,
                onChanged: emit,
              ),
            ],
          ),
        _ => ((param['rawValue'] as String?)?.startsWith('-Inf,') ?? false)
            ? _buildFormattedIntSlider(
                label: label,
                value: (current is num ? current.toInt() : 0)
                    .clamp((param['min'] as num? ?? -39).toInt(), (param['max'] as num? ?? 24).toInt()),
                min: (param['min'] as num? ?? -39).toInt(),
                max: (param['max'] as num? ?? 24).toInt(),
                defaultValue: (param['default'] as num? ?? 0)
                    .toInt()
                    .clamp((param['min'] as num? ?? -39).toInt(), (param['max'] as num? ?? 24).toInt()),
                formatter: (v) => Kross2EffectSchemas.formatSignedWithNegInf(
                  v,
                  (param['min'] as num? ?? -39).toInt(),
                  unit,
                ),
                onChanged: emit,
              )
            : _CompactIntSlider(
                label: label,
                value: (current is num ? current.toInt() : 0)
                    .clamp((param['min'] as num? ?? 0).toInt(), (param['max'] as num? ?? 100).toInt()),
                min: (param['min'] as num? ?? 0).toInt(),
                max: (param['max'] as num? ?? 100).toInt(),
                defaultValue: (param['default'] as num? ?? 0)
                    .toInt()
                    .clamp((param['min'] as num? ?? 0).toInt(), (param['max'] as num? ?? 100).toInt()),
                unit: unit,
                accent: accent,
                onChanged: emit,
              ),
        },
      ),
    );
  }

  Widget _buildEnumControl({
    required BuildContext context,
    required String label,
    required List<String> options,
    required int selectedIndex,
    required ValueChanged<int> onChanged,
  }) {
    final safeIdx = selectedIndex.clamp(0, options.length - 1);
    final useChips = options.length <= 3 && options.every((o) => o.length <= 16);
    if (useChips) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white70)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: options.asMap().entries.map((e) {
              final selected = e.key == safeIdx;
              return ChoiceChip(
                visualDensity: VisualDensity.compact,
                selected: selected,
                selectedColor: accent,
                backgroundColor: const Color(0xFF141C2B),
                label: Text(
                  e.value,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.black : Colors.white70,
                  ),
                ),
                onSelected: (_) => onChanged(e.key),
              );
            }).toList(),
          ),
        ],
      );
    }
    // Daftar panjang (> 6 opsi) menggunakan Wide Grid Picker seperti Browse Prog
    if (options.length > 6) {
      return _WidePickerTriggerButton(
        label: label,
        valueText: options[safeIdx],
        accent: accent,
        onTap: () async {
          final picked = await showWideGridPickerDialog<int>(
            context: context,
            title: '$slotName · $label',
            items: options
                .asMap()
                .entries
                .map((e) => WideGridPickerItem<int>(
                      value: e.key,
                      code: (e.key + 1).toString().padLeft(2, '0'),
                      title: e.value,
                      accentColor: accent,
                    ))
                .toList(),
            selectedValue: safeIdx,
            searchHint: 'Cari opsi $label...',
            accentColor: accent,
            icon: Icons.tune,
          );
          if (picked != null) onChanged(picked);
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white70),
        ),
        const SizedBox(height: 5),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFF141C2B),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFF28354E)),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<int>(
              value: safeIdx,
              isDense: true,
              isExpanded: true,
              dropdownColor: const Color(0xFF151D2C),
              items: options
                  .asMap()
                  .entries
                  .map((e) => DropdownMenuItem(
                        value: e.key,
                        child: Text(e.value, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                      ))
                  .toList(),
              onChanged: (v) {
                if (v != null) onChanged(v);
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDmodControl({
    required BuildContext context,
    required String label,
    required String selected,
    required ValueChanged<String> onChanged,
  }) {
    final safeVal = Kross2Catalog.dmodSources.contains(selected) ? selected : 'Off';
    return _WidePickerTriggerButton(
      label: label,
      valueText: safeVal,
      accent: safeVal != 'Off' ? accent : Colors.white54,
      onTap: () async {
        final picked = await showWideGridPickerDialog<String>(
          context: context,
          title: 'DMOD SOURCE · $label',
          items: Kross2Catalog.dmodSources
              .asMap()
              .entries
              .map((e) => WideGridPickerItem<String>(
                    value: e.value,
                    code: e.key.toString().padLeft(2, '0'),
                    title: e.value,
                    subtitle: e.value.contains('CC#') ? 'MIDI Controller' : (e.value == 'Off' ? 'Disabled' : 'Synth/Gate'),
                    accentColor: accent,
                  ))
              .toList(),
          selectedValue: safeVal,
          searchHint: 'Cari Dmod (CC#01, Knob, Gate, Foot, Tempo)...',
          accentColor: accent,
          icon: Icons.cable,
        );
        if (picked != null) onChanged(picked);
      },
    );
  }

  Widget _buildFormattedIntSlider({
    required String label,
    required int value,
    required int min,
    required int max,
    required int defaultValue,
    required String Function(int) formatter,
    required ValueChanged<int> onChanged,
  }) {
    final clamped = value.clamp(min, max);
    final defClamped = defaultValue.clamp(min, max);
    return DoubleTapResetWrapper(
      tooltip: 'Double-klik untuk reset ke default (${formatter(defClamped)})',
      magnifierLabel: label,
      magnifierValueText: formatter(clamped),
      magnifierColor: accent,
      onReset: () => onChanged(defClamped),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white70),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  formatter(clamped),
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: accent),
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              tickMarkShape: (max - min) > 128 ? SliderTickMarkShape.noTickMark : null,
              activeTrackColor: accent,
              inactiveTrackColor: const Color(0xFF263248),
              thumbColor: Colors.white,
            ),
            child: Slider(
              value: clamped.toDouble(),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: (max - min).clamp(1, 2000),
              onChanged: (v) => onChanged(v.round()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormattedDoubleSlider({
    required String label,
    required double value,
    required double min,
    required double max,
    required double defaultValue,
    required int divisions,
    required String Function(double) formatter,
    required ValueChanged<double> onChanged,
  }) {
    final clamped = value.clamp(min, max);
    final defClamped = defaultValue.clamp(min, max);
    return DoubleTapResetWrapper(
      tooltip: 'Double-klik untuk reset ke default (${formatter(defClamped)})',
      magnifierLabel: label,
      magnifierValueText: formatter(clamped),
      magnifierColor: accent,
      onReset: () => onChanged(defClamped),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white70),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  formatter(clamped),
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: accent),
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: accent,
              inactiveTrackColor: const Color(0xFF263248),
              thumbColor: Colors.white,
            ),
            child: Slider(
              value: clamped,
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDoubleSliderControl({
    required String label,
    required double value,
    required double min,
    required double max,
    required double defaultValue,
    required double step,
    required String unit,
    required ValueChanged<double> onChanged,
  }) {
    final clamped = value.clamp(min, max);
    final defClamped = defaultValue.clamp(min, max);
    final divisions = ((max - min) / step).round().clamp(1, 500);
    final sign = (min < 0 && clamped > 0) ? '+' : '';
    final formatted = '$sign${clamped.toStringAsFixed(step < 0.1 ? 2 : 1)}${unit.isEmpty ? "" : " $unit"}';

    return DoubleTapResetWrapper(
      tooltip: 'Double-klik untuk reset ke default',
      onReset: () => onChanged(defClamped),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white70),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                formatted,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: accent),
              ),
            ],
          ),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: accent,
              inactiveTrackColor: const Color(0xFF263248),
              thumbColor: Colors.white,
            ),
            child: Slider(
              value: clamped,
              min: min,
              max: max,
              divisions: divisions,
              onChanged: (v) {
                final snapped = ((v / step).round() * step).clamp(min, max);
                onChanged(double.parse(snapped.toStringAsFixed(2)));
              },
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// SHARED COMPACT UI HELPERS
// =============================================================================

class _InlineSubTabBar extends StatelessWidget {
  final List<String> tabs;
  final int selectedIndex;
  final Color accent;
  final ValueChanged<int> onSelected;

  const _InlineSubTabBar({
    required this.tabs,
    required this.selectedIndex,
    required this.accent,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: const BoxDecoration(
        color: Color(0xFF0B0F18),
        border: Border(bottom: BorderSide(color: Color(0xFF1E2638))),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: tabs.asMap().entries.map((e) {
            final selected = e.key == selectedIndex;
            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ChoiceChip(
                visualDensity: const VisualDensity(horizontal: -2, vertical: -3),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                selected: selected,
                selectedColor: accent,
                backgroundColor: const Color(0xFF141B29),
                label: Text(
                  e.value,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.black : Colors.white70,
                  ),
                ),
                onSelected: (_) => onSelected(e.key),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _CompactLabeledDropdown<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  const _CompactLabeledDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0E16),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: const Color(0xFF28354E)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white54)),
          DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              isDense: true,
              isExpanded: true,
              dropdownColor: const Color(0xFF151D2C),
              items: items,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}

class _WidePickerTriggerButton extends StatelessWidget {
  final String label;
  final String valueText;
  final Color accent;
  final VoidCallback onTap;

  const _WidePickerTriggerButton({
    required this.label,
    required this.valueText,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFF0A0E16),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: accent.withValues(alpha: 0.55)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white54),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: Text(
                    valueText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.grid_view_rounded, size: 14, color: accent),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactIntSlider extends StatelessWidget {
  final String label;
  final int value;
  final int min;
  final int max;
  final int? defaultValue;
  final String unit;
  final Color accent;
  final ValueChanged<int> onChanged;

  const _CompactIntSlider({
    super.key,
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    this.defaultValue,
    this.unit = '',
    required this.accent,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(min, max);
    final defVal = (defaultValue ?? (min <= 0 && max >= 0 ? 0 : min)).clamp(min, max);
    final sign = (min < 0 && clamped > 0) ? '+' : '';
    final valStr = '$sign$clamped${unit.isEmpty ? "" : " $unit"}';

    return DoubleTapResetWrapper(
      tooltip: 'Double-klik untuk reset ke default ($defVal)',
      magnifierLabel: label,
      magnifierValueText: valStr,
      magnifierColor: accent,
      onReset: () => onChanged(defVal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white70),
                ),
              ),
              Text(
                valStr,
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: accent),
              ),
            ],
          ),
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 3,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 11),
              activeTrackColor: accent,
              inactiveTrackColor: const Color(0xFF263248),
              thumbColor: Colors.white,
            ),
            child: Slider(
              value: clamped.toDouble(),
              min: min.toDouble(),
              max: max.toDouble(),
              divisions: (max - min).clamp(1, 256),
              onChanged: (v) => onChanged(v.round()),
            ),
          ),
        ],
      ),
    );
  }
}

class _SizeTag extends StatelessWidget {
  final String label;
  final Color color;
  const _SizeTag({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: color),
      ),
    );
  }
}

// =============================================================================
// MODE ASSIGN: CUSTOM MIDI & SYSEX LEARN PERSISTEN UNTUK F. IFX & G. MFX
// =============================================================================

class _FxAssignToolbar extends StatelessWidget {
  final bool isCombi;
  final bool isMfx;

  const _FxAssignToolbar({required this.isCombi, required this.isMfx});

  Future<void> _openExportDialog(BuildContext context, CustomMappingService svc) async {
    final jsonStr = svc.exportJson();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('fx_assign_export_dialog'),
        backgroundColor: const Color(0xFF101521),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFFFFB300)),
        ),
        title: const Text('Export Custom IFX/MFX Mappings (JSON)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Lokasi otomatis: ${svc.resolveStorageFile()?.path ?? CustomMappingService.defaultFileName}',
                  style: const TextStyle(fontSize: 10, color: Colors.white54),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF080B12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF28354E)),
                  ),
                  child: SelectableText(
                    jsonStr,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 10.5, color: Color(0xFF80D8FF)),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Tutup')),
          FilledButton.icon(
            icon: const Icon(Icons.copy, size: 14),
            label: const Text('Copy JSON'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: jsonStr));
              if (!ctx.mounted) return;
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('JSON Custom Mapping disalin ke clipboard')),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _openImportDialog(BuildContext context, CustomMappingService svc) async {
    final ctrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('fx_assign_import_dialog'),
        backgroundColor: const Color(0xFF101521),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFF00E5FF)),
        ),
        title: const Text('Import Custom IFX/MFX Mappings (JSON)', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
        content: SizedBox(
          width: 460,
          child: TextField(
            key: const ValueKey('fx_assign_import_field'),
            controller: ctrl,
            maxLines: 6,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 10.5),
            decoration: const InputDecoration(
              hintText: '{"version": 1, "mappings": [...]}',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.folder_open, size: 14),
            label: const Text('Browse .json...'),
            onPressed: () async {
              try {
                final files = await FilePicker.pickFiles(
                  type: FileType.custom,
                  allowedExtensions: const ['json'],
                );
                if (files.isEmpty || files.first.path == null) return;
                final raw = await File(files.first.path!).readAsString();
                await svc.importJson(raw);
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
              } catch (e) {
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('Gagal impor JSON: $e')));
              }
            },
          ),
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Batal')),
          FilledButton(
            key: const ValueKey('fx_assign_import_confirm_btn'),
            onPressed: () async {
              try {
                await svc.importJson(ctrl.text);
                if (!ctx.mounted) return;
                Navigator.of(ctx).pop();
              } catch (e) {
                if (!ctx.mounted) return;
                ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('Format JSON tidak valid: $e')));
              }
            },
            child: const Text('Import'),
          ),
        ],
      ),
    );
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final svc = CustomMappingService.instance;
    final scopeTag = '${isCombi ? "COMBI" : "PROG"} · ${isMfx ? "G. MFX" : "F. IFX"}';

    return ListenableBuilder(
      listenable: svc,
      builder: (_, __) {
        final assignOn = svc.assignMode;
        final isLearning = svc.isLearning;
        final confirmMsg = svc.lastConfirmationMessage;

        return Container(
          key: ValueKey('fx_assign_toolbar_${isCombi ? "c" : "p"}_${isMfx ? "mfx" : "ifx"}'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: assignOn ? const Color(0xFF241B09) : const Color(0xFF0E1420),
            border: Border(
              bottom: BorderSide(
                color: assignOn ? const Color(0xFFFFB300) : const Color(0xFF232F46),
                width: assignOn ? 1.4 : 1.0,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilterChip(
                        key: const ValueKey('fx_assign_mode_toggle'),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        selected: assignOn,
                        selectedColor: const Color(0xFFFFB300),
                        backgroundColor: const Color(0xFF172033),
                        avatar: Icon(
                          Icons.sensors,
                          size: 14,
                          color: assignOn ? Colors.black : const Color(0xFFFFB300),
                        ),
                        label: Text(
                          assignOn ? 'ASSIGN: ON' : 'ASSIGN',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: assignOn ? Colors.black : const Color(0xFFFFD54F),
                          ),
                        ),
                        onSelected: (v) => svc.toggleAssignMode(v),
                      ),
                      Text(
                        '$scopeTag · ${svc.mappingCount} Assigned',
                        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white60),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 5,
                    runSpacing: 4,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('fx_assign_export_btn'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          foregroundColor: const Color(0xFF00E5FF),
                          side: const BorderSide(color: Color(0xFF2A3A58)),
                        ),
                        icon: const Icon(Icons.upload_file, size: 13),
                        label: const Text('Export', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                        onPressed: () => _openExportDialog(context, svc),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('fx_assign_import_btn'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          foregroundColor: const Color(0xFF69F0AE),
                          side: const BorderSide(color: Color(0xFF2A3A58)),
                        ),
                        icon: const Icon(Icons.download, size: 13),
                        label: const Text('Import', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                        onPressed: () => _openImportDialog(context, svc),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('fx_assign_reset_btn'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          foregroundColor: const Color(0xFFFF8A80),
                          side: const BorderSide(color: Color(0xFF4A252C)),
                        ),
                        icon: const Icon(Icons.restore, size: 13),
                        label: const Text('Reset', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800)),
                        onPressed: svc.mappingCount > 0 ? () => svc.resetAll() : null,
                      ),
                    ],
                  ),
                ],
              ),
              if (isLearning) ...[
                const SizedBox(height: 6),
                Container(
                  key: const ValueKey('fx_assign_listening_banner'),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFB300).withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFFB300), width: 1.2),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.radio_button_checked, size: 14, color: Color(0xFFFFD54F)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Menunggu input SysEx/CC dari Korg Kross 2 untuk: ${svc.learningParamLabel ?? svc.learningParamId}...',
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFFFFE082)),
                        ),
                      ),
                      TextButton(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: Colors.white70,
                        ),
                        onPressed: svc.cancelLearning,
                        child: const Text('Batal', style: TextStyle(fontSize: 10)),
                      ),
                    ],
                  ),
                ),
              ] else if (confirmMsg != null) ...[
                const SizedBox(height: 6),
                Container(
                  key: const ValueKey('fx_assign_saved_banner'),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00E676).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.7)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.check_circle, size: 14, color: Color(0xFF00E676)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          confirmMsg,
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: Color(0xFF69F0AE)),
                        ),
                      ),
                      InkWell(
                        onTap: svc.clearConfirmation,
                        child: const Icon(Icons.close, size: 14, color: Colors.white54),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Pembungkus kontrol knob/fader `IFX` & `MFX` untuk mendukung:
/// - **Mode `ASSIGN` ON**: garis tepi aksen kuning/oranye + badge `Assigned` + klik langsung memilih target learning.
/// - **Mode `ASSIGN` OFF**: klik kanan (Desktop) atau double-tap (Android) membuka menu cepat **`Re-Assign`** / **`Reset`**
///   tanpa menambah jeda 300ms pada klik tunggal kontrol anak (`Switch`, `Dropdown`, `Slider`, `DMOD`).
class _AssignableFxControl extends StatefulWidget {
  final String paramId;
  final String label;
  final int minValue;
  final int maxValue;
  final Widget child;

  const _AssignableFxControl({
    super.key,
    required this.paramId,
    required this.label,
    required this.minValue,
    required this.maxValue,
    required this.child,
  });

  @override
  State<_AssignableFxControl> createState() => _AssignableFxControlState();
}

class _AssignableFxControlState extends State<_AssignableFxControl> {
  DateTime? _lastHeaderTapAt;
  Offset? _lastHeaderTapPos;

  Future<void> _showQuickAssignMenu(
    BuildContext context,
    Offset globalPosition,
    CustomMappingService svc,
    CustomParamMapping? existing,
  ) async {
    final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
    final picked = await showMenu<String>(
      context: context,
      color: const Color(0xFF141C2B),
      position: RelativeRect.fromRect(
        Rect.fromLTWH(globalPosition.dx, globalPosition.dy, 1, 1),
        Offset.zero & (overlay?.size ?? const Size(1280, 800)),
      ),
      items: [
        PopupMenuItem<String>(
          value: 'reassign',
          child: Row(
            children: [
              const Icon(Icons.sensors, size: 15, color: Color(0xFFFFB300)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  existing != null ? 'Re-Assign "${widget.label}"' : 'Assign "${widget.label}"',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
        if (existing != null)
          const PopupMenuItem<String>(
            value: 'reset',
            child: Row(
              children: [
                Icon(Icons.restore, size: 15, color: Color(0xFFFF8A80)),
                SizedBox(width: 6),
                Flexible(
                  child: Text(
                    'Reset ke Default',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    if (picked == 'reassign') {
      svc.startLearning(
        paramId: widget.paramId,
        label: widget.label,
        minValue: widget.minValue,
        maxValue: widget.maxValue,
      );
    } else if (picked == 'reset') {
      await svc.resetParam(widget.paramId);
    }
  }

  @override
  Widget build(BuildContext context) {
    final svc = CustomMappingService.instance;
    return ListenableBuilder(
      listenable: svc,
      builder: (ctx, _) {
        final assignOn = svc.assignMode;
        final isTarget = svc.learningParamId == widget.paramId;
        final existing = svc.mappingFor(widget.paramId);
        final isAssigned = existing != null;

        final borderColor = isTarget
            ? const Color(0xFF00E5FF)
            : (assignOn
                ? const Color(0xFFFFB300)
                : (isAssigned ? const Color(0xFFFFB300).withValues(alpha: 0.45) : Colors.transparent));

        final content = Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            border: borderColor == Colors.transparent
                ? null
                : Border.all(color: borderColor, width: isTarget ? 1.8 : 1.1),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              assignOn ? IgnorePointer(child: widget.child) : widget.child,
              if (isAssigned || isTarget)
                Positioned(
                  top: -6,
                  right: 4,
                  child: Tooltip(
                    message: isTarget ? 'Menunggu input Korg Kross 2...' : existing!.shortSummary,
                    child: Container(
                      key: ValueKey('fx_assigned_badge_${widget.paramId}'),
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: isTarget ? const Color(0xFF00E5FF) : const Color(0xFFFFB300),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        isTarget ? 'LISTEN' : 'Assigned',
                        style: const TextStyle(
                          fontSize: 8,
                          fontWeight: FontWeight.w900,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );

        if (assignOn) {
          return GestureDetector(
            key: ValueKey('fx_assign_target_${widget.paramId}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => svc.startLearning(
              paramId: widget.paramId,
              label: widget.label,
              minValue: widget.minValue,
              maxValue: widget.maxValue,
            ),
            child: content,
          );
        }

        // Di luar Mode ASSIGN:
        // - Klik kanan Desktop (`onSecondaryTapUp`) -> Re-Assign / Reset
        // - Long-press (Android/Touch) -> Re-Assign / Reset
        // - Double-tap pada baris label atas kartu (dy <= 22px, Touch) -> Re-Assign / Reset
        //   (tidak mengganggu single-tap DMOD/Dropdown maupun double-tap reset pada Slider/Knob)
        return Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (e) {
            if (e.kind == PointerDeviceKind.touch && e.localPosition.dy <= 22.0) {
              final now = DateTime.now();
              final prevAt = _lastHeaderTapAt;
              final prevPos = _lastHeaderTapPos;
              _lastHeaderTapAt = now;
              _lastHeaderTapPos = e.position;
              if (prevAt != null &&
                  prevPos != null &&
                  now.difference(prevAt).inMilliseconds <= 320 &&
                  (e.position - prevPos).distance <= 24) {
                _lastHeaderTapAt = null;
                _showQuickAssignMenu(ctx, e.position, svc, existing);
              }
            }
          },
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onSecondaryTapUp: (d) => _showQuickAssignMenu(ctx, d.globalPosition, svc, existing),
            onLongPressStart: (d) => _showQuickAssignMenu(ctx, d.globalPosition, svc, existing),
            child: content,
          ),
        );
      },
    );
  }
}

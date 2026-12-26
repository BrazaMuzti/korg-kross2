import 'package:flutter/material.dart';

import '../../core/kross2/kross2_effects_catalog.dart';
import '../../core/kross2/kross2_protocol.dart';
import '../../state/kross2_editor_state.dart';
import '../widgets/collapsible_panel.dart';
import '../widgets/control_magnifier.dart';

/// Menu Combi -> Tab `B. Timbre` (Timbre Parameter) — Tampilan 1 Layar Grid Tabel (*Matrix Table*)
/// dengan Sticky Header Channel `1–16` di atas dan Sticky Label Parameter di kolom paling kiri.
///
/// Sub-bagian (`subTabIndex` dikendalikan dari baris navigasi tunggal Combi):
/// 0. `Tone Adjust` (Scale bar + 8 baris parameter Tone/EG Adjust × 16 channel)
/// 1. `MIDI / OSC` (10 baris parameter Mixer, MIDI & OSC × 16 channel)
/// 2. `Pitch / Other` (Transpose, Detune, Bend Range × 16 channel)
/// 3. `Delay` (Delay Time [ms], Tempo Sync, Base Notes, Note Times × 16 channel)
/// 4. `MIDI Filter` (13 baris toggle On/Off × 16 channel)
class CombiTimbreParameterTab extends StatelessWidget {
  final Kross2EditorState editor;
  final int subTabIndex;

  const CombiTimbreParameterTab({
    super.key,
    required this.editor,
    this.subTabIndex = 0,
  });

  static const List<String> subTabLabels = [
    'Tone Adjust',
    'MIDI / OSC',
    'Pitch / Other',
    'Delay',
    'MIDI Filter',
  ];

  @override
  Widget build(BuildContext context) {
    return switch (subTabIndex.clamp(0, 4)) {
      0 => _ToneAdjustMatrixView(editor: editor),
      1 => _MidiOscMatrixView(editor: editor),
      2 => _PitchOtherMatrixView(editor: editor),
      3 => _DelayMatrixView(editor: editor),
      _ => _MidiFilterMatrixView(editor: editor),
    };
  }
}

// =============================================================================
// DATA SPEC & REUSABLE STICKY 2D MATRIX TABLE (STICKY HEADER 1..16 + LEFT COL)
// =============================================================================

class TimbreMatrixRowSpec {
  final String label;
  final String? groupTag;
  final Color accent;
  final Widget Function(BuildContext context, int timbreIndex, CombiTimbreConfig t) cellBuilder;

  const TimbreMatrixRowSpec({
    required this.label,
    this.groupTag,
    this.accent = const Color(0xFF00E5FF),
    required this.cellBuilder,
  });
}

class TimbreMatrixTable extends StatefulWidget {
  final Kross2EditorState editor;
  final String cornerTitle;
  final List<TimbreMatrixRowSpec> rows;
  final String keyPrefix;
  /// Pada mode Portrait, bagi tabel 16 channel menjadi 2 blok vertikal (`1–8` & `9–16`)
  /// agar seluruh 8 channel pas dengan lebar layar tanpa perlu scroll horizontal.
  final bool splitEightInPortrait;

  const TimbreMatrixTable({
    super.key,
    required this.editor,
    required this.cornerTitle,
    required this.rows,
    this.keyPrefix = 'timbre_matrix',
    this.splitEightInPortrait = true,
  });

  @override
  State<TimbreMatrixTable> createState() => TimbreMatrixTableState();
}

class TimbreMatrixTableState extends State<TimbreMatrixTable> {
  final ScrollController _hHeaderCtrl = ScrollController();
  final ScrollController _hBodyCtrl = ScrollController();
  final ScrollController _vLabelCtrl = ScrollController();
  final ScrollController _vBodyCtrl = ScrollController();

  bool _syncingH = false;
  bool _syncingV = false;

  @override
  void initState() {
    super.initState();
    _hHeaderCtrl.addListener(() => _syncScroll(_hHeaderCtrl, _hBodyCtrl, isHorizontal: true));
    _hBodyCtrl.addListener(() => _syncScroll(_hBodyCtrl, _hHeaderCtrl, isHorizontal: true));
    _vLabelCtrl.addListener(() => _syncScroll(_vLabelCtrl, _vBodyCtrl, isHorizontal: false));
    _vBodyCtrl.addListener(() => _syncScroll(_vBodyCtrl, _vLabelCtrl, isHorizontal: false));
  }

  void _syncScroll(
    ScrollController src,
    ScrollController dst, {
    required bool isHorizontal,
  }) {
    if (!src.hasClients || !dst.hasClients) return;
    if (isHorizontal ? _syncingH : _syncingV) return;
    if (isHorizontal) {
      _syncingH = true;
    } else {
      _syncingV = true;
    }
    final target = src.offset.clamp(0.0, dst.position.maxScrollExtent);
    if ((dst.offset - target).abs() > 0.5) {
      dst.jumpTo(target);
    }
    if (isHorizontal) {
      _syncingH = false;
    } else {
      _syncingV = false;
    }
  }

  @override
  void dispose() {
    _hHeaderCtrl.dispose();
    _hBodyCtrl.dispose();
    _vLabelCtrl.dispose();
    _vBodyCtrl.dispose();
    super.dispose();
  }

  Widget _buildPortraitHalfBlock(
    BuildContext context, {
    required List<CombiTimbreConfig> timbres,
    required int startIdx,
    required int endIdx,
    required bool isSecondHalf,
    required double labelColW,
    required bool ultraNarrow,
  }) {
    final double headerH = ultraNarrow ? 34.0 : 40.0;
    final double rowH = ultraNarrow ? 34.0 : 38.0;
    final rangeTag = '${startIdx + 1}–$endIdx';

    return Container(
      key: ValueKey('${widget.keyPrefix}_block_${startIdx + 1}_$endIdx'),
      margin: const EdgeInsets.fromLTRB(5, 3, 5, 3),
      decoration: BoxDecoration(
        color: const Color(0xFF0C1018),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFF23304A)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header Row: Corner + 8 Channels (1..8 atau 9..16) proporsional penuh lebar layar
          SizedBox(
            height: headerH,
            child: Row(
              children: [
                Container(
                  width: labelColW,
                  height: headerH,
                  padding: EdgeInsets.symmetric(horizontal: ultraNarrow ? 4 : 7),
                  alignment: Alignment.centerLeft,
                  decoration: const BoxDecoration(
                    color: Color(0xFF131A29),
                    border: Border(
                      right: BorderSide(color: Color(0xFF28354E), width: 1.1),
                      bottom: BorderSide(color: Color(0xFF28354E), width: 1.1),
                    ),
                  ),
                  child: isSecondHalf
                      ? Text(
                          'Ch $rangeTag',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: ultraNarrow ? 8.5 : 10,
                            fontWeight: FontWeight.w900,
                            color: const Color(0xFF00E5FF),
                          ),
                        )
                      : Row(
                          children: [
                            Flexible(
                              child: Text(
                                widget.cornerTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: ultraNarrow ? 8.5 : 10,
                                  fontWeight: FontWeight.w900,
                                  color: const Color(0xFF00E5FF),
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            Text(
                              rangeTag,
                              style: TextStyle(
                                fontSize: ultraNarrow ? 7.5 : 8.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white54,
                              ),
                            ),
                          ],
                        ),
                ),
                for (int i = startIdx; i < endIdx; i++)
                  Expanded(
                    child: Builder(
                      builder: (_) {
                        final t = timbres[i];
                        final isInt = t.status == 'INT';
                        return Container(
                          key: ValueKey('${widget.keyPrefix}_col_header_${t.timbreNumber}'),
                          height: headerH,
                          padding: const EdgeInsets.symmetric(horizontal: 1.5, vertical: 2),
                          decoration: BoxDecoration(
                            color: i.isEven ? const Color(0xFF111827) : const Color(0xFF0F1522),
                            border: const Border(
                              right: BorderSide(color: Color(0xFF1E283D), width: 0.7),
                              bottom: BorderSide(color: Color(0xFF28354E), width: 1.1),
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${t.timbreNumber}',
                                      style: TextStyle(
                                        fontSize: ultraNarrow ? 10 : 11,
                                        fontWeight: FontWeight.w900,
                                        color: isInt ? const Color(0xFF00E5FF) : Colors.white60,
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    Container(
                                      width: 4.5,
                                      height: 4.5,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: isInt
                                            ? const Color(0xFF00E676)
                                            : (t.status == 'EXT'
                                                ? const Color(0xFFFFC107)
                                                : Colors.white24),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!ultraNarrow)
                                Text(
                                  t.programName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 7.5, color: Colors.white54),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),

          // Body Rows
          for (int rIdx = 0; rIdx < widget.rows.length; rIdx++)
            SizedBox(
              height: rowH,
              child: Row(
                children: [
                  Container(
                    key: ValueKey(
                      isSecondHalf
                          ? '${widget.keyPrefix}_row_label_b2_${widget.rows[rIdx].label}'
                          : '${widget.keyPrefix}_row_label_${widget.rows[rIdx].label}',
                    ),
                    width: labelColW,
                    height: rowH,
                    padding: EdgeInsets.symmetric(horizontal: ultraNarrow ? 4 : 7),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      color: rIdx.isEven ? const Color(0xFF101624) : const Color(0xFF0D121E),
                      border: const Border(
                        right: BorderSide(color: Color(0xFF28354E), width: 1.1),
                        bottom: BorderSide(color: Color(0xFF1C2538), width: 0.7),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 2.5,
                          height: 14,
                          margin: EdgeInsets.only(right: ultraNarrow ? 3 : 5),
                          decoration: BoxDecoration(
                            color: widget.rows[rIdx].accent,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (widget.rows[rIdx].groupTag != null && !ultraNarrow)
                                Text(
                                  widget.rows[rIdx].groupTag!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 7,
                                    fontWeight: FontWeight.w900,
                                    color: widget.rows[rIdx].accent.withValues(alpha: 0.85),
                                    height: 1.0,
                                  ),
                                ),
                              Text(
                                widget.rows[rIdx].label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: ultraNarrow ? 8.5 : 10,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (int cIdx = startIdx; cIdx < endIdx; cIdx++)
                    Expanded(
                      child: Container(
                        height: rowH,
                        padding: EdgeInsets.symmetric(
                          horizontal: ultraNarrow ? 1.5 : 2.5,
                          vertical: ultraNarrow ? 2 : 3,
                        ),
                        decoration: BoxDecoration(
                          color: rIdx.isEven ? const Color(0xFF0C111B) : const Color(0xFF0A0E16),
                          border: const Border(
                            right: BorderSide(color: Color(0xFF1A2233), width: 0.6),
                            bottom: BorderSide(color: Color(0xFF1C2538), width: 0.7),
                          ),
                        ),
                        child: widget.rows[rIdx].cellBuilder(context, cIdx, timbres[cIdx]),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final timbres = widget.editor.combiTimbres;
    const double headerH = 44.0;
    const double rowH = 40.0;
    final mqSize = MediaQuery.sizeOf(context);
    final isPortrait = mqSize.height > mqSize.width;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (isPortrait && widget.splitEightInPortrait) {
          final ultraNarrow = constraints.maxWidth < 480;
          final double labelColW = ultraNarrow ? 74.0 : 122.0;
          final splitCol = Column(
            key: ValueKey('${widget.keyPrefix}_portrait_split_8_8'),
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildPortraitHalfBlock(
                context,
                timbres: timbres,
                startIdx: 0,
                endIdx: 8,
                isSecondHalf: false,
                labelColW: labelColW,
                ultraNarrow: ultraNarrow,
              ),
              _buildPortraitHalfBlock(
                context,
                timbres: timbres,
                startIdx: 8,
                endIdx: 16,
                isSecondHalf: true,
                labelColW: labelColW,
                ultraNarrow: ultraNarrow,
              ),
            ],
          );
          if (constraints.maxHeight.isFinite) {
            return ParentScrollPropagator(
              child: SingleChildScrollView(child: splitCol),
            );
          }
          return splitCol;
        }

        final isCompact = constraints.maxWidth < 600;
        final double labelColW = isCompact ? 124.0 : 154.0;
        final double availGridW = (constraints.maxWidth - labelColW).clamp(160.0, double.infinity);
        final double colW = (availGridW / 16.0).clamp(72.0, 110.0);
        final double totalGridW = colW * 16.0;

        return Container(
          margin: const EdgeInsets.fromLTRB(6, 4, 6, 6),
          decoration: BoxDecoration(
            color: const Color(0xFF0C1018),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF23304A)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              // STICKY TOP ROW: Corner Label + Channel Headers 1..16
              SizedBox(
                height: headerH,
                child: Row(
                  children: [
                    Container(
                      width: labelColW,
                      height: headerH,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      alignment: Alignment.centerLeft,
                      decoration: const BoxDecoration(
                        color: Color(0xFF131A29),
                        border: Border(
                          right: BorderSide(color: Color(0xFF28354E), width: 1.2),
                          bottom: BorderSide(color: Color(0xFF28354E), width: 1.2),
                        ),
                      ),
                      child: Text(
                        widget.cornerTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          color: Color(0xFF00E5FF),
                        ),
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _hHeaderCtrl,
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: List.generate(16, (i) {
                            final t = timbres[i];
                            final isInt = t.status == 'INT';
                            return Container(
                              key: ValueKey('${widget.keyPrefix}_col_header_${t.timbreNumber}'),
                              width: colW,
                              height: headerH,
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                              decoration: BoxDecoration(
                                color: i.isEven ? const Color(0xFF111827) : const Color(0xFF0F1522),
                                border: const Border(
                                  right: BorderSide(color: Color(0xFF1E283D), width: 0.8),
                                  bottom: BorderSide(color: Color(0xFF28354E), width: 1.2),
                                ),
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        '${t.timbreNumber}',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w900,
                                          color: isInt ? const Color(0xFF00E5FF) : Colors.white60,
                                        ),
                                      ),
                                      const SizedBox(width: 3),
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: isInt
                                              ? const Color(0xFF00E676)
                                              : (t.status == 'EXT'
                                                  ? const Color(0xFFFFC107)
                                                  : Colors.white24),
                                        ),
                                      ),
                                    ],
                                  ),
                                  Text(
                                    t.programName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 8.5, color: Colors.white54),
                                  ),
                                ],
                              ),
                            );
                          }),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // BODY: Sticky Left Parameter Labels + Synchronized 2D Scrollable 16-Col Grid
              Expanded(
                child: Row(
                  children: [
                    // STICKY LEFT COLUMN
                    SizedBox(
                      width: labelColW,
                      child: ParentScrollPropagator(
                        child: ListView.builder(
                        controller: _vLabelCtrl,
                        itemCount: widget.rows.length,
                        itemExtent: rowH,
                        itemBuilder: (_, rIdx) {
                          final row = widget.rows[rIdx];
                          return Container(
                            key: ValueKey('${widget.keyPrefix}_row_label_${row.label}'),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            alignment: Alignment.centerLeft,
                            decoration: BoxDecoration(
                              color: rIdx.isEven ? const Color(0xFF101624) : const Color(0xFF0D121E),
                              border: const Border(
                                right: BorderSide(color: Color(0xFF28354E), width: 1.2),
                                bottom: BorderSide(color: Color(0xFF1C2538), width: 0.7),
                              ),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 3,
                                  height: 16,
                                  margin: const EdgeInsets.only(right: 6),
                                  decoration: BoxDecoration(
                                    color: row.accent,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (row.groupTag != null)
                                        Text(
                                          row.groupTag!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 7.5,
                                            fontWeight: FontWeight.w900,
                                            color: row.accent.withValues(alpha: 0.85),
                                            height: 1.0,
                                          ),
                                        ),
                                      Text(
                                        row.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                      ),
                    ),

                    // 16-COLUMN BODY GRID (Horizontal + Vertical Scroll)
                    Expanded(
                      child: SingleChildScrollView(
                        controller: _hBodyCtrl,
                        scrollDirection: Axis.horizontal,
                        child: SizedBox(
                          width: totalGridW,
                          child: ParentScrollPropagator(
                            child: ListView.builder(
                            controller: _vBodyCtrl,
                            itemCount: widget.rows.length,
                            itemExtent: rowH,
                            itemBuilder: (ctx, rIdx) {
                              final row = widget.rows[rIdx];
                              final rowBg = rIdx.isEven
                                  ? const Color(0xFF0C111B)
                                  : const Color(0xFF0A0E16);
                              return Row(
                                children: List.generate(16, (cIdx) {
                                  final t = timbres[cIdx];
                                  return Container(
                                    width: colW,
                                    height: rowH,
                                    padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: rowBg,
                                      border: const Border(
                                        right: BorderSide(color: Color(0xFF1A2233), width: 0.7),
                                        bottom: BorderSide(color: Color(0xFF1C2538), width: 0.7),
                                      ),
                                    ),
                                    child: row.cellBuilder(ctx, cIdx, t),
                                  );
                                }),
                              );
                            },
                          ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

// =============================================================================
// SUB-BAGIAN 1: TONE ADJUST (SCALE BAR + MATRIX 8 PARAM × 16 CH)
// =============================================================================

class _ToneAdjustMatrixView extends StatelessWidget {
  final Kross2EditorState editor;

  const _ToneAdjustMatrixView({required this.editor});

  static String _fmtSigned(int v) => v > 0 ? '+$v' : '$v';

  @override
  Widget build(BuildContext context) {
    final rows = <TimbreMatrixRowSpec>[
      TimbreMatrixRowSpec(
        label: 'Cutoff',
        groupTag: 'TONE ADJUST',
        accent: const Color(0xFF00E5FF),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          key: ValueKey('b_timbre_cutoff_${t.timbreNumber}'),
          value: t.toneCutoff,
          min: -64,
          max: 64,
          valueText: _fmtSigned(t.toneCutoff),
          normalized: (t.toneCutoff + 64) / 128.0,
          bipolar: true,
          accent: const Color(0xFF00E5FF),
          onDragChanged: (v) => editor.updateCombiTimbre(i, toneCutoff: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · Tone Cutoff',
            min: -64,
            max: 64,
            initial: t.toneCutoff,
            defaultValue: 0,
            formatter: _fmtSigned,
            onChanged: (v) => editor.updateCombiTimbre(i, toneCutoff: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Resonance',
        groupTag: 'TONE ADJUST',
        accent: const Color(0xFF00E5FF),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          value: t.toneResonance,
          min: -64,
          max: 64,
          valueText: _fmtSigned(t.toneResonance),
          normalized: (t.toneResonance + 64) / 128.0,
          bipolar: true,
          accent: const Color(0xFF00E5FF),
          onDragChanged: (v) => editor.updateCombiTimbre(i, toneResonance: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · Tone Resonance',
            min: -64,
            max: 64,
            initial: t.toneResonance,
            defaultValue: 0,
            formatter: _fmtSigned,
            onChanged: (v) => editor.updateCombiTimbre(i, toneResonance: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'EG Intensity',
        groupTag: 'TONE ADJUST',
        accent: const Color(0xFF00E5FF),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          value: t.toneEgIntensity,
          min: -64,
          max: 64,
          valueText: _fmtSigned(t.toneEgIntensity),
          normalized: (t.toneEgIntensity + 64) / 128.0,
          bipolar: true,
          accent: const Color(0xFF00E5FF),
          onDragChanged: (v) => editor.updateCombiTimbre(i, toneEgIntensity: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · EG Intensity',
            min: -64,
            max: 64,
            initial: t.toneEgIntensity,
            defaultValue: 0,
            formatter: _fmtSigned,
            onChanged: (v) => editor.updateCombiTimbre(i, toneEgIntensity: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Tone Vel. Intensity',
        groupTag: 'TONE ADJUST',
        accent: const Color(0xFF00E5FF),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          value: t.toneVel,
          min: -64,
          max: 64,
          valueText: _fmtSigned(t.toneVel),
          normalized: (t.toneVel + 64) / 128.0,
          bipolar: true,
          accent: const Color(0xFF00E5FF),
          onDragChanged: (v) => editor.updateCombiTimbre(i, toneVel: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · Tone Vel. Intensity',
            min: -64,
            max: 64,
            initial: t.toneVel,
            defaultValue: 0,
            formatter: _fmtSigned,
            onChanged: (v) => editor.updateCombiTimbre(i, toneVel: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'EG Attack',
        groupTag: 'EG ADJUST',
        accent: const Color(0xFF7C4DFF),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          value: t.egAttack,
          min: -64,
          max: 64,
          valueText: _fmtSigned(t.egAttack),
          normalized: (t.egAttack + 64) / 128.0,
          bipolar: true,
          accent: const Color(0xFF7C4DFF),
          onDragChanged: (v) => editor.updateCombiTimbre(i, egAttack: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · EG Attack',
            min: -64,
            max: 64,
            initial: t.egAttack,
            defaultValue: 0,
            formatter: _fmtSigned,
            onChanged: (v) => editor.updateCombiTimbre(i, egAttack: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'EG Decay',
        groupTag: 'EG ADJUST',
        accent: const Color(0xFF7C4DFF),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          value: t.egDecay,
          min: -64,
          max: 64,
          valueText: _fmtSigned(t.egDecay),
          normalized: (t.egDecay + 64) / 128.0,
          bipolar: true,
          accent: const Color(0xFF7C4DFF),
          onDragChanged: (v) => editor.updateCombiTimbre(i, egDecay: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · EG Decay',
            min: -64,
            max: 64,
            initial: t.egDecay,
            defaultValue: 0,
            formatter: _fmtSigned,
            onChanged: (v) => editor.updateCombiTimbre(i, egDecay: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'EG Sustain',
        groupTag: 'EG ADJUST',
        accent: const Color(0xFF7C4DFF),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          value: t.egSustain,
          min: -64,
          max: 64,
          valueText: _fmtSigned(t.egSustain),
          normalized: (t.egSustain + 64) / 128.0,
          bipolar: true,
          accent: const Color(0xFF7C4DFF),
          onDragChanged: (v) => editor.updateCombiTimbre(i, egSustain: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · EG Sustain',
            min: -64,
            max: 64,
            initial: t.egSustain,
            defaultValue: 0,
            formatter: _fmtSigned,
            onChanged: (v) => editor.updateCombiTimbre(i, egSustain: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'EG Release',
        groupTag: 'EG ADJUST',
        accent: const Color(0xFF7C4DFF),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          value: t.egRelease,
          min: -64,
          max: 64,
          valueText: _fmtSigned(t.egRelease),
          normalized: (t.egRelease + 64) / 128.0,
          bipolar: true,
          accent: const Color(0xFF7C4DFF),
          onDragChanged: (v) => editor.updateCombiTimbre(i, egRelease: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · EG Release',
            min: -64,
            max: 64,
            initial: t.egRelease,
            defaultValue: 0,
            formatter: _fmtSigned,
            onChanged: (v) => editor.updateCombiTimbre(i, egRelease: v),
          ),
        ),
      ),
    ];

    return Column(
      children: [
        // Scale Header Bar Ringkas (Type · Key · Random 0–7)
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(6, 6, 6, 2),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF111725),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF00E676).withValues(alpha: 0.45)),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.music_note, size: 14, color: Color(0xFF00E676)),
                  SizedBox(width: 4),
                  Text(
                    'Scale',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF00E676)),
                  ),
                ],
              ),
              _CompactScaleDropdown<String>(
                key: const ValueKey('combi_scale_type_dropdown'),
                label: 'Type',
                value: Kross2Catalog.combiScaleTypes.contains(editor.combiScaleType)
                    ? editor.combiScaleType
                    : Kross2Catalog.combiScaleTypes.first,
                items: Kross2Catalog.combiScaleTypes,
                itemLabel: (v) => v,
                onChanged: (v) => editor.updateCombiScale(type: v),
              ),
              _CompactScaleDropdown<String>(
                key: const ValueKey('combi_scale_key_dropdown'),
                label: 'Key',
                value: Kross2Protocol.basicScaleKeys.contains(editor.combiScaleKey)
                    ? editor.combiScaleKey
                    : 'C',
                items: Kross2Protocol.basicScaleKeys,
                itemLabel: (v) => v,
                onChanged: (v) => editor.updateCombiScale(key: v),
              ),
              _CompactScaleDropdown<int>(
                key: const ValueKey('combi_scale_random_dropdown'),
                label: 'Random',
                value: editor.combiScaleRandom.clamp(0, 7),
                items: List.generate(8, (n) => n),
                itemLabel: (n) => '$n',
                onChanged: (v) => editor.updateCombiScale(random: v),
              ),
            ],
          ),
        ),
        Expanded(
          child: TimbreMatrixTable(
            key: const ValueKey('combi_matrix_tone_adjust'),
            editor: editor,
            cornerTitle: 'Tone / EG',
            rows: rows,
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// SUB-BAGIAN 2: MIDI / OSC (MATRIX 10 PARAM × 16 CH)
// =============================================================================

class _MidiOscMatrixView extends StatelessWidget {
  final Kross2EditorState editor;

  const _MidiOscMatrixView({required this.editor});

  static String _fmtPan(int p) {
    if (p == 64) return 'C064';
    return p < 64 ? 'L${p.toString().padLeft(3, '0')}' : 'R${p.toString().padLeft(3, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final rows = <TimbreMatrixRowSpec>[
      TimbreMatrixRowSpec(
        label: 'Volume',
        groupTag: 'MIXER',
        accent: const Color(0xFF00E676),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          value: t.volume,
          min: 0,
          max: 127,
          valueText: '${t.volume}',
          normalized: t.volume / 127.0,
          accent: const Color(0xFF00E676),
          onDragChanged: (v) => editor.updateCombiTimbre(i, volume: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · Volume',
            min: 0,
            max: 127,
            initial: t.volume,
            defaultValue: 100,
            onChanged: (v) => editor.updateCombiTimbre(i, volume: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Pan',
        groupTag: 'MIXER',
        accent: const Color(0xFF00E676),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          value: t.pan,
          min: 0,
          max: 127,
          valueText: _fmtPan(t.pan),
          normalized: t.pan / 127.0,
          bipolar: true,
          accent: const Color(0xFF00E676),
          onDragChanged: (v) => editor.updateCombiTimbre(i, pan: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · Pan',
            min: 0,
            max: 127,
            initial: t.pan,
            defaultValue: 64,
            formatter: _fmtPan,
            onChanged: (v) => editor.updateCombiTimbre(i, pan: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Play / Mute',
        groupTag: 'MIXER',
        accent: const Color(0xFF00E676),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          active: !t.muted,
          onText: 'PLAY',
          offText: 'MUTE',
          activeColor: const Color(0xFF00E676),
          inactiveColor: const Color(0xFF4A1A22),
          onTap: () => editor.updateCombiTimbre(i, muted: !t.muted),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Status',
        groupTag: 'MIDI',
        accent: const Color(0xFF00E5FF),
        cellBuilder: (_, i, t) => TimbreMatrixSelectCell<String>(
          value: const ['INT', 'OFF', 'EXT'].contains(t.status) ? t.status : 'INT',
          items: const ['INT', 'OFF', 'EXT'],
          itemLabel: (v) => v,
          accent: t.status == 'INT'
              ? const Color(0xFF00E676)
              : (t.status == 'EXT' ? const Color(0xFFFFC107) : Colors.white54),
          onSelected: (v) => editor.updateCombiTimbre(i, status: v),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'MIDI Ch',
        groupTag: 'MIDI',
        accent: const Color(0xFF00E5FF),
        cellBuilder: (_, i, t) => TimbreMatrixSelectCell<int>(
          value: t.midiChannel.clamp(1, 16),
          items: List.generate(16, (c) => c + 1),
          itemLabel: (c) => 'Ch ${c.toString().padLeft(2, '0')}',
          compactLabel: '${t.midiChannel.toString().padLeft(2, '0')}G',
          accent: const Color(0xFF00E5FF),
          onSelected: (v) => editor.updateCombiTimbre(i, midiChannel: v),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Bank MSB',
        groupTag: 'MIDI',
        accent: const Color(0xFF00E5FF),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          value: t.bankMsb,
          min: 0,
          max: 127,
          valueText: t.bankMsb.toString().padLeft(3, '0'),
          normalized: t.bankMsb / 127.0,
          accent: const Color(0xFF00E5FF),
          onDragChanged: (v) => editor.updateCombiTimbre(i, bankMsb: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · Bank MSB',
            min: 0,
            max: 127,
            initial: t.bankMsb,
            defaultValue: 0,
            formatter: (v) => v.toString().padLeft(3, '0'),
            onChanged: (v) => editor.updateCombiTimbre(i, bankMsb: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Bank LSB',
        groupTag: 'MIDI',
        accent: const Color(0xFF00E5FF),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          value: t.bankLsb,
          min: 0,
          max: 127,
          valueText: t.bankLsb.toString().padLeft(3, '0'),
          normalized: t.bankLsb / 127.0,
          accent: const Color(0xFF00E5FF),
          onDragChanged: (v) => editor.updateCombiTimbre(i, bankLsb: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · Bank LSB',
            min: 0,
            max: 127,
            initial: t.bankLsb,
            defaultValue: 0,
            formatter: (v) => v.toString().padLeft(3, '0'),
            onChanged: (v) => editor.updateCombiTimbre(i, bankLsb: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Force OSC Mode',
        groupTag: 'OSC',
        accent: const Color(0xFFFFC107),
        cellBuilder: (_, i, t) => TimbreMatrixSelectCell<String>(
          value: Kross2Catalog.combiForceOscModes.contains(t.forceOscMode)
              ? t.forceOscMode
              : 'Program',
          items: Kross2Catalog.combiForceOscModes,
          itemLabel: (v) => v,
          compactLabel: t.forceOscMode == 'Mono Legato' ? 'MonoLeg' : t.forceOscMode,
          accent: const Color(0xFFFFC107),
          onSelected: (v) => editor.updateCombiTimbre(i, forceOscMode: v),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'OSC Select',
        groupTag: 'OSC',
        accent: const Color(0xFFFFC107),
        cellBuilder: (_, i, t) => TimbreMatrixSelectCell<String>(
          value: Kross2Catalog.combiOscSelectOptions.contains(t.oscSelect)
              ? t.oscSelect
              : 'Both',
          items: Kross2Catalog.combiOscSelectOptions,
          itemLabel: (v) => v,
          accent: const Color(0xFFFFC107),
          onSelected: (v) => editor.updateCombiTimbre(i, oscSelect: v),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Portamento',
        groupTag: 'OSC',
        accent: const Color(0xFFFFC107),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          value: t.portamento,
          min: -1,
          max: 127,
          valueText: t.portamentoLabel,
          normalized: t.portamento < 0 ? 0.0 : (t.portamento / 127.0),
          accent: const Color(0xFFFFC107),
          onDragChanged: (v) => editor.updateCombiTimbre(i, portamento: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · Portamento (PRG / 000–127)',
            min: -1,
            max: 127,
            initial: t.portamento,
            defaultValue: -1,
            resetLabel: 'PRG',
            formatter: (v) => v < 0 ? 'PRG' : v.toString().padLeft(3, '0'),
            onChanged: (v) => editor.updateCombiTimbre(i, portamento: v),
          ),
        ),
      ),
    ];

    return TimbreMatrixTable(
      key: const ValueKey('combi_matrix_midi_osc'),
      editor: editor,
      cornerTitle: 'MIDI / OSC',
      rows: rows,
    );
  }
}

// =============================================================================
// SUB-BAGIAN 3: PITCH / OTHER (MATRIX 3 PARAM × 16 CH)
// =============================================================================

class _PitchOtherMatrixView extends StatelessWidget {
  final Kross2EditorState editor;

  const _PitchOtherMatrixView({required this.editor});

  static String _fmtSigned(int v) => v > 0 ? '+$v' : '$v';

  @override
  Widget build(BuildContext context) {
    final rows = <TimbreMatrixRowSpec>[
      TimbreMatrixRowSpec(
        label: 'Transpose',
        groupTag: '-60..+60',
        accent: const Color(0xFF00E5FF),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          value: t.transpose,
          min: -60,
          max: 60,
          valueText: _fmtSigned(t.transpose),
          normalized: (t.transpose + 60) / 120.0,
          bipolar: true,
          accent: const Color(0xFF00E5FF),
          onDragChanged: (v) => editor.updateCombiTimbre(i, transpose: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · Transpose (-60..+60)',
            min: -60,
            max: 60,
            initial: t.transpose,
            defaultValue: 0,
            formatter: _fmtSigned,
            onChanged: (v) => editor.updateCombiTimbre(i, transpose: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Detune',
        groupTag: '-1200..+1200',
        accent: const Color(0xFFFFC107),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          value: t.detune,
          min: -1200,
          max: 1200,
          valueText: '${_fmtSigned(t.detune)}c',
          normalized: (t.detune + 1200) / 2400.0,
          bipolar: true,
          accent: const Color(0xFFFFC107),
          onDragChanged: (v) => editor.updateCombiTimbre(i, detune: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · Detune (-1200..+1200)',
            min: -1200,
            max: 1200,
            initial: t.detune,
            defaultValue: 0,
            stepBig: 50,
            formatter: (v) => '${_fmtSigned(v)}c',
            onChanged: (v) => editor.updateCombiTimbre(i, detune: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Bend Range',
        groupTag: 'PRG / -24..+24',
        accent: const Color(0xFF00E676),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          key: ValueKey('b_timbre_bend_range_${t.timbreNumber}'),
          value: t.bendRange.clamp(-25, 24),
          min: -25,
          max: 24,
          valueText: t.bendRangeLabel,
          normalized: t.bendRange <= -25 ? 0.5 : (t.bendRange.clamp(-24, 24) + 24) / 48.0,
          bipolar: true,
          accent: const Color(0xFF00E676),
          onDragChanged: (v) => editor.updateCombiTimbre(i, bendRange: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · Bend Range (PRG / -24..+24)',
            min: -25,
            max: 24,
            initial: t.bendRange.clamp(-25, 24),
            defaultValue: -25,
            stepBig: 6,
            resetLabel: 'PRG',
            formatter: (v) => v <= -25 ? 'PRG' : _fmtSigned(v),
            onChanged: (v) => editor.updateCombiTimbre(i, bendRange: v),
          ),
        ),
      ),
    ];

    return TimbreMatrixTable(
      key: const ValueKey('combi_matrix_pitch_other'),
      editor: editor,
      cornerTitle: 'Pitch / Other',
      rows: rows,
    );
  }
}

// =============================================================================
// SUB-BAGIAN 4: DELAY (MATRIX 4 PARAM × 16 CH)
// =============================================================================

class _DelayMatrixView extends StatelessWidget {
  final Kross2EditorState editor;

  const _DelayMatrixView({required this.editor});

  @override
  Widget build(BuildContext context) {
    final rows = <TimbreMatrixRowSpec>[
      TimbreMatrixRowSpec(
        label: 'Delay Time [ms]',
        groupTag: '0000–5000 / Key Off',
        accent: const Color(0xFF00E5FF),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          key: ValueKey('b_timbre_delay_time_${t.timbreNumber}'),
          value: t.delayTimeMs.clamp(0, 97),
          min: 0,
          max: 97,
          valueText: t.delayTimeLabel,
          normalized: t.delayTimeMs.clamp(0, 97) / 97.0,
          accent: const Color(0xFF00E5FF),
          onDragChanged: (v) => editor.updateCombiTimbre(i, delayTimeMs: v),
          onOpenDetail: () => showTimbreNumberDialog(
            ctx,
            title: 'T${t.timbreNumber} · Delay Time [ms]',
            min: 0,
            max: 97,
            initial: t.delayTimeMs.clamp(0, 97),
            defaultValue: 0,
            stepBig: 5,
            resetLabel: '0000',
            formatter: (v) => v >= 97
                ? 'Key Off'
                : '${CombiTimbreConfig.formatDelayTimeStep(v)} ms',
            onChanged: (v) => editor.updateCombiTimbre(i, delayTimeMs: v),
          ),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Tempo Sync',
        groupTag: 'DELAY',
        accent: const Color(0xFF00E676),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          active: t.delayTempoSync,
          activeColor: const Color(0xFF00E676),
          onTap: () => editor.updateCombiTimbre(i, delayTempoSync: !t.delayTempoSync),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Base Note',
        groupTag: '1/32..1/1',
        accent: const Color(0xFFFFC107),
        cellBuilder: (_, i, t) => TimbreMatrixSelectCell<String>(
          value: Kross2Catalog.combiDelayBaseNotes.contains(t.delayBaseNote)
              ? t.delayBaseNote
              : '1/4',
          items: Kross2Catalog.combiDelayBaseNotes,
          itemLabel: (v) => v,
          accent: const Color(0xFFFFC107),
          onSelected: (v) => editor.updateCombiTimbre(i, delayBaseNote: v),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Note Times',
        groupTag: '01–32',
        accent: const Color(0xFF7C4DFF),
        cellBuilder: (_, i, t) => TimbreMatrixSelectCell<int>(
          value: t.delayNoteTimes.clamp(1, 32),
          items: List.generate(32, (n) => n + 1),
          itemLabel: (n) => n.toString().padLeft(2, '0'),
          accent: const Color(0xFF7C4DFF),
          onSelected: (v) => editor.updateCombiTimbre(i, delayNoteTimes: v),
        ),
      ),
    ];

    return TimbreMatrixTable(
      key: const ValueKey('combi_matrix_delay'),
      editor: editor,
      cornerTitle: 'Delay',
      rows: rows,
    );
  }
}

// =============================================================================
// SUB-BAGIAN 5: MIDI FILTER (MATRIX 13 TOGGLE ON/OFF × 16 CH)
// =============================================================================

class _MidiFilterMatrixView extends StatelessWidget {
  final Kross2EditorState editor;

  const _MidiFilterMatrixView({required this.editor});

  @override
  Widget build(BuildContext context) {
    final rows = <TimbreMatrixRowSpec>[
      TimbreMatrixRowSpec(
        label: 'Program Change',
        accent: const Color(0xFF00E5FF),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          key: ValueKey('midi_filter_pc_${t.timbreNumber}'),
          active: t.filterProgramChange,
          onTap: () => editor.updateCombiTimbre(i, filterProgramChange: !t.filterProgramChange),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'After Touch',
        accent: const Color(0xFF00E5FF),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          active: t.filterAfterTouch,
          onTap: () => editor.updateCombiTimbre(i, filterAfterTouch: !t.filterAfterTouch),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Damper',
        accent: const Color(0xFF00E676),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          active: t.filterDamper,
          onTap: () => editor.updateCombiTimbre(i, filterDamper: !t.filterDamper),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Portamento SW',
        accent: const Color(0xFF00E676),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          active: t.filterPortamentoSw,
          onTap: () => editor.updateCombiTimbre(i, filterPortamentoSw: !t.filterPortamentoSw),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Pitch Bend',
        accent: const Color(0xFFFFC107),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          active: t.filterPitchBend,
          onTap: () => editor.updateCombiTimbre(i, filterPitchBend: !t.filterPitchBend),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'JS/AMS',
        groupTag: 'JS-CC',
        accent: const Color(0xFFFFC107),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          active: t.filterJsAms,
          onTap: () => editor.updateCombiTimbre(i, filterJsAms: !t.filterJsAms),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Mod Wheel',
        accent: const Color(0xFFFFC107),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          active: t.filterModWheel,
          onTap: () => editor.updateCombiTimbre(i, filterModWheel: !t.filterModWheel),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Ribbon',
        accent: const Color(0xFFFFC107),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          active: t.filterRibbon,
          onTap: () => editor.updateCombiTimbre(i, filterRibbon: !t.filterRibbon),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'SW1',
        accent: const Color(0xFF7C4DFF),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          active: t.filterSw1,
          onTap: () => editor.updateCombiTimbre(i, filterSw1: !t.filterSw1),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'SW2',
        accent: const Color(0xFF7C4DFF),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          active: t.filterSw2,
          onTap: () => editor.updateCombiTimbre(i, filterSw2: !t.filterSw2),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Foot Pedal',
        accent: const Color(0xFFE040FB),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          active: t.filterFootPedal,
          onTap: () => editor.updateCombiTimbre(i, filterFootPedal: !t.filterFootPedal),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Foot Switch',
        accent: const Color(0xFFE040FB),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          active: t.filterFootSwitch,
          onTap: () => editor.updateCombiTimbre(i, filterFootSwitch: !t.filterFootSwitch),
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Other CC',
        accent: const Color(0xFFE040FB),
        cellBuilder: (_, i, t) => _MatrixToggleCell(
          active: t.filterOtherCc,
          onTap: () => editor.updateCombiTimbre(i, filterOtherCc: !t.filterOtherCc),
        ),
      ),
    ];

    return TimbreMatrixTable(
      key: const ValueKey('combi_matrix_midi_filter'),
      editor: editor,
      cornerTitle: 'MIDI Filter',
      rows: rows,
    );
  }
}

// =============================================================================
// MATRIX CELL WIDGETS (NUMBER, SELECT, TOGGLE) & POPUP NUMBER EDITOR
// =============================================================================

/// Sel nilai numerik pada Matrix Table `B. Timbre`:
/// - **Klik kiri tahan / drag vertikal**: langsung ubah nilai secara real-time tanpa popup.
/// - **Klik kanan (`onSecondaryTap`, Desktop)** atau **Double-tap (`onDoubleTap`, Android/Touch)**:
///   buka popup input/detail nilai sehingga `tap + drag` tidak pernah bentrok dengan popup.
class TimbreMatrixNumberCell extends StatefulWidget {
  final int value;
  final int min;
  final int max;
  final String valueText;
  final double normalized; // 0.0..1.0
  final bool bipolar;
  final Color accent;
  final ValueChanged<int> onDragChanged;
  final VoidCallback onOpenDetail;

  const TimbreMatrixNumberCell({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.valueText,
    required this.normalized,
    this.bipolar = false,
    required this.accent,
    required this.onDragChanged,
    required this.onOpenDetail,
  });

  @override
  State<TimbreMatrixNumberCell> createState() => TimbreMatrixNumberCellState();
}

class TimbreMatrixNumberCellState extends State<TimbreMatrixNumberCell> {
  final ControlMagnifierController _magnifier = ControlMagnifierController();
  double _dragAccum = 0.0;
  bool _isDragging = false;
  Offset _lastGlobal = Offset.zero;

  @override
  void didUpdateWidget(covariant TimbreMatrixNumberCell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isDragging && _magnifier.isShowing) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isDragging) {
          _magnifier.update(
            globalPosition: _lastGlobal,
            valueText: widget.valueText,
            accentColor: widget.accent,
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _magnifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final norm = widget.normalized.clamp(0.0, 1.0);
    final span = (widget.max - widget.min).clamp(1, 10000);

    return Tooltip(
      message: 'Drag vertikal: ubah nilai · Klik kanan / Double-tap: popup detail',
      waitDuration: const Duration(milliseconds: 700),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTap: widget.onOpenDetail,
        onDoubleTap: widget.onOpenDetail,
        onVerticalDragStart: (details) {
          _dragAccum = widget.value.toDouble();
          _lastGlobal = details.globalPosition;
          _magnifier.show(
            context: context,
            globalPosition: details.globalPosition,
            label: 'VAL',
            valueText: widget.valueText,
            accentColor: widget.accent,
          );
          setState(() => _isDragging = true);
        },
        onVerticalDragUpdate: (details) {
          _lastGlobal = details.globalPosition;
          // 140px drag mencakup rentang penuh nilai untuk kontrol halus & responsif
          final deltaVal = (-details.delta.dy / 140.0) * span;
          _dragAccum = (_dragAccum + deltaVal).clamp(widget.min.toDouble(), widget.max.toDouble());
          final next = _dragAccum.round().clamp(widget.min, widget.max);
          if (next != widget.value) {
            widget.onDragChanged(next);
          }
          _magnifier.update(
            globalPosition: details.globalPosition,
            valueText: widget.valueText,
            accentColor: widget.accent,
          );
        },
        onVerticalDragEnd: (_) {
          _magnifier.hide();
          if (mounted) setState(() => _isDragging = false);
        },
        onVerticalDragCancel: () {
          _magnifier.hide();
          if (mounted) setState(() => _isDragging = false);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          decoration: BoxDecoration(
            color: _isDragging ? const Color(0xFF1A2940) : const Color(0xFF141B29),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: _isDragging ? widget.accent : const Color(0xFF23304A),
              width: _isDragging ? 1.3 : 0.8,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.valueText,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: widget.accent,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: SizedBox(
                  height: 3,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _MiniBarPainter(
                      normalized: norm,
                      bipolar: widget.bipolar,
                      color: widget.accent,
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

class _MiniBarPainter extends CustomPainter {
  final double normalized;
  final bool bipolar;
  final Color color;

  const _MiniBarPainter({
    required this.normalized,
    required this.bipolar,
    required this.color,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = const Color(0xFF222D42);
    canvas.drawRect(Offset.zero & size, bgPaint);

    final fgPaint = Paint()..color = color;
    if (bipolar) {
      final mid = size.width * 0.5;
      final x = size.width * normalized;
      final left = x < mid ? x : mid;
      final width = (x - mid).abs().clamp(2.0, size.width);
      canvas.drawRect(Rect.fromLTWH(left, 0, width, size.height), fgPaint);
    } else {
      canvas.drawRect(Rect.fromLTWH(0, 0, size.width * normalized, size.height), fgPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _MiniBarPainter old) =>
      old.normalized != normalized || old.bipolar != bipolar || old.color != color;
}

class TimbreMatrixSelectCell<T> extends StatelessWidget {
  final T value;
  final List<T> items;
  final String Function(T) itemLabel;
  final String? compactLabel;
  final Color accent;
  final ValueChanged<T> onSelected;
  final bool enabled;
  final String? disabledTooltip;

  const TimbreMatrixSelectCell({
    super.key,
    required this.value,
    required this.items,
    required this.itemLabel,
    this.compactLabel,
    required this.accent,
    required this.onSelected,
    this.enabled = true,
    this.disabledTooltip,
  });

  @override
  Widget build(BuildContext context) {
    final pill = LayoutBuilder(
      builder: (_, box) {
        final narrow = box.maxWidth < 46;
        return Container(
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: narrow ? 2 : 4),
          decoration: BoxDecoration(
            color: enabled ? const Color(0xFF141B29) : const Color(0xFF0E131E),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: enabled ? accent.withValues(alpha: 0.45) : const Color(0xFF232E44),
              width: 0.8,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  compactLabel ?? itemLabel(value),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: narrow ? 8.5 : 10,
                    fontWeight: FontWeight.w800,
                    color: enabled ? accent : Colors.white24,
                  ),
                ),
                if (!narrow)
                  Icon(
                    Icons.arrow_drop_down,
                    size: 13,
                    color: enabled ? accent.withValues(alpha: 0.8) : Colors.white24,
                  ),
              ],
            ),
          ),
        );
      },
    );

    if (!enabled) {
      return Tooltip(
        message: disabledTooltip ?? 'Set Bus Select ke DKit untuk mengaktifkan DKit IFX Patch',
        child: Opacity(opacity: 0.45, child: pill),
      );
    }

    return PopupMenuButton<T>(
      tooltip: itemLabel(value),
      color: const Color(0xFF151D2C),
      onSelected: onSelected,
      itemBuilder: (_) => items
          .map((it) => PopupMenuItem<T>(
                value: it,
                height: 34,
                child: Text(
                  itemLabel(it),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: it == value ? FontWeight.w900 : FontWeight.w600,
                    color: it == value ? accent : Colors.white,
                  ),
                ),
              ))
          .toList(),
      child: pill,
    );
  }
}

class _MatrixToggleCell extends StatelessWidget {
  final bool active;
  final String onText;
  final String offText;
  final Color activeColor;
  final Color inactiveColor;
  final VoidCallback onTap;

  const _MatrixToggleCell({
    super.key,
    required this.active,
    this.onText = 'On',
    this.offText = 'Off',
    this.activeColor = const Color(0xFF00E5FF),
    this.inactiveColor = const Color(0xFF171E2E),
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? activeColor : inactiveColor,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: active ? activeColor : const Color(0xFF28354E),
            width: 0.8,
          ),
        ),
        child: Text(
          active ? onText : offText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w900,
            color: active ? Colors.black : Colors.white54,
          ),
        ),
      ),
    );
  }
}

class _CompactScaleDropdown<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<T> items;
  final String Function(T) itemLabel;
  final ValueChanged<T> onChanged;

  const _CompactScaleDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.itemLabel,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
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
            Text(
              '$label: ',
              style: const TextStyle(fontSize: 10.5, color: Colors.white60, fontWeight: FontWeight.w700),
            ),
            DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                isDense: true,
                dropdownColor: const Color(0xFF151D2C),
                value: value,
                items: items
                    .map((it) => DropdownMenuItem<T>(
                          value: it,
                          child: Text(
                            itemLabel(it),
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                          ),
                        ))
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

/// Dialog editor cepat untuk sel numerik tabel (live slider + tombol stepper + reset).
Future<void> showTimbreNumberDialog(
  BuildContext context, {
  required String title,
  required int min,
  required int max,
  required int initial,
  required int defaultValue,
  int stepBig = 10,
  String resetLabel = 'Reset',
  String Function(int)? formatter,
  required ValueChanged<int> onChanged,
}) async {
  int current = initial.clamp(min, max);
  final fmt = formatter ?? (int v) => '$v';

  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setModalState) {
        void apply(int next) {
          final clamped = next.clamp(min, max);
          setModalState(() => current = clamped);
          onChanged(clamped);
        }

        return AlertDialog(
          backgroundColor: const Color(0xFF101521),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFF00E5FF)),
          ),
          title: Text(title, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                fmt(current),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF00E5FF),
                ),
              ),
              Slider(
                min: min.toDouble(),
                max: max.toDouble(),
                value: current.toDouble(),
                activeColor: const Color(0xFF00E5FF),
                onChanged: (v) => apply(v.round()),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => apply(current - stepBig),
                    child: Text('-$stepBig'),
                  ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => apply(current - 1),
                    child: const Text('-1'),
                  ),
                  FilledButton.tonal(
                    style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => apply(defaultValue),
                    child: Text(resetLabel),
                  ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => apply(current + 1),
                    child: const Text('+1'),
                  ),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => apply(current + stepBig),
                    child: Text('+$stepBig'),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        );
      },
    ),
  );
}

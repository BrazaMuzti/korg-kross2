import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/kross2/kross2_protocol.dart';
import '../../data/repositories/voice_database_repository.dart';
import '../../state/kross2_editor_state.dart';
import '../widgets/collapsible_panel.dart';
import '../widgets/knobs_and_graphs.dart';
import '../widgets/multi_column_picker.dart';
import 'combi_timbre_parameter_tab.dart';

// =============================================================================
// PALET WARNA 16 CHANNEL TIMBRE (UNTUK GRAFIK PIANO KEY / VEL ZONE)
// =============================================================================

const List<Color> _kTimbreColors = [
  Color(0xFF00E5FF), // T01
  Color(0xFFFFC107), // T02
  Color(0xFF00E676), // T03
  Color(0xFFE040FB), // T04
  Color(0xFFFF7043), // T05
  Color(0xFF40C4FF), // T06
  Color(0xFFFFD740), // T07
  Color(0xFF69F0AE), // T08
  Color(0xFFEA80FC), // T09
  Color(0xFFFFAB40), // T10
  Color(0xFF18FFFF), // T11
  Color(0xFFEEFF41), // T12
  Color(0xFF64FFDA), // T13
  Color(0xFFFF80AB), // T14
  Color(0xFF82B1FF), // T15
  Color(0xFFB388FF), // T16
];

// =============================================================================
// MENU COMBI -> TAB C. KEY / VEL ZONE
// =============================================================================

/// Tab `C. Key / Vel Zone` pada Menu Combi:
/// - **Grafik Piano (`Key Zone` & `Velocity`)** visual real-time untuk seluruh channel `1–16`
/// - **Tabel `Key Zone`** (Header `K/V Zone` + kolom `1–16`, sticky kiri: `Top Key`, `Bottom Key`, `Top Slope`, `Bottom Slope`)
/// - **Tabel `Velocity Zone`** (Header `K/V Zone` + kolom `1–16`, sticky kiri: `Top Velocity`, `Bottom Velocity`, `Top Slope`, `Bottom Slope`)
/// - Interaksi sel: **drag vertikal** untuk mengubah nilai langsung, **klik kanan (`onSecondaryTap`)** di Desktop
///   dan **`double-tap`** di Android/touch untuk popup detail/input nilai.
class CombiKeyVelZoneTab extends StatefulWidget {
  final Kross2EditorState editor;

  const CombiKeyVelZoneTab({super.key, required this.editor});

  @override
  State<CombiKeyVelZoneTab> createState() => _CombiKeyVelZoneTabState();
}

class _CombiKeyVelZoneTabState extends State<CombiKeyVelZoneTab> {
  bool _shiftSelectMode = false;
  final Set<int> _selectedTimbreIndices = {0};
  int _focusedTimbreIndex = 0; // 0..15 untuk sorotan detail di Grafik Piano

  static String _fmtSlope(int v) => v.clamp(0, 127).toString().padLeft(3, '0');
  static String _fmtVel(int v) => v.clamp(1, 127).toString().padLeft(3, '0');

  void _selectTimbre(int idx) {
    final safe = idx.clamp(0, 15);
    setState(() {
      if (_shiftSelectMode) {
        if (_selectedTimbreIndices.contains(safe)) {
          if (_selectedTimbreIndices.length > 1) {
            _selectedTimbreIndices.remove(safe);
            if (_focusedTimbreIndex == safe) {
              _focusedTimbreIndex = _selectedTimbreIndices.first;
            }
          }
        } else {
          _selectedTimbreIndices.add(safe);
          _focusedTimbreIndex = safe;
        }
      } else {
        _selectedTimbreIndices
          ..clear()
          ..add(safe);
        _focusedTimbreIndex = safe;
      }
    });
  }

  void _focusSingleFromTable(int idx) {
    final safe = idx.clamp(0, 15);
    if (_focusedTimbreIndex == safe && _selectedTimbreIndices.contains(safe)) return;
    setState(() {
      _focusedTimbreIndex = safe;
      if (!_shiftSelectMode) {
        _selectedTimbreIndices
          ..clear()
          ..add(safe);
      } else {
        _selectedTimbreIndices.add(safe);
      }
    });
  }

  void _applyKeyZoneEdit({int? targetTimbreIndex, int? keyBottom, int? keyTop}) {
    final targets = (_shiftSelectMode || targetTimbreIndex == null)
        ? (_selectedTimbreIndices.toList()..sort())
        : [targetTimbreIndex];
    for (final idx in targets) {
      widget.editor.updateCombiTimbre(idx, keyBottom: keyBottom, keyTop: keyTop);
    }
  }

  Future<void> _openVelocityZoneDialog(BuildContext context, int timbreIdx) async {
    _focusSingleFromTable(timbreIdx);
    final t = widget.editor.combiTimbres[timbreIdx];
    final multiApply = _shiftSelectMode && _selectedTimbreIndices.contains(timbreIdx) && _selectedTimbreIndices.length > 1;
    final targets = multiApply ? (_selectedTimbreIndices.toList()..sort()) : [timbreIdx];
    int curBottom = t.velBottom.clamp(1, 127);
    int curTop = t.velTop.clamp(curBottom, 127);

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          void applyVel({int? bottom, int? top}) {
            final nextBot = (bottom ?? curBottom).clamp(1, top ?? curTop);
            final nextTop = (top ?? curTop).clamp(nextBot, 127);
            setModalState(() {
              curBottom = nextBot;
              curTop = nextTop;
            });
            for (final idx in targets) {
              widget.editor.updateCombiTimbre(idx, velBottom: nextBot, velTop: nextTop);
            }
          }

          return AlertDialog(
            key: const ValueKey('combi_kv_vel_editor_dialog'),
            backgroundColor: const Color(0xFF101521),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Color(0xFFFFC107)),
            ),
            title: Text(
              multiApply
                  ? 'Velocity Zone · ${targets.length} Ch (${targets.map((e) => e + 1).join(",")})'
                  : 'T${t.timbreNumber} · Velocity Zone (1–127)',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bottom Velocity: ${curBottom.toString().padLeft(3, '0')}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFFFFAB40)),
                ),
                Slider(
                  key: const ValueKey('vel_dialog_bottom_slider'),
                  min: 1,
                  max: 127,
                  value: curBottom.toDouble(),
                  activeColor: const Color(0xFFFFAB40),
                  onChanged: (v) => applyVel(bottom: v.round()),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: () => applyVel(bottom: curBottom - 10),
                      child: const Text('-10'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: () => applyVel(bottom: curBottom - 1),
                      child: const Text('-1'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: () => applyVel(bottom: curBottom + 1),
                      child: const Text('+1'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: () => applyVel(bottom: curBottom + 10),
                      child: const Text('+10'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Top Velocity: ${curTop.toString().padLeft(3, '0')}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFFFFC107)),
                ),
                Slider(
                  key: const ValueKey('vel_dialog_top_slider'),
                  min: 1,
                  max: 127,
                  value: curTop.toDouble(),
                  activeColor: const Color(0xFFFFC107),
                  onChanged: (v) => applyVel(top: v.round()),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: () => applyVel(top: curTop - 10),
                      child: const Text('-10'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: () => applyVel(top: curTop - 1),
                      child: const Text('-1'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: () => applyVel(top: curTop + 1),
                      child: const Text('+1'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                      onPressed: () => applyVel(top: curTop + 10),
                      child: const Text('+10'),
                    ),
                  ],
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => applyVel(bottom: 1, top: 127),
                child: const Text('Reset 1–127'),
              ),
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

  @override
  Widget build(BuildContext context) {
    final editor = widget.editor;
    final keyRows = <TimbreMatrixRowSpec>[
      TimbreMatrixRowSpec(
        label: 'Top Key',
        groupTag: 'KEY ZONE',
        accent: const Color(0xFF00E5FF),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          key: ValueKey('kv_key_top_${t.timbreNumber}'),
          value: t.keyTop,
          min: 0,
          max: 127,
          valueText: Kross2Protocol.noteNumberToName(t.keyTop),
          normalized: t.keyTop / 127.0,
          accent: const Color(0xFF00E5FF),
          onDragChanged: (v) {
            _focusSingleFromTable(i);
            editor.updateCombiTimbre(i, keyTop: v);
          },
          onOpenDetail: () {
            _focusSingleFromTable(i);
            showTimbreNumberDialog(
              ctx,
              title: 'T${t.timbreNumber} · Top Key (C-1..G9)',
              min: t.keyBottom,
              max: 127,
              initial: t.keyTop,
              defaultValue: 127,
              stepBig: 12,
              resetLabel: 'G9',
              formatter: Kross2Protocol.noteNumberToName,
              onChanged: (v) => editor.updateCombiTimbre(i, keyTop: v),
            );
          },
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Bottom Key',
        groupTag: 'KEY ZONE',
        accent: const Color(0xFF40C4FF),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          key: ValueKey('kv_key_bottom_${t.timbreNumber}'),
          value: t.keyBottom,
          min: 0,
          max: 127,
          valueText: Kross2Protocol.noteNumberToName(t.keyBottom),
          normalized: t.keyBottom / 127.0,
          accent: const Color(0xFF40C4FF),
          onDragChanged: (v) {
            _focusSingleFromTable(i);
            editor.updateCombiTimbre(i, keyBottom: v);
          },
          onOpenDetail: () {
            _focusSingleFromTable(i);
            showTimbreNumberDialog(
              ctx,
              title: 'T${t.timbreNumber} · Bottom Key (C-1..G9)',
              min: 0,
              max: t.keyTop,
              initial: t.keyBottom,
              defaultValue: 0,
              stepBig: 12,
              resetLabel: 'C-1',
              formatter: Kross2Protocol.noteNumberToName,
              onChanged: (v) => editor.updateCombiTimbre(i, keyBottom: v),
            );
          },
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Top Slope',
        groupTag: 'KEY SLOPE',
        accent: const Color(0xFF00E676),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          key: ValueKey('kv_key_top_slope_${t.timbreNumber}'),
          value: t.keyTopSlope,
          min: 0,
          max: 127,
          valueText: _fmtSlope(t.keyTopSlope),
          normalized: t.keyTopSlope / 127.0,
          accent: const Color(0xFF00E676),
          onDragChanged: (v) {
            _focusSingleFromTable(i);
            editor.updateCombiTimbre(i, keyTopSlope: v);
          },
          onOpenDetail: () {
            _focusSingleFromTable(i);
            showTimbreNumberDialog(
              ctx,
              title: 'T${t.timbreNumber} · Key Top Slope (000–127)',
              min: 0,
              max: 127,
              initial: t.keyTopSlope,
              defaultValue: 0,
              formatter: _fmtSlope,
              onChanged: (v) => editor.updateCombiTimbre(i, keyTopSlope: v),
            );
          },
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Bottom Slope',
        groupTag: 'KEY SLOPE',
        accent: const Color(0xFF69F0AE),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          key: ValueKey('kv_key_bottom_slope_${t.timbreNumber}'),
          value: t.keyBottomSlope,
          min: 0,
          max: 127,
          valueText: _fmtSlope(t.keyBottomSlope),
          normalized: t.keyBottomSlope / 127.0,
          accent: const Color(0xFF69F0AE),
          onDragChanged: (v) {
            _focusSingleFromTable(i);
            editor.updateCombiTimbre(i, keyBottomSlope: v);
          },
          onOpenDetail: () {
            _focusSingleFromTable(i);
            showTimbreNumberDialog(
              ctx,
              title: 'T${t.timbreNumber} · Key Bottom Slope (000–127)',
              min: 0,
              max: 127,
              initial: t.keyBottomSlope,
              defaultValue: 0,
              formatter: _fmtSlope,
              onChanged: (v) => editor.updateCombiTimbre(i, keyBottomSlope: v),
            );
          },
        ),
      ),
    ];

    final velRows = <TimbreMatrixRowSpec>[
      TimbreMatrixRowSpec(
        label: 'Top Velocity',
        groupTag: 'VEL ZONE',
        accent: const Color(0xFFFFC107),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          key: ValueKey('kv_vel_top_${t.timbreNumber}'),
          value: t.velTop,
          min: 1,
          max: 127,
          valueText: _fmtVel(t.velTop),
          normalized: t.velTop / 127.0,
          accent: const Color(0xFFFFC107),
          onDragChanged: (v) {
            _focusSingleFromTable(i);
            editor.updateCombiTimbre(i, velTop: v);
          },
          onOpenDetail: () {
            _focusSingleFromTable(i);
            showTimbreNumberDialog(
              ctx,
              title: 'T${t.timbreNumber} · Top Velocity (001–127)',
              min: t.velBottom,
              max: 127,
              initial: t.velTop,
              defaultValue: 127,
              formatter: _fmtVel,
              onChanged: (v) => editor.updateCombiTimbre(i, velTop: v),
            );
          },
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Bottom Velocity',
        groupTag: 'VEL ZONE',
        accent: const Color(0xFFFFAB40),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          key: ValueKey('kv_vel_bottom_${t.timbreNumber}'),
          value: t.velBottom,
          min: 1,
          max: 127,
          valueText: _fmtVel(t.velBottom),
          normalized: t.velBottom / 127.0,
          accent: const Color(0xFFFFAB40),
          onDragChanged: (v) {
            _focusSingleFromTable(i);
            editor.updateCombiTimbre(i, velBottom: v);
          },
          onOpenDetail: () {
            _focusSingleFromTable(i);
            showTimbreNumberDialog(
              ctx,
              title: 'T${t.timbreNumber} · Bottom Velocity (001–127)',
              min: 1,
              max: t.velTop,
              initial: t.velBottom,
              defaultValue: 1,
              formatter: _fmtVel,
              onChanged: (v) => editor.updateCombiTimbre(i, velBottom: v),
            );
          },
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Top Slope',
        groupTag: 'VEL SLOPE',
        accent: const Color(0xFFE040FB),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          key: ValueKey('kv_vel_top_slope_${t.timbreNumber}'),
          value: t.velTopSlope,
          min: 0,
          max: 127,
          valueText: _fmtSlope(t.velTopSlope),
          normalized: t.velTopSlope / 127.0,
          accent: const Color(0xFFE040FB),
          onDragChanged: (v) {
            _focusSingleFromTable(i);
            editor.updateCombiTimbre(i, velTopSlope: v);
          },
          onOpenDetail: () {
            _focusSingleFromTable(i);
            showTimbreNumberDialog(
              ctx,
              title: 'T${t.timbreNumber} · Velocity Top Slope (000–127)',
              min: 0,
              max: 127,
              initial: t.velTopSlope,
              defaultValue: 0,
              formatter: _fmtSlope,
              onChanged: (v) => editor.updateCombiTimbre(i, velTopSlope: v),
            );
          },
        ),
      ),
      TimbreMatrixRowSpec(
        label: 'Bottom Slope',
        groupTag: 'VEL SLOPE',
        accent: const Color(0xFFEA80FC),
        cellBuilder: (ctx, i, t) => TimbreMatrixNumberCell(
          key: ValueKey('kv_vel_bottom_slope_${t.timbreNumber}'),
          value: t.velBottomSlope,
          min: 0,
          max: 127,
          valueText: _fmtSlope(t.velBottomSlope),
          normalized: t.velBottomSlope / 127.0,
          accent: const Color(0xFFEA80FC),
          onDragChanged: (v) {
            _focusSingleFromTable(i);
            editor.updateCombiTimbre(i, velBottomSlope: v);
          },
          onOpenDetail: () {
            _focusSingleFromTable(i);
            showTimbreNumberDialog(
              ctx,
              title: 'T${t.timbreNumber} · Velocity Bottom Slope (000–127)',
              min: 0,
              max: 127,
              initial: t.velBottomSlope,
              defaultValue: 0,
              formatter: _fmtSlope,
              onChanged: (v) => editor.updateCombiTimbre(i, velBottomSlope: v),
            );
          },
        ),
      ),
    ];

    final isPortrait = MediaQuery.sizeOf(context).height > MediaQuery.sizeOf(context).width;
    final keyMatrix = TimbreMatrixTable(
      key: const ValueKey('combi_matrix_key_zone'),
      keyPrefix: 'combi_key_zone',
      editor: editor,
      cornerTitle: 'K/V Zone',
      rows: keyRows,
    );
    final velMatrix = TimbreMatrixTable(
      key: const ValueKey('combi_matrix_vel_zone'),
      keyPrefix: 'combi_vel_zone',
      editor: editor,
      cornerTitle: 'K/V Zone',
      rows: velRows,
    );

    return SingleChildScrollView(
      key: const ValueKey('combi_key_vel_zone_listview'),
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        // C. Grafik Piano (Key Zone & Velocity) 16-Channel Real-Time
        _CombiKeyVelPianoGraphPanel(
          timbres: editor.combiTimbres,
          focusedIndex: _focusedTimbreIndex,
          selectedIndices: _selectedTimbreIndices,
          shiftMode: _shiftSelectMode,
          onToggleShift: () => setState(() => _shiftSelectMode = !_shiftSelectMode),
          onSelectTimbre: _selectTimbre,
          onEditKeyZone: _applyKeyZoneEdit,
          onTapVelocityChannel: (idx) => _openVelocityZoneDialog(context, idx),
        ),

        // A. Tabel Key Zone (Header K/V Zone + Kolom 1..16; di Portrait dibagi 1–8 & 9–16 ke bawah)
        const Padding(
          padding: EdgeInsets.fromLTRB(8, 6, 8, 2),
          child: Row(
            children: [
              Icon(Icons.piano, size: 14, color: Color(0xFF00E5FF)),
              SizedBox(width: 5),
              Flexible(
                child: Text(
                  'Key Zone (Top Key · Bottom Key · Top Slope · Bottom Slope)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF00E5FF),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (isPortrait) keyMatrix else SizedBox(height: 222, child: keyMatrix),

        // B. Tabel Velocity Zone (Header K/V Zone + Kolom 1..16; di Portrait dibagi 1–8 & 9–16 ke bawah)
        const Padding(
          padding: EdgeInsets.fromLTRB(8, 8, 8, 2),
          child: Row(
            children: [
              Icon(Icons.speed, size: 14, color: Color(0xFFFFC107)),
              SizedBox(width: 5),
              Flexible(
                child: Text(
                  'Velocity Zone (Top Velocity · Bottom Velocity · Top Slope · Bottom Slope)',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFC107),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (isPortrait) velMatrix else SizedBox(height: 222, child: velMatrix),
      ],
      ),
    );
  }
}

/// Grafik Piano Visual Real-Time untuk 16 Timbre (Key Zone + Velocity Zone).
/// Dilengkapi tombol `Shift` untuk memilih lebih dari 1 channel, garis rentang Key Zone
/// interaktif di atas tuts piano (klik/drag + lingkaran & nama note di ujung garis),
/// serta teks kecil value Velocity miring pada setiap kolom Velocity Zone.
class _CombiKeyVelPianoGraphPanel extends StatelessWidget {
  final List<CombiTimbreConfig> timbres;
  final int focusedIndex;
  final Set<int> selectedIndices;
  final bool shiftMode;
  final VoidCallback onToggleShift;
  final ValueChanged<int> onSelectTimbre;
  final void Function({int? targetTimbreIndex, int? keyBottom, int? keyTop}) onEditKeyZone;
  final ValueChanged<int> onTapVelocityChannel;

  const _CombiKeyVelPianoGraphPanel({
    required this.timbres,
    required this.focusedIndex,
    required this.selectedIndices,
    required this.shiftMode,
    required this.onToggleShift,
    required this.onSelectTimbre,
    required this.onEditKeyZone,
    required this.onTapVelocityChannel,
  });

  @override
  Widget build(BuildContext context) {
    final safeIdx = focusedIndex.clamp(0, timbres.length - 1);
    final focused = timbres[safeIdx];
    final focusedColor = _kTimbreColors[safeIdx % _kTimbreColors.length];
    final sortedSelected = (selectedIndices.isEmpty ? [safeIdx] : selectedIndices.toList())
      ..sort();
    final multiLabel = sortedSelected.length > 1
        ? '${sortedSelected.length} Ch (${sortedSelected.map((e) => e + 1).join(",")})'
        : 'Ch ${focused.timbreNumber}: ${Kross2Protocol.noteNumberToName(focused.keyBottom)}–${Kross2Protocol.noteNumberToName(focused.keyTop)} · Vel ${focused.velBottom}–${focused.velTop}';

    return CollapsiblePanel(
      key: const ValueKey('combi_kv_piano_graph_panel'),
      panelId: 'combi_kv_piano_graph',
      title: 'Grafik Piano (Key Zone & Velocity · Ch 1–16)',
      icon: Icons.piano,
      accentColor: const Color(0xFF00E5FF),
      headerTrailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: focusedColor.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: focusedColor.withValues(alpha: 0.65)),
        ),
        child: Text(
          multiLabel,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: focusedColor),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Tombol Shift (multi-select) + Selector Channel 1..16
          SizedBox(
            height: 28,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                InkWell(
                  key: const ValueKey('kv_graph_shift_btn'),
                  borderRadius: BorderRadius.circular(6),
                  onTap: onToggleShift,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: shiftMode ? const Color(0xFFFFC107) : const Color(0xFF1A2233),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: shiftMode ? const Color(0xFFFFC107) : const Color(0xFF3A4B6C),
                        width: shiftMode ? 1.4 : 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.layers,
                          size: 12,
                          color: shiftMode ? Colors.black : const Color(0xFFFFC107),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Shift',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: shiftMode ? Colors.black : const Color(0xFFFFC107),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                for (int i = 0; i < timbres.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  Builder(
                    builder: (_) {
                      final t = timbres[i];
                      final selected = selectedIndices.contains(i);
                      final col = _kTimbreColors[i % _kTimbreColors.length];
                      final isOff = t.status == 'OFF';
                      return InkWell(
                        key: ValueKey('kv_graph_ch_chip_${t.timbreNumber}'),
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => onSelectTimbre(i),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selected ? col : const Color(0xFF141B29),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: selected
                                  ? col
                                  : (isOff ? const Color(0xFF232C3F) : col.withValues(alpha: 0.55)),
                            ),
                          ),
                          child: Text(
                            '${t.timbreNumber}',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              color: selected
                                  ? Colors.black
                                  : (isOff ? Colors.white30 : col),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Responsive: Side-by-side (Key Zone Piano + Velocity Zone Bars) on Landscape, Stacked on Portrait
          LayoutBuilder(
            builder: (_, box) {
              final keyGraph = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Flexible(
                        child: Text(
                          'Key Zone (1–16 · Klik/Drag garis di atas tuts)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF00E5FF),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Slope: B${focused.keyBottomSlope}/T${focused.keyTopSlope}',
                        style: const TextStyle(fontSize: 9, color: Colors.white60),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  // 16 horizontal Key Zone overview lanes (klik baris untuk pilih channel)
                  LayoutBuilder(
                    builder: (_, laneBox) {
                      const overviewH = 64.0;
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (d) {
                          final laneIdx = ((d.localPosition.dy / overviewH) * 16)
                              .floor()
                              .clamp(0, 15);
                          onSelectTimbre(laneIdx);
                        },
                        child: Container(
                          height: overviewH,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: const Color(0xFF0A0E16),
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                            border: Border.all(color: const Color(0xFF23304A)),
                          ),
                          child: CustomPaint(
                            key: const ValueKey('combi_kv_16_lanes_painter'),
                            painter: _Combi16KeyZoneLanesPainter(
                              timbres: timbres,
                              selectedIndices: selectedIndices,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  // Garis Rentang Key Zone Interaktif di atas Tuts Piano (lingkaran + nama note di ujung garis)
                  _InteractiveKeyZoneLinesTrack(
                    timbres: timbres,
                    selectedIndices: sortedSelected,
                    shiftMode: shiftMode,
                    onEditKeyZone: onEditKeyZone,
                  ),
                  // Piano keyboard C-1..G9 (klik juga dapat langsung memindah ujung Key Zone terdekat)
                  LayoutBuilder(
                    builder: (_, pBox) {
                      final pw = pBox.maxWidth.clamp(1.0, double.infinity);
                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (d) {
                          final clickedNote = ((d.localPosition.dx / pw) * 127).round().clamp(0, 127);
                          final distBot = (clickedNote - focused.keyBottom).abs();
                          final distTop = (clickedNote - focused.keyTop).abs();
                          if (distBot <= distTop) {
                            onEditKeyZone(targetTimbreIndex: safeIdx, keyBottom: clickedNote);
                          } else {
                            onEditKeyZone(targetTimbreIndex: safeIdx, keyTop: clickedNote);
                          }
                        },
                        child: SizedBox(
                          height: 48,
                          width: double.infinity,
                          child: CustomPaint(
                            key: const ValueKey('combi_kv_piano_painter'),
                            painter: _MultiRangePianoPainter(
                              timbres: timbres,
                              selectedIndices: sortedSelected,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 3),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('C-1', style: TextStyle(fontSize: 8.5, color: Colors.white54)),
                      Text('C1', style: TextStyle(fontSize: 8.5, color: Colors.white54)),
                      Text('C3', style: TextStyle(fontSize: 8.5, color: Colors.white54)),
                      Text('C4', style: TextStyle(fontSize: 8.5, color: Color(0xFF00E5FF), fontWeight: FontWeight.w800)),
                      Text('C6', style: TextStyle(fontSize: 8.5, color: Colors.white54)),
                      Text('G9', style: TextStyle(fontSize: 8.5, color: Colors.white54)),
                    ],
                  ),
                ],
              );

              final velGraph = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Flexible(
                        child: Text(
                          'Velocity Zone (1–127 · Klik batang/teks)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFFFC107),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Slope: B${focused.velBottomSlope}/T${focused.velTopSlope}',
                        style: const TextStyle(fontSize: 9, color: Colors.white60),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  LayoutBuilder(
                    builder: (_, vBox) {
                      final innerW = (vBox.maxWidth - 8.0).clamp(1.0, double.infinity);
                      return GestureDetector(
                        key: const ValueKey('combi_kv_vel_graph_tap_area'),
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (d) {
                          final localX = (d.localPosition.dx - 4.0).clamp(0.0, innerW);
                          final chIdx = ((localX / innerW) * 16).floor().clamp(0, 15);
                          onTapVelocityChannel(chIdx);
                        },
                        child: Container(
                          height: 168,
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0A0E16),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFF23304A)),
                          ),
                          child: CustomPaint(
                            key: const ValueKey('combi_kv_vel_bars_painter'),
                            painter: _Combi16VelocityBarsPainter(
                              timbres: timbres,
                              selectedIndices: selectedIndices,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 3),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Ch 1', style: TextStyle(fontSize: 8.5, color: Colors.white54)),
                      Text('Ch 8', style: TextStyle(fontSize: 8.5, color: Colors.white54)),
                      Text('Ch 16', style: TextStyle(fontSize: 8.5, color: Colors.white54)),
                    ],
                  ),
                ],
              );

              if (box.maxWidth >= 740) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 7, child: keyGraph),
                    const SizedBox(width: 10),
                    Expanded(flex: 4, child: velGraph),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  keyGraph,
                  const SizedBox(height: 10),
                  velGraph,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Garis rentang Key Zone interaktif di atas tuts piano untuk channel yang dipilih (single/multi via Shift).
/// Setiap ujung garis menampilkan lingkaran + nama note (`C-1..G9`), dan dapat diklik atau di-drag langsung.
class _InteractiveKeyZoneLinesTrack extends StatefulWidget {
  final List<CombiTimbreConfig> timbres;
  final List<int> selectedIndices;
  final bool shiftMode;
  final void Function({int? targetTimbreIndex, int? keyBottom, int? keyTop}) onEditKeyZone;

  const _InteractiveKeyZoneLinesTrack({
    required this.timbres,
    required this.selectedIndices,
    required this.shiftMode,
    required this.onEditKeyZone,
  });

  @override
  State<_InteractiveKeyZoneLinesTrack> createState() => _InteractiveKeyZoneLinesTrackState();
}

class _InteractiveKeyZoneLinesTrackState extends State<_InteractiveKeyZoneLinesTrack> {
  final Map<int, bool> _draggingBottomByTimbre = {};

  void _applyAtPosition(int timbreIdx, double dx, double width, {bool? forceBottom}) {
    final t = widget.timbres[timbreIdx];
    final note = ((dx / width.clamp(1.0, double.infinity)) * 127).round().clamp(0, 127);
    final editBottom = forceBottom ??
        ((note - t.keyBottom).abs() <= (note - t.keyTop).abs());
    if (editBottom) {
      widget.onEditKeyZone(targetTimbreIndex: timbreIdx, keyBottom: note);
    } else {
      widget.onEditKeyZone(targetTimbreIndex: timbreIdx, keyTop: note);
    }
  }

  @override
  Widget build(BuildContext context) {
    const double rowH = 38.0;
    final visibleRows = widget.selectedIndices;
    final boxH = (visibleRows.length * rowH).clamp(rowH, rowH * 3.5);

    return Container(
      height: boxH,
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Color(0xFF0E1422),
        border: Border(
          left: BorderSide(color: Color(0xFF23304A)),
          right: BorderSide(color: Color(0xFF23304A)),
        ),
      ),
      child: ParentScrollPropagator(
        child: ListView.builder(
          itemCount: visibleRows.length,
          itemExtent: rowH,
          physics: visibleRows.length > 3
              ? const ClampingScrollPhysics()
              : const NeverScrollableScrollPhysics(),
        itemBuilder: (_, idx) {
          final timbreIdx = visibleRows[idx];
          final t = widget.timbres[timbreIdx];
          final color = _kTimbreColors[timbreIdx % _kTimbreColors.length];
          return LayoutBuilder(
            builder: (_, rowBox) {
              final w = rowBox.maxWidth;
              return GestureDetector(
                key: ValueKey('kv_interactive_key_line_${t.timbreNumber}'),
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _applyAtPosition(timbreIdx, d.localPosition.dx, w),
                onHorizontalDragStart: (d) {
                  final note = ((d.localPosition.dx / w.clamp(1.0, double.infinity)) * 127)
                      .round()
                      .clamp(0, 127);
                  final pickBottom = (note - t.keyBottom).abs() <= (note - t.keyTop).abs();
                  _draggingBottomByTimbre[timbreIdx] = pickBottom;
                  _applyAtPosition(timbreIdx, d.localPosition.dx, w, forceBottom: pickBottom);
                },
                onHorizontalDragUpdate: (d) {
                  final pickBottom = _draggingBottomByTimbre[timbreIdx] ?? true;
                  _applyAtPosition(timbreIdx, d.localPosition.dx, w, forceBottom: pickBottom);
                },
                onHorizontalDragEnd: (_) => _draggingBottomByTimbre.remove(timbreIdx),
                child: CustomPaint(
                  size: Size(w, rowH),
                  painter: _InteractiveKeyZoneLinePainter(
                    timbreNumber: t.timbreNumber,
                    bottomKey: t.keyBottom,
                    topKey: t.keyTop,
                    bottomSlope: t.keyBottomSlope,
                    topSlope: t.keyTopSlope,
                    accent: color,
                  ),
                ),
              );
            },
          );
        },
      ),
      ),
    );
  }
}

class _InteractiveKeyZoneLinePainter extends CustomPainter {
  final int timbreNumber;
  final int bottomKey;
  final int topKey;
  final int bottomSlope;
  final int topSlope;
  final Color accent;

  const _InteractiveKeyZoneLinePainter({
    required this.timbreNumber,
    required this.bottomKey,
    required this.topKey,
    required this.bottomSlope,
    required this.topSlope,
    required this.accent,
  });

  void _paintNoteBadge(Canvas canvas, String text, double anchorX, double topY, double maxW) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 8.5,
          fontWeight: FontWeight.w900,
          color: accent,
          height: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final pillW = tp.width + 6;
    final pillH = tp.height + 3;
    final left = (anchorX - pillW / 2).clamp(2.0, (maxW - pillW - 2.0).clamp(2.0, maxW));
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(left, topY, pillW, pillH), const Radius.circular(3)),
      Paint()..color = const Color(0xDD090D16),
    );
    tp.paint(canvas, Offset(left + 3, topY + 1.5));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final lineY = size.height - 9.0;
    final x0 = (bottomKey.clamp(0, 127) / 127.0) * size.width;
    final x1 = (topKey.clamp(0, 127) / 127.0) * size.width;
    final leftX = x0.clamp(5.0, size.width - 5.0);
    final rightX = x1.clamp(leftX, size.width - 5.0);

    // Base track guide
    canvas.drawLine(
      Offset(0, lineY),
      Offset(size.width, lineY),
      Paint()
        ..color = const Color(0xFF1F2B42)
        ..strokeWidth = 2.0,
    );

    // Slope extensions
    if (bottomSlope > 0) {
      final sx0 = ((bottomKey - bottomSlope).clamp(0, 127) / 127.0) * size.width;
      canvas.drawLine(
        Offset(sx0, lineY),
        Offset(leftX, lineY),
        Paint()
          ..color = accent.withValues(alpha: 0.35)
          ..strokeWidth = 4.0,
      );
    }
    if (topSlope > 0) {
      final sx1 = ((topKey + topSlope).clamp(0, 127) / 127.0) * size.width;
      canvas.drawLine(
        Offset(rightX, lineY),
        Offset(sx1, lineY),
        Paint()
          ..color = accent.withValues(alpha: 0.35)
          ..strokeWidth = 4.0,
      );
    }

    // Active range bar
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(leftX, lineY - 2.8, (rightX).clamp(leftX + 3.0, size.width), lineY + 2.8),
        const Radius.circular(3),
      ),
      Paint()..color = accent,
    );

    // Channel tag in middle if space permits
    if (rightX - leftX >= 72) {
      final chTp = TextPainter(
        text: TextSpan(
          text: 'Ch$timbreNumber',
          style: TextStyle(
            fontSize: 8.5,
            fontWeight: FontWeight.w900,
            color: accent.withValues(alpha: 0.9),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      chTp.paint(canvas, Offset((leftX + rightX - chTp.width) / 2, lineY - 16));
    }

    // Lingkaran di ujung kiri (Bottom Key) & ujung kanan (Top Key)
    final circleCenterY = lineY - 5.0;
    final fillPaint = Paint()..color = accent;
    final ringPaint = Paint()
      ..color = const Color(0xFF0A0E16)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawCircle(Offset(leftX, circleCenterY), 4.5, fillPaint);
    canvas.drawCircle(Offset(leftX, circleCenterY), 4.5, ringPaint);
    canvas.drawCircle(Offset(rightX, circleCenterY), 4.5, fillPaint);
    canvas.drawCircle(Offset(rightX, circleCenterY), 4.5, ringPaint);

    // Nama note tepat di atas setiap lingkaran ujung garis
    final botLabel = Kross2Protocol.noteNumberToName(bottomKey);
    final topLabel = Kross2Protocol.noteNumberToName(topKey);
    if ((rightX - leftX) < 34) {
      _paintNoteBadge(canvas, '$botLabel–$topLabel', (leftX + rightX) / 2, 2.0, size.width);
    } else {
      _paintNoteBadge(canvas, botLabel, leftX, 2.0, size.width);
      _paintNoteBadge(canvas, topLabel, rightX, 2.0, size.width);
    }
  }

  @override
  bool shouldRepaint(covariant _InteractiveKeyZoneLinePainter old) =>
      old.timbreNumber != timbreNumber ||
      old.bottomKey != bottomKey ||
      old.topKey != topKey ||
      old.bottomSlope != bottomSlope ||
      old.topSlope != topSlope ||
      old.accent != accent;
}

class _MultiRangePianoPainter extends CustomPainter {
  final List<CombiTimbreConfig> timbres;
  final List<int> selectedIndices;

  const _MultiRangePianoPainter({
    required this.timbres,
    required this.selectedIndices,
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

    for (int i = 0; i < whiteKeys.length; i++) {
      final rect = Rect.fromLTWH(i * keyW, 0, keyW, size.height);
      canvas.drawRect(rect, whitePaint);
      canvas.drawRect(rect, borderPaint);
    }

    double xForNote(int note) => (note.clamp(0, 127) / 127.0) * size.width;
    final count = selectedIndices.length.clamp(1, 16);
    final bandTotalH = size.height * 0.42;
    final bandH = (bandTotalH / count).clamp(3.0, 16.0);
    final startY = size.height - bandTotalH - 2.0;

    for (int s = 0; s < selectedIndices.length; s++) {
      final idx = selectedIndices[s];
      final t = timbres[idx];
      final color = _kTimbreColors[idx % _kTimbreColors.length];
      final x0 = xForNote(t.keyBottom);
      final x1 = xForNote(t.keyTop).clamp(x0 + 4.0, size.width);
      final y0 = startY + (s * bandH).clamp(0.0, bandTotalH - bandH);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x0, y0, x1, y0 + (bandH - 1.0).clamp(2.5, bandH)),
          const Radius.circular(2),
        ),
        Paint()..color = color.withValues(alpha: 0.85),
      );
    }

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
  bool shouldRepaint(covariant _MultiRangePianoPainter old) => true;
}

class _Combi16KeyZoneLanesPainter extends CustomPainter {
  final List<CombiTimbreConfig> timbres;
  final Set<int> selectedIndices;

  const _Combi16KeyZoneLanesPainter({
    required this.timbres,
    required this.selectedIndices,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final laneH = size.height / 16.0;
    final gridPaint = Paint()
      ..color = const Color(0xFF1A2336)
      ..strokeWidth = 0.6;

    // Vertical octave guide lines (C1, C2, C3, C4, C5, C6, C7)
    for (final note in const [24, 36, 48, 60, 72, 84, 96]) {
      final x = (note / 127.0) * size.width;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }

    for (int i = 0; i < timbres.length && i < 16; i++) {
      final t = timbres[i];
      final y = i * laneH;
      final isSelected = selectedIndices.contains(i);
      final isOff = t.status == 'OFF';
      final baseColor = _kTimbreColors[i % _kTimbreColors.length];

      if (isSelected) {
        canvas.drawRect(
          Rect.fromLTWH(0, y, size.width, laneH),
          Paint()..color = baseColor.withValues(alpha: 0.16),
        );
      }

      final x0 = (t.keyBottom.clamp(0, 127) / 127.0) * size.width;
      final x1 = (t.keyTop.clamp(0, 127) / 127.0) * size.width;
      final barW = (x1 - x0).clamp(3.0, size.width);

      if (t.keyBottomSlope > 0) {
        final sLeft = ((t.keyBottom - t.keyBottomSlope).clamp(0, 127) / 127.0) * size.width;
        canvas.drawRect(
          Rect.fromLTRB(sLeft, y + 0.8, x0, y + laneH - 0.8),
          Paint()..color = baseColor.withValues(alpha: isOff ? 0.12 : 0.30),
        );
      }
      if (t.keyTopSlope > 0) {
        final sRight = ((t.keyTop + t.keyTopSlope).clamp(0, 127) / 127.0) * size.width;
        canvas.drawRect(
          Rect.fromLTRB(x1, y + 0.8, sRight, y + laneH - 0.8),
          Paint()..color = baseColor.withValues(alpha: isOff ? 0.12 : 0.30),
        );
      }

      final rect = Rect.fromLTWH(
        x0.clamp(0.0, (size.width - barW).clamp(0.0, size.width)),
        y + 0.7,
        barW,
        (laneH - 1.4).clamp(1.8, laneH),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(1.5)),
        Paint()
          ..color = isOff
              ? Colors.white24
              : (isSelected ? baseColor : baseColor.withValues(alpha: 0.65)),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _Combi16KeyZoneLanesPainter old) => true;
}

class _Combi16VelocityBarsPainter extends CustomPainter {
  final List<CombiTimbreConfig> timbres;
  final Set<int> selectedIndices;

  const _Combi16VelocityBarsPainter({
    required this.timbres,
    required this.selectedIndices,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final colW = size.width / 16.0;
    final guidePaint = Paint()
      ..color = const Color(0xFF1D273B)
      ..strokeWidth = 0.7;

    // Horizontal velocity guide lines (127, 96, 64, 32, 1)
    for (final frac in const [0.0, 0.25, 0.5, 0.75, 1.0]) {
      final y = frac * size.height;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), guidePaint);
    }

    for (int i = 0; i < timbres.length && i < 16; i++) {
      final t = timbres[i];
      final x = i * colW;
      final isSelected = selectedIndices.contains(i);
      final isOff = t.status == 'OFF';
      final color = _kTimbreColors[i % _kTimbreColors.length];

      // Background column slot
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x + 1.5, 0, (colW - 3.0).clamp(2.0, colW), size.height),
          const Radius.circular(2),
        ),
        Paint()..color = isSelected ? color.withValues(alpha: 0.16) : const Color(0xFF111827),
      );

      final topY = (1.0 - (t.velTop.clamp(1, 127) / 127.0)) * size.height;
      final botY = (1.0 - ((t.velBottom.clamp(1, 127) - 1) / 126.0)) * size.height;
      final barH = (botY - topY).clamp(4.0, size.height);

      final rect = Rect.fromLTWH(
        x + 2.0,
        topY.clamp(0.0, (size.height - barH).clamp(0.0, size.height)),
        (colW - 4.0).clamp(2.0, colW),
        barH,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(2)),
        Paint()
          ..color = isOff
              ? Colors.white24
              : (isSelected ? color : color.withValues(alpha: 0.65)),
      );

      // Teks value Velocity lebih besar & miring (-55 derajat) agar mudah dibaca & bisa diklik
      final velLabel = '${t.velBottom}-${t.velTop}';
      final tp = TextPainter(
        text: TextSpan(
          text: velLabel,
          style: TextStyle(
            fontSize: 9.5,
            fontStyle: FontStyle.italic,
            fontWeight: FontWeight.w900,
            color: isOff ? Colors.white54 : Colors.white,
            letterSpacing: -0.2,
            shadows: const [
              Shadow(color: Colors.black, blurRadius: 3.0, offset: Offset(0.7, 0.7)),
            ],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final cx = x + colW / 2;
      final cy = (rect.top + rect.bottom) / 2;
      canvas.save();
      canvas.translate(cx, cy.clamp(22.0, size.height - 22.0));
      canvas.rotate(-55 * math.pi / 180.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: tp.width + 6,
            height: tp.height + 3,
          ),
          const Radius.circular(3),
        ),
        Paint()..color = const Color(0xB8090D16),
      );
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _Combi16VelocityBarsPainter old) => true;
}

class _SingleRangePianoPainter extends CustomPainter {
  final int bottomKey;
  final int topKey;
  final Color accent;

  const _SingleRangePianoPainter({
    required this.bottomKey,
    required this.topKey,
    required this.accent,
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

    for (int i = 0; i < whiteKeys.length; i++) {
      final rect = Rect.fromLTWH(i * keyW, 0, keyW, size.height);
      canvas.drawRect(rect, whitePaint);
      canvas.drawRect(rect, borderPaint);
    }

    double xForNote(int note) => (note.clamp(0, 127) / 127.0) * size.width;
    final x0 = xForNote(bottomKey);
    final x1 = xForNote(topKey).clamp(x0 + 4.0, size.width);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(x0, size.height * 0.56, x1, size.height * 0.94),
        const Radius.circular(3),
      ),
      Paint()..color = accent.withValues(alpha: 0.85),
    );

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
  bool shouldRepaint(covariant _SingleRangePianoPainter old) =>
      old.bottomKey != bottomKey ||
      old.topKey != topKey ||
      old.accent != accent;
}

// =============================================================================
// MENU COMBI -> TAB D. DRUM TRACK
// =============================================================================

/// Tab `D. Drum Track` pada Menu Combi:
/// A. **Drum Pattern**: `Pattern No.` (`Select Drum Pattern` wide modal/grid `000 Off` .. `772 6/8 Groove [All]`),
///    `Shift` (`-24`..`+24`), `MIDI Out Ch` (`1G`, `2–16`, `Global Channel`, default `10`)
/// B. **Trigger**: `Mode` (`Start Immediately`, `Wait KBD Trigger`), toggle `Sync`, `Latch`
/// C. **Zone**: `Keyboard` (`Bottom`, `Top`), `Velocity` (`Bottom`, `Top`)
/// D. **Grafik Piano (`Key Zone` & `Velocity`)**: visual real-time khusus Drum Track.
class CombiDrumTrackTab extends StatelessWidget {
  final Kross2EditorState editor;

  const CombiDrumTrackTab({super.key, required this.editor});

  static List<PickerGridItem<int>> _buildDrumPatternItems(VoiceDatabaseRepository db) {
    final List<PickerGridItem<int>> raw;
    if (db.drumPatterns.isNotEmpty) {
      raw = db.drumPatterns
          .map((d) => PickerGridItem<int>(
                value: d.number,
                code: d.code,
                title: d.number == 0 ? 'Off' : d.name,
                category: d.number == 0 ? 'Off' : d.category,
              ))
          .toList();
    } else {
      // Fallback deterministik 773 entri (001 Pop & Ballad 1 [All] .. 772 6/8 Groove [All] + 000 Off di akhir)
      raw = List.generate(773, (n) {
        final code = n.toString().padLeft(3, '0');
        if (n == 0) {
          return const PickerGridItem<int>(
            value: 0,
            code: '000',
            title: 'Off',
            category: 'Off',
          );
        }
        if (n == 1) {
          return const PickerGridItem<int>(
            value: 1,
            code: '001',
            title: 'Pop & Ballad 1 [All]',
            category: 'Pop & Ballad',
          );
        }
        if (n == 2) {
          return const PickerGridItem<int>(
            value: 2,
            code: '002',
            title: 'Pop & Ballad 2 [All]',
            category: 'Pop & Ballad',
          );
        }
        if (n == 772) {
          return const PickerGridItem<int>(
            value: 772,
            code: '772',
            title: '6/8 Groove [All]',
            category: 'Groove',
          );
        }
        return PickerGridItem<int>(
          value: n,
          code: code,
          title: 'Drum Pattern $code [All]',
          category: 'Preset',
        );
      });
    }
    // Pindahkan `000 Off` ke bagian paling akhir daftar
    final nonOff = raw.where((it) => it.value != 0).toList();
    final offItems = raw.where((it) => it.value == 0).toList();
    return [...nonOff, ...offItems];
  }

  static List<String> _buildDrumPatternCategories(List<PickerGridItem<int>> items) {
    final ordered = <String>['All'];
    for (final it in items) {
      final cat = it.category.trim();
      if (cat.isEmpty) continue;
      final upper = cat.toUpperCase();
      if (upper == 'ALL' || upper == 'OFF') continue;
      if (!ordered.any((c) => c.toUpperCase() == upper)) {
        ordered.add(cat);
      }
    }
    // Tab khusus `Off` selalu diletakkan di tab paling akhir
    ordered.add('Off');
    return ordered;
  }

  Future<void> _openDrumPatternPicker(BuildContext context) async {
    final db = context.read<VoiceDatabaseRepository>();
    final items = _buildDrumPatternItems(db);
    final categories = _buildDrumPatternCategories(items);
    await showMultiColumnPicker<int>(
      context: context,
      title: 'Select Drum Pattern',
      selectedValue: editor.combiDrumTrack.patternNo,
      categories: categories,
      items: items,
      onSelectLive: (picked) {
        final match = items.firstWhere((it) => it.value == picked, orElse: () => items.first);
        editor.updateCombiDrumTrack(
          patternNo: match.value,
          patternName: match.value == 0 ? '000 Off' : '${match.code} ${match.title}',
        );
      },
    );
  }

  static String _fmtSignedShift(double v) {
    final r = v.round();
    return r > 0 ? '+$r' : '$r';
  }

  @override
  Widget build(BuildContext context) {
    final dt = editor.combiDrumTrack;

    // A. Drum Pattern Panel
    final patternPanel = CollapsiblePanel(
      key: const ValueKey('combi_drum_pattern_panel'),
      panelId: 'combi_drum_pattern',
      title: 'Drum Pattern',
      icon: Icons.album,
      accentColor: const Color(0xFFFFC107),
      headerTrailing: FilterChip(
        key: const ValueKey('combi_drum_enable_chip'),
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        selected: dt.enabled,
        selectedColor: const Color(0xFFFFC107),
        backgroundColor: const Color(0xFF1A2233),
        label: Text(
          dt.enabled ? 'RUN: ON' : 'RUN: OFF',
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w900,
            color: dt.enabled ? Colors.black : Colors.white70,
          ),
        ),
        onSelected: (v) => editor.updateCombiDrumTrack(enabled: v),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Pattern No. (000 Off – 772 6/8 Groove [All])',
            style: TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          InkWell(
            key: const ValueKey('combi_drum_pattern_btn'),
            borderRadius: BorderRadius.circular(8),
            onTap: () => _openDrumPatternPicker(context),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFF0A0E16),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFFFC107).withValues(alpha: 0.85)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFC107).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      dt.patternNo.toString().padLeft(3, '0'),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: Color(0xFFFFC107),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      () {
                        final codePrefix = '${dt.patternNo.toString().padLeft(3, '0')} ';
                        return dt.patternName.startsWith(codePrefix)
                            ? dt.patternName.substring(codePrefix.length)
                            : dt.patternName;
                      }(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.grid_view_rounded, size: 17, color: Color(0xFFFFC107)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Shift (-24..+24)
              RotaryKnob(
                key: const ValueKey('combi_drum_shift_knob'),
                label: 'Shift',
                min: -24,
                max: 24,
                defaultValue: 0,
                markerValue: 0,
                size: 50,
                accentColor: const Color(0xFFFFC107),
                value: dt.shift.toDouble(),
                valueFormatter: _fmtSignedShift,
                onChanged: (v) => editor.updateCombiDrumTrack(shift: v.round()),
              ),
              // MIDI Out Ch (1G, 2-16, Global Channel; default 10)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'MIDI Out Ch',
                    style: TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0E16),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF28354E)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        key: const ValueKey('combi_drum_midi_out_ch_dropdown'),
                        isDense: true,
                        dropdownColor: const Color(0xFF151D2C),
                        value: CombiDrumTrackConfig.midiOutChannelOptions.contains(dt.midiOutCh)
                            ? dt.midiOutCh
                            : '10',
                        items: CombiDrumTrackConfig.midiOutChannelOptions
                            .map((ch) => DropdownMenuItem<String>(
                                  value: ch,
                                  child: Text(
                                    ch,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF00E5FF),
                                    ),
                                  ),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) editor.updateCombiDrumTrack(midiOutCh: v);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );

    // B. Trigger Panel (Mode + Sync / Latch)
    final triggerPanel = CollapsiblePanel(
      key: const ValueKey('combi_drum_trigger_panel'),
      panelId: 'combi_drum_trigger',
      title: 'Trigger',
      icon: Icons.flash_on,
      accentColor: const Color(0xFF00E5FF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Mode',
            style: TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: CombiDrumTrackConfig.triggerModeOptions.map((mode) {
              final active = dt.triggerMode == mode;
              return ChoiceChip(
                key: ValueKey('combi_drum_mode_${mode.replaceAll(' ', '_')}'),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                selected: active,
                selectedColor: const Color(0xFF00E5FF),
                backgroundColor: const Color(0xFF141B29),
                label: Text(
                  mode,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: active ? Colors.black : Colors.white70,
                  ),
                ),
                onSelected: (_) => editor.updateCombiDrumTrack(triggerMode: mode),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          const Text(
            'Toggle',
            style: TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilterChip(
                key: const ValueKey('combi_drum_sync_toggle'),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                selected: dt.sync,
                selectedColor: const Color(0xFF00E676),
                backgroundColor: const Color(0xFF141B29),
                label: Text(
                  'Sync',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: dt.sync ? Colors.black : Colors.white70,
                  ),
                ),
                onSelected: (v) => editor.updateCombiDrumTrack(sync: v),
              ),
              FilterChip(
                key: const ValueKey('combi_drum_latch_toggle'),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                selected: dt.latch,
                selectedColor: const Color(0xFFFFC107),
                backgroundColor: const Color(0xFF141B29),
                label: Text(
                  'Latch',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: dt.latch ? Colors.black : Colors.white70,
                  ),
                ),
                onSelected: (v) => editor.updateCombiDrumTrack(latch: v),
              ),
            ],
          ),
        ],
      ),
    );

    // C. Zone Panel (Keyboard Bottom/Top & Velocity Bottom/Top)
    final zonePanel = CollapsiblePanel(
      key: const ValueKey('combi_drum_zone_panel'),
      panelId: 'combi_drum_zone',
      title: 'Zone (Keyboard & Velocity)',
      icon: Icons.tune,
      accentColor: const Color(0xFF00E676),
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF0C1018),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Keyboard',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF00E5FF),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    RotaryKnob(
                      key: const ValueKey('combi_drum_kbd_bottom'),
                      label: 'Bottom',
                      min: 0,
                      max: 127,
                      defaultValue: 0,
                      size: 48,
                      accentColor: const Color(0xFF00E5FF),
                      value: dt.keyboardBottom.toDouble(),
                      valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()),
                      onChanged: (v) => editor.updateCombiDrumTrack(keyboardBottom: v.round()),
                    ),
                    RotaryKnob(
                      key: const ValueKey('combi_drum_kbd_top'),
                      label: 'Top',
                      min: 0,
                      max: 127,
                      defaultValue: 127,
                      size: 48,
                      accentColor: const Color(0xFF00E5FF),
                      value: dt.keyboardTop.toDouble(),
                      valueFormatter: (v) => Kross2Protocol.noteNumberToName(v.round()),
                      onChanged: (v) => editor.updateCombiDrumTrack(keyboardTop: v.round()),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF0C1018),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFFFC107).withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Velocity',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFFFC107),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    RotaryKnob(
                      key: const ValueKey('combi_drum_vel_bottom'),
                      label: 'Bottom',
                      min: 1,
                      max: 127,
                      defaultValue: 1,
                      size: 48,
                      accentColor: const Color(0xFFFFC107),
                      value: dt.velocityBottom.toDouble(),
                      onChanged: (v) => editor.updateCombiDrumTrack(velocityBottom: v.round()),
                    ),
                    RotaryKnob(
                      key: const ValueKey('combi_drum_vel_top'),
                      label: 'Top',
                      min: 1,
                      max: 127,
                      defaultValue: 127,
                      size: 48,
                      accentColor: const Color(0xFFFFC107),
                      value: dt.velocityTop.toDouble(),
                      onChanged: (v) => editor.updateCombiDrumTrack(velocityTop: v.round()),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );

    // D. Grafik Piano (Key Zone & Velocity) Khusus Drum Track
    final pianoPanel = _DrumTrackPianoZonePanel(config: dt);

    return ListView(
      key: const ValueKey('combi_drum_track_listview'),
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 12),
      children: [
        LayoutBuilder(
          builder: (_, box) {
            if (box.maxWidth >= 780) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: patternPanel),
                  const SizedBox(width: 8),
                  Expanded(flex: 5, child: triggerPanel),
                ],
              );
            }
            return Column(
              children: [
                patternPanel,
                triggerPanel,
              ],
            );
          },
        ),
        zonePanel,
        pianoPanel,
      ],
    );
  }
}

class _DrumTrackPianoZonePanel extends StatelessWidget {
  final CombiDrumTrackConfig config;

  const _DrumTrackPianoZonePanel({required this.config});

  @override
  Widget build(BuildContext context) {
    final bNote = Kross2Protocol.noteNumberToName(config.keyboardBottom);
    final tNote = Kross2Protocol.noteNumberToName(config.keyboardTop);

    return CollapsiblePanel(
      key: const ValueKey('combi_drum_piano_panel'),
      panelId: 'combi_drum_piano_zone',
      title: 'Grafik Piano (Key Zone & Velocity · Drum Track)',
      icon: Icons.piano,
      accentColor: const Color(0xFFFFC107),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Key Zone Range Bar
          Row(
            children: [
              const Text(
                'Key Zone',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF)),
              ),
              const Spacer(),
              Text(
                '$bNote – $tNote',
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF00E5FF)),
              ),
            ],
          ),
          const SizedBox(height: 3),
          _HorizontalRangeStrip(
            minValue: 0,
            maxValue: 127,
            bottom: config.keyboardBottom,
            top: config.keyboardTop,
            accent: const Color(0xFF00E5FF),
          ),
          const SizedBox(height: 6),

          // Visual Piano Keyboard C-1..G9
          SizedBox(
            height: 60,
            width: double.infinity,
            child: CustomPaint(
              key: const ValueKey('combi_drum_piano_painter'),
              painter: _SingleRangePianoPainter(
                bottomKey: config.keyboardBottom,
                topKey: config.keyboardTop,
                accent: const Color(0xFF00E5FF),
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
          const SizedBox(height: 10),

          // Velocity Zone Range Indicator (1..127)
          Row(
            children: [
              const Text(
                'Velocity',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Color(0xFFFFC107)),
              ),
              const Spacer(),
              Text(
                '${config.velocityBottom.toString().padLeft(3, '0')} – ${config.velocityTop.toString().padLeft(3, '0')}',
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFFFFC107)),
              ),
            ],
          ),
          const SizedBox(height: 3),
          _HorizontalRangeStrip(
            minValue: 1,
            maxValue: 127,
            bottom: config.velocityBottom,
            top: config.velocityTop,
            accent: const Color(0xFFFFC107),
          ),
          const SizedBox(height: 3),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('1', style: TextStyle(fontSize: 8.5, color: Colors.white54)),
              Text('32', style: TextStyle(fontSize: 8.5, color: Colors.white54)),
              Text('64', style: TextStyle(fontSize: 8.5, color: Colors.white54)),
              Text('96', style: TextStyle(fontSize: 8.5, color: Colors.white54)),
              Text('127', style: TextStyle(fontSize: 8.5, color: Colors.white54)),
            ],
          ),
        ],
      ),
    );
  }
}

class _HorizontalRangeStrip extends StatelessWidget {
  final int minValue;
  final int maxValue;
  final int bottom;
  final int top;
  final Color accent;

  const _HorizontalRangeStrip({
    required this.minValue,
    required this.maxValue,
    required this.bottom,
    required this.top,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final span = (maxValue - minValue).clamp(1, 1000);
    return LayoutBuilder(
      builder: (_, box) {
        final w = box.maxWidth;
        final left = ((bottom.clamp(minValue, maxValue) - minValue) / span) * w;
        final right = ((top.clamp(minValue, maxValue) - minValue) / span) * w;
        final barW = (right - left).clamp(8.0, w);
        return Container(
          height: 11,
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
    );
  }
}

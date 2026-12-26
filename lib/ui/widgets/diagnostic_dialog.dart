import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/diagnostics/kross2_diagnostic_service.dart';
import '../../core/kross2/kross2_effects_catalog.dart';
import '../../core/midi/kross2_midi_service.dart';
import '../../state/kross2_editor_state.dart';
import 'multi_column_picker.dart';
import 'wide_grid_picker_dialog.dart';

/// Diagnostic Console & Bug Report Popup dengan 4 Tab:
/// - Tab 1: Live MIDI/SysEx Monitor (TX/RX) + filter All / TX Only / RX Only / SysEx Only + Clear
/// - Tab 2: SysEx/CC Learn Mode (rekam pemetaan parameter langsung dari RX Korg KROSS 2 + Export Markdown/JSON)
/// - Tab 3: Error & Exception Logs
/// - Tab 4: Hardware Audit & Export Report (Run Hardware Check, Copy Report, Save Report to File)
/// Dilengkapi tombol `Pin / Float` dan `Split` agar pengguna tetap bisa mengoperasikan aplikasi utama.
class DiagnosticDialog extends StatefulWidget {
  final int initialTabIndex;

  const DiagnosticDialog({super.key, this.initialTabIndex = 0});

  @override
  State<DiagnosticDialog> createState() => _DiagnosticDialogState();
}

class _DiagnosticDialogState extends State<DiagnosticDialog> {
  late int _currentTabIndex;
  bool _transferringToOverlay = false;

  @override
  void initState() {
    super.initState();
    _currentTabIndex = widget.initialTabIndex.clamp(0, 3);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Kross2DiagnosticService.instance.clearUnreadAlert();
    });
  }

  @override
  void dispose() {
    if (!_transferringToOverlay && !Kross2DiagnosticService.instance.isOverlayOpen) {
      Kross2DiagnosticService.instance.stopLearnListening();
    }
    super.dispose();
  }

  void _pinToFloat(Kross2DiagnosticService diag) {
    _transferringToOverlay = true;
    diag.pinAsFloating(tabIndex: _currentTabIndex);
    Navigator.of(context).pop();
  }

  void _pinToSplit(Kross2DiagnosticService diag) {
    _transferringToOverlay = true;
    diag.pinAsDockedRight(tabIndex: _currentTabIndex);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final diag = context.watch<Kross2DiagnosticService>();
    final midi = context.watch<Kross2MidiService>();
    final screen = MediaQuery.of(context).size;
    final isWide = screen.width >= 760;
    final dialogW = (screen.width * 0.94).clamp(360.0, 1080.0);
    final dialogH = (screen.height * 0.86).clamp(440.0, 740.0);

    return Dialog(
      backgroundColor: const Color(0xFF0E131F),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: diag.isLearnListening
              ? const Color(0xFFFF5252)
              : (diag.errorLogs.isNotEmpty ? const Color(0xFFFF5252) : const Color(0xFF00E5FF)),
          width: diag.isLearnListening ? 1.8 : 1.2,
        ),
      ),
      child: SizedBox(
        width: dialogW,
        height: dialogH,
        child: Column(
          children: [
            // Header dengan tombol Pin / Float & Split
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 10, 4),
              child: Row(
                children: [
                  Icon(
                    diag.isLearnListening ? Icons.sensors : Icons.bug_report,
                    color: (diag.isLearnListening || diag.errorLogs.isNotEmpty)
                        ? const Color(0xFFFF5252)
                        : const Color(0xFF00E5FF),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'KROSS 2 Diagnostic Console & Bug Reporter',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                        ),
                        Text(
                          'MIDI: ${midi.isConnected ? midi.connectedDevice!.name : "OFFLINE"} · TX:${midi.txCount} RX:${midi.rxCount} · Learn:${diag.learnCapturedCount}/${diag.learnRows.length} · Errors:${diag.errorLogs.length}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10.5, color: Colors.white60),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Tooltip(
                    message: isWide
                        ? 'Pin sebagai Floating Overlay di atas aplikasi utama (bisa digeser & resize)'
                        : 'Pin sebagai Compact Mini-Bar melayang di atas aplikasi utama',
                    child: FilledButton.tonalIcon(
                      key: const ValueKey('diag_pin_float_btn'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: const Color(0xFF132A3A),
                        foregroundColor: const Color(0xFF00E5FF),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      ),
                      onPressed: () => _pinToFloat(diag),
                      icon: const Icon(Icons.picture_in_picture_alt, size: 15),
                      label: const Text('Pin / Float', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                    ),
                  ),
                  if (isWide) ...[
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'Tampilkan sebagai Side Panel (Split View) di samping aplikasi utama',
                      child: OutlinedButton.icon(
                        key: const ValueKey('diag_pin_split_btn'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          foregroundColor: const Color(0xFFFFC107),
                          side: BorderSide(color: const Color(0xFFFFC107).withValues(alpha: 0.65)),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        onPressed: () => _pinToSplit(diag),
                        icon: const Icon(Icons.vertical_split, size: 15),
                        label: const Text('Split', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: DiagnosticConsoleBody(
                initialTabIndex: _currentTabIndex,
                onTabChanged: (idx) {
                  _currentTabIndex = idx;
                  diag.setOverlayTabIndex(idx);
                },
              ),
            ),
            // Footer dengan tombol BACK di kiri
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFF0A0D16),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back, size: 15),
                    label: const Text('BACK', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                  const Spacer(),
                  Text(
                    'Buffer: ${diag.midiLogs.length}/${Kross2DiagnosticService.maxMidiBuffer} MIDI · ${diag.errorLogs.length} Err',
                    style: const TextStyle(fontSize: 10.5, color: Colors.white54),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Konten 4-Tab Konsol Diagnostik & Learn Mode yang digunakan bersama (single shared service)
/// oleh [DiagnosticDialog] penuh, Side Panel (Split), maupun Floating Overlay.
class DiagnosticConsoleBody extends StatefulWidget {
  final int initialTabIndex;
  final ValueChanged<int>? onTabChanged;
  final bool compact;

  const DiagnosticConsoleBody({
    super.key,
    this.initialTabIndex = 0,
    this.onTabChanged,
    this.compact = false,
  });

  @override
  State<DiagnosticConsoleBody> createState() => _DiagnosticConsoleBodyState();
}

class _DiagnosticConsoleBodyState extends State<DiagnosticConsoleBody>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String _filter = 'ALL'; // ALL, TX, RX, SYSEX
  String? _savedPath;
  String? _learnSavedPath;
  String _selectedLearnSlot = 'IFX1';
  final TextEditingController _learnParamController = TextEditingController();
  final TextEditingController _learnContextController = TextEditingController();

  static const List<String> _learnSlotOptions = [
    'IFX1',
    'IFX2',
    'IFX3',
    'IFX4',
    'IFX5',
    'MFX1',
    'MFX2',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 4,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 3),
    );
    _tabController.addListener(_handleTabSwitch);
    _learnContextController.text = Kross2DiagnosticService.instance.learnContextTitle;
  }

  void _handleTabSwitch() {
    if (_tabController.indexIsChanging) return;
    widget.onTabChanged?.call(_tabController.index);
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabSwitch);
    _tabController.dispose();
    _learnParamController.dispose();
    _learnContextController.dispose();
    super.dispose();
  }

  Map<String, dynamic> _captureEditorSnapshot(Kross2EditorState editor) {
    return {
      'Mode': editor.mode,
      'Active Page': editor.activePage.label,
      'Patch': '${editor.patchNumber} — ${editor.patchName}',
      'Category': '${editor.selectedCategory} / ${editor.selectedSubCategory}',
      'Tempo BPM': editor.tempoBpm.toStringAsFixed(2),
      'Active TX Channel': 'Ch ${editor.activeTxChannel + 1}',
      'ARP': editor.arpOn ? 'ON (${editor.arpPattern})' : 'OFF',
      'Drum Track': editor.drumTrackOn ? 'ON (${editor.drumPatternName})' : 'OFF',
      'SW1': '${editor.sw1On ? "ON" : "OFF"} (${editor.sw1Assign})',
      'SW2': '${editor.sw2On ? "ON" : "OFF"} (${editor.sw2Assign})',
      'Auto Sustain': editor.autoSustainOn
          ? 'ON (Smart=${editor.smartSustainOn}, Sisa=${editor.autoSustainRemainingSec}s)'
          : 'OFF',
      'Zoom Scale': '${(editor.zoomScale * 100).round()}%',
    };
  }

  @override
  Widget build(BuildContext context) {
    final diag = context.watch<Kross2DiagnosticService>();
    final midi = context.watch<Kross2MidiService>();
    final editor = context.watch<Kross2EditorState>();
    final screen = MediaQuery.of(context).size;

    return Column(
      children: [
        TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          indicatorColor: const Color(0xFF00E5FF),
          labelPadding: EdgeInsets.symmetric(horizontal: widget.compact ? 10 : 14),
          labelStyle: TextStyle(
            fontSize: widget.compact ? 10.5 : 11.5,
            fontWeight: FontWeight.w800,
          ),
          tabs: [
            const Tab(text: '1. Live MIDI/SysEx'),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (diag.isLearnListening) ...[
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: const BoxDecoration(
                        color: Color(0xFFFF5252),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                  const Text('2. SysEx/CC Learn'),
                ],
              ),
            ),
            const Tab(text: '3. Error Logs'),
            const Tab(text: '4. Audit & Export'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildMidiMonitorTab(diag),
              _buildLearnModeTab(context, diag, editor),
              _buildErrorLogsTab(diag),
              _buildAuditExportTab(context, diag, midi, editor, screen),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMidiMonitorTab(Kross2DiagnosticService diag) {
    final filtered = diag.midiLogs.where((r) {
      return switch (_filter) {
        'TX' => r.direction == MidiLogDirection.tx,
        'RX' => r.direction == MidiLogDirection.rx,
        'SYSEX' => r.isSysEx,
        _ => true,
      };
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final item in const [
                      ('ALL', 'All'),
                      ('TX', 'TX Only'),
                      ('RX', 'RX Only'),
                      ('SYSEX', 'SysEx Only'),
                    ])
                      ChoiceChip(
                        label: Text(item.$2, style: const TextStyle(fontSize: 10.5)),
                        selected: _filter == item.$1,
                        selectedColor: const Color(0xFF00E5FF),
                        labelStyle: TextStyle(
                          color: _filter == item.$1 ? Colors.black : Colors.white70,
                          fontWeight: FontWeight.bold,
                        ),
                        visualDensity: VisualDensity.compact,
                        onSelected: (_) => setState(() => _filter = item.$1),
                      ),
                  ],
                ),
              ),
              OutlinedButton.icon(
                onPressed: diag.clearMidiLogs,
                icon: const Icon(Icons.delete_sweep, size: 15),
                label: const Text('Clear', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: filtered.isEmpty
              ? const Center(
                  child: Text(
                    'Belum ada lalu lintas MIDI/SysEx sesuai filter.',
                    style: TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(10),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 4),
                  itemBuilder: (_, idx) {
                    final r = filtered[idx];
                    final isTx = r.direction == MidiLogDirection.tx;
                    final badgeColor = r.isError
                        ? const Color(0xFFFF5252)
                        : (isTx ? const Color(0xFF00E5FF) : const Color(0xFFFFC107));
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                      decoration: BoxDecoration(
                        color: const Color(0xFF141A28),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: r.isError ? const Color(0xFFFF5252) : const Color(0xFF23304A),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                r.formattedTime,
                                style: const TextStyle(fontFamily: 'monospace', fontSize: 9.5, color: Colors.white54),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: badgeColor,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  isTx ? 'TX' : 'RX',
                                  style: const TextStyle(color: Colors.black, fontSize: 9, fontWeight: FontWeight.w900),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '${r.summary}${r.note != null ? " [${r.note}]" : ""}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: r.isError ? const Color(0xFFFF8A80) : Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            r.hex,
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 10,
                              color: Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildLearnModeTab(
    BuildContext context,
    Kross2DiagnosticService diag,
    Kross2EditorState editor,
  ) {
    final isMfxSlot = _selectedLearnSlot.startsWith('MFX');
    final slotIdx = int.parse(_selectedLearnSlot.substring(3)) - 1;
    final currentSlot = isMfxSlot ? editor.mfxSlots[slotIdx] : editor.ifxSlots[slotIdx];
    final currentEntry = Kross2Catalog.effectById(currentSlot.effectTypeId);
    final activeRow = diag.activeLearnRowId == null
        ? null
        : diag.learnRows.cast<LearnCaptureRow?>().firstWhere(
              (r) => r?.id == diag.activeLearnRowId,
              orElse: () => null,
            );

    void addCustomParam({required bool startLearn}) {
      final rawName = _learnParamController.text.trim();
      final paramName = rawName.isEmpty ? 'Param #${diag.learnRows.length}' : rawName;
      final prefix = _learnContextController.text.trim();
      if (prefix.isNotEmpty) {
        diag.setLearnContextTitle(prefix);
      }
      diag.addLearnRow(
        paramName: paramName,
        sectionPrefix: prefix.isEmpty ? diag.learnContextTitle : prefix,
        startListening: startLearn,
      );
      _learnParamController.clear();
    }

    return Column(
      children: [
        // Baris 1: Muat daftar berurutan dari efek aktif / pilih efek / preset routing
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141A28),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF28354E)),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedLearnSlot,
                        isDense: true,
                        dropdownColor: const Color(0xFF151D2C),
                        items: _learnSlotOptions
                            .map((s) => DropdownMenuItem(
                                  value: s,
                                  child: Text(s, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                                ))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _selectedLearnSlot = v);
                        },
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                    icon: const Icon(Icons.playlist_play, size: 16),
                    label: Text(
                      'Muat $_selectedLearnSlot (${currentEntry.code})',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                    ),
                    onPressed: () {
                      diag.loadEffectLearnQueue(
                        slotName: _selectedLearnSlot,
                        isMfx: isMfxSlot,
                        slotIndex: slotIdx,
                        effectTypeId: currentSlot.effectTypeId,
                      );
                      _learnContextController.text = diag.learnContextTitle;
                    },
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                    icon: const Icon(Icons.grid_view_rounded, size: 14),
                    label: const Text('Pilih Efek...', style: TextStyle(fontSize: 11)),
                    onPressed: () async {
                      final pickedId = await showWideEffectPickerDialog(
                        context: context,
                        slotLabel: _selectedLearnSlot,
                        selectedEffectId: currentSlot.effectTypeId,
                        isMfx: isMfxSlot,
                        allowDoubleSize: isMfxSlot ? slotIdx == 0 : slotIdx < 4,
                        accentColor: const Color(0xFF00E5FF),
                      );
                      if (pickedId != null) {
                        diag.loadEffectLearnQueue(
                          slotName: _selectedLearnSlot,
                          isMfx: isMfxSlot,
                          slotIndex: slotIdx,
                          effectTypeId: pickedId,
                        );
                        _learnContextController.text = diag.learnContextTitle;
                      }
                    },
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('learn_preset_modal_btn'),
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: const Color(0xFFFFC107),
                      side: BorderSide(color: const Color(0xFFFFC107).withValues(alpha: 0.65)),
                    ),
                    icon: const Icon(Icons.menu_book_rounded, size: 14),
                    label: const Text('Konteks / Menu (Preset)...', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                    onPressed: () async {
                      final picked = await showMultiColumnPicker<String>(
                        context: context,
                        title: 'Pilih Konteks / Menu Learn (PROG · COMBI · ARP · AUDIO/CTRL · IFX/MFX · GLOBAL)',
                        categories: Kross2DiagnosticService.learnPresetCategories,
                        items: Kross2DiagnosticService.learnPresetCatalog
                            .map((p) => PickerGridItem<String>(
                                  value: p.id,
                                  code: p.code,
                                  title: p.title,
                                  category: p.category,
                                  badge: p.badge,
                                ))
                            .toList(),
                        onSelectLive: (presetId) {
                          diag.loadRoutingLearnPreset(presetId);
                          _learnContextController.text = diag.learnContextTitle;
                        },
                      );
                      if (picked != null) {
                        diag.loadRoutingLearnPreset(picked);
                        _learnContextController.text = diag.learnContextTitle;
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 6),
              // Baris 2: Input target parameter manual + Tambah & LEARN (responsif anti-overflow)
              LayoutBuilder(
                builder: (_, box) {
                  final wide = box.maxWidth >= 620;
                  final contextField = SizedBox(
                    width: wide ? 220 : box.maxWidth,
                    child: TextField(
                      controller: _learnContextController,
                      style: const TextStyle(fontSize: 11.5),
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Konteks / Menu (Prefix)',
                        labelStyle: TextStyle(fontSize: 10.5),
                        contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        border: OutlineInputBorder(),
                      ),
                      onChanged: diag.setLearnContextTitle,
                    ),
                  );
                  final paramField = TextField(
                    controller: _learnParamController,
                    style: const TextStyle(fontSize: 11.5),
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Nama Parameter Target (mis. FX Control Trim / Ratio)',
                      labelStyle: TextStyle(fontSize: 10.5),
                      contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => addCustomParam(startLearn: true),
                  );
                  final addBtn = OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                    icon: const Icon(Icons.add, size: 15),
                    label: const Text('Tambah', style: TextStyle(fontSize: 11)),
                    onPressed: () => addCustomParam(startLearn: false),
                  );
                  final addLearnBtn = FilledButton.icon(
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: const Color(0xFFFF5252),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.sensors, size: 15),
                    label: const Text('+ LEARN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                    onPressed: () => addCustomParam(startLearn: true),
                  );
                  if (wide) {
                    return Row(
                      children: [
                        contextField,
                        const SizedBox(width: 8),
                        Expanded(child: paramField),
                        const SizedBox(width: 6),
                        addBtn,
                        const SizedBox(width: 6),
                        addLearnBtn,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      contextField,
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(child: paramField),
                          const SizedBox(width: 6),
                          addBtn,
                          const SizedBox(width: 6),
                          addLearnBtn,
                        ],
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 6),
              // Baris 3: Status Listening + Auto-Next + Output Cepat (Copy Markdown Prompt / Export JSON / Clear)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: diag.isLearnListening ? const Color(0xFF2B1118) : const Color(0xFF141A28),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: diag.isLearnListening ? const Color(0xFFFF5252) : const Color(0xFF26334D),
                    width: diag.isLearnListening ? 1.4 : 1.0,
                  ),
                ),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          diag.isLearnListening ? Icons.radio_button_checked : Icons.hearing,
                          size: 16,
                          color: diag.isLearnListening ? const Color(0xFFFF5252) : const Color(0xFF00E5FF),
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            activeRow != null
                                ? 'LISTENING RX -> "${activeRow.paramName}" (ubah di Kross 2)'
                                : 'Terekam: ${diag.learnCapturedCount}/${diag.learnRows.length} parameter',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: diag.isLearnListening ? const Color(0xFFFF8A80) : Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        FilterChip(
                          visualDensity: VisualDensity.compact,
                          selected: diag.learnAutoNext,
                          selectedColor: const Color(0xFF00E5FF),
                          label: Text(
                            'Auto-Next',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: diag.learnAutoNext ? Colors.black : Colors.white70,
                            ),
                          ),
                          onSelected: diag.setLearnAutoNext,
                        ),
                        if (diag.isLearnListening)
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              backgroundColor: const Color(0xFF4A1822),
                              foregroundColor: const Color(0xFFFF8A80),
                            ),
                            icon: const Icon(Icons.stop, size: 14),
                            label: const Text('Stop', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900)),
                            onPressed: diag.stopLearnListening,
                          )
                        else if (diag.learnRows.isNotEmpty)
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                            icon: const Icon(Icons.play_arrow, size: 14),
                            label: const Text('Start Learn', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                            onPressed: diag.startLearnNextUncaptured,
                          ),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            backgroundColor: const Color(0xFF00E5FF),
                            foregroundColor: Colors.black,
                          ),
                          icon: const Icon(Icons.copy_all, size: 14),
                          label: const Text('Copy Markdown Prompt', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900)),
                          onPressed: diag.learnCapturedCount == 0
                              ? null
                              : () async {
                                  final md = diag.generateLearnMarkdownPrompt();
                                  await Clipboard.setData(ClipboardData(text: md));
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Markdown Prompt (${diag.learnCapturedCount} param) disalin — siap tempel ke Antigravity!',
                                      ),
                                    ),
                                  );
                                },
                        ),
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            backgroundColor: const Color(0xFF2B2410),
                            foregroundColor: const Color(0xFFFFC107),
                          ),
                          icon: const Icon(Icons.data_object, size: 14),
                          label: const Text('Export JSON', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                          onPressed: diag.learnRows.isEmpty
                              ? null
                              : () async {
                                  final jsonText = diag.generateLearnJson();
                                  await Clipboard.setData(ClipboardData(text: jsonText));
                                  String? path;
                                  try {
                                    path = await diag.saveLearnJsonToFile();
                                    if (mounted) setState(() => _learnSavedPath = path);
                                  } catch (e, st) {
                                    diag.logError(source: 'ExportLearnJson', error: e, stackTrace: st);
                                  }
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        path != null
                                            ? 'JSON disalin & disimpan: $path'
                                            : 'JSON hasil Learn disalin ke clipboard!',
                                      ),
                                    ),
                                  );
                                },
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
                          icon: const Icon(Icons.delete_sweep, size: 14),
                          label: const Text('Clear', style: TextStyle(fontSize: 10.5)),
                          onPressed: diag.learnRows.isEmpty
                              ? null
                              : () {
                                  diag.clearAllLearnRows();
                                  setState(() => _learnSavedPath = null);
                                },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_learnSavedPath != null) ...[
                const SizedBox(height: 4),
                Text(
                  'JSON tersimpan: $_learnSavedPath',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, color: Color(0xFF00E676), fontWeight: FontWeight.w700),
                ),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        // Tabel Ringkas Hasil Capture per Parameter
        Expanded(
          child: diag.learnRows.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Belum ada baris target Learn.\n'
                      'Klik "Muat IFX1 (...)" / "Pilih Efek..." untuk memuat daftar parameter berurutan (mis. S03: Stereo Limiter), '
                      'atau ketik nama parameter di atas lalu klik "+ LEARN".',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(10),
                  itemCount: diag.learnRows.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 5),
                  itemBuilder: (_, idx) {
                    final row = diag.learnRows[idx];
                    final isListening = diag.activeLearnRowId == row.id;
                    final cap = row.captured;
                    return Container(
                      key: ValueKey('learn_row_${row.id}'),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: isListening
                            ? const Color(0xFF2A1219)
                            : (cap != null ? const Color(0xFF101D1E) : const Color(0xFF141A28)),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isListening
                              ? const Color(0xFFFF5252)
                              : (cap != null ? const Color(0xFF00E676).withValues(alpha: 0.55) : const Color(0xFF23304A)),
                          width: isListening ? 1.5 : 1.0,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 26,
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0A0D16),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  (idx + 1).toString().padLeft(2, '0'),
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white60,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 3,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      row.paramName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white),
                                    ),
                                    if (row.sectionPrefix.isNotEmpty)
                                      Text(
                                        row.sectionPrefix,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 9.5, color: Colors.white54),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Tombol Toggle LEARN per Baris (menyala saat listening aktif)
                              FilledButton.icon(
                                key: ValueKey('learn_btn_${row.id}'),
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  backgroundColor: isListening
                                      ? const Color(0xFFFF5252)
                                      : (cap != null ? const Color(0xFF19352A) : const Color(0xFF1C2740)),
                                  foregroundColor: isListening
                                      ? Colors.white
                                      : (cap != null ? const Color(0xFF00E676) : const Color(0xFF00E5FF)),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                ),
                                icon: Icon(
                                  isListening
                                      ? Icons.sensors
                                      : (cap != null ? Icons.check_circle_outline : Icons.radio_button_unchecked),
                                  size: 14,
                                ),
                                label: Text(
                                  isListening ? 'LISTENING' : 'LEARN',
                                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900),
                                ),
                                onPressed: () => diag.toggleLearnForRow(row.id),
                              ),
                              if (cap != null)
                                IconButton(
                                  tooltip: 'Ulangi capture baris ini',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.refresh, size: 15, color: Colors.white54),
                                  onPressed: () => diag.clearLearnRowCapture(row.id),
                                ),
                              IconButton(
                                tooltip: 'Hapus baris',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.close, size: 15, color: Colors.white38),
                                onPressed: () => diag.removeLearnRow(row.id),
                              ),
                            ],
                          ),
                          if (cap != null) ...[
                            const SizedBox(height: 5),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                _learnMetaBadge('Len', '${cap.lengthLabel} (${cap.protocolTag})', const Color(0xFF7C4DFF)),
                                _learnMetaBadge('Grup', cap.groupHex, const Color(0xFF00E5FF)),
                                _learnMetaBadge('Index', cap.indexHex, const Color(0xFFFFC107)),
                                _learnMetaBadge('Val', cap.sampleValueSummary, const Color(0xFF00E676)),
                              ],
                            ),
                            const SizedBox(height: 4),
                            SelectableText(
                              cap.rawHex,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _learnMetaBadge(String label, String value, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: accent.withValues(alpha: 0.5)),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: accent,
        ),
      ),
    );
  }

  Widget _buildErrorLogsTab(Kross2DiagnosticService diag) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Row(
            children: [
              Text(
                '${diag.errorLogs.length} Runtime / MIDI Error Tercatat',
                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Colors.white70),
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: diag.clearErrorLogs,
                icon: const Icon(Icons.cleaning_services, size: 14),
                label: const Text('Clear Errors', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: diag.errorLogs.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_outline, color: Color(0xFF00E676), size: 36),
                      SizedBox(height: 6),
                      Text('Tidak ada runtime exception tercatat.', style: TextStyle(color: Colors.white60)),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(10),
                  itemCount: diag.errorLogs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) {
                    final e = diag.errorLogs[idx];
                    return Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF23131A),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFF5252)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '[${e.formattedTime}] ${e.source}',
                            style: const TextStyle(color: Color(0xFFFF8A80), fontSize: 11, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(height: 3),
                          Text(e.message, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text(
                            e.stackTrace,
                            style: const TextStyle(fontFamily: 'monospace', fontSize: 9.5, color: Colors.white60),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildAuditExportTab(
    BuildContext context,
    Kross2DiagnosticService diag,
    Kross2MidiService midi,
    Kross2EditorState editor,
    Size screen,
  ) {
    final st = diag.lastSelfTest;
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: diag.isRunningSelfTest ? null : () => diag.runHardwareSelfTest(midi),
              icon: const Icon(Icons.health_and_safety, size: 16),
              label: Text(diag.isRunningSelfTest ? 'Checking...' : 'Run Hardware Check'),
            ),
            FilledButton.tonalIcon(
              onPressed: () async {
                final report = diag.generateMarkdownReport(
                  midi: midi,
                  editorSnapshot: _captureEditorSnapshot(editor),
                  screenSize: screen,
                );
                await Clipboard.setData(ClipboardData(text: report));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Laporan Markdown disalin ke clipboard (siap paste)!')),
                );
              },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('Copy Report (Siap Paste)'),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                try {
                  final report = diag.generateMarkdownReport(
                    midi: midi,
                    editorSnapshot: _captureEditorSnapshot(editor),
                    screenSize: screen,
                  );
                  final path = await diag.saveReportToFile(report);
                  if (mounted) setState(() => _savedPath = path);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Laporan tersimpan: $path')),
                  );
                } catch (e, stack) {
                  diag.logError(source: 'SaveReport', error: e, stackTrace: stack);
                }
              },
              icon: const Icon(Icons.save_alt, size: 16),
              label: const Text('Save Report to File'),
            ),
            FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF3A1D24),
                foregroundColor: const Color(0xFFFF8A80),
              ),
              onPressed: () async {
                final res = await diag.exportLastErrorLog();
                await Clipboard.setData(ClipboardData(text: res.content));
                if (mounted && res.path != null) {
                  setState(() => _savedPath = res.path);
                }
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      res.path != null
                          ? 'Last Error Log disalin & disimpan ke: ${res.path}'
                          : 'Last Error Log disalin ke clipboard!',
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.file_copy, size: 16),
              label: const Text('Export / Copy Last Error Log'),
            ),
          ],
        ),
        if (_savedPath != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF102A22),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF00E676)),
            ),
            child: Text(
              'File tersimpan: $_savedPath',
              style: const TextStyle(fontSize: 11, color: Color(0xFF00E676), fontWeight: FontWeight.w700),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF141A28),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF28354E)),
          ),
          child: st == null
              ? const Text(
                  'Klik "Run Hardware Check" untuk mengaudit seluruh port MIDI sistem, status koneksi KROSS 2, serta mengukur latensi SysEx Identity Inquiry (F0 7E 7F 06 01 F7).',
                  style: TextStyle(fontSize: 11.5, color: Colors.white70),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          st.handshakePassed ? Icons.check_circle : Icons.warning_amber_rounded,
                          color: st.handshakePassed ? const Color(0xFF00E676) : const Color(0xFFFFC107),
                          size: 18,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          st.handshakePassed
                              ? 'Hardware Handshake OK (${st.latencyMs ?? 0} ms)'
                              : 'Perlu Perhatian Koneksi / SysEx',
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text('Port Aktif: ${st.connectedPort ?? "(Belum terhubung)"}', style: const TextStyle(fontSize: 11)),
                    Text('Identity: ${st.identitySummary}', style: const TextStyle(fontSize: 11, color: Colors.white70)),
                    Text('Port Sistem (${st.detectedPorts.length}): ${st.detectedPorts.join(", ")}', style: const TextStyle(fontSize: 10.5, color: Colors.white60)),
                    const SizedBox(height: 6),
                    Text(
                      st.recommendation,
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF00E5FF), fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/kross2/kross2_protocol.dart';
import '../../data/repositories/voice_database_repository.dart';
import '../../state/kross2_editor_state.dart';
import 'double_tap_reset_wrapper.dart';

/// Dialog Function -> Write Program (Preset atau User U000..U511).
class WriteProgramDialog extends StatefulWidget {
  const WriteProgramDialog({super.key});

  @override
  State<WriteProgramDialog> createState() => _WriteProgramDialogState();
}

class _WriteProgramDialogState extends State<WriteProgramDialog> {
  bool _targetUser = true;
  int _userSlot = 10; // USER:010 -> LSB 6, PC 10
  int _presetIndex = 0; // Piano:000 Kross Grand Piano 1 -> MSB 0, LSB 0, PC 0
  String _category = 'PIANO';
  late TextEditingController _nameCtrl;

  @override
  void initState() {
    super.initState();
    final editor = context.read<Kross2EditorState>();
    _nameCtrl = TextEditingController(text: editor.patchName);
    _category = editor.selectedCategory == 'All' ? 'PIANO' : editor.selectedCategory;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editor = context.watch<Kross2EditorState>();
    final db = context.watch<VoiceDatabaseRepository>();
    final presets = db.programs;
    final int safePresetIdx = presets.isEmpty ? 0 : _presetIndex.clamp(0, presets.length - 1).toInt();
    final selectedPreset = presets.isEmpty ? null : presets[safePresetIdx];
    final addr = Kross2Protocol.userProgramAddress(_userSlot);

    return AlertDialog(
      backgroundColor: const Color(0xFF101521),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF00E5FF)),
      ),
      title: const Row(
        children: [
          Icon(Icons.save_as, color: Color(0xFF00E5FF), size: 20),
          SizedBox(width: 8),
          Text('Write Program', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Preset Bank')),
                  ButtonSegment(value: true, label: Text('User Bank (U000–U511)')),
                ],
                selected: {_targetUser},
                onSelectionChanged: (s) => setState(() => _targetUser = s.first),
              ),
              const SizedBox(height: 12),
              if (_targetUser) ...[
                Text(
                  'Slot Tujuan: USER:${_userSlot.toString().padLeft(3, '0')} '
                  '(${addr.bankCode} · MSB ${addr.msb} · LSB ${addr.lsb} · PC ${addr.pc})',
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFF00E676), fontWeight: FontWeight.w700),
                ),
                DoubleTapResetWrapper(
                  tooltip: 'Double-klik untuk reset ke U000',
                  onReset: () => setState(() => _userSlot = 0),
                  child: Slider(
                    value: _userSlot.toDouble(),
                    min: 0,
                    max: 511,
                    divisions: 511,
                    label: 'U${_userSlot.toString().padLeft(3, '0')}',
                    onChanged: (v) => setState(() => _userSlot = v.round()),
                  ),
                ),
              ] else if (selectedPreset != null) ...[
                DropdownButtonFormField<int>(
                  value: safePresetIdx,
                  isExpanded: true,
                  dropdownColor: const Color(0xFF151C2B),
                  decoration: const InputDecoration(
                    labelText: 'Target Preset',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    for (int i = 0; i < presets.length; i++)
                      DropdownMenuItem(
                        value: i,
                        child: Text(
                          '${presets[i].bankCode} · ${presets[i].name}',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setState(() {
                        _presetIndex = v;
                        _nameCtrl.text = presets[v].name;
                        _category = presets[v].category;
                      });
                    }
                  },
                ),
              ],
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: db.categories.contains(_category) ? _category : 'PIANO',
                dropdownColor: const Color(0xFF151C2B),
                decoration: const InputDecoration(
                  labelText: 'Kategori',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: db.categories
                    .where((c) => c != 'All')
                    .map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 12))))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _nameCtrl,
                maxLength: 24,
                decoration: const InputDecoration(
                  labelText: 'Nama Program',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL')),
        FilledButton.icon(
          onPressed: () {
            final cleanName = _nameCtrl.text.trim().isEmpty ? editor.patchName : _nameCtrl.text.trim();
            if (_targetUser) {
              editor.writeProgramToSlot(
                msb: addr.msb,
                lsb: addr.lsb,
                pc: addr.pc,
                bankCode: addr.bankCode,
                name: cleanName,
                category: _category,
                db: db,
              );
            } else if (selectedPreset != null) {
              editor.writeProgramToSlot(
                msb: selectedPreset.msb,
                lsb: selectedPreset.lsb,
                pc: selectedPreset.programChange,
                bankCode: selectedPreset.bankCode,
                name: cleanName,
                category: _category,
                db: db,
              );
            }
            Navigator.pop(context);
          },
          icon: const Icon(Icons.check, size: 16),
          label: const Text('WRITE'),
        ),
      ],
    );
  }
}

/// Dialog Function -> Copy Oscillator (OSC1 -> OSC2 atau OSC2 -> OSC1).
class CopyOscillatorDialog extends StatefulWidget {
  const CopyOscillatorDialog({super.key});

  @override
  State<CopyOscillatorDialog> createState() => _CopyOscillatorDialogState();
}

class _CopyOscillatorDialogState extends State<CopyOscillatorDialog> {
  bool _osc1ToOsc2 = true;

  @override
  Widget build(BuildContext context) {
    final editor = context.read<Kross2EditorState>();
    return AlertDialog(
      backgroundColor: const Color(0xFF101521),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF00E5FF)),
      ),
      title: const Text('Copy Oscillator', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
      content: SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: true, label: Text('OSC1 → OSC2')),
          ButtonSegment(value: false, label: Text('OSC2 → OSC1')),
        ],
        selected: {_osc1ToOsc2},
        onSelectionChanged: (s) => setState(() => _osc1ToOsc2 = s.first),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL')),
        FilledButton(
          onPressed: () {
            editor.copyOscillator(fromOsc1ToOsc2: _osc1ToOsc2);
            Navigator.pop(context);
          },
          child: const Text('COPY'),
        ),
      ],
    );
  }
}

/// Dialog Function -> Copy Arpeggiator (From Mode, Kategori, Voice/Prog, ARP A/B, To Target).
class CopyArpeggiatorDialog extends StatefulWidget {
  const CopyArpeggiatorDialog({super.key});

  @override
  State<CopyArpeggiatorDialog> createState() => _CopyArpeggiatorDialogState();
}

class _CopyArpeggiatorDialogState extends State<CopyArpeggiatorDialog> {
  static const List<String> _modes = ['Program', 'Combination', 'Song'];
  static const List<String> _progCombiCategories = [
    'Piano',
    'E.Piano',
    'Organ',
    'Bell',
    'Strings',
    'Brass',
    'Synth Lead',
    'Synth Pad',
    'Guitar',
    'Bass',
    'Drum/SFX',
    'User',
  ];
  static const List<String> _songList = [
    '000 New Song',
    '001 Init Song',
    '002 Worship Pad Song',
  ];

  String _fromMode = 'Program';
  String _category = 'Piano';
  String _voiceName = '000 InitProg';
  String _arpUnit = 'ARP A';
  String _toTarget = 'Program';

  List<String> _voiceOptions(VoiceDatabaseRepository db) {
    if (_fromMode == 'Song') return _songList;
    final pool = _fromMode == 'Combination' ? db.combinations : db.programs;
    final catUpper = _category.toUpperCase();
    final filtered = pool.where((v) {
      if (_category == 'User') return v.bankCode.startsWith('U');
      return v.category.toUpperCase() == catUpper;
    }).toList();
    if (filtered.isEmpty) return ['000 InitProg'];
    return [
      '000 InitProg',
      ...filtered.take(64).map((v) => '${v.bankCode} ${v.name}'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final editor = context.read<Kross2EditorState>();
    final db = context.watch<VoiceDatabaseRepository>();
    final categories = _fromMode == 'Song' ? _songList : _progCombiCategories;
    if (!categories.contains(_category)) {
      _category = categories.first;
    }
    final voices = _voiceOptions(db);
    if (!voices.contains(_voiceName)) {
      _voiceName = voices.first;
    }

    return AlertDialog(
      backgroundColor: const Color(0xFF101521),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF00E5FF)),
      ),
      title: const Row(
        children: [
          Icon(Icons.piano, color: Color(0xFF00E5FF), size: 20),
          SizedBox(width: 8),
          Text('Copy Arpeggiator', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: _fromMode,
                dropdownColor: const Color(0xFF151C2B),
                decoration: const InputDecoration(labelText: 'From Mode', border: OutlineInputBorder(), isDense: true),
                items: _modes.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                onChanged: (v) {
                  if (v != null) {
                    setState(() {
                      _fromMode = v;
                      _toTarget = v;
                      _category = v == 'Song' ? _songList.first : 'Piano';
                    });
                  }
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _category,
                dropdownColor: const Color(0xFF151C2B),
                decoration: InputDecoration(
                  labelText: _fromMode == 'Song' ? 'Song' : 'Kategori',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _category = v);
                },
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _voiceName,
                isExpanded: true,
                dropdownColor: const Color(0xFF151C2B),
                decoration: const InputDecoration(
                  labelText: 'Nama Voice / Program',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                items: voices
                    .map((v) => DropdownMenuItem(value: v, child: Text(v, overflow: TextOverflow.ellipsis)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _voiceName = v);
                },
              ),
              const SizedBox(height: 10),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'ARP A', label: Text('ARP A')),
                  ButtonSegment(value: 'ARP B', label: Text('ARP B')),
                ],
                selected: {_arpUnit},
                onSelectionChanged: (s) => setState(() => _arpUnit = s.first),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: _toTarget,
                dropdownColor: const Color(0xFF151C2B),
                decoration: const InputDecoration(labelText: 'To Target', border: OutlineInputBorder(), isDense: true),
                items: _modes.map((m) => DropdownMenuItem(value: m, child: Text(m))).toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _toTarget = v);
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('CANCEL')),
        FilledButton(
          onPressed: () {
            editor.copyArpeggiatorFrom(
              fromMode: _fromMode,
              category: _category,
              voiceName: _voiceName,
              patternNumber: editor.arpPatternNumber,
              arpUnit: _arpUnit,
              toTarget: _toTarget,
            );
            Navigator.pop(context);
          },
          child: const Text('COPY'),
        ),
      ],
    );
  }
}

/// File Manager helper untuk `.KRS2all` (Load/Save) dan `.PCG` (Import/Export) di PC & Android.
Future<String> handleKrossFileAction({
  required String action, // 'load', 'save', 'import', 'export'
  required Kross2EditorState editor,
  required VoiceDatabaseRepository db,
}) async {
  final isPcg = action == 'import' || action == 'export';
  final ext = isPcg ? 'pcg' : 'KRS2all';

  if (action == 'load' || action == 'import') {
    final result = await FilePicker.pickFiles(
      dialogTitle: isPcg ? 'Import File .PCG KORG KROSS 2' : 'Load File .KRS2all',
      type: FileType.any,

    );
    if (result.isEmpty) return 'Dibatalkan.';
    final file = result.first;
    Uint8List bytes = await file.readAsBytes();
    if (bytes.isEmpty && file.path != null) {
      bytes = await File(file.path!).readAsBytes();
    }
    if (bytes.isEmpty) return 'Gagal membaca isi file ${file.name}.';
    final ok = isPcg ? editor.importPcgBytes(bytes, db) : editor.importKrs2AllBytes(bytes, db);
    return ok
        ? '${isPcg ? "Import .PCG" : "Load .KRS2all"} berhasil: ${file.name}'
        : 'Format file ${file.name} tidak dikenali.';
  } else {
    final bytes = isPcg ? editor.exportPcgBytes(db) : editor.exportKrs2AllBytes(db);
    final defaultName = '${editor.patchNumber}_${editor.patchName.replaceAll(RegExp(r"[^a-zA-Z0-9_-]"), "_")}.$ext';
    final savedPath = await FilePicker.saveFile(
      dialogTitle: isPcg ? 'Export File .PCG' : 'Save File .KRS2all',
      fileName: defaultName,
      bytes: bytes,
    );
    if (savedPath == null) return 'Penyimpanan dibatalkan.';
    // Pada desktop, saveFile mengembalikan path; pastikan file tertulis jika belum ditulis oleh plugin.
    if (!Platform.isAndroid && !Platform.isIOS) {
      await File.fromUri(savedPath).writeAsBytes(bytes);
    }
    return '${isPcg ? "Export .PCG" : "Save .KRS2all"} tersimpan: $savedPath';
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/repositories/voice_database_repository.dart';
import '../../state/kross2_editor_state.dart';
import '../../state/kross2_stage_controller.dart';

/// Browser seluruh 1.033 Programs, 384 Combinations, & 51 Drum Kits Korg KROSS 2.
class VoiceBrowserScreen extends StatefulWidget {
  const VoiceBrowserScreen({super.key});

  @override
  State<VoiceBrowserScreen> createState() => _VoiceBrowserScreenState();
}

class _VoiceBrowserScreenState extends State<VoiceBrowserScreen> {
  String _mode = 'COMBI';
  String _category = 'All';
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final db = context.watch<VoiceDatabaseRepository>();
    final stage = context.watch<Kross2StageController>();

    if (!db.isLoaded) {
      return const Center(child: CircularProgressIndicator());
    }

    final results = db.search(mode: _mode, category: _category, query: _query);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: Row(
            children: [
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(
                    value: 'COMBI',
                    label: Text('Combi (${db.combinations.length})'),
                  ),
                  ButtonSegment(
                    value: 'PROG',
                    label: Text('Prog (${db.programs.length})'),
                  ),
                  ButtonSegment(
                    value: 'DRUM',
                    label: Text('Drums (${db.drumKits.length})'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Cari nama suara, bank (A000, B103...), atau sub-kategori...',
              isDense: true,
              filled: true,
              fillColor: const Color(0xFF141923),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        ),
        if (_mode != 'DRUM')
          SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              scrollDirection: Axis.horizontal,
              itemCount: db.categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (context, i) {
                final cat = db.categories[i];
                final active = _category == cat;
                return ChoiceChip(
                  label: Text(cat, style: const TextStyle(fontSize: 11)),
                  selected: active,
                  selectedColor: const Color(0xFF00E5FF),
                  labelStyle: TextStyle(
                    color: active ? Colors.black : Colors.white70,
                    fontWeight: FontWeight.w700,
                  ),
                  onSelected: (_) => setState(() => _category = cat),
                );
              },
            ),
          ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            itemCount: results.length,
            itemBuilder: (context, index) {
              final voice = results[index];
              final isSelected = stage.activeBankCode == voice.bankCode &&
                  stage.activePatchName == voice.name;
              return Card(
                color: isSelected
                    ? const Color(0xFF153142)
                    : const Color(0xFF141923),
                child: ListTile(
                  dense: true,
                  leading: Container(
                    width: 62,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A0D14),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      voice.bankCode,
                      style: const TextStyle(
                        color: Color(0xFF00E5FF),
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  title: Text(
                    voice.name,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    '${voice.category} · ${voice.subCategory} · MSB:${voice.msb} LSB:${voice.lsb} PC:${voice.programChange}',
                    style: const TextStyle(fontSize: 11, color: Colors.white60),
                  ),
                  trailing: const Icon(Icons.send_rounded, size: 18),
                  onTap: () {
                    stage.selectVoice(voice);
                    context.read<Kross2EditorState>().selectPatchDisplay(
                          category: voice.category,
                          subCategory: voice.subCategory,
                          bankCode: voice.bankCode,
                          name: voice.name,
                          mode: voice.mode,
                          msb: voice.msb,
                          lsb: voice.lsb,
                          pc: voice.programChange,
                        );
                  },
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

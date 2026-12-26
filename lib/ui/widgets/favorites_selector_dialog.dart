import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/voice_models.dart';
import '../../data/repositories/voice_database_repository.dart';
import '../../state/kross2_editor_state.dart';
import 'multi_column_picker.dart';

/// Favorites Selector Popup:
/// - Bank A–H (8×16 = 128 Hardware Slots) -> SysEx 4E 08 + 41 08 ... [index 0x00..0x7F] (dua arah!)
/// - Bank I–P (8×16 = 128 Extended Virtual App Banks) -> Disimpan lokal JSON & dapat di-assign ke Prog/Combi mana pun.
class FavoritesSelectorDialog extends StatefulWidget {
  const FavoritesSelectorDialog({super.key});

  @override
  State<FavoritesSelectorDialog> createState() => _FavoritesSelectorDialogState();
}

class _FavoritesSelectorDialogState extends State<FavoritesSelectorDialog> {
  static const List<String> _stdBanks = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];
  static const List<String> _extBanks = ['I', 'J', 'K', 'L', 'M', 'N', 'O', 'P'];

  String _selectedBank = 'A';
  bool _showExtended = true;
  int? _lastSyncedHwIndex;
  int? _previousFavIndex;
  String? _previousVirtualCode;
  bool _capturedPrevious = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_capturedPrevious) {
      _capturedPrevious = true;
      final editor = context.read<Kross2EditorState>();
      final db = context.read<VoiceDatabaseRepository>();
      _previousFavIndex = editor.activeFavoriteIndex;
      _previousVirtualCode = editor.activeVirtualFavoriteCode;
      if (_previousFavIndex != null) {
        _selectedBank = _stdBanks[(_previousFavIndex! ~/ 16).clamp(0, 7)];
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final bIdx = _stdBanks.indexOf(_selectedBank);
        if (bIdx >= 0) {
          editor.syncFavoritesBankOnDemand(db, bIdx);
        }
      });
    }
  }

  Color _bankGroupColor(String bank) {
    if ('ABCD'.contains(bank)) return const Color(0xFF00E5FF); // Hardware A-D
    if ('EFGH'.contains(bank)) return const Color(0xFFFFC107); // Hardware E-H
    return const Color(0xFF7C4DFF); // Virtual I-P
  }

  String _bankGroupLabel(String bank) {
    if ('ABCD'.contains(bank)) return 'Hardware Bank A–D (SysEx)';
    if ('EFGH'.contains(bank)) return 'Hardware Bank E–H (SysEx)';
    return 'Virtual App Bank I–P (Lokal JSON)';
  }

  Future<void> _assignVirtualSlot(
    BuildContext context,
    Kross2EditorState editor,
    VoiceDatabaseRepository db,
    String slotCode,
  ) async {
    final allPatches = [...db.programs, ...db.combinations];
    final picked = await showMultiColumnPicker<String>(
      context: context,
      title: 'Assign Virtual Favorite $slotCode (Prog / Combi)',
      selectedValue: editor.virtualFavorites[slotCode]?.bankCode,
      categories: db.categories,
      items: allPatches
          .map(
            (v) => PickerGridItem<String>(
              value: '${v.mode}:${v.bankCode}',
              code: '${v.mode == "COMBI" ? "C" : "P"} ${v.bankCode}',
              title: v.name,
              category: v.bankCode.startsWith('U') ? 'User' : v.category,
              badge: v.subCategory,
            ),
          )
          .toList(),
    );
    if (picked != null) {
      final parts = picked.split(':');
      final mode = parts[0];
      final bankCode = parts[1];
      final match = allPatches.firstWhere((v) => v.mode == mode && v.bankCode == bankCode);
      editor.assignVirtualFavorite(
        VirtualFavoriteSlot(
          slotCode: slotCode,
          name: match.name,
          mode: match.mode,
          bankCode: match.bankCode,
          category: match.category,
          msb: match.msb,
          lsb: match.lsb,
          pc: match.programChange,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final db = context.watch<VoiceDatabaseRepository>();
    final editor = context.watch<Kross2EditorState>();

    // Sinkronisasi otomatis Bank aktif ketika pengguna menekan tombol Favorite fisik di KROSS 2
    final hwIdx = editor.activeFavoriteIndex;
    if (hwIdx != null && hwIdx != _lastSyncedHwIndex) {
      _lastSyncedHwIndex = hwIdx;
      final hwBank = _stdBanks[(hwIdx ~/ 16).clamp(0, 7)];
      if (_selectedBank != hwBank) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _selectedBank = hwBank);
        });
      }
    }

    final screen = MediaQuery.of(context).size;
    final dialogW = (screen.width * 0.92).clamp(340.0, 920.0);
    final dialogH = (screen.height * 0.82).clamp(420.0, 700.0);

    final banks = _showExtended ? [..._stdBanks, ..._extBanks] : _stdBanks;
    final isHardwareBank = _stdBanks.contains(_selectedBank);
    final bankIdx = isHardwareBank ? _stdBanks.indexOf(_selectedBank) : -1;
    final accent = _bankGroupColor(_selectedBank);

    final Map<int, FactoryFavorite> bySlot = {
      for (final f in db.favorites.where((e) => e.slot.startsWith(_selectedBank)))
        int.tryParse(f.slot.substring(1)) ?? 0: f,
    };

    final cols = dialogW >= 700 ? 4 : 2;

    return Dialog(
      backgroundColor: const Color(0xFF101521),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: accent, width: 1.2),
      ),
      child: SizedBox(
        width: dialogW,
        height: dialogH,
        child: Column(
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.star, color: accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'FAVORITES — BANK $_selectedBank (${_bankGroupLabel(_selectedBank)})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900),
                            ),
                            Text(
                              isHardwareBank
                                  ? 'Hardware SysEx: 4E 08 + 41 08 ... [0x${(bankIdx * 16).toRadixString(16).padLeft(2, '0').toUpperCase()}..0x${(bankIdx * 16 + 15).toRadixString(16).padLeft(2, '0').toUpperCase()}]'
                                  : 'Virtual App Bank: Tap untuk panggil Bank/PC · Tap pensil untuk Assign',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 10.5, color: Colors.white60),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilterChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          editor.arpOn ? 'ARP: ON' : 'ARP: OFF',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: editor.arpOn ? Colors.black : Colors.white,
                          ),
                        ),
                        selected: editor.arpOn,
                        selectedColor: const Color(0xFF00E5FF),
                        backgroundColor: const Color(0xFF1A2233),
                        onSelected: (v) => editor.setFavoriteArp(v),
                      ),
                      FilterChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          editor.drumTrackOn ? 'DRUM: ON' : 'DRUM: OFF',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: editor.drumTrackOn ? Colors.black : Colors.white,
                          ),
                        ),
                        selected: editor.drumTrackOn,
                        selectedColor: const Color(0xFFFFC107),
                        backgroundColor: const Color(0xFF1A2233),
                        onSelected: (v) => editor.setFavoriteDrum(v),
                      ),
                      GestureDetector(
                        onTapDown: (_) {
                          if (editor.sw1Mode == 'Momentary') editor.updateSw(sw1On: true);
                        },
                        onTapUp: (_) {
                          if (editor.sw1Mode == 'Momentary') editor.updateSw(sw1On: false);
                        },
                        onTapCancel: () {
                          if (editor.sw1Mode == 'Momentary') editor.updateSw(sw1On: false);
                        },
                        child: FilterChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            'SW1 (${editor.sw1Mode == "Momentary" ? "Mom" : "Tgl"})',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: editor.sw1On ? Colors.black : Colors.white,
                            ),
                          ),
                          selected: editor.sw1On,
                          selectedColor: const Color(0xFF00E5FF),
                          backgroundColor: const Color(0xFF1A2233),
                          onSelected: (v) {
                            if (editor.sw1Mode == 'Toggle') editor.updateSw(sw1On: v);
                          },
                        ),
                      ),
                      GestureDetector(
                        onTapDown: (_) {
                          if (editor.sw2Mode == 'Momentary') editor.updateSw(sw2On: true);
                        },
                        onTapUp: (_) {
                          if (editor.sw2Mode == 'Momentary') editor.updateSw(sw2On: false);
                        },
                        onTapCancel: () {
                          if (editor.sw2Mode == 'Momentary') editor.updateSw(sw2On: false);
                        },
                        child: FilterChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            'SW2 (${editor.sw2Mode == "Momentary" ? "Mom" : "Tgl"})',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: editor.sw2On ? Colors.black : Colors.white,
                            ),
                          ),
                          selected: editor.sw2On,
                          selectedColor: const Color(0xFF00E676),
                          backgroundColor: const Color(0xFF1A2233),
                          onSelected: (v) {
                            if (editor.sw2Mode == 'Toggle') editor.updateSw(sw2On: v);
                          },
                        ),
                      ),
                      if (isHardwareBank)
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(Icons.sync, size: 14, color: accent),
                          label: Text('Sync $_selectedBank', style: const TextStyle(fontSize: 10.5)),
                          backgroundColor: const Color(0xFF1A2233),
                          onPressed: () => editor.syncFavoritesBankOnDemand(db, bankIdx),
                        ),
                      FilterChip(
                        visualDensity: VisualDensity.compact,
                        label: const Text('Bank I–P', style: TextStyle(fontSize: 10.5)),
                        selected: _showExtended,
                        selectedColor: const Color(0xFF7C4DFF),
                        onSelected: (v) {
                          setState(() {
                            _showExtended = v;
                            if (!v && _extBanks.contains(_selectedBank)) {
                              _selectedBank = 'A';
                            }
                          });
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Bank Selector Bar (A..H Hardware + I..P Virtual)
            SizedBox(
              height: 42,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                scrollDirection: Axis.horizontal,
                itemCount: banks.length,
                separatorBuilder: (_, __) => const SizedBox(width: 5),
                itemBuilder: (_, i) {
                  final b = banks[i];
                  final col = _bankGroupColor(b);
                  final sel = b == _selectedBank;
                  final isHwActiveBank = hwIdx != null && _stdBanks.contains(b) && (hwIdx ~/ 16) == _stdBanks.indexOf(b);
                  return InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      setState(() => _selectedBank = b);
                      final bIdx = _stdBanks.indexOf(b);
                      if (bIdx >= 0) {
                        editor.syncFavoritesBankOnDemand(db, bIdx);
                      }
                    },
                    child: Container(
                      width: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: sel ? col : const Color(0xFF171E2E),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isHwActiveBank ? Colors.white : col,
                          width: (sel || isHwActiveBank) ? 1.6 : 0.7,
                        ),
                      ),
                      child: Text(
                        b,
                        style: TextStyle(
                          color: sel ? Colors.black : col,
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),

            // 16 Slot Multi-Column Grid
            Expanded(
              child: GridView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: 16,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  mainAxisExtent: 74,
                ),
                itemBuilder: (ctx, idx) {
                  final slotNo = idx + 1;
                  final slotCode = '$_selectedBank${slotNo.toString().padLeft(2, '0')}';

                  if (isHardwareBank) {
                    final fav = bySlot[slotNo];
                    final hwSlotIndex = (bankIdx * 16) + idx;
                    final hwEntry = db.hardwareFavorites[hwSlotIndex];
                    final isActive = editor.activeFavoriteIndex == hwSlotIndex;
                    final hexCode = '0x${hwSlotIndex.toRadixString(16).padLeft(2, '0').toUpperCase()}';
                    final slotDisplayName = hwEntry?.name ?? fav?.name ?? 'Hardware Slot $slotCode';
                    final slotSubLabel = hwEntry != null
                        ? '${hwEntry.mode} ${hwEntry.bankCode}'
                        : (fav != null ? '${fav.mode} ${fav.bankCode}' : 'HW $hexCode');

                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        // Kirim MIDI live & biarkan popup tetap terbuka untuk audition
                        editor.selectHardwareFavorite(
                          bankIdx: bankIdx,
                          slotIdx: idx,
                          displayName: hwEntry?.name ?? fav?.name ?? 'Favorite $slotCode',
                          bankCode: hwEntry?.bankCode ?? fav?.bankCode ?? slotCode,
                          category: hwEntry?.category ?? fav?.category ?? 'FAVORITES',
                        );
                      },
                      onDoubleTap: () {
                        editor.selectHardwareFavorite(
                          bankIdx: bankIdx,
                          slotIdx: idx,
                          displayName: hwEntry?.name ?? fav?.name ?? 'Favorite $slotCode',
                          bankCode: hwEntry?.bankCode ?? fav?.bankCode ?? slotCode,
                          category: hwEntry?.category ?? fav?.category ?? 'FAVORITES',
                        );
                        Navigator.pop(context);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isActive
                              ? Color.fromRGBO(accent.red, accent.green, accent.blue, 0.28)
                              : const Color(0xFF171E2E),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isActive ? Colors.white : (fav != null ? accent : const Color(0xFF28354E)),
                            width: isActive ? 1.8 : 0.9,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: isActive ? accent : Color.fromRGBO(accent.red, accent.green, accent.blue, 0.22),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    slotCode,
                                    style: TextStyle(
                                      color: isActive ? Colors.black : accent,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    slotSubLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white60, fontSize: 9.5),
                                  ),
                                ),
                                Text(
                                  hexCode,
                                  style: const TextStyle(color: Colors.white38, fontSize: 9),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              slotDisplayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: (hwEntry != null || fav != null || isActive) ? Colors.white : Colors.white54,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  } else {
                    // Virtual App Bank I–P
                    final vSlot = editor.virtualFavorites[slotCode];
                    final isActive = editor.activeVirtualFavoriteCode == slotCode;
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        if (vSlot != null) {
                          editor.selectVirtualFavorite(slotCode);
                        } else {
                          _assignVirtualSlot(context, editor, db, slotCode);
                        }
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isActive
                              ? Color.fromRGBO(accent.red, accent.green, accent.blue, 0.28)
                              : const Color(0xFF171E2E),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isActive ? Colors.white : (vSlot != null ? accent : const Color(0xFF28354E)),
                            width: isActive ? 1.8 : 0.9,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: Color.fromRGBO(accent.red, accent.green, accent.blue, 0.25),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    slotCode,
                                    style: TextStyle(color: accent, fontSize: 10, fontWeight: FontWeight.w900),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    vSlot != null ? '${vSlot.mode} ${vSlot.bankCode}' : 'KOSONG',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(color: Colors.white60, fontSize: 9.5),
                                  ),
                                ),
                                InkWell(
                                  onTap: () => _assignVirtualSlot(context, editor, db, slotCode),
                                  child: const Icon(Icons.edit, size: 14, color: Colors.white60),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              vSlot?.name ?? 'Tap untuk Assign Prog/Combi',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: vSlot != null ? Colors.white : Colors.white38,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                },
              ),
            ),

            // Footer dengan tombol BACK (restore previous) & OK di kanan
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFF0B0F17),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () {
                      if (_previousFavIndex != null && _previousFavIndex != editor.activeFavoriteIndex) {
                        editor.selectHardwareFavorite(
                          bankIdx: _previousFavIndex! ~/ 16,
                          slotIdx: _previousFavIndex! % 16,
                        );
                      } else if (_previousVirtualCode != null && _previousVirtualCode != editor.activeVirtualFavoriteCode) {
                        editor.selectVirtualFavorite(_previousVirtualCode!);
                      }
                      Navigator.pop(context);
                    },
                    icon: const Icon(Icons.arrow_back, size: 16),
                    label: const Text('BACK', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                  const Spacer(),
                  Text(
                    isHardwareBank
                        ? 'Bank $_selectedBank (Hardware A–H · Double-tap = OK)'
                        : 'Bank $_selectedBank (Virtual App I–P)',
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF00E5FF),
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('OK', style: TextStyle(fontWeight: FontWeight.w900)),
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

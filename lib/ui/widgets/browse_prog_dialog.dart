import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/voice_models.dart';
import '../../data/repositories/voice_database_repository.dart';
import '../../services/patch_rating_service.dart';
import '../../state/kross2_editor_state.dart';

/// Popup Browse Prog / Combi Reaktif:
/// - Header compact dengan Ikon Kategori/Instrumen aktif + Rating Bintang (1–5★) persisten di atas-tengah
/// - Landscape: Tab kategori 1 baris singkat (`All`, `Piano`, `E.Piano`, ..., `User (512)`) & `Sub Kategori` di kiri kotak cari
/// - Portrait: `Sub Kategori` di sebelah kanan setelah tab `User (512)`
/// - Sudut tiap kotak instrumen menampilkan indikator bintang rating tanpa mengubah ukuran kotak
class BrowseProgDialog extends StatefulWidget {
  /// Jika diisi (0..15), dialog bekerja sebagai wide modal `Select Program (Category, Sub Category)`
  /// untuk Timbre Channel `1..16` di Mode Combi (selalu memilih dari daftar Program).
  final int? targetTimbreIndex;

  /// Jika diisi (0..15), dialog memilih Program untuk Track `1..16` di Mode SEQ (terisolasi dari Combi).
  final int? targetSeqTrackIndex;

  const BrowseProgDialog({
    super.key,
    this.targetTimbreIndex,
    this.targetSeqTrackIndex,
  });

  @override
  State<BrowseProgDialog> createState() => _BrowseProgDialogState();
}

class _BrowseProgDialogState extends State<BrowseProgDialog> {
  String _selectedCat = 'All';
  String _selectedSubCategory = 'All';
  String _selectedUserBank = 'ALL'; // ALL, User 0 .. User 7
  String _query = '';
  bool _initializedFromEditor = false;
  KrossVoice? _previousVoice;

  bool get _isTimbreSelect => widget.targetTimbreIndex != null;
  bool get _isSeqTrackSelect => widget.targetSeqTrackIndex != null;
  bool get _isChannelProgSelect => _isTimbreSelect || _isSeqTrackSelect;

  String _ratingKeyForVoice(KrossVoice v) => 'voice:${v.mode}:${v.bankCode}:${v.name}';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedFromEditor) {
      _initializedFromEditor = true;
      final editor = context.read<Kross2EditorState>();
      final db = context.read<VoiceDatabaseRepository>();
      if (_isChannelProgSelect) {
        final t = _isSeqTrackSelect
            ? editor.seqMixerTracks[widget.targetSeqTrackIndex!.clamp(0, 15)]
            : editor.combiTimbres[widget.targetTimbreIndex!.clamp(0, 15)];
        for (final v in db.programs) {
          if (v.bankCode == t.bankCode) {
            _previousVoice = v;
            break;
          }
        }
        if (t.category.isNotEmpty &&
            db.categories.any((c) => c.toUpperCase() == t.category.toUpperCase())) {
          _selectedCat = db.categories.firstWhere(
            (c) => c.toUpperCase() == t.category.toUpperCase(),
          );
        }
        return;
      }
      final pool = editor.mode == 'COMBI' ? db.combinations : db.programs;
      for (final v in pool) {
        if (v.bankCode == editor.patchNumber) {
          _previousVoice = v;
          break;
        }
      }
      if (editor.selectedCategory.toUpperCase() == 'USER') {
        _selectedCat = 'User';
        _selectedUserBank = editor.activeUserBankLabel;
      }
    }
  }

  Widget _buildSubCategoryDropdown(
    Set<String> subCategories,
    String activeSubCat, {
    required bool compact,
  }) {
    return Container(
      key: const ValueKey('browse_sub_category_dropdown'),
      height: compact ? 28 : 34,
      padding: const EdgeInsets.symmetric(horizontal: 7),
      decoration: BoxDecoration(
        color: const Color(0xFF171E2E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF2B3954)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isDense: true,
          dropdownColor: const Color(0xFF171E2E),
          value: activeSubCat,
          style: const TextStyle(fontSize: 10.5, color: Colors.white, fontWeight: FontWeight.w700),
          items: subCategories
              .map(
                (sc) => DropdownMenuItem(
                  value: sc,
                  child: Text(
                    sc == 'All' ? 'Sub: All' : sc,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
              .toList(),
          onChanged: (v) {
            if (v != null) setState(() => _selectedSubCategory = v);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final db = context.watch<VoiceDatabaseRepository>();
    final editor = context.watch<Kross2EditorState>();
    final ratings = PatchRatingService.instance;

    final screen = MediaQuery.of(context).size;
    final isLandscape = screen.width > screen.height;
    final dialogW = (screen.width * 0.94).clamp(320.0, 1040.0);
    final dialogH = (screen.height * 0.86).clamp(400.0, 760.0);

    final isCombi = !_isChannelProgSelect && editor.mode == 'COMBI';
    final List<KrossVoice> source = isCombi ? db.combinations : db.programs;
    final activeTimbre = _isSeqTrackSelect
        ? editor.seqMixerTracks[widget.targetSeqTrackIndex!.clamp(0, 15)]
        : (_isTimbreSelect
            ? editor.combiTimbres[widget.targetTimbreIndex!.clamp(0, 15)]
            : null);
    final activeBankCode = activeTimbre?.bankCode ?? editor.patchNumber;
    final activePatchName = activeTimbre?.programName ?? editor.patchName;
    final activeCategory = activeTimbre?.category ?? editor.selectedCategory;
    final isUserTab = _selectedCat.toUpperCase() == 'USER';
    final isAllTab = _selectedCat.toUpperCase() == 'ALL';
    final q = _query.trim().toLowerCase();

    KrossVoice? activeVoice;
    for (final v in source) {
      if (v.bankCode == activeBankCode) {
        activeVoice = v;
        break;
      }
    }

    final favoriteNames = <String>{
      for (final f in db.favorites) f.name.toUpperCase(),
      for (final hf in db.hardwareFavorites.values) hf.name.toUpperCase(),
    };

    final subCategories = <String>{'All'};
    for (final v in source) {
      final matchesCat = isAllTab ||
          (isUserTab ? v.isUser : v.category.toUpperCase() == _selectedCat.toUpperCase());
      if (matchesCat && v.subCategory.trim().isNotEmpty) {
        subCategories.add(v.subCategory.trim());
      }
    }
    final activeSubCat = subCategories.contains(_selectedSubCategory) ? _selectedSubCategory : 'All';

    final filtered = source.where((v) {
      if (isUserTab) {
        if (!v.isUser) return false;
        if (_selectedUserBank != 'ALL' && v.bank != _selectedUserBank) return false;
      } else if (!isAllTab) {
        if (v.category.toUpperCase() != _selectedCat.toUpperCase()) return false;
      }
      if (activeSubCat != 'All' && v.subCategory.trim() != activeSubCat) return false;
      if (q.isEmpty) return true;
      return v.name.toLowerCase().contains(q) ||
          v.bankCode.toLowerCase().contains(q) ||
          v.bank.toLowerCase().contains(q) ||
          v.category.toLowerCase().contains(q) ||
          v.subCategory.toLowerCase().contains(q);
    }).toList();

    final cols = dialogW >= 840
        ? 5
        : (dialogW >= 640 ? 4 : (dialogW >= 460 ? 3 : 2));

    final activeRatingKey = activeVoice != null
        ? _ratingKeyForVoice(activeVoice)
        : 'voice:${isCombi ? "COMBI" : "PROG"}:$activeBankCode:$activePatchName';
    final activeCategoryForIcon = !isAllTab
        ? _selectedCat
        : (activeVoice?.category ?? activeCategory);
    final activeHeaderIcon = PatchRatingService.iconForCategory(
      activeCategoryForIcon,
      name: activePatchName,
    );

    return ListenableBuilder(
      listenable: ratings,
      builder: (context, _) {
        final activeRating = ratings.ratingFor(
          activeRatingKey,
          name: activePatchName,
          category: activeCategoryForIcon,
          isFavorite: favoriteNames.contains(activePatchName.toUpperCase()),
        );
        final activeUserEdited = ratings.isUserRated(activeRatingKey);

        final searchBox = SizedBox(
          width: isLandscape
              ? (dialogW * 0.24).clamp(125.0, 220.0)
              : (dialogW * 0.28).clamp(88.0, 190.0),
          height: 32,
          child: TextField(
            style: const TextStyle(fontSize: 11.5),
            decoration: InputDecoration(
              hintText: isLandscape ? 'Cari nama / kode bank...' : 'Cari...',
              hintStyle: const TextStyle(fontSize: 10.5),
              prefixIcon: const Icon(Icons.search, size: 15),
              prefixIconConstraints: const BoxConstraints(minWidth: 26, minHeight: 28),
              isDense: true,
              filled: true,
              fillColor: const Color(0xFF0A0D14),
              contentPadding: const EdgeInsets.symmetric(vertical: 6, horizontal: 5),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
        );

        final headerCenterRating = HeaderCategoryRatingBadge(
          icon: activeHeaderIcon,
          accentColor: isUserTab ? const Color(0xFFFFC107) : const Color(0xFF00E5FF),
          rating: activeRating,
          isUserEdited: activeUserEdited,
          tooltip: 'Rating $activeBankCode ($activePatchName) · Klik 1–5★ untuk simpan permanen',
          onRate: (stars) => ratings.setRating(activeRatingKey, stars),
        );

        Widget buildCategoryChip(String cat, {required bool shortLabel}) {
          final active = _selectedCat.toUpperCase() == cat.toUpperCase();
          final isUser = cat.toUpperCase() == 'USER';
          final text = shortLabel
              ? PatchRatingService.shortCategoryLabel(
                  cat,
                  userCount: isUser ? db.userPrograms.length : null,
                )
              : (isUser ? 'User (${db.userPrograms.length})' : cat);
          return ChoiceChip(
            visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            labelPadding: const EdgeInsets.symmetric(horizontal: 5),
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 0),
            label: Text(text, style: const TextStyle(fontSize: 10.0)),
            selected: active,
            selectedColor: isUser ? const Color(0xFFFFC107) : const Color(0xFF00E5FF),
            backgroundColor: const Color(0xFF171E2E),
            labelStyle: TextStyle(
              color: active ? Colors.black : (isUser ? const Color(0xFFFFC107) : Colors.white70),
              fontWeight: FontWeight.bold,
            ),
            onSelected: (_) => setState(() {
              _selectedCat = cat;
              _selectedSubCategory = 'All';
            }),
          );
        }

        return Dialog(
          backgroundColor: const Color(0xFF101521),
          insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isUserTab ? const Color(0xFFFFC107) : const Color(0xFF00E5FF),
              width: 1.1,
            ),
          ),
          child: SizedBox(
            width: dialogW,
            height: dialogH,
            child: Column(
              children: [
                // Header + Top-Center Active Category Icon & Star Rating + (Landscape: Sub Kategori kiri Cari) + Live Search
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 5),
                  child: Row(
                    children: [
                      Icon(
                        isUserTab ? Icons.folder_special : Icons.library_music,
                        size: 18,
                        color: isUserTab ? const Color(0xFFFFC107) : const Color(0xFF00E5FF),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _isSeqTrackSelect
                              ? 'SELECT SEQ PROG · TR ${activeTimbre!.timbreNumber.toString().padLeft(2, '0')} (${filtered.length})'
                              : (_isTimbreSelect
                                  ? 'SELECT PROG · CH ${activeTimbre!.timbreNumber.toString().padLeft(2, '0')} (${filtered.length})'
                                  : 'BROWSE ${isCombi ? "COMBI" : "PROG"} · $_selectedCat (${filtered.length})'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      // Atas-Tengah: Ikon Kategori Aktif + Rating Bintang 1-5★
                      headerCenterRating,
                      const SizedBox(width: 6),
                      if (isLandscape) ...[
                        _buildSubCategoryDropdown(subCategories, activeSubCat, compact: false),
                        const SizedBox(width: 6),
                      ],
                      searchBox,
                    ],
                  ),
                ),

                // Baris Kategori:
                // - Landscape: 1 baris tunggal horizontal dengan label singkat (`All`, `Piano`, `E.Piano`, ..., `User (512)`)
                // - Portrait: Wrap kategori diikuti dropdown `Sub Kategori` tepat di kanan setelah tab `User (512)`
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 5),
                  child: isLandscape
                      ? Align(
                          key: const ValueKey('browse_landscape_single_row_cats'),
                          alignment: Alignment.centerLeft,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              children: [
                                for (int idx = 0; idx < db.categories.length; idx++) ...[
                                  if (idx > 0) const SizedBox(width: 4),
                                  buildCategoryChip(db.categories[idx], shortLabel: true),
                                ],
                              ],
                            ),
                          ),
                        )
                      : Align(
                          key: const ValueKey('browse_portrait_cats_with_sub'),
                          alignment: Alignment.centerLeft,
                          child: Wrap(
                            spacing: 4,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              for (final cat in db.categories)
                                buildCategoryChip(cat, shortLabel: true),
                              _buildSubCategoryDropdown(subCategories, activeSubCat, compact: true),
                            ],
                          ),
                        ),
                ),

                // Banner Khusus Tab USER: Status Impor + Filter User 0..User 7 (U000–U511) + Tombol Import
                if (isUserTab)
                  Container(
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1F2E),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFFC107), width: 0.9),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'User Bank (User 0–7 · U000–U511): ${db.loadedUserProgramCount} / ${db.userPrograms.length} Loaded (MSB 0 · LSB 6–13)',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFFFFC107),
                                    ),
                                  ),
                                  Text(
                                    editor.hardwareSyncStatus,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 10, color: Colors.white60),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (editor.isHardwareSyncing)
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFFFF5252),
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: editor.cancelHardwareSync,
                                icon: const Icon(Icons.stop, size: 15),
                                label: const Text(
                                  'Stop Sync',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                                ),
                              )
                            else
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFFFFC107),
                                  foregroundColor: Colors.black,
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () {
                                  final bankIdx = VoiceDatabaseRepository.userBankLabels
                                      .indexOf(_selectedUserBank);
                                  final targetBank = bankIdx >= 0 ? bankIdx : 0;
                                  if (_selectedUserBank == 'ALL') {
                                    setState(() => _selectedUserBank = 'User 0');
                                  }
                                  editor.syncSingleUserBank(db, targetBank);
                                },
                                icon: const Icon(Icons.sync, size: 15),
                                label: Text(
                                  _selectedUserBank == 'ALL'
                                      ? 'Sync Bank Ini (User 0)'
                                      : 'Sync Bank Ini ($_selectedUserBank)',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                                ),
                              ),
                          ],
                        ),
                        if (editor.isHardwareSyncing) ...[
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: editor.hardwareSyncProgress,
                            minHeight: 3,
                            color: const Color(0xFFFFC107),
                            backgroundColor: const Color(0xFF0E131F),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 5,
                          runSpacing: 4,
                          children: ['ALL', ...VoiceDatabaseRepository.userBankLabels].map((b) {
                            final bankIdx = VoiceDatabaseRepository.userBankLabels.indexOf(b);
                            final rangeText = bankIdx >= 0
                                ? ' (U${(bankIdx * 64).toString().padLeft(3, '0')}–U${(bankIdx * 64 + 63).toString().padLeft(3, '0')})'
                                : ' (U000–U511)';
                            return ChoiceChip(
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              label: Text(
                                b == 'ALL' ? 'Semua User$rangeText' : '$b$rangeText',
                                style: const TextStyle(fontSize: 9.5),
                              ),
                              selected: _selectedUserBank == b,
                              selectedColor: const Color(0xFF00E5FF),
                              labelStyle: TextStyle(
                                color: _selectedUserBank == b ? Colors.black : Colors.white70,
                                fontWeight: FontWeight.bold,
                              ),
                              onSelected: (_) => setState(() => _selectedUserBank = b),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),

                // Grid Multi-Kolom Padat (ukuran kotak 56px tetap + indikator bintang sudut kanan atas)
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                    itemCount: filtered.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      crossAxisSpacing: 6,
                      mainAxisSpacing: 6,
                      mainAxisExtent: 56,
                    ),
                    itemBuilder: (_, i) {
                      final v = filtered[i];
                      final isSel = v.bankCode == activeBankCode;
                      final accent = v.isUser ? const Color(0xFFFFC107) : const Color(0xFF00E5FF);
                      final itemKey = _ratingKeyForVoice(v);
                      final itemRating = ratings.ratingFor(
                        itemKey,
                        name: v.name,
                        category: v.category,
                        isFavorite: favoriteNames.contains(v.name.toUpperCase()),
                      );
                      final itemUserRated = ratings.isUserRated(itemKey);

                      void applyVoice() {
                        if (_isSeqTrackSelect) {
                          editor.selectSeqTrackProgram(
                            widget.targetSeqTrackIndex!,
                            bankCode: v.bankCode,
                            programName: v.name,
                            category: v.category,
                            subCategory: v.subCategory,
                            msb: v.msb,
                            lsb: v.lsb,
                            pc: v.programChange,
                          );
                        } else if (_isTimbreSelect) {
                          editor.selectCombiTimbreProgram(
                            widget.targetTimbreIndex!,
                            bankCode: v.bankCode,
                            programName: v.name,
                            category: v.category,
                            subCategory: v.subCategory,
                            msb: v.msb,
                            lsb: v.lsb,
                            pc: v.programChange,
                          );
                        } else {
                          editor.selectPatchDisplay(
                            category: v.category,
                            subCategory: v.subCategory,
                            bankCode: v.bankCode,
                            name: v.name,
                            mode: v.mode,
                            msb: v.msb,
                            lsb: v.lsb,
                            pc: v.programChange,
                          );
                        }
                      }

                      return InkWell(
                        borderRadius: BorderRadius.circular(9),
                        onTap: applyVoice,
                        onDoubleTap: () {
                          applyVoice();
                          Navigator.of(context).pop();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: isSel ? const Color(0xFF132E3F) : const Color(0xFF171E2E),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: isSel ? accent : const Color(0xFF25324B),
                              width: isSel ? 1.7 : 0.9,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    v.bankCode,
                                    style: TextStyle(
                                      color: accent,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      v.subCategory.isNotEmpty ? '${v.category} · ${v.subCategory}' : v.category,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white60,
                                        fontSize: 8.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 3),
                                  CardCornerRatingIndicator(
                                    rating: itemRating,
                                    isUserEdited: itemUserRated,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                v.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),

                // Footer dengan tombol BACK (kembalikan ke previousValue) & OK di kanan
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
                          if (_previousVoice != null && _previousVoice!.bankCode != activeBankCode) {
                            final pv = _previousVoice!;
                            if (_isSeqTrackSelect) {
                              editor.selectSeqTrackProgram(
                                widget.targetSeqTrackIndex!,
                                bankCode: pv.bankCode,
                                programName: pv.name,
                                category: pv.category,
                                subCategory: pv.subCategory,
                                msb: pv.msb,
                                lsb: pv.lsb,
                                pc: pv.programChange,
                              );
                            } else if (_isTimbreSelect) {
                              editor.selectCombiTimbreProgram(
                                widget.targetTimbreIndex!,
                                bankCode: pv.bankCode,
                                programName: pv.name,
                                category: pv.category,
                                subCategory: pv.subCategory,
                                msb: pv.msb,
                                lsb: pv.lsb,
                                pc: pv.programChange,
                              );
                            } else {
                              editor.selectPatchDisplay(
                                category: pv.category,
                                subCategory: pv.subCategory,
                                bankCode: pv.bankCode,
                                name: pv.name,
                                mode: pv.mode,
                                msb: pv.msb,
                                lsb: pv.lsb,
                                pc: pv.programChange,
                              );
                            }
                          }
                          Navigator.of(context).pop();
                        },
                        icon: const Icon(Icons.arrow_back, size: 16),
                        label: const Text('BACK', style: TextStyle(fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Aktif: $activeBankCode — $activePatchName · Double-tap = OK',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white60, fontSize: 11),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF00E5FF),
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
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
      },
    );
  }
}

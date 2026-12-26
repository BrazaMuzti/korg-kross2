import 'package:flutter/material.dart';

import '../../core/kross2/kross2_effects_catalog.dart';
import '../../services/patch_rating_service.dart';

/// Item generik untuk [WideGridPickerDialog] (pola UI lebar multi-kolom seperti `Browse Prog`).
class WideGridPickerItem<T> {
  final T value;
  final String title;
  final String? code;
  final String? category;
  final String? subtitle;
  final bool enabled;
  final String? disabledBadge;
  final Color? accentColor;

  const WideGridPickerItem({
    required this.value,
    required this.title,
    this.code,
    this.category,
    this.subtitle,
    this.enabled = true,
    this.disabledBadge,
    this.accentColor,
  });
}

/// Membuka dialog pemilih melebar (wide modal/grid view) seperti `Browse Prog`
/// dengan pencarian real-time, filter kategori opsional, dan grid multi-kolom.
Future<T?> showWideGridPickerDialog<T>({
  required BuildContext context,
  required String title,
  required List<WideGridPickerItem<T>> items,
  required T selectedValue,
  List<String>? categories,
  String initialCategory = 'ALL',
  String searchHint = 'Cari item...',
  Color accentColor = const Color(0xFF00E5FF),
  IconData icon = Icons.grid_view_rounded,
  bool showHideDisabledToggle = false,
  bool initialHideDisabled = false,
  String hideDisabledLabel = 'Sembunyikan item nonaktif',
  WideGridPickerItem<T>? quickSelectChipItem,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: true,
    builder: (_) => WideGridPickerDialog<T>(
      title: title,
      items: items,
      selectedValue: selectedValue,
      categories: categories,
      initialCategory: initialCategory,
      searchHint: searchHint,
      accentColor: accentColor,
      icon: icon,
      showHideDisabledToggle: showHideDisabledToggle,
      initialHideDisabled: initialHideDisabled,
      hideDisabledLabel: hideDisabledLabel,
      quickSelectChipItem: quickSelectChipItem,
    ),
  );
}

/// Membuka pemilih efek IFX/MFX melebar (gaya `Browse Prog`) yang menyesuaikan aturan
/// ketersediaan slot hardware Korg KROSS 2 secara otomatis:
/// - `P-IFX1`–`P-IFX4`: `000`, `S01`–`S63`, `D00`–`D13` (`S64`–`S120` disembunyikan/dinonaktifkan)
/// - `P-IFX5`: `000`, `S01`–`S63` (tanpa Double Size `D00`–`D13` & `S64`–`S120` dinonaktifkan)
/// - `P-MFX1`: `000`, `S01`–`S87`, `D00`–`D13` (`S88`–`S120` difilter keluar)
/// - `P-MFX2`: `000`, `S01`–`S120` (Single Size only; Double Size `D00`–`D13` difilter keluar)
/// - Grid dimulai berurutan dari `S01` (`000: No Effect` tersedia di chip cepat & ujung akhir).
Future<int?> showWideEffectPickerDialog({
  required BuildContext context,
  required String slotLabel,
  required int selectedEffectId,
  required bool isMfx,
  required bool allowDoubleSize,
  String initialCategory = 'ALL',
  Color accentColor = const Color(0xFF00E5FF),
}) {
  final normSlot = slotLabel.trim().toUpperCase();
  final resolvedSlot = normSlot.isNotEmpty
      ? normSlot
      : (isMfx ? (allowDoubleSize ? 'MFX1' : 'MFX2') : (allowDoubleSize ? 'IFX1' : 'IFX5'));
  final effectiveAllowDouble = resolvedSlot == 'MFX2' || resolvedSlot == 'IFX5'
      ? false
      : allowDoubleSize;
  final isMfxSlot = isMfx || resolvedSlot.startsWith('MFX');

  final categories = Kross2Catalog.categoriesForSlot(
    allowDoubleSize: effectiveAllowDouble,
    slotName: resolvedSlot,
  );
  final safeInitCat = categories.contains(initialCategory) ? initialCategory : 'ALL';

  WideGridPickerItem<int> toPickerItem(Kross2EffectEntry e) {
    final supportedOnSlot = isMfxSlot
        ? Kross2Catalog.isEffectAllowedForSlot(resolvedSlot, e.id)
        : Kross2Catalog.isSupportedOnIfx(e.id);
    final baseSub = e.isDoubleSize ? 'Double Size (2x)' : e.category;
    return WideGridPickerItem<int>(
      value: e.id,
      code: e.code,
      title: e.name,
      category: e.category,
      subtitle: e.verified ? '✓ $baseSub' : baseSub,
      enabled: supportedOnSlot,
      disabledBadge: supportedOnSlot ? null : 'NONAKTIF DI IFX (S64–S120)',
      accentColor: e.isDoubleSize ? const Color(0xFFE040FB) : accentColor,
    );
  }

  final noEffectEntry = Kross2Catalog.effectById(0);
  final noEffectItem = toPickerItem(noEffectEntry);

  // Filter sesuai slot hardware:
  // - MFX1: hanya S01..S87 + D00..D13
  // - MFX2: hanya S01..S120 (tanpa D00..D13)
  // - IFX1..4: S01..S63 + D00..D13 (S64..S120 ditandai disabled & disembunyikan default)
  // - IFX5: S01..S63 (tanpa D00..D13; S64..S120 ditandai disabled & disembunyikan default)
  final orderedEffects = Kross2Catalog.ifxMfxEffects
      .where((e) {
        if (e.id == 0) return false;
        if (!effectiveAllowDouble && e.isDoubleSize) return false;
        if (isMfxSlot) {
          return Kross2Catalog.isEffectAllowedForSlot(resolvedSlot, e.id);
        }
        return true;
      })
      .map(toPickerItem)
      .toList();
  orderedEffects.add(noEffectItem);

  return showWideGridPickerDialog<int>(
    context: context,
    title: 'SELECT EFFECT · $slotLabel',
    items: orderedEffects,
    selectedValue: selectedEffectId,
    categories: categories,
    initialCategory: safeInitCat,
    searchHint: 'Cari kode (S01, D09) atau nama efek...',
    accentColor: accentColor,
    icon: Icons.auto_fix_high,
    showHideDisabledToggle: !isMfxSlot,
    initialHideDisabled: !isMfxSlot,
    hideDisabledLabel: 'Sembunyikan S64–S120 (Non-IFX)',
    quickSelectChipItem: noEffectItem,
  );
}

class WideGridPickerDialog<T> extends StatefulWidget {
  final String title;
  final List<WideGridPickerItem<T>> items;
  final T selectedValue;
  final List<String>? categories;
  final String initialCategory;
  final String searchHint;
  final Color accentColor;
  final IconData icon;
  final bool showHideDisabledToggle;
  final bool initialHideDisabled;
  final String hideDisabledLabel;
  final WideGridPickerItem<T>? quickSelectChipItem;

  const WideGridPickerDialog({
    super.key,
    required this.title,
    required this.items,
    required this.selectedValue,
    this.categories,
    this.initialCategory = 'ALL',
    this.searchHint = 'Cari...',
    this.accentColor = const Color(0xFF00E5FF),
    this.icon = Icons.grid_view_rounded,
    this.showHideDisabledToggle = false,
    this.initialHideDisabled = false,
    this.hideDisabledLabel = 'Sembunyikan item nonaktif',
    this.quickSelectChipItem,
  });

  @override
  State<WideGridPickerDialog<T>> createState() => _WideGridPickerDialogState<T>();
}

class _WideGridPickerDialogState<T> extends State<WideGridPickerDialog<T>> {
  late String _selectedCategory;
  late bool _hideDisabled;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _selectedCategory = widget.initialCategory;
    _hideDisabled = widget.initialHideDisabled;
  }

  String _ratingKeyFor(WideGridPickerItem<T> item) =>
      'wide:${widget.title}:${item.code ?? ""}:${item.title}';

  @override
  Widget build(BuildContext context) {
    final ratings = PatchRatingService.instance;
    final screen = MediaQuery.of(context).size;
    final isLandscape = screen.width > screen.height;
    final dialogW = (screen.width * 0.94).clamp(320.0, 1040.0);
    final dialogH = (screen.height * 0.84).clamp(400.0, 740.0);
    final q = _query.trim().toLowerCase();

    final filtered = widget.items.where((item) {
      if (_hideDisabled && !item.enabled) return false;
      if (widget.categories != null &&
          _selectedCategory.toUpperCase() != 'ALL' &&
          (item.category ?? '').toUpperCase() != _selectedCategory.toUpperCase()) {
        return false;
      }
      if (q.isEmpty) return true;
      return item.title.toLowerCase().contains(q) ||
          (item.code?.toLowerCase().contains(q) ?? false) ||
          (item.category?.toLowerCase().contains(q) ?? false) ||
          (item.subtitle?.toLowerCase().contains(q) ?? false);
    }).toList();

    final cols = dialogW >= 880
        ? 5
        : (dialogW >= 680 ? 4 : (dialogW >= 480 ? 3 : 2));

    WideGridPickerItem<T>? activeItem;
    for (final it in widget.items) {
      if (it.value == widget.selectedValue) {
        activeItem = it;
        break;
      }
    }
    activeItem ??= filtered.isNotEmpty ? filtered.first : null;

    return ListenableBuilder(
      listenable: ratings,
      builder: (context, _) {
        final activeCat = _selectedCategory.toUpperCase() != 'ALL'
            ? _selectedCategory
            : (activeItem?.category ?? widget.title);
        final activeKey = activeItem != null
            ? _ratingKeyFor(activeItem)
            : 'wide:${widget.title}:none';
        final activeRating = ratings.ratingFor(
          activeKey,
          name: activeItem?.title ?? widget.title,
          category: activeCat,
        );
        final activeEdited = ratings.isUserRated(activeKey);

        return Dialog(
          backgroundColor: const Color(0xFF101521),
          insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: widget.accentColor, width: 1.1),
          ),
          child: SizedBox(
            width: dialogW,
            height: dialogH,
            child: Column(
              children: [
                // Header + Top-Center Category Icon & 1-5★ Rating + Live Search
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 5),
                  child: Row(
                    children: [
                      Icon(widget.icon, color: widget.accentColor, size: 18),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${widget.title} (${filtered.length})',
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
                      if (activeItem != null) ...[
                        HeaderCategoryRatingBadge(
                          icon: PatchRatingService.iconForCategory(
                            activeCat,
                            name: activeItem.title,
                          ),
                          accentColor: widget.accentColor,
                          rating: activeRating,
                          isUserEdited: activeEdited,
                          tooltip: 'Rating ${activeItem.code ?? ""} ${activeItem.title}',
                          onRate: (stars) => ratings.setRating(activeKey, stars),
                        ),
                        const SizedBox(width: 6),
                      ],
                      SizedBox(
                        width: (dialogW * 0.26).clamp(88.0, 230.0),
                        height: 32,
                        child: TextField(
                          autofocus: false,
                          style: const TextStyle(fontSize: 11.5),
                          decoration: InputDecoration(
                            hintText: isLandscape ? widget.searchHint : 'Cari...',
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
                      ),
                    ],
                  ),
                ),

                // Category Filter Chips (1 baris di Landscape, Wrap rapi di Portrait)
                if (widget.categories != null && widget.categories!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 5),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: isLandscape
                          ? SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: _buildCategoryControls(context),
                              ),
                            )
                          : Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: _buildCategoryControls(context, spaced: false),
                            ),
                    ),
                  ),

                // Multi-Column Grid (ukuran kotak 58px tetap + indikator bintang sudut kanan atas)
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(
                          child: Text(
                            'Tidak ada item yang cocok dengan pencarian/kategori.',
                            style: TextStyle(color: Colors.white54, fontSize: 12.5),
                          ),
                        )
                      : GridView.builder(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: cols,
                            mainAxisExtent: 58,
                            mainAxisSpacing: 6,
                            crossAxisSpacing: 6,
                          ),
                          itemCount: filtered.length,
                          itemBuilder: (_, idx) {
                            final item = filtered[idx];
                            final isSel = item.value == widget.selectedValue;
                            final itemAccent = item.accentColor ?? widget.accentColor;
                            final itemKey = _ratingKeyFor(item);
                            final itemRating = ratings.ratingFor(
                              itemKey,
                              name: item.title,
                              category: item.category ?? '',
                            );
                            final itemEdited = ratings.isUserRated(itemKey);

                            return Opacity(
                              opacity: item.enabled ? 1.0 : 0.34,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(9),
                                onTap: item.enabled ? () => Navigator.of(context).pop(item.value) : null,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: !item.enabled
                                        ? const Color(0xFF121015)
                                        : isSel
                                            ? const Color(0xFF132E3F)
                                            : const Color(0xFF171E2E),
                                    borderRadius: BorderRadius.circular(9),
                                    border: Border.all(
                                      color: !item.enabled
                                          ? const Color(0xFF3E262B)
                                          : isSel
                                              ? itemAccent
                                              : const Color(0xFF25324B),
                                      width: isSel ? 1.7 : 0.9,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Row(
                                        children: [
                                          if (item.code != null) ...[
                                            Text(
                                              item.code!,
                                              style: TextStyle(
                                                color: item.enabled ? itemAccent : Colors.redAccent.shade100,
                                                fontSize: 10,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                            const SizedBox(width: 5),
                                          ],
                                          Expanded(
                                            child: Text(
                                              item.disabledBadge ?? item.subtitle ?? '',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: item.enabled ? Colors.white54 : Colors.redAccent.shade100,
                                                fontSize: 8.5,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 3),
                                          CardCornerRatingIndicator(
                                            rating: itemRating,
                                            isUserEdited: itemEdited,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: item.enabled ? Colors.white : Colors.white54,
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),

                // Footer
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0B0F17),
                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Klik item untuk memilih langsung · item redup tidak tersedia di slot ini',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: Colors.white54),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close, size: 15),
                        label: const Text('TUTUP'),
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

  List<Widget> _buildCategoryControls(BuildContext context, {bool spaced = true}) {
    final widgets = <Widget>[
      ...widget.categories!.map((cat) {
        final active = _selectedCategory.toUpperCase() == cat.toUpperCase();
        final isDouble = cat == 'Double Size';
        final chipColor = isDouble ? const Color(0xFFE040FB) : widget.accentColor;
        return ChoiceChip(
          visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          labelPadding: const EdgeInsets.symmetric(horizontal: 5),
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 0),
          label: Text(cat, style: const TextStyle(fontSize: 10.0)),
          selected: active,
          selectedColor: chipColor,
          backgroundColor: const Color(0xFF171E2E),
          labelStyle: TextStyle(
            color: active ? Colors.black : (isDouble ? const Color(0xFFE040FB) : Colors.white70),
            fontWeight: FontWeight.bold,
          ),
          onSelected: (_) => setState(() => _selectedCategory = cat),
        );
      }),
      if (widget.showHideDisabledToggle)
        FilterChip(
          visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          selected: _hideDisabled,
          selectedColor: const Color(0xFFFFC107).withValues(alpha: 0.25),
          checkmarkColor: const Color(0xFFFFC107),
          backgroundColor: const Color(0xFF171E2E),
          label: Text(
            widget.hideDisabledLabel,
            style: const TextStyle(fontSize: 10.0, fontWeight: FontWeight.w700),
          ),
          onSelected: (v) => setState(() => _hideDisabled = v),
        ),
      if (widget.quickSelectChipItem != null)
        Builder(
          builder: (_) {
            final qItem = widget.quickSelectChipItem!;
            final isSel = qItem.value == widget.selectedValue;
            final chipText = qItem.code != null
                ? '${qItem.code}: ${qItem.title}'
                : qItem.title;
            return ChoiceChip(
              key: const ValueKey('wide_picker_quick_select_chip'),
              visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              avatar: Icon(
                Icons.block,
                size: 13,
                color: isSel ? Colors.black : Colors.white70,
              ),
              selected: isSel,
              selectedColor: const Color(0xFFFFC107),
              backgroundColor: const Color(0xFF1C2233),
              side: BorderSide(
                color: isSel ? const Color(0xFFFFC107) : const Color(0xFF394867),
              ),
              label: Text(
                chipText,
                style: TextStyle(
                  fontSize: 10.0,
                  fontWeight: FontWeight.w900,
                  color: isSel ? Colors.black : Colors.white,
                ),
              ),
              onSelected: (_) => Navigator.of(context).pop(qItem.value),
            );
          },
        ),
    ];
    if (!spaced) return widgets;
    return [
      for (int i = 0; i < widgets.length; i++) ...[
        if (i > 0) const SizedBox(width: 4),
        widgets[i],
      ],
    ];
  }
}

import 'package:flutter/material.dart';

import '../../services/patch_rating_service.dart';

/// Item generik untuk Adaptive Multi-Column Grid Picker.
class PickerGridItem<T> {
  final T value;
  final String code;
  final String title;
  final String category;
  final String? badge;
  final Widget? leading;

  const PickerGridItem({
    required this.value,
    required this.code,
    required this.title,
    required this.category,
    this.badge,
    this.leading,
  });
}

/// Popup pemilih Adaptive Multi-Column Grid (2–3 kolom di HP, 4–6 kolom di Tablet/Desktop)
/// lengkap dengan Live Search, Ikon Kategori + Rating Bintang (1–5★) persisten di header tengah,
/// indikator bintang sudut kartu, Filter Kategori (1 baris di Landscape), live audition, dan BACK/OK.
Future<T?> showMultiColumnPicker<T>({
  required BuildContext context,
  required String title,
  required List<PickerGridItem<T>> items,
  T? selectedValue,
  List<String>? categories,
  ValueChanged<T>? onSelectLive,
}) {
  return showDialog<T>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _MultiColumnPickerDialog<T>(
      title: title,
      items: items,
      selectedValue: selectedValue,
      categories: categories,
      onSelectLive: onSelectLive,
    ),
  );
}

class _MultiColumnPickerDialog<T> extends StatefulWidget {
  final String title;
  final List<PickerGridItem<T>> items;
  final T? selectedValue;
  final List<String>? categories;
  final ValueChanged<T>? onSelectLive;

  const _MultiColumnPickerDialog({
    required this.title,
    required this.items,
    this.selectedValue,
    this.categories,
    this.onSelectLive,
  });

  @override
  State<_MultiColumnPickerDialog<T>> createState() =>
      _MultiColumnPickerDialogState<T>();
}

class _MultiColumnPickerDialogState<T>
    extends State<_MultiColumnPickerDialog<T>> {
  String _query = '';
  late String _selectedCat;
  T? _previousValue;
  T? _currentSelected;

  @override
  void initState() {
    super.initState();
    _previousValue = widget.selectedValue;
    _currentSelected = widget.selectedValue;
    _selectedCat = (widget.categories != null && widget.categories!.isNotEmpty)
        ? widget.categories!.first
        : 'All';
  }

  String _ratingKeyFor(PickerGridItem<T> item) =>
      'picker:${widget.title}:${item.code}:${item.title}';

  void _handleBack() {
    if (_previousValue != null && _previousValue != _currentSelected) {
      widget.onSelectLive?.call(_previousValue as T);
    }
    Navigator.of(context).pop(null);
  }

  void _handleOk() {
    Navigator.of(context).pop(_currentSelected);
  }

  @override
  Widget build(BuildContext context) {
    final ratings = PatchRatingService.instance;
    final screen = MediaQuery.of(context).size;
    final isLandscape = screen.width > screen.height;
    final dialogW = (screen.width * 0.92).clamp(320.0, 980.0);
    final dialogH = (screen.height * 0.84).clamp(400.0, 740.0);

    final cats = widget.categories ??
        ['All', ...{for (final it in widget.items) it.category}];

    final q = _query.trim().toLowerCase();
    final isAllCat = _selectedCat.toUpperCase() == 'ALL';
    final filtered = widget.items.where((it) {
      if (!isAllCat && it.category.toUpperCase() != _selectedCat.toUpperCase()) {
        return false;
      }
      if (q.isEmpty) return true;
      return it.title.toLowerCase().contains(q) ||
          it.code.toLowerCase().contains(q) ||
          it.category.toLowerCase().contains(q) ||
          (it.badge?.toLowerCase().contains(q) ?? false);
    }).toList();

    final cols = dialogW >= 820
        ? 5
        : (dialogW >= 620 ? 4 : (dialogW >= 440 ? 3 : 2));

    PickerGridItem<T>? activeItem;
    for (final it in widget.items) {
      if (it.value == _currentSelected) {
        activeItem = it;
        break;
      }
    }
    activeItem ??= filtered.isNotEmpty ? filtered.first : null;

    return ListenableBuilder(
      listenable: ratings,
      builder: (context, _) {
        final activeCat = !isAllCat
            ? _selectedCat
            : (activeItem?.category ?? widget.title);
        final activeKey = activeItem != null
            ? _ratingKeyFor(activeItem)
            : 'picker:${widget.title}:none';
        final activeRating = ratings.ratingFor(
          activeKey,
          name: activeItem?.title ?? widget.title,
          category: activeCat,
        );
        final activeEdited = ratings.isUserRated(activeKey);

        Widget buildCatChip(String cat) {
          final active = _selectedCat.toUpperCase() == cat.toUpperCase();
          final isUser = cat.toUpperCase() == 'USER';
          return ChoiceChip(
            visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            labelPadding: const EdgeInsets.symmetric(horizontal: 5),
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 0),
            label: Text(
              isLandscape ? PatchRatingService.shortCategoryLabel(cat) : cat,
              style: const TextStyle(fontSize: 10.0),
            ),
            selected: active,
            selectedColor: isUser ? const Color(0xFFFFC107) : const Color(0xFF00E5FF),
            backgroundColor: const Color(0xFF171E2E),
            labelStyle: TextStyle(
              color: active ? Colors.black : (isUser ? const Color(0xFFFFC107) : Colors.white70),
              fontWeight: FontWeight.bold,
            ),
            onSelected: (_) => setState(() => _selectedCat = cat),
          );
        }

        return Dialog(
          backgroundColor: const Color(0xFF101521),
          insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFF28354E)),
          ),
          child: SizedBox(
            width: dialogW,
            height: dialogH,
            child: Column(
              children: [
                // Header + Top-Center Active Icon & 1-5★ Rating + Live Search
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 5),
                  child: Row(
                    children: [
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
                          accentColor: const Color(0xFF00E5FF),
                          rating: activeRating,
                          isUserEdited: activeEdited,
                          tooltip: 'Rating ${activeItem.code}: ${activeItem.title}',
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
                            hintText: 'Cari...',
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
                // Category Chips (1 baris di Landscape, Wrap rapi di Portrait)
                if (cats.length > 2)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 4),
                    child: isLandscape
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  for (int idx = 0; idx < cats.length; idx++) ...[
                                    if (idx > 0) const SizedBox(width: 4),
                                    buildCatChip(cats[idx]),
                                  ],
                                ],
                              ),
                            ),
                          )
                        : Align(
                            alignment: Alignment.centerLeft,
                            child: Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: cats.map(buildCatChip).toList(),
                            ),
                          ),
                  ),
                // Multi-Column Responsive Grid (ukuran kotak 54px tetap + indikator bintang sudut)
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: filtered.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      crossAxisSpacing: 6,
                      mainAxisSpacing: 6,
                      mainAxisExtent: 54,
                    ),
                    itemBuilder: (ctx, i) {
                      final item = filtered[i];
                      final isSel = item.value == _currentSelected;
                      final itemKey = _ratingKeyFor(item);
                      final itemRating = ratings.ratingFor(
                        itemKey,
                        name: item.title,
                        category: item.category,
                      );
                      final itemEdited = ratings.isUserRated(itemKey);

                      return InkWell(
                        borderRadius: BorderRadius.circular(9),
                        onTap: () {
                          setState(() => _currentSelected = item.value);
                          widget.onSelectLive?.call(item.value);
                        },
                        onDoubleTap: () {
                          setState(() => _currentSelected = item.value);
                          widget.onSelectLive?.call(item.value);
                          Navigator.of(context).pop(item.value);
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: isSel
                                ? const Color(0xFF123244)
                                : const Color(0xFF171E2E),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: isSel
                                  ? const Color(0xFF00E5FF)
                                  : const Color(0xFF25324B),
                              width: isSel ? 1.6 : 0.9,
                            ),
                          ),
                          child: Row(
                            children: [
                              if (item.leading != null) ...[
                                item.leading!,
                                const SizedBox(width: 6),
                              ],
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          item.code,
                                          style: const TextStyle(
                                            color: Color(0xFF00E5FF),
                                            fontSize: 10,
                                            fontWeight: FontWeight.w900,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Expanded(
                                          child: Text(
                                            item.badge != null && item.badge!.isNotEmpty
                                                ? '${item.category} · ${item.badge!}'
                                                : (item.category.trim().toLowerCase() ==
                                                        item.title.trim().toLowerCase()
                                                    ? ''
                                                    : item.category),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Color(0xFFFFC107),
                                              fontSize: 8.5,
                                              fontWeight: FontWeight.bold,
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
                                    Text(
                                      item.title,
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
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                // Footer dengan tombol BACK di sebelah kiri!
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: const BoxDecoration(
                    color: Color(0xFF0B0F17),
                    borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
                  ),
                  child: Row(
                    children: [
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        onPressed: _handleBack,
                        icon: const Icon(Icons.arrow_back, size: 15),
                        label: const Text('BACK', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Total: ${filtered.length} · Double-tap = OK',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white54, fontSize: 10.5),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF00E5FF),
                          foregroundColor: Colors.black,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        ),
                        onPressed: _handleOk,
                        icon: const Icon(Icons.check, size: 15),
                        label: const Text('OK', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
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

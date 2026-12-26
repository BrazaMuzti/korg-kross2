import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Layanan Rating Bintang (1–5★) persisten untuk Program, Combi, Arpeggio Pattern,
/// Drum Pattern, Multisample, dan Efek IFX/MFX.
///
/// - Jika pengguna belum pernah mengedit rating suatu item, menghasilkan
///   *default auto-rating* cerdas (5★ Favorites/Andalan, 4★ suara utama, 3★ default,
///   1–2★ SFX / InitProg).
/// - Jika pengguna mengedit rating via widget bintang di header popup, disimpan
///   permanen secara lintas-platform (Linux, Windows, Android) ke `user_patch_ratings.json`.
class PatchRatingService extends ChangeNotifier {
  PatchRatingService._();
  static final PatchRatingService instance = PatchRatingService._();

  static const String _fileName = 'user_patch_ratings.json';
  final Map<String, int> _userRatings = <String, int>{};
  bool _initialized = false;
  File? _overrideStorageFile;

  bool get isInitialized => _initialized;
  Map<String, int> get userRatings => Map.unmodifiable(_userRatings);

  /// Override lokasi file penyimpanan (khusus unit test).
  @visibleForTesting
  void setTestStorageFile(File? file) {
    _overrideStorageFile = file;
    _initialized = false;
  }

  /// Reset memori & file penyimpanan (khusus unit test).
  @visibleForTesting
  Future<void> clearAllForTest() async {
    _userRatings.clear();
    final f = _resolveStorageFile();
    if (f != null && await f.exists()) {
      await f.delete();
    }
    notifyListeners();
  }

  File? _resolveStorageFile() {
    if (_overrideStorageFile != null) return _overrideStorageFile;
    if (kIsWeb) return null;
    try {
      String? baseDir;
      if (Platform.isAndroid) {
        final home = Platform.environment['HOME'];
        if (home != null && home.isNotEmpty) {
          baseDir = home;
        } else {
          baseDir = Directory.systemTemp.path;
        }
      } else if (Platform.isWindows) {
        baseDir = Platform.environment['APPDATA'] ??
            Platform.environment['USERPROFILE'] ??
            Directory.current.path;
      } else {
        baseDir = Platform.environment['XDG_CONFIG_HOME'] ??
            (Platform.environment['HOME'] != null
                ? '${Platform.environment['HOME']}/.config'
                : Directory.current.path);
      }
      final dir = Directory('$baseDir/kross2_controller');
      if (!dir.existsSync()) {
        dir.createSync(recursive: true);
      }
      return File('${dir.path}/$_fileName');
    } catch (_) {
      return null;
    }
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    final file = _resolveStorageFile();
    if (file == null) return;
    try {
      if (await file.exists()) {
        final raw = await file.readAsString();
        if (raw.trim().isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is Map) {
            for (final entry in decoded.entries) {
              final val = entry.value;
              if (val is num) {
                _userRatings[entry.key.toString()] = val.toInt().clamp(1, 5);
              }
            }
          }
        }
      }
    } catch (_) {
      // Abaikan jika file korup / izin terbatas
    }
    notifyListeners();
  }

  Future<void> _persist() async {
    final file = _resolveStorageFile();
    if (file == null) return;
    try {
      await file.parent.create(recursive: true);
      await file.writeAsString(jsonEncode(_userRatings));
    } catch (_) {
      // Abaikan error I/O non-fatal
    }
  }

  bool isUserRated(String key) => _userRatings.containsKey(key);

  /// Mengembalikan rating 1..5 (rating tersimpan user jika ada, atau auto-rating default).
  int ratingFor(
    String key, {
    required String name,
    String category = '',
    bool isFavorite = false,
  }) {
    final saved = _userRatings[key];
    if (saved != null) return saved.clamp(1, 5);
    return computeDefaultAutoRating(
      name: name,
      category: category,
      isFavorite: isFavorite,
    );
  }

  Future<void> setRating(String key, int stars) async {
    final clamped = stars.clamp(1, 5);
    _userRatings[key] = clamped;
    notifyListeners();
    await _persist();
  }

  /// Auto-rating default cerdas bila belum diedit user:
  /// - 5★ : Favorites / patch andalan (Grand, Concert, SGX, Stage EP, Worship, B3, Rock Kit, dll.)
  /// - 4★ : Suara instrumen utama (Piano, E.Piano, Organ, Strings, Guitar, Bass, Brass, Pad, Lead, Drum)
  /// - 3★ : Default umum
  /// - 2★ : SFX / Noise / Hit / SE
  /// - 1★ : InitProg / InitCombi / InitArpPattern / Off / Empty / No Effect
  static int computeDefaultAutoRating({
    required String name,
    String category = '',
    bool isFavorite = false,
  }) {
    final n = name.trim().toUpperCase();
    final c = category.trim().toUpperCase();

    if (n.isEmpty ||
        n.contains('INITPROG') ||
        n.contains('INITCOMBI') ||
        n.contains('INITARPPATTERN') ||
        n.contains('INIT ') ||
        n == 'INIT' ||
        n == 'OFF' ||
        n == 'NO EFFECT' ||
        n.contains('EMPTY')) {
      return 1;
    }

    if (isFavorite) return 5;

    const flagshipKeywords = [
      'GRAND',
      'CONCERT',
      'SGX',
      'GERMAN',
      'JAPANESE',
      'STAGE EP',
      'RHODES',
      'WURLY',
      'WORSHIP',
      'WARM PAD',
      'SYMPHONIC',
      'DRAWBAR',
      'B3',
      'JAZZ ORGAN',
      'SOLO VIOLIN',
      'STUDIO KIT',
      'ROCK KIT',
      'PRESET: UP',
      'PRESET: DOWN',
      'PRESET: ALT1',
      'POP & BALLAD 1',
    ];
    for (final kw in flagshipKeywords) {
      if (n.contains(kw)) return 5;
    }

    if (c.contains('SFX') ||
        c.contains('HIT') ||
        n.contains('SFX') ||
        n.contains('NOISE') ||
        n.contains('SE ') ||
        n.endsWith(' SE') ||
        n.contains('EXPLOSION') ||
        n.contains('LASER')) {
      return 2;
    }

    const mainCategories = [
      'PIANO',
      'E.PIANO',
      'ORGAN',
      'STRINGS',
      'BRASS',
      'GUITAR',
      'BASS',
      'SYNTH LEAD',
      'SYNTH PAD',
      'BELL',
      'DRUM',
      'KEYBOARD',
      'VOCAL',
      'POP',
      'ROCK',
      'BALLAD',
      'JAZZ',
      'PRESET',
      'CHORD',
    ];
    for (final mc in mainCategories) {
      if (c.contains(mc)) return 4;
    }

    return 3;
  }

  /// Ikon dinamis berdasarkan kategori atau nama instrumen/pattern aktif.
  static IconData iconForCategory(String category, {String name = ''}) {
    final c = '${category.toUpperCase()} ${name.toUpperCase()}';
    if (c.contains('USER')) return Icons.folder_special;
    if (c.contains('PIANO') || c.contains('KEYBOARD') || c.contains('CLAV')) {
      return Icons.piano;
    }
    if (c.contains('ORGAN') || c.contains('CHURCH') || c.contains('B3')) {
      return Icons.church;
    }
    if (c.contains('BELL') || c.contains('MALLET') || c.contains('VIBE')) {
      return Icons.notifications_active;
    }
    if (c.contains('STRING') || c.contains('ORCH') || c.contains('VIOLIN') || c.contains('CHOIR') || c.contains('VOCAL')) {
      return Icons.queue_music;
    }
    if (c.contains('BRASS') || c.contains('HORN') || c.contains('TRUMPET') || c.contains('SAX') || c.contains('WIND')) {
      return Icons.campaign;
    }
    if (c.contains('GUITAR') || c.contains('PLUCK') || c.contains('HARP')) {
      return Icons.music_note;
    }
    if (c.contains('BASS')) return Icons.graphic_eq;
    if (c.contains('DRUM') || c.contains('KIT') || c.contains('PERC')) {
      return Icons.album;
    }
    if (c.contains('SFX') || c.contains('HIT') || c.contains('EFFECT')) {
      return Icons.auto_awesome;
    }
    if (c.contains('ARP') || c.contains('PATTERN') || c.contains('PRESET')) {
      return Icons.grid_on_rounded;
    }
    if (c.contains('SYNTH') || c.contains('LEAD') || c.contains('PAD') || c.contains('MOTION')) {
      return Icons.waves;
    }
    return Icons.library_music;
  }

  /// Label kategori singkat agar muat dalam 1 baris di mode Landscape.
  static String shortCategoryLabel(String rawCategory, {int? userCount}) {
    final upper = rawCategory.trim().toUpperCase();
    return switch (upper) {
      'ALL' => 'All',
      'PIANO' => 'Piano',
      'E.PIANO' => 'E.Piano',
      'ORGAN' => 'Organ',
      'BELL' => 'Bell',
      'STRINGS' => 'Strings',
      'BRASS' => 'Brass',
      'SYNTH LEAD' => 'Lead',
      'SYNTH PAD' => 'Pad',
      'GUITAR' => 'Guitar',
      'BASS' => 'Bass',
      'DRUM/SFX' => 'Drum',
      'USER' => userCount != null ? 'User ($userCount)' : 'User',
      _ => rawCategory,
    };
  }
}

/// Widget Rating Bintang Interaktif (1–5★) ringkas untuk diletakkan di bagian atas-tengah header popup.
class HeaderCategoryRatingBadge extends StatelessWidget {
  final IconData icon;
  final Color accentColor;
  final int rating;
  final bool isUserEdited;
  final ValueChanged<int> onRate;
  final String? tooltip;

  const HeaderCategoryRatingBadge({
    super.key,
    required this.icon,
    required this.accentColor,
    required this.rating,
    required this.isUserEdited,
    required this.onRate,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? 'Klik bintang untuk memberi rating (1–5★)',
      child: Container(
        key: const ValueKey('popup_header_center_rating'),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFF0A0F1A),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isUserEdited
                ? const Color(0xFFFFC107).withValues(alpha: 0.75)
                : accentColor.withValues(alpha: 0.45),
            width: 0.9,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: accentColor),
            const SizedBox(width: 5),
            for (int star = 1; star <= 5; star++)
              GestureDetector(
                key: ValueKey('popup_rating_star_$star'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onRate(star),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.0),
                  child: Icon(
                    star <= rating ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: 14,
                    color: star <= rating
                        ? (isUserEdited ? const Color(0xFFFFD54F) : const Color(0xFFFFC107))
                        : Colors.white24,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Indikator bintang mungil di sudut kartu instrumen/pattern (tanpa mengubah ukuran box).
class CardCornerRatingIndicator extends StatelessWidget {
  final int rating;
  final bool isUserEdited;

  const CardCornerRatingIndicator({
    super.key,
    required this.rating,
    this.isUserEdited = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = rating >= 5
        ? const Color(0xFFFFD54F)
        : (rating >= 4
            ? const Color(0xFFFFC107)
            : (rating == 3 ? Colors.white54 : Colors.white30));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          isUserEdited ? Icons.star_rounded : Icons.star_half_rounded,
          size: 9.5,
          color: color,
        ),
        Text(
          '$rating',
          style: TextStyle(
            color: color,
            fontSize: 8.5,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }
}

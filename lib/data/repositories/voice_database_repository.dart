import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/voice_models.dart';

/// Entri Favorite Hardware Bank A–H (slot 0..127) yang disinkronkan dari KORG KROSS 2 & di-cache lokal.
class HardwareFavoriteEntry {
  final int index; // 0..127 (A01..H16)
  final String slotCode; // misal 'A01'..'H16'
  final String name;
  final String mode;
  final String bankCode;
  final String category;

  const HardwareFavoriteEntry({
    required this.index,
    required this.slotCode,
    required this.name,
    this.mode = 'PROG',
    this.bankCode = '',
    this.category = 'FAVORITES',
  });

  Map<String, dynamic> toJson() => {
        'index': index,
        'slotCode': slotCode,
        'name': name,
        'mode': mode,
        'bankCode': bankCode,
        'category': category,
      };

  factory HardwareFavoriteEntry.fromJson(Map<String, dynamic> m) => HardwareFavoriteEntry(
        index: (m['index'] as num?)?.toInt() ?? 0,
        slotCode: m['slotCode'] as String? ?? 'A01',
        name: m['name'] as String? ?? 'Favorite',
        mode: m['mode'] as String? ?? 'PROG',
        bankCode: m['bankCode'] as String? ?? '',
        category: m['category'] as String? ?? 'FAVORITES',
      );
}

/// Repository database suara internal Korg KROSS 2 (VNL v2 + Smart Local Cache Bank User & Favorites A–H).
class VoiceDatabaseRepository extends ChangeNotifier {
  List<KrossVoice> _factoryPrograms = [];
  List<KrossVoice> _userPrograms = [];
  List<KrossVoice> _factoryCombinations = [];
  List<KrossVoice> _userCombinations = [];
  List<KrossVoice> _drumKits = [];
  List<FactoryFavorite> _favorites = [];
  final Map<int, HardwareFavoriteEntry> _hardwareFavorites = {};
  List<ArpPatternPreset> _arpPatterns = [];
  List<DrumPatternPreset> _drumPatterns = [];
  List<DrumTrackProgram> _drumPrograms = [];
  List<MultisamplePreset> _multisamples = [];
  bool _loaded = false;
  bool _disposed = false;
  DateTime? _lastCacheUpdate;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  static const List<String> userBankLabels = [
    'User 0', 'User 1', 'User 2', 'User 3',
    'User 4', 'User 5', 'User 6', 'User 7',
  ];

  int _loadedUserFromHardwareCount = 0;
  int _loadedUserCombiCount = 0;

  /// Gabungan Program bawaan (VNL) + seluruh Bank User (`U000–U511`: User 0–7, LSB 6–13, PC 0–63) dari hardware/cache.
  List<KrossVoice> get programs => [..._factoryPrograms, ..._userPrograms];
  List<KrossVoice> get userPrograms => List.unmodifiable(_userPrograms);
  List<KrossVoice> get combinations => [..._factoryCombinations, ..._userCombinations];
  List<KrossVoice> get userCombinations => List.unmodifiable(_userCombinations);
  int get loadedUserProgramCount => _loadedUserFromHardwareCount;
  int get loadedUserCombiCount => _loadedUserCombiCount;
  List<KrossVoice> get drumKits => _drumKits;
  List<FactoryFavorite> get favorites => _favorites;
  Map<int, HardwareFavoriteEntry> get hardwareFavorites => Map.unmodifiable(_hardwareFavorites);
  List<ArpPatternPreset> get arpPatterns => _arpPatterns;
  List<DrumPatternPreset> get drumPatterns => _drumPatterns;
  List<DrumTrackProgram> get drumPrograms => _drumPrograms;
  List<MultisamplePreset> get multisamples => _multisamples;
  bool get isLoaded => _loaded;
  DateTime? get lastCacheUpdate => _lastCacheUpdate;

  List<String> get categories => const [
        'All', 'PIANO', 'E.PIANO', 'ORGAN', 'BELL', 'STRINGS',
        'BRASS', 'SYNTH LEAD', 'SYNTH PAD', 'GUITAR', 'BASS', 'DRUM/SFX', 'User',
      ];

  List<String> get multisampleCategories => const [
        'ALL', 'Keyboard', 'Organ', 'Bell/Mallet', 'Wind/Brass',
        'Vocal/Strings', 'Guitar/Bass', 'Synth/DWGS', 'Hit/SFX', 'Drum Wave',
      ];

  static const List<MultisamplePreset> _romSMultisamples = [
    MultisamplePreset(number: 0, code: '0000', name: 'KROSS Piano-mp', stereo: true, bank: 'RomS', category: 'Keyboard'),
    MultisamplePreset(number: 1, code: '0001', name: 'KROSS Piano-mf', stereo: true, bank: 'RomS', category: 'Keyboard'),
    MultisamplePreset(number: 2, code: '0002', name: 'KROSS Piano-f', stereo: true, bank: 'RomS', category: 'Keyboard'),
    MultisamplePreset(number: 3, code: '0003', name: 'Piano Damper', stereo: true, bank: 'RomS', category: 'Keyboard'),
    MultisamplePreset(number: 4, code: '0004', name: 'Acoustic Piano', stereo: true, bank: 'RomS', category: 'Keyboard'),
    MultisamplePreset(number: 5, code: '0005', name: 'Brass Ens4', stereo: true, bank: 'RomS', category: 'Wind/Brass'),
    MultisamplePreset(number: 6, code: '0006', name: 'Str Ensemble 2', stereo: true, bank: 'RomS', category: 'Vocal/Strings'),
  ];

  static final Map<String, List<MultisamplePreset>> _expansionBankStarts = {
    'KG1 M': const [
      MultisamplePreset(number: 0, code: '0000', name: 'A.Piano 1 mp -L', stereo: false, bank: 'KG1 M', category: 'Keyboard'),
      MultisamplePreset(number: 1, code: '0001', name: 'A.Piano 1 mp -R', stereo: false, bank: 'KG1 M', category: 'Keyboard'),
      MultisamplePreset(number: 2, code: '0002', name: 'A.Piano 1 mf -L', stereo: false, bank: 'KG1 M', category: 'Keyboard'),
      MultisamplePreset(number: 3, code: '0003', name: 'A.Piano 1 mf -R', stereo: false, bank: 'KG1 M', category: 'Keyboard'),
      MultisamplePreset(number: 4, code: '0004', name: 'A.Piano 1 f -L', stereo: false, bank: 'KG1 M', category: 'Keyboard'),
      MultisamplePreset(number: 5, code: '0005', name: 'A.Piano 1 f -R', stereo: false, bank: 'KG1 M', category: 'Keyboard'),
      MultisamplePreset(number: 6, code: '0006', name: 'A.Piano 1 ff -L', stereo: false, bank: 'KG1 M', category: 'Keyboard'),
      MultisamplePreset(number: 7, code: '0007', name: 'A.Piano 1 ff -R', stereo: false, bank: 'KG1 M', category: 'Keyboard'),
      MultisamplePreset(number: 8, code: '0008', name: 'Piano Damper -L', stereo: false, bank: 'KG1 M', category: 'Keyboard'),
      MultisamplePreset(number: 9, code: '0009', name: 'Piano Damper -R', stereo: false, bank: 'KG1 M', category: 'Keyboard'),
    ],
    'KG1 S': const [
      MultisamplePreset(number: 0, code: '0000', name: 'A.Piano 1 mp', stereo: true, bank: 'KG1 S', category: 'Keyboard'),
      MultisamplePreset(number: 1, code: '0001', name: 'A.Piano 1 mf', stereo: true, bank: 'KG1 S', category: 'Keyboard'),
      MultisamplePreset(number: 2, code: '0002', name: 'A.Piano 1 f', stereo: true, bank: 'KG1 S', category: 'Keyboard'),
      MultisamplePreset(number: 3, code: '0003', name: 'A.Piano 1 ff', stereo: true, bank: 'KG1 S', category: 'Keyboard'),
      MultisamplePreset(number: 4, code: '0004', name: 'Piano Damper', stereo: true, bank: 'KG1 S', category: 'Keyboard'),
    ],
    'KG2 M': [
      const MultisamplePreset(number: 0, code: '0000', name: 'E.P.-Mark I v1', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 1, code: '0001', name: 'E.P.-Mark I v2', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 2, code: '0002', name: 'E.P.-Mark I v3', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 3, code: '0003', name: 'E.P.-Mark I v4', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 4, code: '0004', name: 'E.P.-Mark I v5', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 5, code: '0005', name: 'E.P.-Mark I v6', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 6, code: '0006', name: 'E.P.-Mark V v7', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 7, code: '0007', name: 'E.P.-Mark V v8', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 8, code: '0008', name: 'E.P.-Mark V v1', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 9, code: '0009', name: 'E.P.-Mark V v2', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 10, code: '0010', name: 'E.P.-Mark V v3', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 11, code: '0011', name: 'E.P.-Mark V v4', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 12, code: '0012', name: 'E.P.-Mark V v5', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 13, code: '0013', name: 'E.P.-Mark V v6', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 14, code: '0014', name: 'E.P.-Mark V v7', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      const MultisamplePreset(number: 15, code: '0015', name: 'E.P.-Mark V v8', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
      for (int i = 16; i <= 30; i++)
        MultisamplePreset(
          number: i,
          code: i.toString().padLeft(4, '0'),
          name: 'KG2 M #${i.toString().padLeft(3, '0')}',
          stereo: false,
          bank: 'KG2 M',
          category: 'Keyboard',
        ),
      const MultisamplePreset(number: 31, code: '0031', name: 'E.P.-200A v8', stereo: false, bank: 'KG2 M', category: 'Keyboard'),
    ],
    'KG4 M': [
      const MultisamplePreset(number: 0, code: '0000', name: 'Kalimba 2', stereo: false, bank: 'KG4 M', category: 'Bell/Mallet'),
      for (int i = 1; i <= 32; i++)
        MultisamplePreset(
          number: i,
          code: i.toString().padLeft(4, '0'),
          name: 'KG4 M #${i.toString().padLeft(3, '0')}',
          stereo: false,
          bank: 'KG4 M',
          category: 'Bell/Mallet',
        ),
      const MultisamplePreset(number: 33, code: '0033', name: 'Industry Set', stereo: false, bank: 'KG4 M', category: 'Hit/SFX'),
    ],
    'KG4 S': const [
      MultisamplePreset(number: 0, code: '0000', name: 'Hype Saw', stereo: true, bank: 'KG4 S', category: 'Synth/DWGS'),
    ],
  };

  /// Mengembalikan daftar multisample sesuai bank Korg Kross 2 (`RomM`, `RomS`, `KG1 M`, `KG1 S`, `KG2 M`, `KG4 M`, `KG4 S`).
  List<MultisamplePreset> multisamplesForBank(String bank) {
    final normalized = bank == 'KG4S'
        ? 'KG4 S'
        : (bank == 'Stereo' ? 'RomS' : (bank == 'Mono' ? 'RomM' : bank));
    if (normalized == 'RomS') return _romSMultisamples;
    if (_expansionBankStarts.containsKey(normalized)) {
      return _expansionBankStarts[normalized]!;
    }
    return _multisamples;
  }

  static String slotCodeForFavIndex(int index) {
    const banks = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];
    final clamped = index.clamp(0, 127);
    final b = banks[clamped ~/ 16];
    final s = (clamped % 16) + 1;
    return '$b${s.toString().padLeft(2, '0')}';
  }

  Future<void> load() async {
    if (_loaded) return;
    final raw = await rootBundle.loadString('assets/data/kross2_voice_db.json');
    final map = jsonDecode(raw) as Map<String, dynamic>;

    _factoryPrograms = (map['programs'] as List<dynamic>? ?? [])
        .map((e) => KrossVoice.fromJson(e as Map<String, dynamic>))
        .toList();
    _factoryCombinations = (map['combinations'] as List<dynamic>? ?? [])
        .map((e) => KrossVoice.fromJson(e as Map<String, dynamic>))
        .toList();
    _drumKits = (map['drum_kits'] as List<dynamic>? ?? [])
        .map((e) => KrossVoice.fromDrumKitJson(e as Map<String, dynamic>))
        .toList();
    _favorites = (map['favorites'] as List<dynamic>? ?? [])
        .map((e) => FactoryFavorite.fromJson(e as Map<String, dynamic>))
        .toList();
    _arpPatterns = (map['arp_patterns'] as List<dynamic>? ?? [])
        .map((e) => ArpPatternPreset.fromJson(e as Map<String, dynamic>))
        .toList();
    _drumPatterns = (map['drum_patterns'] as List<dynamic>? ?? [])
        .map((e) => DrumPatternPreset.fromJson(e as Map<String, dynamic>))
        .toList();
    _drumPrograms = (map['drum_programs'] as List<dynamic>? ?? [])
        .map((e) => DrumTrackProgram.fromJson(e as Map<String, dynamic>))
        .toList();
    _multisamples = (map['multisamples'] as List<dynamic>? ?? [])
        .map((e) => MultisamplePreset.fromJson(e as Map<String, dynamic>))
        .toList();

    _initDefaultUserProgramsAndFavorites();
    _loadHardwareCacheFromDisk();

    _loaded = true;
    if (!_disposed) notifyListeners();
  }

  void _initDefaultUserProgramsAndFavorites() {
    // 8 Bank User Korg KROSS 2: User 0 (LSB 6) s/d User 7 (LSB 13), masing-masing 64 slot -> U000–U511
    _userPrograms = <KrossVoice>[];
    _userCombinations = <KrossVoice>[];
    for (int b = 0; b < userBankLabels.length; b++) {
      final bLabel = userBankLabels[b];
      final lsbVal = 6 + b; // 6=User 0 .. 13=User 7 (0x06..0x0D)
      for (int i = 0; i < 64; i++) {
        final slotNum = b * 64 + i; // 0..511
        final code = 'U${slotNum.toString().padLeft(3, '0')}';
        _userPrograms.add(
          KrossVoice(
            id: 'USER_$code',
            mode: 'PROG',
            category: 'User',
            subCategory: 'All',
            bankCode: code,
            bank: bLabel,
            msb: 0,
            lsb: lsbVal,
            programChange: i,
            name: '$code Initprog',
          ),
        );
        _userCombinations.add(
          KrossVoice(
            id: 'USER_COMBI_$code',
            mode: 'COMBI',
            category: 'User',
            subCategory: 'All',
            bankCode: code,
            bank: bLabel,
            msb: 0,
            lsb: lsbVal,
            programChange: i,
            name: '$code Initcombi',
          ),
        );
      }
    }

    // Seed Favorites Bank A–H (0..127) dari Factory Favorites A–D + placeholder E–H
    const banks = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H'];
    for (final f in _favorites) {
      if (f.slot.length >= 2) {
        final bIdx = banks.indexOf(f.slot[0]);
        final sNo = int.tryParse(f.slot.substring(1)) ?? 0;
        if (bIdx >= 0 && sNo >= 1 && sNo <= 16) {
          final idx = bIdx * 16 + (sNo - 1);
          _hardwareFavorites[idx] = HardwareFavoriteEntry(
            index: idx,
            slotCode: f.slot,
            name: f.name,
            mode: f.mode,
            bankCode: f.bankCode,
            category: f.category,
          );
        }
      }
    }
  }

  /// Update nama Program Bank User (`U000–U511`, User 0..7) dari hasil SysEx Dump KROSS 2 + simpan ke `user_programs_cache.json`.
  void applyUserProgramNames(List<String> names, {int userBankIndex = 0, int startIndex = 0}) {
    if (names.isEmpty) return;
    if (_userPrograms.isEmpty) _initDefaultUserProgramsAndFavorites();
    final safeBank = userBankIndex.clamp(0, 7);
    final bankOffset = safeBank * 64;

    for (int i = 0; i < names.length; i++) {
      final idx = bankOffset + startIndex + i;
      if (idx < 0 || idx >= _userPrograms.length) break;
      final clean = names[i].trim();
      if (clean.isEmpty) continue;
      final bIdx = idx ~/ 64;
      final pcNo = idx % 64;
      final bLabel = userBankLabels[bIdx];
      final lsbVal = 6 + bIdx;
      final code = 'U${idx.toString().padLeft(3, '0')}';
      _userPrograms[idx] = KrossVoice(
        id: 'USER_$code',
        mode: 'PROG',
        category: 'User',
        subCategory: 'All',
        bankCode: code,
        bank: bLabel,
        msb: 0,
        lsb: lsbVal,
        programChange: pcNo,
        name: clean,
      );
    }
    _recomputeLoadedUserCount();
    _lastCacheUpdate = DateTime.now();
    _saveUserProgramsCacheToDisk();
    _saveHardwareCacheToDisk();
    notifyListeners();
  }

  /// Update 1 slot Bank User tertentu (misal saat menerima Current Program Dump 0x75 untuk patch User aktif).
  void upsertSingleUserProgram(String bankCode, String name) {
    final clean = name.trim();
    if (clean.isEmpty || _userPrograms.isEmpty) return;
    final idx = _userPrograms.indexWhere((u) => u.bankCode == bankCode);
    if (idx < 0) return;
    final old = _userPrograms[idx];
    _userPrograms[idx] = KrossVoice(
      id: old.id,
      mode: 'PROG',
      category: 'User',
      subCategory: 'All',
      bankCode: old.bankCode,
      bank: old.bank,
      msb: 0,
      lsb: old.lsb,
      programChange: old.programChange,
      name: clean,
    );
    _recomputeLoadedUserCount();
    _lastCacheUpdate = DateTime.now();
    _saveUserProgramsCacheToDisk();
    notifyListeners();
  }

  /// Update nama Combination Bank User (`U000–U511`, User 0..7) dari hasil SysEx Dump KROSS 2.
  void applyUserCombiNames(List<String> names, {int userBankIndex = 0, int startIndex = 0}) {
    if (names.isEmpty) return;
    if (_userCombinations.isEmpty) _initDefaultUserProgramsAndFavorites();
    final safeBank = userBankIndex.clamp(0, 7);
    final bankOffset = safeBank * 64;

    for (int i = 0; i < names.length; i++) {
      final idx = bankOffset + startIndex + i;
      if (idx < 0 || idx >= _userCombinations.length) break;
      final clean = names[i].trim();
      if (clean.isEmpty) continue;
      final bIdx = idx ~/ 64;
      final pcNo = idx % 64;
      final bLabel = userBankLabels[bIdx];
      final lsbVal = 6 + bIdx;
      final code = 'U${idx.toString().padLeft(3, '0')}';
      _userCombinations[idx] = KrossVoice(
        id: 'USER_COMBI_$code',
        mode: 'COMBI',
        category: 'User',
        subCategory: 'All',
        bankCode: code,
        bank: bLabel,
        msb: 0,
        lsb: lsbVal,
        programChange: pcNo,
        name: clean,
      );
    }
    _recomputeLoadedUserCount();
    _lastCacheUpdate = DateTime.now();
    _saveHardwareCacheToDisk();
    notifyListeners();
  }

  /// Simpan checkpoint cache persisten (`kross2_hardware_cache.json`) ke disk lokal.
  void saveHardwareCacheCheckpoint() {
    _lastCacheUpdate = DateTime.now();
    _saveUserProgramsCacheToDisk();
    _saveHardwareCacheToDisk();
  }

  void _recomputeLoadedUserCount() {
    _loadedUserFromHardwareCount = _userPrograms
        .where((u) => !u.name.endsWith('Initprog') && !u.name.startsWith('Init Program '))
        .length;
    _loadedUserCombiCount = _userCombinations
        .where((u) => !u.name.endsWith('Initcombi') && !u.name.startsWith('Init Combi '))
        .length;
  }

  /// Update nama slot Favorites Hardware (`Bank A–H`, index `0..127`) dari KROSS 2 + simpan ke cache lokal.
  void applyHardwareFavoriteNames(List<String> names, {int startIndex = 0}) {
    if (names.isEmpty) return;
    for (int i = 0; i < names.length; i++) {
      final idx = startIndex + i;
      if (idx < 0 || idx >= 128) break;
      final clean = names[i].trim();
      if (clean.isEmpty) continue;
      final existing = _hardwareFavorites[idx];
      _hardwareFavorites[idx] = HardwareFavoriteEntry(
        index: idx,
        slotCode: slotCodeForFavIndex(idx),
        name: clean,
        mode: existing?.mode ?? 'PROG',
        bankCode: existing?.bankCode ?? slotCodeForFavIndex(idx),
        category: existing?.category ?? 'FAVORITES',
      );
    }
    _lastCacheUpdate = DateTime.now();
    _saveHardwareCacheToDisk();
    notifyListeners();
  }

  void upsertSingleHardwareFavorite(int index, String name, {String? mode, String? bankCode}) {
    if (index < 0 || index >= 128 || name.trim().isEmpty) return;
    final existing = _hardwareFavorites[index];
    _hardwareFavorites[index] = HardwareFavoriteEntry(
      index: index,
      slotCode: slotCodeForFavIndex(index),
      name: name.trim(),
      mode: mode ?? existing?.mode ?? 'PROG',
      bankCode: bankCode ?? existing?.bankCode ?? slotCodeForFavIndex(index),
      category: existing?.category ?? 'FAVORITES',
    );
    _lastCacheUpdate = DateTime.now();
    _saveHardwareCacheToDisk();
    notifyListeners();
  }

  File? _cacheFile() {
    if (kIsWeb) return null;
    try {
      final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
      final base = (home != null && home.isNotEmpty)
          ? '$home/.config/kross2_controller'
          : Directory.systemTemp.path;
      return File('$base/kross2_hardware_cache.json');
    } catch (_) {
      return null;
    }
  }

  File? _userProgramsCacheFile() {
    if (kIsWeb) return null;
    try {
      final home = Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
      final base = (home != null && home.isNotEmpty)
          ? '$home/.config/kross2_controller'
          : Directory.systemTemp.path;
      return File('$base/user_programs_cache.json');
    } catch (_) {
      return null;
    }
  }

  void _saveUserProgramsCacheToDisk() {
    final f = _userProgramsCacheFile();
    if (f == null) return;
    try {
      if (!f.parent.existsSync()) f.parent.createSync(recursive: true);
      final payload = {
        'updatedAt': (_lastCacheUpdate ?? DateTime.now()).toIso8601String(),
        'programs': _userPrograms
            .map((u) => {
                  'bank_code': u.bankCode,
                  'bank': u.bank,
                  'msb': u.msb,
                  'lsb': u.lsb,
                  'program_change': u.programChange,
                  'name': u.name,
                })
            .toList(),
      };
      f.writeAsStringSync(jsonEncode(payload));
    } catch (_) {
      // Abaikan jika disk read-only
    }
  }

  void _loadHardwareCacheFromDisk() {
    // 1. Muat user_programs_cache.json (prioritas utama untuk UA000–UD127)
    final uf = _userProgramsCacheFile();
    if (uf != null) {
      try {
        if (uf.existsSync()) {
          final raw = jsonDecode(uf.readAsStringSync()) as Map<String, dynamic>;
          final list = raw['programs'] as List<dynamic>? ?? [];
          for (int i = 0; i < list.length && i < _userPrograms.length; i++) {
            final item = list[i];
            if (item is Map<String, dynamic>) {
              final name = (item['name'] as String? ?? '').trim();
              if (name.isNotEmpty && !name.startsWith('Init Program ')) {
                final old = _userPrograms[i];
                _userPrograms[i] = KrossVoice(
                  id: old.id,
                  mode: 'PROG',
                  category: 'User',
                  subCategory: 'All',
                  bankCode: old.bankCode,
                  bank: old.bank,
                  msb: 0,
                  lsb: old.lsb,
                  programChange: old.programChange,
                  name: name,
                );
              }
            }
          }
        }
      } catch (_) {}
    }

    // 2. Muat hardware_voice_cache.json (Favorites A–H & fallback User)
    final f = _cacheFile();
    if (f == null) {
      _recomputeLoadedUserCount();
      return;
    }
    try {
      if (!f.existsSync()) {
        _recomputeLoadedUserCount();
        return;
      }
      final raw = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      final ts = raw['updatedAt'] as String?;
      if (ts != null) _lastCacheUpdate = DateTime.tryParse(ts);

      final userCombiList = raw['userCombinations'] as List<dynamic>? ?? [];
      for (int i = 0; i < userCombiList.length && i < _userCombinations.length; i++) {
        final name = (userCombiList[i] as String? ?? '').trim();
        if (name.isNotEmpty && !name.startsWith('Init Combi ')) {
          final old = _userCombinations[i];
          _userCombinations[i] = KrossVoice(
            id: old.id,
            mode: 'COMBI',
            category: 'User',
            subCategory: 'All',
            bankCode: old.bankCode,
            bank: old.bank,
            msb: 0,
            lsb: old.lsb,
            programChange: old.programChange,
            name: name,
          );
        }
      }

      final favMap = raw['hardwareFavorites'] as Map<String, dynamic>? ?? {};
      favMap.forEach((k, v) {
        final idx = int.tryParse(k);
        if (idx != null && idx >= 0 && idx < 128 && v is Map<String, dynamic>) {
          _hardwareFavorites[idx] = HardwareFavoriteEntry.fromJson(v);
        }
      });
    } catch (_) {
      // Abaikan jika cache rusak
    }
    _recomputeLoadedUserCount();
  }

  void _saveHardwareCacheToDisk() {
    final f = _cacheFile();
    if (f == null) return;
    try {
      if (!f.parent.existsSync()) f.parent.createSync(recursive: true);
      final payload = {
        'updatedAt': (_lastCacheUpdate ?? DateTime.now()).toIso8601String(),
        'userPrograms': _userPrograms.map((u) => u.name).toList(),
        'userCombinations': _userCombinations.map((u) => u.name).toList(),
        'hardwareFavorites': _hardwareFavorites.map((k, v) => MapEntry('$k', v.toJson())),
      };
      f.writeAsStringSync(jsonEncode(payload));
    } catch (_) {
      // Abaikan jika disk read-only
    }
  }

  List<KrossVoice> search({
    required String mode,
    String category = 'All',
    String query = '',
  }) {
    final source = switch (mode) {
      'COMBI' => combinations,
      'DRUM' => _drumKits,
      _ => programs,
    };
    final q = query.trim().toLowerCase();
    return source.where((v) {
      final isAll = category.toUpperCase() == 'ALL';
      final isUser = category.toUpperCase() == 'USER';
      final catOk = isAll ||
          mode == 'DRUM' ||
          (isUser ? (v.bank.startsWith('U') || v.category == 'User') : v.category == category);
      if (!catOk) return false;
      if (q.isEmpty) return true;
      return v.name.toLowerCase().contains(q) ||
          v.bankCode.toLowerCase().contains(q) ||
          v.subCategory.toLowerCase().contains(q);
    }).toList();
  }
}

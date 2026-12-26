import 'dart:math' as math;

import 'kross2_effect_schemas_data.dart';
import 'kross2_effects_catalog.dart';

/// Skema parameter efek dinamis lengkap untuk seluruh **135 efek Korg KROSS 2**
/// (`000`, `S01`–`S120`, `D00`–`D13` · 1.979 parameter resmi dari Effect Guide KROSS 2)
/// pada Sub-Tab `IFX1–5` (`17–1` s/d `17–5`) dan `MFX1–2` (`18–2` & `18–3`).
///
/// Tipe parameter yang didukung oleh `DynamicEffectParameterRenderer`:
/// - `enum`            : Pilihan daftar tetap (`options`)
/// - `int`             : Slider bilangan bulat (`min`..`max`, `unit`)
/// - `double`          : Slider bilangan desimal (`min`..`max`, `step`, `unit`)
/// - `dmod_source`     : Dropdown Dynamic Modulation Source (`Off`..`Tempo`)
/// - `wet_dry`         : Balance `Dry`, `1:99`..`99:1`, `Wet` (`0..100`)
/// - `bipolar_wet_dry` : Balance `-Wet`, `-99:1`..`-1:99`, `Dry`, `1:99`..`99:1`, `Wet` (`-100..+100`)
/// - `freq_hz`         : Frekuensi dalam Hz/kHz (`min`..`max` Hz)
/// - `bpm`             : Tempo `MIDI` atau `40..300 BPM`
/// - `pan_lr`          : Stereo Pan `L`, `1..99`, `R` (`0..100`)
/// - `note`            : Notasi nada `C0`..`B8` (`12..119`)
/// - `bool`            : Saklar `Off`/`On`
class Kross2EffectSchemas {
  Kross2EffectSchemas._();

  /// Katalog lengkap 135 efek (`000`, `S01`–`S120`, `D00`–`D13`) dari Effect Guide resmi KROSS 2.
  static const Map<String, List<Map<String, dynamic>>> effectParamSchemas =
      kKross2GeneratedEffectSchemas;

  /// Format tampilan `Wet/Dry` resmi Korg KROSS 2: `0 = Dry`, `1..99 = 1:99..99:1`, `100 = Wet`.
  static String formatWetDry(int raw) {
    final v = raw.clamp(0, 100);
    if (v <= 0) return 'Dry';
    if (v >= 100) return 'Wet';
    return '$v:${100 - v}';
  }

  /// Format tampilan bipolar `Wet/Dry` (Phaser/Flanger): `-100 = -Wet`, `0 = Dry`, `+100 = Wet`.
  static String formatBipolarWetDry(int raw) {
    final v = raw.clamp(-100, 100);
    if (v == 0) return 'Dry';
    if (v >= 100) return 'Wet';
    if (v <= -100) return '-Wet';
    final abs = v.abs();
    return v < 0 ? '-$abs:${100 - abs}' : '$abs:${100 - abs}';
  }

  /// Format Pan resmi Korg KROSS 2 (`CC#8`): `L000`–`C064`–`R127`.
  static String formatPan(int pan) {
    final p = pan.clamp(0, 127);
    if (p == 64) return 'C064';
    if (p < 64) return 'L${p.toString().padLeft(3, '0')}';
    return 'R${p.toString().padLeft(3, '0')}';
  }

  /// Format Pan `L, 1..99, R` (0..100).
  static String formatPanLR(int raw) {
    final v = raw.clamp(0, 100);
    if (v <= 0) return 'L';
    if (v >= 100) return 'R';
    if (v == 50) return '50 (C)';
    return '$v';
  }

  /// Format frekuensi Hz / kHz (mis. `50 Hz`, `990 Hz`, `1.00 kHz`, `1.01 kHz`, `10.0 kHz`, `20.0 kHz`).
  static String formatFreqHz(double hz) {
    final abs = hz.abs();
    final sign = hz < 0 ? '-' : '';
    if (abs >= 10000.0) {
      if ((abs % 100.0).round() == 0) {
        return '$sign${(abs / 1000.0).toStringAsFixed(1)} kHz';
      }
      return '$sign${(abs / 1000.0).toStringAsFixed(2)} kHz';
    }
    if (abs >= 1000.0) {
      return '$sign${(abs / 1000.0).toStringAsFixed(2)} kHz';
    }
    return '$sign${abs.round()} Hz';
  }

  /// Format indeks frekuensi bertahap Korg KROSS 2 (S07 Stereo Parametric 4EQ):
  /// - Band 1 (`20–1.00k`, `stepHz: 10`): `20, 30, 40, ..., 980, 990, 1.00 kHz` (`raw 0..98`, `0x00..0x62`)
  /// - Band 2 (`50–10.0k`, `stepHz: 10`): `50, 60, 70, ..., 980, 990, 1.00 kHz, 1.01 kHz, ..., 10.0 kHz` (`raw 0..995`)
  /// - Band 3 (`300–10.0k`, `stepHz: 100`): `300, 400, 500, ..., 1.00 kHz, 1.10 kHz, ..., 10.0 kHz` (`raw 0..97`, `0x00..0x61`)
  /// - Band 4 (`500–20.0k`, `stepHz: 100`): `500, 600, 700, ..., 1.00 kHz, 1.10 kHz, ..., 20.0 kHz` (`raw 0..195`, `0x00 0x00..0x01 0x43`)
  static String formatFreqIndex(
    int raw, {
    required int minRaw,
    required int maxRaw,
    required double minHz,
    required double maxHz,
    double? stepHz,
  }) {
    final clamped = raw.clamp(minRaw, maxRaw);
    if (clamped <= minRaw) return formatFreqHz(minHz);
    if (clamped >= maxRaw) return formatFreqHz(maxHz);

    final offset = clamped - minRaw;
    if (stepHz != null && stepHz > 0) {
      final hz = (minHz + (offset * stepHz)).clamp(minHz, maxHz);
      return formatFreqHz(hz);
    }
    final span = (maxRaw - minRaw).clamp(1, 1000);
    final t = offset / span;
    final hz = (minHz * math.pow(maxHz / minHz, t)).clamp(minHz, maxHz);
    return formatFreqHz(hz);
  }

  /// Jumlah kolom maksimal per efek pada [DynamicEffectParameterRenderer]:
  /// - `S07` (Stereo Parametric 4EQ): 3 kolom agar Band1..Band4 sejajar vertikal (`Cutoff | Q | Gain`).
  /// - `S09` (Stereo Exciter): 3 kolom agar pasangan Blend/Freq/EQ/WetDry sejajar rapi.
  /// - `S10` (Stereo Isolator): 3 kolom agar Low/Mid/High Gain + Dmod & Trim/Crossover sejajar rapi.
  static const Map<String, int> preferredColumnsByEffectCode = {
    'S07': 3,
    'S09': 3,
    'S10': 3,
  };

  static int maxColumnsForEffect(int effectId, {bool isGenericFallback = false}) {
    if (isGenericFallback) return 4;
    final entry = Kross2Catalog.effectById(effectId);
    return preferredColumnsByEffectCode[entry.code] ?? 4;
  }

  /// Format BPM (`<= 39.5` -> `MIDI`, selain itu `40..300 BPM`).
  static String formatBpm(double bpm) {
    if (bpm <= 39.5) return 'MIDI';
    return '${bpm.round()} BPM';
  }

  /// Format skala resmi `Ratio` Korg KROSS 2 (S03/S04 Multiband Limiter/S51/S52/S54/S84/S116/D00):
  /// - `raw 0..90`   -> `1.0:1` .. `10.0:1` (langkah `0.1`)
  /// - `raw 91..130` -> `11.0:1` .. `50.0:1` (langkah `1.0`)
  /// - `raw >= 131`  -> `inf:1`
  static String formatRatio(int raw) {
    final v = raw.clamp(0, 131);
    if (v >= 131) return 'inf:1';
    if (v <= 90) {
      final r = 1.0 + (v * 0.1);
      return '${r.toStringAsFixed(1)}:1';
    }
    final r = (v - 80).toDouble();
    return '${r.toStringAsFixed(1)}:1';
  }

  /// Format Gain dB yang memiliki titik minimum `-Inf` (mis. S04 `Gain Adjust [dB]`: `-Inf, -38..+24`).
  static String formatSignedWithNegInf(int raw, int min, String unit) {
    if (raw <= min) return '-Inf';
    final sign = raw > 0 ? '+' : '';
    return '$sign$raw${unit.isEmpty ? "" : " $unit"}';
  }

  /// Daftar kode efek yang indeks SysEx parameternya sudah terverifikasi langsung dari hardware sniff (`logs/`).
  /// Efek di luar daftar ini ditandai `verified: false` agar tidak salah-mapping ke efek lain.
  static const Set<String> verifiedParamSchemaCodes = {
    '000',
    'S01',
    'S02',
    'S03',
    'S04',
    'S05',
    'S06',
    'S07',
    'S08',
    'S09',
    'S10',
  };

  /// Apakah skema indeks SysEx parameter untuk efek [effectId] sudah terverifikasi hardware.
  static bool isParamSchemaVerified(int effectId) {
    final entry = Kross2Catalog.effectById(effectId);
    return verifiedParamSchemaCodes.contains(entry.code);
  }

  /// Apakah efek [effectId] memiliki definisi parameter terdaftar (tidak kosong / selain `000`).
  static bool hasRegisteredSchema(int effectId) {
    if (effectId == 0) return true;
    final entry = Kross2Catalog.effectById(effectId);
    final list = effectParamSchemas[entry.code];
    return list != null && list.isNotEmpty;
  }

  /// Mode **Fallback Generik** (`Param #0`..`Param #(count-1)`, flag `unmapped: true`, `verified: false`).
  /// Tidak pernah meminjam label atau index SysEx dari efek lain seperti `S01: Stereo Compressor`.
  static List<Map<String, dynamic>> genericFallbackSchema(int effectId, {int count = 16}) {
    if (effectId == 0) return const [];
    return List.generate(
      count,
      (i) => {
        'key': 'param_$i',
        'display': 'P#$i',
        'label': 'Param #$i',
        'section': 'Fallback Generik (Unmapped)',
        'type': 'int',
        'paramIndex': i,
        'min': 0,
        'max': 100,
        'default': 0,
        'verified': false,
        'unmapped': true,
      },
      growable: false,
    );
  }

  /// Validasi anti tabrakan index SysEx dalam satu efek. Mengembalikan daftar index duplikat (kosong = aman).
  static List<int> findDuplicateParamIndices(List<Map<String, dynamic>> params) {
    final seen = <int>{};
    final dups = <int>[];
    for (final p in params) {
      final idx = (p['paramIndex'] as int?) ?? -1;
      if (!seen.add(idx)) dups.add(idx);
    }
    return dups;
  }

  /// Mengembalikan skema parameter JSON/Map resmi untuk efek dengan [effectId] (`0..134`).
  /// Jika [forceGenericFallback] == `true` atau efek belum memiliki skema terdaftar,
  /// mengembalikan mode Fallback Generik (`Param #0..#N`, `unmapped: true`).
  static List<Map<String, dynamic>> schemaForEffectId(
    int effectId, {
    bool forceGenericFallback = false,
  }) {
    final entry = Kross2Catalog.effectById(effectId);
    if (entry.id == 0) return const [];
    if (forceGenericFallback) return genericFallbackSchema(effectId);
    final registered = effectParamSchemas[entry.code];
    if (registered != null && registered.isNotEmpty) {
      return registered;
    }
    return genericFallbackSchema(effectId);
  }

  /// Nilai default awal untuk semua parameter pada efek [effectId].
  static Map<String, dynamic> defaultValuesForEffectId(
    int effectId, {
    bool forceGenericFallback = false,
  }) {
    final schema = schemaForEffectId(
      effectId,
      forceGenericFallback: forceGenericFallback,
    );
    return {
      for (final param in schema) param['key'] as String: param['default'],
    };
  }
}

import 'dart:typed_data';

import '../style_model.dart';

/// Interface standar untuk seluruh parser file Style (Yamaha SFF1/SFF2, Korg Pa, Roland, SMF).
abstract class StyleParser {
  StyleBrand get brand;

  /// Daftar ekstensi file yang didukung (huruf kecil tanpa titik, mis. `['sty', 'prs']`).
  List<String> get supportedExtensions;

  /// Memeriksa apakah [bytes] (dan opsional [fileName]) cocok dengan format parser ini.
  bool canParse(Uint8List bytes, {String? fileName});

  /// Mengonversi biner file style menjadi [UniversalStyle] siap pakai di `StyleEngine`.
  UniversalStyle parse(Uint8List bytes, {String? fileName});
}

/// Pengecualian standar jika biner file style rusak atau tidak dapat dibaca.
class StyleParseException implements Exception {
  final String message;
  const StyleParseException(this.message);

  @override
  String toString() => 'StyleParseException: $message';
}

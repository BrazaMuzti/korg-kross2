import 'dart:typed_data';

import '../style_model.dart';
import 'korg_pa_parser.dart';
import 'roland_style_parser.dart';
import 'smf_fallback_parser.dart';
import 'style_parser.dart';
import 'yamaha_sff_parser.dart';

/// Auto-detector & Loader multi-brand Style berdasarkan *magic bytes* dan ekstensi file:
/// - **Yamaha SFF1/SFF2**: `.sty`, `.prs`, `.sst`, `.fps`, `.bcs` (`MThd` + `CASM` / marker `SFF1`/`SFF2`/`Main A`)
/// - **Korg Pa-Series**: `.sty` (`KORG`/`KPA1` container atau marker `Var 1`/`Fill 1`/`Intro 1`)
/// - **Roland**: `.stl`, `.sty` (`G8`/`EV` biner atau marker `Original`/`Variation`/`Fill To Orig`)
/// - **SMF Fallback**: `.mid`, `.midi`, `.smf`
class StyleLoader {
  final List<StyleParser> parsers;

  StyleLoader({List<StyleParser>? parsers})
      : parsers = parsers ??
            [
              YamahaSffParser(),
              KorgPaParser(),
              RolandStyleParser(),
              SmfFallbackParser(),
            ];

  /// Daftar lengkap ekstensi file untuk dialog FilePicker Linux & Android.
  static const List<String> allSupportedExtensions = [
    'sty',
    'prs',
    'sst',
    'fps',
    'bcs',
    'stl',
    'mid',
    'midi',
    'smf',
  ];

  /// Memilih [StyleParser] yang paling cocok dari magic bytes & nama file.
  StyleParser? detectParser(Uint8List bytes, {String? fileName}) {
    for (final parser in parsers) {
      if (parser.canParse(bytes, fileName: fileName)) {
        return parser;
      }
    }
    return null;
  }

  /// Deteksi otomatis & parse file style menjadi [UniversalStyle].
  UniversalStyle loadFromBytes(Uint8List bytes, {String? fileName}) {
    if (bytes.isEmpty) {
      throw const StyleParseException('File style kosong (0 byte).');
    }

    final detected = detectParser(bytes, fileName: fileName);
    if (detected == null) {
      throw StyleParseException(
        'Format file style tidak dikenali (${fileName ?? "unknown"}). '
        'Mendukung Yamaha (.sty/.prs/.sst/.fps/.bcs), Korg Pa (.sty), Roland (.stl/.sty), dan MIDI (.mid).',
      );
    }

    final style = detected.parse(bytes, fileName: fileName);
    if (style.sections.isEmpty) {
      // Jika parser spesifik tidak menemukan marker section sama sekali namun biner berupa SMF valid,
      // jatuh ke SmfFallbackParser agar tetap bisa dimainkan.
      final fallback = SmfFallbackParser();
      if (detected is! SmfFallbackParser && fallback.canParse(bytes, fileName: fileName)) {
        return fallback.parse(bytes, fileName: fileName);
      }
    }
    return style;
  }
}

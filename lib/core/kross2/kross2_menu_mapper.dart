import 'dart:typed_data';

import 'kross2_effects_catalog.dart';
import 'kross2_protocol.dart';
import 'kross2_sysex_parser.dart';

/// Skema validasi routing IFX & MFX Program Mode (`16: P-FX ROUTING`, `17: P-IFX`, `18: P-MFX`),
/// selaras dengan `PROG_FX_ROUTING_SCHEMA` di `tools/kross2_menu_mapper.py`.
class ProgFxRoutingSchema {
  ProgFxRoutingSchema._();

  static const List<String> busSelectOptions = [
    'L/R',
    'IFX1',
    'IFX2',
    'IFX3',
    'IFX4',
    'IFX5',
    'Off',
  ];

  /// Daftar opsi Bus Select untuk Program Mode yang menyertakan `DKit` (mengaktifkan `DKit IFX Patch`).
  static const List<String> progBusSelectWithDKitOptions = [
    'DKit',
    'L/R',
    'IFX1',
    'IFX2',
    'IFX3',
    'IFX4',
    'IFX5',
    'Off',
  ];

  /// Tujuan patch untuk setiap baris `DKit IFX Patch` (`IFX1`–`IFX5`) sesuai aturan resmi Korg Kross 2.
  static const List<String> dkitIfxPatchOptions = [
    'L/R',
    'IFX1',
    'IFX2',
    'IFX3',
    'IFX4',
    'IFX5',
    'Off',
  ];

  static const List<String> postIfxBusOptions = ['L/R', 'Off'];

  static const List<String> fxCtrlBusOptions = ['Off', 'FC1', 'FC2'];

  static const Map<int, List<int>> ifxChainTo = {
    1: [2, 3, 4, 5],
    2: [3, 4, 5],
    3: [4, 5],
    4: [5],
    5: [],
  };

  static const Map<int, bool> ifxDoubleSizeAllowed = {
    1: true,
    2: true,
    3: true,
    4: true,
    5: false,
  };

  static const bool mfx1DoubleSizeAllowed = true;
  static const bool mfx2DoubleSizeAllowed = false;

  static bool canIfxUseDoubleSize(int slotNumber1Based) =>
      ifxDoubleSizeAllowed[slotNumber1Based] ?? false;

  static List<int> chainToTargetsFor(int slotNumber1Based) =>
      ifxChainTo[slotNumber1Based] ?? const [];

  /// Jika `IFX1`–`IFX4` menggunakan efek Double Size, maka slot tepat di bawahnya (`IFX+1`) nonaktif.
  static bool isIfxSlotDisabledByPreviousDoubleSize(
    List<Kross2EffectSlot> ifxSlots,
    int index0Based,
  ) {
    if (index0Based <= 0 || index0Based >= ifxSlots.length) return false;
    return Kross2Catalog.isDoubleSizeEffect(ifxSlots[index0Based - 1].effectTypeId);
  }

  /// Jika `MFX1` menggunakan efek Double Size, maka `MFX2` dan `Master FX Chain` nonaktif.
  static bool isMfx2DisabledByMfx1DoubleSize(List<Kross2EffectSlot> mfxSlots) {
    if (mfxSlots.isEmpty) return false;
    return Kross2Catalog.isDoubleSizeEffect(mfxSlots[0].effectTypeId);
  }
}

/// Spesifikasi sub-tab di dalam Menu Prog -> Tab D. Filter.
class Kross2FilterSubTabSpec {
  final String id;
  final String label;
  final int filterIndex; // 0 = Main Overview, 1 = Filter 1, 2 = Filter 2

  const Kross2FilterSubTabSpec({
    required this.id,
    required this.label,
    required this.filterIndex,
  });
}

/// Pemetaan menu dan alamat SysEx Parameter Change (`0x41`) untuk Tab D. Filter (Main, Filter 1 & Filter 2).
class Kross2MenuMapper {
  Kross2MenuMapper._();

  static const List<Kross2FilterSubTabSpec> filterTopTabs = [
    Kross2FilterSubTabSpec(id: 'filter_main', label: 'Main', filterIndex: 0),
    Kross2FilterSubTabSpec(id: 'filter_1', label: 'Filter 1', filterIndex: 1),
    Kross2FilterSubTabSpec(id: 'filter_2', label: 'Filter 2', filterIndex: 2),
  ];

  static List<String> filterSubTabsFor(int filterNumber) => [
        'Filter$filterNumber',
        'Filter$filterNumber Modulation',
        'Filter$filterNumber LFO Mod.',
        'Filter$filterNumber EG',
      ];

  /// Filter B hanya aktif bila Routing mendukung dual/parallel/serial (`Serial` atau `Parallel`).
  /// Pada `Single` atau `24 dB (4-Pole)`, Filter B otomatis nonaktif (greyed-out).
  static bool isFilterBEnabled(String routing) => routing == 'Serial' || routing == 'Parallel';

  /// Grup SysEx Filter 1 (`03 00 02 00`) & Filter 2 (`03 00 12 00`) — parameter umum/tambahan.
  static List<int> filterGroup4(int filterNumber) => [0x03, 0x00, filterNumber == 2 ? 0x12 : 0x02, 0x00];

  /// Grup SysEx Filter Routing (`03 00 07 00` / `03 00 17 00`), Index `00`.
  static List<int> filterRoutingGroup4(int filterNumber) => [0x03, 0x00, filterNumber == 2 ? 0x17 : 0x07, 0x00];

  /// Grup SysEx Filter Unit:
  ///   Filter 1A = `03 00 08 00`, Filter 1B = `03 00 09 00`
  ///   Filter 2A = `03 00 18 00`, Filter 2B = `03 00 19 00`
  ///   00=Type, 01=Bypass, 02=Trim, 03=Out (Low/High Pass), 04=Out AMS, 05=Out AMS Int,
  ///   06=Cutoff/Freq, 07=Resonance, 08=Res AMS, 09=Res AMS Int,
  ///   0B=Freq AMS1, 0C=Freq AMS1 Int, 0D=Freq AMS2, 0E=Freq AMS2 Int, 10=Vel to EG
  static List<int> filterUnitGroup4(int filterNumber, {bool isFilterB = false}) => [
        0x03,
        0x00,
        (filterNumber == 2 ? 0x18 : 0x08) + (isFilterB ? 1 : 0),
        0x00,
      ];

  /// Grup SysEx Filter Keyboard Track (`03 00 0B 00` / `03 00 1B 00`):
  ///   00=Key Low, 02=Key High, 03=Ramp Low, 06=Ramp High
  static List<int> filterKeyTrackGroup4(int filterNumber) => [0x03, 0x00, filterNumber == 2 ? 0x1B : 0x0B, 0x00];

  /// Grup SysEx Filter EG (`03 00 0A 00` / `03 00 1A 00`):
  ///   01=Atk Time, 03=Dcy Time, 06=Sustain Lvl, 07=Rel Time
  static List<int> filterEgGroup4(int filterNumber) => [0x03, 0x00, filterNumber == 2 ? 0x1A : 0x0A, 0x00];

  static Uint8List filterParamSysEx(
    int globalCh, {
    required int filterNumber,
    required int paramIndex,
    required int value,
  }) =>
      Kross2Protocol.paramChange5ByteSignedSysEx(
        globalCh,
        group4: filterGroup4(filterNumber),
        paramIndex: paramIndex,
        value: value,
      );

  static Uint8List filterRoutingSysEx(int globalCh, {required int filterNumber, required int routingIndex}) =>
      Kross2Protocol.paramChange5ByteSignedSysEx(
        globalCh,
        group4: filterRoutingGroup4(filterNumber),
        paramIndex: 0x00,
        value: routingIndex.clamp(0, 3),
      );

  /// Grup `03 00 07 00` (OSC1) / `03 00 17 00` (OSC2) untuk Routing & AMS Source (EG=01, LFO1=02, LFO2=03, Common LFO=04).
  static Uint8List filterCommonSysEx(
    int globalCh, {
    required int filterNumber,
    required int paramIndex,
    required int value,
  }) =>
      Kross2Protocol.paramChange5ByteSignedSysEx(
        globalCh,
        group4: filterRoutingGroup4(filterNumber),
        paramIndex: paramIndex,
        value: value,
      );

  static Uint8List filterUnitSysEx(
    int globalCh, {
    required int filterNumber,
    bool isFilterB = false,
    required int paramIndex,
    required int value,
  }) =>
      Kross2Protocol.paramChange5ByteSignedSysEx(
        globalCh,
        group4: filterUnitGroup4(filterNumber, isFilterB: isFilterB),
        paramIndex: paramIndex,
        value: value,
      );

  static Uint8List filterKeyTrackSysEx(
    int globalCh, {
    required int filterNumber,
    required int paramIndex,
    required int value,
  }) =>
      Kross2Protocol.paramChange5ByteSignedSysEx(
        globalCh,
        group4: filterKeyTrackGroup4(filterNumber),
        paramIndex: paramIndex,
        value: value,
      );

  static Uint8List filterEgSysEx(
    int globalCh, {
    required int filterNumber,
    required int paramIndex,
    required int value,
  }) =>
      Kross2Protocol.paramChange5ByteSignedSysEx(
        globalCh,
        group4: filterEgGroup4(filterNumber),
        paramIndex: paramIndex,
        value: value,
      );

  // ===========================================================================
  // PAGE E: AMP (AMP1 [OSC1] = 0C/0D/0E/0F, AMP2 [OSC2] = 1C/1D/1E/1F)
  // ===========================================================================

  /// Grup SysEx Amp Level & Modulation (`03 00 0C 00` / `03 00 1C 00`).
  static List<int> ampModGroup4(int ampNumber) => [0x03, 0x00, ampNumber == 2 ? 0x1C : 0x0C, 0x00];

  /// Grup SysEx Amp EG, Curve, Level Mod, Time Mod & EG Reset (`03 00 0D 00` / `03 00 1D 00`).
  static List<int> ampEgGroup4(int ampNumber) => [0x03, 0x00, ampNumber == 2 ? 0x1D : 0x0D, 0x00];

  /// Grup SysEx Amp Keyboard Track (`03 00 0E 00` / `03 00 1E 00`).
  static List<int> ampKeyTrackGroup4(int ampNumber) => [0x03, 0x00, ampNumber == 2 ? 0x1E : 0x0E, 0x00];

  /// Grup SysEx Amp Pan / PanAMS / Pan Int (`03 00 0F 00` / `03 00 1F 00`).
  static List<int> ampPanGroup4(int ampNumber) => [0x03, 0x00, ampNumber == 2 ? 0x1F : 0x0F, 0x00];

  static Uint8List ampModSysEx(
    int globalCh, {
    required int ampNumber,
    required int paramIndex,
    required int value,
  }) =>
      Kross2Protocol.paramChange5ByteSignedSysEx(
        globalCh,
        group4: ampModGroup4(ampNumber),
        paramIndex: paramIndex,
        value: value,
      );

  static Uint8List ampEgSysEx(
    int globalCh, {
    required int ampNumber,
    required int paramIndex,
    required int value,
  }) =>
      Kross2Protocol.paramChange5ByteSignedSysEx(
        globalCh,
        group4: ampEgGroup4(ampNumber),
        paramIndex: paramIndex,
        value: value,
      );

  static Uint8List ampKeyTrackSysEx(
    int globalCh, {
    required int ampNumber,
    required int paramIndex,
    required int value,
  }) =>
      Kross2Protocol.paramChange5ByteSignedSysEx(
        globalCh,
        group4: ampKeyTrackGroup4(ampNumber),
        paramIndex: paramIndex,
        value: value,
      );

  static Uint8List ampPanSysEx(
    int globalCh, {
    required int ampNumber,
    required int paramIndex,
    required int value,
  }) =>
      Kross2Protocol.paramChange5ByteSignedSysEx(
        globalCh,
        group4: ampPanGroup4(ampNumber),
        paramIndex: paramIndex,
        value: value,
      );

  // ===========================================================================
  // PAGE F: LFO (0=OSC1 LFO1 [04], 1=OSC1 LFO2 [05], 2=OSC2 LFO1 [14], 3=OSC2 LFO2 [15], 4=Common LFO [02])
  // ===========================================================================

  static List<int> lfoGroup4(int lfoSlot) => switch (lfoSlot) {
        0 => const [0x03, 0x00, 0x04, 0x00],
        1 => const [0x03, 0x00, 0x05, 0x00],
        2 => const [0x03, 0x00, 0x14, 0x00],
        3 => const [0x03, 0x00, 0x15, 0x00],
        _ => const [0x03, 0x00, 0x02, 0x00],
      };

  static Uint8List lfoSysEx(
    int globalCh, {
    required int lfoSlot,
    required int paramIndex,
    required int value,
  }) =>
      Kross2Protocol.paramChange5ByteSignedSysEx(
        globalCh,
        group4: lfoGroup4(lfoSlot),
        paramIndex: paramIndex,
        value: value,
      );

  // ===========================================================================
  // PAGE G: AMS MIXER & COMMON KEY TRACK (10=Mix1/OSC1, 11=Mix2, 20=OSC2, 12=KTrk1, 22=KTrk2)
  // ===========================================================================

  static List<int> amsMixerGroup4(int mixerSlot) => switch (mixerSlot) {
        1 => const [0x03, 0x00, 0x20, 0x00], // OSC2 AMS Mixer 1
        2 => const [0x03, 0x00, 0x11, 0x00], // OSC1 AMS Mixer 2
        3 => const [0x03, 0x00, 0x21, 0x00], // OSC2 AMS Mixer 2
        _ => const [0x03, 0x00, 0x10, 0x00], // OSC1 AMS Mixer 1
      };

  static List<int> commonKeyTrackGroup4(int ktNumber) => [0x03, 0x00, ktNumber == 2 ? 0x22 : 0x12, 0x00];

  static Uint8List amsMixerSysEx(
    int globalCh, {
    required int mixerSlot,
    required int paramIndex,
    required int value,
  }) =>
      Kross2Protocol.paramChange5ByteSignedSysEx(
        globalCh,
        group4: amsMixerGroup4(mixerSlot),
        paramIndex: paramIndex,
        value: value,
      );

  static Uint8List commonKeyTrackSysEx(
    int globalCh, {
    required int ktNumber,
    required int paramIndex,
    required int value,
  }) =>
      Kross2Protocol.paramChange5ByteSignedSysEx(
        globalCh,
        group4: commonKeyTrackGroup4(ktNumber),
        paramIndex: paramIndex,
        value: value,
      );
}

import 'dart:typed_data';

/// Konstanta, encoder/decoder, dan stream assembler protokol MIDI / SysEx Korg KROSS 2.
///
/// Seluruh byte SysEx di bawah diverifikasi langsung dari hasil sniffing hardware Korg KROSS 2
/// (`Model ID: 00 01 49`, `Manufacturer: 42`).
class Kross2Protocol {
  Kross2Protocol._();

  static const int korgManufacturerId = 0x42;
  static const List<int> modelId = [0x00, 0x01, 0x49];

  // Function IDs
  static const int funcModeRequest = 0x12;
  static const int funcParameterChange = 0x41;
  static const int funcModeReply = 0x42;
  static const int funcModeChange = 0x4E;
  static const int funcRealtimeStatus = 0x4F;
  static const int funcBankDumpRequest = 0x72;
  static const int funcBankDumpData = 0x73;
  static const int funcCurrentDumpRequest = 0x74;
  static const int funcCurrentDumpData = 0x75;

  // Mode IDs untuk Mode Change (0x4E) — sesuai hasil sniff hardware Korg KROSS 2
  static const int modeCombi = 0x00;
  static const int modeProgram = 0x02;
  static const int modeSequencer = 0x04;
  static const int modeGlobal = 0x06;
  static const int modeFavorites = 0x08;

  // Control Change utama Korg KROSS 2
  static const int ccBankSelectMsb = 0;
  static const int ccModWheelPos = 1;
  static const int ccModWheelNeg = 2;
  static const int ccVolume = 7;
  static const int ccIfxPan = 8;
  static const int ccPan = 10;
  static const int ccExpression = 11;
  static const int ccRibbon = 16;
  static const int ccArpGate = 22;
  static const int ccArpVelocity = 23;
  static const int ccArpSwing = 24;
  static const int ccBankSelectLsb = 32;
  static const int ccDamper = 64;
  static const int ccPortamentoSw = 65;
  static const int ccSustain = 70;
  static const int ccResonance = 71;
  static const int ccRelease = 72;
  static const int ccAttack = 73;
  static const int ccCutoff = 74;
  static const int ccDecay = 75;
  static const int ccFilterEgInt = 79;
  static const int ccSw1 = 80;
  static const int ccSw2 = 81;
  static const int ccMfx2Send = 91;
  static const int ccIfxAllOnOff = 92;
  static const int ccMfx1Send = 93;
  static const int ccMfxAllOnOff = 94;
  static const int ccRpnLsb = 100;
  static const int ccRpnMsb = 101;
  static const int ccDataEntryMsb = 6;
  static const int ccDataEntryLsb = 38;
  static const int ccAllSoundOff = 120;
  static const int ccResetControllers = 121;
  static const int ccAllNotesOff = 123;

  static const List<String> _noteNames = [
    'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B',
  ];

  static String noteNumberToName(int note) {
    final n = note.clamp(0, 127);
    final oct = (n ~/ 12) - 1;
    return '${_noteNames[n % 12]}$oct';
  }

  static Uint8List universalDeviceInquiry() =>
      Uint8List.fromList([0xF0, 0x7E, 0x7F, 0x06, 0x01, 0xF7]);

  static Uint8List buildSysEx(
    int globalChannelZeroBased,
    int funcId, [
    List<int> payload = const [],
  ]) {
    final chByte = 0x30 | (globalChannelZeroBased & 0x0F);
    return Uint8List.fromList([
      0xF0,
      korgManufacturerId,
      chByte,
      ...modelId,
      funcId & 0x7F,
      ...payload.map((b) => b & 0x7F),
      0xF7,
    ]);
  }

  static Uint8List modeRequest(int globalCh) =>
      buildSysEx(globalCh, funcModeRequest);

  static Uint8List modeChange(int globalCh, int modeId) =>
      buildSysEx(globalCh, funcModeChange, [modeId & 0x7F]);

  /// Native KROSS 2 Current Dump Request (0x74) — terverifikasi langsung dari .syx hardware:
  /// 0x00 = Current Program (balasan 75 00 25..., 2456B)
  /// 0x01 = Current Combination (balasan 75 01 25..., 2273B)
  /// 0x02 = Current Sequencer
  static Uint8List currentDumpRequest(int globalCh, int typeId) =>
      buildSysEx(globalCh, funcCurrentDumpRequest, [typeId & 0x7F]);

  static Uint8List currentProgramDumpRequest(int globalCh) =>
      currentDumpRequest(globalCh, 0x00);

  static Uint8List currentCombiDumpRequest(int globalCh) =>
      currentDumpRequest(globalCh, 0x01);

  static Uint8List currentSeqDumpRequest(int globalCh) =>
      currentDumpRequest(globalCh, 0x02);

  /// Native KROSS 2 Bank / Object Dump Request (0x72):
  /// objType: 0x00 = Program Bank, 0x01 = Combi Bank, 0x03 = Global, 0x08 = Favorites
  static Uint8List bankDumpRequest(int globalCh, int objType, [int bankNo = 0x00]) =>
      buildSysEx(globalCh, funcBankDumpRequest, [objType & 0x7F, bankNo & 0x7F, 0x00, 0x00]);

  static Uint8List globalSettingsDumpRequest(int globalCh) =>
      bankDumpRequest(globalCh, 0x03, 0x00);

  /// Request Program Bank User 0..7 (userBankIndex 0..7 -> Bank ID 0x06..0x0D = LSB 6..13).
  static Uint8List userProgramBankDumpRequest(int globalCh, {int userBankIndex = 0}) =>
      bankDumpRequest(globalCh, 0x00, (0x06 + userBankIndex).clamp(0x06, 0x0D));

  /// Request Combination Bank User 0..7 (userBankIndex 0..7 -> Bank ID 0x06..0x0D = LSB 6..13).
  static Uint8List userCombiBankDumpRequest(int globalCh, {int userBankIndex = 0}) =>
      bankDumpRequest(globalCh, 0x01, (0x06 + userBankIndex).clamp(0x06, 0x0D));

  /// Rumus Bank Select User Program Korg KROSS 2 (User 0..User 7 = U000..U511):
  ///   userBankIndex = slot ~/ 64 (0..7)
  ///   pcNumber = slot % 64 (0..63)
  ///   lsb = 6 + userBankIndex (0x06..0x0D)
  static ({int userBankIndex, int msb, int lsb, int pc, String bankLabel, String bankCode})
      userProgramAddress(int slot) {
    final s = slot.clamp(0, 511);
    final bankIdx = s ~/ 64;
    final pc = s % 64;
    return (
      userBankIndex: bankIdx,
      msb: 0x00,
      lsb: 6 + bankIdx,
      pc: pc,
      bankLabel: 'User $bankIdx',
      bankCode: 'U${s.toString().padLeft(3, '0')}',
    );
  }

  /// Konversi RX Bank Select MSB (0x00) + LSB (0x06..0x0D) + Program Change (0x00..0x3F)
  /// menjadi indeks slot User `0..511` (`U000`..`U511`), atau `null` jika bukan Bank User.
  static int? tryDecodeUserProgramSlot({
    required int msb,
    required int lsb,
    required int pc,
  }) {
    if (msb != 0x00) return null;
    if (lsb < 0x06 || lsb > 0x0D) return null;
    if (pc < 0 || pc > 63) return null;
    return (lsb - 6) * 64 + pc;
  }

  static Uint8List favoritesBankDumpRequest(int globalCh, {int bankIndex = 0}) =>
      bankDumpRequest(globalCh, 0x08, bankIndex.clamp(0, 7));

  // ===========================================================================
  // PESAN SYSEX HASIL SNIFFING HARDWARE KORG KROSS 2 (10-BYTE PAYLOAD)
  // ===========================================================================

  /// Favorites Bank A–H ARP ON/OFF:
  /// F0 42 3g 00 01 49 41 08 00 00 00 0C 00 00 00 00 [01|00] F7
  static Uint8List favoriteArpSwitchSysEx(int globalCh, bool on) => buildSysEx(
        globalCh,
        funcParameterChange,
        [0x08, 0x00, 0x00, 0x00, 0x0C, 0x00, 0x00, 0x00, 0x00, on ? 0x01 : 0x00],
      );

  /// Favorites Bank A–H DRUM ON/OFF:
  /// F0 42 3g 00 01 49 41 08 00 00 00 0D 00 00 00 00 [01|00] F7
  static Uint8List favoriteDrumSwitchSysEx(int globalCh, bool on) => buildSysEx(
        globalCh,
        funcParameterChange,
        [0x08, 0x00, 0x00, 0x00, 0x0D, 0x00, 0x00, 0x00, 0x00, on ? 0x01 : 0x00],
      );

  /// Favorites Bank A–H Selection:
  /// index = (bankIdx * 16) + slotIdx (0x00 untuk A-01 s/d 0x7F untuk H-16)
  /// F0 42 3g 00 01 49 41 08 00 00 00 00 00 00 00 00 [index] F7
  static Uint8List favoriteSelectSysEx(int globalCh, int index) => buildSysEx(
        globalCh,
        funcParameterChange,
        [0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, index.clamp(0, 127)],
      );

  /// Generic 10-byte Program Parameter Change (Format Native KROSS 2 0x41):
  /// F0 42 3g 00 01 49 41 [modeByte: 02=Prog, 00=Combi] 00 [group] 00 [param] 00 00 00 [hi] [lo] F7
  static Uint8List programParam10SysEx(
    int globalCh, {
    int modeByte = 0x02,
    required int group,
    required int param,
    required int value,
  }) {
    final v = value & 0x3FFF;
    return buildSysEx(
      globalCh,
      funcParameterChange,
      [
        modeByte & 0x7F,
        0x00,
        group & 0x7F,
        0x00,
        param & 0x7F,
        0x00,
        0x00,
        0x00,
        (v >> 7) & 0x7F,
        v & 0x7F,
      ],
    );
  }

  /// Encoder 14-bit signed Korg 7-bit two's complement (misal -64..+64):
  ///   >= 0 -> MSB = (v >> 7) & 0x7F (0x00), LSB = v & 0x7F (0 -> 00 00)
  ///   <  0 -> signed14 = 16384 + v -> MSB = 0x7F, LSB = 0x40..0x7F (-64 -> 7F 40, -1 -> 7F 7F)
  static ({int msb, int lsb}) encodeSigned14Bit(int value) {
    final signed14 = value >= 0 ? (value & 0x3FFF) : ((16384 + value) & 0x3FFF);
    return (msb: (signed14 >> 7) & 0x7F, lsb: signed14 & 0x7F);
  }

  /// Decoder 14-bit signed Korg 7-bit two's complement -> signed int (-8192..+8191).
  static int decodeSigned14Bit(int msb, int lsb) {
    final raw14 = ((msb & 0x7F) << 7) | (lsb & 0x7F);
    return raw14 >= 8192 ? (raw14 - 16384) : raw14;
  }

  /// Encoder 32-bit signed integer -> 5-byte 7-bit Korg Two's Complement:
  ///   >= 0 (misal +12)  -> [00, 00, 00, 00, 0C]
  ///   <  0 (misal -5)   -> [0F, 7F, 7F, 7F, 7B]
  ///   <  0 (misal -13)  -> [0F, 7F, 7F, 7F, 73]
  static List<int> encodeSigned32Bit5Byte(int value) {
    final u32 = value & 0xFFFFFFFF;
    return [
      (u32 >> 28) & 0x0F,
      (u32 >> 21) & 0x7F,
      (u32 >> 14) & 0x7F,
      (u32 >> 7) & 0x7F,
      u32 & 0x7F,
    ];
  }

  /// Decoder 5-byte 7-bit Korg Two's Complement -> 32-bit signed integer.
  static int decodeSigned32Bit5Byte(int b0, int b1, int b2, int b3, int b4) {
    final u32 = ((b0 & 0x0F) << 28) |
        ((b1 & 0x7F) << 21) |
        ((b2 & 0x7F) << 14) |
        ((b3 & 0x7F) << 7) |
        (b4 & 0x7F);
    return u32.toSigned(32);
  }

  /// Builder SysEx 0x41 10-byte payload dengan nilai 32-bit signed 5-byte 7-bit:
  /// F0 42 3g 00 01 49 41 [g0 g1 g2 g3] [paramIndex] [v0 v1 v2 v3 v4] F7
  static Uint8List paramChange5ByteSignedSysEx(
    int globalCh, {
    required List<int> group4,
    required int paramIndex,
    required int value,
  }) {
    assert(group4.length == 4);
    final v5 = encodeSigned32Bit5Byte(value);
    return buildSysEx(globalCh, funcParameterChange, [
      group4[0] & 0x7F,
      group4[1] & 0x7F,
      group4[2] & 0x7F,
      group4[3] & 0x7F,
      paramIndex & 0x7F,
      ...v5,
    ]);
  }

  /// Tone Adjust (Menu Prog -> Play -> Tone Adjust, group 0x15, rentang -64..+64, center 0 = 00 00):
  ///   param 0x02 = Cutoff, 0x03 = Resonance, 0x04 = EG Int, 0x05 = Vel. Int
  ///   F0 42 3g 00 01 49 41 02 00 15 00 [02..05] 00 00 00 [MSB] [LSB] F7
  static Uint8List toneAdjustParamSysEx(int globalCh, {required int param, required int bipolarValue}) {
    final clamped = bipolarValue.clamp(-64, 64);
    final enc = encodeSigned14Bit(clamped);
    return buildSysEx(
      globalCh,
      funcParameterChange,
      [0x02, 0x00, 0x15, 0x00, param & 0x7F, 0x00, 0x00, 0x00, enc.msb, enc.lsb],
    );
  }

  static Uint8List toneAdjustCutoffSysEx(int globalCh, int value) =>
      toneAdjustParamSysEx(globalCh, param: 0x02, bipolarValue: value);

  static Uint8List toneAdjustResonanceSysEx(int globalCh, int value) =>
      toneAdjustParamSysEx(globalCh, param: 0x03, bipolarValue: value);

  static Uint8List toneAdjustEgIntSysEx(int globalCh, int value) =>
      toneAdjustParamSysEx(globalCh, param: 0x04, bipolarValue: value);

  static Uint8List toneAdjustVelIntSysEx(int globalCh, int value) =>
      toneAdjustParamSysEx(globalCh, param: 0x05, bipolarValue: value);

  /// EG Adjust (Menu Prog -> Play -> EG Adjust, group 0x15, rentang -64..+64, center 0 = 00 00):
  ///   param 0x06 = Attack, 0x07 = Decay, 0x08 = Sustain, 0x09 = Release
  ///   F0 42 3g 00 01 49 41 02 00 15 00 [06..09] 00 00 00 [MSB] [LSB] F7
  static Uint8List egAdjustAttackSysEx(int globalCh, int value) =>
      toneAdjustParamSysEx(globalCh, param: 0x06, bipolarValue: value);

  static Uint8List egAdjustDecaySysEx(int globalCh, int value) =>
      toneAdjustParamSysEx(globalCh, param: 0x07, bipolarValue: value);

  static Uint8List egAdjustSustainSysEx(int globalCh, int value) =>
      toneAdjustParamSysEx(globalCh, param: 0x08, bipolarValue: value);

  static Uint8List egAdjustReleaseSysEx(int globalCh, int value) =>
      toneAdjustParamSysEx(globalCh, param: 0x09, bipolarValue: value);

  // ---------------------------------------------------------------------------
  // Mixer (Menu Prog -> Play -> Mixer) — hasil hardware sniffing Korg KROSS 2.
  // Play/Mute: 0x00 = PLAY, 0x01 = MUTE. Volume: 0x00..0x7F (0..127).
  //   OSC1  Play/Mute: 41 02 00 01 00 0E ... [00/01]   Volume: 41 02 00 01 00 0C ... [00..7F]
  //   OSC2  Play/Mute: 41 02 00 01 00 0F ... [00/01]   Volume: 41 02 00 01 00 0D ... [00..7F]
  //   Drum  Play/Mute: 41 02 00 08 00 02 ... [00/01]   Volume: 41 02 00 08 00 01 ... [00..7F]
  //   Step  Play/Mute: 41 02 00 09 00 02 ... [00/01]   Volume: 41 02 00 09 00 01 ... [00..7F]
  // ---------------------------------------------------------------------------
  static Uint8List mixerOsc1MuteSysEx(int globalCh, {required bool play}) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x01, param: 0x0E, value: play ? 0 : 1);

  static Uint8List mixerOsc2MuteSysEx(int globalCh, {required bool play}) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x01, param: 0x0F, value: play ? 0 : 1);

  static Uint8List mixerOsc1VolumeSysEx(int globalCh, int volume) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x01, param: 0x0C, value: volume.clamp(0, 127));

  static Uint8List mixerOsc2VolumeSysEx(int globalCh, int volume) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x01, param: 0x0D, value: volume.clamp(0, 127));

  static Uint8List mixerDrumTrackMuteSysEx(int globalCh, {required bool play}) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x08, param: 0x02, value: play ? 0 : 1);

  static Uint8List mixerDrumTrackVolumeSysEx(int globalCh, int volume) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x08, param: 0x01, value: volume.clamp(0, 127));

  static Uint8List mixerStepSeqMuteSysEx(int globalCh, {required bool play}) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x09, param: 0x02, value: play ? 0 : 1);

  static Uint8List mixerStepSeqVolumeSysEx(int globalCh, int volume) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x09, param: 0x01, value: volume.clamp(0, 127));

  // ---------------------------------------------------------------------------
  // Audio In (Menu Prog -> A. Play -> A2. Audio Controller) — hasil hardware sniffing.
  //   Global Audio In (02 00 01 00):
  //     10 Use Global Audio In Setting (G-Set): 00 = OFF, 01 = ON
  //     11 Audio In Select (saat G-Set OFF)   : 00 = LINE, 01 = MIC
  //   Audio In - LINE (02 00 13 00):
  //     00 Level (0..127), 01 Send 1 (0..127), 02 Send 2 (0..127),
  //     03 Bus Select (00=L/R, 01..05=IFX1..IFX5, 06=Off),
  //     04 FX Control Bus (00=Off, 01=FC1, 02=FC2),
  //     05 Play/Mute (00=Play, 01=Mute)
  //   Audio In - MIC (02 00 14 00):
  //     00 Level (0..127), 01 Send 1 (0..127), 02 Send 2 (0..127),
  //     03 Bus Select (00..06), 04 FX Control Bus (00..02),
  //     05 Play/Mute (00=Play, 01=Mute), 06 Pan (0..127: L000..C064..R127)
  // ---------------------------------------------------------------------------
  static const List<String> audioInBusOptions = ['L/R', 'IFX1', 'IFX2', 'IFX3', 'IFX4', 'IFX5', 'Off'];
  static const List<String> audioInFxCtrlOptions = ['Off', 'FC1', 'FC2'];

  static Uint8List audioInUseGlobalSysEx(int globalCh, bool useGlobal) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x01, param: 0x10, value: useGlobal ? 1 : 0);

  static Uint8List audioInSelectSysEx(int globalCh, {required bool isMic}) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x01, param: 0x11, value: isMic ? 1 : 0);

  // Audio In - LINE (02 00 13 00)
  static Uint8List audioInLineLevelSysEx(int globalCh, int level) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x13, param: 0x00, value: level.clamp(0, 127));

  static Uint8List audioInLineSend1SysEx(int globalCh, int send1) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x13, param: 0x01, value: send1.clamp(0, 127));

  static Uint8List audioInLineSend2SysEx(int globalCh, int send2) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x13, param: 0x02, value: send2.clamp(0, 127));

  static Uint8List audioInLineBusSelectSysEx(int globalCh, int busIndex) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x13, param: 0x03, value: busIndex.clamp(0, 6));

  static Uint8List audioInLineFxCtrlBusSysEx(int globalCh, int fxCtrlIndex) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x13, param: 0x04, value: fxCtrlIndex.clamp(0, 2));

  static Uint8List audioInLineMuteSysEx(int globalCh, {required bool play}) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x13, param: 0x05, value: play ? 0 : 1);

  // Audio In - MIC (02 00 14 00)
  static Uint8List audioInMicLevelSysEx(int globalCh, int level) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x14, param: 0x00, value: level.clamp(0, 127));

  static Uint8List audioInMicSend1SysEx(int globalCh, int send1) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x14, param: 0x01, value: send1.clamp(0, 127));

  static Uint8List audioInMicSend2SysEx(int globalCh, int send2) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x14, param: 0x02, value: send2.clamp(0, 127));

  static Uint8List audioInMicBusSelectSysEx(int globalCh, int busIndex) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x14, param: 0x03, value: busIndex.clamp(0, 6));

  static Uint8List audioInMicFxCtrlBusSysEx(int globalCh, int fxCtrlIndex) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x14, param: 0x04, value: fxCtrlIndex.clamp(0, 2));

  static Uint8List audioInMicMuteSysEx(int globalCh, {required bool play}) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x14, param: 0x05, value: play ? 0 : 1);

  static Uint8List audioInMicPanSysEx(int globalCh, int pan) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x14, param: 0x06, value: pan.clamp(0, 127));

  // ---------------------------------------------------------------------------
  // Menu Prog -> B. Basic (P1: Basic/Ctrls) — hasil pemetaan hardware KROSS 2
  // Menggunakan format 0x41 [Grup 4-Byte] [ParamIndex] [Value 5-Byte 7-Bit Signed]
  //   A. Grup 03 00 00 00 — Program Basic & Scale
  //   B. Grup 03 00 06 00 — Pitch, Portamento & Bend Range
  // ---------------------------------------------------------------------------
  static const List<String> basicOscModes = ['Single', 'Double', 'Drums'];
  static const List<String> basicScaleKeys = [
    'C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B',
  ];

  // A. Grup 03 00 00 00 — Program Basic & Scale
  static Uint8List basicOscModeSysEx(int globalCh, int modeIndex) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x00, value: modeIndex.clamp(0, 2));

  static Uint8List basicHoldSysEx(int globalCh, bool on) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x01, value: on ? 1 : 0);

  static Uint8List basicVoiceAssignSysEx(int globalCh, {required bool isMono}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x02, value: isMono ? 1 : 0);

  static Uint8List basicSingleTriggerSysEx(int globalCh, bool on) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x03, value: on ? 1 : 0);

  static const List<String> basicMonoPriorities = ['Low', 'High', 'Last'];
  static const List<String> basicMonoLegatoModes = ['Normal', 'Use Legato Offset'];

  static Uint8List basicPolyLegatoSysEx(int globalCh, bool on) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x04, value: on ? 1 : 0);

  /// Alias kompatibilitas ke `basicPolyLegatoSysEx` (0x04).
  static Uint8List basicLegatoSysEx(int globalCh, bool on) => basicPolyLegatoSysEx(globalCh, on);

  static Uint8List basicMonoPrioritySysEx(int globalCh, int priorityIndex) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x05, value: priorityIndex.clamp(0, 2));

  static Uint8List basicMonoLegatoSysEx(int globalCh, bool on) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x06, value: on ? 1 : 0);

  static Uint8List basicMonoLegatoOffsetSysEx(int globalCh, {required bool useLegatoOffset}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x07, value: useLegatoOffset ? 1 : 0);

  static Uint8List basicUnisonVoicesSysEx(int globalCh, int voices) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x08, value: voices.clamp(2, 6));

  static Uint8List basicUnisonOnSysEx(int globalCh, bool on) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x09, value: on ? 1 : 0);

  static Uint8List basicUnisonDetuneSysEx(int globalCh, int cents) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x0A, value: cents.clamp(0, 99));

  static Uint8List basicUnisonThicknessSysEx(int globalCh, int thickness) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x0B, value: thickness.clamp(0, 9));

  static Uint8List basicHalfDamperSysEx(int globalCh, bool on) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x0C, value: on ? 1 : 0);

  static Uint8List basicHoldBottomKeySysEx(int globalCh, int note) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x0D, value: note.clamp(0, 127));

  static Uint8List basicHoldTopKeySysEx(int globalCh, int note) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x0E, value: note.clamp(0, 127));

  static Uint8List basicScaleTypeSysEx(int globalCh, int scaleIndex) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x0F, value: scaleIndex.clamp(0, 32));

  static Uint8List basicScaleKeySysEx(int globalCh, int keyIndex) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x10, value: keyIndex.clamp(0, 11));

  static Uint8List basicScaleRandomSysEx(int globalCh, int randomVal) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x11, value: randomVal.clamp(0, 7));

  // B2. Note On (grup 03 00 00 00, index 0x12..0x17)
  static Uint8List basicOsc1BottomKeySysEx(int globalCh, int note) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x12, value: note.clamp(0, 127));

  static Uint8List basicOsc1TopKeySysEx(int globalCh, int note) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x13, value: note.clamp(0, 127));

  static Uint8List basicOsc2BottomKeySysEx(int globalCh, int note) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x14, value: note.clamp(0, 127));

  static Uint8List basicOsc2TopKeySysEx(int globalCh, int note) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x00, 0x00], paramIndex: 0x15, value: note.clamp(0, 127));

  /// Konversi delay Note-On `0000..5000 ms` ke byte SysEx `0..97` (`0x00..0x61`).
  static int noteOnDelayMsToByte(int ms) => ((ms.clamp(0, 5000) * 97) / 5000).round().clamp(0, 97);

  /// Konversi byte SysEx `0..97` (`0x00..0x61`) ke nilai UI `0000..5000 ms`.
  static int noteOnDelayByteToMs(int byteVal) => ((byteVal.clamp(0, 97) * 5000) / 97).round().clamp(0, 5000);

  /// Note-on Control: Delay [ms] (`0000..5000 ms` -> `0x00..0x61`) pada `03 00 03 00 21` (`osc1_ms3_bottom_vel`).
  static Uint8List basicNoteOnDelaySysEx(int globalCh, int delayMsOrKeyOff) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x03, 0x00, 0x03, 0x00],
        paramIndex: 0x21,
        value: noteOnDelayMsToByte(delayMsOrKeyOff),
      );

  /// Note-on Control: Mode (`0 = Key`, `1 = Key Damper`) pada `03 00 03 00 22` (`osc1_ms3_xfade`).
  static Uint8List basicNoteOnModeSysEx(int globalCh, {required bool keyPlusDamper}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x03, 0x00, 0x03, 0x00],
        paramIndex: 0x22,
        value: keyPlusDamper ? 1 : 0,
      );

  // B. Grup 03 00 06 00 (OSC1) & 03 00 16 00 (OSC2) — Pitch, Portamento & Bend Range
  static Uint8List oscOctaveSysEx(int globalCh, {required int oscNumber, required int octave}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: [0x03, 0x00, oscNumber == 2 ? 0x16 : 0x06, 0x00],
        paramIndex: 0x00,
        value: octave.clamp(-2, 2),
      );

  static Uint8List oscTransposeSysEx(int globalCh, {required int oscNumber, required int transpose}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: [0x03, 0x00, oscNumber == 2 ? 0x16 : 0x06, 0x00],
        paramIndex: 0x01,
        value: transpose.clamp(-12, 12),
      );

  // C. Grup 03 00 03 00 (OSC1) & 03 00 13 00 (OSC2) — Multisample Layers MS1..MS4
  static const List<String> multisampleBanks = [
    'RomM', 'RomS', 'KG1 M', 'KG1 S', 'KG2 M', 'KG4 M', 'KG4 S',
  ];
  static const Map<String, int> multisampleBankIds = {
    'RomM': 0x00,
    'RomS': 0x01,
    'KG1 M': 0x04,
    'KG1 S': 0x05,
    'KG2 M': 0x06,
    'KG4 M': 0x0A,
    'KG4 S': 0x0B,
  };
  static int multisampleBankIdForName(String bank) {
    final norm = bank == 'KG4S' ? 'KG4 S' : (bank == 'Stereo' ? 'RomS' : (bank == 'Mono' ? 'RomM' : bank));
    return multisampleBankIds[norm] ?? 0x00;
  }
  static String multisampleBankNameForId(int bankId) {
    for (final entry in multisampleBankIds.entries) {
      if (entry.value == bankId) return entry.key;
    }
    return 'RomM';
  }
  static const List<String> msVelocityCurves = ['Linear', 'Power', 'Layer'];

  static List<int> _oscMsGroup(int oscNumber) => [0x03, 0x00, oscNumber == 2 ? 0x13 : 0x03, 0x00];

  static Uint8List oscMsEnableSysEx(int globalCh, {required int oscNumber, required int msIndex, required bool enabled}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: _oscMsGroup(oscNumber), paramIndex: 0x00 + (msIndex.clamp(0, 3) * 6), value: enabled ? 1 : 0);

  static Uint8List oscMsBankSysEx(int globalCh, {required int oscNumber, required int msIndex, required int bankIndex}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: _oscMsGroup(oscNumber), paramIndex: 0x01 + (msIndex.clamp(0, 3) * 6), value: bankIndex.clamp(0, 15));

  static Uint8List oscMsLevelSysEx(int globalCh, {required int oscNumber, required int msIndex, required int level}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: _oscMsGroup(oscNumber), paramIndex: 0x03 + (msIndex.clamp(0, 3) * 6), value: level.clamp(0, 127));

  /// Sub-index `00 02` (+6 per MS): nomor urut Multisample 7-bit (`0..2047`).
  static Uint8List oscMsNumberSysEx(int globalCh, {required int oscNumber, required int msIndex, required int msNumber}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: _oscMsGroup(oscNumber), paramIndex: 0x02 + (msIndex.clamp(0, 3) * 6), value: msNumber.clamp(0, 2047));

  /// Sub-index `00 04` (+6 per MS): pasangan offset/sub-index Multisample (`00 00`).
  static Uint8List oscMsSubIndexSysEx(int globalCh, {required int oscNumber, required int msIndex, int subValue = 0}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: _oscMsGroup(oscNumber), paramIndex: 0x04 + (msIndex.clamp(0, 3) * 6), value: subValue.clamp(0, 2047));

  /// Urutan inisialisasi saat berpindah ke bank ekspansi (`KG1 M=04`, `KG1 S=05`, `KG2 M=06`, `KG4 M=0A`, `KG4 S=0B`):
  /// 1) `00 01` = bankId, 2) `00 04` = 0, 3) `00 02` = 0, 4) `00 05` = 0 (reverse=0).
  static List<Uint8List> oscMsBankInitSequenceSysEx(
    int globalCh, {
    required int oscNumber,
    required int msIndex,
    required int bankId,
  }) {
    if (bankId >= 0x04) {
      return [
        oscMsBankSysEx(globalCh, oscNumber: oscNumber, msIndex: msIndex, bankIndex: bankId),
        oscMsSubIndexSysEx(globalCh, oscNumber: oscNumber, msIndex: msIndex, subValue: 0),
        oscMsNumberSysEx(globalCh, oscNumber: oscNumber, msIndex: msIndex, msNumber: 0),
        oscMsReverseSysEx(globalCh, oscNumber: oscNumber, msIndex: msIndex, reverse: false),
      ];
    }
    return [
      oscMsBankSysEx(globalCh, oscNumber: oscNumber, msIndex: msIndex, bankIndex: bankId),
    ];
  }

  /// Mengembalikan pasangan paket SysEx 0-based murni untuk memilih Multisample (berlaku untuk OSC1 & OSC2):
  /// - RomM (`0x00`) & RomS (`0x01`) -> `00 02` = `msNumber` + `00 04` = `00 00`
  /// - Bank ekspansi (`0x04..0x0B`) -> `00 04` = `00 00` + `00 02` = `msNumber`
  static List<Uint8List> oscMsNumberPairSysEx(
    int globalCh, {
    required int oscNumber,
    required int msIndex,
    required int bankIndex,
    required int msNumber,
  }) {
    final safeNum = msNumber.clamp(0, 2047);
    if (bankIndex >= 0x04) {
      return [
        oscMsSubIndexSysEx(globalCh, oscNumber: oscNumber, msIndex: msIndex, subValue: 0),
        oscMsNumberSysEx(globalCh, oscNumber: oscNumber, msIndex: msIndex, msNumber: safeNum),
      ];
    }
    return [
      oscMsNumberSysEx(globalCh, oscNumber: oscNumber, msIndex: msIndex, msNumber: safeNum),
      oscMsSubIndexSysEx(globalCh, oscNumber: oscNumber, msIndex: msIndex, subValue: 0),
    ];
  }

  static Uint8List oscMsReverseSysEx(int globalCh, {required int oscNumber, required int msIndex, required bool reverse}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: _oscMsGroup(oscNumber), paramIndex: 0x05 + (msIndex.clamp(0, 3) * 6), value: reverse ? 1 : 0);

  static Uint8List oscMsBottomVelSysEx(int globalCh, {required int oscNumber, required int msIndex, required int bottomVel}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: _oscMsGroup(oscNumber), paramIndex: 0x18 + (msIndex.clamp(0, 3) * 3), value: bottomVel.clamp(1, 127));

  static Uint8List oscMsCrossfadeSysEx(int globalCh, {required int oscNumber, required int msIndex, required int xfade}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: _oscMsGroup(oscNumber), paramIndex: 0x19 + (msIndex.clamp(0, 3) * 3), value: xfade.clamp(0, 127));

  static Uint8List oscMsCurveSysEx(int globalCh, {required int oscNumber, required int msIndex, required int curveIndex}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: _oscMsGroup(oscNumber), paramIndex: 0x1A + (msIndex.clamp(0, 3) * 3), value: curveIndex.clamp(0, 2));

  /// Master Velocity Split / Zone (MS1–MS4) pada grup `03 00 03 00` (OSC1) & `03 00 13 00` (OSC2):
  ///   0x23 = Zone Bottom (001..127), 0x24 = Zone Top (001..127)
  static Uint8List oscMasterZoneBottomSysEx(int globalCh, {required int oscNumber, required int bottom}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: _oscMsGroup(oscNumber), paramIndex: 0x23, value: bottom.clamp(1, 127));

  static Uint8List oscMasterZoneTopSysEx(int globalCh, {required int oscNumber, required int top}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: _oscMsGroup(oscNumber), paramIndex: 0x24, value: top.clamp(1, 127));

  /// Program Pitch & Bend Range per OSC (`03 00 06 00` untuk OSC1, `03 00 16 00` untuk OSC2):
  static Uint8List oscProgramTransposeSysEx(int globalCh, {required int oscNumber, required int semitones}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: [0x03, 0x00, oscNumber == 2 ? 0x16 : 0x06, 0x00], paramIndex: 0x01, value: semitones.clamp(-12, 12));

  static Uint8List oscProgramTuneSysEx(int globalCh, {required int oscNumber, required int cents}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: [0x03, 0x00, oscNumber == 2 ? 0x16 : 0x06, 0x00], paramIndex: 0x02, value: cents.clamp(-50, 50));

  static Uint8List oscProgramJsBendUpSysEx(int globalCh, {required int oscNumber, required int semitones}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: [0x03, 0x00, oscNumber == 2 ? 0x16 : 0x06, 0x00], paramIndex: 0x0F, value: semitones.clamp(-24, 24));

  static Uint8List oscProgramJsBendDownSysEx(int globalCh, {required int oscNumber, required int semitones}) =>
      paramChange5ByteSignedSysEx(globalCh, group4: [0x03, 0x00, oscNumber == 2 ? 0x16 : 0x06, 0x00], paramIndex: 0x10, value: semitones.clamp(-24, 24));

  /// OSC1 (`03 00 06 00 12`) & OSC2 (`03 00 16 00 12`) Freq Ofs Hz (`-10.0..+10.0` -> `-100..+100`).
  static Uint8List oscFreqOffsetSysEx(int globalCh, {required int oscNumber, required double freqOfsHz}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: [0x03, 0x00, oscNumber == 2 ? 0x16 : 0x06, 0x00],
        paramIndex: 0x12,
        value: (freqOfsHz.clamp(-10.0, 10.0) * 10).round(),
      );

  /// Parameter grup Pitch `03 00 06 00 [subId]` (Pitch, Pitch EG Mod, LFO1/LFO2 Mod, Portamento).
  static Uint8List oscPitchGroupParamSysEx(int globalCh, {required int paramIndex, required int value}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x03, 0x00, 0x06, 0x00],
        paramIndex: paramIndex & 0x7F,
        value: value,
      );

  /// Pitch EG (`03 00 01 00 [subId]`):
  ///   00=StartLvl, 01=AtkTime, 02=AtkLvl, 03=DcyTime, 04=BrkLvl, 05=SlpTime, 06=RelTime, 07=RelLvl/TModRel,
  ///   09=LModStart, 0A=LModAtk, 0B=LModBrk, 11=TModAtk, 12=TModDcy, 13=TModSlp,
  ///   14=AtkCurve, 15=DcyCurve, 16=SlpCurve, 17=RelCurve, 18=AMS Source, 19=Reset AMS Int
  static Uint8List pitchEgParamSysEx(int globalCh, {required int paramIndex, required int value}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x03, 0x00, 0x01, 0x00],
        paramIndex: paramIndex & 0x7F,
        value: value,
      );

  static Uint8List basicTransposeSysEx(int globalCh, int semitones) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x06, 0x00], paramIndex: 0x01, value: semitones.clamp(-12, 12));

  static Uint8List basicTuneSysEx(int globalCh, int cents) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x06, 0x00], paramIndex: 0x02, value: cents.clamp(-50, 50));

  static Uint8List basicPortamentoEnableSysEx(int globalCh, bool on) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x06, 0x00], paramIndex: 0x0B, value: on ? 1 : 0);

  static Uint8List basicPortamentoFingeredSysEx(int globalCh, bool on) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x06, 0x00], paramIndex: 0x0C, value: on ? 1 : 0);

  static Uint8List basicPortamentoTimeSysEx(int globalCh, int time) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x06, 0x00], paramIndex: 0x0E, value: time.clamp(0, 127));

  static Uint8List basicJsBendUpSysEx(int globalCh, int semitones) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x06, 0x00], paramIndex: 0x0F, value: semitones.clamp(-24, 24));

  static Uint8List basicJsBendDownSysEx(int globalCh, int semitones) =>
      paramChange5ByteSignedSysEx(globalCh, group4: const [0x03, 0x00, 0x06, 0x00], paramIndex: 0x10, value: semitones.clamp(-24, 24));

  // ---------------------------------------------------------------------------
  // Arpeggiator (Menu Prog -> Play -> Arp, blok 02 00 07 00) — hasil hardware sniffing.
  //   00 Pattern   : 14-bit [MSB][LSB], 0 = UP, 1 = DOWN, 2 = ALT1, 3 = ALT2, 4 = RANDOM, 5.. = 0000..1279
  //   01 Resolution: 0=1/16T 1=1/16 2=1/8T 3=1/8 4=1/4T 5=1/4 6=1/1T 7=1/1
  //   02 Octave    : 0..3 (= 1..4 oct)
  //   (Gate / Velocity / Swing ada di blok 02 00 06 00 [02/03/04], bipolar -64..+63)
  //   06 Sort / 07 Latch / 08 Key Sync / 09 Keyboard : 00 = OFF, 01 = ON
  // ---------------------------------------------------------------------------
  static const List<String> arpResolutionOrder = ['1/16T', '1/16', '1/8T', '1/8', '1/4T', '1/4', '1/1T', '1/1'];

  /// Konversi nomor pola internal (-5..-1 preset UP..RANDOM, 0..1279 user) -> indeks SysEx (0..1284).
  static int arpPatternNumberToIndex(int patternNumber) => (patternNumber + 5).clamp(0, 1284);

  /// Konversi indeks SysEx (0..1284) -> nomor pola internal (-5..1279).
  static int arpPatternIndexToNumber(int index) => index.clamp(0, 1284) - 5;

  static Uint8List arpPatternSysEx(int globalCh, int patternNumber) {
    final idx = arpPatternNumberToIndex(patternNumber);
    return buildSysEx(globalCh, funcParameterChange,
        [0x02, 0x00, 0x07, 0x00, 0x00, 0x00, 0x00, 0x00, (idx >> 7) & 0x7F, idx & 0x7F]);
  }

  static Uint8List arpResolutionSysEx(int globalCh, int resolutionIndex) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x07, param: 0x01, value: resolutionIndex.clamp(0, 7));

  static Uint8List arpOctaveSysEx(int globalCh, int octave) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x07, param: 0x02, value: (octave - 1).clamp(0, 3));

  /// Arp Gate / Velocity / Swing — blok 02 00 06 00 [02/03/04], bipolar -64..+63
  /// (-64 = 7F 40, 0 = 00 00, +63 = 00 3F).
  static Uint8List _arpBipolarSysEx(int globalCh, int param, int value) {
    final enc = encodeSigned14Bit(value.clamp(-64, 63));
    return buildSysEx(globalCh, funcParameterChange,
        [0x02, 0x00, 0x06, 0x00, param & 0x7F, 0x00, 0x00, 0x00, enc.msb, enc.lsb]);
  }

  static Uint8List arpGateSysEx(int globalCh, int value) => _arpBipolarSysEx(globalCh, 0x02, value);
  static Uint8List arpVelocitySysEx(int globalCh, int value) => _arpBipolarSysEx(globalCh, 0x03, value);
  static Uint8List arpSwingSysEx(int globalCh, int value) => _arpBipolarSysEx(globalCh, 0x04, value);

  static Uint8List _arpToggleSysEx(int globalCh, int param, bool on) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x07, param: param, value: on ? 1 : 0);

  static Uint8List arpSortSysEx(int globalCh, bool on) => _arpToggleSysEx(globalCh, 0x06, on);
  static Uint8List arpLatchSysEx(int globalCh, bool on) => _arpToggleSysEx(globalCh, 0x07, on);
  static Uint8List arpKeySyncSysEx(int globalCh, bool on) => _arpToggleSysEx(globalCh, 0x08, on);
  static Uint8List arpKeyboardSysEx(int globalCh, bool on) => _arpToggleSysEx(globalCh, 0x09, on);

  // ---------------------------------------------------------------------------
  // COMBI A. PLAY — Timbre Mixer & Arp A/B (modeByte 0x00, 18-byte SysEx 0x41)
  // Diverifikasi langsung dari hardware sniffing Korg KROSS 2:
  //   Global Combi (00 00 01 00):
  //     0x0E = Step Seq On/Off, 0x0F = Pad Sampler On/Off
  //   Timbre 1..16 (00 00 [09..18] 00):
  //     0x00 = Program Select (14-bit), 0x01 = Pan, 0x02 = Volume,
  //     0x03 = Status (0=OFF, 1=INT, 2=EXT), 0x21 = Mute (0=Play, 1=Mute), 0x22 = Solo
  //   Combi Arp Master (00 00 02 00):
  //     0x02 = Gate, 0x03 = Velocity, 0x04 = Swing (bipolar -64..+63)
  //   Combi Arp A (00 00 03 00) & Arp B (00 00 04 00):
  //     0x00 = Pattern (0..1284), 0x01 = Resolution (0..7), 0x02 = Octave (0..3),
  //     0x06 = Sort, 0x07 = Latch, 0x08 = Key Sync, 0x09 = Keyboard, 0x0A = Run
  // ---------------------------------------------------------------------------
  static int combiTimbreGroupByte(int timbreIndex) => 0x09 + timbreIndex.clamp(0, 15);

  static Uint8List combiTimbreProgramSelectSysEx(int globalCh, int timbreIndex, int progIndex) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: combiTimbreGroupByte(timbreIndex),
        param: 0x00,
        value: progIndex.clamp(0, 16383),
      );

  static Uint8List combiTimbrePanSysEx(int globalCh, int timbreIndex, int pan) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: combiTimbreGroupByte(timbreIndex),
        param: 0x01,
        value: pan.clamp(0, 127),
      );

  static Uint8List combiTimbreVolumeSysEx(int globalCh, int timbreIndex, int volume) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: combiTimbreGroupByte(timbreIndex),
        param: 0x02,
        value: volume.clamp(0, 127),
      );

  static Uint8List combiTimbreStatusSysEx(int globalCh, int timbreIndex, int statusIndex) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: combiTimbreGroupByte(timbreIndex),
        param: 0x03,
        value: statusIndex.clamp(0, 2),
      );

  static Uint8List combiTimbreMuteSysEx(int globalCh, int timbreIndex, bool muted) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: combiTimbreGroupByte(timbreIndex),
        param: 0x21,
        value: muted ? 1 : 0,
      );

  static Uint8List combiTimbreSoloSysEx(int globalCh, int timbreIndex, bool solo) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: combiTimbreGroupByte(timbreIndex),
        param: 0x22,
        value: solo ? 1 : 0,
      );

  /// Combi A. Play — Run 1–16 (Assign Timbre 1..16 ke Arpeggiator A & B):
  /// Grup `00 00 [09..18] 00`, Index `09`, 18-byte `0x41` (`0=OFF, 1=A, 2=B, 3=A+B`).
  static Uint8List combiTimbreArpAssignSysEx(int globalCh, int timbreIndex, int assignValue) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: combiTimbreGroupByte(timbreIndex),
        param: 0x09,
        value: assignValue.clamp(0, 3),
      );

  static Uint8List combiStepSeqOnOffSysEx(int globalCh, bool on) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x01, param: 0x0E, value: on ? 1 : 0);

  static Uint8List combiPadSamplerOnOffSysEx(int globalCh, bool on) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x01, param: 0x0F, value: on ? 1 : 0);

  static Uint8List _combiArpBipolarSysEx(int globalCh, int param, int value) {
    return paramChange5ByteSignedSysEx(
      globalCh,
      group4: const [modeCombi, 0x00, 0x02, 0x00],
      paramIndex: param & 0x7F,
      value: value.clamp(-64, 63),
    );
  }

  /// Combi Tempo (Grup 00 00 02 00 Index 00, 18-byte 0x41, cent-BPM 4000..30000):
  /// Mis. 67.00 BPM -> 6700 -> `00 00 00 34 2C`.
  static Uint8List combiTempoChangeSysEx(int globalCh, double bpm) {
    final enc = encodeTempoCentBpm(bpm);
    return buildSysEx(globalCh, funcParameterChange, [
      modeCombi,
      0x00,
      0x02,
      0x00,
      0x00,
      0x00,
      0x00,
      enc[0],
      enc[1],
      enc[2],
    ]);
  }

  // ---------------------------------------------------------------------------
  // COMBI A. PLAY — Audio / Controller & Realtime Controls (modeByte 0x00, 18B)
  // Diverifikasi langsung dari hardware sniffing Korg KROSS 2:
  //   Global (00 00 01 00): 06/07 SW1/2 Assign, 08/09 SW1/2 On, 0A/0B SW1/2 Mode,
  //     0C Use Global Audio In, 0D Active Input (0=LINE, 1=MIC), 10 RT Ctrl Group
  //   LINE (00 00 22 00): 00 Level, 01 Send1, 02 Send2, 03 Bus, 04 FXCtrl, 05 Mute, 06 Pan
  //   MIC  (00 00 23 00): 00 Level, 01 Send1, 02 Send2, 03 Bus, 04 FXCtrl, 05 Mute, 06 Pan
  //   RT FX: 00 00 1A 00 11 (Insert FX / Master FX), 00 00 21 00 07 (MFX2 / Reverb)
  //   RT Status 0x4F:18B: 00 00 00 00 [00 Velocity, 01 Octave, 05 AudioIn, 06 Gain]
  // ---------------------------------------------------------------------------
  static Uint8List combiSw1AssignSysEx(int globalCh, int assignIndex) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x01, param: 0x06, value: assignIndex.clamp(0, 5));

  static Uint8List combiSw2AssignSysEx(int globalCh, int assignIndex) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x01, param: 0x07, value: assignIndex.clamp(0, 5));

  static Uint8List combiSw1SysEx(int globalCh, bool on) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x01, param: 0x08, value: on ? 1 : 0);

  static Uint8List combiSw2SysEx(int globalCh, bool on) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x01, param: 0x09, value: on ? 1 : 0);

  static Uint8List combiSw1ModeSysEx(int globalCh, {required bool isMomentary}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x01, param: 0x0A, value: isMomentary ? 1 : 0);

  static Uint8List combiSw2ModeSysEx(int globalCh, {required bool isMomentary}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x01, param: 0x0B, value: isMomentary ? 1 : 0);

  static Uint8List combiAudioInUseGlobalSysEx(int globalCh, bool useGlobal) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x01, param: 0x0C, value: useGlobal ? 1 : 0);

  static Uint8List combiAudioInSelectSysEx(int globalCh, {required bool isMic}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x01, param: 0x0D, value: isMic ? 1 : 0);

  static Uint8List combiAudioInLineLevelSysEx(int globalCh, int level) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x22, param: 0x00, value: level.clamp(0, 127));

  static Uint8List combiAudioInLineSend1SysEx(int globalCh, int send1) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x22, param: 0x01, value: send1.clamp(0, 127));

  static Uint8List combiAudioInLineSend2SysEx(int globalCh, int send2) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x22, param: 0x02, value: send2.clamp(0, 127));

  static Uint8List combiAudioInLineBusSelectSysEx(int globalCh, int busIndex) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x22, param: 0x03, value: busIndex.clamp(0, 6));

  static Uint8List combiAudioInLineFxCtrlBusSysEx(int globalCh, int ctrlIndex) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x22, param: 0x04, value: ctrlIndex.clamp(0, 2));

  static Uint8List combiAudioInLineMuteSysEx(int globalCh, {required bool play}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x22, param: 0x05, value: play ? 0 : 1);

  static Uint8List combiAudioInLinePanSysEx(int globalCh, int pan) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x22, param: 0x06, value: pan.clamp(0, 127));

  static Uint8List combiAudioInMicLevelSysEx(int globalCh, int level) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x23, param: 0x00, value: level.clamp(0, 127));

  static Uint8List combiAudioInMicSend1SysEx(int globalCh, int send1) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x23, param: 0x01, value: send1.clamp(0, 127));

  static Uint8List combiAudioInMicSend2SysEx(int globalCh, int send2) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x23, param: 0x02, value: send2.clamp(0, 127));

  static Uint8List combiAudioInMicBusSelectSysEx(int globalCh, int busIndex) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x23, param: 0x03, value: busIndex.clamp(0, 6));

  static Uint8List combiAudioInMicFxCtrlBusSysEx(int globalCh, int ctrlIndex) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x23, param: 0x04, value: ctrlIndex.clamp(0, 2));

  static Uint8List combiAudioInMicMuteSysEx(int globalCh, {required bool play}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x23, param: 0x05, value: play ? 0 : 1);

  static Uint8List combiAudioInMicPanSysEx(int globalCh, int pan) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x23, param: 0x06, value: pan.clamp(0, 127));

  static Uint8List combiRtInsertFxLevelSysEx(int globalCh, int level) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x1A, param: 0x11, value: level.clamp(0, 127));

  static Uint8List combiRtMfx2ReverbLevelSysEx(int globalCh, int level) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x21, param: 0x07, value: level.clamp(0, 127));

  /// 18-byte 0x4F Realtime Status (format hardware Korg KROSS 2 Combi).
  static Uint8List combiRealtimeStatus18SysEx(int globalCh, int index, int value) =>
      buildSysEx(globalCh, funcRealtimeStatus, [
        0x00,
        0x00,
        0x00,
        0x00,
        index & 0x7F,
        0x00,
        0x00,
        0x00,
        0x00,
        value & 0x7F,
      ]);

  /// Combi Realtime Controls Velocity (Normal=0 / Light Touch=1) — 18-byte `0x4F` identik RX hardware.
  static Uint8List combiRtVelocitySysEx(int globalCh, {required bool lightTouch}) =>
      combiRealtimeStatus18SysEx(globalCh, 0x00, lightTouch ? 1 : 0);

  /// Combi Realtime Controls Octave (Off=0 / (-1)=1) — 18-byte `0x4F` identik RX hardware.
  static Uint8List combiRtOctaveSysEx(int globalCh, bool on) =>
      combiRealtimeStatus18SysEx(globalCh, 0x01, on ? 1 : 0);

  static Uint8List combiArpGateSysEx(int globalCh, int value) =>
      _combiArpBipolarSysEx(globalCh, 0x02, value);

  static Uint8List combiArpVelocitySysEx(int globalCh, int value) =>
      _combiArpBipolarSysEx(globalCh, 0x03, value);

  static Uint8List combiArpSwingSysEx(int globalCh, int value) =>
      _combiArpBipolarSysEx(globalCh, 0x04, value);

  static Uint8List combiArpPatternSysEx(
    int globalCh, {
    required bool isArpB,
    required int patternNumber,
  }) {
    final idx = arpPatternNumberToIndex(patternNumber);
    return programParam10SysEx(
      globalCh,
      modeByte: modeCombi,
      group: isArpB ? 0x04 : 0x03,
      param: 0x00,
      value: idx,
    );
  }

  static Uint8List combiArpResolutionSysEx(
    int globalCh, {
    required bool isArpB,
    required int resolutionIndex,
  }) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: isArpB ? 0x04 : 0x03,
        param: 0x01,
        value: resolutionIndex.clamp(0, 7),
      );

  static Uint8List combiArpOctaveSysEx(
    int globalCh, {
    required bool isArpB,
    required int octave,
  }) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: isArpB ? 0x04 : 0x03,
        param: 0x02,
        value: (octave - 1).clamp(0, 3),
      );

  static Uint8List combiArpSortSysEx(int globalCh, {required bool isArpB, required bool on}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: isArpB ? 0x04 : 0x03, param: 0x06, value: on ? 1 : 0);

  static Uint8List combiArpLatchSysEx(int globalCh, {required bool isArpB, required bool on}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: isArpB ? 0x04 : 0x03, param: 0x07, value: on ? 1 : 0);

  static Uint8List combiArpKeySyncSysEx(int globalCh, {required bool isArpB, required bool on}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: isArpB ? 0x04 : 0x03, param: 0x08, value: on ? 1 : 0);

  static Uint8List combiArpKeyboardSysEx(int globalCh, {required bool isArpB, required bool on}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: isArpB ? 0x04 : 0x03, param: 0x09, value: on ? 1 : 0);

  static Uint8List combiArpRunSysEx(int globalCh, {required bool isArpB, required bool on}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: isArpB ? 0x04 : 0x03, param: 0x0A, value: on ? 1 : 0);

  // Combi ARP Scan Zone A (00 00 03 00) & B (00 00 04 00) — hasil hardware sniffing:
  //   0x0B = Top Key (0..127), 0x0C = Bottom Key (0..127),
  //   0x0D = Top Velocity (1..127), 0x0E = Bottom Velocity (1..127)
  static Uint8List combiArpScanTopKeySysEx(int globalCh, {required bool isArpB, required int key}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: isArpB ? 0x04 : 0x03, param: 0x0B, value: key.clamp(0, 127));

  static Uint8List combiArpScanBottomKeySysEx(int globalCh, {required bool isArpB, required int key}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: isArpB ? 0x04 : 0x03, param: 0x0C, value: key.clamp(0, 127));

  static Uint8List combiArpScanTopVelocitySysEx(int globalCh, {required bool isArpB, required int velocity}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: isArpB ? 0x04 : 0x03, param: 0x0D, value: velocity.clamp(1, 127));

  static Uint8List combiArpScanBottomVelocitySysEx(int globalCh, {required bool isArpB, required int velocity}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: isArpB ? 0x04 : 0x03, param: 0x0E, value: velocity.clamp(1, 127));

  // ---------------------------------------------------------------------------
  // COMBI B. TIMBRE — Scale (00 00 01 00 [03/04/05]), Tone/EG Adjust (0x34..0x3B),
  // MIDI/OSC (0x04..0x08, 0x0A), Delay (0x0F..0x12), & MIDI Filter (0x14..0x20)
  // Diverifikasi langsung dari hardware sniffing Korg KROSS 2 (semua 18-byte 0x41)
  // ---------------------------------------------------------------------------
  static Uint8List combiScaleTypeSysEx(int globalCh, int typeIndex) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x01, param: 0x03, value: typeIndex.clamp(0, 41));

  static Uint8List combiScaleKeySysEx(int globalCh, int keyIndex) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x01, param: 0x04, value: keyIndex.clamp(0, 11));

  static Uint8List combiScaleRandomSysEx(int globalCh, int randomVal) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x01, param: 0x05, value: randomVal.clamp(0, 7));

  static Uint8List combiTimbreSignedParamSysEx(
    int globalCh, {
    required int timbreIndex,
    required int paramIndex,
    required int value,
  }) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: [modeCombi, 0x00, combiTimbreGroupByte(timbreIndex), 0x00],
        paramIndex: paramIndex,
        value: value,
      );

  // Tone Adjust & EG Adjust per Timbre 1..16 (0x34..0x3B, bipolar -64..+64, 5-byte signed)
  static Uint8List combiTimbreToneCutoffSysEx(int globalCh, int timbreIndex, int val) =>
      combiTimbreSignedParamSysEx(globalCh, timbreIndex: timbreIndex, paramIndex: 0x34, value: val.clamp(-64, 64));

  static Uint8List combiTimbreToneResonanceSysEx(int globalCh, int timbreIndex, int val) =>
      combiTimbreSignedParamSysEx(globalCh, timbreIndex: timbreIndex, paramIndex: 0x35, value: val.clamp(-64, 64));

  static Uint8List combiTimbreToneEgIntSysEx(int globalCh, int timbreIndex, int val) =>
      combiTimbreSignedParamSysEx(globalCh, timbreIndex: timbreIndex, paramIndex: 0x36, value: val.clamp(-64, 64));

  static Uint8List combiTimbreToneVelIntSysEx(int globalCh, int timbreIndex, int val) =>
      combiTimbreSignedParamSysEx(globalCh, timbreIndex: timbreIndex, paramIndex: 0x37, value: val.clamp(-64, 64));

  static Uint8List combiTimbreEgAttackSysEx(int globalCh, int timbreIndex, int val) =>
      combiTimbreSignedParamSysEx(globalCh, timbreIndex: timbreIndex, paramIndex: 0x38, value: val.clamp(-64, 64));

  static Uint8List combiTimbreEgDecaySysEx(int globalCh, int timbreIndex, int val) =>
      combiTimbreSignedParamSysEx(globalCh, timbreIndex: timbreIndex, paramIndex: 0x39, value: val.clamp(-64, 64));

  static Uint8List combiTimbreEgSustainSysEx(int globalCh, int timbreIndex, int val) =>
      combiTimbreSignedParamSysEx(globalCh, timbreIndex: timbreIndex, paramIndex: 0x3A, value: val.clamp(-64, 64));

  static Uint8List combiTimbreEgReleaseSysEx(int globalCh, int timbreIndex, int val) =>
      combiTimbreSignedParamSysEx(globalCh, timbreIndex: timbreIndex, paramIndex: 0x3B, value: val.clamp(-64, 64));

  // MIDI / OSC per Timbre 1..16 (0x04..0x08, 0x0A)
  static Uint8List combiTimbreMidiChSysEx(int globalCh, int timbreIndex, int midiChZeroBased) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x04, value: midiChZeroBased.clamp(0, 15));

  static Uint8List combiTimbreBankMsbSysEx(int globalCh, int timbreIndex, int msb) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x05, value: msb.clamp(0, 127));

  static Uint8List combiTimbreBankLsbSysEx(int globalCh, int timbreIndex, int lsb) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x06, value: lsb.clamp(0, 127));

  static Uint8List combiTimbreForceOscModeSysEx(int globalCh, int timbreIndex, int modeIdx) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x07, value: modeIdx.clamp(0, 3));

  static Uint8List combiTimbreOscSelectSysEx(int globalCh, int timbreIndex, int oscIdx) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x08, value: oscIdx.clamp(0, 2));

  static Uint8List combiTimbrePortamentoSysEx(int globalCh, int timbreIndex, int portamento) =>
      combiTimbreSignedParamSysEx(globalCh, timbreIndex: timbreIndex, paramIndex: 0x0A, value: portamento.clamp(-1, 127));

  // Pitch / Other per Timbre 1..16 (hasil hardware sniffing: 0x0B Transpose, 0x0C Detune, 0x0E Bend Range, 18B signed)
  static Uint8List combiTimbreTransposeSysEx(int globalCh, int timbreIndex, int transpose) =>
      combiTimbreSignedParamSysEx(globalCh, timbreIndex: timbreIndex, paramIndex: 0x0B, value: transpose.clamp(-60, 60));

  static Uint8List combiTimbreDetuneSysEx(int globalCh, int timbreIndex, int detune) =>
      combiTimbreSignedParamSysEx(globalCh, timbreIndex: timbreIndex, paramIndex: 0x0C, value: detune.clamp(-1200, 1200));

  static Uint8List combiTimbreBendRangeSysEx(int globalCh, int timbreIndex, int bendRange) =>
      combiTimbreSignedParamSysEx(globalCh, timbreIndex: timbreIndex, paramIndex: 0x0E, value: bendRange.clamp(-25, 24));

  // Delay per Timbre 1..16 (0x0F Delay Time step 0..97, 0x10 Base Note 0..9, 0x11 Tempo Sync, 0x12 Note Times 1..32)
  static Uint8List combiTimbreDelayTimeSysEx(int globalCh, int timbreIndex, int delayStep) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x0F, value: delayStep.clamp(0, 97));

  static Uint8List combiTimbreDelayBaseNoteSysEx(int globalCh, int timbreIndex, int baseNoteIdx) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x10, value: baseNoteIdx.clamp(0, 9));

  static Uint8List combiTimbreDelayTempoSyncSysEx(int globalCh, int timbreIndex, bool on) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x11, value: on ? 1 : 0);

  static Uint8List combiTimbreDelayNoteTimesSysEx(int globalCh, int timbreIndex, int times) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x12, value: times.clamp(1, 32));

  // Key / Vel Zone per Timbre 1..16 (hasil hardware sniffing, 18-byte 0x41):
  //   0x23 Key Top, 0x24 Key Top Slope, 0x25 Key Bottom Slope, 0x26 Key Bottom,
  //   0x27 Vel Top, 0x28 Vel Top Slope, 0x29 Vel Bottom Slope, 0x2A Vel Bottom
  static Uint8List combiTimbreKeyTopSysEx(int globalCh, int timbreIndex, int key) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x23, value: key.clamp(0, 127));

  static Uint8List combiTimbreKeyTopSlopeSysEx(int globalCh, int timbreIndex, int slope) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x24, value: slope.clamp(0, 127));

  static Uint8List combiTimbreKeyBottomSlopeSysEx(int globalCh, int timbreIndex, int slope) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x25, value: slope.clamp(0, 127));

  static Uint8List combiTimbreKeyBottomSysEx(int globalCh, int timbreIndex, int key) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x26, value: key.clamp(0, 127));

  static Uint8List combiTimbreVelTopSysEx(int globalCh, int timbreIndex, int vel) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x27, value: vel.clamp(1, 127));

  static Uint8List combiTimbreVelTopSlopeSysEx(int globalCh, int timbreIndex, int slope) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x28, value: slope.clamp(0, 127));

  static Uint8List combiTimbreVelBottomSlopeSysEx(int globalCh, int timbreIndex, int slope) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x29, value: slope.clamp(0, 127));

  static Uint8List combiTimbreVelBottomSysEx(int globalCh, int timbreIndex, int vel) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: 0x2A, value: vel.clamp(1, 127));

  // ---------------------------------------------------------------------------
  // COMBI D. DRUM TRACK (Grup 00 00 05 00, 18-byte 0x41) — Verified Hardware Sniffing
  //   0x01 = Drum Pattern No. (14-bit unsigned, 0..1023, misal 774 = 06 06)
  //   0x02 = Trigger Mode (0 = Start Immediately, 1 = Wait KBD Trigger)
  //   0x03 = Trigger Latch (0 = Off, 1 = On)
  //   0x04 = Sync (0 = Off, 1 = On)
  //   0x05 = Zone Keyboard Bottom (0..127)
  //   0x06 = Zone Keyboard Top (0..127)
  //   0x07 = Zone Velocity Bottom (1..127)
  //   0x08 = Zone Velocity Top (1..127)
  //   0x09 = Drum Pattern Shift (-24..+24, 5-byte signed)
  //   0x0A = Drum Track On/Off (0 = Off, 1 = On)
  //   0x0B = MIDI Out Ch (0..16: 0='1G', 1='2'..15='16', 16='Global Channel')
  // ---------------------------------------------------------------------------
  static const List<Map<String, dynamic>> combiDrumTrackParamSchema = [
    {'key': 'drum_pattern_no', 'label': 'Drum Pattern No.', 'group': '00 00 05 00', 'paramIndex': 0x01, 'packetLen': 18, 'verified': true},
    {'key': 'trigger_mode', 'label': 'Trigger Mode', 'group': '00 00 05 00', 'paramIndex': 0x02, 'packetLen': 18, 'verified': true},
    {'key': 'trigger_latch', 'label': 'Trigger Latch', 'group': '00 00 05 00', 'paramIndex': 0x03, 'packetLen': 18, 'verified': true},
    {'key': 'sync', 'label': 'Sync', 'group': '00 00 05 00', 'paramIndex': 0x04, 'packetLen': 18, 'verified': true},
    {'key': 'zone_key_bottom', 'label': 'Zone Keyboard Bottom', 'group': '00 00 05 00', 'paramIndex': 0x05, 'packetLen': 18, 'verified': true},
    {'key': 'zone_key_top', 'label': 'Zone Keyboard Top', 'group': '00 00 05 00', 'paramIndex': 0x06, 'packetLen': 18, 'verified': true},
    {'key': 'zone_vel_bottom', 'label': 'Zone Velocity Bottom', 'group': '00 00 05 00', 'paramIndex': 0x07, 'packetLen': 18, 'verified': true},
    {'key': 'zone_vel_top', 'label': 'Zone Velocity Top', 'group': '00 00 05 00', 'paramIndex': 0x08, 'packetLen': 18, 'verified': true},
    {'key': 'drum_pattern_shift', 'label': 'Drum Pattern Shift', 'group': '00 00 05 00', 'paramIndex': 0x09, 'packetLen': 18, 'verified': true},
    {'key': 'drum_track_on_off', 'label': 'Drum Track On/Off', 'group': '00 00 05 00', 'paramIndex': 0x0A, 'packetLen': 18, 'verified': true},
    {'key': 'midi_out_ch', 'label': 'MIDI Out Ch', 'group': '00 00 05 00', 'paramIndex': 0x0B, 'packetLen': 18, 'verified': true},
  ];

  static Uint8List combiDrumTrackPatternNoSysEx(int globalCh, int patternNo) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x05, param: 0x01, value: patternNo.clamp(0, 1023));

  static Uint8List combiDrumTrackTriggerModeSysEx(int globalCh, int modeIndex) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x05, param: 0x02, value: modeIndex.clamp(0, 1));

  static Uint8List combiDrumTrackLatchSysEx(int globalCh, bool on) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x05, param: 0x03, value: on ? 1 : 0);

  static Uint8List combiDrumTrackSyncSysEx(int globalCh, bool on) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x05, param: 0x04, value: on ? 1 : 0);

  static Uint8List combiDrumTrackKeyBottomSysEx(int globalCh, int key) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x05, param: 0x05, value: key.clamp(0, 127));

  static Uint8List combiDrumTrackKeyTopSysEx(int globalCh, int key) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x05, param: 0x06, value: key.clamp(0, 127));

  static Uint8List combiDrumTrackVelBottomSysEx(int globalCh, int vel) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x05, param: 0x07, value: vel.clamp(1, 127));

  static Uint8List combiDrumTrackVelTopSysEx(int globalCh, int vel) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x05, param: 0x08, value: vel.clamp(1, 127));

  static Uint8List combiDrumTrackShiftSysEx(int globalCh, int shift) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [modeCombi, 0x00, 0x05, 0x00],
        paramIndex: 0x09,
        value: shift.clamp(-24, 24),
      );

  static Uint8List combiDrumTrackOnOffSysEx(int globalCh, bool on) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x05, param: 0x0A, value: on ? 1 : 0);

  static Uint8List combiDrumTrackMidiOutChSysEx(int globalCh, int chIndex) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x05, param: 0x0B, value: chIndex.clamp(0, 16));

  // ---------------------------------------------------------------------------
  // COMBI E. STEP (Step Sequencer) — Verified Hardware Sniffing (semua 18-byte 0x41)
  //   Grup 00 00 18 00 (Timbre 16): 00 Program (14-bit), 01 Pan, 02 Volume, 21 Play/Mute
  //   Grup 00 00 06 00 (MOD): 01 Velocity, 02 Swing (signed), 03 Accent
  //   Grup 00 00 07 00: 00 Resolution (0..7 = 1/48..1/4)
  //   Grup 00 00 08 00: 00 Steps/Beat (0..2 = x1/x2/x4), 01 Length (1..64),
  //     02 + 2*i = Tone (i+1) Instrument Select (Note 0..127),
  //     03 + 2*i = Tone (i+1) Group / ALL (0..7)
  // ---------------------------------------------------------------------------
  static Uint8List combiStepSeqMuteSysEx(int globalCh, {required bool play}) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x18, param: 0x21, value: play ? 0 : 1);

  static Uint8List combiStepSeqProgramSysEx(int globalCh, int progVal) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x18, param: 0x00, value: progVal.clamp(0, 16383));

  static Uint8List combiStepSeqPanSysEx(int globalCh, int pan) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x18, param: 0x01, value: pan.clamp(0, 127));

  static Uint8List combiStepSeqVolumeSysEx(int globalCh, int volume) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x18, param: 0x02, value: volume.clamp(0, 127));

  static Uint8List combiStepSeqModVelocitySysEx(int globalCh, int velocity) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [modeCombi, 0x00, 0x06, 0x00],
        paramIndex: 0x01,
        value: velocity.clamp(-100, 127),
      );

  static Uint8List combiStepSeqModSwingSysEx(int globalCh, int swing) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [modeCombi, 0x00, 0x06, 0x00],
        paramIndex: 0x02,
        value: swing.clamp(-100, 100),
      );

  static Uint8List combiStepSeqModAccentSysEx(int globalCh, int accent) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x06, param: 0x03, value: accent.clamp(0, 127));

  static Uint8List combiStepSeqResolutionSysEx(int globalCh, int resIndex) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x07, param: 0x00, value: resIndex.clamp(0, 7));

  static Uint8List combiStepSeqStepsPerBeatSysEx(int globalCh, int spbIndex) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x08, param: 0x00, value: spbIndex.clamp(0, 2));

  static Uint8List combiStepSeqLengthSysEx(int globalCh, int length) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: 0x08, param: 0x01, value: length.clamp(1, 64));

  static Uint8List combiStepSeqToneInstrumentSysEx(int globalCh, int toneIndex, int note) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: 0x08,
        param: 0x02 + (toneIndex.clamp(0, 11) * 2),
        value: note.clamp(0, 127),
      );

  static Uint8List combiStepSeqToneGroupSysEx(int globalCh, int toneIndex, int groupIndex) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: 0x08,
        param: 0x03 + (toneIndex.clamp(0, 11) * 2),
        value: groupIndex.clamp(0, 7),
      );

  /// Bitmask 12-bit untuk Step `1..64` pada `Grup 00 00 08 [00/01]` (hasil hardware sniffing):
  /// - Stride `+3` per step dengan 7-bit rollover pada byte ke-10 (`raw[10]`):
  ///   - Step 01 = `08 00 1B` (27), Step 02 = `08 00 1E` (30), ..., Step 34 = `08 00 7E` (126)
  ///   - Step 35 = `08 01 01` (129), Step 36 = `08 01 04` (132), ..., Step 64 = `08 01 58` (216)
  /// - Tone 01 (Kick) = bit 0 (`0x01`), Tone 02 (Snare 1) = bit 1 (`0x02`), ..., Tone 12 (SFX) = bit 11 (`0x800`).
  static const int combiStepSeqBitmaskBaseIndex = 0x1B;
  static const int combiStepSeqBitmaskStride = 3;

  static Uint8List combiStepSeqStepBitmaskSysEx(int globalCh, int stepIndex0Based, int bitmask12Bit) {
    final linear = combiStepSeqBitmaskBaseIndex + (stepIndex0Based.clamp(0, 63) * combiStepSeqBitmaskStride);
    final paramHi = (linear >> 7) & 0x7F;
    final paramLo = linear & 0x7F;
    final v = bitmask12Bit & 0x0FFF;
    return buildSysEx(
      globalCh,
      funcParameterChange,
      [modeCombi, 0x00, 0x08, paramHi, paramLo, 0x00, 0x00, 0x00, (v >> 7) & 0x7F, v & 0x7F],
    );
  }

  // ---------------------------------------------------------------------------
  // PROG H. STEP SEQ (Step Sequencer) — Verified Hardware Sniffing (semua 18-byte 0x41)
  //   Grup 02 00 09 00: 00 Program (14-bit), 01 Volume (0..127), 02 Play/Mute (0/1),
  //                     03 Detune (-50..+50 signed), 04 BUS 1 Select (0..6)
  //   Grup 02 00 01 00: 12 Solo (0/1)
  //   Grup 02 00 03 00 (MOD): 01 Velocity (signed), 02 Swing (signed), 03 Accent (0..127)
  //   Grup 02 00 04 00: 00 Resolution (0..7 = 1/48..1/4)
  //   Grup 02 00 05 [00/01]: 00 Steps/Beat (0..2), 01 Length (1..64),
  //     02 + 2*i = Tone (i+1) Instrument Select (Note 0..127),
  //     03 + 2*i = Tone (i+1) Group / ALL (0..7),
  //     1B + 3*s (stride +3, rollover 7-bit ke 05 01 01..58) = Step 01..64 Bitmask 12-bit
  // ---------------------------------------------------------------------------
  static Uint8List progStepSeqProgramSysEx(int globalCh, int progVal) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x09, param: 0x00, value: progVal.clamp(0, 16383));

  static Uint8List progStepSeqVolumeSysEx(int globalCh, int volume) =>
      mixerStepSeqVolumeSysEx(globalCh, volume);

  static Uint8List progStepSeqMuteSysEx(int globalCh, {required bool play}) =>
      mixerStepSeqMuteSysEx(globalCh, play: play);

  static Uint8List progStepSeqDetuneSysEx(int globalCh, int detune) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x02, 0x00, 0x09, 0x00],
        paramIndex: 0x03,
        value: detune.clamp(-50, 50),
      );

  static Uint8List progStepSeqBus1SysEx(int globalCh, int busIndex) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x09, param: 0x04, value: busIndex.clamp(0, 6));

  static Uint8List progStepSeqSoloSysEx(int globalCh, bool solo) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x01, param: 0x12, value: solo ? 1 : 0);

  static Uint8List progStepSeqModVelocitySysEx(int globalCh, int velocity) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x02, 0x00, 0x03, 0x00],
        paramIndex: 0x01,
        value: velocity.clamp(-100, 127),
      );

  static Uint8List progStepSeqModSwingSysEx(int globalCh, int swing) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x02, 0x00, 0x03, 0x00],
        paramIndex: 0x02,
        value: swing.clamp(-100, 100),
      );

  static Uint8List progStepSeqModAccentSysEx(int globalCh, int accent) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x03, param: 0x03, value: accent.clamp(0, 127));

  static Uint8List progStepSeqResolutionSysEx(int globalCh, int resIndex) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x04, param: 0x00, value: resIndex.clamp(0, 7));

  static Uint8List progStepSeqStepsPerBeatSysEx(int globalCh, int spbIndex) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x05, param: 0x00, value: spbIndex.clamp(0, 2));

  static Uint8List progStepSeqLengthSysEx(int globalCh, int length) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x05, param: 0x01, value: length.clamp(1, 64));

  static Uint8List progStepSeqToneInstrumentSysEx(int globalCh, int toneIndex, int note) =>
      programParam10SysEx(
        globalCh,
        modeByte: 0x02,
        group: 0x05,
        param: 0x02 + (toneIndex.clamp(0, 11) * 2),
        value: note.clamp(0, 127),
      );

  static Uint8List progStepSeqToneGroupSysEx(int globalCh, int toneIndex, int groupIndex) =>
      programParam10SysEx(
        globalCh,
        modeByte: 0x02,
        group: 0x05,
        param: 0x03 + (toneIndex.clamp(0, 11) * 2),
        value: groupIndex.clamp(0, 7),
      );

  static Uint8List progStepSeqStepBitmaskSysEx(int globalCh, int stepIndex0Based, int bitmask12Bit) {
    final linear = combiStepSeqBitmaskBaseIndex + (stepIndex0Based.clamp(0, 63) * combiStepSeqBitmaskStride);
    final paramHi = (linear >> 7) & 0x7F;
    final paramLo = linear & 0x7F;
    final v = bitmask12Bit & 0x0FFF;
    return buildSysEx(
      globalCh,
      funcParameterChange,
      [0x02, 0x00, 0x05, paramHi, paramLo, 0x00, 0x00, 0x00, (v >> 7) & 0x7F, v & 0x7F],
    );
  }

  // ---------------------------------------------------------------------------
  // COMBI F. IFX — Timbre 1..16 Routing (Grup 00 00 [09..18] 00, Index 0x2B..0x2E)
  // Diverifikasi langsung dari hardware sniffing Korg KROSS 2 (semua 18-byte 0x41)
  //   0x2B = Bus Select (0=L/R, 1..5=IFX1..5, 0x0C=Off, 0x0D=DKit)
  //   0x2C = Ctrl Bus (0=Off, 1=FC1, 2=FC2)
  //   0x2D = Send 1 / MFX1 (0..127)
  //   0x2E = Send 2 / MFX2 (0..127)
  // ---------------------------------------------------------------------------
  static int combiTimbreBusSelectToSysEx(String bus) => switch (bus) {
        'L/R' => 0x00,
        'IFX1' => 0x01,
        'IFX2' => 0x02,
        'IFX3' => 0x03,
        'IFX4' => 0x04,
        'IFX5' => 0x05,
        'Off' => 0x0C,
        'DKit' => 0x0D,
        _ => 0x00,
      };

  static String combiTimbreBusSelectFromSysEx(int val) => switch (val) {
        0x00 => 'L/R',
        0x01 => 'IFX1',
        0x02 => 'IFX2',
        0x03 => 'IFX3',
        0x04 => 'IFX4',
        0x05 => 'IFX5',
        0x06 || 0x0C => 'Off',
        0x0D => 'DKit',
        _ => 'L/R',
      };

  static Uint8List combiTimbreBusSelectSysEx(int globalCh, int timbreIndex, String bus) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: combiTimbreGroupByte(timbreIndex),
        param: 0x2B,
        value: combiTimbreBusSelectToSysEx(bus),
      );

  static Uint8List combiTimbreCtrlBusSysEx(int globalCh, int timbreIndex, int ctrlBusIdx) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: combiTimbreGroupByte(timbreIndex),
        param: 0x2C,
        value: ctrlBusIdx.clamp(0, 2),
      );

  static Uint8List combiTimbreSend1SysEx(int globalCh, int timbreIndex, int send1) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: combiTimbreGroupByte(timbreIndex),
        param: 0x2D,
        value: send1.clamp(0, 127),
      );

  static Uint8List combiTimbreSend2SysEx(int globalCh, int timbreIndex, int send2) =>
      programParam10SysEx(
        globalCh,
        modeByte: modeCombi,
        group: combiTimbreGroupByte(timbreIndex),
        param: 0x2E,
        value: send2.clamp(0, 127),
      );

  // MIDI Filter per Timbre 1..16 (0x14..0x20)
  static Uint8List combiTimbreMidiFilterSysEx(int globalCh, int timbreIndex, int filterParamIdx, bool on) =>
      programParam10SysEx(globalCh, modeByte: modeCombi, group: combiTimbreGroupByte(timbreIndex), param: filterParamIdx & 0x7F, value: on ? 1 : 0);

  /// SW1 Assign Target (0..5) — hasil hardware sniffing Korg KROSS 2:
  /// F0 42 3g 00 01 49 41 02 00 01 00 06 00 00 00 00 [00..05] F7
  static Uint8List sw1AssignSysEx(int globalCh, int assignIndex) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x01, param: 0x06, value: assignIndex.clamp(0, 5));

  /// SW2 Assign Target (0..5) — hasil hardware sniffing Korg KROSS 2:
  /// F0 42 3g 00 01 49 41 02 00 01 00 07 00 00 00 00 [00..05] F7
  static Uint8List sw2AssignSysEx(int globalCh, int assignIndex) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x01, param: 0x07, value: assignIndex.clamp(0, 5));

  /// SW1 Mode (0 = Toggle, 1 = Momentary) — hasil hardware sniffing Korg KROSS 2:
  /// F0 42 3g 00 01 49 41 02 00 01 00 0A 00 00 00 00 [00/01] F7
  static Uint8List sw1ModeSysEx(int globalCh, {required bool isMomentary}) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x01, param: 0x0A, value: isMomentary ? 1 : 0);

  /// SW2 Mode (0 = Toggle, 1 = Momentary) — hasil hardware sniffing Korg KROSS 2:
  /// F0 42 3g 00 01 49 41 02 00 01 00 0B 00 00 00 00 [00/01] F7
  static Uint8List sw2ModeSysEx(int globalCh, {required bool isMomentary}) =>
      programParam10SysEx(globalCh, modeByte: 0x02, group: 0x01, param: 0x0B, value: isMomentary ? 1 : 0);

  /// Write Program / Select Prefix (`02 00 01 00 00 = 00`):
  /// F0 42 3g 00 01 49 41 02 00 01 00 00 00 00 00 00 00 F7
  static Uint8List writeProgramPrefixSysEx(int globalCh) => buildSysEx(
        globalCh,
        funcParameterChange,
        [0x02, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00],
      );

  /// SW1: F0 42 3g 00 01 49 41 02 00 01 00 08 00 00 00 00 <01|00> F7
  static Uint8List sw1SysEx(int globalCh, bool on) => buildSysEx(
        globalCh,
        funcParameterChange,
        [0x02, 0x00, 0x01, 0x00, 0x08, 0x00, 0x00, 0x00, 0x00, on ? 0x01 : 0x00],
      );

  // ===========================================================================
  // PROG -> 16: P-FX ROUTING, 17: P-IFX (IFX1-5) & 18: P-MFX (41:18B Sniffed)
  // ===========================================================================

  // 16-1 BUS (Grup 02 00 01 00): 03=Bus Select, 04=FX Control Bus, 05=Use Drum Kit Setting
  static Uint8List progFxBusSelectSysEx(int globalCh, int busIndex) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x02, 0x00, 0x01, 0x00],
        paramIndex: 0x03,
        value: busIndex.clamp(0, 6),
      );

  static Uint8List progFxCtrlBusSysEx(int globalCh, int fxCtrlIndex) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x02, 0x00, 0x01, 0x00],
        paramIndex: 0x04,
        value: fxCtrlIndex.clamp(0, 2),
      );

  static Uint8List progFxUseDrumKitSysEx(int globalCh, bool enabled) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x02, 0x00, 0x01, 0x00],
        paramIndex: 0x05,
        value: enabled ? 1 : 0,
      );

  // 16-2 SEND: OSC1 (03 00 0F 00) & OSC2 (03 00 1F 00) -> 03=Send 1 (MFX1), 04=Send 2 (MFX2)
  static Uint8List progOscSend1SysEx(int globalCh, {required int oscNumber, required int value}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: [0x03, 0x00, oscNumber == 2 ? 0x1F : 0x0F, 0x00],
        paramIndex: 0x03,
        value: value.clamp(0, 127),
      );

  static Uint8List progOscSend2SysEx(int globalCh, {required int oscNumber, required int value}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: [0x03, 0x00, oscNumber == 2 ? 0x1F : 0x0F, 0x00],
        paramIndex: 0x04,
        value: value.clamp(0, 127),
      );

  // 16-3/4 PROG IFX1..IFX5 Setup & Mixer (Grup 02 00 0A 00)
  // & COMBI F. IFX Setup & Mixer (Grup 00 00 19 00 — Verified Hardware Sniffing):
  //   Effect=00..04, On/Off=05..09, Pan=0A..0E, Bus=0F..13,
  //   Send1=14..18, Send2=19..1D, FXCtrl=1E..22, Chain=28..2B (IFX1..4),
  //   ChainTo=2C..2E (IFX1..3), ControlCh (Combi)=2F..33 (IFX1..5: 0..15=1..16, 16=Global, 17=All Routed)
  static List<int> _ifxSetupGroup4({required bool isCombi}) =>
      isCombi ? const [modeCombi, 0x00, 0x19, 0x00] : const [0x02, 0x00, 0x0A, 0x00];

  static Uint8List ifxEffectSelectSysEx(int globalCh, int slotIndex, int effectTypeId, {bool isCombi = false}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: _ifxSetupGroup4(isCombi: isCombi),
        paramIndex: 0x00 + slotIndex.clamp(0, 4),
        value: effectTypeId.clamp(0, 134),
      );

  static Uint8List ifxOnOffSysEx(int globalCh, int slotIndex, bool on, {bool isCombi = false}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: _ifxSetupGroup4(isCombi: isCombi),
        paramIndex: 0x05 + slotIndex.clamp(0, 4),
        value: on ? 1 : 0,
      );

  static Uint8List ifxPanSysEx(int globalCh, int slotIndex, int pan, {bool isCombi = false}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: _ifxSetupGroup4(isCombi: isCombi),
        paramIndex: 0x0A + slotIndex.clamp(0, 4),
        value: pan.clamp(0, 127),
      );

  static Uint8List ifxBusSysEx(int globalCh, int slotIndex, int busIndex, {bool isCombi = false}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: _ifxSetupGroup4(isCombi: isCombi),
        paramIndex: 0x0F + slotIndex.clamp(0, 4),
        value: busIndex.clamp(0, 1),
      );

  static Uint8List ifxSend1SysEx(int globalCh, int slotIndex, int send1, {bool isCombi = false}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: _ifxSetupGroup4(isCombi: isCombi),
        paramIndex: 0x14 + slotIndex.clamp(0, 4),
        value: send1.clamp(0, 127),
      );

  static Uint8List ifxSend2SysEx(int globalCh, int slotIndex, int send2, {bool isCombi = false}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: _ifxSetupGroup4(isCombi: isCombi),
        paramIndex: 0x19 + slotIndex.clamp(0, 4),
        value: send2.clamp(0, 127),
      );

  static Uint8List ifxFxCtrlBusSysEx(int globalCh, int slotIndex, int fxCtrlIndex, {bool isCombi = false}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: _ifxSetupGroup4(isCombi: isCombi),
        paramIndex: 0x1E + slotIndex.clamp(0, 4),
        value: fxCtrlIndex.clamp(0, 2),
      );

  static Uint8List ifxChainOnOffSysEx(int globalCh, int slotIndex, bool chainOn, {bool isCombi = false}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: _ifxSetupGroup4(isCombi: isCombi),
        paramIndex: 0x28 + slotIndex.clamp(0, 3),
        value: chainOn ? 1 : 0,
      );

  /// Chain To untuk IFX1..IFX3 (`slotIndex` 0..2 -> Index `2C..2E`), nilai 0-based relatif ke target valid.
  static Uint8List ifxChainToSysEx(int globalCh, int slotIndex, int relativeTargetIndex, {bool isCombi = false}) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: _ifxSetupGroup4(isCombi: isCombi),
        paramIndex: 0x2C + slotIndex.clamp(0, 2),
        value: relativeTargetIndex.clamp(0, 3),
      );

  /// Combi IFX1..IFX5 Control Ch (`00 00 19 00 [2F..33]`): `0..15 = Ch 1..16`, `16 (0x10) = Global`, `17 (0x11) = All Routed`.
  static Uint8List combiIfxControlChSysEx(int globalCh, int slotIndex, int controlChIndex) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [modeCombi, 0x00, 0x19, 0x00],
        paramIndex: 0x2F + slotIndex.clamp(0, 4),
        value: controlChIndex.clamp(0, 17),
      );

  // 17-1..5 IFX1..5 Effect Parameters (Grup 02 00 0B..0F 00) & 18-2..3 MFX1..2 (Grup 02 00 11..12 00)
  static Uint8List fxSlotParamSysEx(
    int globalCh, {
    required bool isMfx,
    required int slotIndex,
    required int paramIndex,
    required int value,
  }) {
    final grpByte = isMfx
        ? (0x11 + slotIndex.clamp(0, 1))
        : (0x0B + slotIndex.clamp(0, 4));
    return paramChange5ByteSignedSysEx(
      globalCh,
      group4: [0x02, 0x00, grpByte, 0x00],
      paramIndex: paramIndex & 0x7F,
      value: value,
    );
  }

  // 18-1 MFX1-2 Setup (Grup 02 00 10 00):
  //   00=MFX1 Effect, 01=MFX2 Effect, 02=MFX1 On/Off, 03=MFX2 On/Off*,
  //   04=Return 1, 05=Return 2, 06=Master FX Chain On/Off, 08=Chain Level
  //   *TODO(verify-hw): Pada log sniff MFX2 On/Off sempat tertangkap di 0x01 (val=106, bentrok
  //   dengan MFX2 Effect Select val=107). Index 0x03 dipakai mengikuti pola MFX1 On/Off = 0x02.
  static Uint8List mfxEffectSelectSysEx(int globalCh, int slotIndex, int effectTypeId) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x02, 0x00, 0x10, 0x00],
        paramIndex: slotIndex == 1 ? 0x01 : 0x00,
        value: effectTypeId.clamp(0, slotIndex == 1 ? 120 : 134),
      );

  static Uint8List mfxOnOffSysEx(int globalCh, int slotIndex, bool on) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x02, 0x00, 0x10, 0x00],
        paramIndex: slotIndex == 1 ? 0x03 : 0x02,
        value: on ? 1 : 0,
      );

  static Uint8List mfxReturnSysEx(int globalCh, int slotIndex, int returnLevel) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x02, 0x00, 0x10, 0x00],
        paramIndex: slotIndex == 1 ? 0x05 : 0x04,
        value: returnLevel.clamp(0, 127),
      );

  static Uint8List mfxChainOnOffSysEx(int globalCh, bool chainOn) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x02, 0x00, 0x10, 0x00],
        paramIndex: 0x06,
        value: chainOn ? 1 : 0,
      );

  /// Master FX Chain Level: menggunakan hex aktual hasil sniff (`02 00 10 00`, Index `08`).
  static Uint8List mfxChainLevelSysEx(int globalCh, int chainLevel) =>
      paramChange5ByteSignedSysEx(
        globalCh,
        group4: const [0x02, 0x00, 0x10, 0x00],
        paramIndex: 0x08,
        value: chainLevel.clamp(0, 127),
      );

  /// SW2: F0 42 3g 00 01 49 41 02 00 01 00 09 00 00 00 00 <01|00> F7
  static Uint8List sw2SysEx(int globalCh, bool on) => buildSysEx(
        globalCh,
        funcParameterChange,
        [0x02, 0x00, 0x01, 0x00, 0x09, 0x00, 0x00, 0x00, 0x00, on ? 0x01 : 0x00],
      );

  /// DRUM TRACK ON/OFF (Menu Main): F0 42 3g 00 01 49 41 02 00 02 00 0A 00 00 00 00 <01|00> F7
  static Uint8List drumTrackSwitchSysEx(int globalCh, bool on) => buildSysEx(
        globalCh,
        funcParameterChange,
        [0x02, 0x00, 0x02, 0x00, 0x0A, 0x00, 0x00, 0x00, 0x00, on ? 0x01 : 0x00],
      );

  /// ARP ON/OFF (Menu Main): F0 42 3g 00 01 49 41 02 00 06 00 01 00 00 00 00 <01|00> F7
  static Uint8List arpSwitchSysEx(int globalCh, bool on) => buildSysEx(
        globalCh,
        funcParameterChange,
        [0x02, 0x00, 0x06, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, on ? 0x01 : 0x00],
      );

  /// REALTIME CONTROLS Select (00=TONE1, 01=TONE2, 02=EFFECT, 03=AUDIO IN 1, 04=AUDIO IN 2, 05=TEMPO)
  /// F0 42 3g 00 01 49 41 00 00 01 00 10 00 00 00 00 <00..05> F7
  static Uint8List realtimeControlSelectSysEx(int globalCh, int selectIndex) =>
      buildSysEx(
        globalCh,
        funcParameterChange,
        [0x00, 0x00, 0x01, 0x00, 0x10, 0x00, 0x00, 0x00, 0x00, selectIndex.clamp(0, 5)],
      );

  /// REALTIME CONTROLS Status 17-byte (Function 0x4F):
  /// F0 42 3g 00 01 49 4F 00 00 00 00 [Index] 00 00 00 [Val] F7
  ///   0x00: Velocity (00=Normal Touch, 01=Light Touch)
  ///   0x01: Octave (00=OFF, 01=ON)
  ///   0x03: Insert FX (00..7F)
  ///   0x04: MFX2 / Reverb (00..7F)
  ///   0x06: Audio IN Gain (00..7F -> tampilan 00..82, MAX)
  ///   0x07: Audio IN MFX2 / Reverb (00..7F)
  static Uint8List realtimeStatus17SysEx(int globalCh, int index, int value) =>
      buildSysEx(
        globalCh,
        funcRealtimeStatus,
        [0x00, 0x00, 0x00, 0x00, index & 0x7F, 0x00, 0x00, 0x00, value & 0x7F],
      );

  static Uint8List rtVelocitySysEx(int globalCh, {required bool lightTouch}) =>
      realtimeStatus17SysEx(globalCh, 0x00, lightTouch ? 0x01 : 0x00);

  static Uint8List rtOctaveSysEx(int globalCh, bool on) =>
      realtimeStatus17SysEx(globalCh, 0x01, on ? 0x01 : 0x00);

  static Uint8List rtInsertFxSysEx(int globalCh, int value) =>
      realtimeStatus17SysEx(globalCh, 0x03, value.clamp(0, 127));

  static Uint8List rtMfx2ReverbSysEx(int globalCh, int value) =>
      realtimeStatus17SysEx(globalCh, 0x04, value.clamp(0, 127));

  static Uint8List rtAudioGainSysEx(int globalCh, int value) =>
      realtimeStatus17SysEx(globalCh, 0x06, value.clamp(0, 127));

  static Uint8List rtAudioMfx2ReverbSysEx(int globalCh, int value) =>
      realtimeStatus17SysEx(globalCh, 0x07, value.clamp(0, 127));

  /// Daftar 7 preset Vocoder di Menu Prog -> A3. Realtime Controls.
  static const List<String> vocoderPresets = [
    'Off',
    'Vocoder Delay MW',
    'PitchMod Voice FX',
    'Vocoder Vel Choir',
    'SqrSaw Vocoder',
    'Mic & Reverb',
    'Mic & Doubled',
  ];

  /// Format label tampilan Gain Audio IN (`00`–`82`, `MAX`).
  static String formatAudioGainLabel(int value) {
    final v = value.clamp(0, 127);
    if (v >= 127) return 'MAX';
    return ((v * 82) / 126).round().clamp(0, 82).toString().padLeft(2, '0');
  }

  /// Label judul dinamis untuk knob FX Control berdasarkan preset Vocoder aktif.
  static String vocoderFxControlTitle(String preset) {
    switch (preset) {
      case 'Vocoder Delay MW':
      case 'PitchMod Voice FX':
      case 'Vocoder Vel Choir':
      case 'SqrSaw Vocoder':
        return 'Formant Shift';
      case 'Mic & Reverb':
        return 'Dry/Wet Balance';
      case 'Mic & Doubled':
        return 'Multitap Delay';
      default:
        return 'FX Control';
    }
  }

  /// Format nilai dinamis knob FX Control (CC#001, 0..127) sesuai preset Vocoder.
  static String formatVocoderFxControlValue(String preset, int value) {
    final v = value.clamp(0, 127);
    switch (preset) {
      case 'Vocoder Delay MW':
      case 'PitchMod Voice FX':
      case 'Vocoder Vel Choir':
      case 'SqrSaw Vocoder':
        final shift = ((v / 127.0) * 4.0 - 2.0).round().clamp(-2, 2);
        return shift > 0 ? '+$shift' : '$shift';
      case 'Mic & Reverb':
        if (v == 0) return 'DRY';
        if (v >= 127) return 'WET';
        final wet = ((v * 99) / 127).round().clamp(1, 99);
        final dry = (100 - wet).clamp(1, 99);
        return '$wet:${dry.toString().padLeft(2, '0')}';
      case 'Mic & Doubled':
        return v.clamp(1, 127).toString();
      default:
        return v.toString();
    }
  }

  /// REALTIME CONTROLS Status 18-byte (Function 0x4F):
  ///   subId 0x02: Master Effect (00=Off, 01=On)
  ///   subId 0x05: Audio In 1 (00=Off, 01=On)
  ///   subId 0x08: Audio In 2 Source (00=Line, 01=Mic)
  static Uint8List realtimeStatusSysEx(int globalCh, int subId, int value) =>
      buildSysEx(
        globalCh,
        funcRealtimeStatus,
        [0x00, 0x00, 0x00, 0x00, subId & 0x7F, 0x00, 0x00, 0x00, 0x00, value & 0x7F],
      );

  /// Generic SysEx Parameter Change (Function 0x41) untuk parameter editor mendalam.
  static Uint8List parameterChange({
    required int globalCh,
    required int paramGroup,
    required int paramIndex,
    required int subIndex,
    required int value,
  }) {
    final v = value & 0x3FFF;
    return buildSysEx(globalCh, funcParameterChange, [
      paramGroup & 0x7F,
      paramIndex & 0x7F,
      subIndex & 0x7F,
      (v >> 7) & 0x7F,
      v & 0x7F,
    ]);
  }

  /// Konversi BPM (40.00..300.00) -> 4-byte 7-bit (`BPM × 100`):
  ///   40.00 BPM (4000)  -> 00 00 1F 20
  ///   300.00 BPM (30000) -> 00 01 6A 30
  static List<int> encodeTempoCentBpm4(double bpm) {
    final raw = (bpm * 100.0).round().clamp(4000, 30000);
    return [
      (raw >> 21) & 0x7F,
      (raw >> 14) & 0x7F,
      (raw >> 7) & 0x7F,
      raw & 0x7F,
    ];
  }

  /// Konversi 4-byte 7-bit (`BPM × 100`) -> BPM (40.00..300.00).
  static double decodeTempoCentBpm4(int v0, int v1, int v2, int v3) {
    final raw = ((v0 & 0x7F) << 21) |
        ((v1 & 0x7F) << 14) |
        ((v2 & 0x7F) << 7) |
        (v3 & 0x7F);
    return (raw / 100.0).clamp(40.0, 300.0);
  }

  /// Alias kompatibilitas 3-byte tempo codec.
  static List<int> encodeTempoCentBpm(double bpm) {
    final cent = (bpm.clamp(40.0, 300.0) * 100.0).round();
    return [(cent >> 14) & 0x7F, (cent >> 7) & 0x7F, cent & 0x7F];
  }

  static double decodeTempoCentBpm(int hi, int mid, int lo) {
    final cent = ((hi & 0x7F) << 14) | ((mid & 0x7F) << 7) | (lo & 0x7F);
    return (cent / 100.0).clamp(40.0, 300.0);
  }

  /// Tempo Change (40.00–300.00 BPM, format 18-byte 02 00 06 00 00 + 5-byte 7-bit):
  /// F0 42 3g 00 01 49 41 02 00 06 00 00 00 00 [v2] [MSB] [LSB] F7
  /// Contoh: 80.97 BPM (8097) -> 00 00 00 3F 21 | 107.00 BPM (10700) -> 00 00 00 53 4C
  static Uint8List tempoChangeSysEx(int globalCh, double bpm) {
    final bytes = encodeTempoCentBpm4(bpm);
    return buildSysEx(globalCh, funcParameterChange, [0x02, 0x00, 0x06, 0x00, 0x00, 0x00, ...bytes]);
  }

  /// Tap Tempo (SysEx 0x41 grup 02 00 01 00 index 14):
  /// F0 42 3g 00 01 49 41 02 00 01 00 14 00 00 00 00 05 F7
  static Uint8List tapTempoSysEx(int globalCh) => buildSysEx(
        globalCh,
        funcParameterChange,
        [0x02, 0x00, 0x01, 0x00, 0x14, 0x00, 0x00, 0x00, 0x00, 0x05],
      );

  /// Parser dua arah untuk pesan SysEx hasil sniffing (0x41, 0x4F, 0x4E) dari Korg KROSS 2.
  static Kross2HardwareEvent? parseHardwareEvent(Uint8List raw) {
    if (raw.length < 9 || raw.first != 0xF0 || raw.last != 0xF7) return null;
    if (raw[1] != korgManufacturerId || raw[3] != 0x00 || raw[4] != 0x01 || raw[5] != 0x49) {
      return null;
    }

    final func = raw[6];
    // Mode Change (0x4E): F0 42 3g 00 01 49 4E <mode> F7
    if (func == funcModeChange && raw.length >= 9) {
      return Kross2HardwareEvent('mode', raw[7]);
    }

    // Tempo Change 17-byte (02 00 06 00 00 [v0 v1 v2 v3]) atau 18-byte
    if (func == funcParameterChange &&
        raw.length >= 17 &&
        raw[7] == 0x02 &&
        raw[9] == 0x06 &&
        raw[11] == 0x00) {
      final int raw100 = raw.length == 17
          ? (((raw[12] & 0x7F) << 21) | ((raw[13] & 0x7F) << 14) | ((raw[14] & 0x7F) << 7) | (raw[15] & 0x7F))
          : (((raw[13] & 0x7F) << 21) | ((raw[14] & 0x7F) << 14) | ((raw[15] & 0x7F) << 7) | (raw[16] & 0x7F));
      return Kross2HardwareEvent('tempo_cent_bpm', raw100.clamp(4000, 30000));
    }

    // Parameter Change (0x41) 17-byte (4B val) & 18-byte (5B val) untuk grup Program 03 00 [grpB] 00 [paramB]
    if (func == funcParameterChange &&
        raw.length >= 17 &&
        raw[7] == 0x03 &&
        raw[8] == 0x00 &&
        raw[10] == 0x00) {
      final grpB = raw[9];
      final paramB = raw[11];
      final s32 = raw.length >= 18
          ? decodeSigned32Bit5Byte(raw[12], raw[13], raw[14], raw[15], raw[16])
          : decodeSigned32Bit5Byte(0, raw[12], raw[13], raw[14], raw[15]);
      if (grpB == 0x00) {
          switch (paramB) {
            case 0x00:
              return Kross2HardwareEvent('basic_osc_mode', s32.clamp(0, 2));
            case 0x01:
              return Kross2HardwareEvent('basic_hold', s32 != 0 ? 1 : 0);
            case 0x02:
              return Kross2HardwareEvent('basic_voice_mode', s32 != 0 ? 1 : 0);
            case 0x03:
              return Kross2HardwareEvent('basic_single_trigger', s32 != 0 ? 1 : 0);
            case 0x04:
              return Kross2HardwareEvent('basic_poly_legato', s32 != 0 ? 1 : 0);
            case 0x05:
              return Kross2HardwareEvent('basic_mono_priority', s32.clamp(0, 2));
            case 0x06:
              return Kross2HardwareEvent('basic_mono_legato', s32 != 0 ? 1 : 0);
            case 0x07:
              return Kross2HardwareEvent('basic_mono_legato_offset', s32 != 0 ? 1 : 0);
            case 0x08:
              return Kross2HardwareEvent('basic_unison_voices', s32.clamp(2, 6));
            case 0x09:
              return Kross2HardwareEvent('basic_unison_on', s32 != 0 ? 1 : 0);
            case 0x0A:
              return Kross2HardwareEvent('basic_unison_detune', s32.clamp(0, 99));
            case 0x0B:
              return Kross2HardwareEvent('basic_unison_thickness', s32.clamp(0, 9));
            case 0x0C:
              return Kross2HardwareEvent('basic_half_damper', s32 != 0 ? 1 : 0);
            case 0x0D:
              return Kross2HardwareEvent('basic_hold_bottom', s32.clamp(0, 127));
            case 0x0E:
              return Kross2HardwareEvent('basic_hold_top', s32.clamp(0, 127));
            case 0x0F:
              return Kross2HardwareEvent('basic_scale_type', s32.clamp(0, 32));
            case 0x10:
              return Kross2HardwareEvent('basic_scale_key', s32.clamp(0, 11));
            case 0x11:
              return Kross2HardwareEvent('basic_scale_random', s32.clamp(0, 7));
            case 0x12:
              return Kross2HardwareEvent('basic_osc1_bottom', s32.clamp(0, 127));
            case 0x13:
              return Kross2HardwareEvent('basic_osc1_top', s32.clamp(0, 127));
            case 0x14:
              return Kross2HardwareEvent('basic_osc2_bottom', s32.clamp(0, 127));
            case 0x15:
              return Kross2HardwareEvent('basic_osc2_top', s32.clamp(0, 127));
            case 0x16:
              return Kross2HardwareEvent('basic_note_on_delay', s32.clamp(0, 5001));
            case 0x17:
              return Kross2HardwareEvent('basic_note_on_mode', s32 != 0 ? 1 : 0);
          }
        } else if (grpB == 0x06) {
          switch (paramB) {
            case 0x00:
              return Kross2HardwareEvent('osc1_octave', s32.clamp(-2, 2));
            case 0x01:
              return Kross2HardwareEvent('basic_transpose', s32.clamp(-12, 12));
            case 0x02:
              return Kross2HardwareEvent('basic_tune', s32.clamp(-50, 50));
            case 0x03:
              return Kross2HardwareEvent('osc1_pitch_ams', s32.clamp(0, 63));
            case 0x04:
              return Kross2HardwareEvent('osc1_pitch_ams_int', s32);
            case 0x05:
              return Kross2HardwareEvent('osc1_pitch_slope', s32);
            case 0x06:
              return Kross2HardwareEvent('pitch_eg_mod_int', s32);
            case 0x07:
              return Kross2HardwareEvent('pitch_eg_mod_ams', s32.clamp(0, 63));
            case 0x08:
              return Kross2HardwareEvent('pitch_eg_mod_ams_int', s32);
            case 0x09:
              return Kross2HardwareEvent('lfo1_pitch_int', s32);
            case 0x0A:
              return Kross2HardwareEvent('lfo2_pitch_int', s32);
            case 0x0B:
              return Kross2HardwareEvent('basic_portamento_enable', s32 != 0 ? 1 : 0);
            case 0x0C:
              return Kross2HardwareEvent('basic_portamento_fingered', s32 != 0 ? 1 : 0);
            case 0x0D:
              return Kross2HardwareEvent('basic_portamento_mode', s32 != 0 ? 1 : 0);
            case 0x0E:
              return Kross2HardwareEvent('basic_portamento_time', s32.clamp(0, 127));
            case 0x0F:
              return Kross2HardwareEvent('basic_js_bend_up', s32.clamp(-24, 24));
            case 0x10:
              return Kross2HardwareEvent('basic_js_bend_down', s32.clamp(-24, 24));
            case 0x11:
              return Kross2HardwareEvent('osc1_ribbon_cc16', s32.clamp(-12, 12));
            case 0x12:
              return Kross2HardwareEvent('osc1_freq_ofs', s32.clamp(-100, 100));
            case 0x13:
              return Kross2HardwareEvent('lfo1_jsy_int', s32);
            case 0x14:
              return Kross2HardwareEvent('lfo2_jsy_int', s32);
            case 0x15:
              return Kross2HardwareEvent('lfo1_pitch_ams', s32.clamp(0, 63));
            case 0x16:
              return Kross2HardwareEvent('lfo1_pitch_ams_int', s32);
            case 0x17:
              return Kross2HardwareEvent('lfo2_pitch_ams', s32.clamp(0, 63));
            case 0x18:
              return Kross2HardwareEvent('lfo2_pitch_ams_int', s32);
          }
        } else if (grpB == 0x01) {
          // Pitch EG (03 00 01 00 [00..19]) — dipisahkan ketat dari 02 00 01 00 (SW1/SW2)!
          return switch (paramB) {
            0x00 => Kross2HardwareEvent('pitch_eg_start_level', s32.clamp(-99, 99)),
            0x01 => Kross2HardwareEvent('pitch_eg_atk_time', s32.clamp(0, 99)),
            0x02 => Kross2HardwareEvent('pitch_eg_atk_level', s32.clamp(-99, 99)),
            0x03 => Kross2HardwareEvent('pitch_eg_dcy_time', s32.clamp(0, 99)),
            0x04 => Kross2HardwareEvent('pitch_eg_brk_level', s32.clamp(-99, 99)),
            0x05 => Kross2HardwareEvent('pitch_eg_slp_time', s32.clamp(0, 99)),
            0x06 => Kross2HardwareEvent('pitch_eg_rel_time', s32.clamp(0, 99)),
            0x07 => Kross2HardwareEvent('pitch_eg_rel_level', s32.clamp(-99, 99)),
            0x09 => Kross2HardwareEvent('pitch_eg_lmod_start', s32.clamp(-99, 99)),
            0x0A => Kross2HardwareEvent('pitch_eg_lmod_atk', s32.clamp(-99, 99)),
            0x0B => Kross2HardwareEvent('pitch_eg_lmod_brk', s32.clamp(-99, 99)),
            0x0C => Kross2HardwareEvent('pitch_eg_lmod2_ams', s32.clamp(0, 63)),
            0x0D => Kross2HardwareEvent('pitch_eg_lmod2_start', s32.clamp(-99, 99)),
            0x0E => Kross2HardwareEvent('pitch_eg_lmod2_atk', s32.clamp(-99, 99)),
            0x0F => Kross2HardwareEvent('pitch_eg_lmod2_brk', s32.clamp(-99, 99)),
            0x10 => Kross2HardwareEvent('pitch_eg_tmod_ams', s32.clamp(0, 63)),
            0x11 => Kross2HardwareEvent('pitch_eg_tmod_atk', s32.clamp(-99, 99)),
            0x12 => Kross2HardwareEvent('pitch_eg_tmod_dcy', s32.clamp(-99, 99)),
            0x13 => Kross2HardwareEvent('pitch_eg_tmod_slp', s32.clamp(-99, 99)),
            0x14 => Kross2HardwareEvent('pitch_eg_atk_curve', s32.clamp(0, 10)),
            0x15 => Kross2HardwareEvent('pitch_eg_dcy_curve', s32.clamp(0, 10)),
            0x16 => Kross2HardwareEvent('pitch_eg_slp_curve', s32.clamp(0, 10)),
            0x17 => Kross2HardwareEvent('pitch_eg_rel_curve', s32.clamp(0, 10)),
            0x18 => Kross2HardwareEvent('pitch_eg_ams_source', s32.clamp(0, 63)),
            0x19 => Kross2HardwareEvent('pitch_eg_reset_int', s32.clamp(-99, 99)),
            _ => null,
          };
        } else if (grpB == 0x16) {
          switch (paramB) {
            case 0x00:
              return Kross2HardwareEvent('osc2_octave', s32.clamp(-2, 2));
            case 0x01:
              return Kross2HardwareEvent('osc2_program_transpose', s32.clamp(-12, 12));
            case 0x02:
              return Kross2HardwareEvent('osc2_program_tune', s32.clamp(-50, 50));
            case 0x0F:
              return Kross2HardwareEvent('osc2_js_bend_up', s32.clamp(-24, 24));
            case 0x10:
              return Kross2HardwareEvent('osc2_js_bend_down', s32.clamp(-24, 24));
            case 0x12:
              return Kross2HardwareEvent('osc2_freq_ofs', s32.clamp(-100, 100));
          }
        } else if (grpB == 0x03 || grpB == 0x13) {
          final osc = grpB == 0x13 ? 2 : 1;
          if (paramB <= 0x17) {
            final msIdx = paramB ~/ 6;
            final sub = paramB % 6;
            switch (sub) {
              case 0:
                return Kross2HardwareEvent('osc${osc}_ms${msIdx}_enable', s32 != 0 ? 1 : 0);
              case 1:
                return Kross2HardwareEvent('osc${osc}_ms${msIdx}_bank', s32.clamp(0, 15));
              case 2:
                return Kross2HardwareEvent('osc${osc}_ms${msIdx}_number', s32.clamp(0, 2047));
              case 3:
                return Kross2HardwareEvent('osc${osc}_ms${msIdx}_level', s32.clamp(0, 127));
              case 4:
                return Kross2HardwareEvent('osc${osc}_ms${msIdx}_sub', s32.clamp(0, 2047));
              case 5:
                return Kross2HardwareEvent('osc${osc}_ms${msIdx}_reverse', s32 != 0 ? 1 : 0);
            }
          } else if (paramB == 0x23) {
            return Kross2HardwareEvent('osc${osc}_zone_bottom', s32.clamp(1, 127));
          } else if (paramB == 0x24) {
            return Kross2HardwareEvent('osc${osc}_zone_top', s32.clamp(1, 127));
          } else if (paramB >= 0x18 && paramB <= 0x22) {
            final rel = paramB - 0x18;
            final msIdx = rel ~/ 3;
            final sub = rel % 3;
            switch (sub) {
              case 0:
                return Kross2HardwareEvent('osc${osc}_ms${msIdx}_bottom_vel', s32.clamp(1, 127));
              case 1:
                return Kross2HardwareEvent('osc${osc}_ms${msIdx}_xfade', s32.clamp(0, 127));
              case 2:
                return Kross2HardwareEvent('osc${osc}_ms${msIdx}_curve', s32.clamp(0, 2));
            }
          }
        } else if (grpB == 0x07 || grpB == 0x17) {
          final f = grpB == 0x17 ? 2 : 1;
          return switch (paramB) {
            0x00 => Kross2HardwareEvent('filter${f}_routing', s32.clamp(0, 3)),
            0x01 => Kross2HardwareEvent('filter${f}_eg_ams', s32.clamp(0, 63)),
            0x02 => Kross2HardwareEvent('filter${f}_lfo1_ams', s32.clamp(0, 63)),
            0x03 => Kross2HardwareEvent('filter${f}_lfo2_ams', s32.clamp(0, 63)),
            0x04 => Kross2HardwareEvent('filter${f}_clfo_ams', s32.clamp(0, 63)),
            _ => null,
          };
        } else if (grpB == 0x08 || grpB == 0x09 || grpB == 0x18 || grpB == 0x19) {
          final f = (grpB == 0x18 || grpB == 0x19) ? 2 : 1;
          final ab = (grpB == 0x09 || grpB == 0x19) ? 'b' : 'a';
          return switch (paramB) {
            0x00 => Kross2HardwareEvent('filter${f}_${ab}_type', s32.clamp(0, 3)),
            0x01 => Kross2HardwareEvent('filter${f}_${ab}_bypass', s32 != 0 ? 1 : 0),
            0x02 => Kross2HardwareEvent('filter${f}_${ab}_trim', s32.clamp(0, 99)),
            0x03 => Kross2HardwareEvent('filter${f}_${ab}_out_level', s32.clamp(0, 99)),
            0x04 => Kross2HardwareEvent('filter${f}_${ab}_out_ams', s32.clamp(0, 63)),
            0x05 => Kross2HardwareEvent('filter${f}_${ab}_out_ams_int', s32.clamp(-99, 99)),
            0x06 => Kross2HardwareEvent('filter${f}_${ab}_cutoff', s32.clamp(0, 99)),
            0x07 => Kross2HardwareEvent('filter${f}_${ab}_resonance', s32.clamp(0, 99)),
            0x08 => Kross2HardwareEvent('filter${f}_${ab}_res_ams', s32.clamp(0, 63)),
            0x09 => Kross2HardwareEvent('filter${f}_${ab}_res_ams_int', s32.clamp(-99, 99)),
            0x0A => Kross2HardwareEvent('filter${f}_${ab}_kt_int', s32.clamp(-99, 99)),
            0x0B => Kross2HardwareEvent('filter${f}_${ab}_freq_ams1', s32.clamp(0, 63)),
            0x0C => Kross2HardwareEvent('filter${f}_${ab}_freq_ams1_int', s32.clamp(-99, 99)),
            0x0D => Kross2HardwareEvent('filter${f}_${ab}_freq_ams2', s32.clamp(0, 63)),
            0x0E => Kross2HardwareEvent('filter${f}_${ab}_freq_ams2_int', s32.clamp(-99, 99)),
            0x0F => Kross2HardwareEvent('filter${f}_${ab}_eg_int', s32.clamp(-99, 99)),
            0x10 => Kross2HardwareEvent('filter${f}_${ab}_vel_to_eg', s32.clamp(-99, 99)),
            0x11 => Kross2HardwareEvent('filter${f}_${ab}_lfo1_int', s32.clamp(-99, 99)),
            0x12 => Kross2HardwareEvent('filter${f}_${ab}_lfo2_int', s32.clamp(-99, 99)),
            0x13 => Kross2HardwareEvent('filter${f}_${ab}_clfo_int', s32.clamp(-99, 99)),
            0x14 => Kross2HardwareEvent('filter${f}_${ab}_lfo1_jsy', s32.clamp(-99, 99)),
            0x15 => Kross2HardwareEvent('filter${f}_${ab}_lfo2_jsy', s32.clamp(-99, 99)),
            0x16 => Kross2HardwareEvent('filter${f}_${ab}_clfo_jsy', s32.clamp(-99, 99)),
            0x17 => Kross2HardwareEvent('filter${f}_${ab}_eg_ams_int', s32.clamp(-99, 99)),
            0x18 => Kross2HardwareEvent('filter${f}_${ab}_lfo1_ams_int', s32.clamp(-99, 99)),
            0x19 => Kross2HardwareEvent('filter${f}_${ab}_lfo2_ams_int', s32.clamp(-99, 99)),
            0x1A => Kross2HardwareEvent('filter${f}_${ab}_clfo_ams_int', s32.clamp(-99, 99)),
            _ => null,
          };
        } else if (grpB == 0x0A || grpB == 0x1A) {
          final f = grpB == 0x1A ? 2 : 1;
          return switch (paramB) {
            0x00 => Kross2HardwareEvent('filter${f}_eg_start', s32.clamp(-99, 99)),
            0x01 => Kross2HardwareEvent('filter${f}_eg_atk_time', s32.clamp(0, 99)),
            0x02 => Kross2HardwareEvent('filter${f}_eg_atk_level', s32.clamp(-99, 99)),
            0x03 => Kross2HardwareEvent('filter${f}_eg_dcy_time', s32.clamp(0, 99)),
            0x04 => Kross2HardwareEvent('filter${f}_eg_brk_level', s32.clamp(-99, 99)),
            0x05 => Kross2HardwareEvent('filter${f}_eg_slp_time', s32.clamp(0, 99)),
            0x06 => Kross2HardwareEvent('filter${f}_eg_sustain', s32.clamp(-99, 99)),
            0x07 => Kross2HardwareEvent('filter${f}_eg_rel_time', s32.clamp(0, 99)),
            0x08 => Kross2HardwareEvent('filter${f}_eg_rel_level', s32.clamp(-99, 99)),
            0x09 => Kross2HardwareEvent('filter${f}_eg_lmod_ams', s32.clamp(0, 63)),
            0x0A => Kross2HardwareEvent('filter${f}_eg_lmod_start', s32.clamp(-99, 99)),
            0x0B => Kross2HardwareEvent('filter${f}_eg_lmod_atk', s32.clamp(-99, 99)),
            0x0C => Kross2HardwareEvent('filter${f}_eg_lmod_brk', s32.clamp(-99, 99)),
            0x0D => Kross2HardwareEvent('filter${f}_eg_tmod1_ams', s32.clamp(0, 63)),
            0x0E => Kross2HardwareEvent('filter${f}_eg_tmod1_atk', s32.clamp(-99, 99)),
            0x0F => Kross2HardwareEvent('filter${f}_eg_tmod1_dcy', s32.clamp(-99, 99)),
            0x10 => Kross2HardwareEvent('filter${f}_eg_tmod1_slp', s32.clamp(-99, 99)),
            0x11 => Kross2HardwareEvent('filter${f}_eg_tmod1_rel', s32.clamp(-99, 99)),
            0x12 => Kross2HardwareEvent('filter${f}_eg_tmod2_ams', s32.clamp(0, 63)),
            0x13 => Kross2HardwareEvent('filter${f}_eg_tmod2_atk', s32.clamp(-99, 99)),
            0x14 => Kross2HardwareEvent('filter${f}_eg_tmod2_dcy', s32.clamp(-99, 99)),
            0x15 => Kross2HardwareEvent('filter${f}_eg_tmod2_slp', s32.clamp(-99, 99)),
            0x16 => Kross2HardwareEvent('filter${f}_eg_tmod2_rel', s32.clamp(-99, 99)),
            0x17 => Kross2HardwareEvent('filter${f}_eg_tmod3_ams', s32.clamp(0, 63)),
            0x18 => Kross2HardwareEvent('filter${f}_eg_tmod3_atk', s32.clamp(-99, 99)),
            0x19 => Kross2HardwareEvent('filter${f}_eg_tmod3_dcy', s32.clamp(-99, 99)),
            0x1A => Kross2HardwareEvent('filter${f}_eg_tmod3_slp', s32.clamp(-99, 99)),
            0x1B => Kross2HardwareEvent('filter${f}_eg_tmod3_rel', s32.clamp(-99, 99)),
            0x1C => Kross2HardwareEvent('filter${f}_eg_reset_ams', s32.clamp(0, 63)),
            0x1D => Kross2HardwareEvent('filter${f}_eg_reset_threshold', s32.clamp(-99, 99)),
            0x1E => Kross2HardwareEvent('filter${f}_eg_atk_curve', s32.clamp(0, 10)),
            0x1F => Kross2HardwareEvent('filter${f}_eg_dcy_curve', s32.clamp(0, 10)),
            0x20 => Kross2HardwareEvent('filter${f}_eg_slp_curve', s32.clamp(0, 10)),
            0x21 => Kross2HardwareEvent('filter${f}_eg_rel_curve', s32.clamp(0, 10)),
            _ => null,
          };
        } else if (grpB == 0x0B || grpB == 0x1B) {
          final f = grpB == 0x1B ? 2 : 1;
          return switch (paramB) {
            0x00 => Kross2HardwareEvent('filter${f}_kt_low', s32.clamp(0, 127)),
            0x01 => Kross2HardwareEvent('filter${f}_kt_center', s32.clamp(0, 127)),
            0x02 => Kross2HardwareEvent('filter${f}_kt_high', s32.clamp(0, 127)),
            0x03 => Kross2HardwareEvent('filter${f}_kt_ramp_low', s32.clamp(-100, 100)),
            0x04 => Kross2HardwareEvent('filter${f}_kt_ramp_low_ctr', s32.clamp(-100, 100)),
            0x05 => Kross2HardwareEvent('filter${f}_kt_ramp_ctr_high', s32.clamp(-100, 100)),
            0x06 => Kross2HardwareEvent('filter${f}_kt_ramp_high', s32.clamp(-100, 100)),
            _ => null,
          };
        } else if (grpB == 0x0C || grpB == 0x1C) {
          final a = grpB == 0x1C ? 2 : 1;
          return switch (paramB) {
            0x00 => Kross2HardwareEvent('amp${a}_level', s32.clamp(0, 127)),
            0x01 => Kross2HardwareEvent('amp${a}_vel_int', s32.clamp(-99, 99)),
            0x02 => Kross2HardwareEvent('amp${a}_mod_ams', s32.clamp(0, 63)),
            0x03 => Kross2HardwareEvent('amp${a}_mod_ams_int', s32.clamp(-99, 99)),
            0x04 => Kross2HardwareEvent('amp${a}_lfo1_int', s32.clamp(-99, 99)),
            0x05 => Kross2HardwareEvent('amp${a}_lfo2_int', s32.clamp(-99, 99)),
            0x06 => Kross2HardwareEvent('amp${a}_lfo1_ams', s32.clamp(0, 63)),
            0x07 => Kross2HardwareEvent('amp${a}_lfo1_ams_int', s32.clamp(-99, 99)),
            0x08 => Kross2HardwareEvent('amp${a}_lfo2_ams', s32.clamp(0, 63)),
            0x09 => Kross2HardwareEvent('amp${a}_lfo2_ams_int', s32.clamp(-99, 99)),
            _ => null,
          };
        } else if (grpB == 0x0D || grpB == 0x1D) {
          final a = grpB == 0x1D ? 2 : 1;
          return switch (paramB) {
            0x00 => Kross2HardwareEvent('amp${a}_eg_start', s32.clamp(0, 99)),
            0x01 => Kross2HardwareEvent('amp${a}_eg_atk_time', s32.clamp(0, 99)),
            0x02 => Kross2HardwareEvent('amp${a}_eg_atk_level', s32.clamp(0, 99)),
            0x03 => Kross2HardwareEvent('amp${a}_eg_dcy_time', s32.clamp(0, 99)),
            0x04 => Kross2HardwareEvent('amp${a}_eg_brk_level', s32.clamp(0, 99)),
            0x05 => Kross2HardwareEvent('amp${a}_eg_slp_time', s32.clamp(0, 99)),
            0x06 => Kross2HardwareEvent('amp${a}_eg_sustain', s32.clamp(0, 99)),
            0x07 => Kross2HardwareEvent('amp${a}_eg_rel_time', s32.clamp(0, 99)),
            0x08 => Kross2HardwareEvent('amp${a}_eg_lmod_ams', s32.clamp(0, 63)),
            0x09 => Kross2HardwareEvent('amp${a}_eg_lmod_start', s32.clamp(-99, 99)),
            0x0A => Kross2HardwareEvent('amp${a}_eg_lmod_atk', s32.clamp(-99, 99)),
            0x0B => Kross2HardwareEvent('amp${a}_eg_lmod_brk', s32.clamp(-99, 99)),
            0x0C => Kross2HardwareEvent('amp${a}_eg_tmod1_ams', s32.clamp(0, 63)),
            0x0D => Kross2HardwareEvent('amp${a}_eg_tmod1_atk', s32.clamp(-99, 99)),
            0x0E => Kross2HardwareEvent('amp${a}_eg_tmod1_dcy', s32.clamp(-99, 99)),
            0x0F => Kross2HardwareEvent('amp${a}_eg_tmod1_slp', s32.clamp(-99, 99)),
            0x10 => Kross2HardwareEvent('amp${a}_eg_tmod1_rel', s32.clamp(-99, 99)),
            0x11 => Kross2HardwareEvent('amp${a}_eg_tmod2_ams', s32.clamp(0, 63)),
            0x12 => Kross2HardwareEvent('amp${a}_eg_tmod2_atk', s32.clamp(-99, 99)),
            0x13 => Kross2HardwareEvent('amp${a}_eg_tmod2_dcy', s32.clamp(-99, 99)),
            0x14 => Kross2HardwareEvent('amp${a}_eg_tmod2_slp', s32.clamp(-99, 99)),
            0x15 => Kross2HardwareEvent('amp${a}_eg_tmod2_rel', s32.clamp(-99, 99)),
            0x16 => Kross2HardwareEvent('amp${a}_eg_tmod3_ams', s32.clamp(0, 63)),
            0x17 => Kross2HardwareEvent('amp${a}_eg_tmod3_atk', s32.clamp(-99, 99)),
            0x18 => Kross2HardwareEvent('amp${a}_eg_tmod3_dcy', s32.clamp(-99, 99)),
            0x19 => Kross2HardwareEvent('amp${a}_eg_tmod3_slp', s32.clamp(-99, 99)),
            0x1A => Kross2HardwareEvent('amp${a}_eg_tmod3_rel', s32.clamp(-99, 99)),
            0x1B => Kross2HardwareEvent('amp${a}_eg_reset_ams', s32.clamp(0, 63)),
            0x1C => Kross2HardwareEvent('amp${a}_eg_reset_threshold', s32.clamp(-99, 99)),
            0x1D => Kross2HardwareEvent('amp${a}_eg_atk_curve', s32.clamp(0, 10)),
            0x1E => Kross2HardwareEvent('amp${a}_eg_dcy_curve', s32.clamp(0, 10)),
            0x1F => Kross2HardwareEvent('amp${a}_eg_slp_curve', s32.clamp(0, 10)),
            0x20 => Kross2HardwareEvent('amp${a}_eg_rel_curve', s32.clamp(0, 10)),
            _ => null,
          };
        } else if (grpB == 0x0E || grpB == 0x1E) {
          final a = grpB == 0x1E ? 2 : 1;
          return switch (paramB) {
            0x00 => Kross2HardwareEvent('amp${a}_kt_low', s32.clamp(0, 127)),
            0x01 => Kross2HardwareEvent('amp${a}_kt_center', s32.clamp(0, 127)),
            0x02 => Kross2HardwareEvent('amp${a}_kt_high', s32.clamp(0, 127)),
            0x03 => Kross2HardwareEvent('amp${a}_kt_ramp_low', s32.clamp(-100, 100)),
            0x04 => Kross2HardwareEvent('amp${a}_kt_ramp_low_ctr', s32.clamp(-100, 100)),
            0x05 => Kross2HardwareEvent('amp${a}_kt_ramp_ctr_high', s32.clamp(-100, 100)),
            0x06 => Kross2HardwareEvent('amp${a}_kt_ramp_high', s32.clamp(-100, 100)),
            _ => null,
          };
        } else if (grpB == 0x0F || grpB == 0x1F) {
          final a = grpB == 0x1F ? 2 : 1;
          return switch (paramB) {
            0x00 => Kross2HardwareEvent('amp${a}_pan', s32.clamp(0, 127)),
            0x01 => Kross2HardwareEvent('amp${a}_pan_ams', s32.clamp(0, 63)),
            0x02 => Kross2HardwareEvent('amp${a}_pan_ams_int', s32.clamp(-99, 99)),
            0x03 => Kross2HardwareEvent('fx_osc${a}_send1', s32.clamp(0, 127)),
            0x04 => Kross2HardwareEvent('fx_osc${a}_send2', s32.clamp(0, 127)),
            0x05 => Kross2HardwareEvent('amp${a}_use_drumkit', s32 != 0 ? 1 : 0),
            _ => null,
          };
        } else if (grpB == 0x04 || grpB == 0x05 || grpB == 0x14 || grpB == 0x15) {
          final prefix = switch (grpB) {
            0x04 => 'osc1_lfo1',
            0x05 => 'osc1_lfo2',
            0x14 => 'osc2_lfo1',
            _ => 'osc2_lfo2',
          };
          return switch (paramB) {
            0x00 => Kross2HardwareEvent('${prefix}_waveform', s32.clamp(0, 17)),
            0x01 => Kross2HardwareEvent('${prefix}_stop', s32 != 0 ? 1 : 0),
            0x02 => Kross2HardwareEvent('${prefix}_key_sync', s32 != 0 ? 1 : 0),
            0x03 => Kross2HardwareEvent('${prefix}_frequency', s32.clamp(0, 99)),
            0x04 => Kross2HardwareEvent('${prefix}_phase', s32.clamp(-180, 180)),
            0x05 => Kross2HardwareEvent('${prefix}_shape', s32.clamp(-99, 99)),
            0x06 => Kross2HardwareEvent('${prefix}_shape_ams', s32.clamp(0, 63)),
            0x07 => Kross2HardwareEvent('${prefix}_shape_ams_int', s32.clamp(-99, 99)),
            0x08 => Kross2HardwareEvent('${prefix}_offset', s32.clamp(-99, 99)),
            0x09 => Kross2HardwareEvent('${prefix}_delay', s32.clamp(0, 99)),
            0x0A => Kross2HardwareEvent('${prefix}_fade', s32.clamp(0, 99)),
            0x0B => Kross2HardwareEvent('${prefix}_fmod_ams1', s32.clamp(0, 63)),
            0x0C => Kross2HardwareEvent('${prefix}_fmod_ams1_int', s32.clamp(-99, 99)),
            0x0D => Kross2HardwareEvent('${prefix}_fmod_ams1_intmod', s32.clamp(0, 63)),
            0x0E => Kross2HardwareEvent('${prefix}_fmod_ams1_intmod_int', s32.clamp(-99, 99)),
            0x0F => Kross2HardwareEvent('${prefix}_fmod_ams2', s32.clamp(0, 63)),
            0x10 => Kross2HardwareEvent('${prefix}_fmod_ams2_int', s32.clamp(-99, 99)),
            0x11 => Kross2HardwareEvent('${prefix}_midi_sync', s32 != 0 ? 1 : 0),
            0x12 => Kross2HardwareEvent('${prefix}_base_note', s32.clamp(0, 9)),
            0x13 => Kross2HardwareEvent('${prefix}_times', s32.clamp(1, 32)),
            _ => null,
          };
        } else if (grpB == 0x02) {
          return switch (paramB) {
            0x00 => Kross2HardwareEvent('common_lfo_waveform', s32.clamp(0, 17)),
            0x01 => Kross2HardwareEvent('common_lfo_stop', s32 != 0 ? 1 : 0),
            0x02 => Kross2HardwareEvent('common_lfo_frequency', s32.clamp(0, 99)),
            0x03 => Kross2HardwareEvent('common_lfo_phase', s32.clamp(-180, 180)),
            0x04 => Kross2HardwareEvent('common_lfo_shape', s32.clamp(-99, 99)),
            0x05 => Kross2HardwareEvent('common_lfo_shape_ams', s32.clamp(0, 63)),
            0x06 => Kross2HardwareEvent('common_lfo_shape_ams_int', s32.clamp(-99, 99)),
            0x07 => Kross2HardwareEvent('common_lfo_offset', s32.clamp(-99, 99)),
            0x08 => Kross2HardwareEvent('common_lfo_reset_ams', s32.clamp(0, 63)),
            0x09 => Kross2HardwareEvent('common_lfo_fmod_ams1', s32.clamp(0, 63)),
            0x0A => Kross2HardwareEvent('common_lfo_fmod_ams1_int', s32.clamp(-99, 99)),
            0x0B => Kross2HardwareEvent('common_lfo_fmod_ams1_intmod', s32.clamp(0, 63)),
            0x0C => Kross2HardwareEvent('common_lfo_fmod_ams1_intmod_int', s32.clamp(-99, 99)),
            0x0D => Kross2HardwareEvent('common_lfo_midi_sync', s32 != 0 ? 1 : 0),
            0x0E => Kross2HardwareEvent('common_lfo_base_note', s32.clamp(0, 9)),
            0x0F => Kross2HardwareEvent('common_lfo_times', s32.clamp(1, 32)),
            _ => null,
          };
        } else if (grpB == 0x10 || grpB == 0x11 || grpB == 0x20 || grpB == 0x21) {
          final prefix = switch (grpB) {
            0x11 => 'osc1_ams_mix2_',
            0x20 => 'osc2_ams_mix1_',
            0x21 => 'osc2_ams_mix2_',
            _ => 'osc1_ams_mix1_',
          };
          return switch (paramB) {
            0x00 => Kross2HardwareEvent('${prefix}type', s32.clamp(0, 6)),
            0x01 => Kross2HardwareEvent('${prefix}a_src', s32.clamp(0, 63)),
            0x02 => Kross2HardwareEvent('${prefix}a_amt', s32.clamp(-99, 99)),
            0x03 => Kross2HardwareEvent('${prefix}b_src', s32.clamp(0, 63)),
            0x04 => Kross2HardwareEvent('${prefix}b_amt', s32.clamp(-99, 99)),
            0x05 => Kross2HardwareEvent('${prefix}offset', s32.clamp(-199, 199)),
            0x06 => Kross2HardwareEvent('${prefix}offset_amt', s32.clamp(-199, 199)),
            0x07 => Kross2HardwareEvent('${prefix}smooth_atk', s32.clamp(0, 99)),
            0x08 => Kross2HardwareEvent('${prefix}smooth_dcy', s32.clamp(0, 99)),
            0x09 => Kross2HardwareEvent('${prefix}shape', s32.clamp(-99, 99)),
            0x0A => Kross2HardwareEvent('${prefix}shape_mode', s32 != 0 ? 1 : 0),
            0x0B => Kross2HardwareEvent('${prefix}quant_steps', s32.clamp(2, 32)),
            0x0C => Kross2HardwareEvent('${prefix}gate_src', s32.clamp(0, 63)),
            0x0D => Kross2HardwareEvent('${prefix}gate_note_on', s32 != 0 ? 1 : 0),
            0x0E => Kross2HardwareEvent('${prefix}gate_thresh', s32.clamp(-99, 99)),
            0x0F => Kross2HardwareEvent('${prefix}gate_below_mode', s32 != 0 ? 1 : 0),
            0x10 => Kross2HardwareEvent('${prefix}gate_below_fixed', s32.clamp(-99, 99)),
            0x11 => Kross2HardwareEvent('${prefix}gate_atabv_mode', s32 != 0 ? 1 : 0),
            0x12 => Kross2HardwareEvent('${prefix}gate_atabv_fixed', s32.clamp(-99, 99)),
            0x13 => Kross2HardwareEvent('${prefix}gate_below_ams', s32.clamp(0, 63)),
            0x14 => Kross2HardwareEvent('${prefix}gate_atabv_ams', s32.clamp(0, 63)),
            _ => null,
          };
        } else if (grpB == 0x12 || grpB == 0x22) {
          final kt = grpB == 0x22 ? 2 : 1;
          return switch (paramB) {
            0x00 => Kross2HardwareEvent('ckeytrk${kt}_low', s32.clamp(0, 127)),
            0x01 => Kross2HardwareEvent('ckeytrk${kt}_center', s32.clamp(0, 127)),
            0x02 => Kross2HardwareEvent('ckeytrk${kt}_high', s32.clamp(0, 127)),
            0x03 => Kross2HardwareEvent('ckeytrk${kt}_ramp_low', s32.clamp(-100, 100)),
            0x04 => Kross2HardwareEvent('ckeytrk${kt}_ramp_low_ctr', s32.clamp(-100, 100)),
            0x05 => Kross2HardwareEvent('ckeytrk${kt}_ramp_ctr_high', s32.clamp(-100, 100)),
            0x06 => Kross2HardwareEvent('ckeytrk${kt}_ramp_high', s32.clamp(-100, 100)),
            _ => null,
          };
        }
      return null;
    }

    // Parameter Change (0x41) 17-byte (4B val) & 18-byte (5B val) format hasil sniff (non-0x03)
    if (func == funcParameterChange && raw.length >= 17) {
      final s32 = raw.length >= 18
          ? decodeSigned32Bit5Byte(raw[12], raw[13], raw[14], raw[15], raw[16])
          : decodeSigned32Bit5Byte(0, raw[12], raw[13], raw[14], raw[15]);
      final val = raw.length >= 18 ? raw[16] : raw[15];
      // Favorites Bank A–H hardware selection & ARP/Drum: 41 08 00 00 00 [00/0C/0D] 00 00 00 00 [val]
      if (raw[7] == 0x08 && raw[9] == 0x00) {
        if (raw[11] == 0x00) return Kross2HardwareEvent('favorite_select', val & 0x7F);
        if (raw[11] == 0x0C) return Kross2HardwareEvent('arp', val & 0x01);
        if (raw[11] == 0x0D) return Kross2HardwareEvent('drum_track', val & 0x01);
      }
      final grp = raw[9];
      final param = raw[11];
      if (raw[7] == 0x02 && grp == 0x01) {
        if (param == 0x03) return Kross2HardwareEvent('fx_bus_select', s32.clamp(0, 6));
        if (param == 0x04) return Kross2HardwareEvent('fx_ctrl_bus', s32.clamp(0, 2));
        if (param == 0x05) return Kross2HardwareEvent('fx_use_drumkit', s32 != 0 ? 1 : 0);
      }
      if ((raw[7] == 0x02 || raw[7] == 0x00) && grp == 0x01) {
        if (param == 0x06) return Kross2HardwareEvent('sw1_assign', val & 0x07);
        if (param == 0x07) return Kross2HardwareEvent('sw2_assign', val & 0x07);
        if (param == 0x08) return Kross2HardwareEvent('sw1', val);
        if (param == 0x09) return Kross2HardwareEvent('sw2', val);
        if (param == 0x0A) return Kross2HardwareEvent('sw1_mode', val);
        if (param == 0x0B) return Kross2HardwareEvent('sw2_mode', val);
      }
      if (raw[7] == 0x00) {
        if (grp == 0x01) {
          if (param == 0x03) return Kross2HardwareEvent('combi_scale_type', s32.clamp(0, 41));
          if (param == 0x04) return Kross2HardwareEvent('combi_scale_key', val.clamp(0, 11));
          if (param == 0x05) return Kross2HardwareEvent('combi_scale_random', val.clamp(0, 7));
          if (param == 0x0C) return Kross2HardwareEvent('audio_in_use_global', val & 0x01);
          if (param == 0x0D) return Kross2HardwareEvent('audio_in_select', val & 0x01);
          if (param == 0x0E) return Kross2HardwareEvent('combi_step_seq', val & 0x01);
          if (param == 0x0F) return Kross2HardwareEvent('combi_pad_sampler', val & 0x01);
          if (param == 0x10) return Kross2HardwareEvent('rt_select', val);
        }
        // Combi Tempo & Arp Master (00 00 02 00 [00 Tempo, 02/03/04 Gate/Velocity/Swing])
        if (grp == 0x02 && raw.length >= 18) {
          if (param == 0x00) {
            final centBpm = (decodeTempoCentBpm(raw[14], raw[15], raw[16]) * 100).round();
            return Kross2HardwareEvent('tempo_cent_bpm', centBpm);
          }
          final signedVal = raw[12] == 0x0F ? s32 : decodeSigned14Bit(raw[15], raw[16]);
          if (param == 0x02) return Kross2HardwareEvent('combi_arp_gate', signedVal.clamp(-64, 63));
          if (param == 0x03) return Kross2HardwareEvent('combi_arp_velocity', signedVal.clamp(-64, 63));
          if (param == 0x04) return Kross2HardwareEvent('combi_arp_swing', signedVal.clamp(-64, 63));
        }
        // Combi Realtime Controls FX (00 00 1A 00 11 Insert FX / 00 00 21 00 07 MFX2 Reverb)
        if (grp == 0x1A && param == 0x11) {
          return Kross2HardwareEvent('rt_insert_fx', val & 0x7F);
        }
        if (grp == 0x21 && param == 0x07) {
          return Kross2HardwareEvent('rt_mfx2_reverb', val & 0x7F);
        }
        // Combi Audio In - LINE (00 00 22 00 [00..06])
        if (grp == 0x22) {
          return switch (param) {
            0x00 => Kross2HardwareEvent('audio_line_level', val & 0x7F),
            0x01 => Kross2HardwareEvent('audio_line_send1', val & 0x7F),
            0x02 => Kross2HardwareEvent('audio_line_send2', val & 0x7F),
            0x03 => Kross2HardwareEvent('audio_line_bus', val.clamp(0, 6)),
            0x04 => Kross2HardwareEvent('audio_line_fx_ctrl', val.clamp(0, 2)),
            0x05 => Kross2HardwareEvent('audio_line_mute', val & 0x01),
            0x06 => Kross2HardwareEvent('audio_line_pan', val & 0x7F),
            _ => null,
          };
        }
        // Combi Audio In - MIC / Global Pan (00 00 23 00 [00..06])
        if (grp == 0x23) {
          return switch (param) {
            0x00 => Kross2HardwareEvent('audio_mic_level', val & 0x7F),
            0x01 => Kross2HardwareEvent('audio_mic_send1', val & 0x7F),
            0x02 => Kross2HardwareEvent('audio_mic_send2', val & 0x7F),
            0x03 => Kross2HardwareEvent('audio_mic_bus', val.clamp(0, 6)),
            0x04 => Kross2HardwareEvent('audio_mic_fx_ctrl', val.clamp(0, 2)),
            0x05 => Kross2HardwareEvent('audio_mic_mute', val & 0x01),
            0x06 => Kross2HardwareEvent('audio_mic_pan', val & 0x7F),
            _ => null,
          };
        }
        // Combi Arp A (00 00 03 00) & Arp B (00 00 04 00)
        if (grp == 0x03 || grp == 0x04) {
          final prefix = grp == 0x04 ? 'combi_arp_b' : 'combi_arp_a';
          final val14 = raw.length >= 18 ? (((raw[15] & 0x7F) << 7) | (raw[16] & 0x7F)) : (val & 0x7F);
          return switch (param) {
            0x00 => Kross2HardwareEvent('${prefix}_pattern', val14.clamp(0, 1284)),
            0x01 => Kross2HardwareEvent('${prefix}_resolution', val.clamp(0, 7)),
            0x02 => Kross2HardwareEvent('${prefix}_octave', (val & 0x03) + 1),
            0x06 => Kross2HardwareEvent('${prefix}_sort', val & 0x01),
            0x07 => Kross2HardwareEvent('${prefix}_latch', val & 0x01),
            0x08 => Kross2HardwareEvent('${prefix}_key_sync', val & 0x01),
            0x09 => Kross2HardwareEvent('${prefix}_keyboard', val & 0x01),
            0x0A => Kross2HardwareEvent('${prefix}_run', val & 0x01),
            0x0B => Kross2HardwareEvent('${prefix}_scan_top_key', val & 0x7F),
            0x0C => Kross2HardwareEvent('${prefix}_scan_bottom_key', val & 0x7F),
            0x0D => Kross2HardwareEvent('${prefix}_scan_top_vel', val.clamp(1, 127)),
            0x0E => Kross2HardwareEvent('${prefix}_scan_bottom_vel', val.clamp(1, 127)),
            _ => null,
          };
        }
        // Combi D. Drum Track (Grup 00 00 05 00, 18-byte 0x41) — Verified Hardware Sniffing
        if (grp == 0x05) {
          final val14 = raw.length >= 18 ? (((raw[15] & 0x7F) << 7) | (raw[16] & 0x7F)) : (val & 0x7F);
          return switch (param) {
            0x01 => Kross2HardwareEvent('combi_drum_pattern_no', val14.clamp(0, 1023)),
            0x02 => Kross2HardwareEvent('combi_drum_trigger_mode', val & 0x01),
            0x03 => Kross2HardwareEvent('combi_drum_latch', val & 0x01),
            0x04 => Kross2HardwareEvent('combi_drum_sync', val & 0x01),
            0x05 => Kross2HardwareEvent('combi_drum_key_bottom', val & 0x7F),
            0x06 => Kross2HardwareEvent('combi_drum_key_top', val & 0x7F),
            0x07 => Kross2HardwareEvent('combi_drum_vel_bottom', val.clamp(1, 127)),
            0x08 => Kross2HardwareEvent('combi_drum_vel_top', val.clamp(1, 127)),
            0x09 => Kross2HardwareEvent('combi_drum_shift', s32.clamp(-24, 24)),
            0x0A => Kross2HardwareEvent('drum_track', val & 0x01),
            0x0B => Kross2HardwareEvent('combi_drum_midi_out_ch', val.clamp(0, 16)),
            _ => null,
          };
        }
        // Combi E. Step MOD (Grup 00 00 06 00, 18-byte 0x41)
        if (grp == 0x06) {
          return switch (param) {
            0x01 => Kross2HardwareEvent('combi_step_mod_velocity', s32.clamp(-100, 127)),
            0x02 => Kross2HardwareEvent('combi_step_mod_swing', s32.clamp(-100, 100)),
            0x03 => Kross2HardwareEvent('combi_step_mod_accent', val & 0x7F),
            _ => null,
          };
        }
        // Combi E. Step Resolution (Grup 00 00 07 00, 18-byte 0x41)
        if (grp == 0x07 && param == 0x00) {
          return Kross2HardwareEvent('combi_step_resolution', val.clamp(0, 7));
        }
        // Combi E. Step Pattern, Tone 01..12 & Step 1..64 12-bit Bitmask (Grup 00 00 08 [00/01], stride +3)
        if (grp == 0x08) {
          final paramHi = raw[10] & 0x7F;
          final linearIdx = (paramHi << 7) | (param & 0x7F);
          if (paramHi == 0x00) {
            if (param == 0x00) return Kross2HardwareEvent('combi_step_steps_per_beat', val.clamp(0, 2));
            if (param == 0x01) return Kross2HardwareEvent('combi_step_length', val.clamp(1, 64));
            if (param >= 0x02 && param <= 0x19) {
              final offset = param - 0x02;
              final tNum = (offset ~/ 2) + 1; // 1..12
              if (offset.isEven) {
                return Kross2HardwareEvent('combi_step_t${tNum}_instrument', val & 0x7F);
              } else {
                return Kross2HardwareEvent('combi_step_t${tNum}_group', val.clamp(0, 7));
              }
            }
          }
          const maxBitmaskLinear = combiStepSeqBitmaskBaseIndex + (63 * combiStepSeqBitmaskStride);
          if (linearIdx >= combiStepSeqBitmaskBaseIndex &&
              linearIdx <= maxBitmaskLinear &&
              (linearIdx - combiStepSeqBitmaskBaseIndex) % combiStepSeqBitmaskStride == 0) {
            final stepNum = ((linearIdx - combiStepSeqBitmaskBaseIndex) ~/ combiStepSeqBitmaskStride) + 1; // 1..64
            final mask12 = (raw.length >= 18
                    ? (((raw[15] & 0x7F) << 7) | (raw[16] & 0x7F))
                    : (val & 0x7F)) &
                0x0FFF;
            return Kross2HardwareEvent('combi_step_bitmask_$stepNum', mask12);
          }
          return null;
        }
        // Combi F. IFX1..IFX5 Setup, Post-IFX Mixer & Control Ch (Grup 00 00 19 00, 18-byte 0x41)
        if (grp == 0x19) {
          if (param <= 0x04) return Kross2HardwareEvent('fx_ifx${param + 1}_effect', s32.clamp(0, 134));
          if (param >= 0x05 && param <= 0x09) return Kross2HardwareEvent('fx_ifx${param - 0x04}_on', s32 != 0 ? 1 : 0);
          if (param >= 0x0A && param <= 0x0E) return Kross2HardwareEvent('fx_ifx${param - 0x09}_pan', s32.clamp(0, 127));
          if (param >= 0x0F && param <= 0x13) return Kross2HardwareEvent('fx_ifx${param - 0x0E}_bus', s32.clamp(0, 1));
          if (param >= 0x14 && param <= 0x18) return Kross2HardwareEvent('fx_ifx${param - 0x13}_send1', s32.clamp(0, 127));
          if (param >= 0x19 && param <= 0x1D) return Kross2HardwareEvent('fx_ifx${param - 0x18}_send2', s32.clamp(0, 127));
          if (param >= 0x1E && param <= 0x22) return Kross2HardwareEvent('fx_ifx${param - 0x1D}_fxctrl', s32.clamp(0, 2));
          if (param >= 0x28 && param <= 0x2B) return Kross2HardwareEvent('fx_ifx${param - 0x27}_chain', s32 != 0 ? 1 : 0);
          if (param >= 0x2C && param <= 0x2E) return Kross2HardwareEvent('fx_ifx${param - 0x2B}_chain_to', s32.clamp(0, 3));
          if (param >= 0x2F && param <= 0x33) return Kross2HardwareEvent('fx_ifx${param - 0x2E}_control_ch', s32.clamp(0, 17));
          return null;
        }
        // Combi Timbre 1..16 (Grup 00 00 [09..18] 00)
        if (grp >= 0x09 && grp <= 0x18) {
          final tNum = grp - 0x08; // 1..16
          final val14 = raw.length >= 18 ? (((raw[15] & 0x7F) << 7) | (raw[16] & 0x7F)) : (val & 0x7F);
          return switch (param) {
            0x00 => Kross2HardwareEvent('combi_t${tNum}_program', val14),
            0x01 => Kross2HardwareEvent('combi_t${tNum}_pan', val & 0x7F),
            0x02 => Kross2HardwareEvent('combi_t${tNum}_volume', val & 0x7F),
            0x03 => Kross2HardwareEvent('combi_t${tNum}_status', val.clamp(0, 2)),
            0x04 => Kross2HardwareEvent('combi_t${tNum}_midi_ch', (val & 0x0F) + 1),
            0x05 => Kross2HardwareEvent('combi_t${tNum}_bank_msb', val & 0x7F),
            0x06 => Kross2HardwareEvent('combi_t${tNum}_bank_lsb', val & 0x7F),
            0x07 => Kross2HardwareEvent('combi_t${tNum}_force_osc_mode', val.clamp(0, 3)),
            0x08 => Kross2HardwareEvent('combi_t${tNum}_osc_select', val.clamp(0, 2)),
            0x09 => Kross2HardwareEvent('combi_t${tNum}_arp_assign', val & 0x03),
            0x0A => Kross2HardwareEvent('combi_t${tNum}_portamento', s32.clamp(-1, 127)),
            0x0B => Kross2HardwareEvent('combi_t${tNum}_transpose', s32.clamp(-60, 60)),
            0x0C => Kross2HardwareEvent('combi_t${tNum}_detune', s32.clamp(-1200, 1200)),
            0x0E => Kross2HardwareEvent('combi_t${tNum}_bend_range', s32.clamp(-25, 24)),
            0x0F => Kross2HardwareEvent('combi_t${tNum}_delay_time', s32.clamp(0, 97)),
            0x10 => Kross2HardwareEvent('combi_t${tNum}_delay_base_note', val.clamp(0, 9)),
            0x11 => Kross2HardwareEvent('combi_t${tNum}_delay_tempo_sync', val & 0x01),
            0x12 => Kross2HardwareEvent('combi_t${tNum}_delay_note_times', val.clamp(1, 32)),
            0x14 => Kross2HardwareEvent('combi_t${tNum}_filter_pc', val & 0x01),
            0x15 => Kross2HardwareEvent('combi_t${tNum}_filter_at', val & 0x01),
            0x16 => Kross2HardwareEvent('combi_t${tNum}_filter_damper', val & 0x01),
            0x17 => Kross2HardwareEvent('combi_t${tNum}_filter_porta_sw', val & 0x01),
            0x18 => Kross2HardwareEvent('combi_t${tNum}_filter_pitch_bend', val & 0x01),
            0x19 => Kross2HardwareEvent('combi_t${tNum}_filter_mod_wheel', val & 0x01),
            0x1A => Kross2HardwareEvent('combi_t${tNum}_filter_js_ams', val & 0x01),
            0x1B => Kross2HardwareEvent('combi_t${tNum}_filter_ribbon', val & 0x01),
            0x1C => Kross2HardwareEvent('combi_t${tNum}_filter_sw1', val & 0x01),
            0x1D => Kross2HardwareEvent('combi_t${tNum}_filter_sw2', val & 0x01),
            0x1E => Kross2HardwareEvent('combi_t${tNum}_filter_foot_sw', val & 0x01),
            0x1F => Kross2HardwareEvent('combi_t${tNum}_filter_foot_pedal', val & 0x01),
            0x20 => Kross2HardwareEvent('combi_t${tNum}_filter_other_cc', val & 0x01),
            0x21 => Kross2HardwareEvent('combi_t${tNum}_mute', val & 0x01),
            0x22 => Kross2HardwareEvent('combi_t${tNum}_solo', val & 0x01),
            0x23 => Kross2HardwareEvent('combi_t${tNum}_key_top', val & 0x7F),
            0x24 => Kross2HardwareEvent('combi_t${tNum}_key_top_slope', val & 0x7F),
            0x25 => Kross2HardwareEvent('combi_t${tNum}_key_bottom_slope', val & 0x7F),
            0x26 => Kross2HardwareEvent('combi_t${tNum}_key_bottom', val & 0x7F),
            0x27 => Kross2HardwareEvent('combi_t${tNum}_vel_top', val.clamp(1, 127)),
            0x28 => Kross2HardwareEvent('combi_t${tNum}_vel_top_slope', val & 0x7F),
            0x29 => Kross2HardwareEvent('combi_t${tNum}_vel_bottom_slope', val & 0x7F),
            0x2A => Kross2HardwareEvent('combi_t${tNum}_vel_bottom', val.clamp(1, 127)),
            0x2B => Kross2HardwareEvent('combi_t${tNum}_ifx_bus_select', val & 0x7F),
            0x2C => Kross2HardwareEvent('combi_t${tNum}_ifx_ctrl_bus', val.clamp(0, 2)),
            0x2D => Kross2HardwareEvent('combi_t${tNum}_ifx_send1', val & 0x7F),
            0x2E => Kross2HardwareEvent('combi_t${tNum}_ifx_send2', val & 0x7F),
            0x34 => Kross2HardwareEvent('combi_t${tNum}_tone_cutoff', s32.clamp(-64, 64)),
            0x35 => Kross2HardwareEvent('combi_t${tNum}_tone_resonance', s32.clamp(-64, 64)),
            0x36 => Kross2HardwareEvent('combi_t${tNum}_tone_eg_int', s32.clamp(-64, 64)),
            0x37 => Kross2HardwareEvent('combi_t${tNum}_tone_vel_int', s32.clamp(-64, 64)),
            0x38 => Kross2HardwareEvent('combi_t${tNum}_eg_attack', s32.clamp(-64, 64)),
            0x39 => Kross2HardwareEvent('combi_t${tNum}_eg_decay', s32.clamp(-64, 64)),
            0x3A => Kross2HardwareEvent('combi_t${tNum}_eg_sustain', s32.clamp(-64, 64)),
            0x3B => Kross2HardwareEvent('combi_t${tNum}_eg_release', s32.clamp(-64, 64)),
            _ => null,
          };
        }
      }
      // Mixer, Arp, FX Routing/IFX/MFX & Audio In (modeByte 0x02)
      if (raw[7] == 0x02) {
        // 16-3/4 IFX1..IFX5 Setup & Mixer (Grup 02 00 0A 00)
        if (grp == 0x0A) {
          if (param <= 0x04) return Kross2HardwareEvent('fx_ifx${param + 1}_effect', s32.clamp(0, 134));
          if (param >= 0x05 && param <= 0x09) return Kross2HardwareEvent('fx_ifx${param - 0x04}_on', s32 != 0 ? 1 : 0);
          if (param >= 0x0A && param <= 0x0E) return Kross2HardwareEvent('fx_ifx${param - 0x09}_pan', s32.clamp(0, 127));
          if (param >= 0x0F && param <= 0x13) return Kross2HardwareEvent('fx_ifx${param - 0x0E}_bus', s32.clamp(0, 1));
          if (param >= 0x14 && param <= 0x18) return Kross2HardwareEvent('fx_ifx${param - 0x13}_send1', s32.clamp(0, 127));
          if (param >= 0x19 && param <= 0x1D) return Kross2HardwareEvent('fx_ifx${param - 0x18}_send2', s32.clamp(0, 127));
          if (param >= 0x1E && param <= 0x22) return Kross2HardwareEvent('fx_ifx${param - 0x1D}_fxctrl', s32.clamp(0, 2));
          if (param >= 0x28 && param <= 0x2B) return Kross2HardwareEvent('fx_ifx${param - 0x27}_chain', s32 != 0 ? 1 : 0);
          if (param >= 0x2C && param <= 0x2E) return Kross2HardwareEvent('fx_ifx${param - 0x2B}_chain_to', s32.clamp(0, 3));
        }
        // 17-1..5 IFX1..5 Dynamic Parameters (Grup 02 00 0B..0F 00)
        if (grp >= 0x0B && grp <= 0x0F) {
          return Kross2HardwareEvent('fx_ifx${grp - 0x0A}_p_$param', s32);
        }
        // 18-1 MFX1-2 Setup (Grup 02 00 10 00)
        if (grp == 0x10) {
          return switch (param) {
            0x00 => Kross2HardwareEvent('fx_mfx1_effect', s32.clamp(0, 134)),
            0x01 => Kross2HardwareEvent('fx_mfx2_effect', s32.clamp(0, 120)),
            0x02 => Kross2HardwareEvent('fx_mfx1_on', s32 != 0 ? 1 : 0),
            0x03 => Kross2HardwareEvent('fx_mfx2_on', s32 != 0 ? 1 : 0),
            0x04 => Kross2HardwareEvent('fx_mfx1_return', s32.clamp(0, 127)),
            0x05 => Kross2HardwareEvent('fx_mfx2_return', s32.clamp(0, 127)),
            0x06 => Kross2HardwareEvent('fx_mfx_chain', s32 != 0 ? 1 : 0),
            0x08 => Kross2HardwareEvent('fx_mfx_chain_level', s32.clamp(0, 127)),
            _ => null,
          };
        }
        // 18-2..3 MFX1-2 Dynamic Parameters (Grup 02 00 11..12 00)
        if (grp == 0x11 || grp == 0x12) {
          return Kross2HardwareEvent('fx_mfx${grp - 0x10}_p_$param', s32);
        }
        if (grp == 0x01 && param == 0x0C) return Kross2HardwareEvent('mix_osc1_vol', val & 0x7F);
        if (grp == 0x01 && param == 0x0D) return Kross2HardwareEvent('mix_osc2_vol', val & 0x7F);
        if (grp == 0x01 && param == 0x0E) return Kross2HardwareEvent('mix_osc1_mute', val & 0x01);
        if (grp == 0x01 && param == 0x0F) return Kross2HardwareEvent('mix_osc2_mute', val & 0x01);
        // Audio In Global Setting (02 00 01 00 [10/11]), Step Seq Solo (02 00 01 00 12) & Tap Tempo (02 00 01 00 14)
        if (grp == 0x01 && param == 0x10) return Kross2HardwareEvent('audio_in_use_global', val & 0x01);
        if (grp == 0x01 && param == 0x11) return Kross2HardwareEvent('audio_in_select', val & 0x01);
        if (grp == 0x01 && param == 0x12) return Kross2HardwareEvent('prog_step_solo', val & 0x01);
        if (grp == 0x01 && param == 0x14) return Kross2HardwareEvent('tap_tempo', val & 0x7F);
        // Prog H. STEP SEQ MOD (02 00 03 00 [01 Velocity, 02 Swing, 03 Accent])
        if (grp == 0x03) {
          return switch (param) {
            0x01 => Kross2HardwareEvent('prog_step_mod_velocity', s32.clamp(-100, 127)),
            0x02 => Kross2HardwareEvent('prog_step_mod_swing', s32.clamp(-100, 100)),
            0x03 => Kross2HardwareEvent('prog_step_mod_accent', val & 0x7F),
            _ => null,
          };
        }
        // Prog H. STEP SEQ Resolution (02 00 04 00 00)
        if (grp == 0x04 && param == 0x00) {
          return Kross2HardwareEvent('prog_step_resolution', val.clamp(0, 7));
        }
        // Prog H. STEP SEQ Pattern, Tone 01..12 & Step 1..64 12-bit Bitmask (02 00 05 [00/01], stride +3)
        if (grp == 0x05) {
          final paramHi = raw[10] & 0x7F;
          final linearIdx = (paramHi << 7) | (param & 0x7F);
          if (paramHi == 0x00) {
            if (param == 0x00) return Kross2HardwareEvent('prog_step_steps_per_beat', val.clamp(0, 2));
            if (param == 0x01) return Kross2HardwareEvent('prog_step_length', val.clamp(1, 64));
            if (param >= 0x02 && param <= 0x19) {
              final offset = param - 0x02;
              final tNum = (offset ~/ 2) + 1; // 1..12
              if (offset.isEven) {
                return Kross2HardwareEvent('prog_step_t${tNum}_instrument', val & 0x7F);
              } else {
                return Kross2HardwareEvent('prog_step_t${tNum}_group', val.clamp(0, 7));
              }
            }
          }
          const maxBitmaskLinear = combiStepSeqBitmaskBaseIndex + (63 * combiStepSeqBitmaskStride);
          if (linearIdx >= combiStepSeqBitmaskBaseIndex &&
              linearIdx <= maxBitmaskLinear &&
              (linearIdx - combiStepSeqBitmaskBaseIndex) % combiStepSeqBitmaskStride == 0) {
            final stepNum = ((linearIdx - combiStepSeqBitmaskBaseIndex) ~/ combiStepSeqBitmaskStride) + 1;
            final mask12 = (raw.length >= 18
                    ? (((raw[15] & 0x7F) << 7) | (raw[16] & 0x7F))
                    : (val & 0x7F)) &
                0x0FFF;
            return Kross2HardwareEvent('prog_step_bitmask_$stepNum', mask12);
          }
          return null;
        }
        // Audio In - LINE (02 00 13 00 [00..05])
        if (grp == 0x13) {
          switch (param) {
            case 0x00:
              return Kross2HardwareEvent('audio_line_level', val & 0x7F);
            case 0x01:
              return Kross2HardwareEvent('audio_line_send1', val & 0x7F);
            case 0x02:
              return Kross2HardwareEvent('audio_line_send2', val & 0x7F);
            case 0x03:
              return Kross2HardwareEvent('audio_line_bus', val.clamp(0, 6));
            case 0x04:
              return Kross2HardwareEvent('audio_line_fx_ctrl', val.clamp(0, 2));
            case 0x05:
              return Kross2HardwareEvent('audio_line_mute', val & 0x01);
          }
        }
        // Audio In - MIC (02 00 14 00 [00..06])
        if (grp == 0x14) {
          switch (param) {
            case 0x00:
              return Kross2HardwareEvent('audio_mic_level', val & 0x7F);
            case 0x01:
              return Kross2HardwareEvent('audio_mic_send1', val & 0x7F);
            case 0x02:
              return Kross2HardwareEvent('audio_mic_send2', val & 0x7F);
            case 0x03:
              return Kross2HardwareEvent('audio_mic_bus', val.clamp(0, 6));
            case 0x04:
              return Kross2HardwareEvent('audio_mic_fx_ctrl', val.clamp(0, 2));
            case 0x05:
              return Kross2HardwareEvent('audio_mic_mute', val & 0x01);
            case 0x06:
              return Kross2HardwareEvent('audio_mic_pan', val & 0x7F);
          }
        }
        if (grp == 0x08 && param == 0x01) return Kross2HardwareEvent('mix_drum_vol', val & 0x7F);
        if (grp == 0x08 && param == 0x02) return Kross2HardwareEvent('mix_drum_mute', val & 0x01);
        if (grp == 0x09) {
          final val14 = raw.length >= 18 ? (((raw[15] & 0x7F) << 7) | (raw[16] & 0x7F)) : (val & 0x7F);
          return switch (param) {
            0x00 => Kross2HardwareEvent('prog_step_program', val14),
            0x01 => Kross2HardwareEvent('mix_step_vol', val & 0x7F),
            0x02 => Kross2HardwareEvent('mix_step_mute', val & 0x01),
            0x03 => Kross2HardwareEvent('prog_step_detune', s32.clamp(-50, 50)),
            0x04 => Kross2HardwareEvent('prog_step_bus1', val.clamp(0, 6)),
            _ => null,
          };
        }
        // ARP ON/OFF (02 00 06 00 01) & Drum Track ON/OFF (02 00 02 00 0A)
        if (grp == 0x06 && param == 0x01) return Kross2HardwareEvent('arp', val & 0x01);
        if (grp == 0x02 && param == 0x0A) return Kross2HardwareEvent('drum_track', val & 0x01);
        // Arpeggiator Gate / Velocity / Swing (02 00 06 00 [02/03/04], bipolar -64..+63)
        if (grp == 0x06 && param >= 0x02 && param <= 0x04) {
          final v = decodeSigned14Bit(raw[15], raw[16]).clamp(-64, 63);
          return Kross2HardwareEvent(
            param == 0x02 ? 'arp_gate' : (param == 0x03 ? 'arp_velocity' : 'arp_swing'),
            v,
          );
        }
        // Arpeggiator (02 00 07 00: 00=Pattern, 01/03=Resolution, 02/04=Octave, 06..09=Toggles)
        if (grp == 0x07) {
          switch (param) {
            case 0x00:
              return Kross2HardwareEvent('arp_pattern', ((raw[15] & 0x7F) << 7) | (raw[16] & 0x7F));
            case 0x01:
            case 0x03:
              return Kross2HardwareEvent('arp_resolution', val & 0x07);
            case 0x02:
            case 0x04:
              return Kross2HardwareEvent('arp_octave', (val & 0x03) + 1);
            case 0x06:
              return Kross2HardwareEvent('arp_sort', val & 0x01);
            case 0x07:
              return Kross2HardwareEvent('arp_latch', val & 0x01);
            case 0x08:
              return Kross2HardwareEvent('arp_key_sync', val & 0x01);
            case 0x09:
              return Kross2HardwareEvent('arp_keyboard', val & 0x01);
          }
        }
      }
      if (grp == 0x02 && param == 0x01) return Kross2HardwareEvent('arp', val);
      if (grp == 0x05 && param == 0x0A) return Kross2HardwareEvent('drum_track', val);
      if (grp == 0x15 && param >= 0x02 && param <= 0x09) {
        final signedVal = decodeSigned14Bit(raw[15], raw[16]).clamp(-64, 64);
        return switch (param) {
          0x02 => Kross2HardwareEvent('tone_cutoff', signedVal),
          0x03 => Kross2HardwareEvent('tone_resonance', signedVal),
          0x04 => Kross2HardwareEvent('tone_eg_int', signedVal),
          0x05 => Kross2HardwareEvent('tone_vel_int', signedVal),
          0x06 => Kross2HardwareEvent('eg_attack', signedVal),
          0x07 => Kross2HardwareEvent('eg_decay', signedVal),
          0x08 => Kross2HardwareEvent('eg_sustain', signedVal),
          _ => Kross2HardwareEvent('eg_release', signedVal),
        };
      }
    }

    // Realtime Control Status (0x4F) — mendukung format 17-byte (val di raw[15]) & 18-byte (val di raw[16])
    if (func == funcRealtimeStatus && raw.length >= 17) {
      final sub = raw[11];
      final val = (raw.length == 17 ? raw[15] : raw[16]) & 0x7F;
      switch (sub) {
        case 0x00:
          return Kross2HardwareEvent('rt_velocity', val);
        case 0x01:
          return Kross2HardwareEvent('rt_octave', val);
        case 0x02:
          return Kross2HardwareEvent('rt_master_fx', val);
        case 0x03:
          return Kross2HardwareEvent('rt_insert_fx', val);
        case 0x04:
          return Kross2HardwareEvent('rt_mfx2_reverb', val);
        case 0x05:
          return Kross2HardwareEvent('rt_audio_in', val);
        case 0x06:
          return Kross2HardwareEvent('rt_audio_gain', val);
        case 0x07:
          return Kross2HardwareEvent('rt_audio_mfx2_reverb', val);
        case 0x08:
          return Kross2HardwareEvent('rt_mic_line', val);
      }
    }

    return null;
  }

  static ({bool isKorg, int globalChannel, String familyHex, String firmware})?
      parseIdentityReply(Uint8List raw) {
    if (raw.length < 15) return null;
    if (raw[0] != 0xF0 || raw[1] != 0x7E || raw[3] != 0x06 || raw[4] != 0x02) {
      return null;
    }
    final manuf = raw[5];
    final famLo = raw[6];
    final famHi = raw[7];
    final famHex =
        '${famHi.toRadixString(16).padLeft(2, '0').toUpperCase()} ${famLo.toRadixString(16).padLeft(2, '0').toUpperCase()}';
    final fw = '${raw[10]}.${raw[11]}.${raw[12]}';
    return (
      isKorg: manuf == korgManufacturerId,
      globalChannel: (raw[2] & 0x0F) + 1,
      familyHex: famHex,
      firmware: fw,
    );
  }

  static Uint8List controlChange(int channelZeroBased, int cc, int value) {
    return Uint8List.fromList([
      0xB0 | (channelZeroBased & 0x0F),
      cc & 0x7F,
      value.clamp(0, 127),
    ]);
  }

  static Uint8List programChange(int channelZeroBased, int program) {
    return Uint8List.fromList([
      0xC0 | (channelZeroBased & 0x0F),
      program.clamp(0, 127),
    ]);
  }

  static List<Uint8List> bankSelectAndProgramChange({
    required int channelZeroBased,
    required int msb,
    required int lsb,
    required int program,
  }) {
    // Korg KROSS 2 menggunakan Bank MSB = 0x00 untuk Bank A–F & User (bukan 0x3F / 63).
    // GM2 Bank G/g1-g9 (121) & gd (120) dipertahankan.
    final safeMsb = (msb == 63) ? 0x00 : (msb & 0x7F);
    return [
      controlChange(channelZeroBased, ccBankSelectMsb, safeMsb),
      controlChange(channelZeroBased, ccBankSelectLsb, lsb & 0x7F),
      programChange(channelZeroBased, program & 0x7F),
    ];
  }

  static List<Uint8List> coarseTransposeRpn(int channelZeroBased, int semitones) {
    final val = (64 + semitones).clamp(40, 88);
    return [
      controlChange(channelZeroBased, ccRpnMsb, 0),
      controlChange(channelZeroBased, ccRpnLsb, 2),
      controlChange(channelZeroBased, ccDataEntryMsb, val),
      controlChange(channelZeroBased, ccDataEntryLsb, 0),
    ];
  }

  static Uint8List unpackKorg7Bit(Uint8List packed) {
    final out = BytesBuilder(copy: false);
    int i = 0;
    while (i < packed.length) {
      final msbs = packed[i++];
      for (int bit = 0; bit < 7 && i < packed.length; bit++) {
        out.addByte(packed[i++] | (((msbs >> bit) & 1) << 7));
      }
    }
    return out.toBytes();
  }
}

class Kross2HardwareEvent {
  final String type;
  final int value;
  const Kross2HardwareEvent(this.type, this.value);
}

/// Stream Assembler MIDI yang memfilter System Real-Time (0xF8 Clock, 0xFE Active Sensing)
/// agar tidak merusak buffer SysEx yang sedang dirakit.
class Kross2MidiStreamAssembler {
  final BytesBuilder _sysexBuf = BytesBuilder(copy: false);
  bool _inSysEx = false;
  int _clockTicksReceived = 0;

  int get clockTicksReceived => _clockTicksReceived;

  List<Uint8List> feed(Uint8List packet) {
    final out = <Uint8List>[];
    final voiceBuf = BytesBuilder(copy: false);

    for (final b in packet) {
      if (b >= 0xF8) {
        if (b == 0xF8) _clockTicksReceived++;
        continue;
      }
      if (b == 0xF0) {
        if (voiceBuf.isNotEmpty) out.add(voiceBuf.takeBytes());
        _sysexBuf.clear();
        _sysexBuf.addByte(0xF0);
        _inSysEx = true;
      } else if (b == 0xF7 && _inSysEx) {
        _sysexBuf.addByte(0xF7);
        out.add(_sysexBuf.takeBytes());
        _inSysEx = false;
      } else if (_inSysEx) {
        if ((b & 0x80) != 0) {
          _sysexBuf.clear();
          _inSysEx = false;
          voiceBuf.addByte(b);
        } else {
          _sysexBuf.addByte(b);
        }
      } else {
        voiceBuf.addByte(b);
      }
    }
    if (voiceBuf.isNotEmpty) out.add(voiceBuf.takeBytes());
    return out;
  }

  void reset() {
    _sysexBuf.clear();
    _inSysEx = false;
  }
}

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:kross2_controller/core/diagnostics/kross2_diagnostic_service.dart';
import 'package:kross2_controller/core/kross2/kross2_effects_catalog.dart';
import 'package:kross2_controller/core/kross2/kross2_menu_mapper.dart';
import 'package:kross2_controller/core/kross2/kross2_protocol.dart';
import 'package:kross2_controller/data/repositories/voice_database_repository.dart';
import 'package:kross2_controller/state/kross2_synth_models.dart';

void main() {
  group('Kross2Protocol & MIDI Stream Assembler', () {
    test('Universal Device Inquiry & Korg Identity Reply parser', () {
      expect(
        Kross2Protocol.universalDeviceInquiry(),
        Uint8List.fromList([0xF0, 0x7E, 0x7F, 0x06, 0x01, 0xF7]),
      );
      final liveReply = Uint8List.fromList([
        0xF0, 0x7E, 0x00, 0x06, 0x02, 0x42, 0x49, 0x01, 0x05, 0x00, 0x01, 0x02, 0x01, 0x00, 0xF7,
      ]);
      final parsed = Kross2Protocol.parseIdentityReply(liveReply);
      expect(parsed, isNotNull);
      expect(parsed!.isKorg, isTrue);
      expect(parsed.globalChannel, 1);
      expect(parsed.familyHex, '01 49');
    });

    test('Exact sniffed hardware SysEx builders (ID 00 01 49)', () {
      // SW1 ON / OFF (02 00 01 00 08)
      expect(
        Kross2Protocol.sw1SysEx(0, true),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x01, 0x00, 0x08, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.sw1SysEx(0, false),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x01, 0x00, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );

      // SW2 ON / OFF (02 00 01 00 09)
      expect(
        Kross2Protocol.sw2SysEx(0, true),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x01, 0x00, 0x09, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.sw2SysEx(0, false),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x01, 0x00, 0x09, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );

      // SW1 & SW2 Assign (0..5 -> 41 02 00 01 00 06 & 07) + Mode (0A & 0B: 00=Momentary, 01=Toggle)
      expect(Kross2Catalog.sw1Assignments.length, 6);
      expect(Kross2Catalog.sw2Assignments.length, 6);
      expect(Kross2Catalog.sw1Assignments[1], 'SW1 Mod. :#80');
      expect(Kross2Catalog.sw2Assignments[1], 'SW2 Mod. :#81');
      expect(Kross2Catalog.sw1Assignments[5], 'Pitch Bend Lock');
      expect(
        Kross2Protocol.sw1AssignSysEx(0, 3), // Octave Down
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x01, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x03, 0xF7]),
      );
      expect(
        Kross2Protocol.sw2AssignSysEx(0, 5), // Pitch Bend Lock
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x01, 0x00, 0x07, 0x00, 0x00, 0x00, 0x00, 0x05, 0xF7]),
      );
      expect(
        Kross2Protocol.sw1ModeSysEx(0, isMomentary: false), // 0 = Toggle
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x01, 0x00, 0x0A, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.sw2ModeSysEx(0, isMomentary: true), // 1 = Momentary
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x01, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );

      // Tone Adjust (02 00 15 00 02..05) bipolar -64..+63 (0 -> 00 00, +63 -> 00 3F, -1 -> 7F 7F, -64 -> 7F 40)
      expect(
        Kross2Protocol.toneAdjustCutoffSysEx(0, 0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x15, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.toneAdjustResonanceSysEx(0, 63),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x15, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x3F, 0xF7]),
      );
      expect(
        Kross2Protocol.toneAdjustEgIntSysEx(0, -1),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x15, 0x00, 0x04, 0x00, 0x00, 0x00, 0x7F, 0x7F, 0xF7]),
      );
      expect(
        Kross2Protocol.toneAdjustVelIntSysEx(0, -64),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x15, 0x00, 0x05, 0x00, 0x00, 0x00, 0x7F, 0x40, 0xF7]),
      );

      // EG Adjust (02 00 15 00 06..09) bipolar -64..+63
      expect(
        Kross2Protocol.egAdjustAttackSysEx(0, 0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x15, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.egAdjustDecaySysEx(0, 63),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x15, 0x00, 0x07, 0x00, 0x00, 0x00, 0x00, 0x3F, 0xF7]),
      );
      expect(
        Kross2Protocol.egAdjustSustainSysEx(0, -1),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x15, 0x00, 0x08, 0x00, 0x00, 0x00, 0x7F, 0x7F, 0xF7]),
      );
      expect(
        Kross2Protocol.egAdjustReleaseSysEx(0, -64),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x15, 0x00, 0x09, 0x00, 0x00, 0x00, 0x7F, 0x40, 0xF7]),
      );

      // DRUM TRACK ON / OFF (02 00 02 00 0A)
      expect(
        Kross2Protocol.drumTrackSwitchSysEx(0, true),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x02, 0x00, 0x0A, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.drumTrackSwitchSysEx(0, false),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x02, 0x00, 0x0A, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );

      // REALTIME CONTROLS Select & 0x4F Status
      expect(
        Kross2Protocol.realtimeControlSelectSysEx(0, 2), // EFFECT
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x00, 0x00, 0x01, 0x00, 0x10, 0x00, 0x00, 0x00, 0x00, 0x02, 0xF7]),
      );
      expect(
        Kross2Protocol.realtimeStatusSysEx(0, 0x05, 1), // AUDIO IN ON
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x4F, 0x00, 0x00, 0x00, 0x00, 0x05, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.realtimeStatusSysEx(0, 0x08, 1), // MIC
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x4F, 0x00, 0x00, 0x00, 0x00, 0x08, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );

      // ARP ON / OFF (02 00 06 00 01)
      expect(
        Kross2Protocol.arpSwitchSysEx(0, true),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x06, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.arpSwitchSysEx(0, false),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x06, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );

      // User Program Bank Select formula (User 0..User 7 = U000..U511, LSB 6..13, PC 0..63)
      final u000 = Kross2Protocol.userProgramAddress(0);
      expect(u000.bankLabel, 'User 0');
      expect(u000.bankCode, 'U000');
      expect(u000.msb, 0x00);
      expect(u000.lsb, 0x06);
      expect(u000.pc, 0);
      expect(Kross2Protocol.tryDecodeUserProgramSlot(msb: 0x00, lsb: 0x06, pc: 0), 0);

      final u064 = Kross2Protocol.userProgramAddress(64);
      expect(u064.bankLabel, 'User 1');
      expect(u064.bankCode, 'U064');
      expect(u064.lsb, 0x07);
      expect(u064.pc, 0);
      expect(Kross2Protocol.tryDecodeUserProgramSlot(msb: 0x00, lsb: 0x07, pc: 0), 64);

      final u511 = Kross2Protocol.userProgramAddress(511);
      expect(u511.bankLabel, 'User 7');
      expect(u511.bankCode, 'U511');
      expect(u511.lsb, 0x0D);
      expect(u511.pc, 63);
      expect(Kross2Protocol.tryDecodeUserProgramSlot(msb: 0x00, lsb: 0x0D, pc: 63), 511);
      expect(Kross2Protocol.tryDecodeUserProgramSlot(msb: 0x00, lsb: 0x05, pc: 0), isNull);

      // Mode Change 0x4E (Combi=00, Prog=02, Seq=04, Global=06, Favorites=08)
      expect(
        Kross2Protocol.modeChange(0, Kross2Protocol.modeCombi),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x4E, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.modeChange(0, Kross2Protocol.modeProgram),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x4E, 0x02, 0xF7]),
      );
      expect(
        Kross2Protocol.modeChange(0, Kross2Protocol.modeSequencer),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x4E, 0x04, 0xF7]),
      );
      expect(
        Kross2Protocol.modeChange(0, Kross2Protocol.modeGlobal),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x4E, 0x06, 0xF7]),
      );
      expect(
        Kross2Protocol.modeChange(0, Kross2Protocol.modeFavorites),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x4E, 0x08, 0xF7]),
      );

      // Favorites Bank A–H Selection (0x00 = A01, 0x7F = H16)
      expect(
        Kross2Protocol.favoriteSelectSysEx(0, 0x00),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.favoriteSelectSysEx(0, 0x7F),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x7F, 0xF7]),
      );

      // Native KROSS 2 Current Dump Requests (terverifikasi dari .syx hardware: 00=Prog, 01=Combi)
      expect(
        Kross2Protocol.currentProgramDumpRequest(0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x74, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.currentCombiDumpRequest(0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x74, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.currentSeqDumpRequest(0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x74, 0x02, 0xF7]),
      );
      expect(
        Kross2Protocol.globalSettingsDumpRequest(0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x72, 0x03, 0x00, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.userProgramBankDumpRequest(0, userBankIndex: 0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x72, 0x00, 0x06, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.userProgramBankDumpRequest(0, userBankIndex: 7),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x72, 0x00, 0x0D, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.userCombiBankDumpRequest(0, userBankIndex: 0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x72, 0x01, 0x06, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.favoritesBankDumpRequest(0, bankIndex: 0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x72, 0x08, 0x00, 0x00, 0x00, 0xF7]),
      );

      // Bank Select MSB = 0x00 (menormalisasi 63 -> 0) + LSB + Program Change
      final bankMsgs = Kross2Protocol.bankSelectAndProgramChange(
        channelZeroBased: 0,
        msb: 63,
        lsb: 2,
        program: 5,
      );
      expect(bankMsgs[0], Uint8List.fromList([0xB0, 0x00, 0x00]));
      expect(bankMsgs[1], Uint8List.fromList([0xB0, 0x20, 0x02]));
      expect(bankMsgs[2], Uint8List.fromList([0xC0, 0x05]));
    });

    test('Bidirectional parseHardwareEvent decodes hardware SysEx accurately', () {
      final sw1 = Kross2Protocol.parseHardwareEvent(Kross2Protocol.sw1SysEx(0, true));
      expect(sw1?.type, 'sw1');
      expect(sw1?.value, 1);

      final arp = Kross2Protocol.parseHardwareEvent(Kross2Protocol.arpSwitchSysEx(0, true));
      expect(arp?.type, 'arp');
      expect(arp?.value, 1);

      final drum = Kross2Protocol.parseHardwareEvent(Kross2Protocol.drumTrackSwitchSysEx(0, false));
      expect(drum?.type, 'drum_track');
      expect(drum?.value, 0);

      final rt = Kross2Protocol.parseHardwareEvent(Kross2Protocol.realtimeStatusSysEx(0, 0x02, 1));
      expect(rt?.type, 'rt_master_fx');
      expect(rt?.value, 1);

      final mode = Kross2Protocol.parseHardwareEvent(Kross2Protocol.modeChange(0, Kross2Protocol.modeGlobal));
      expect(mode?.type, 'mode');
      expect(mode?.value, Kross2Protocol.modeGlobal);

      final fav = Kross2Protocol.parseHardwareEvent(Kross2Protocol.favoriteSelectSysEx(0, 0x25));
      expect(fav?.type, 'favorite_select');
      expect(fav?.value, 0x25);

      final sw1Asg = Kross2Protocol.parseHardwareEvent(Kross2Protocol.sw1AssignSysEx(0, 4));
      expect(sw1Asg?.type, 'sw1_assign');
      expect(sw1Asg?.value, 4);

      final sw2Asg = Kross2Protocol.parseHardwareEvent(Kross2Protocol.sw2AssignSysEx(0, 2));
      expect(sw2Asg?.type, 'sw2_assign');
      expect(sw2Asg?.value, 2);

      final sw1Md = Kross2Protocol.parseHardwareEvent(Kross2Protocol.sw1ModeSysEx(0, isMomentary: false));
      expect(sw1Md?.type, 'sw1_mode');
      expect(sw1Md?.value, 0);

      final sw2Md = Kross2Protocol.parseHardwareEvent(Kross2Protocol.sw2ModeSysEx(0, isMomentary: true));
      expect(sw2Md?.type, 'sw2_mode');
      expect(sw2Md?.value, 1);

      final cutNeg = Kross2Protocol.parseHardwareEvent(Kross2Protocol.toneAdjustCutoffSysEx(0, -64));
      expect(cutNeg?.type, 'tone_cutoff');
      expect(cutNeg?.value, -64);

      final resZero = Kross2Protocol.parseHardwareEvent(Kross2Protocol.toneAdjustResonanceSysEx(0, 0));
      expect(resZero?.type, 'tone_resonance');
      expect(resZero?.value, 0);

      final egPos = Kross2Protocol.parseHardwareEvent(Kross2Protocol.toneAdjustEgIntSysEx(0, 42));
      expect(egPos?.type, 'tone_eg_int');
      expect(egPos?.value, 42);

      final velNeg = Kross2Protocol.parseHardwareEvent(Kross2Protocol.toneAdjustVelIntSysEx(0, -15));
      expect(velNeg?.type, 'tone_vel_int');
      expect(velNeg?.value, -15);

      // EG Adjust RX (02 00 15 00 06..09)
      final atk = Kross2Protocol.parseHardwareEvent(Kross2Protocol.egAdjustAttackSysEx(0, -64));
      expect(atk?.type, 'eg_attack');
      expect(atk?.value, -64);

      final dec = Kross2Protocol.parseHardwareEvent(Kross2Protocol.egAdjustDecaySysEx(0, 0));
      expect(dec?.type, 'eg_decay');
      expect(dec?.value, 0);

      final sus = Kross2Protocol.parseHardwareEvent(Kross2Protocol.egAdjustSustainSysEx(0, 63));
      expect(sus?.type, 'eg_sustain');
      expect(sus?.value, 63);

      final rel = Kross2Protocol.parseHardwareEvent(Kross2Protocol.egAdjustReleaseSysEx(0, -1));
      expect(rel?.type, 'eg_release');
      expect(rel?.value, -1);

      // Arpeggiator (02 00 07 00 [00..09]) — hasil sniffing
      List<int> arpMsg(int param, int msb, int lsb) =>
          [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x07, 0x00, param, 0x00, 0x00, 0x00, msb, lsb, 0xF7];
      // Pattern: UP (number -5) -> 00 00, 0000 (number 0) -> 00 05, 1279 -> index 1284 -> 0A 04
      expect(Kross2Protocol.arpPatternSysEx(0, -5), Uint8List.fromList(arpMsg(0x00, 0x00, 0x00)));
      expect(Kross2Protocol.arpPatternSysEx(0, 0), Uint8List.fromList(arpMsg(0x00, 0x00, 0x05)));
      expect(Kross2Protocol.arpPatternSysEx(0, 1279), Uint8List.fromList(arpMsg(0x00, 0x0A, 0x04)));
      expect(Kross2Protocol.parseHardwareEvent(Uint8List.fromList(arpMsg(0x00, 0x0A, 0x04)))?.value, 1284);
      expect(Kross2Protocol.arpPatternIndexToNumber(1284), 1279);
      // Resolution (02 00 07 00 idx 01): 1/16T=0 .. 1/1=7
      expect(Kross2Protocol.arpResolutionOrder.indexOf('1/16T'), 0);
      expect(Kross2Protocol.arpResolutionOrder.indexOf('1/1'), 7);
      expect(Kross2Protocol.arpResolutionSysEx(0, 7), Uint8List.fromList(arpMsg(0x01, 0x00, 0x07)));
      expect(Kross2Protocol.parseHardwareEvent(Uint8List.fromList(arpMsg(0x01, 0x00, 0x05)))?.type, 'arp_resolution');
      // Octave (02 00 07 00 idx 02): 1 oct -> 00, 4 oct -> 03
      expect(Kross2Protocol.arpOctaveSysEx(0, 1), Uint8List.fromList(arpMsg(0x02, 0x00, 0x00)));
      expect(Kross2Protocol.arpOctaveSysEx(0, 4), Uint8List.fromList(arpMsg(0x02, 0x00, 0x03)));
      expect(Kross2Protocol.parseHardwareEvent(Uint8List.fromList(arpMsg(0x02, 0x00, 0x03)))?.value, 4);

      // 17-byte SysEx 0x4F RT Status (Velocity 00, Octave 01, Insert FX 03, MFX2/Rev 04, Gain 06, Audio MFX2 07)
      List<int> rt17(int idx, int v) =>
          [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x4F, 0x00, 0x00, 0x00, 0x00, idx, 0x00, 0x00, 0x00, v, 0xF7];
      expect(Kross2Protocol.rtVelocitySysEx(0, lightTouch: false), Uint8List.fromList(rt17(0x00, 0x00)));
      expect(Kross2Protocol.rtVelocitySysEx(0, lightTouch: true), Uint8List.fromList(rt17(0x00, 0x01)));
      expect(Kross2Protocol.rtOctaveSysEx(0, true), Uint8List.fromList(rt17(0x01, 0x01)));
      expect(Kross2Protocol.rtInsertFxSysEx(0, 96), Uint8List.fromList(rt17(0x03, 96)));
      expect(Kross2Protocol.rtMfx2ReverbSysEx(0, 80), Uint8List.fromList(rt17(0x04, 80)));
      expect(Kross2Protocol.rtAudioGainSysEx(0, 127), Uint8List.fromList(rt17(0x06, 127)));
      expect(Kross2Protocol.rtAudioMfx2ReverbSysEx(0, 55), Uint8List.fromList(rt17(0x07, 55)));
      expect(Kross2Protocol.parseHardwareEvent(Uint8List.fromList(rt17(0x00, 0x01)))?.type, 'rt_velocity');
      expect(Kross2Protocol.parseHardwareEvent(Uint8List.fromList(rt17(0x03, 96)))?.value, 96);
      expect(Kross2Protocol.parseHardwareEvent(Uint8List.fromList(rt17(0x04, 80)))?.type, 'rt_mfx2_reverb');
      expect(Kross2Protocol.parseHardwareEvent(Uint8List.fromList(rt17(0x06, 127)))?.value, 127);
      expect(Kross2Protocol.parseHardwareEvent(Uint8List.fromList(rt17(0x07, 55)))?.type, 'rt_audio_mfx2_reverb');
      // Audio Gain & Vocoder dynamic formatters
      expect(Kross2Protocol.formatAudioGainLabel(0), '00');
      expect(Kross2Protocol.formatAudioGainLabel(127), 'MAX');
      expect(Kross2Protocol.formatVocoderFxControlValue('Vocoder Delay MW', 0), '-2');
      expect(Kross2Protocol.formatVocoderFxControlValue('Vocoder Delay MW', 127), '+2');
      expect(Kross2Protocol.formatVocoderFxControlValue('Mic & Reverb', 0), 'DRY');
      expect(Kross2Protocol.formatVocoderFxControlValue('Mic & Reverb', 127), 'WET');
      expect(Kross2Protocol.formatVocoderFxControlValue('Mic & Doubled', 64), '64');
      // Gate/Velocity/Swing — blok 02 00 06 00 [02/03/04], bipolar -64..+63
      List<int> arpMod(int param, int msb, int lsb) =>
          [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x06, 0x00, param, 0x00, 0x00, 0x00, msb, lsb, 0xF7];
      expect(Kross2Protocol.arpGateSysEx(0, -64), Uint8List.fromList(arpMod(0x02, 0x7F, 0x40)));
      expect(Kross2Protocol.arpVelocitySysEx(0, 0), Uint8List.fromList(arpMod(0x03, 0x00, 0x00)));
      expect(Kross2Protocol.arpSwingSysEx(0, 63), Uint8List.fromList(arpMod(0x04, 0x00, 0x3F)));
      expect(Kross2Protocol.arpSwingSysEx(0, 99), Uint8List.fromList(arpMod(0x04, 0x00, 0x3F))); // dijepit ke +63
      final g = Kross2Protocol.parseHardwareEvent(Uint8List.fromList(arpMod(0x02, 0x7F, 0x40)));
      expect(g?.type, 'arp_gate');
      expect(g?.value, -64);
      final vl = Kross2Protocol.parseHardwareEvent(Uint8List.fromList(arpMod(0x03, 0x00, 0x3F)));
      expect(vl?.type, 'arp_velocity');
      expect(vl?.value, 63);
      final sw = Kross2Protocol.parseHardwareEvent(Uint8List.fromList(arpMod(0x04, 0x00, 0x00)));
      expect(sw?.type, 'arp_swing');
      expect(sw?.value, 0);
      // 02 00 07 00 02 tetap eksklusif Octave
      expect(Kross2Protocol.parseHardwareEvent(Uint8List.fromList(arpMsg(0x02, 0x00, 0x00)))?.type, 'arp_octave');
      // Toggles Sort/Latch/KeySync/Keyboard ON
      expect(Kross2Protocol.arpSortSysEx(0, true), Uint8List.fromList(arpMsg(0x06, 0x00, 0x01)));
      expect(Kross2Protocol.arpLatchSysEx(0, true), Uint8List.fromList(arpMsg(0x07, 0x00, 0x01)));
      expect(Kross2Protocol.arpKeySyncSysEx(0, true), Uint8List.fromList(arpMsg(0x08, 0x00, 0x01)));
      expect(Kross2Protocol.arpKeyboardSysEx(0, true), Uint8List.fromList(arpMsg(0x09, 0x00, 0x01)));
      final kb = Kross2Protocol.parseHardwareEvent(Uint8List.fromList(arpMsg(0x09, 0x00, 0x01)));
      expect(kb?.type, 'arp_keyboard');
      expect(kb?.value, 1);

      // Rentang penuh -64..+64 (Tone & EG Adjust): +64 -> 00 40, -64 -> 7F 40
      final cut64 = Kross2Protocol.toneAdjustCutoffSysEx(0, 64);
      expect(cut64.sublist(15, 17), [0x00, 0x40]);
      expect(Kross2Protocol.parseHardwareEvent(cut64)?.value, 64);
      final rel64 = Kross2Protocol.egAdjustReleaseSysEx(0, 64);
      expect(rel64.sublist(15, 17), [0x00, 0x40]);
      expect(Kross2Protocol.parseHardwareEvent(rel64)?.value, 64);
      final atkNeg64 = Kross2Protocol.egAdjustAttackSysEx(0, -64);
      expect(atkNeg64.sublist(15, 17), [0x7F, 0x40]);
      expect(Kross2Protocol.parseHardwareEvent(atkNeg64)?.value, -64);
      // Nilai di luar rentang tetap dijepit ke +64
      expect(Kross2Protocol.toneAdjustVelIntSysEx(0, 99).sublist(15, 17), [0x00, 0x40]);

      // Mixer RX (0 = Play, 1 = Mute; Volume 0..127)
      List<int> mx(int grp, int param, int v) =>
          [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, grp, 0x00, param, 0x00, 0x00, 0x00, 0x00, v, 0xF7];
      final cases = <List<int>, (String, int)>{
        mx(0x01, 0x0E, 0x01): ('mix_osc1_mute', 1),
        mx(0x01, 0x0F, 0x00): ('mix_osc2_mute', 0),
        mx(0x08, 0x02, 0x01): ('mix_drum_mute', 1),
        mx(0x09, 0x02, 0x00): ('mix_step_mute', 0),
        mx(0x01, 0x0C, 0x7F): ('mix_osc1_vol', 127),
        mx(0x01, 0x0D, 0x40): ('mix_osc2_vol', 64),
        mx(0x08, 0x01, 0x7F): ('mix_drum_vol', 127),
        mx(0x09, 0x01, 0x00): ('mix_step_vol', 0),
      };
      cases.forEach((bytes, exp) {
        final ev = Kross2Protocol.parseHardwareEvent(Uint8List.fromList(bytes));
        expect(ev?.type, exp.$1);
        expect(ev?.value, exp.$2);
      });

      // Mixer TX exact bytes
      expect(Kross2Protocol.mixerOsc1MuteSysEx(0, play: true), Uint8List.fromList(mx(0x01, 0x0E, 0x00)));
      expect(Kross2Protocol.mixerOsc1MuteSysEx(0, play: false), Uint8List.fromList(mx(0x01, 0x0E, 0x01)));
      expect(Kross2Protocol.mixerOsc2MuteSysEx(0, play: false), Uint8List.fromList(mx(0x01, 0x0F, 0x01)));
      expect(Kross2Protocol.mixerOsc1VolumeSysEx(0, 127), Uint8List.fromList(mx(0x01, 0x0C, 0x7F)));
      expect(Kross2Protocol.mixerOsc2VolumeSysEx(0, 127), Uint8List.fromList(mx(0x01, 0x0D, 0x7F)));
      expect(Kross2Protocol.mixerDrumTrackMuteSysEx(0, play: false), Uint8List.fromList(mx(0x08, 0x02, 0x01)));
      expect(Kross2Protocol.mixerDrumTrackVolumeSysEx(0, 127), Uint8List.fromList(mx(0x08, 0x01, 0x7F)));
      expect(Kross2Protocol.mixerStepSeqMuteSysEx(0, play: true), Uint8List.fromList(mx(0x09, 0x02, 0x00)));
      expect(Kross2Protocol.mixerStepSeqVolumeSysEx(0, 127), Uint8List.fromList(mx(0x09, 0x01, 0x7F)));

      // Audio In Global (02 00 01 00 [10/11]), LINE (02 00 13 00 [00..05]), MIC (02 00 14 00 [00..06])
      expect(Kross2Protocol.audioInUseGlobalSysEx(0, false), Uint8List.fromList(mx(0x01, 0x10, 0x00)));
      expect(Kross2Protocol.audioInUseGlobalSysEx(0, true), Uint8List.fromList(mx(0x01, 0x10, 0x01)));
      expect(Kross2Protocol.audioInSelectSysEx(0, isMic: false), Uint8List.fromList(mx(0x01, 0x11, 0x00)));
      expect(Kross2Protocol.audioInSelectSysEx(0, isMic: true), Uint8List.fromList(mx(0x01, 0x11, 0x01)));

      // LINE TX
      expect(Kross2Protocol.audioInLineMuteSysEx(0, play: true), Uint8List.fromList(mx(0x13, 0x05, 0x00)));
      expect(Kross2Protocol.audioInLineMuteSysEx(0, play: false), Uint8List.fromList(mx(0x13, 0x05, 0x01)));
      expect(Kross2Protocol.audioInLineLevelSysEx(0, 100), Uint8List.fromList(mx(0x13, 0x00, 100)));
      expect(Kross2Protocol.audioInLineSend1SysEx(0, 45), Uint8List.fromList(mx(0x13, 0x01, 45)));
      expect(Kross2Protocol.audioInLineSend2SysEx(0, 90), Uint8List.fromList(mx(0x13, 0x02, 90)));
      expect(Kross2Protocol.audioInLineBusSelectSysEx(0, 3), Uint8List.fromList(mx(0x13, 0x03, 0x03)));
      expect(Kross2Protocol.audioInLineFxCtrlBusSysEx(0, 2), Uint8List.fromList(mx(0x13, 0x04, 0x02)));

      // MIC TX
      expect(Kross2Protocol.audioInMicMuteSysEx(0, play: true), Uint8List.fromList(mx(0x14, 0x05, 0x00)));
      expect(Kross2Protocol.audioInMicMuteSysEx(0, play: false), Uint8List.fromList(mx(0x14, 0x05, 0x01)));
      expect(Kross2Protocol.audioInMicLevelSysEx(0, 127), Uint8List.fromList(mx(0x14, 0x00, 0x7F)));
      expect(Kross2Protocol.audioInMicSend1SysEx(0, 20), Uint8List.fromList(mx(0x14, 0x01, 20)));
      expect(Kross2Protocol.audioInMicSend2SysEx(0, 88), Uint8List.fromList(mx(0x14, 0x02, 88)));
      expect(Kross2Protocol.audioInMicBusSelectSysEx(0, 6), Uint8List.fromList(mx(0x14, 0x03, 0x06)));
      expect(Kross2Protocol.audioInMicFxCtrlBusSysEx(0, 1), Uint8List.fromList(mx(0x14, 0x04, 0x01)));
      expect(Kross2Protocol.audioInMicPanSysEx(0, 64), Uint8List.fromList(mx(0x14, 0x06, 0x40)));

      // Audio In RX + tidak bentrok dengan rt_select (modeByte 0x00 vs 0x02)
      final rtSelEv = Kross2Protocol.parseHardwareEvent(Kross2Protocol.realtimeControlSelectSysEx(0, 3));
      expect(rtSelEv?.type, 'rt_select');
      expect(rtSelEv?.value, 3);

      final audioRxCases = <List<int>, (String, int)>{
        mx(0x01, 0x10, 0x01): ('audio_in_use_global', 1),
        mx(0x01, 0x11, 0x01): ('audio_in_select', 1),
        mx(0x13, 0x00, 0x64): ('audio_line_level', 100),
        mx(0x13, 0x01, 0x20): ('audio_line_send1', 32),
        mx(0x13, 0x02, 0x7F): ('audio_line_send2', 127),
        mx(0x13, 0x03, 0x02): ('audio_line_bus', 2),
        mx(0x13, 0x04, 0x01): ('audio_line_fx_ctrl', 1),
        mx(0x13, 0x05, 0x01): ('audio_line_mute', 1),
        mx(0x14, 0x00, 0x50): ('audio_mic_level', 80),
        mx(0x14, 0x01, 0x10): ('audio_mic_send1', 16),
        mx(0x14, 0x02, 0x40): ('audio_mic_send2', 64),
        mx(0x14, 0x03, 0x05): ('audio_mic_bus', 5),
        mx(0x14, 0x04, 0x02): ('audio_mic_fx_ctrl', 2),
        mx(0x14, 0x05, 0x00): ('audio_mic_mute', 0),
        mx(0x14, 0x06, 0x7F): ('audio_mic_pan', 127),
      };
      audioRxCases.forEach((bytes, exp) {
        final ev = Kross2Protocol.parseHardwareEvent(Uint8List.fromList(bytes));
        expect(ev?.type, exp.$1);
        expect(ev?.value, exp.$2);
      });
    });

    test('32-bit signed 5-byte 7-bit Korg codec & Menu Prog -> B. Basic TX/RX', () {
      // Verifikasi contoh persis: +12, -5, -13, 0, -128, -50, +50, -24, +24
      expect(Kross2Protocol.encodeSigned32Bit5Byte(0), [0x00, 0x00, 0x00, 0x00, 0x00]);
      expect(Kross2Protocol.encodeSigned32Bit5Byte(12), [0x00, 0x00, 0x00, 0x00, 0x0C]);
      expect(Kross2Protocol.encodeSigned32Bit5Byte(-5), [0x0F, 0x7F, 0x7F, 0x7F, 0x7B]);
      expect(Kross2Protocol.encodeSigned32Bit5Byte(-13), [0x0F, 0x7F, 0x7F, 0x7F, 0x73]);
      expect(Kross2Protocol.encodeSigned32Bit5Byte(-128), [0x0F, 0x7F, 0x7F, 0x7F, 0x00]);
      for (final v in [-1200, -129, -128, -50, -24, -13, -5, -1, 0, 1, 12, 24, 50, 127, 1200]) {
        final enc = Kross2Protocol.encodeSigned32Bit5Byte(v);
        expect(Kross2Protocol.decodeSigned32Bit5Byte(enc[0], enc[1], enc[2], enc[3], enc[4]), v);
      }

      List<int> bMsg(int grp2, int param, List<int> v5) =>
          [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, grp2, 0x00, param, ...v5, 0xF7];

      // A. Grup 03 00 00 00 — Program Basic & Scale
      expect(Kross2Protocol.basicOscModeSysEx(0, 2), Uint8List.fromList(bMsg(0x00, 0x00, [0, 0, 0, 0, 2])));
      expect(Kross2Protocol.basicHoldSysEx(0, true), Uint8List.fromList(bMsg(0x00, 0x01, [0, 0, 0, 0, 1])));
      expect(Kross2Protocol.basicVoiceAssignSysEx(0, isMono: true), Uint8List.fromList(bMsg(0x00, 0x02, [0, 0, 0, 0, 1])));
      expect(Kross2Protocol.basicSingleTriggerSysEx(0, true), Uint8List.fromList(bMsg(0x00, 0x03, [0, 0, 0, 0, 1])));
      expect(Kross2Protocol.basicPolyLegatoSysEx(0, true), Uint8List.fromList(bMsg(0x00, 0x04, [0, 0, 0, 0, 1])));
      expect(Kross2Protocol.basicMonoPrioritySysEx(0, 2), Uint8List.fromList(bMsg(0x00, 0x05, [0, 0, 0, 0, 2])));
      expect(Kross2Protocol.basicMonoLegatoSysEx(0, true), Uint8List.fromList(bMsg(0x00, 0x06, [0, 0, 0, 0, 1])));
      expect(Kross2Protocol.basicMonoLegatoOffsetSysEx(0, useLegatoOffset: true), Uint8List.fromList(bMsg(0x00, 0x07, [0, 0, 0, 0, 1])));
      expect(Kross2Protocol.basicUnisonVoicesSysEx(0, 6), Uint8List.fromList(bMsg(0x00, 0x08, [0, 0, 0, 0, 6])));
      expect(Kross2Protocol.basicUnisonOnSysEx(0, true), Uint8List.fromList(bMsg(0x00, 0x09, [0, 0, 0, 0, 1])));
      expect(Kross2Protocol.basicUnisonDetuneSysEx(0, 99), Uint8List.fromList(bMsg(0x00, 0x0A, [0, 0, 0, 0, 0x63])));
      expect(Kross2Protocol.basicUnisonThicknessSysEx(0, 9), Uint8List.fromList(bMsg(0x00, 0x0B, [0, 0, 0, 0, 9])));
      expect(Kross2Protocol.basicHalfDamperSysEx(0, true), Uint8List.fromList(bMsg(0x00, 0x0C, [0, 0, 0, 0, 1])));
      expect(Kross2Protocol.basicHoldBottomKeySysEx(0, 60), Uint8List.fromList(bMsg(0x00, 0x0D, [0, 0, 0, 0, 0x3C])));
      expect(Kross2Protocol.basicHoldTopKeySysEx(0, 127), Uint8List.fromList(bMsg(0x00, 0x0E, [0, 0, 0, 0, 0x7F])));
      expect(Kross2Protocol.basicScaleTypeSysEx(0, 32), Uint8List.fromList(bMsg(0x00, 0x0F, [0, 0, 0, 0, 0x20])));
      expect(Kross2Protocol.basicScaleKeySysEx(0, 11), Uint8List.fromList(bMsg(0x00, 0x10, [0, 0, 0, 0, 0x0B])));
      expect(Kross2Protocol.basicScaleRandomSysEx(0, 7), Uint8List.fromList(bMsg(0x00, 0x11, [0, 0, 0, 0, 0x07])));
      expect(Kross2Protocol.basicOsc1BottomKeySysEx(0, 24), Uint8List.fromList(bMsg(0x00, 0x12, [0, 0, 0, 0, 0x18])));
      expect(Kross2Protocol.basicOsc1TopKeySysEx(0, 108), Uint8List.fromList(bMsg(0x00, 0x13, [0, 0, 0, 0, 0x6C])));
      expect(Kross2Protocol.basicOsc2BottomKeySysEx(0, 36), Uint8List.fromList(bMsg(0x00, 0x14, [0, 0, 0, 0, 0x24])));
      expect(Kross2Protocol.basicOsc2TopKeySysEx(0, 120), Uint8List.fromList(bMsg(0x00, 0x15, [0, 0, 0, 0, 0x78])));
      // Note-on Delay 0000..5000 ms -> 0x00..0x61 (97) pada 03 00 03 00 21 (osc1_ms3_bottom_vel)
      // Mode Key/Key Damper -> 0x00/0x01 pada 03 00 03 00 22 (osc1_ms3_xfade)
      expect(Kross2Protocol.basicNoteOnDelaySysEx(0, 5000), Uint8List.fromList(bMsg(0x03, 0x21, [0, 0, 0, 0, 0x61])));
      expect(Kross2Protocol.basicNoteOnModeSysEx(0, keyPlusDamper: true), Uint8List.fromList(bMsg(0x03, 0x22, [0, 0, 0, 0, 1])));
      expect(Kross2Protocol.noteOnDelayByteToMs(0x61), 5000);
      expect(Kross2Protocol.noteOnDelayMsToByte(0), 0);
      expect(Kross2Catalog.scaleTypes.length, 33);

      // B. Grup 03 00 06 00 — Pitch, Portamento & Bend Range
      expect(Kross2Protocol.basicTransposeSysEx(0, -5), Uint8List.fromList(bMsg(0x06, 0x01, [0x0F, 0x7F, 0x7F, 0x7F, 0x7B])));
      expect(Kross2Protocol.basicTransposeSysEx(0, 12), Uint8List.fromList(bMsg(0x06, 0x01, [0x00, 0x00, 0x00, 0x00, 0x0C])));
      expect(Kross2Protocol.basicTuneSysEx(0, -13), Uint8List.fromList(bMsg(0x06, 0x02, [0x0F, 0x7F, 0x7F, 0x7F, 0x73])));
      expect(Kross2Protocol.basicPortamentoEnableSysEx(0, true), Uint8List.fromList(bMsg(0x06, 0x0B, [0, 0, 0, 0, 1])));
      expect(Kross2Protocol.basicPortamentoFingeredSysEx(0, true), Uint8List.fromList(bMsg(0x06, 0x0C, [0, 0, 0, 0, 1])));
      expect(Kross2Protocol.basicPortamentoTimeSysEx(0, 127), Uint8List.fromList(bMsg(0x06, 0x0E, [0, 0, 0, 0, 0x7F])));
      expect(Kross2Protocol.basicJsBendUpSysEx(0, 24), Uint8List.fromList(bMsg(0x06, 0x0F, [0, 0, 0, 0, 24])));
      expect(Kross2Protocol.basicJsBendDownSysEx(0, -24), Uint8List.fromList(bMsg(0x06, 0x10, [0x0F, 0x7F, 0x7F, 0x7F, 104])));

      // RX Bidirectional parsing untuk seluruh 14 parameter B. Basic
      final basicRxCases = <Uint8List, (String, int)>{
        Kross2Protocol.basicOscModeSysEx(0, 1): ('basic_osc_mode', 1),
        Kross2Protocol.basicHoldSysEx(0, true): ('basic_hold', 1),
        Kross2Protocol.basicVoiceAssignSysEx(0, isMono: true): ('basic_voice_mode', 1),
        Kross2Protocol.basicSingleTriggerSysEx(0, true): ('basic_single_trigger', 1),
        Kross2Protocol.basicPolyLegatoSysEx(0, true): ('basic_poly_legato', 1),
        Kross2Protocol.basicMonoPrioritySysEx(0, 1): ('basic_mono_priority', 1),
        Kross2Protocol.basicMonoLegatoSysEx(0, true): ('basic_mono_legato', 1),
        Kross2Protocol.basicMonoLegatoOffsetSysEx(0, useLegatoOffset: true): ('basic_mono_legato_offset', 1),
        Kross2Protocol.basicUnisonVoicesSysEx(0, 4): ('basic_unison_voices', 4),
        Kross2Protocol.basicUnisonOnSysEx(0, true): ('basic_unison_on', 1),
        Kross2Protocol.basicUnisonDetuneSysEx(0, 45): ('basic_unison_detune', 45),
        Kross2Protocol.basicUnisonThicknessSysEx(0, 5): ('basic_unison_thickness', 5),
        Kross2Protocol.basicHalfDamperSysEx(0, true): ('basic_half_damper', 1),
        Kross2Protocol.basicScaleTypeSysEx(0, 25): ('basic_scale_type', 25),
        Kross2Protocol.basicScaleKeySysEx(0, 9): ('basic_scale_key', 9),
        Kross2Protocol.basicScaleRandomSysEx(0, 5): ('basic_scale_random', 5),
        Kross2Protocol.basicHoldBottomKeySysEx(0, 36): ('basic_hold_bottom', 36),
        Kross2Protocol.basicHoldTopKeySysEx(0, 96): ('basic_hold_top', 96),
        Kross2Protocol.basicOsc1BottomKeySysEx(0, 24): ('basic_osc1_bottom', 24),
        Kross2Protocol.basicOsc1TopKeySysEx(0, 108): ('basic_osc1_top', 108),
        Kross2Protocol.basicOsc2BottomKeySysEx(0, 36): ('basic_osc2_bottom', 36),
        Kross2Protocol.basicOsc2TopKeySysEx(0, 120): ('basic_osc2_top', 120),
        Kross2Protocol.basicNoteOnDelaySysEx(0, 5000): ('osc1_ms3_bottom_vel', 0x61),
        Kross2Protocol.basicNoteOnModeSysEx(0, keyPlusDamper: true): ('osc1_ms3_xfade', 1),
        Kross2Protocol.basicTransposeSysEx(0, -5): ('basic_transpose', -5),
        Kross2Protocol.basicTuneSysEx(0, -50): ('basic_tune', -50),
        Kross2Protocol.basicPortamentoEnableSysEx(0, true): ('basic_portamento_enable', 1),
        Kross2Protocol.basicPortamentoFingeredSysEx(0, true): ('basic_portamento_fingered', 1),
        Kross2Protocol.basicPortamentoTimeSysEx(0, 88): ('basic_portamento_time', 88),
        Kross2Protocol.basicJsBendUpSysEx(0, 12): ('basic_js_bend_up', 12),
        Kross2Protocol.basicJsBendDownSysEx(0, -13): ('basic_js_bend_down', -13),
      };
      basicRxCases.forEach((raw, exp) {
        final ev = Kross2Protocol.parseHardwareEvent(raw);
        expect(ev?.type, exp.$1);
        expect(ev?.value, exp.$2);
      });

      // C. OSC1/OSC2 Tuning (03 00 06 00 / 03 00 16 00) & Multisample MS1..MS4 (03 00 03 00 / 03 00 13 00)
      expect(Kross2Protocol.oscOctaveSysEx(0, oscNumber: 1, octave: -1),
          Uint8List.fromList(bMsg(0x06, 0x00, [0x0F, 0x7F, 0x7F, 0x7F, 0x7F])));
      expect(Kross2Protocol.oscOctaveSysEx(0, oscNumber: 2, octave: 1),
          Uint8List.fromList(bMsg(0x16, 0x00, [0x00, 0x00, 0x00, 0x00, 0x01])));
      expect(Kross2Protocol.oscTransposeSysEx(0, oscNumber: 2, transpose: -5),
          Uint8List.fromList(bMsg(0x16, 0x01, [0x0F, 0x7F, 0x7F, 0x7F, 0x7B])));

      // MS1 (i=0) & MS4 (i=3) formula verification
      expect(Kross2Protocol.oscMsEnableSysEx(0, oscNumber: 1, msIndex: 0, enabled: true),
          Uint8List.fromList(bMsg(0x03, 0x00, [0, 0, 0, 0, 1])));
      expect(Kross2Protocol.oscMsBankSysEx(0, oscNumber: 2, msIndex: 3, bankIndex: 6),
          Uint8List.fromList(bMsg(0x13, 0x13, [0, 0, 0, 0, 6])));
      expect(Kross2Protocol.oscMsLevelSysEx(0, oscNumber: 1, msIndex: 1, level: 100),
          Uint8List.fromList(bMsg(0x03, 0x09, [0, 0, 0, 0, 100])));
      expect(Kross2Protocol.oscMsNumberSysEx(0, oscNumber: 2, msIndex: 2, msNumber: 495),
          Uint8List.fromList(bMsg(0x13, 0x0E, [0, 0, 0, 3, 111])));
      expect(Kross2Protocol.oscMsReverseSysEx(0, oscNumber: 1, msIndex: 3, reverse: true),
          Uint8List.fromList(bMsg(0x03, 0x17, [0, 0, 0, 0, 1])));
      expect(Kross2Protocol.oscMsBottomVelSysEx(0, oscNumber: 1, msIndex: 0, bottomVel: 32),
          Uint8List.fromList(bMsg(0x03, 0x18, [0, 0, 0, 0, 32])));
      expect(Kross2Protocol.oscMsCrossfadeSysEx(0, oscNumber: 2, msIndex: 3, xfade: 16),
          Uint8List.fromList(bMsg(0x13, 0x22, [0, 0, 0, 0, 16])));
      expect(Kross2Protocol.oscMsCurveSysEx(0, oscNumber: 1, msIndex: 2, curveIndex: 2),
          Uint8List.fromList(bMsg(0x03, 0x20, [0, 0, 0, 0, 2])));

      expect(Kross2Protocol.parseHardwareEvent(Kross2Protocol.oscOctaveSysEx(0, oscNumber: 1, octave: -1))?.type, 'osc1_octave');
      expect(Kross2Protocol.parseHardwareEvent(Kross2Protocol.oscOctaveSysEx(0, oscNumber: 2, octave: 1))?.value, 1);
      expect(Kross2Protocol.parseHardwareEvent(Kross2Protocol.oscTransposeSysEx(0, oscNumber: 2, transpose: -5))?.value, -5);
      expect(Kross2Protocol.parseHardwareEvent(Kross2Protocol.oscMsNumberSysEx(0, oscNumber: 2, msIndex: 2, msNumber: 495))?.type, 'osc2_ms2_number');
      expect(Kross2Protocol.parseHardwareEvent(Kross2Protocol.oscMsNumberSysEx(0, oscNumber: 2, msIndex: 2, msNumber: 495))?.value, 495);
      expect(Kross2Protocol.parseHardwareEvent(Kross2Protocol.oscMsBottomVelSysEx(0, oscNumber: 1, msIndex: 0, bottomVel: 32))?.type, 'osc1_ms0_bottom_vel');
      expect(Kross2Protocol.parseHardwareEvent(Kross2Protocol.oscMsCrossfadeSysEx(0, oscNumber: 2, msIndex: 3, xfade: 16))?.type, 'osc2_ms3_xfade');
      expect(Kross2Protocol.parseHardwareEvent(Kross2Protocol.oscMsCurveSysEx(0, oscNumber: 1, msIndex: 2, curveIndex: 2))?.type, 'osc1_ms2_curve');

      // Tempo 18-byte 5-byte-value 7-bit (02 00 06 00 00) & Tap Tempo (02 00 01 00 14)
      expect(
        Kross2Protocol.tempoChangeSysEx(0, 80.97),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x00, 0x3F, 0x21, 0xF7]),
      );
      expect(
        Kross2Protocol.tempoChangeSysEx(0, 107.00),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x00, 0x53, 0x4C, 0xF7]),
      );
      expect(
        Kross2Protocol.tempoChangeSysEx(0, 40.00),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1F, 0x20, 0xF7]),
      );
      expect(
        Kross2Protocol.tempoChangeSysEx(0, 300.00),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x01, 0x6A, 0x30, 0xF7]),
      );
      final tempoRx = Kross2Protocol.parseHardwareEvent(Kross2Protocol.tempoChangeSysEx(0, 125.75));
      expect(tempoRx?.type, 'tempo_cent_bpm');
      expect(tempoRx?.value, 12575);

      // Favorite ARP (08 00 00 00 0C) & Drum (08 00 00 00 0D)
      final favArpOn = Kross2Protocol.favoriteArpSwitchSysEx(0, true);
      expect(
        favArpOn,
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x08, 0x00, 0x00, 0x00, 0x0C, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(Kross2Protocol.parseHardwareEvent(favArpOn)?.type, 'arp');
      expect(Kross2Protocol.parseHardwareEvent(favArpOn)?.value, 1);

      final favDrumOn = Kross2Protocol.favoriteDrumSwitchSysEx(0, true);
      expect(
        favDrumOn,
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x08, 0x00, 0x00, 0x00, 0x0D, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(Kross2Protocol.parseHardwareEvent(favDrumOn)?.type, 'drum_track');
      expect(Kross2Protocol.parseHardwareEvent(favDrumOn)?.value, 1);

      final tapBytes = Kross2Protocol.tapTempoSysEx(0);
      expect(
        tapBytes,
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x01, 0x00, 0x14, 0x00, 0x00, 0x00, 0x00, 0x05, 0xF7]),
      );
      final tapRx = Kross2Protocol.parseHardwareEvent(tapBytes);
      expect(tapRx?.type, 'tap_tempo');
      expect(tapRx?.value, 5);
    });

    test('Kross2MidiStreamAssembler filters 0xF8 Clock interleaved inside SysEx', () {
      final asm = Kross2MidiStreamAssembler();
      final p1 = Uint8List.fromList([0xF0, 0x42, 0x30, 0xF8, 0x00, 0x01]);
      final p2 = Uint8List.fromList([0xFE, 0x49, 0x12, 0xF8, 0xF7]);
      expect(asm.feed(p1), isEmpty);
      final msgs = asm.feed(p2);
      expect(msgs.length, 1);
      expect(msgs.first, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x12, 0xF7]));
      expect(asm.clockTicksReceived, 2);
    });

    test('Tempo 0.01 BPM codec round-trips accurately across 40.00..300.00 BPM', () {
      for (final bpm in [40.00, 72.50, 120.00, 128.75, 300.00]) {
        final enc = Kross2Protocol.encodeTempoCentBpm(bpm);
        final dec = Kross2Protocol.decodeTempoCentBpm(enc[0], enc[1], enc[2]);
        expect(dec, closeTo(bpm, 0.001));
      }
    });

    test('noteNumberToName maps full C-1..G9 range', () {
      expect(Kross2Protocol.noteNumberToName(0), 'C-1');
      expect(Kross2Protocol.noteNumberToName(60), 'C4');
      expect(Kross2Protocol.noteNumberToName(127), 'G9');
    });

    test('KeyboardTrackConfig enforces Low <= Center <= High automatically', () {
      final kt = KeyboardTrackConfig(lowKey: 36, centerKey: 48, highKey: 60);
      kt.setLowKey(55); // Clamped to centerKey (48)
      expect(kt.lowKey, 48);
      kt.setCenterKey(70); // Clamped to highKey (60)
      expect(kt.centerKey, 60);
      kt.setHighKey(40); // Clamped to centerKey (60)
      expect(kt.highKey, 60);
      expect(KeyboardTrackConfig.formatRamp(-100), '-inf');
      expect(KeyboardTrackConfig.formatRamp(100), '+inf');
      expect(KeyboardTrackConfig.formatRamp(25), '+25');
    });

    test('unpackKorg7Bit decodes 7-bit packed bytes accurately', () {
      final packed = Uint8List.fromList([0x28, 0x20, 0x20, 0x20, 0x48, 0x00, 0x00, 0x15]);
      expect(
        Kross2Protocol.unpackKorg7Bit(packed),
        Uint8List.fromList([0x20, 0x20, 0x20, 0xC8, 0x00, 0x80, 0x15]),
      );
    });

    test('Kross2DiagnosticService circular buffer & decoder work cleanly', () {
      final diag = Kross2DiagnosticService.instance;
      diag.clearMidiLogs();
      diag.clearErrorLogs();

      diag.logMidiTx(Kross2Protocol.favoriteSelectSysEx(0, 0x12));
      diag.logMidiRx(Kross2Protocol.controlChange(0, 80, 127));
      diag.logError(source: 'UnitTest', error: Exception('Simulated MIDI error'));

      expect(diag.midiLogs.length, 2);
      expect(diag.midiLogs.first.summary, contains('CC#080'));
      expect(diag.midiLogs.last.summary, contains('favorite_select=18'));
      expect(diag.errorLogs.length, 1);
      expect(diag.hasUnreadAlert, isTrue);

      diag.clearUnreadAlert();
      expect(diag.hasUnreadAlert, isFalse);
      diag.clearMidiLogs();
      diag.clearErrorLogs();
    });

    test('Parameter Guide CC constants match Korg Kross 2 MIDI Implementation', () {
      expect(Kross2Protocol.ccCutoff, 74);
      expect(Kross2Protocol.ccResonance, 71);
      expect(Kross2Protocol.ccFilterEgInt, 79);
      expect(Kross2Protocol.ccDecay, 75);
      expect(Kross2Protocol.ccSustain, 70);
      expect(Kross2Protocol.ccRelease, 72);
      expect(Kross2Protocol.ccModWheelNeg, 2);
      expect(Kross2Protocol.ccRibbon, 16);
      expect(Kross2Protocol.ccSw1, 80);
      expect(Kross2Protocol.ccSw2, 81);
      expect(Kross2Protocol.ccPortamentoSw, 65);
      expect(Kross2Protocol.ccVolume, 7);
      expect(Kross2Protocol.ccExpression, 11);
      expect(Kross2Protocol.ccPan, 10);
      expect(Kross2Protocol.ccIfxAllOnOff, 92);
      expect(Kross2Protocol.ccMfxAllOnOff, 94);
      expect(Kross2Protocol.ccMfx1Send, 93);
      expect(Kross2Protocol.ccMfx2Send, 91);
    });

    test('OSC1 & OSC2 Multisample SysEx TX pairs and RX parsing (RomM, RomS, Expansion)', () {
      expect(
        Kross2Protocol.multisampleBanks,
        const ['RomM', 'RomS', 'KG1 M', 'KG1 S', 'KG2 M', 'KG4 M', 'KG4 S'],
      );

      // RomM index 0000 -> pure 0-based: 00 02 = 00 00 + 00 04 = 00 00
      final romM0 = Kross2Protocol.oscMsNumberPairSysEx(0, oscNumber: 1, msIndex: 0, bankIndex: 0, msNumber: 0);
      expect(romM0.length, 2);
      expect(
        romM0[0],
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x03, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );
      expect(
        romM0[1],
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x03, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );

      // RomM index 0495 -> linear 7-bit 03 6F + 00 00
      final romM495 = Kross2Protocol.oscMsNumberPairSysEx(0, oscNumber: 1, msIndex: 0, bankIndex: 0, msNumber: 495);
      expect(romM495.length, 2);
      expect(
        romM495[0],
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x03, 0x00, 0x02, 0x00, 0x00, 0x00, 0x03, 0x6F, 0xF7]),
      );
      expect(
        romM495[1],
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x03, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );

      // RomS index 005 (Brass Ens4) on OSC1 & OSC2
      final romS5Osc1 = Kross2Protocol.oscMsNumberPairSysEx(0, oscNumber: 1, msIndex: 0, bankIndex: 1, msNumber: 5);
      expect(
        romS5Osc1[0],
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x03, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x05, 0xF7]),
      );
      expect(
        romS5Osc1[1],
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x03, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );

      final romS6Osc2 = Kross2Protocol.oscMsNumberPairSysEx(0, oscNumber: 2, msIndex: 0, bankIndex: 1, msNumber: 6);
      expect(
        romS6Osc2[0],
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x13, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x06, 0xF7]),
      );

      // RX parsing: 0x02 maps to number, 0x04 maps to sub (does not clobber number)
      final evNum = Kross2Protocol.parseHardwareEvent(romS5Osc1[0]);
      final evSub = Kross2Protocol.parseHardwareEvent(romS5Osc1[1]);
      final evOsc2 = Kross2Protocol.parseHardwareEvent(romS6Osc2[0]);
      expect(evNum?.type, 'osc1_ms0_number');
      expect(evNum?.value, 5);
      expect(evSub?.type, 'osc1_ms0_sub');
      expect(evSub?.value, 0);
      expect(evOsc2?.type, 'osc2_ms0_number');
      expect(evOsc2?.value, 6);

      // Expansion bank TOC & RomS mapping verification
      final repo = VoiceDatabaseRepository();
      expect(repo.multisamplesForBank('RomS').first.name, 'KROSS Piano-mp');
      expect(repo.multisamplesForBank('RomS')[6].name, 'Str Ensemble 2');
      expect(repo.multisamplesForBank('KG1 M').first.name, 'A.Piano 1 mp -L');
      expect(repo.multisamplesForBank('KG1 M')[9].name, 'Piano Damper -R');
      expect(repo.multisamplesForBank('KG1 S').first.name, 'A.Piano 1 mp');
      expect(repo.multisamplesForBank('KG1 S')[4].name, 'Piano Damper');
      expect(repo.multisamplesForBank('KG2 M').first.name, 'E.P.-Mark I v1');
      expect(repo.multisamplesForBank('KG2 M')[15].name, 'E.P.-Mark V v8');
      expect(repo.multisamplesForBank('KG2 M')[31].name, 'E.P.-200A v8');
      expect(repo.multisamplesForBank('KG4 M').first.name, 'Kalimba 2');
      expect(repo.multisamplesForBank('KG4 M')[33].name, 'Industry Set');
      expect(repo.multisamplesForBank('KG4 S').first.name, 'Hype Saw');

      // OSC1 & OSC2 bank SysEx round-trip for exact hardware IDs (0x04, 0x05, 0x06, 0x0A, 0x0B)
      for (final b in [0x00, 0x01, 0x04, 0x05, 0x06, 0x0A, 0x0B]) {
        final tx1 = Kross2Protocol.oscMsBankSysEx(0, oscNumber: 1, msIndex: 0, bankIndex: b);
        final tx2 = Kross2Protocol.oscMsBankSysEx(0, oscNumber: 2, msIndex: 1, bankIndex: b);
        expect(Kross2Protocol.parseHardwareEvent(tx1)?.type, 'osc1_ms0_bank');
        expect(Kross2Protocol.parseHardwareEvent(tx1)?.value, b);
        expect(Kross2Protocol.parseHardwareEvent(tx2)?.type, 'osc2_ms1_bank');
        expect(Kross2Protocol.parseHardwareEvent(tx2)?.value, b);
      }
      expect(Kross2Protocol.multisampleBankNameForId(0x04), 'KG1 M');
      expect(Kross2Protocol.multisampleBankNameForId(0x05), 'KG1 S');
      expect(Kross2Protocol.multisampleBankNameForId(0x06), 'KG2 M');
      expect(Kross2Protocol.multisampleBankNameForId(0x0A), 'KG4 M');
      expect(Kross2Protocol.multisampleBankNameForId(0x0B), 'KG4 S');

      // Expansion bank init sequence (KG4 M = 0x0A): bank -> sub=0 -> number=0 -> reverse=0
      final initSeq = Kross2Protocol.oscMsBankInitSequenceSysEx(0, oscNumber: 1, msIndex: 0, bankId: 0x0A);
      expect(initSeq.length, 4);
      expect(initSeq[0][11], 0x01);
      expect(initSeq[0][16], 0x0A);
      expect(initSeq[1][11], 0x04);
      expect(initSeq[2][11], 0x02);
      expect(initSeq[3][11], 0x05);

      // Expansion bank number pair: 00 04 (sub=0) lalu 00 02 (number=N)
      final expPair = Kross2Protocol.oscMsNumberPairSysEx(0, oscNumber: 2, msIndex: 0, bankIndex: 0x0B, msNumber: 3);
      expect(expPair[0][9], 0x13);
      expect(expPair[0][11], 0x04);
      expect(expPair[1][11], 0x02);
      expect(expPair[1][16], 0x03);

      // Write Program prefix & User 0 slot 010 address (LSB 6, PC 10)
      expect(
        Kross2Protocol.writeProgramPrefixSysEx(0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );
      final user10 = Kross2Protocol.userProgramAddress(10);
      expect(user10.msb, 0);
      expect(user10.lsb, 6);
      expect(user10.pc, 10);

      // Master Velocity Split / Zone (OSC1 03 00 03 & OSC2 03 00 13, 0x23/0x24)
      final zBot1 = Kross2Protocol.oscMasterZoneBottomSysEx(0, oscNumber: 1, bottom: 1);
      final zTop2 = Kross2Protocol.oscMasterZoneTopSysEx(0, oscNumber: 2, top: 127);
      expect(zBot1, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x03, 0x00, 0x23, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]));
      expect(zTop2, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x13, 0x00, 0x24, 0x00, 0x00, 0x00, 0x00, 0x7F, 0xF7]));
      expect(Kross2Protocol.parseHardwareEvent(zBot1)?.type, 'osc1_zone_bottom');
      expect(Kross2Protocol.parseHardwareEvent(zTop2)?.type, 'osc2_zone_top');

      // OSC2 Program Pitch & Bend Range (03 00 16 00)
      final osc2Tr = Kross2Protocol.oscProgramTransposeSysEx(0, oscNumber: 2, semitones: 3);
      expect(Kross2Protocol.parseHardwareEvent(osc2Tr)?.type, 'osc2_program_transpose');
      expect(Kross2Protocol.parseHardwareEvent(osc2Tr)?.value, 3);
      final osc2Bend = Kross2Protocol.oscProgramJsBendDownSysEx(0, oscNumber: 2, semitones: -12);
      expect(Kross2Protocol.parseHardwareEvent(osc2Bend)?.type, 'osc2_js_bend_down');
      expect(Kross2Protocol.parseHardwareEvent(osc2Bend)?.value, -12);

      // Pitch EG (03 00 01 00) strictly separated from SW1/SW2 (02 00 01 00)
      final pegRel = Kross2Protocol.pitchEgParamSysEx(0, paramIndex: 0x06, value: 40);
      final pegRelLvl = Kross2Protocol.pitchEgParamSysEx(0, paramIndex: 0x07, value: -10);
      final pegLmodStart = Kross2Protocol.pitchEgParamSysEx(0, paramIndex: 0x09, value: 15);
      final pegLmodAtk = Kross2Protocol.pitchEgParamSysEx(0, paramIndex: 0x0A, value: 20);
      final pegLmodBrk = Kross2Protocol.pitchEgParamSysEx(0, paramIndex: 0x0B, value: -5);
      final pegAms = Kross2Protocol.pitchEgParamSysEx(0, paramIndex: 0x18, value: 1);
      expect(Kross2Protocol.parseHardwareEvent(pegRel)?.type, 'pitch_eg_rel_time');
      expect(Kross2Protocol.parseHardwareEvent(pegRel)?.value, 40);
      expect(Kross2Protocol.parseHardwareEvent(pegRelLvl)?.type, 'pitch_eg_rel_level');
      expect(Kross2Protocol.parseHardwareEvent(pegRelLvl)?.value, -10);
      expect(Kross2Protocol.parseHardwareEvent(pegLmodStart)?.type, 'pitch_eg_lmod_start');
      expect(Kross2Protocol.parseHardwareEvent(pegLmodAtk)?.type, 'pitch_eg_lmod_atk');
      expect(Kross2Protocol.parseHardwareEvent(pegLmodBrk)?.type, 'pitch_eg_lmod_brk');
      expect(Kross2Protocol.parseHardwareEvent(pegAms)?.type, 'pitch_eg_ams_source');
      expect(Kross2Protocol.parseHardwareEvent(pegAms)?.value, 1);

      // OSC1 & OSC2 Freq Ofs Hz (03 00 06/16 00 12) + Pitch Group (03 00 06 00 [03..18])
      final fq1 = Kross2Protocol.oscFreqOffsetSysEx(0, oscNumber: 1, freqOfsHz: 2.5);
      final fq2 = Kross2Protocol.oscFreqOffsetSysEx(0, oscNumber: 2, freqOfsHz: -1.5);
      expect(Kross2Protocol.parseHardwareEvent(fq1)?.type, 'osc1_freq_ofs');
      expect(Kross2Protocol.parseHardwareEvent(fq1)?.value, 25);
      expect(Kross2Protocol.parseHardwareEvent(fq2)?.type, 'osc2_freq_ofs');
      expect(Kross2Protocol.parseHardwareEvent(fq2)?.value, -15);

      final slope = Kross2Protocol.oscPitchGroupParamSysEx(0, paramIndex: 0x05, value: 10);
      final rib = Kross2Protocol.oscPitchGroupParamSysEx(0, paramIndex: 0x11, value: -3);
      final pEgAmsInt = Kross2Protocol.oscPitchGroupParamSysEx(0, paramIndex: 0x08, value: 150);
      final lfo1Jsy = Kross2Protocol.oscPitchGroupParamSysEx(0, paramIndex: 0x13, value: 200);
      final lfo2AmsInt = Kross2Protocol.oscPitchGroupParamSysEx(0, paramIndex: 0x18, value: -50);
      final portaMode = Kross2Protocol.oscPitchGroupParamSysEx(0, paramIndex: 0x0D, value: 1);
      expect(Kross2Protocol.parseHardwareEvent(slope)?.type, 'osc1_pitch_slope');
      expect(Kross2Protocol.parseHardwareEvent(rib)?.type, 'osc1_ribbon_cc16');
      expect(Kross2Protocol.parseHardwareEvent(pEgAmsInt)?.type, 'pitch_eg_mod_ams_int');
      expect(Kross2Protocol.parseHardwareEvent(lfo1Jsy)?.type, 'lfo1_jsy_int');
      expect(Kross2Protocol.parseHardwareEvent(lfo2AmsInt)?.type, 'lfo2_pitch_ams_int');
      expect(Kross2Protocol.parseHardwareEvent(portaMode)?.type, 'basic_portamento_mode');

      // AMS list order & Pitch EG Reset Int (03 00 01 00 19)
      expect(Kross2Catalog.amsSources.first, 'Off');
      expect(Kross2Catalog.amsSources[1], 'AMS Mixer1');
      expect(Kross2Catalog.amsSources[2], 'AMS Mixer2');
      expect(Kross2Catalog.amsSources[3], 'Pitch EG');
      expect(Kross2Catalog.amsSources[Kross2Catalog.amsSources.length - 2], 'MIDI: CC#88');
      expect(Kross2Catalog.amsSources.last, 'Tempo');
      final pegResetInt = Kross2Protocol.pitchEgParamSysEx(0, paramIndex: 0x19, value: 0);
      expect(pegResetInt, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x01, 0x00, 0x19, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]));
      expect(Kross2Protocol.parseHardwareEvent(pegResetInt)?.type, 'pitch_eg_reset_int');
      expect(Kross2Protocol.parseHardwareEvent(pegResetInt)?.value, 0);

      // Pitch EG Level Mod AMS2 (00 0C..0F) & Time AMS (00 10)
      final lmod2Ams = Kross2Protocol.pitchEgParamSysEx(0, paramIndex: 0x0C, value: 0);
      final lmod2Start = Kross2Protocol.pitchEgParamSysEx(0, paramIndex: 0x0D, value: 12);
      final lmod2Atk = Kross2Protocol.pitchEgParamSysEx(0, paramIndex: 0x0E, value: -15);
      final lmod2Brk = Kross2Protocol.pitchEgParamSysEx(0, paramIndex: 0x0F, value: 25);
      final tmodAms = Kross2Protocol.pitchEgParamSysEx(0, paramIndex: 0x10, value: 0);
      expect(lmod2Ams, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x01, 0x00, 0x0C, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]));
      expect(tmodAms, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x01, 0x00, 0x10, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]));
      expect(Kross2Protocol.parseHardwareEvent(lmod2Ams)?.type, 'pitch_eg_lmod2_ams');
      expect(Kross2Protocol.parseHardwareEvent(lmod2Start)?.type, 'pitch_eg_lmod2_start');
      expect(Kross2Protocol.parseHardwareEvent(lmod2Start)?.value, 12);
      expect(Kross2Protocol.parseHardwareEvent(lmod2Atk)?.type, 'pitch_eg_lmod2_atk');
      expect(Kross2Protocol.parseHardwareEvent(lmod2Atk)?.value, -15);
      expect(Kross2Protocol.parseHardwareEvent(lmod2Brk)?.type, 'pitch_eg_lmod2_brk');
      expect(Kross2Protocol.parseHardwareEvent(lmod2Brk)?.value, 25);
      expect(Kross2Protocol.parseHardwareEvent(tmodAms)?.type, 'pitch_eg_tmod_ams');

      // Kross2MenuMapper (Tab D. Filter: Main, Filter 1 & Filter 2)
      expect(Kross2MenuMapper.filterTopTabs.map((t) => t.label).toList(), const ['Main', 'Filter 1', 'Filter 2']);
      expect(Kross2MenuMapper.filterSubTabsFor(1), const ['Filter1', 'Filter1 Modulation', 'Filter1 LFO Mod.', 'Filter1 EG']);
      expect(Kross2MenuMapper.filterSubTabsFor(2), const ['Filter2', 'Filter2 Modulation', 'Filter2 LFO Mod.', 'Filter2 EG']);
      expect(Kross2MenuMapper.isFilterBEnabled('Single'), isFalse);
      expect(Kross2MenuMapper.isFilterBEnabled('24 dB (4-Pole)'), isFalse);
      expect(Kross2MenuMapper.isFilterBEnabled('Serial'), isTrue);
      expect(Kross2MenuMapper.isFilterBEnabled('Parallel'), isTrue);
      final f1Pkt = Kross2MenuMapper.filterParamSysEx(0, filterNumber: 1, paramIndex: 0x11, value: 76);
      final f2Pkt = Kross2MenuMapper.filterParamSysEx(0, filterNumber: 2, paramIndex: 0x11, value: 50);
      expect(f1Pkt[9], 0x02);
      expect(f2Pkt[9], 0x12);

      // Exact sniffed Filter Routing / Unit / KeyTrack / EG SysEx (TX & RX 18-byte + 17-byte)
      final fRouting = Kross2MenuMapper.filterRoutingSysEx(0, filterNumber: 1, routingIndex: 3);
      expect(fRouting, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x07, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x03, 0xF7]));
      expect(Kross2Protocol.parseHardwareEvent(fRouting)?.type, 'filter1_routing');
      expect(Kross2Protocol.parseHardwareEvent(fRouting)?.value, 3);

      final f1Cut = Kross2MenuMapper.filterUnitSysEx(0, filterNumber: 1, paramIndex: 0x06, value: 33);
      final f2Cut = Kross2MenuMapper.filterUnitSysEx(0, filterNumber: 2, paramIndex: 0x06, value: 33);
      expect(f1Cut, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x08, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x21, 0xF7]));
      expect(f2Cut, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x18, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x21, 0xF7]));
      expect(Kross2Protocol.parseHardwareEvent(f1Cut)?.type, 'filter1_a_cutoff');
      expect(Kross2Protocol.parseHardwareEvent(f2Cut)?.type, 'filter2_a_cutoff');

      final f1RampHighNeg = Kross2MenuMapper.filterKeyTrackSysEx(0, filterNumber: 1, paramIndex: 0x06, value: -23);
      expect(f1RampHighNeg, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x0B, 0x00, 0x06, 0x0F, 0x7F, 0x7F, 0x7F, 0x69, 0xF7]));
      expect(Kross2Protocol.parseHardwareEvent(f1RampHighNeg)?.type, 'filter1_kt_ramp_high');
      expect(Kross2Protocol.parseHardwareEvent(f1RampHighNeg)?.value, -23);

      final f1EgSus = Kross2MenuMapper.filterEgSysEx(0, filterNumber: 1, paramIndex: 0x06, value: 26);
      expect(f1EgSus, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x0A, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x1A, 0xF7]));
      expect(Kross2Protocol.parseHardwareEvent(f1EgSus)?.type, 'filter1_eg_sustain');
      expect(Kross2Protocol.parseHardwareEvent(f1EgSus)?.value, 26);

      // 17-byte (4-byte value) RX compatibility check
      final f1Cut17 = Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x08, 0x00, 0x06, 0x00, 0x00, 0x00, 0x21, 0xF7]);
      expect(Kross2Protocol.parseHardwareEvent(f1Cut17)?.type, 'filter1_a_cutoff');
      expect(Kross2Protocol.parseHardwareEvent(f1Cut17)?.value, 33);

      // Filter A & Filter B (OSC1 08/09, OSC2 18/19) Bypass, Out, AMS
      final f1Bypass = Kross2MenuMapper.filterUnitSysEx(0, filterNumber: 1, paramIndex: 0x01, value: 1);
      final f2Bypass = Kross2MenuMapper.filterUnitSysEx(0, filterNumber: 2, paramIndex: 0x01, value: 1);
      expect(f1Bypass, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x08, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]));
      expect(f2Bypass, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x18, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]));
      expect(Kross2Protocol.parseHardwareEvent(f1Bypass)?.type, 'filter1_a_bypass');
      expect(Kross2Protocol.parseHardwareEvent(f2Bypass)?.type, 'filter2_a_bypass');

      final f1BOut = Kross2MenuMapper.filterUnitSysEx(0, filterNumber: 1, isFilterB: true, paramIndex: 0x03, value: 99);
      final f2BOut = Kross2MenuMapper.filterUnitSysEx(0, filterNumber: 2, isFilterB: true, paramIndex: 0x03, value: 88);
      expect(f1BOut, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x09, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x63, 0xF7]));
      expect(f2BOut, Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x19, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x58, 0xF7]));
      expect(Kross2Protocol.parseHardwareEvent(f1BOut)?.type, 'filter1_b_out_level');
      expect(Kross2Protocol.parseHardwareEvent(f2BOut)?.type, 'filter2_b_out_level');

      for (final filterNum in [1, 2]) {
        for (final isB in [false, true]) {
          final fTag = 'filter${filterNum}_${isB ? 'b' : 'a'}';
          final checks = <int, String>{
            0x04: '${fTag}_out_ams',
            0x05: '${fTag}_out_ams_int',
            0x08: '${fTag}_res_ams',
            0x09: '${fTag}_res_ams_int',
            0x0B: '${fTag}_freq_ams1',
            0x0C: '${fTag}_freq_ams1_int',
            0x0D: '${fTag}_freq_ams2',
            0x0E: '${fTag}_freq_ams2_int',
          };
          for (final entry in checks.entries) {
            final pkt = Kross2MenuMapper.filterUnitSysEx(0, filterNumber: filterNum, isFilterB: isB, paramIndex: entry.key, value: 12);
            final ev = Kross2Protocol.parseHardwareEvent(pkt);
            expect(ev?.type, entry.value);
            expect(ev?.value, 12);
          }
        }
      }

      // Global AMS list official Kross 2 order
      expect(Kross2Catalog.amsSources.length, 47);
      expect(Kross2Catalog.amsSources[4], 'Filter EG');
      expect(Kross2Catalog.amsSources[8], 'Common LFO');
      expect(Kross2Catalog.amsSources[19], 'Mod Wheel:CC#01');
      expect(Kross2Catalog.amsSources[25], 'Knob Mod1:CC#17');
      expect(Kross2Catalog.amsSources[26], 'ValueSldr:CC#18');
      expect(Kross2Catalog.amsSources[46], 'Tempo');

      // Keyboard Track (0B/1B + 08/09/18/19 0A) & Filter EG Mod (07/17 01, 08/09/18/19 0F/10/17)
      for (final f in [1, 2]) {
        final ktCenter = Kross2MenuMapper.filterKeyTrackSysEx(0, filterNumber: f, paramIndex: 0x01, value: 60);
        expect(ktCenter[9], f == 2 ? 0x1B : 0x0B);
        expect(Kross2Protocol.parseHardwareEvent(ktCenter)?.type, 'filter${f}_kt_center');
        expect(Kross2Protocol.parseHardwareEvent(ktCenter)?.value, 60);

        final ktLowCtr = Kross2MenuMapper.filterKeyTrackSysEx(0, filterNumber: f, paramIndex: 0x04, value: -15);
        expect(Kross2Protocol.parseHardwareEvent(ktLowCtr)?.type, 'filter${f}_kt_ramp_low_ctr');
        expect(Kross2Protocol.parseHardwareEvent(ktLowCtr)?.value, -15);

        final ktCtrHigh = Kross2MenuMapper.filterKeyTrackSysEx(0, filterNumber: f, paramIndex: 0x05, value: 25);
        expect(Kross2Protocol.parseHardwareEvent(ktCtrHigh)?.type, 'filter${f}_kt_ramp_ctr_high');
        expect(Kross2Protocol.parseHardwareEvent(ktCtrHigh)?.value, 25);

        final ktIntA = Kross2MenuMapper.filterUnitSysEx(0, filterNumber: f, isFilterB: false, paramIndex: 0x0A, value: 40);
        final ktIntB = Kross2MenuMapper.filterUnitSysEx(0, filterNumber: f, isFilterB: true, paramIndex: 0x0A, value: -40);
        expect(Kross2Protocol.parseHardwareEvent(ktIntA)?.type, 'filter${f}_a_kt_int');
        expect(Kross2Protocol.parseHardwareEvent(ktIntB)?.type, 'filter${f}_b_kt_int');

        final egAms = Kross2MenuMapper.filterCommonSysEx(0, filterNumber: f, paramIndex: 0x01, value: 19);
        expect(egAms[9], f == 2 ? 0x17 : 0x07);
        expect(Kross2Protocol.parseHardwareEvent(egAms)?.type, 'filter${f}_eg_ams');
        expect(Kross2Protocol.parseHardwareEvent(egAms)?.value, 19);

        final egIntB = Kross2MenuMapper.filterUnitSysEx(0, filterNumber: f, isFilterB: true, paramIndex: 0x0F, value: 55);
        final egAmsIntB = Kross2MenuMapper.filterUnitSysEx(0, filterNumber: f, isFilterB: true, paramIndex: 0x17, value: -20);
        expect(Kross2Protocol.parseHardwareEvent(egIntB)?.type, 'filter${f}_b_eg_int');
        expect(Kross2Protocol.parseHardwareEvent(egAmsIntB)?.type, 'filter${f}_b_eg_ams_int');

        // LFO1, LFO2, Common LFO (07/17 02..04 and 08/09/18/19 11..1A)
        for (var slot = 0; slot < 3; slot++) {
          final prefix = ['lfo1', 'lfo2', 'clfo'][slot];
          final lfoAms = Kross2MenuMapper.filterCommonSysEx(0, filterNumber: f, paramIndex: 0x02 + slot, value: 26);
          expect(Kross2Protocol.parseHardwareEvent(lfoAms)?.type, 'filter${f}_${prefix}_ams');
          expect(Kross2Protocol.parseHardwareEvent(lfoAms)?.value, 26);

          for (final isB in [false, true]) {
            final ab = isB ? 'b' : 'a';
            final pInt = Kross2MenuMapper.filterUnitSysEx(0, filterNumber: f, isFilterB: isB, paramIndex: 0x11 + slot, value: 10);
            final pJsy = Kross2MenuMapper.filterUnitSysEx(0, filterNumber: f, isFilterB: isB, paramIndex: 0x14 + slot, value: 20);
            final pAmsInt = Kross2MenuMapper.filterUnitSysEx(0, filterNumber: f, isFilterB: isB, paramIndex: 0x18 + slot, value: 30);
            expect(Kross2Protocol.parseHardwareEvent(pInt)?.type, 'filter${f}_${ab}_${prefix}_int');
            expect(Kross2Protocol.parseHardwareEvent(pJsy)?.type, 'filter${f}_${ab}_${prefix}_jsy');
            expect(Kross2Protocol.parseHardwareEvent(pAmsInt)?.type, 'filter${f}_${ab}_${prefix}_ams_int');
          }
        }

        // Filter1 EG (03 00 0A 00) & Filter2 EG (03 00 1A 00) indices 00..21
        final egChecks = <int, (String, int)>{
          0x00: ('filter${f}_eg_start', -35),
          0x01: ('filter${f}_eg_atk_time', 14),
          0x02: ('filter${f}_eg_atk_level', 80),
          0x03: ('filter${f}_eg_dcy_time', 42),
          0x04: ('filter${f}_eg_brk_level', 20),
          0x05: ('filter${f}_eg_slp_time', 33),
          0x06: ('filter${f}_eg_sustain', 50),
          0x07: ('filter${f}_eg_rel_time', 64),
          0x08: ('filter${f}_eg_rel_level', -10),
          0x09: ('filter${f}_eg_lmod_ams', 15),
          0x0A: ('filter${f}_eg_lmod_start', 22),
          0x0B: ('filter${f}_eg_lmod_atk', -22),
          0x0C: ('filter${f}_eg_lmod_brk', 18),
          0x0D: ('filter${f}_eg_tmod1_ams', 19),
          0x0E: ('filter${f}_eg_tmod1_atk', 11),
          0x11: ('filter${f}_eg_tmod1_rel', -11),
          0x12: ('filter${f}_eg_tmod2_ams', 7),
          0x16: ('filter${f}_eg_tmod2_rel', 9),
          0x17: ('filter${f}_eg_tmod3_ams', 8),
          0x1B: ('filter${f}_eg_tmod3_rel', -9),
          0x1C: ('filter${f}_eg_reset_ams', 14),
          0x1D: ('filter${f}_eg_reset_threshold', -45),
          0x1E: ('filter${f}_eg_atk_curve', 3),
          0x1F: ('filter${f}_eg_dcy_curve', 4),
          0x20: ('filter${f}_eg_slp_curve', 5),
          0x21: ('filter${f}_eg_rel_curve', 6),
        };
        for (final entry in egChecks.entries) {
          final pkt = Kross2MenuMapper.filterEgSysEx(0, filterNumber: f, paramIndex: entry.key, value: entry.value.$2);
          expect(pkt[9], f == 2 ? 0x1A : 0x0A);
          final ev = Kross2Protocol.parseHardwareEvent(pkt);
          expect(ev?.type, entry.value.$1);
          expect(ev?.value, entry.value.$2);
        }
      }

      // AMP1 (0C/0D/0E/0F) & AMP2 (1C/1D/1E/1F) TX/RX 18-byte + 17-byte + negative 2's complement
      for (final a in [1, 2]) {
        final lvl = Kross2MenuMapper.ampModSysEx(0, ampNumber: a, paramIndex: 0x00, value: 127);
        expect(lvl[9], a == 2 ? 0x1C : 0x0C);
        expect(Kross2Protocol.parseHardwareEvent(lvl)?.type, 'amp${a}_level');
        expect(Kross2Protocol.parseHardwareEvent(lvl)?.value, 127);

        final lfo2AmsIntNeg = Kross2MenuMapper.ampModSysEx(0, ampNumber: a, paramIndex: 0x09, value: -1);
        expect(lfo2AmsIntNeg.sublist(12, 17), [0x0F, 0x7F, 0x7F, 0x7F, 0x7F]);
        expect(Kross2Protocol.parseHardwareEvent(lfo2AmsIntNeg)?.type, 'amp${a}_lfo2_ams_int');
        expect(Kross2Protocol.parseHardwareEvent(lfo2AmsIntNeg)?.value, -1);

        final pan = Kross2MenuMapper.ampPanSysEx(0, ampNumber: a, paramIndex: 0x00, value: 65);
        expect(pan[9], a == 2 ? 0x1F : 0x0F);
        expect(Kross2Protocol.parseHardwareEvent(pan)?.type, 'amp${a}_pan');
        expect(Kross2Protocol.parseHardwareEvent(pan)?.value, 65);

        final drumKit = Kross2MenuMapper.ampPanSysEx(0, ampNumber: a, paramIndex: 0x05, value: 1);
        expect(drumKit[9], a == 2 ? 0x1F : 0x0F);
        expect(Kross2Protocol.parseHardwareEvent(drumKit)?.type, 'amp${a}_use_drumkit');
        expect(Kross2Protocol.parseHardwareEvent(drumKit)?.value, 1);

        final ktLow = Kross2MenuMapper.ampKeyTrackSysEx(0, ampNumber: a, paramIndex: 0x00, value: 39);
        expect(ktLow[9], a == 2 ? 0x1E : 0x0E);
        expect(Kross2Protocol.parseHardwareEvent(ktLow)?.type, 'amp${a}_kt_low');
        expect(Kross2Protocol.parseHardwareEvent(ktLow)?.value, 39);

        final egDcy = Kross2MenuMapper.ampEgSysEx(0, ampNumber: a, paramIndex: 0x03, value: 44);
        final egAtkCrv = Kross2MenuMapper.ampEgSysEx(0, ampNumber: a, paramIndex: 0x1D, value: 2);
        final egResetThr = Kross2MenuMapper.ampEgSysEx(0, ampNumber: a, paramIndex: 0x1C, value: -99);
        expect(egDcy[9], a == 2 ? 0x1D : 0x0D);
        expect(Kross2Protocol.parseHardwareEvent(egDcy)?.type, 'amp${a}_eg_dcy_time');
        expect(Kross2Protocol.parseHardwareEvent(egAtkCrv)?.type, 'amp${a}_eg_atk_curve');
        expect(Kross2Protocol.parseHardwareEvent(egResetThr)?.type, 'amp${a}_eg_reset_threshold');
        expect(Kross2Protocol.parseHardwareEvent(egResetThr)?.value, -99);
      }

      // LFO (04=OSC1 LFO1, 05=OSC1 LFO2, 14=OSC2 LFO1, 15=OSC2 LFO2, 02=Common LFO)
      final lfoSlots = <int, (int, String)>{
        0: (0x04, 'osc1_lfo1'),
        1: (0x05, 'osc1_lfo2'),
        2: (0x14, 'osc2_lfo1'),
        3: (0x15, 'osc2_lfo2'),
      };
      for (final entry in lfoSlots.entries) {
        final slot = entry.key;
        final grpByte = entry.value.$1;
        final prefix = entry.value.$2;
        final freq = Kross2MenuMapper.lfoSysEx(0, lfoSlot: slot, paramIndex: 0x03, value: 51);
        final ams1Int = Kross2MenuMapper.lfoSysEx(0, lfoSlot: slot, paramIndex: 0x0C, value: -1);
        expect(freq[9], grpByte);
        expect(Kross2Protocol.parseHardwareEvent(freq)?.type, '${prefix}_frequency');
        expect(Kross2Protocol.parseHardwareEvent(freq)?.value, 51);
        expect(ams1Int.sublist(12, 17), [0x0F, 0x7F, 0x7F, 0x7F, 0x7F]);
        expect(Kross2Protocol.parseHardwareEvent(ams1Int)?.type, '${prefix}_fmod_ams1_int');
        expect(Kross2Protocol.parseHardwareEvent(ams1Int)?.value, -1);
      }
      final cResetAms = Kross2MenuMapper.lfoSysEx(0, lfoSlot: 4, paramIndex: 0x08, value: 19);
      final cTimes = Kross2MenuMapper.lfoSysEx(0, lfoSlot: 4, paramIndex: 0x0F, value: 3);
      expect(cResetAms[9], 0x02);
      expect(Kross2Protocol.parseHardwareEvent(cResetAms)?.type, 'common_lfo_reset_ams');
      expect(Kross2Protocol.parseHardwareEvent(cResetAms)?.value, 19);
      expect(Kross2Protocol.parseHardwareEvent(cTimes)?.type, 'common_lfo_times');
      expect(Kross2Protocol.parseHardwareEvent(cTimes)?.value, 3);
      expect(Kross2Catalog.lfoBaseNotes, const ['1/1', '1/2', '1/3', '1/4', '1/6', '1/8', '1/12', '1/16', '1/24', '1/32']);

      // Page G: AMS Mixer (10=OSC1 Mix1, 11=OSC1 Mix2, 20=OSC2 Mix1, 21=OSC2 Mix2) & Common Key Track (12/22)
      final mixerMap = <int, (int, String)>{
        0: (0x10, 'osc1_ams_mix1_'),
        1: (0x20, 'osc2_ams_mix1_'),
        2: (0x11, 'osc1_ams_mix2_'),
        3: (0x21, 'osc2_ams_mix2_'),
      };
      for (final entry in mixerMap.entries) {
        final slot = entry.key;
        final grpByte = entry.value.$1;
        final prefix = entry.value.$2;
        final mType = Kross2MenuMapper.amsMixerSysEx(0, mixerSlot: slot, paramIndex: 0x00, value: 5);
        final aSrc = Kross2MenuMapper.amsMixerSysEx(0, mixerSlot: slot, paramIndex: 0x01, value: 13);
        final offAmt = Kross2MenuMapper.amsMixerSysEx(0, mixerSlot: slot, paramIndex: 0x06, value: 129);
        final offNeg = Kross2MenuMapper.amsMixerSysEx(0, mixerSlot: slot, paramIndex: 0x05, value: -199);
        final smAtk = Kross2MenuMapper.amsMixerSysEx(0, mixerSlot: slot, paramIndex: 0x07, value: 10);
        final shpMode = Kross2MenuMapper.amsMixerSysEx(0, mixerSlot: slot, paramIndex: 0x0A, value: 1);
        final qSteps = Kross2MenuMapper.amsMixerSysEx(0, mixerSlot: slot, paramIndex: 0x0B, value: 16);
        final gateThr = Kross2MenuMapper.amsMixerSysEx(0, mixerSlot: slot, paramIndex: 0x0E, value: 59);
        final gateBelowMode = Kross2MenuMapper.amsMixerSysEx(0, mixerSlot: slot, paramIndex: 0x0F, value: 1);
        final gateAtAbvMode = Kross2MenuMapper.amsMixerSysEx(0, mixerSlot: slot, paramIndex: 0x11, value: 0);
        final gateBelowAms = Kross2MenuMapper.amsMixerSysEx(0, mixerSlot: slot, paramIndex: 0x13, value: 15);
        final gateAtAbvAms = Kross2MenuMapper.amsMixerSysEx(0, mixerSlot: slot, paramIndex: 0x14, value: 1);
        expect(mType[9], grpByte);
        expect(Kross2Protocol.parseHardwareEvent(mType)?.type, '${prefix}type');
        expect(Kross2Protocol.parseHardwareEvent(mType)?.value, 5);
        expect(Kross2Protocol.parseHardwareEvent(aSrc)?.type, '${prefix}a_src');
        expect(offAmt.sublist(12, 17), [0x00, 0x00, 0x00, 0x01, 0x01]);
        expect(Kross2Protocol.parseHardwareEvent(offAmt)?.type, '${prefix}offset_amt');
        expect(Kross2Protocol.parseHardwareEvent(offAmt)?.value, 129);
        expect(Kross2Protocol.parseHardwareEvent(offNeg)?.type, '${prefix}offset');
        expect(Kross2Protocol.parseHardwareEvent(offNeg)?.value, -199);
        expect(Kross2Protocol.parseHardwareEvent(smAtk)?.type, '${prefix}smooth_atk');
        expect(Kross2Protocol.parseHardwareEvent(shpMode)?.type, '${prefix}shape_mode');
        expect(Kross2Protocol.parseHardwareEvent(qSteps)?.type, '${prefix}quant_steps');
        expect(Kross2Protocol.parseHardwareEvent(qSteps)?.value, 16);
        expect(Kross2Protocol.parseHardwareEvent(gateThr)?.type, '${prefix}gate_thresh');
        expect(Kross2Protocol.parseHardwareEvent(gateBelowMode)?.type, '${prefix}gate_below_mode');
        expect(Kross2Protocol.parseHardwareEvent(gateBelowMode)?.value, 1);
        expect(Kross2Protocol.parseHardwareEvent(gateAtAbvMode)?.type, '${prefix}gate_atabv_mode');
        expect(Kross2Protocol.parseHardwareEvent(gateAtAbvMode)?.value, 0);
        expect(Kross2Protocol.parseHardwareEvent(gateBelowAms)?.type, '${prefix}gate_below_ams');
        expect(Kross2Protocol.parseHardwareEvent(gateAtAbvAms)?.type, '${prefix}gate_atabv_ams');
      }

      final kt1CtrHiNeg = Kross2MenuMapper.commonKeyTrackSysEx(0, ktNumber: 1, paramIndex: 0x05, value: -49);
      final kt2HiTop = Kross2MenuMapper.commonKeyTrackSysEx(0, ktNumber: 2, paramIndex: 0x06, value: 99);
      expect(kt1CtrHiNeg[9], 0x12);
      expect(kt1CtrHiNeg.sublist(12, 17), [0x0F, 0x7F, 0x7F, 0x7F, 0x4F]);
      expect(Kross2Protocol.parseHardwareEvent(kt1CtrHiNeg)?.type, 'ckeytrk1_ramp_ctr_high');
      expect(Kross2Protocol.parseHardwareEvent(kt1CtrHiNeg)?.value, -49);
      expect(kt2HiTop[9], 0x22);
      expect(Kross2Protocol.parseHardwareEvent(kt2HiTop)?.type, 'ckeytrk2_ramp_high');
      expect(Kross2Protocol.parseHardwareEvent(kt2HiTop)?.value, 99);
      expect(Kross2Catalog.amsMixerTypes, const ['A+B', 'Amt A+B', 'Offset', 'Smoothing', 'Shape', 'Quantize', 'Gate Control']);
    });
  });
}

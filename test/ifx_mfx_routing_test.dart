import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:kross2_controller/core/kross2/kross2_effects_catalog.dart';
import 'package:kross2_controller/core/kross2/kross2_menu_mapper.dart';
import 'package:kross2_controller/core/kross2/kross2_protocol.dart';
import 'package:kross2_controller/core/midi/kross2_midi_service.dart';
import 'package:kross2_controller/state/kross2_editor_state.dart';
import 'package:kross2_controller/ui/panels/fx_pages.dart';

void main() {
  group('Prog IFX & MFX Catalog, Schema & Double Size Validation', () {
    test('Effect categories and 135 IFX/MFX effects catalog match KROSS 2 specification', () {
      expect(Kross2Catalog.effectCategories, [
        'ALL',
        'Dynamics',
        'EQ/Filter',
        'Overdrive/Amp Sim',
        'Phaser/AutoPan/Tremolo',
        'Chorus/Flanger',
        'Pitch/Modulation',
        'Mono-Mono Delay',
        'Stereo/BPM Delay',
        'Reverb',
        'Double Size',
      ]);
      expect(Kross2Catalog.ifxMfxEffects.length, 135);
      expect(Kross2Catalog.effectById(0).displayLabel, '000: No Effect');
      expect(Kross2Catalog.effectById(1).displayLabel, 'S01: Stereo Compressor');
      expect(Kross2Catalog.effectById(2).displayLabel, 'S02: Red Comp');
      expect(Kross2Catalog.effectById(4).displayLabel, 'S04: Multiband Limiter');
      expect(Kross2Catalog.effectById(10).displayLabel, 'S10: Stereo Isolator');
      expect(Kross2Catalog.effectById(120).displayLabel, 'S120: Reverb - Gate');
      expect(Kross2Catalog.effectById(121).displayLabel, 'D00: Stereo Multiband Limiter');
      expect(Kross2Catalog.effectById(130).displayLabel, 'D09: Vocoder');
      expect(Kross2Catalog.effectById(131).displayLabel, 'D10: Rotary Speaker OD');
      expect(Kross2Catalog.effectById(134).displayLabel, 'D13: Early Reflections');
      expect(Kross2Catalog.effectById(1).verified, isTrue);
      expect(Kross2Catalog.effectById(4).verified, isTrue);
      expect(Kross2Catalog.effectById(6).verified, isTrue);
      expect(Kross2Catalog.effectById(105).verified, isTrue);

      // Exact 38-item Korg KROSS 2 DMod Source list (indices 0..37)
      expect(Kross2Catalog.dmodSources.length, 38);
      expect(Kross2Catalog.dmodSources[0], 'Off');
      expect(Kross2Catalog.dmodSources[1], 'Gate1');
      expect(Kross2Catalog.dmodSources[2], 'Gate1 + Damper');
      expect(Kross2Catalog.dmodSources[7], 'Exp.Velocity');
      expect(Kross2Catalog.dmodSources[13], 'FX1: CC#12');
      expect(Kross2Catalog.dmodSources[14], 'FX2: CC#13');
      expect(Kross2Catalog.dmodSources[16], 'Value Slider: CC#18');
      expect(Kross2Catalog.dmodSources[17], 'KnobM1: CC#17');
      expect(Kross2Catalog.dmodSources[25], 'Damper: CC#64');
      expect(Kross2Catalog.dmodSources[37], 'Tempo');

      // IFX5 & MFX2 must exclude Double Size from category and effect dropdowns
      final singleOnlyCats = Kross2Catalog.categoriesForSlot(allowDoubleSize: false);
      expect(singleOnlyCats.contains('Double Size'), isFalse);
      final singleOnlyFx = Kross2Catalog.effectsForCategory('ALL', allowDoubleSize: false);
      expect(singleOnlyFx.any((e) => e.isDoubleSize), isFalse);
      expect(singleOnlyFx.length, 121); // 000 + S01..S120
    });

    test('ProgFxRoutingSchema matches chain and Double Size rules', () {
      expect(ProgFxRoutingSchema.busSelectOptions, ['L/R', 'IFX1', 'IFX2', 'IFX3', 'IFX4', 'IFX5', 'Off']);
      expect(ProgFxRoutingSchema.fxCtrlBusOptions, ['Off', 'FC1', 'FC2']);
      expect(ProgFxRoutingSchema.ifxChainTo[1], [2, 3, 4, 5]);
      expect(ProgFxRoutingSchema.ifxChainTo[2], [3, 4, 5]);
      expect(ProgFxRoutingSchema.ifxChainTo[3], [4, 5]);
      expect(ProgFxRoutingSchema.ifxChainTo[4], [5]);
      expect(ProgFxRoutingSchema.ifxChainTo[5], isEmpty);
      expect(ProgFxRoutingSchema.canIfxUseDoubleSize(1), isTrue);
      expect(ProgFxRoutingSchema.canIfxUseDoubleSize(4), isTrue);
      expect(ProgFxRoutingSchema.canIfxUseDoubleSize(5), isFalse);
      expect(ProgFxRoutingSchema.mfx1DoubleSizeAllowed, isTrue);
      expect(ProgFxRoutingSchema.mfx2DoubleSizeAllowed, isFalse);
      expect(Kross2Protocol.ccIfxPan, 8);
    });

    test('S01 Stereo Compressor dynamic parameter schema contains all 14 parameters', () {
      final schema = Kross2EffectSchemas.schemaForEffectId(1);
      final labels = schema.map((p) => p['label']).toList();
      expect(labels, containsAll([
        'Envelope Select',
        'Sensitivity',
        'Attack',
        'EQ Trim',
        'Pre LEQ Fc',
        'Pre LEQ Gain [dB]',
        'Pre HEQ Fc',
        'Pre HEQ Gain [dB]',
        'Output Level',
        'Output Level Dmod Source',
        'Output Level Dmod Amount',
        'Wet/Dry',
        'Wet/Dry Dmod Source',
        'Wet/Dry Dmod Amount',
      ]));
      expect(Kross2EffectSchemas.formatWetDry(0), 'Dry');
      expect(Kross2EffectSchemas.formatWetDry(50), '50:50');
      expect(Kross2EffectSchemas.formatWetDry(100), 'Wet');
      expect(Kross2EffectSchemas.formatBipolarWetDry(-100), '-Wet');
      expect(Kross2EffectSchemas.formatBipolarWetDry(0), 'Dry');
      expect(Kross2EffectSchemas.formatBipolarWetDry(100), 'Wet');
      expect(Kross2EffectSchemas.formatFreqHz(250), '250 Hz');
      expect(Kross2EffectSchemas.formatFreqHz(2500), '2.50 kHz');
      expect(Kross2EffectSchemas.formatBpm(39), 'MIDI');
      expect(Kross2EffectSchemas.formatBpm(120), '120 BPM');
      // S04 Multiband Limiter official KROSS 2 Ratio scale (0..131 -> 1.0:1..50.0:1, inf:1)
      expect(Kross2EffectSchemas.formatRatio(0), '1.0:1');
      expect(Kross2EffectSchemas.formatRatio(30), '4.0:1');
      expect(Kross2EffectSchemas.formatRatio(90), '10.0:1');
      expect(Kross2EffectSchemas.formatRatio(91), '11.0:1');
      expect(Kross2EffectSchemas.formatRatio(130), '50.0:1');
      expect(Kross2EffectSchemas.formatRatio(131), 'inf:1');
      expect(Kross2EffectSchemas.formatSignedWithNegInf(-39, -39, 'dB'), '-Inf');
      expect(Kross2EffectSchemas.formatSignedWithNegInf(6, -39, 'dB'), '+6 dB');
      final s04Schema = Kross2EffectSchemas.schemaForEffectId(4);
      expect(s04Schema.first['key'], 'ratio');
      expect(s04Schema.first['type'], 'ratio');
      expect(s04Schema.first['min'], 0);
      expect(s04Schema.first['max'], 131);
      expect(Kross2EffectSchemas.formatPan(0), 'L000');
      expect(Kross2EffectSchemas.formatPan(64), 'C064');
      expect(Kross2EffectSchemas.formatPan(127), 'R127');
    });

    test('All 134 active effects (S01..S120, D00..D13) have valid official parameter schemas', () {
      expect(Kross2EffectSchemas.schemaForEffectId(0), isEmpty);
      var totalParams = 0;
      for (var id = 1; id < Kross2Catalog.ifxMfxEffects.length; id++) {
        final schema = Kross2EffectSchemas.schemaForEffectId(id);
        expect(schema, isNotEmpty, reason: 'Effect #$id (${Kross2Catalog.effectNameById(id)}) must have params');
        totalParams += schema.length;
        final keys = <String>{};
        for (final p in schema) {
          final key = p['key'] as String;
          expect(keys.add(key), isTrue, reason: 'Duplicate key $key in effect #$id');
          final type = p['type'] as String;
          if (type == 'enum') {
            final opts = p['options'] as List;
            expect(opts, isNotEmpty, reason: 'Empty enum options for $key in #$id');
          } else if (type == 'int' || type == 'double' || type == 'freq_hz' || type == 'bpm') {
            final min = (p['min'] as num).toDouble();
            final max = (p['max'] as num).toDouble();
            expect(min <= max, isTrue, reason: 'Invalid min/max for $key in #$id');
          }
        }
      }
      expect(totalParams, greaterThan(1900));
    });

    test('Exact sniffed 41:18B SysEx TX builders & RX parser for 16-1..18-1 FX', () {
      // 16-1 BUS (02 00 01 00): 03=BusSelect, 04=FXCtrlBus, 05=UseDrumKit
      expect(
        Kross2Protocol.progFxBusSelectSysEx(0, 0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x01, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.progFxCtrlBusSysEx(0, 1),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x01, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.progFxUseDrumKitSysEx(0, true),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x01, 0x00, 0x05, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );

      // 16-2 SEND: OSC1 (03 00 0F 00) & OSC2 (03 00 1F 00)
      expect(
        Kross2Protocol.progOscSend1SysEx(0, oscNumber: 1, value: 127),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x0F, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x7F, 0xF7]),
      );
      expect(
        Kross2Protocol.progOscSend2SysEx(0, oscNumber: 2, value: 127),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x03, 0x00, 0x1F, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x7F, 0xF7]),
      );

      // 16-3/4 IFX1..5 (02 00 0A 00)
      expect(
        Kross2Protocol.ifxEffectSelectSysEx(0, 0, 6),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0A, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x06, 0xF7]),
      );
      expect(
        Kross2Protocol.ifxOnOffSysEx(0, 0, true),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0A, 0x00, 0x05, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.ifxPanSysEx(0, 4, 65),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0A, 0x00, 0x0E, 0x00, 0x00, 0x00, 0x00, 0x41, 0xF7]),
      );
      expect(
        Kross2Protocol.ifxChainOnOffSysEx(0, 3, true),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0A, 0x00, 0x2B, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.ifxChainToSysEx(0, 2, 1), // IFX3 -> IFX5
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0A, 0x00, 0x2E, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );

      // 17-1 IFX1 S01 Stereo Comp (02 00 0B 00)
      expect(
        Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: 0x01, value: 51),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x33, 0xF7]),
      );
      expect(
        Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: 0x0C, value: 1), // Pre LEQ Fc
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0C, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );

      // 18-1 MFX1-2 Setup (02 00 10 00)
      expect(
        Kross2Protocol.mfxOnOffSysEx(0, 0, true),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x10, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.mfxOnOffSysEx(0, 1, true),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x10, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7]),
      );
      expect(
        Kross2Protocol.mfxChainLevelSysEx(0, 127),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x10, 0x00, 0x08, 0x00, 0x00, 0x00, 0x00, 0x7F, 0xF7]),
      );

      // RX round-trip into Kross2EditorState
      final midi = Kross2MidiService();
      final state = Kross2EditorState(midi);
      addTearDown(() {
        state.dispose();
        midi.dispose();
      });

      state.processIncomingMidiForTest(Kross2Protocol.progFxBusSelectSysEx(0, 3)); // IFX3
      expect(state.progBusSelect, 'IFX3');
      state.processIncomingMidiForTest(Kross2Protocol.progFxCtrlBusSysEx(0, 2)); // FC2
      expect(state.progFxCtrlBus, 'FC2');
      state.processIncomingMidiForTest(Kross2Protocol.progOscSend1SysEx(0, oscNumber: 1, value: 99));
      expect(state.osc1SendToMfx1, 99);
      state.processIncomingMidiForTest(Kross2Protocol.progOscSend2SysEx(0, oscNumber: 2, value: 88));
      expect(state.osc2SendToMfx2, 88);

      state.processIncomingMidiForTest(Kross2Protocol.ifxPanSysEx(0, 0, 100));
      expect(state.ifxSlots[0].pan, 100);
      state.processIncomingMidiForTest(Kross2Protocol.ifxChainToSysEx(0, 0, 2)); // IFX1 -> IFX4
      expect(state.ifxSlots[0].chainTo, 4);

      // IFX1 S01 Sensitivity=77 & Pre LEQ Gain=+2.5 dB (raw=5)
      state.processIncomingMidiForTest(Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: 0x01, value: 77));
      state.processIncomingMidiForTest(Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: 0x04, value: 5));
      final s01Params = state.fxParamsForSlot('IFX1', 1);
      expect(s01Params['sensitivity'], 77);
      expect(s01Params['pre_leq_gain_db'], 2.5);

      // MFX Chain On + Chain Level=111 + Return 2=42
      state.processIncomingMidiForTest(Kross2Protocol.mfxChainOnOffSysEx(0, true));
      state.processIncomingMidiForTest(Kross2Protocol.mfxChainLevelSysEx(0, 111));
      state.processIncomingMidiForTest(Kross2Protocol.mfxReturnSysEx(0, 1, 42));
      expect(state.mfxChainOn, isTrue);
      expect(state.mfxChainLevel, 111);
      expect(state.mfxSlots[1].returnLevel, 42);
    });

    test('State Double Size validation disables IFX+1 and MFX2 + Master FX Chain', () {
      final midi = Kross2MidiService();
      final state = Kross2EditorState(midi);
      addTearDown(() {
        state.dispose();
        midi.dispose();
      });

      // Selecting D09: Vocoder (130) on IFX1 disables IFX2
      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 130));
      expect(state.isIfxSlotDisabledByDoubleSize(1), isTrue);
      expect(state.ifxSlots[1].enabled, isFalse);
      expect(state.ifxSlots[1].chainNext, isFalse);

      // IFX5 rejects Double Size (D00 = 121)
      final prevIfx5 = state.ifxSlots[4].effectTypeId;
      state.updateIfx(4, state.ifxSlots[4].copyWith(effectTypeId: 121));
      expect(Kross2Catalog.isDoubleSizeEffect(state.ifxSlots[4].effectTypeId), isFalse);
      expect(state.ifxSlots[4].effectTypeId, prevIfx5);

      // MFX Chain enabled initially, then choosing Double Size on MFX1 disables MFX2 & Chain
      state.updateMfxChain(chainOn: true, chainLevel: 90);
      expect(state.mfxChainOn, isTrue);
      expect(state.mfxChainLevel, 90);

      state.updateMfx(0, state.mfxSlots[0].copyWith(effectTypeId: 121)); // D00
      expect(state.isMfx2DisabledByDoubleSize, isTrue);
      expect(state.mfxSlots[1].enabled, isFalse);
      expect(state.mfxChainOn, isFalse);

      // Use Drum Kit Setting only active in Drums oscillator mode or DRUM/SFX category
      state.updateProgFxBusSend(useDrumKitSetting: true);
      expect(state.progUseDrumKitSetting, isFalse);
      state.selectPatchDisplay(
        category: 'DRUM/SFX',
        subCategory: 'Drums',
        bankCode: 'E000',
        name: 'Rock Kit 1',
        mode: 'PROG',
        msb: 0,
        lsb: 4,
        pc: 0,
      );
      expect(state.oscMode, 'Drums');
      expect(state.isDrumsProgramActive, isTrue);
      state.updateProgFxBusSend(useDrumKitSetting: true);
      expect(state.progUseDrumKitSetting, isTrue);

      // Switching back to non-Drum category disables Drum Kit Setting
      state.selectPatchDisplay(
        category: 'PIANO',
        subCategory: 'Natural Piano',
        bankCode: 'A000',
        name: 'Grand Piano',
        mode: 'PROG',
        msb: 0,
        lsb: 0,
        pc: 0,
      );
      expect(state.isDrumsProgramActive, isFalse);
      expect(state.progUseDrumKitSetting, isFalse);

      // S64..S120 are blocked on IFX slots; MFX1 allows S01..S87 + D00..D13; MFX2 allows S01..S120 only
      expect(Kross2Catalog.isSupportedOnIfx(63), isTrue);
      expect(Kross2Catalog.isSupportedOnIfx(64), isFalse);
      expect(Kross2Catalog.isSupportedOnIfx(120), isFalse);
      expect(Kross2Catalog.isSupportedOnIfx(121), isTrue);
      expect(Kross2Catalog.isEffectAllowedForSlot('IFX1', 63), isTrue);
      expect(Kross2Catalog.isEffectAllowedForSlot('IFX1', 64), isFalse);
      expect(Kross2Catalog.isEffectAllowedForSlot('IFX1', 121), isTrue);
      expect(Kross2Catalog.isEffectAllowedForSlot('IFX5', 63), isTrue);
      expect(Kross2Catalog.isEffectAllowedForSlot('IFX5', 121), isFalse);

      expect(Kross2Catalog.isSupportedOnMfx1(0), isTrue);
      expect(Kross2Catalog.isSupportedOnMfx1(1), isTrue);
      expect(Kross2Catalog.isSupportedOnMfx1(87), isTrue);
      expect(Kross2Catalog.isSupportedOnMfx1(88), isFalse);
      expect(Kross2Catalog.isSupportedOnMfx1(120), isFalse);
      expect(Kross2Catalog.isSupportedOnMfx1(121), isTrue);
      expect(Kross2Catalog.isSupportedOnMfx1(134), isTrue);

      expect(Kross2Catalog.isSupportedOnMfx2(0), isTrue);
      expect(Kross2Catalog.isSupportedOnMfx2(1), isTrue);
      expect(Kross2Catalog.isSupportedOnMfx2(88), isTrue);
      expect(Kross2Catalog.isSupportedOnMfx2(120), isTrue);
      expect(Kross2Catalog.isSupportedOnMfx2(121), isFalse);
      expect(Kross2Catalog.isSupportedOnMfx2(134), isFalse);

      // Slot-aware categories exclude empty / forbidden categories
      final mfx1Cats = Kross2Catalog.categoriesForSlot(allowDoubleSize: true, slotName: 'MFX1');
      expect(mfx1Cats, contains('Double Size'));
      expect(mfx1Cats, contains('Pitch/Modulation'));
      expect(mfx1Cats, isNot(contains('Reverb')));
      expect(mfx1Cats, isNot(contains('Mono-Mono Delay')));
      final mfx2Cats = Kross2Catalog.categoriesForSlot(allowDoubleSize: false, slotName: 'MFX2');
      expect(mfx2Cats, contains('Reverb'));
      expect(mfx2Cats, isNot(contains('Double Size')));

      final prevIfx3 = state.ifxSlots[2].effectTypeId;
      state.updateIfx(2, state.ifxSlots[2].copyWith(effectTypeId: 64));
      expect(state.ifxSlots[2].effectTypeId, prevIfx3);

      // MFX1 accepts S64 & S87, rejects S88..S120
      state.updateMfx(0, state.mfxSlots[0].copyWith(effectTypeId: 64));
      expect(state.mfxSlots[0].effectTypeId, 64);
      state.updateMfx(0, state.mfxSlots[0].copyWith(effectTypeId: 87));
      expect(state.mfxSlots[0].effectTypeId, 87);
      state.updateMfx(0, state.mfxSlots[0].copyWith(effectTypeId: 88));
      expect(state.mfxSlots[0].effectTypeId, 87); // S88 ditolak di MFX1
      state.updateMfx(0, state.mfxSlots[0].copyWith(effectTypeId: 120));
      expect(state.mfxSlots[0].effectTypeId, 87); // S120 ditolak di MFX1
      // MFX2 accepts S120, rejects D00..D13
      state.updateMfx(1, state.mfxSlots[1].copyWith(effectTypeId: 120));
      expect(state.mfxSlots[1].effectTypeId, 120);
      state.updateMfx(1, state.mfxSlots[1].copyWith(effectTypeId: 121));
      expect(state.mfxSlots[1].effectTypeId, 120); // D00 ditolak di MFX2
      // Restore MFX1 to S64 for downstream assertions
      state.updateMfx(0, state.mfxSlots[0].copyWith(effectTypeId: 64));

      // Reset IFX1 back to Single Size so IFX2 is unlocked, then verify Pan/Send1/Send2 are strictly independent
      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 1));
      expect(state.isIfxSlotDisabledByDoubleSize(1), isFalse);
      state.updateIfx(1, state.ifxSlots[1].copyWith(pan: 100, send1: 77, send2: 88));
      expect(state.ifxSlots[1].pan, 100);
      expect(state.ifxSlots[1].send1, 77);
      expect(state.ifxSlots[1].send2, 88);
      expect(state.ifxSlots[0].pan, 64);
      expect(state.ifxSlots[2].pan, 64);
      expect(state.ifxSlots[3].pan, 64);
      expect(state.ifxSlots[4].pan, 64);
    });

    testWidgets('IfxPage and MfxPage render and sync On/Off with dynamic parameter renderer', (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final midi = Kross2MidiService();
      final state = Kross2EditorState(midi);
      addTearDown(() {
        state.dispose();
        midi.dispose();
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<Kross2EditorState>.value(
          value: state,
          child: const MaterialApp(
            home: Scaffold(body: IfxPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('IFX ROUTING'), findsOneWidget);
      expect(find.textContaining('BUS & SEND'), findsOneWidget);
      expect(find.textContaining('IFX SETUP & POST-IFX MIXER'), findsOneWidget);

      // Verify 2-column side-by-side layout on wide viewport (Left = IFX Routing, Right = Bus & Send)
      final routingTopLeft = tester.getTopLeft(find.textContaining('IFX ROUTING'));
      final busTopLeft = tester.getTopLeft(find.textContaining('BUS & SEND'));
      expect(busTopLeft.dx, greaterThan(routingTopLeft.dx));

      // Verify Chain=ON on IFX1 disables Pan knob visually, while IFX2 (Chain=OFF) stays enabled
      final ifx1PanIgnore = tester.widget<IgnorePointer>(
        find.ancestor(of: find.byKey(const ValueKey('ifx_pan_IFX1')), matching: find.byType(IgnorePointer)).first,
      );
      final ifx2PanIgnore = tester.widget<IgnorePointer>(
        find.ancestor(of: find.byKey(const ValueKey('ifx_pan_IFX2')), matching: find.byType(IgnorePointer)).first,
      );
      expect(ifx1PanIgnore.ignoring, isTrue);
      expect(ifx2PanIgnore.ignoring, isFalse);

      // Tap Effect Select on IFX1 -> opens Wide Grid Effect Picker modal (Browse Prog style)
      await tester.tap(find.text('Effect Select').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('SELECT EFFECT · IFX1'), findsOneWidget);
      expect(find.text('TUTUP'), findsOneWidget);
      await tester.tap(find.text('TUTUP'));
      await tester.pumpAndSettle();

      // Switch to Sub-Tab IFX1 (S01: Stereo Compressor) & verify 4-column grid layout
      state.setActiveSubTab(1, page: EditorPageId.ifx);
      await tester.pumpAndSettle();
      expect(find.text('Envelope Select'), findsOneWidget);
      expect(find.text('Pre LEQ Gain [dB]'), findsOneWidget);
      expect(find.text('Output Level Dmod Source'), findsOneWidget);
      expect(find.text('Wet/Dry Dmod Amount'), findsOneWidget);
      // In Pre EQ (5 items on 1280px width -> 4 columns), items 1..4 share row 1, item 5 wraps to row 2!
      final eqTrimY = tester.getTopLeft(find.text('EQ Trim')).dy;
      final preHeqFcY = tester.getTopLeft(find.text('Pre HEQ Fc')).dy;
      final preHeqGainY = tester.getTopLeft(find.text('Pre HEQ Gain [dB]')).dy;
      expect((eqTrimY - preHeqFcY).abs(), lessThan(4));
      expect(preHeqGainY, greaterThan(eqTrimY));

      // Verify two-way On/Off sync from IFX1 sub-tab back to state
      expect(state.ifxSlots[0].enabled, isTrue);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(state.ifxSlots[0].enabled, isFalse);

      // Render MfxPage (J1. MFX Setup)
      await tester.pumpWidget(
        ChangeNotifierProvider<Kross2EditorState>.value(
          value: state,
          child: const MaterialApp(
            home: Scaffold(body: MfxPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('MFX SETUP'), findsOneWidget);
      expect(find.text('Send 1 → MFX1'), findsOneWidget);
      expect(find.text('Send 2 → MFX2'), findsOneWidget);
      expect(find.text('Master FX Chain (MFX1 → MFX2)'), findsOneWidget);

      // Verify MFX1 Wide Effect Picker shows S87 & D00 and filters out S88..S120 (total 102: 000 + S01..S87 + D00..D13)
      await tester.tap(find.text('Effect Select').first);
      await tester.pumpAndSettle();
      expect(find.text('SELECT EFFECT · MFX1 (102)'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'S87');
      await tester.pumpAndSettle();
      expect(find.text('Phaser - Chorus/Flanger'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'S88');
      await tester.pumpAndSettle();
      expect(find.text('Grain Shifter'), findsNothing);
      await tester.enterText(find.byType(TextField), 'D00');
      await tester.pumpAndSettle();
      expect(find.text('Stereo Multiband Limiter'), findsOneWidget);
      await tester.tap(find.text('TUTUP'));
      await tester.pumpAndSettle();

      // Verify MFX2 Wide Effect Picker shows S120 and filters out Double Size D00..D13 (total 121: 000 + S01..S120)
      await tester.tap(find.text('Effect Select').last);
      await tester.pumpAndSettle();
      expect(find.text('SELECT EFFECT · MFX2 (121)'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'S120');
      await tester.pumpAndSettle();
      expect(find.text('Reverb - Gate'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'D00');
      await tester.pumpAndSettle();
      expect(find.text('Stereo Multiband Limiter'), findsNothing);
      await tester.tap(find.text('TUTUP'));
      await tester.pumpAndSettle();

      // Switch to Sub-Tab MFX1 & MFX2 and verify dynamic parameter renderer
      state.setActiveSubTab(1, page: EditorPageId.mfx);
      await tester.pumpAndSettle();
      expect(find.text('LFO Waveform'), findsOneWidget);
      expect(find.text('Wet/Dry'), findsOneWidget);

      // Verify S04: Multiband Limiter Ratio displays '4.0:1' (default raw 30) and 'inf:1' (raw 131)
      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 4));
      state.setActiveSubTab(1, page: EditorPageId.ifx);
      await tester.pumpWidget(
        ChangeNotifierProvider<Kross2EditorState>.value(
          value: state,
          child: const MaterialApp(
            home: Scaffold(body: IfxPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Ratio'), findsOneWidget);
      expect(find.text('4.0:1'), findsOneWidget);

      // RX Ratio raw=131 updates display to 'inf:1'
      state.processIncomingMidiForTest(
        Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: 0x00, value: 131),
      );
      await tester.pumpAndSettle();
      expect(find.text('inf:1'), findsOneWidget);

      // Tap DMod Source on S04 -> opens Wide Grid Selector with all 38 Korg DMod Sources
      final dmodBtn = find.text('Gain Adjust [dB] Dmod Source');
      await tester.ensureVisible(dmodBtn);
      await tester.pumpAndSettle();
      await tester.tap(dmodBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('DMOD SOURCE'), findsOneWidget);
      expect(find.text('Gate1 + Damper'), findsOneWidget);
      expect(find.text('FX1: CC#12'), findsOneWidget);
      await tester.tap(find.text('TUTUP'));
      await tester.pumpAndSettle();

      // Switch IFX1 to S03: Stereo Limiter -> verify ValueKey rebuild, 18 KORG params & verified (no unverified banner)
      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 3));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ifx_IFX1_3')), findsOneWidget);
      expect(find.textContaining('verified: false'), findsNothing);
      expect(find.text('Envelope Select'), findsOneWidget);
      expect(find.text('FX Control Trim'), findsOneWidget);
      expect(find.text('Side PEQ'), findsOneWidget);
      expect(find.text('Trigger Monitor'), findsOneWidget);
      expect(find.text('S.PEQ Fc'), findsOneWidget);
      expect(find.text('S.PEQ Gain'), findsOneWidget);
      expect(find.text('Sensitivity'), findsNothing); // Tidak pernah meminjam label S01

      // Switch IFX1 ke efek yang belum diverifikasi (S11: Stereo Wah/Auto Wah) -> tampil banner unverified & tombol Fallback Generik
      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 11));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ifx_IFX1_11')), findsOneWidget);
      expect(find.textContaining('verified: false'), findsOneWidget);

      // Toggle ke Fallback Generik -> menampilkan Param #0..#15 (unmapped)
      await tester.tap(find.text('Fallback Generik'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Mode Fallback Generik (unmapped)'), findsOneWidget);
      expect(find.text('Param #0'), findsOneWidget);
      expect(find.text('Param #15'), findsOneWidget);
      expect(find.text('FX Control Trim'), findsNothing);

      // Verifikasi S07 (Band1 90 Hz, Band2 1.00 kHz, Band3 2.00 kHz, Band4 5.00 kHz) & double-click reset slider
      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 7));
      await tester.pumpAndSettle();
      expect(find.text('Band1 Cutoff [Hz]'), findsOneWidget);
      expect(find.text('90 Hz'), findsOneWidget);
      expect(find.text('1.00 kHz'), findsOneWidget);
      expect(find.text('2.00 kHz'), findsOneWidget);
      expect(find.text('5.00 kHz'), findsOneWidget);
      expect(find.text('0.5'), findsNWidgets(4)); // Band1..4 Q default 0.5

      // Ubah Band1 Cutoff ke 50 (520 Hz), lalu double-klik fader -> otomatis reset ke default (raw 7 = 90 Hz)
      final s07Epoch = state.fxSlotEpoch('IFX1');
      state.updateFxParam(
        slotName: 'IFX1',
        isMfx: false,
        slotIndex: 0,
        effectTypeId: 7,
        key: 'band1_cutoff_hz',
        paramIndex: 0x05,
        value: 50,
        expectedEpoch: s07Epoch,
      );
      await tester.pumpAndSettle();
      expect(find.text('520 Hz'), findsOneWidget);
      final b1Card = find.byKey(ValueKey('IFX1_7_${s07Epoch}_band1_cutoff_hz'));
      final b1Slider = find.descendant(of: b1Card, matching: find.byType(Slider));
      await tester.tap(b1Slider);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(b1Slider);
      await tester.pumpAndSettle();
      expect(state.fxParamsForSlot('IFX1', 7)['band1_cutoff_hz'], 7);
      expect(find.text('90 Hz'), findsOneWidget);

      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 10));
      await tester.pumpAndSettle();
      expect(find.text('Low/Mid [Hz]'), findsOneWidget);
      expect(find.text('300 Hz'), findsOneWidget);
      expect(find.text('4000 Hz'), findsOneWidget);

      // Buka Select Effect wide picker -> 000: No Effect muncul di chip setelah 'Sembunyikan...' & grid mulai S01
      await tester.tap(find.text('S10: Stereo Isolator'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('wide_picker_quick_select_chip')), findsOneWidget);
      expect(find.text('000: No Effect'), findsOneWidget);
      expect(find.text('S01'), findsOneWidget);
      // Tap chip '000: No Effect' langsung memilih No Effect (id=0)
      await tester.tap(find.byKey(const ValueKey('wide_picker_quick_select_chip')));
      await tester.pumpAndSettle();
      expect(state.ifxSlots[0].effectTypeId, 0);
    });

    test('S01..S10 schemas are hardware-verified with exact sniffed SysEx indices & zero collisions', () {
      for (int id = 1; id <= 10; id++) {
        expect(Kross2Catalog.effectById(id).verified, isTrue, reason: 'Catalog S${id.toString().padLeft(2, '0')} verified');
        expect(Kross2EffectSchemas.isParamSchemaVerified(id), isTrue, reason: 'Schema S${id.toString().padLeft(2, '0')} verified');
        final sch = Kross2EffectSchemas.schemaForEffectId(id);
        expect(Kross2EffectSchemas.findDuplicateParamIndices(sch), isEmpty);
      }
      expect(Kross2EffectSchemas.isParamSchemaVerified(11), isFalse);

      // S03: Stereo Limiter (18 params, Envelope Select=0x00, FXCtrlTrim=0x11, Envelope Source=0x10)
      final s03 = Kross2EffectSchemas.schemaForEffectId(3);
      expect(s03.length, 18);
      expect(s03.every((p) => p['verified'] == true), isTrue);
      expect(
        s03.map((p) => p['paramIndex']).toList(),
        [0x00, 0x11, 0x10, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F],
      );

      // S05: Stereo Mastering Limiter (6 params)
      final s05 = Kross2EffectSchemas.schemaForEffectId(5);
      expect(s05.length, 6);
      expect(s05.map((p) => p['paramIndex']).toList(), [0x03, 0x04, 0x05, 0x00, 0x01, 0x02]);

      // S06: Stereo Gate (8 params, EnvSrc rawOffset = -1, Envelope rawOffset = +1 -> 1=L/R Mix)
      final s06 = Kross2EffectSchemas.schemaForEffectId(6);
      expect(s06.length, 8);
      expect(s06.first['rawOffset'], -1);
      expect(s06[2]['rawOffset'], 1);
      expect(s06.map((p) => p['paramIndex']).toList(), [0x0A, 0x0B, 0x00, 0x01, 0x02, 0x03, 0x04, 0x05]);

      // S07: Stereo Parametric 4EQ (20 params, 3 columns, stepped +10 Hz / +100 Hz ranges)
      final s07 = Kross2EffectSchemas.schemaForEffectId(7);
      expect(s07.length, 20);
      expect(Kross2EffectSchemas.maxColumnsForEffect(7), 3);
      expect(Kross2EffectSchemas.maxColumnsForEffect(9), 3);
      expect(Kross2EffectSchemas.maxColumnsForEffect(10), 3);
      expect(Kross2EffectSchemas.maxColumnsForEffect(1), 4);
      // Band 1: 20-1.00k (+10 Hz per step)
      expect(Kross2EffectSchemas.formatFreqIndex(0, minRaw: 0, maxRaw: 98, minHz: 20.0, maxHz: 1000.0, stepHz: 10.0), '20 Hz');
      expect(Kross2EffectSchemas.formatFreqIndex(1, minRaw: 0, maxRaw: 98, minHz: 20.0, maxHz: 1000.0, stepHz: 10.0), '30 Hz');
      expect(Kross2EffectSchemas.formatFreqIndex(7, minRaw: 0, maxRaw: 98, minHz: 20.0, maxHz: 1000.0, stepHz: 10.0), '90 Hz');
      expect(Kross2EffectSchemas.formatFreqIndex(98, minRaw: 0, maxRaw: 98, minHz: 20.0, maxHz: 1000.0, stepHz: 10.0), '1.00 kHz');
      // Band 2: 50-10.0k (+10 Hz per step: 50, 60, 70, ..., 980, 990, 1.00k, 1.01k, 1.02k, 1.03k, ..., 10.0k)
      expect(Kross2EffectSchemas.formatFreqIndex(0, minRaw: 0, maxRaw: 995, minHz: 50.0, maxHz: 10000.0, stepHz: 10.0), '50 Hz');
      expect(Kross2EffectSchemas.formatFreqIndex(1, minRaw: 0, maxRaw: 995, minHz: 50.0, maxHz: 10000.0, stepHz: 10.0), '60 Hz');
      expect(Kross2EffectSchemas.formatFreqIndex(94, minRaw: 0, maxRaw: 995, minHz: 50.0, maxHz: 10000.0, stepHz: 10.0), '990 Hz');
      expect(Kross2EffectSchemas.formatFreqIndex(95, minRaw: 0, maxRaw: 995, minHz: 50.0, maxHz: 10000.0, stepHz: 10.0), '1.00 kHz');
      expect(Kross2EffectSchemas.formatFreqIndex(96, minRaw: 0, maxRaw: 995, minHz: 50.0, maxHz: 10000.0, stepHz: 10.0), '1.01 kHz');
      expect(Kross2EffectSchemas.formatFreqIndex(98, minRaw: 0, maxRaw: 995, minHz: 50.0, maxHz: 10000.0, stepHz: 10.0), '1.03 kHz');
      expect(Kross2EffectSchemas.formatFreqIndex(995, minRaw: 0, maxRaw: 995, minHz: 50.0, maxHz: 10000.0, stepHz: 10.0), '10.0 kHz');
      // Band 3: 300-10.0k (+100 Hz per step: 300, 400, 500, ..., 1.00k, 1.10k, 1.20k, ..., 10.0k; SysEx 0x00..0x61)
      expect(Kross2EffectSchemas.formatFreqIndex(0, minRaw: 0, maxRaw: 97, minHz: 300.0, maxHz: 10000.0, stepHz: 100.0), '300 Hz');
      expect(Kross2EffectSchemas.formatFreqIndex(1, minRaw: 0, maxRaw: 97, minHz: 300.0, maxHz: 10000.0, stepHz: 100.0), '400 Hz');
      expect(Kross2EffectSchemas.formatFreqIndex(7, minRaw: 0, maxRaw: 97, minHz: 300.0, maxHz: 10000.0, stepHz: 100.0), '1.00 kHz');
      expect(Kross2EffectSchemas.formatFreqIndex(8, minRaw: 0, maxRaw: 97, minHz: 300.0, maxHz: 10000.0, stepHz: 100.0), '1.10 kHz');
      expect(Kross2EffectSchemas.formatFreqIndex(9, minRaw: 0, maxRaw: 97, minHz: 300.0, maxHz: 10000.0, stepHz: 100.0), '1.20 kHz');
      expect(Kross2EffectSchemas.formatFreqIndex(0x61, minRaw: 0, maxRaw: 97, minHz: 300.0, maxHz: 10000.0, stepHz: 100.0), '10.0 kHz');
      // Band 4: 500-20.0k (+100 Hz per step: 500, 600, ..., 1.00k, 1.10k, ..., 20.0k; SysEx 0x00 0x00..0x01 0x43 = 195)
      expect(Kross2EffectSchemas.formatFreqIndex(0, minRaw: 0, maxRaw: 195, minHz: 500.0, maxHz: 20000.0, stepHz: 100.0), '500 Hz');
      expect(Kross2EffectSchemas.formatFreqIndex(1, minRaw: 0, maxRaw: 195, minHz: 500.0, maxHz: 20000.0, stepHz: 100.0), '600 Hz');
      expect(Kross2EffectSchemas.formatFreqIndex(5, minRaw: 0, maxRaw: 195, minHz: 500.0, maxHz: 20000.0, stepHz: 100.0), '1.00 kHz');
      expect(Kross2EffectSchemas.formatFreqIndex(6, minRaw: 0, maxRaw: 195, minHz: 500.0, maxHz: 20000.0, stepHz: 100.0), '1.10 kHz');
      expect(Kross2EffectSchemas.formatFreqIndex(195, minRaw: 0, maxRaw: 195, minHz: 500.0, maxHz: 20000.0, stepHz: 100.0), '20.0 kHz');
      // Band 1..4 Q: 0.5..10.0 (+0.1 step, rawBase: 0.5 -> SysEx 0x00..0x5F)
      for (final qKey in const ['band1_q', 'band2_q', 'band3_q', 'band4_q']) {
        final qSpec = s07.firstWhere((p) => p['key'] == qKey);
        expect(qSpec['min'], 0.5);
        expect(qSpec['max'], 10.0);
        expect(qSpec['step'], 0.1);
        expect(qSpec['rawBase'], 0.5);
        expect(qSpec['default'], 0.5);
      }
      expect(
        s07.map((p) => p['paramIndex']).toList(),
        [0x05, 0x06, 0x07, 0x08, 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F, 0x10, 0x00, 0x01, 0x02, 0x03, 0x04, 0x11, 0x12, 0x13],
      );

      // S09: Stereo Exciter (14 params, 0x00..0x05 & 0x0B..0x12)
      final s09 = Kross2EffectSchemas.schemaForEffectId(9);
      expect(s09.length, 14);
      expect(
        s09.map((p) => p['paramIndex']).toList(),
        [0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x0B, 0x11, 0x12, 0x0C, 0x0D, 0x0E, 0x0F, 0x10],
      );

      // S10: Stereo Isolator (15 params, exact 0x00..0x0E & discrete Low/Mid & Mid/High crossover options)
      final s10 = Kross2EffectSchemas.schemaForEffectId(10);
      expect(s10.length, 15);
      expect(s10[10]['options'], ['100 Hz', '200 Hz', '300 Hz', '400 Hz', '500 Hz']);
      expect(s10[11]['options'], ['2000 Hz', '3000 Hz', '4000 Hz', '5000 Hz', '6000 Hz']);
      expect(
        s10.map((p) => p['paramIndex']).toList(),
        [0x06, 0x07, 0x08, 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x03, 0x04, 0x05, 0x00, 0x01, 0x02],
      );

      // Generic Fallback schema (unmapped Param #0..#15)
      final fallback = Kross2EffectSchemas.genericFallbackSchema(11);
      expect(fallback.length, 16);
      expect(fallback.first['label'], 'Param #0');
      expect(fallback.last['label'], 'Param #15');
      expect(fallback.every((p) => p['unmapped'] == true && p['verified'] == false), isTrue);
    });

    test('Real-time RX & TX SysEx (41:18B) syncs exact sniffed hardware packets for S03, S05, S06, S07, S09, and S10', () {
      final midi = Kross2MidiService();
      final state = Kross2EditorState(midi);
      addTearDown(() {
        state.dispose();
        midi.dispose();
      });

      // --- 1. S03: Stereo Limiter RX (Envelope Select=0x00, Envelope Source=0x10, FXCtrlTrim=0x11) ---
      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 3));
      // Envelope Select (Index 0x00) = 1
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      ));
      // Envelope Source (Index 0x10) = 0
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x10, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7],
      ));
      // FX Control Trim (Index 0x11) = 100 (0x64)
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x11, 0x00, 0x00, 0x00, 0x00, 0x64, 0xF7],
      ));
      // Ratio (Index 0x01) = 101, Threshold (Index 0x02) = -26, Attack (0x03) = 21, Release (0x04) = 51, Gain (0x05) = 6
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x65, 0xF7],
      ));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x02, 0x0F, 0x7F, 0x7F, 0x7F, 0x66, 0xF7],
      ));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x15, 0xF7],
      ));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x33, 0xF7],
      ));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x05, 0x00, 0x00, 0x00, 0x00, 0x06, 0xF7],
      ));
      // S.PEQ Fc (0x0A) = 5, Q (0x0B) = 46 (4.6), S.PEQ Gain (0x0C) = 1 (+0.5 dB), Wet/Dry (0x0D) = 100
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0A, 0x00, 0x00, 0x00, 0x00, 0x05, 0xF7],
      ));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x2E, 0xF7],
      ));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0C, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      ));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0D, 0x00, 0x00, 0x00, 0x00, 0x64, 0xF7],
      ));

      final s03 = state.fxParamsForSlot('IFX1', 3);
      expect(s03['envelope_select'], 1);
      expect(s03['envelope_source'], 0);
      expect(s03['fx_control_trim'], 100);
      expect(s03['ratio'], 101);
      expect(s03['threshold'], -26);
      expect(s03['attack'], 21);
      expect(s03['release'], 51);
      expect(s03['gain'], 6);
      expect(s03['s_peq_fc'], 5);
      expect(s03['q'], closeTo(4.6, 0.01));
      expect(s03['s_peq_gain'], closeTo(0.5, 0.01));
      expect(s03['wet_dry'], 100);

      // --- 2. S05: Stereo Mastering Limiter RX ---
      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 5));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7],
      ));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7],
      ));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x05, 0x00, 0x00, 0x00, 0x00, 0x15, 0xF7],
      ));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x5C, 0xF7],
      ));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      ));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x02, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      ));

      final s05 = state.fxParamsForSlot('IFX1', 5);
      expect(s05['threshold_db'], 0.0);
      expect(s05['out_ceiling_db'], 0.0);
      expect(s05['release_ms'], 21.0);
      expect(s05['wet_dry'], 92);
      expect(s05['wet_dry_dmod_source'], 'Gate1');
      expect(s05['wet_dry_dmod_amount'], 1);

      // --- 3. S06: Stereo Gate RX (EnvSrc rawOffset = -1: -1 -> Dmod [0]; Envelope rawOffset = +1: 1 -> L/R Mix [0]) ---
      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 6));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0A, 0x0F, 0x7F, 0x7F, 0x7F, 0x7F, 0xF7],
      )); // Envelope Source = -1 -> option 0 ('Dmod')
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      )); // Envelope = 1 -> option 0 ('L/R Mix')
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x25, 0xF7],
      )); // Envelope Dmod Source = 37 ('Tempo')

      final s06 = state.fxParamsForSlot('IFX1', 6);
      expect(s06['envelope_source'], 0); // 'Dmod'
      expect(s06['envelope'], 0); // 'L/R Mix' (SysEx 0x01)
      expect(s06['envelope_dmod_source'], 'Tempo');

      // --- 4. S07: Stereo Parametric 4EQ RX ---
      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 7));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x22, 0xF7],
      )); // Trim = 34
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x0B, 0xF7],
      )); // Band2 Dyn Gain Src = 11
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x05, 0x00, 0x00, 0x00, 0x00, 0x07, 0xF7],
      )); // Band1 Cutoff = 7
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x06, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7],
      )); // Band1 Q = 0x00 -> 0.5
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x09, 0x00, 0x00, 0x00, 0x00, 0x5F, 0xF7],
      )); // Band2 Q = 0x5F -> 10.0
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0C, 0x00, 0x00, 0x00, 0x00, 0x06, 0xF7],
      )); // Band3 Q = 0x06 -> 1.1
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x61, 0xF7],
      )); // Band3 Cutoff = 0x61 (97 -> 10.0 kHz)
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0E, 0x00, 0x00, 0x00, 0x01, 0x43, 0xF7],
      )); // Band4 Cutoff = 0x01 0x43 (195 -> 20.0 kHz)
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0F, 0x00, 0x00, 0x00, 0x00, 0x5F, 0xF7],
      )); // Band4 Q = 0x5F -> 10.0
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x07, 0x00, 0x00, 0x00, 0x00, 0x1B, 0xF7],
      )); // Band1 Gain = 27 * 0.5 = 13.5 dB
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x11, 0x00, 0x00, 0x00, 0x00, 0x63, 0xF7],
      )); // Wet/Dry = 99
      final s07 = state.fxParamsForSlot('IFX1', 7);
      expect(s07['trim'], 34);
      expect(s07['band2_dynamic_gain_source'], Kross2Catalog.dmodSources[11]);
      expect(s07['band1_cutoff_hz'], 7);
      expect(s07['band3_cutoff_hz'], 97);
      expect(s07['band4_cutoff_hz'], 195);
      expect(s07['band1_q'], closeTo(0.5, 0.001));
      expect(s07['band2_q'], closeTo(10.0, 0.001));
      expect(s07['band3_q'], closeTo(1.1, 0.001));
      expect(s07['band4_q'], closeTo(10.0, 0.001));
      expect(s07['band1_gain_db'], closeTo(13.5, 0.01));
      expect(s07['wet_dry'], 99);

      // Verifikasi TX encoding S07 Band3 Cutoff (0x00..0x61), Band4 Cutoff (0x00..0x01 0x43) & Band1..4 Q (0x00..0x5F)
      expect(
        Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: 0x0B, value: 0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: 0x0B, value: 97),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x61, 0xF7]),
      );
      expect(
        Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: 0x0E, value: 0),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0E, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
      );
      expect(
        Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: 0x0E, value: 195),
        Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0E, 0x00, 0x00, 0x00, 0x01, 0x43, 0xF7]),
      );
      for (final qIdx in const [0x06, 0x09, 0x0C, 0x0F]) {
        expect(
          Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: qIdx, value: ((0.5 - 0.5) / 0.1).round()),
          Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, qIdx, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7]),
        );
        expect(
          Kross2Protocol.fxSlotParamSysEx(0, isMfx: false, slotIndex: 0, paramIndex: qIdx, value: ((10.0 - 0.5) / 0.1).round()),
          Uint8List.fromList([0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, qIdx, 0x00, 0x00, 0x00, 0x00, 0x5F, 0xF7]),
        );
      }

      // --- 5. S09: Stereo Exciter RX ---
      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 9));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x61, 0xF7],
      )); // EQ Trim = 97
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0C, 0x00, 0x00, 0x00, 0x00, 0x08, 0xF7],
      )); // Low EQ Gain = 4.0 dB
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x12, 0x00, 0x00, 0x00, 0x00, 0x01, 0xF7],
      )); // High EQ Frequency = 1 ('Mid-High')
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0E, 0x00, 0x00, 0x00, 0x00, 0x64, 0xF7],
      )); // Wet/Dry = 100
      final s09 = state.fxParamsForSlot('IFX1', 9);
      expect(s09['eq_trim'], 97);
      expect(s09['low_eq_gain_db'], closeTo(4.0, 0.01));
      expect(s09['high_eq_frequency'], 1);
      expect(s09['wet_dry'], 100);

      // --- 6. S10: Stereo Isolator RX ---
      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 10));
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xF7],
      )); // Wet/Dry = 0
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x15, 0xF7],
      )); // Wet/Dry Dmod Source = 21
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x02, 0x0F, 0x7F, 0x7F, 0x7F, 0x70, 0xF7],
      )); // Wet/Dry Dmod Amount = -16
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x03, 0x00, 0x00, 0x00, 0x00, 0x53, 0xF7],
      )); // Trim = 83
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x02, 0xF7],
      )); // Low/Mid = 2
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x06, 0x0F, 0x7F, 0x7F, 0x7F, 0x7F, 0xF7],
      )); // Low Gain = -1
      state.processIncomingMidiForTest(Uint8List.fromList(
        [0xF0, 0x42, 0x30, 0x00, 0x01, 0x49, 0x41, 0x02, 0x00, 0x0B, 0x00, 0x0C, 0x0F, 0x7F, 0x7F, 0x7F, 0x7F, 0xF7],
      )); // High Gain = -1
      final s10 = state.fxParamsForSlot('IFX1', 10);
      expect(s10['wet_dry'], 0);
      expect(s10['wet_dry_dmod_source'], Kross2Catalog.dmodSources[21]);
      expect(s10['wet_dry_dmod_amount'], -16);
      expect(s10['trim'], 83);
      expect(s10['low_mid_hz'], 2);
      expect(s10['low_gain_db'], -1);
      expect(s10['high_gain_db'], -1);
    });

    test('Safe Effect Type switch resets slot state, bumps epoch, and rejects stale/cross-effect updates', () {
      final midi = Kross2MidiService();
      final state = Kross2EditorState(midi);
      addTearDown(() {
        state.dispose();
        midi.dispose();
      });

      // IFX1 default = S01 (effectTypeId: 1)
      expect(state.ifxSlots[0].effectTypeId, 1);
      final s01Epoch = state.fxSlotEpoch('IFX1');
      state.updateFxParam(
        slotName: 'IFX1',
        isMfx: false,
        slotIndex: 0,
        effectTypeId: 1,
        key: 'sensitivity',
        paramIndex: 1,
        value: 99,
        expectedEpoch: s01Epoch,
      );
      expect(state.fxParamsForSlot('IFX1', 1)['sensitivity'], 99);

      // Ganti ke S03: Stereo Limiter (effectTypeId: 3)
      state.updateIfx(0, state.ifxSlots[0].copyWith(effectTypeId: 3));
      final s03Epoch = state.fxSlotEpoch('IFX1');
      expect(s03Epoch, greaterThan(s01Epoch));

      final s03Map = state.fxParamsForSlot('IFX1', 3);
      expect(s03Map.containsKey('sensitivity'), isFalse); // Key S01 tidak terbawa
      expect(s03Map['attack'], 50); // Default milik S03

      // Tolak update dengan effectTypeId lama (S01) atau epoch lama
      state.updateFxParam(
        slotName: 'IFX1',
        isMfx: false,
        slotIndex: 0,
        effectTypeId: 1,
        key: 'attack',
        paramIndex: 2,
        value: 88,
        expectedEpoch: s01Epoch,
      );
      state.updateFxParam(
        slotName: 'IFX1',
        isMfx: false,
        slotIndex: 0,
        effectTypeId: 3,
        key: 'attack',
        paramIndex: 0x03,
        value: 77,
        expectedEpoch: s01Epoch, // epoch usang
      );
      state.updateFxParam(
        slotName: 'IFX1',
        isMfx: false,
        slotIndex: 0,
        effectTypeId: 3,
        key: 'sensitivity', // key asing milik S01
        paramIndex: 1,
        value: 55,
        expectedEpoch: s03Epoch,
      );
      expect(state.fxParamsForSlot('IFX1', 3)['attack'], 50);
      expect(state.fxParamsForSlot('IFX1', 3).containsKey('sensitivity'), isFalse);

      // Update valid dengan effectTypeId=3 dan s03Epoch diterima (Index 0x03 untuk Attack S03)
      state.updateFxParam(
        slotName: 'IFX1',
        isMfx: false,
        slotIndex: 0,
        effectTypeId: 3,
        key: 'attack',
        paramIndex: 0x03,
        value: 42,
        expectedEpoch: s03Epoch,
      );
      expect(state.fxParamsForSlot('IFX1', 3)['attack'], 42);
    });
  });
}

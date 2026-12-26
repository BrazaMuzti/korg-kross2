import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/kross2/kross2_protocol.dart';
import '../core/kross2/kross2_sysex_parser.dart';
import '../core/kross2/virtual_sst_controller.dart';
import '../core/midi/kross2_midi_service.dart';
import '../data/models/voice_models.dart';

/// State utama aplikasi panggung (Stage & Worship) & Deep Factory Editor.
class Kross2StageController extends ChangeNotifier {
  final Kross2MidiService midi;
  late final VirtualSstController sst;
  StreamSubscription<ParsedCombiDump>? _combiSub;

  String _activePatchName = 'Piano&Strings 1';
  String _activeBankCode = 'A000';
  String _activeMode = 'COMBI';

  int _transpose = 0; // -12..+12 semitones
  int _octave = 0; // -2..+2 octaves
  int _bpm = 72;
  final List<DateTime> _tapTimestamps = [];

  // Deep Editor real-time parameters (0..127)
  int _cutoff = 80;
  int _resonance = 24;
  int _attack = 16;
  int _decay = 64;
  int _sustain = 100;
  int _release = 58;
  int _mfx1Send = 40;
  int _mfx2Send = 72;
  bool _arpOn = false;
  bool _stepSeqOn = false;

  late List<TimbreLayerState> _layers;
  late List<Kross2EffectSlot> _ifxSlots;
  late List<Kross2EffectSlot> _mfxSlots;
  late List<SetlistItem> _setlist;
  int _activeSetlistIndex = 0;

  Kross2StageController(this.midi) {
    sst = VirtualSstController(midi);

    const defaultLabels = [
      'Grand Piano',
      'Warm Strings',
      'Shimmer Pad',
      'Epiano Bell',
      'Organ Swell',
      'Sub Bass',
      'Synth Lead',
      'Choir Air',
      'Layer 9',
      'Layer 10',
      'Layer 11',
      'Layer 12',
      'Layer 13',
      'Layer 14',
      'Layer 15',
      'Drums/Perc',
    ];

    _layers = List.generate(
      16,
      (i) => TimbreLayerState(
        timbreNumber: i + 1,
        label: defaultLabels[i],
        status: i < 8 ? 'INT' : 'OFF',
        midiChannel: i + 1,
        volume: i == 0
            ? 120
            : i == 1
                ? 85
                : i == 2
                    ? 72
                    : i < 8
                        ? 64
                        : 0,
      ),
    );

    _ifxSlots = List.generate(
      5,
      (i) => Kross2EffectSlot(
        slot: 'IFX${i + 1}',
        enabled: i < 2,
        chainNext: i == 0,
        effectTypeId: i == 0 ? 7 : (i == 1 ? 5 : 0),
      ),
    );

    _mfxSlots = const [
      Kross2EffectSlot(slot: 'MFX1', enabled: true, effectTypeId: 77),
      Kross2EffectSlot(slot: 'MFX2', enabled: true, effectTypeId: 105),
    ];

    _setlist = const [
      SetlistItem(
        id: 'sl_1',
        title: 'Opening Worship (Piano+Str)',
        mode: 'COMBI',
        bankCode: 'A000',
        msb: 63,
        lsb: 0,
        programChange: 0,
        keySignature: 'G',
        bpm: 72,
      ),
      SetlistItem(
        id: 'sl_2',
        title: 'Praise Upbeat (EDM Piano)',
        mode: 'COMBI',
        bankCode: 'A001',
        msb: 63,
        lsb: 0,
        programChange: 1,
        keySignature: 'D',
        bpm: 124,
      ),
      SetlistItem(
        id: 'sl_3',
        title: 'Intimate Prayer (Heaven Pad)',
        mode: 'COMBI',
        bankCode: 'A023',
        msb: 63,
        lsb: 0,
        programChange: 23,
        keySignature: 'C',
        bpm: 66,
      ),
      SetlistItem(
        id: 'sl_4',
        title: 'Gospel Ballad (Suit EP+Pad)',
        mode: 'COMBI',
        bankCode: 'A052',
        msb: 63,
        lsb: 0,
        programChange: 52,
        keySignature: 'Eb',
        bpm: 76,
      ),
      SetlistItem(
        id: 'sl_5',
        title: 'Solo Grand Piano',
        mode: 'PROG',
        bankCode: 'A000',
        msb: 63,
        lsb: 0,
        programChange: 0,
        keySignature: 'F',
        bpm: 70,
      ),
      SetlistItem(
        id: 'sl_6',
        title: 'Altar Call (Warm Fire Pad)',
        mode: 'COMBI',
        bankCode: 'C002',
        msb: 63,
        lsb: 2,
        programChange: 2,
        keySignature: 'A',
        bpm: 64,
      ),
    ];

    _combiSub = midi.onCombiDump.listen(_applyCombiDump);
  }

  String get activePatchName => _activePatchName;
  String get activeBankCode => _activeBankCode;
  String get activeMode => _activeMode;
  int get transpose => _transpose;
  int get octave => _octave;
  int get totalSemitoneOffset => _transpose + (_octave * 12);
  int get bpm => _bpm;
  bool get virtualSstEnabled => sst.enabled;
  int get sstFadeMs => sst.fadeDurationMs;

  int get cutoff => _cutoff;
  int get resonance => _resonance;
  int get attack => _attack;
  int get decay => _decay;
  int get sustain => _sustain;
  int get release => _release;
  int get mfx1Send => _mfx1Send;
  int get mfx2Send => _mfx2Send;
  bool get arpOn => _arpOn;
  bool get stepSeqOn => _stepSeqOn;

  List<TimbreLayerState> get layers => _layers;
  List<Kross2EffectSlot> get ifxSlots => _ifxSlots;
  List<Kross2EffectSlot> get mfxSlots => _mfxSlots;
  List<SetlistItem> get setlist => _setlist;
  int get activeSetlistIndex => _activeSetlistIndex;

  void _applyCombiDump(ParsedCombiDump dump) {
    _activePatchName = dump.patchName;
    _activeMode = 'COMBI';
    _ifxSlots = List.of(dump.ifx);
    _mfxSlots = List.of(dump.mfx);
    for (int i = 0; i < dump.timbres.length && i < _layers.length; i++) {
      final snap = dump.timbres[i];
      _layers[i].status = snap.status;
      _layers[i].midiChannel = snap.midiChannel;
      _layers[i].volume = snap.volume;
      _layers[i].pan = snap.pan;
    }
    notifyListeners();
  }

  void setVirtualSst(bool value) {
    sst.enabled = value;
    notifyListeners();
  }

  void setSstFadeMs(int ms) {
    sst.fadeDurationMs = ms.clamp(120, 2000);
    notifyListeners();
  }

  void setLayerVolume(int index, int volume) {
    final layer = _layers[index];
    layer.volume = volume.clamp(0, 127);
    if (!layer.muted && _isLayerAudible(layer)) {
      midi.sendControlChange(
        layer.midiChannel - 1,
        Kross2Protocol.ccVolume,
        layer.volume,
      );
    }
    notifyListeners();
  }

  void toggleLayerMute(int index) {
    final layer = _layers[index];
    layer.muted = !layer.muted;
    _syncAllLayerVolumesToMidi();
    notifyListeners();
  }

  void toggleLayerSolo(int index) {
    final layer = _layers[index];
    layer.solo = !layer.solo;
    _syncAllLayerVolumesToMidi();
    notifyListeners();
  }

  bool _isLayerAudible(TimbreLayerState layer) {
    final anySolo = _layers.any((l) => l.solo);
    if (anySolo) return layer.solo && !layer.muted;
    return !layer.muted;
  }

  void _syncAllLayerVolumesToMidi() {
    for (final layer in _layers) {
      if (layer.status == 'OFF') continue;
      final effectiveVol = _isLayerAudible(layer) ? layer.volume : 0;
      midi.sendControlChange(
        layer.midiChannel - 1,
        Kross2Protocol.ccVolume,
        effectiveVol,
      );
    }
  }

  void setTranspose(int semitones) {
    _transpose = semitones.clamp(-12, 12);
    midi.sendTranspose(totalSemitoneOffset);
    notifyListeners();
  }

  void setOctave(int oct) {
    _octave = oct.clamp(-2, 2);
    midi.sendTranspose(totalSemitoneOffset);
    notifyListeners();
  }

  void registerTapTempo() {
    final now = DateTime.now();
    if (_tapTimestamps.isNotEmpty &&
        now.difference(_tapTimestamps.last).inMilliseconds > 2200) {
      _tapTimestamps.clear();
    }
    _tapTimestamps.add(now);
    if (_tapTimestamps.length > 5) {
      _tapTimestamps.removeAt(0);
    }
    if (_tapTimestamps.length >= 2) {
      int totalMs = 0;
      for (int i = 1; i < _tapTimestamps.length; i++) {
        totalMs +=
            _tapTimestamps[i].difference(_tapTimestamps[i - 1]).inMilliseconds;
      }
      final avgMs = totalMs / (_tapTimestamps.length - 1);
      if (avgMs > 0) {
        _bpm = (60000 / avgMs).round().clamp(40, 240);
      }
    }
    notifyListeners();
  }

  Future<void> selectSetlistItem(int index) async {
    if (index < 0 || index >= _setlist.length) return;
    _activeSetlistIndex = index;
    final item = _setlist[index];
    _activePatchName = item.title;
    _activeBankCode = item.bankCode;
    _activeMode = item.mode;
    _bpm = item.bpm;
    notifyListeners();

    await sst.switchPatchSmooth(
      msb: item.msb,
      lsb: item.lsb,
      program: item.programChange,
      mode: item.mode,
    );

    if (item.layerVolumes != null) {
      for (int i = 0;
          i < item.layerVolumes!.length && i < _layers.length;
          i++) {
        _layers[i].volume = item.layerVolumes![i];
      }
      _syncAllLayerVolumesToMidi();
      notifyListeners();
    }
  }

  Future<void> selectVoice(KrossVoice voice) async {
    _activePatchName = voice.name;
    _activeBankCode = voice.bankCode;
    _activeMode = voice.mode == 'COMBI' ? 'COMBI' : 'PROG';
    notifyListeners();

    await sst.switchPatchSmooth(
      msb: voice.msb,
      lsb: voice.lsb,
      program: voice.programChange,
      mode: _activeMode,
    );
  }

  // Deep Editor Controls (CC + SysEx Parameter Change)
  void updateSynthParam({
    int? cutoff,
    int? resonance,
    int? attack,
    int? decay,
    int? sustain,
    int? release,
    int? mfx1Send,
    int? mfx2Send,
  }) {
    final ch = midi.globalChannel;
    if (cutoff != null) {
      _cutoff = cutoff.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccCutoff, _cutoff);
    }
    if (resonance != null) {
      _resonance = resonance.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccResonance, _resonance);
    }
    if (attack != null) {
      _attack = attack.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccAttack, _attack);
    }
    if (decay != null) {
      _decay = decay.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccDecay, _decay);
    }
    if (sustain != null) {
      _sustain = sustain.clamp(0, 127);
      midi.sendRaw(Kross2Protocol.parameterChange(
        globalCh: ch,
        paramGroup: 0x02,
        paramIndex: 0x10,
        subIndex: 0x00,
        value: _sustain,
      ));
    }
    if (release != null) {
      _release = release.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccRelease, _release);
    }
    if (mfx1Send != null) {
      _mfx1Send = mfx1Send.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccMfx1Send, _mfx1Send);
    }
    if (mfx2Send != null) {
      _mfx2Send = mfx2Send.clamp(0, 127);
      midi.sendControlChange(ch, Kross2Protocol.ccMfx2Send, _mfx2Send);
    }
    notifyListeners();
  }

  void toggleIfx(int index) {
    final cur = _ifxSlots[index];
    final next = cur.copyWith(enabled: !cur.enabled);
    _ifxSlots[index] = next;
    midi.sendRaw(Kross2Protocol.parameterChange(
      globalCh: midi.globalChannel,
      paramGroup: 0x05,
      paramIndex: index,
      subIndex: 0x01,
      value: next.enabled ? 1 : 0,
    ));
    notifyListeners();
  }

  void toggleMfx(int index) {
    final cur = _mfxSlots[index];
    final next = cur.copyWith(enabled: !cur.enabled);
    _mfxSlots[index] = next;
    midi.sendControlChange(
      midi.globalChannel,
      Kross2Protocol.ccMfxAllOnOff,
      _mfxSlots.any((m) => m.enabled) ? 127 : 0,
    );
    notifyListeners();
  }

  void toggleArp() {
    _arpOn = !_arpOn;
    midi.sendControlChange(midi.globalChannel, Kross2Protocol.ccSw1, _arpOn ? 127 : 0);
    notifyListeners();
  }

  void toggleStepSeq() {
    _stepSeqOn = !_stepSeqOn;
    midi.sendControlChange(midi.globalChannel, Kross2Protocol.ccSw2, _stepSeqOn ? 127 : 0);
    notifyListeners();
  }

  String exportSetlistJson(String bundleName) {
    final snapshotItems = _setlist.asMap().entries.map((entry) {
      if (entry.key == _activeSetlistIndex) {
        return SetlistItem(
          id: entry.value.id,
          title: entry.value.title,
          mode: entry.value.mode,
          bankCode: entry.value.bankCode,
          msb: entry.value.msb,
          lsb: entry.value.lsb,
          programChange: entry.value.programChange,
          keySignature: entry.value.keySignature,
          bpm: _bpm,
          layerVolumes: _layers.map((l) => l.volume).toList(),
        );
      }
      return entry.value;
    }).toList();

    return SetlistBundle(name: bundleName, items: snapshotItems).toCompactJson();
  }

  void importSetlistJson(String rawJson) {
    final bundle = SetlistBundle.fromCompactJson(rawJson);
    if (bundle.items.isNotEmpty) {
      _setlist = bundle.items;
      _activeSetlistIndex = 0;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _combiSub?.cancel();
    super.dispose();
  }
}

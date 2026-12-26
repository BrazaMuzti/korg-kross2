import 'dart:convert';

class KrossVoice {
  final String id;
  final String mode; // 'PROG', 'COMBI', 'DRUM'
  final String category;
  final String subCategory;
  final String bankCode;
  final String bank;
  final int msb;
  final int lsb;
  final int programChange;
  final String name;
  final String oscMode;

  const KrossVoice({
    required this.id,
    required this.mode,
    required this.category,
    required this.subCategory,
    required this.bankCode,
    required this.bank,
    required this.msb,
    required this.lsb,
    required this.programChange,
    required this.name,
    this.oscMode = 'D',
  });

  bool get isUser =>
      bank == 'U' ||
      bank.startsWith('U') ||
      bankCode.startsWith('U') ||
      category.toUpperCase() == 'USER';

  factory KrossVoice.fromJson(Map<String, dynamic> json) {
    final rawMsb = json['msb'] as int? ?? 0;
    return KrossVoice(
      id: json['id'] as String? ?? '',
      mode: json['mode'] as String? ?? 'PROG',
      category: json['category'] as String? ?? 'PIANO',
      subCategory: json['sub_category'] as String? ?? 'General',
      bankCode: json['bank_code'] as String? ?? 'A000',
      bank: json['bank'] as String? ?? 'A',
      msb: rawMsb == 63 ? 0 : rawMsb,
      lsb: json['lsb'] as int? ?? 0,
      programChange: json['program_change'] as int? ?? 0,
      name: json['name'] as String? ?? 'Init',
      oscMode: json['osc_mode'] as String? ?? 'D',
    );
  }

  factory KrossVoice.fromDrumKitJson(Map<String, dynamic> json) {
    final num = json['kit_number'] as int? ?? 0;
    final bType = json['bank_type'] as String? ?? 'INT';
    final rawMsb = json['msb'] as int? ?? 0;
    return KrossVoice(
      id: json['id'] as String? ?? 'DK_$num',
      mode: 'DRUM',
      category: 'DRUM KITS',
      subCategory: bType,
      bankCode: '${num.toString().padLeft(2, '0')}($bType)',
      bank: bType,
      msb: rawMsb == 63 ? 0 : rawMsb,
      lsb: json['lsb'] as int? ?? 5,
      programChange: json['program_change'] as int? ?? num,
      name: json['name'] as String? ?? 'Drum Kit',
      oscMode: 'd',
    );
  }
}

class FactoryFavorite {
  final String slot;
  final String mode;
  final String category;
  final String bankCode;
  final int msb;
  final int lsb;
  final int programChange;
  final String name;

  const FactoryFavorite({
    required this.slot,
    required this.mode,
    required this.category,
    required this.bankCode,
    required this.msb,
    required this.lsb,
    required this.programChange,
    required this.name,
  });

  factory FactoryFavorite.fromJson(Map<String, dynamic> json) {
    return FactoryFavorite(
      slot: json['slot'] as String,
      mode: json['mode'] as String,
      category: json['category'] as String,
      bankCode: json['bank_code'] as String,
      msb: json['msb'] as int,
      lsb: json['lsb'] as int,
      programChange: json['program_change'] as int,
      name: json['name'] as String,
    );
  }
}

class TimbreLayerState {
  final int timbreNumber; // 1..16
  String label;
  String status; // INT, EXT, OFF
  int midiChannel; // 1..16
  int volume; // 0..127
  int pan; // 0..127 (64 = Center)
  int cutoff; // 0..127
  bool muted;
  bool solo;

  TimbreLayerState({
    required this.timbreNumber,
    required this.label,
    this.status = 'INT',
    required this.midiChannel,
    this.volume = 100,
    this.pan = 64,
    this.cutoff = 64,
    this.muted = false,
    this.solo = false,
  });

  Map<String, dynamic> toJson() => {
        't': timbreNumber,
        'l': label,
        's': status,
        'ch': midiChannel,
        'v': volume,
        'p': pan,
        'c': cutoff,
        'm': muted,
      };

  factory TimbreLayerState.fromJson(Map<String, dynamic> json) {
    return TimbreLayerState(
      timbreNumber: json['t'] as int? ?? 1,
      label: json['l'] as String? ?? 'Layer',
      status: json['s'] as String? ?? 'INT',
      midiChannel: json['ch'] as int? ?? 1,
      volume: json['v'] as int? ?? 100,
      pan: json['p'] as int? ?? 64,
      cutoff: json['c'] as int? ?? 64,
      muted: json['m'] as bool? ?? false,
    );
  }
}

class SetlistItem {
  final String id;
  final String title;
  final String mode; // 'COMBI' atau 'PROG'
  final String bankCode;
  final int msb;
  final int lsb;
  final int programChange;
  final String keySignature;
  final int bpm;
  final List<int>? layerVolumes; // Snapshot volume cepat 16 layer

  const SetlistItem({
    required this.id,
    required this.title,
    required this.mode,
    required this.bankCode,
    required this.msb,
    required this.lsb,
    required this.programChange,
    this.keySignature = 'C',
    this.bpm = 72,
    this.layerVolumes,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'mode': mode,
        'bank': bankCode,
        'msb': msb,
        'lsb': lsb,
        'pc': programChange,
        'key': keySignature,
        'bpm': bpm,
        if (layerVolumes != null) 'vols': layerVolumes,
      };

  factory SetlistItem.fromJson(Map<String, dynamic> json) {
    return SetlistItem(
      id: json['id'] as String? ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: json['title'] as String? ?? 'Untitled',
      mode: json['mode'] as String? ?? 'COMBI',
      bankCode: json['bank'] as String? ?? 'A000',
      msb: json['msb'] as int? ?? 63,
      lsb: json['lsb'] as int? ?? 0,
      programChange: json['pc'] as int? ?? 0,
      keySignature: json['key'] as String? ?? 'C',
      bpm: json['bpm'] as int? ?? 72,
      layerVolumes: (json['vols'] as List<dynamic>?)?.map((e) => e as int).toList(),
    );
  }
}

class ArpPatternPreset {
  final String id;
  final int number;
  final String code;
  final String name;
  final int length;
  final String category;

  const ArpPatternPreset({
    required this.id,
    required this.number,
    required this.code,
    required this.name,
    required this.length,
    required this.category,
  });

  factory ArpPatternPreset.fromJson(Map<String, dynamic> json) => ArpPatternPreset(
        id: json['id'] as String? ?? 'U0000',
        number: json['number'] as int? ?? 0,
        code: json['code'] as String? ?? '0000',
        name: json['name'] as String? ?? 'InitArpPattern',
        length: json['length'] as int? ?? 16,
        category: json['category'] as String? ?? 'User',
      );
}

class DrumPatternPreset {
  final int number;
  final String code;
  final String name;
  final String category;

  const DrumPatternPreset({
    required this.number,
    required this.code,
    required this.name,
    required this.category,
  });

  factory DrumPatternPreset.fromJson(Map<String, dynamic> json) => DrumPatternPreset(
        number: json['number'] as int? ?? 0,
        code: json['code'] as String? ?? '000',
        name: json['name'] as String? ?? 'Off',
        category: json['category'] as String? ?? 'All',
      );
}

class DrumTrackProgram {
  final int number;
  final String code;
  final String bankCode;
  final String name;
  final String subCategory;
  final int msb;
  final int lsb;
  final int programChange;

  const DrumTrackProgram({
    required this.number,
    required this.code,
    required this.bankCode,
    required this.name,
    required this.subCategory,
    required this.msb,
    required this.lsb,
    required this.programChange,
  });

  factory DrumTrackProgram.fromJson(Map<String, dynamic> json) => DrumTrackProgram(
        number: json['number'] as int? ?? 0,
        code: json['code'] as String? ?? '000',
        bankCode: json['bank_code'] as String? ?? 'F033',
        name: json['name'] as String? ?? 'Rock Kit 1',
        subCategory: json['sub_category'] as String? ?? 'Natural Drums',
        msb: json['msb'] as int? ?? 63,
        lsb: json['lsb'] as int? ?? 5,
        programChange: json['program_change'] as int? ?? 33,
      );
}

class MultisamplePreset {
  final int number;
  final String code;
  final String name;
  final bool stereo;
  final String bank; // 'Mono' atau 'Stereo'
  final String category;

  const MultisamplePreset({
    required this.number,
    required this.code,
    required this.name,
    required this.stereo,
    required this.bank,
    required this.category,
  });

  factory MultisamplePreset.fromJson(Map<String, dynamic> json) => MultisamplePreset(
        number: json['number'] as int? ?? 0,
        code: json['code'] as String? ?? '0000',
        name: json['name'] as String? ?? 'KROSS Piano-mp-L',
        stereo: json['stereo'] as bool? ?? false,
        bank: json['bank'] as String? ?? 'Mono',
        category: json['category'] as String? ?? 'Keyboard',
      );
}

class SetlistBundle {
  final String name;
  final List<SetlistItem> items;

  const SetlistBundle({required this.name, required this.items});

  String toCompactJson() => jsonEncode({
        'app': 'kross2_stage',
        'v': 1,
        'name': name,
        'items': items.map((e) => e.toJson()).toList(),
      });

  factory SetlistBundle.fromCompactJson(String raw) {
    final map = jsonDecode(raw) as Map<String, dynamic>;
    final list = (map['items'] as List<dynamic>? ?? [])
        .map((e) => SetlistItem.fromJson(e as Map<String, dynamic>))
        .toList();
    return SetlistBundle(
      name: map['name'] as String? ?? 'Imported Setlist',
      items: list,
    );
  }
}

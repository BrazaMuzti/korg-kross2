import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../arranger/audio_sample_router.dart';
import '../../../arranger/chord_recognizer.dart';
import '../../../arranger/midi_output_router.dart';
import '../../../arranger/parsers/style_loader.dart';
import '../../../arranger/style_engine.dart';
import '../../../arranger/style_model.dart';
import '../../widgets/double_tap_reset_wrapper.dart';
import '../../widgets/knobs_and_graphs.dart';

/// Popup ringkas **Menu** (MIDI Output, Audio Routing, BG Play) yang bisa dipanggil dari
/// tombol `Menu` di `Layar Utama` maupun langsung diakses lengkap di Tab 10 (`Menu`).
Future<void> showStyleQuickMenuDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => Dialog(
      backgroundColor: const Color(0xFF101521),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE040FB), width: 1.2),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
              child: Row(
                children: [
                  const Icon(Icons.settings, color: Color(0xFFE040FB)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'STYLE MENU · MIDI OUTPUT & AUDIO ROUTING',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            const Flexible(child: StyleMenuTab(showBanner: false)),
          ],
        ),
      ),
    ),
  );
}

// =============================================================================
// TAB 2 — VOLUME (FULL MIXER 16-CHANNEL + L / R1 / R2)
// =============================================================================

class StyleVolumeMixerTab extends StatelessWidget {
  const StyleVolumeMixerTab({super.key});

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<StyleEngine>();
    final strips = engine.fullMixerChannels;

    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        const _TabHeaderBanner(
          icon: Icons.tune,
          title: 'FULL MIXER 16-CHANNEL + L / R1 / R2',
          subtitle: 'Kontrol volume (CC#7), Mute & Solo per channel MIDI 1–16 serta part Left / Right 1 / Right 2.',
          accent: Color(0xFF00E676),
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: List.generate(strips.length, (i) {
              final strip = strips[i];
              final isPart = i >= 16;
              final accent = isPart
                  ? const Color(0xFF40C4FF)
                  : (i == 8 || i == 9
                      ? const Color(0xFFFF5252)
                      : (i == 10 ? const Color(0xFF00E676) : const Color(0xFF00E5FF)));
              return Container(
                width: 78,
                margin: const EdgeInsets.only(right: 6),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF101726),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: strip.muted ? Colors.white12 : accent.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      strip.label,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: strip.muted ? Colors.white38 : accent,
                      ),
                    ),
                    Text(
                      '${strip.volume}',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Colors.white),
                    ),
                    DoubleTapResetWrapper(
                      tooltip: 'Double-klik reset ${strip.label}',
                      onReset: () => engine.setFullMixerVolume(i, 100),
                      child: SizedBox(
                        height: 160,
                        child: RotatedBox(
                          quarterTurns: 3,
                          child: SliderTheme(
                            data: SliderThemeData(
                              trackHeight: 4,
                              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                              overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                              activeTrackColor: strip.muted ? Colors.white24 : accent,
                              inactiveTrackColor: const Color(0xFF23304A),
                              thumbColor: Colors.white,
                            ),
                            child: Slider(
                              value: strip.volume.toDouble(),
                              min: 0,
                              max: 127,
                              onChanged: (v) => engine.setFullMixerVolume(i, v.round()),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _SmallToggle(
                          label: 'M',
                          active: strip.muted,
                          color: const Color(0xFFFF5252),
                          onTap: () => engine.toggleFullMixerMute(i),
                        ),
                        const SizedBox(width: 4),
                        _SmallToggle(
                          label: 'S',
                          active: strip.solo,
                          color: const Color(0xFFFFC107),
                          onTap: () => engine.toggleFullMixerSolo(i),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// TAB 3 — EQ (5-BAND MASTER EQUALIZER + CURVE PREVIEW)
// =============================================================================

class StyleEqTab extends StatelessWidget {
  const StyleEqTab({super.key});

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<StyleEngine>();
    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        _TabHeaderBanner(
          icon: Icons.equalizer,
          title: 'MASTER EQUALIZER (5-BAND)',
          subtitle: 'Bentuk karakter warna suara panggung untuk output Style Arranger.',
          accent: const Color(0xFF00E5FF),
          trailing: Switch(
            value: engine.eqEnabled,
            activeThumbColor: const Color(0xFF00E5FF),
            onChanged: (_) => engine.toggleEqEnabled(),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: StyleEngine.eqPresets.keys.map((preset) {
            final selected = engine.activeEqPreset == preset;
            return ChoiceChip(
              selected: selected,
              selectedColor: const Color(0xFF00E5FF),
              label: Text(
                preset,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: selected ? Colors.black : Colors.white),
              ),
              onSelected: (_) => engine.applyEqPreset(preset),
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        Container(
          height: 110,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFF080D16),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF23324D)),
          ),
          child: CustomPaint(
            painter: _EqCurvePainter(
              bandsDb: engine.eqBandsDb,
              enabled: engine.eqEnabled,
            ),
          ),
        ),
        const SizedBox(height: 12),
        Opacity(
          opacity: engine.eqEnabled ? 1.0 : 0.45,
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceEvenly,
            children: List.generate(5, (i) {
              final db = engine.eqBandsDb[i];
              return Container(
                width: 96,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF101726),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFF253450)),
                ),
                child: Column(
                  children: [
                    Text(
                      StyleEngine.eqBandLabels[i],
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF)),
                    ),
                    Text(
                      '${db > 0 ? "+" : ""}${db.toStringAsFixed(1)} dB',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                    DoubleTapResetWrapper(
                      tooltip: 'Double-klik reset 0 dB',
                      onReset: () => engine.setEqBandDb(i, 0),
                      child: SizedBox(
                        height: 130,
                        child: RotatedBox(
                          quarterTurns: 3,
                          child: Slider(
                            value: db,
                            min: -12,
                            max: 12,
                            divisions: 48,
                            activeColor: const Color(0xFF00E5FF),
                            onChanged: engine.eqEnabled ? (v) => engine.setEqBandDb(i, v) : null,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

class _EqCurvePainter extends CustomPainter {
  final List<double> bandsDb;
  final bool enabled;
  _EqCurvePainter({required this.bandsDb, required this.enabled});

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    canvas.drawLine(
      Offset(0, midY),
      Offset(size.width, midY),
      Paint()
        ..color = Colors.white24
        ..strokeWidth = 1,
    );

    final path = Path();
    final stepX = size.width / (bandsDb.length - 1);
    for (var i = 0; i < bandsDb.length; i++) {
      final x = i * stepX;
      final y = midY - (bandsDb[i] / 12.0) * (size.height * 0.42);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        final prevX = (i - 1) * stepX;
        final prevY = midY - (bandsDb[i - 1] / 12.0) * (size.height * 0.42);
        path.cubicTo((prevX + x) / 2, prevY, (prevX + x) / 2, y, x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = enabled ? const Color(0xFF00E5FF) : Colors.white30
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
  }

  @override
  bool shouldRepaint(covariant _EqCurvePainter old) => old.bandsDb != bandsDb || old.enabled != enabled;
}

// =============================================================================
// TAB 4 — REVERB & CHORUS SEND
// =============================================================================

class StyleReverbTab extends StatelessWidget {
  const StyleReverbTab({super.key});

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<StyleEngine>();
    const types = ['Hall', 'Room', 'Stage', 'Plate', 'Cathedral'];
    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        _TabHeaderBanner(
          icon: Icons.waves,
          title: 'REVERB & MASTER AMBIENCE (CC#91 / CC#93)',
          subtitle: 'Atur kedalaman ruang Reverb dan send Chorus untuk semua channel Style.',
          accent: const Color(0xFF40C4FF),
          trailing: Switch(
            value: engine.reverbEnabled,
            activeThumbColor: const Color(0xFF40C4FF),
            onChanged: (_) => engine.toggleReverbEnabled(),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: types.map((t) {
            final selected = engine.reverbType == t;
            return ChoiceChip(
              selected: selected,
              selectedColor: const Color(0xFF40C4FF),
              label: Text(
                t,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: selected ? Colors.black : Colors.white),
              ),
              onSelected: (_) => engine.setReverbType(t),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 16,
          runSpacing: 12,
          alignment: WrapAlignment.spaceEvenly,
          children: [
            RotaryKnob(
              label: 'Reverb Level',
              size: 72,
              value: engine.reverbLevel,
              accentColor: const Color(0xFF40C4FF),
              onChanged: engine.setReverbLevel,
            ),
            RotaryKnob(
              label: 'Decay Time',
              size: 72,
              value: engine.reverbTime,
              accentColor: const Color(0xFF00E5FF),
              onChanged: engine.setReverbTime,
            ),
            RotaryKnob(
              label: 'Pre-Delay',
              size: 72,
              value: engine.reverbPreDelay,
              accentColor: const Color(0xFFB388FF),
              onChanged: engine.setReverbPreDelay,
            ),
            RotaryKnob(
              label: 'Chorus CC#93',
              size: 72,
              value: engine.chorusLevel,
              accentColor: const Color(0xFF00E676),
              onChanged: engine.setChorusLevel,
            ),
          ],
        ),
      ],
    );
  }
}

// =============================================================================
// TAB 5 — KEY SETTING (SPLIT POINT, VELOCITY CURVE, OCTAVE & VIRTUAL KEYS)
// =============================================================================

class StyleKeySettingTab extends StatefulWidget {
  const StyleKeySettingTab({super.key});

  @override
  State<StyleKeySettingTab> createState() => _StyleKeySettingTabState();
}

class _StyleKeySettingTabState extends State<StyleKeySettingTab> {
  ChordQuality _padQuality = ChordQuality.major;

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<StyleEngine>();
    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        const _TabHeaderBanner(
          icon: Icons.piano,
          title: 'KEY SETTING · SPLIT POINT, VELOCITY & VIRTUAL KEYS',
          subtitle: 'Atur titik split zona akor kiri, kurva velocity, oktaf L/R1/R2, serta tuts virtual/chord pad.',
          accent: Color(0xFFFFC107),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF101726),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF253450)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      'Split Point: ${engine.splitPointName} (MIDI ${engine.splitPoint})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFFFFC107)),
                    ),
                  ),
                  TextButton(
                    onPressed: () => engine.setSplitPoint(ChordRecognizer.defaultSplitPoint),
                    child: const Text('Default B2 (59)'),
                  ),
                ],
              ),
              Slider(
                value: engine.splitPoint.toDouble(),
                min: 36,
                max: 84,
                divisions: 48,
                activeColor: const Color(0xFFFFC107),
                onChanged: (v) => engine.setSplitPoint(v.round()),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Velocity Curve:', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800)),
                  for (final c in const ['Soft', 'Medium', 'Hard', 'Fixed'])
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      selected: engine.velocityCurve == c,
                      selectedColor: const Color(0xFF00E5FF),
                      label: Text(
                        c,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: engine.velocityCurve == c ? Colors.black : Colors.white,
                        ),
                      ),
                      onSelected: (_) => engine.setVelocityCurve(c),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // Quick Chord Pad Matrix (9 Qualities x 12 Roots)
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF101726),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF253450)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('CHORD PAD & VIRTUAL KEYBOARD', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF))),
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: ChordQuality.values.map((q) {
                  final sel = _padQuality == q;
                  return ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    selected: sel,
                    selectedColor: const Color(0xFFFFC107),
                    label: Text(
                      q == ChordQuality.major ? 'Maj' : q.suffix,
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: sel ? Colors.black : Colors.white70),
                    ),
                    onSelected: (_) => setState(() => _padQuality = q),
                  );
                }).toList(),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: List.generate(12, (root) {
                  final chord = RecognizedChord(root: root, quality: _padQuality);
                  final active = engine.currentChord?.root == root && engine.currentChord?.quality == _padQuality;
                  return InkWell(
                    borderRadius: BorderRadius.circular(7),
                    onTap: () => engine.triggerManualChord(chord),
                    child: Container(
                      width: 66,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: active ? const Color(0xFF00E5FF) : const Color(0xFF172236),
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: active ? Colors.white : const Color(0xFF2D3C59)),
                      ),
                      child: Text(
                        chord.displayName,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: active ? Colors.black : Colors.white),
                      ),
                    ),
                  );
                }),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// TAB 6 — TEMPO & TONE
// =============================================================================

class StyleTempoToneTab extends StatelessWidget {
  const StyleTempoToneTab({super.key});

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<StyleEngine>();
    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        const _TabHeaderBanner(
          icon: Icons.speed,
          title: 'TEMPO, MIDI CLOCK & MASTER TONE',
          subtitle: 'Kontrol BPM, Tap Tempo, Tempo Lock, Transpose, Octave, dan sinkronisasi MIDI Clock.',
          accent: Color(0xFFFFAB40),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 14,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            RotaryKnob(
              label: 'BPM (${engine.bpm.round()})',
              size: 82,
              min: 40,
              max: 240,
              value: engine.bpm,
              accentColor: const Color(0xFF00E5FF),
              onChanged: engine.setBpm,
            ),
            FilledButton.icon(
              key: const ValueKey('style_tap_tempo_btn'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFFFC107),
                foregroundColor: Colors.black,
                minimumSize: const Size(124, 52),
              ),
              onPressed: engine.tapTempo,
              icon: const Icon(Icons.touch_app_rounded),
              label: const Text('TAP TEMPO', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
            FilterChip(
              selected: engine.tempoLock,
              selectedColor: const Color(0xFFFFAB40),
              label: Text(
                'TEMPO LOCK',
                style: TextStyle(fontWeight: FontWeight.w900, color: engine.tempoLock ? Colors.black : Colors.white),
              ),
              onSelected: (_) => engine.toggleTempoLock(),
            ),
            SegmentedButton<MidiClockMode>(
              segments: const [
                ButtonSegment(value: MidiClockMode.off, label: Text('Clock Off')),
                ButtonSegment(value: MidiClockMode.master, label: Text('Master')),
                ButtonSegment(value: MidiClockMode.slave, label: Text('Slave')),
              ],
              selected: {engine.midiClockMode},
              onSelectionChanged: (s) => engine.setMidiClockMode(s.first),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF101726),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF253450)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Transpose: ${engine.transpose > 0 ? "+${engine.transpose}" : engine.transpose} semitones',
                  style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFFC107))),
              Slider(
                value: engine.transpose.toDouble(),
                min: -12,
                max: 12,
                divisions: 24,
                activeColor: const Color(0xFFFFC107),
                onChanged: (v) => engine.setTranspose(v.round()),
              ),
              Text('Octave Shift: ${engine.octaveShift > 0 ? "+${engine.octaveShift}" : engine.octaveShift}',
                  style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF40C4FF))),
              Slider(
                value: engine.octaveShift.toDouble(),
                min: -2,
                max: 2,
                divisions: 4,
                activeColor: const Color(0xFF40C4FF),
                onChanged: (v) => engine.setOctaveShift(v.round()),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// TAB 7 — SCALE / QUARTER-TONE TUNING (C–B)
// =============================================================================

class StyleScaleTab extends StatelessWidget {
  const StyleScaleTab({super.key});

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<StyleEngine>();
    final cents = engine.scaleTuningCents;
    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        _TabHeaderBanner(
          icon: Icons.music_note,
          title: 'SCALE / QUARTER-TONE TUNING (C–B)',
          subtitle: 'Microtonal tuning -50¢..+50¢ per nada (Maqam Arab / Dangdut / Pelog) via MIDI Scale Tuning SysEx.',
          accent: const Color(0xFFFFC107),
          trailing: TextButton(
            onPressed: engine.resetScaleTuning,
            child: const Text('Reset 0¢'),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: StyleEngine.scaleTuningPresets.keys.map((preset) {
            final selected = engine.activeScalePreset == preset;
            return ChoiceChip(
              selected: selected,
              selectedColor: const Color(0xFFFFC107),
              label: Text(
                preset,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: selected ? Colors.black : Colors.white),
              ),
              onSelected: (_) => engine.applyScalePreset(preset),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: List.generate(12, (pc) {
            final noteName = RecognizedChord.noteNames[pc];
            final val = cents[pc];
            final isDetuned = val != 0;
            return Container(
              width: 92,
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: isDetuned ? const Color(0xFF2B2112) : const Color(0xFF101726),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: isDetuned ? const Color(0xFFFFC107) : const Color(0xFF253450)),
              ),
              child: Column(
                children: [
                  Text(
                    noteName,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      color: isDetuned ? const Color(0xFFFFC107) : Colors.white,
                    ),
                  ),
                  Text('${val > 0 ? "+" : ""}$val¢', style: const TextStyle(fontSize: 10.5, color: Colors.white70)),
                  Slider(
                    value: val.toDouble(),
                    min: -50,
                    max: 50,
                    divisions: 20,
                    activeColor: const Color(0xFFFFC107),
                    onChanged: (v) => engine.setScaleNoteCents(pc, v.round()),
                  ),
                  SizedBox(
                    height: 26,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6)),
                      onPressed: () => engine.toggleQuarterToneNote(pc),
                      child: Text(val == -50 ? '0¢' : '-50¢', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w900)),
                    ),
                  ),
                ],
              ),
            );
          }),
        ),
      ],
    );
  }
}

// =============================================================================
// TAB 8 — PRESET (LOAD STYLE, OTS 1–4 & REGISTRATION BANK 1–10)
// =============================================================================

class StylePresetTab extends StatelessWidget {
  const StylePresetTab({super.key});

  Future<void> _loadStyle(BuildContext context, StyleEngine engine) async {
    final result = await FilePicker.pickFiles(
      dialogTitle: 'Load Style (.sty / .prs / .sst / .fps / .bcs / .stl / .mid)',
      type: FileType.custom,
      allowedExtensions: StyleLoader.allSupportedExtensions,
    );
    if (result.isEmpty) return;
    final file = result.first;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return;
    engine.loadStyleBytes(bytes, fileName: file.name);
  }

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<StyleEngine>();
    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        const _TabHeaderBanner(
          icon: Icons.folder_open,
          title: 'STYLE PRESET, OTS 1–4 & REGISTRATION BANK (1–10)',
          subtitle: 'Muat file style Yamaha SFF1/SFF2, Korg Pa, Roland STL, atau SMF MIDI standar.',
          accent: Color(0xFFFFC107),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFFFC107), foregroundColor: Colors.black),
              onPressed: () => _loadStyle(context, engine),
              icon: const Icon(Icons.folder_open),
              label: const Text('Load File Style (.sty/.prs/.stl/.mid)', style: TextStyle(fontWeight: FontWeight.w900)),
            ),
            OutlinedButton.icon(
              onPressed: engine.loadBuiltInStyle,
              icon: const Icon(Icons.restore),
              label: const Text('Muat Style Bawaan (15 Section)'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Text('ONE-TOUCH SETTING (OTS 1–4)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF))),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: List.generate(StyleEngine.otsPresets.length, (i) {
            final ots = StyleEngine.otsPresets[i];
            final active = engine.activeOtsIndex == i;
            return InkWell(
              key: ValueKey('style_ots_${i + 1}'),
              borderRadius: BorderRadius.circular(9),
              onTap: () => engine.selectOts(i),
              child: Container(
                width: 155,
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: active ? const Color(0xFF00E5FF) : const Color(0xFF101726),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: active ? Colors.white : const Color(0xFF283652)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'OTS ${ots.slot} · ${ots.suggestedMain.displayName}',
                      style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: active ? Colors.black87 : const Color(0xFF00E5FF)),
                    ),
                    Text(
                      ots.name,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: active ? Colors.black : Colors.white),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 14),
        Text(
          'REGISTRATION MEMORY · BANK ${engine.registrationBank} (1–10)',
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFFFFC107)),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var b = 1; b <= 10; b++)
              ChoiceChip(
                visualDensity: VisualDensity.compact,
                selected: engine.registrationBank == b,
                selectedColor: const Color(0xFFFFC107),
                label: Text(
                  'B$b',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: engine.registrationBank == b ? Colors.black : Colors.white70,
                  ),
                ),
                onSelected: (_) => engine.setRegistrationBank(b),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: List.generate(10, (i) {
            final snap = engine.registrations[i];
            final active = engine.activeRegistrationIndex == i;
            return InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => engine.recallRegistration(i),
              onLongPress: () => engine.storeRegistration(i),
              child: Container(
                width: 118,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: active ? const Color(0xFFFFC107) : const Color(0xFF101726),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: snap != null ? const Color(0xFFFFC107) : const Color(0xFF283652)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'REG ${i + 1}',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: active ? Colors.black : Colors.white),
                    ),
                    Text(
                      snap?.label ?? 'Kosong (tahan simpan)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 9.5, color: active ? Colors.black87 : Colors.white54),
                    ),
                  ],
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}

// =============================================================================
// TAB 9 — PIANO ROLL (PLAYBACK MIDI & MODE GAMES)
// =============================================================================

class StylePianoRollTab extends StatelessWidget {
  const StylePianoRollTab({super.key});

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<StyleEngine>();
    final sec = engine.style.sections[engine.activeSection];
    final lengthTicks = sec?.lengthTicks ?? engine.ticksPerBar;
    final playhead = lengthTicks > 0 ? (engine.currentTickInSection / lengthTicks).clamp(0.0, 1.0) : 0.0;

    return ListView(
      padding: const EdgeInsets.all(10),
      children: [
        _TabHeaderBanner(
          icon: Icons.grid_on,
          title: 'PIANO ROLL · MIDI PLAYBACK & MODE GAMES',
          subtitle: 'Visualisasi real-time event MIDI section aktif (${engine.activeSection.displayName}) + latihan ketepatan akor.',
          accent: const Color(0xFFE040FB),
          trailing: Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                selected: engine.pianoRollGameMode,
                selectedColor: const Color(0xFFE040FB),
                label: Text(
                  'MODE GAMES',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: engine.pianoRollGameMode ? Colors.black : Colors.white,
                  ),
                ),
                onSelected: (_) => engine.togglePianoRollGameMode(),
              ),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: engine.isPlaying ? const Color(0xFFFF5252) : const Color(0xFF00E676),
                  foregroundColor: Colors.black,
                ),
                onPressed: engine.toggleStartStop,
                icon: Icon(engine.isPlaying ? Icons.stop : Icons.play_arrow, size: 18),
                label: Text(engine.isPlaying ? 'STOP' : 'PLAY', style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        if (engine.pianoRollGameMode) ...[
          Container(
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF211232),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE040FB)),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'SCORE: ${engine.pianoRollGameScore}  ·  STREAK: ${engine.pianoRollGameStreak}x  ·  TARGET: ${engine.chordDisplayText}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Color(0xFFFFC107)),
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final root in const [0, 5, 7, 9])
                      FilledButton.tonal(
                        onPressed: () {
                          final hit = RecognizedChord(root: root, quality: ChordQuality.major);
                          final matched = engine.currentChord?.root == root;
                          engine.triggerManualChord(hit, triggerSyncStart: false);
                          engine.submitPianoRollGameHit(matched);
                        },
                        child: Text(RecognizedChord.noteNames[root], style: const TextStyle(fontWeight: FontWeight.w900)),
                      ),
                    OutlinedButton(onPressed: engine.resetPianoRollGame, child: const Text('Reset')),
                  ],
                ),
              ],
            ),
          ),
        ],
        Container(
          height: 240,
          decoration: BoxDecoration(
            color: const Color(0xFF070B14),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF24334E)),
          ),
          clipBehavior: Clip.antiAlias,
          child: CustomPaint(
            painter: _PianoRollPainter(
              events: engine.currentSectionEvents,
              lengthTicks: lengthTicks,
              playheadRatio: playhead,
            ),
          ),
        ),
      ],
    );
  }
}

class _PianoRollPainter extends CustomPainter {
  final List<StyleMidiEvent> events;
  final int lengthTicks;
  final double playheadRatio;

  _PianoRollPainter({
    required this.events,
    required this.lengthTicks,
    required this.playheadRatio,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = Colors.white10
      ..strokeWidth = 0.8;
    for (var b = 1; b < 8; b++) {
      final x = (size.width / 8) * b;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (var r = 1; r < 6; r++) {
      final y = (size.height / 6) * r;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final safeLen = lengthTicks <= 0 ? 1920 : lengthTicks;
    for (final ev in events) {
      if (!ev.isNoteOn) continue;
      final x = (ev.tick / safeLen).clamp(0.0, 0.98) * size.width;
      final normPitch = ((ev.data1 - 28) / 60.0).clamp(0.0, 1.0);
      final y = size.height - (normPitch * (size.height - 14)) - 10;
      final color = Kross2CombiChannelMap.isNonTransposedChannel(ev.channel)
          ? const Color(0xFFFF5252)
          : (Kross2CombiChannelMap.isBassChannel(ev.channel)
              ? const Color(0xFF00E676)
              : const Color(0xFF00E5FF));
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, 16, 6), const Radius.circular(2)),
        Paint()..color = color.withValues(alpha: 0.9),
      );
    }

    // Playhead
    final px = playheadRatio * size.width;
    canvas.drawLine(
      Offset(px, 0),
      Offset(px, size.height),
      Paint()
        ..color = const Color(0xFFFFC107)
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _PianoRollPainter old) =>
      old.playheadRatio != playheadRatio || old.events != events;
}

// =============================================================================
// TAB 10 — MENU (MIDI OUTPUT, AUDIO ROUTING, BACKGROUND PLAY & ISOLATION)
// =============================================================================

class StyleMenuTab extends StatelessWidget {
  final bool showBanner;
  const StyleMenuTab({super.key, this.showBanner = true});

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<StyleEngine>();
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (showBanner) ...[
          const _TabHeaderBanner(
            icon: Icons.settings,
            title: 'STYLE MENU · MIDI OUTPUT & AUDIO ROUTING',
            subtitle: 'Konfigurasi target MIDI Out (Korg Kross 2 / General MIDI), Audio Routing, dan isolasi tab.',
            accent: Color(0xFFE040FB),
          ),
          const SizedBox(height: 12),
        ],

        // 1. MIDI Output Target
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF101726),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('MIDI OUTPUT TARGET', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF))),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: StyleMidiTarget.values.map((t) {
                  final sel = engine.midiTarget == t;
                  return ChoiceChip(
                    key: ValueKey('style_menu_midi_${t.name}'),
                    selected: sel,
                    selectedColor: const Color(0xFF00E5FF),
                    label: Text(
                      t.shortLabel,
                      style: TextStyle(fontWeight: FontWeight.w900, color: sel ? Colors.black : Colors.white),
                    ),
                    onSelected: (_) => engine.setMidiTarget(t),
                  );
                }).toList(),
              ),
              const SizedBox(height: 6),
              Text(
                'Aktif: ${engine.activeMidiTargetDescription}',
                style: const TextStyle(fontSize: 11, color: Colors.white70),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 2. Audio Routing Mode
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFF101726),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE040FB).withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('AUDIO ROUTING (SAMPLE PADS & BACKING TRACK)',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: Color(0xFFE040FB))),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: StyleAudioRoutingMode.values.map((m) {
                  final sel = engine.audioRoutingMode == m;
                  return ChoiceChip(
                    key: ValueKey('style_menu_audio_${m.name}'),
                    selected: sel,
                    selectedColor: const Color(0xFFE040FB),
                    label: Text(
                      m.shortLabel,
                      style: TextStyle(fontWeight: FontWeight.w900, color: sel ? Colors.black : Colors.white),
                    ),
                    onSelected: (_) => engine.setAudioRoutingMode(m),
                  );
                }).toList(),
              ),
              const SizedBox(height: 6),
              Text(
                engine.audioRoutingMode.description,
                style: const TextStyle(fontSize: 11, color: Colors.white70),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 3. Background Style Play & Isolation
        SwitchListTile(
          tileColor: const Color(0xFF101726),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: Color(0xFF253450)),
          ),
          title: const Text('Background Style Play', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900)),
          subtitle: const Text(
            'Jika OFF, keluar dari tab STYLE otomatis menghentikan arranger & mengirim CC#123 (All Notes Off) pada Ch 9–16.',
            style: TextStyle(fontSize: 10.5, color: Colors.white60),
          ),
          value: engine.backgroundStylePlay,
          activeThumbColor: const Color(0xFF00E676),
          onChanged: engine.setBackgroundStylePlay,
        ),
      ],
    );
  }
}

// =============================================================================
// SHARED HEADER & SMALL TOGGLE
// =============================================================================

class _TabHeaderBanner extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color accent;
  final Widget? trailing;

  const _TabHeaderBanner({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accent,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF101726),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.45)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 520 && trailing != null;
          final headerRow = Row(
            children: [
              Icon(icon, color: accent, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: accent),
                    ),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5, color: Colors.white60),
                    ),
                  ],
                ),
              ),
              if (trailing != null && !isCompact) ...[
                const SizedBox(width: 8),
                trailing!,
              ],
            ],
          );
          if (!isCompact) return headerRow;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              headerRow,
              const SizedBox(height: 8),
              trailing!,
            ],
          );
        },
      ),
    );
  }
}

class _SmallToggle extends StatelessWidget {
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  const _SmallToggle({
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: onTap,
      child: Container(
        width: 26,
        height: 22,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? color : const Color(0xFF1B253A),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w900,
            color: active ? Colors.black : Colors.white70,
          ),
        ),
      ),
    );
  }
}

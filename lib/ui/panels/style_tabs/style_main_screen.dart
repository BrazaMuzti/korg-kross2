import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../arranger/audio_sample_router.dart';
import '../../../arranger/parsers/style_loader.dart';
import '../../../arranger/style_engine.dart';
import '../../../arranger/style_model.dart';
import '../../widgets/double_tap_reset_wrapper.dart';
import '../../widgets/knobs_and_graphs.dart';

/// **Tab 1 — `Layar Utama`** untuk tab mandiri **`STYLE` (Universal Style Arranger)**.
///
/// Tata letak responsif (Desktop/Tablet `>= 960px`: 3 kolom rapi; Tablet/HP `< 960px`: wrap/stack
/// bebas `RenderFlex overflow`):
/// - **A. Bagian Atas (3 Kolom):** `Assign & Source` | `Main Monitor` | `Main Dial & Tombol Kontrol`
/// - **B. Bagian Tengah (3 Kolom):** `Voice Type` | `Mini Mixer` | `Sampling Pads (Rec/Open/Stop)`
/// - **C. Bagian Bawah:** 15 Section + `[Sync Start/Stop/AutoFill/Maj-Min]` + `[Bank / Reg 1–10 / Memorize]`
/// - **D. Bagian Paling Bawah (`Expression Bar`):** `XY-Pad` + dropdown target X/Y + slider `Scale`, `Range Octave`, `Expression`.
class StyleMainScreen extends StatelessWidget {
  final ValueChanged<int> onJumpToTab;
  final VoidCallback onOpenMenuPopup;
  final VoidCallback onBackExit;

  const StyleMainScreen({
    super.key,
    required this.onJumpToTab,
    required this.onOpenMenuPopup,
    required this.onBackExit,
  });

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<StyleEngine>();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 960;
        final isMedium = constraints.maxWidth >= 640 && !isWide;

        return ListView(
          key: const ValueKey('style_main_listview'),
          padding: const EdgeInsets.all(8),
          children: [
            // =================================================================
            // A. BAGIAN ATAS (3 KOLOM: Kiri | Tengah | Kanan)
            // =================================================================
            if (isWide)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 28, child: _TopLeftAssignPanel(engine: engine)),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 42,
                      child: _TopCenterMainMonitor(
                        engine: engine,
                        onOpenScaleTab: () => onJumpToTab(6),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 30,
                      child: _TopRightDialAndControls(
                        engine: engine,
                        onBackExit: onBackExit,
                        onOpenMenuPopup: onOpenMenuPopup,
                        onOpenPresetTab: () => onJumpToTab(7),
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              _TopCenterMainMonitor(
                engine: engine,
                onOpenScaleTab: () => onJumpToTab(6),
              ),
              const SizedBox(height: 8),
              if (isMedium)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _TopLeftAssignPanel(engine: engine)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _TopRightDialAndControls(
                        engine: engine,
                        onBackExit: onBackExit,
                        onOpenMenuPopup: onOpenMenuPopup,
                        onOpenPresetTab: () => onJumpToTab(7),
                      ),
                    ),
                  ],
                )
              else ...[
                _TopRightDialAndControls(
                  engine: engine,
                  onBackExit: onBackExit,
                  onOpenMenuPopup: onOpenMenuPopup,
                  onOpenPresetTab: () => onJumpToTab(7),
                ),
                const SizedBox(height: 8),
                _TopLeftAssignPanel(engine: engine),
              ],
            ],

            if (engine.lastLoadError != null) ...[
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: Colors.redAccent.withValues(alpha: 0.65)),
                ),
                child: Text(
                  engine.lastLoadError!,
                  style: const TextStyle(fontSize: 11, color: Colors.redAccent, fontWeight: FontWeight.w700),
                ),
              ),
            ],

            const SizedBox(height: 8),

            // =================================================================
            // B. BAGIAN TENGAH (3 KOLOM: Voice Type | Mini Mixer | Sampling Pads)
            // =================================================================
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 24, child: _MidLeftVoiceTypeCard(engine: engine)),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 46,
                    child: _MidCenterMiniMixerCard(
                      engine: engine,
                      onOpenFullMixer: () => onJumpToTab(1),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(flex: 30, child: _MidRightSamplingPadsCard(engine: engine)),
                ],
              )
            else ...[
              _MidCenterMiniMixerCard(
                engine: engine,
                onOpenFullMixer: () => onJumpToTab(1),
              ),
              const SizedBox(height: 8),
              if (isMedium)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _MidLeftVoiceTypeCard(engine: engine)),
                    const SizedBox(width: 8),
                    Expanded(child: _MidRightSamplingPadsCard(engine: engine)),
                  ],
                )
              else ...[
                _MidLeftVoiceTypeCard(engine: engine),
                const SizedBox(height: 8),
                _MidRightSamplingPadsCard(engine: engine),
              ],
            ],

            const SizedBox(height: 8),

            // =================================================================
            // C. BAGIAN BAWAH: ARRANGER CONTROL (15 SECTION) + REGISTRATION 1-10
            // =================================================================
            _BottomArrangerAndRegistrationBar(engine: engine),
            const SizedBox(height: 8),

            // =================================================================
            // D. BAGIAN PALING BAWAH: EXPRESSION BAR (XY-PAD + SCALE / OCTAVE / EXPR)
            // =================================================================
            _ExpressionBottomBar(
              engine: engine,
              onOpenScaleTab: () => onJumpToTab(6),
            ),
          ],
        );
      },
    );
  }
}

// =============================================================================
// A1. ATAS KIRI — ASSIGN & SOURCE
// =============================================================================

class _TopLeftAssignPanel extends StatelessWidget {
  final StyleEngine engine;
  const _TopLeftAssignPanel({required this.engine});

  @override
  Widget build(BuildContext context) {
    const knobLabels = ['K1 Cut', 'K2 Res', 'K3 Atk', 'K4 Rel'];
    return _PanelBox(
      title: 'ASSIGN & SOURCE',
      icon: Icons.tune_rounded,
      accent: const Color(0xFF00E5FF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 4x Knob Assign + Master Assign
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.spaceEvenly,
            children: [
              for (var i = 0; i < 4; i++)
                RotaryKnob(
                  label: knobLabels[i],
                  size: 40,
                  value: engine.assignKnobs[i],
                  accentColor: const Color(0xFF00E5FF),
                  onChanged: (v) => engine.setAssignKnob(i, v),
                ),
              RotaryKnob(
                label: 'Master',
                size: 44,
                value: engine.masterAssign,
                accentColor: const Color(0xFFFFC107),
                onChanged: engine.setMasterAssign,
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Quick Source Selector Buttons: Main, Voice, Drum, KMP, KMP Dir, SF2, SF2 Bank, SF2 Dir
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: List.generate(StyleEngine.assignSources.length, (i) {
              final label = StyleEngine.assignSources[i];
              final selected = engine.selectedAssignSourceIndex == i;
              return InkWell(
                key: ValueKey('style_src_$label'),
                borderRadius: BorderRadius.circular(5),
                onTap: () => engine.setAssignSourceIndex(i),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  decoration: BoxDecoration(
                    color: selected ? const Color(0xFF00E5FF) : const Color(0xFF151E30),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: selected ? Colors.white : const Color(0xFF283652),
                    ),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w900,
                      color: selected ? Colors.black : Colors.white70,
                    ),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 8),
          // Slider Assign (1–10)
          SizedBox(
            height: 98,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(10, (i) {
                  final val = engine.assignSliders[i];
                  return Container(
                    width: 28,
                    margin: const EdgeInsets.only(right: 3),
                    child: Column(
                      children: [
                        Text(
                          '${val.round()}',
                          style: const TextStyle(fontSize: 8, color: Colors.white60, fontWeight: FontWeight.w700),
                        ),
                        Expanded(
                          child: DoubleTapResetWrapper(
                            tooltip: 'Double-klik reset Slider ${i + 1}',
                            onReset: () => engine.setAssignSlider(i, 100),
                            child: RotatedBox(
                              quarterTurns: 3,
                              child: SliderTheme(
                                data: const SliderThemeData(
                                  trackHeight: 3,
                                  thumbShape: RoundSliderThumbShape(enabledThumbRadius: 5),
                                  overlayShape: RoundSliderOverlayShape(overlayRadius: 9),
                                  activeTrackColor: Color(0xFF00E5FF),
                                  inactiveTrackColor: Color(0xFF233048),
                                  thumbColor: Colors.white,
                                ),
                                child: Slider(
                                  value: val,
                                  min: 0,
                                  max: 127,
                                  onChanged: (v) => engine.setAssignSlider(i, v),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Text(
                          'S${i + 1}',
                          style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF)),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// A2. ATAS TENGAH — MAIN MONITOR (Multi-View + Status Bar + MIDI LEDs & Spectrum)
// =============================================================================

class _TopCenterMainMonitor extends StatelessWidget {
  final StyleEngine engine;
  final VoidCallback onOpenScaleTab;

  const _TopCenterMainMonitor({
    required this.engine,
    required this.onOpenScaleTab,
  });

  Future<void> _pickStyleFile(BuildContext context) async {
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

  Future<void> _pickCustomImage(BuildContext context) async {
    final result = await FilePicker.pickFiles(
      dialogTitle: 'Pilih Gambar Monitor Custom (PNG / JPG / WEBP)',
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
    );
    if (result.isEmpty) return;
    final p = result.first.path;
    if (p != null && p.isNotEmpty) {
      engine.setMonitorImageTheme('Custom Image', customPath: p);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isFill7Live = engine.isFillChord7ActiveNow;
    final beatsInBar = engine.style.timeSigNumerator.clamp(2, 8);

    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0E1B2E), Color(0xFF09101C)],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: engine.isPlaying
              ? const Color(0xFF00E5FF)
              : const Color(0xFF2B3D5E),
          width: 1.3,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. BARIS ATAS: Style + Voice L / R1 / R2 + Scale + Mode Switch
          Wrap(
            spacing: 5,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              InkWell(
                key: const ValueKey('style_load_btn'),
                borderRadius: BorderRadius.circular(6),
                onTap: () => _pickStyleFile(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF172740),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: const Color(0xFFFFC107).withValues(alpha: 0.7)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.folder_open, size: 12, color: Color(0xFFFFC107)),
                      const SizedBox(width: 4),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 160),
                        child: Text(
                          'Style: ${engine.style.name}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: Color(0xFFFFC107)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              _VoiceTag(label: 'L', value: engine.voiceLeft, color: const Color(0xFF40C4FF)),
              _VoiceTag(label: 'R1', value: engine.voiceRight1, color: const Color(0xFF00E676)),
              _VoiceTag(label: 'R2', value: engine.voiceRight2, color: const Color(0xFFE040FB)),
              InkWell(
                borderRadius: BorderRadius.circular(5),
                onTap: onOpenScaleTab,
                child: _VoiceTag(
                  label: 'Scale',
                  value: engine.activeScalePreset,
                  color: engine.hasCustomScaleTuning ? const Color(0xFFFFC107) : Colors.white70,
                ),
              ),
              // Multi-View Monitor Switch (Mode 1: Panggung | Mode 2: Gambar)
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF131D30),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: const Color(0xFF283956)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _MonitorModeBtn(
                      key: const ValueKey('style_monitor_mode_stage'),
                      icon: Icons.stadium_rounded,
                      label: 'Panggung',
                      selected: engine.monitorViewMode == 0,
                      onTap: () => engine.setMonitorViewMode(0),
                    ),
                    _MonitorModeBtn(
                      key: const ValueKey('style_monitor_mode_image'),
                      icon: Icons.image_rounded,
                      label: 'Gambar',
                      selected: engine.monitorViewMode == 1,
                      onTap: () => engine.setMonitorViewMode(1),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // 2. TENGAH: MULTI-VIEW MONITOR (Mode 1: Panggung | Mode 2: Gambar)
          Container(
            constraints: const BoxConstraints(minHeight: 112),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF070C15),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isFill7Live ? const Color(0xFFE040FB) : const Color(0xFF1E3252),
              ),
            ),
            child: engine.monitorViewMode == 0
                ? Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Beat LEDs + Active Section Badge + Chord Display Besar
                      Row(
                        children: [
                          // Beat/Bar Indicator
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF16253D),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  engine.activeSection.displayName.toUpperCase(),
                                  style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF)),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: List.generate(beatsInBar, (i) {
                                  final active = engine.isPlaying && engine.currentBeat == (i + 1);
                                  return Container(
                                    width: 11,
                                    height: 11,
                                    margin: const EdgeInsets.only(right: 4),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: active
                                          ? (i == 0 ? const Color(0xFFFF5252) : const Color(0xFF00E676))
                                          : const Color(0xFF1E2B40),
                                      border: Border.all(color: Colors.white24, width: 0.7),
                                    ),
                                  );
                                }),
                              ),
                            ],
                          ),
                          const Spacer(),
                          // Chord Display Besar
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (isFill7Live)
                                Container(
                                  margin: const EdgeInsets.only(right: 8),
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE040FB),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    '7th FILL',
                                    style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Colors.black),
                                  ),
                                ),
                              Text(
                                engine.chordDisplayText,
                                key: const ValueKey('style_chord_display'),
                                style: TextStyle(
                                  fontSize: 34,
                                  height: 1.0,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.6,
                                  color: isFill7Live ? const Color(0xFFE040FB) : const Color(0xFF00E5FF),
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                engine.style.brand.label,
                                style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFFFFC107)),
                              ),
                              Text(
                                '${engine.style.timeSigNumerator}/${engine.style.timeSigDenominator}',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: Colors.white70),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Visualizer Split Bar (Left Chord Zone vs Right Melody Zone)
                      _SplitVisualizerBar(
                        splitPoint: engine.splitPoint,
                        splitName: engine.splitPointName,
                        splitEnabled: engine.splitOn,
                      ),
                    ],
                  )
                : _MonitorImageModeView(
                    engine: engine,
                    onPickCustomImage: () => _pickCustomImage(context),
                  ),
          ),
          const SizedBox(height: 8),

          // 3. BAWAH 1 (STATUS BAR): Tempo, Measure, Beat, Transpose, Octave, Chord
          Wrap(
            spacing: 6,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            children: [
              _StatusReadout(
                label: 'TEMPO',
                value: '${engine.bpm.round()}',
                valueKey: const ValueKey('style_bpm_text'),
                color: const Color(0xFF00E5FF),
              ),
              _StatusReadout(label: 'MEASURE', value: '${engine.currentBar}', color: Colors.white),
              _StatusReadout(label: 'BEAT', value: '${engine.currentBeat}/${engine.style.timeSigNumerator}', color: const Color(0xFF00E676)),
              _StatusReadout(
                label: 'TRANSPOSE',
                value: engine.transpose > 0 ? '+${engine.transpose}' : '${engine.transpose}',
                color: const Color(0xFFFFC107),
              ),
              _StatusReadout(
                label: 'OCTAVE',
                value: engine.octaveShift > 0 ? '+${engine.octaveShift}' : '${engine.octaveShift}',
                color: const Color(0xFF40C4FF),
              ),
              _StatusReadout(label: 'CHORD', value: engine.chordDisplayText, color: const Color(0xFFE040FB)),
            ],
          ),
          const SizedBox(height: 8),

          // 4. BAWAH 2 (MIDI CHANNELS 1–16 + L/R1/R2 LEDs & SPECTRUM ANALYZER)
          _MidiLedsAndSpectrumBar(engine: engine),
        ],
      ),
    );
  }
}

class _SplitVisualizerBar extends StatelessWidget {
  final int splitPoint;
  final String splitName;
  final bool splitEnabled;

  const _SplitVisualizerBar({
    required this.splitPoint,
    required this.splitName,
    required this.splitEnabled,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = ((splitPoint - 36) / 48.0).clamp(0.18, 0.82);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                splitEnabled ? 'LEFT ACMP (≤ $splitName)' : 'FULL KEYBOARD',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFF40C4FF)),
              ),
            ),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                'SPLIT: $splitName ($splitPoint)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFFFFC107)),
              ),
            ),
            const SizedBox(width: 4),
            const Flexible(
              child: Text(
                'UPPER R1 / R2',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFF00E676)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 10,
            child: Row(
              children: [
                Expanded(
                  flex: (ratio * 100).round(),
                  child: Container(
                    color: splitEnabled ? const Color(0xFF00B0FF) : const Color(0xFF00E676),
                  ),
                ),
                Container(width: 2, color: const Color(0xFFFFC107)),
                Expanded(
                  flex: ((1.0 - ratio) * 100).round(),
                  child: Container(color: const Color(0xFF00E676)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _MonitorImageModeView extends StatelessWidget {
  final StyleEngine engine;
  final VoidCallback onPickCustomImage;

  const _MonitorImageModeView({
    required this.engine,
    required this.onPickCustomImage,
  });

  @override
  Widget build(BuildContext context) {
    final customPath = engine.customMonitorImagePath;
    final hasCustomFile = engine.monitorImageTheme == 'Custom Image' &&
        customPath != null &&
        File(customPath).existsSync();

    final iconData = switch (engine.monitorImageTheme) {
      'Grand Piano' => Icons.piano_rounded,
      'Acoustic Guitar' => Icons.music_note_rounded,
      'Drum Kit' => Icons.album_rounded,
      'Orchestra' => Icons.spatial_audio_off_rounded,
      _ => Icons.surround_sound_rounded,
    };

    return Row(
      children: [
        Container(
          width: 92,
          height: 86,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF1A2D4F), Color(0xFF2D1942)]),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF00E5FF).withValues(alpha: 0.6)),
          ),
          clipBehavior: Clip.antiAlias,
          child: hasCustomFile
              ? Image.file(File(customPath), fit: BoxFit.cover)
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(iconData, size: 36, color: const Color(0xFF00E5FF)),
                    const SizedBox(height: 3),
                    Text(
                      engine.monitorImageTheme,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                  ],
                ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${engine.style.name} · ${engine.chordDisplayText}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF)),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final t in const ['Stage Rig', 'Grand Piano', 'Acoustic Guitar', 'Drum Kit', 'Orchestra'])
                    InkWell(
                      onTap: () => engine.setMonitorImageTheme(t),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: engine.monitorImageTheme == t ? const Color(0xFF00E5FF) : const Color(0xFF152036),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          t,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            color: engine.monitorImageTheme == t ? Colors.black : Colors.white70,
                          ),
                        ),
                      ),
                    ),
                  InkWell(
                    onTap: onPickCustomImage,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF281D38),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: const Color(0xFFE040FB)),
                      ),
                      child: const Text(
                        '+ Custom',
                        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFFE040FB)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MidiLedsAndSpectrumBar extends StatelessWidget {
  final StyleEngine engine;
  const _MidiLedsAndSpectrumBar({required this.engine});

  @override
  Widget build(BuildContext context) {
    final activity = engine.channelActivity;
    const labels = [
      '1', '2', '3', '4', '5', '6', '7', '8',
      '9', '10', '11', '12', '13', '14', '15', '16',
      'L', 'R1', 'R2',
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFF080D16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF1B2942)),
      ),
      child: Column(
        children: [
          // Spectrum Analyzer Bars (19 bands matching Ch 1–16, L, R1, R2)
          SizedBox(
            height: 22,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(labels.length, (i) {
                final lvl = engine.isPlaying
                    ? (activity[i] > 0.05
                        ? activity[i]
                        : (i >= 8 && i <= 15 ? (0.15 + ((engine.currentBeat + i) % 4) * 0.14) : 0.08))
                    : activity[i].clamp(0.08, 1.0);
                final color = i >= 16
                    ? const Color(0xFF00E676)
                    : (i == 8 || i == 9
                        ? const Color(0xFFFF5252)
                        : (i == 10 ? const Color(0xFFFFC107) : const Color(0xFF00E5FF)));
                return Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    height: (lvl * 20).clamp(2.0, 20.0),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: engine.isPlaying || activity[i] > 0.1 ? 0.9 : 0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 3),
          // MIDI LED Labels 1–16 + L, R1, R2
          Row(
            children: List.generate(labels.length, (i) {
              final lit = activity[i] > 0.15 || (engine.isPlaying && i >= 8 && i <= 15);
              return Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: lit ? const Color(0xFF00E676) : const Color(0xFF233048),
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      labels[i],
                      style: TextStyle(
                        fontSize: 7.5,
                        fontWeight: FontWeight.w900,
                        color: lit ? Colors.white : Colors.white38,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// A3. ATAS KANAN — MAIN DIAL & GRID TOMBOL KONTROL BERKATEGORI
// =============================================================================

class _TopRightDialAndControls extends StatelessWidget {
  final StyleEngine engine;
  final VoidCallback onBackExit;
  final VoidCallback onOpenMenuPopup;
  final VoidCallback onOpenPresetTab;

  const _TopRightDialAndControls({
    required this.engine,
    required this.onBackExit,
    required this.onOpenMenuPopup,
    required this.onOpenPresetTab,
  });

  @override
  Widget build(BuildContext context) {
    return _PanelBox(
      title: 'MAIN DIAL & CONTROL',
      icon: Icons.dialpad_rounded,
      accent: const Color(0xFFFFC107),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Cluster Utama: Knob Utama Besar + +/- + Play/Stop + Back/Exit + Panic
          Row(
            children: [
              RotaryKnob(
                label: 'DIAL ${engine.bpm.round()}',
                size: 56,
                min: 40,
                max: 240,
                value: engine.bpm,
                accentColor: const Color(0xFFFFC107),
                onChanged: engine.setMainDialValue,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    _MiniActionBtn(
                      icon: Icons.remove,
                      label: '-',
                      color: const Color(0xFF1F2B42),
                      onTap: () => engine.stepMainDial(-1),
                    ),
                    _MiniActionBtn(
                      icon: Icons.add,
                      label: '+',
                      color: const Color(0xFF1F2B42),
                      onTap: () => engine.stepMainDial(1),
                    ),
                    _MiniActionBtn(
                      key: const ValueKey('style_start_stop_btn'),
                      icon: engine.isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded,
                      label: engine.isPlaying ? 'Stop' : 'Play',
                      color: engine.isPlaying ? const Color(0xFFFF5252) : const Color(0xFF00E676),
                      darkText: true,
                      onTap: engine.toggleStartStop,
                    ),
                    _MiniActionBtn(
                      icon: Icons.exit_to_app_rounded,
                      label: 'Exit',
                      color: const Color(0xFF28344C),
                      onTap: onBackExit,
                    ),
                    _MiniActionBtn(
                      key: const ValueKey('style_panic_btn'),
                      icon: Icons.warning_amber_rounded,
                      label: 'Panic',
                      color: const Color(0xFFD50000),
                      onTap: engine.panic,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Grid Tombol Berkategori (dengan ikon ringkas)
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              _CatToggleBtn(
                key: const ValueKey('style_acmp_btn'),
                icon: Icons.queue_music,
                label: 'Chord',
                active: engine.acmpOn,
                color: const Color(0xFF00E5FF),
                onTap: engine.toggleAcmp,
              ),
              _CatToggleBtn(
                key: const ValueKey('style_chord_hold_btn'),
                icon: Icons.lock_outline,
                label: 'Hold',
                active: engine.chordHold,
                color: const Color(0xFF40C4FF),
                onTap: engine.toggleChordHold,
              ),
              _CatToggleBtn(
                icon: Icons.layers,
                label: 'Dual',
                active: engine.layerDualOn,
                color: const Color(0xFF00E676),
                onTap: engine.toggleLayerDual,
              ),
              _CatToggleBtn(
                icon: Icons.call_split,
                label: 'Split',
                active: engine.splitOn,
                color: const Color(0xFFFFC107),
                onTap: engine.toggleSplit,
              ),
              _CatToggleBtn(
                icon: Icons.av_timer,
                label: 'Metro',
                active: engine.metronomeOn,
                color: const Color(0xFF00E676),
                onTap: engine.toggleMetronome,
              ),
              _CatToggleBtn(
                key: const ValueKey('style_tempo_lock_btn'),
                icon: Icons.lock_clock,
                label: 'T.Lock',
                active: engine.tempoLock,
                color: const Color(0xFFFFAB40),
                onTap: engine.toggleTempoLock,
              ),
              _CatToggleBtn(
                icon: Icons.volume_off,
                label: 'ClickOff',
                active: engine.clickOff,
                color: const Color(0xFFFF5252),
                onTap: engine.toggleClickOff,
              ),
              _CatToggleBtn(
                icon: Icons.swap_vert,
                label: 'Tr:${engine.transpose}',
                active: engine.transpose != 0,
                color: const Color(0xFFFFC107),
                onTap: () => engine.setTranspose(engine.transpose >= 6 ? -6 : engine.transpose + 1),
              ),
              _CatToggleBtn(
                icon: Icons.unfold_more,
                label: 'Oct:${engine.octaveShift}',
                active: engine.octaveShift != 0,
                color: const Color(0xFF40C4FF),
                onTap: () => engine.setOctaveShift(engine.octaveShift >= 2 ? -2 : engine.octaveShift + 1),
              ),
              _CatToggleBtn(
                icon: Icons.auto_awesome,
                label: 'Arp',
                active: engine.arpeggiatorOn,
                color: const Color(0xFFE040FB),
                onTap: engine.toggleArpeggiator,
              ),
              _CatToggleBtn(
                icon: Icons.auto_fix_high,
                label: 'FX',
                active: engine.fxOn,
                color: const Color(0xFF00E5FF),
                onTap: engine.toggleFx,
              ),
              _CatToggleBtn(
                icon: Icons.do_not_disturb_alt,
                label: 'NoAcc',
                active: engine.noAccOn,
                color: const Color(0xFFFF5252),
                onTap: engine.toggleNoAcc,
              ),
              _CatToggleBtn(
                icon: Icons.music_note,
                label: 'Acc',
                active: engine.accOn,
                color: const Color(0xFF00E676),
                onTap: engine.toggleAcc,
              ),
              _CatToggleBtn(
                icon: Icons.graphic_eq,
                label: 'Orient',
                active: engine.orientOn,
                color: const Color(0xFFFFC107),
                onTap: engine.toggleOrient,
              ),
              _CatToggleBtn(
                icon: Icons.public,
                label: 'World',
                active: engine.worldOn,
                color: const Color(0xFF40C4FF),
                onTap: engine.toggleWorld,
              ),
              _CatToggleBtn(
                icon: Icons.library_music,
                label: 'SF2 Kit',
                active: engine.activeKitPreset == 'SF2 Kit',
                color: const Color(0xFFB388FF),
                onTap: () => engine.setActiveKitPreset('SF2 Kit'),
              ),
              _CatToggleBtn(
                icon: Icons.album,
                label: 'Kit1',
                active: engine.activeKitPreset == 'Kit1',
                color: const Color(0xFFB388FF),
                onTap: () => engine.setActiveKitPreset('Kit1'),
              ),
              _CatToggleBtn(
                icon: Icons.folder,
                label: 'StyleDir',
                active: false,
                color: const Color(0xFFFFC107),
                onTap: onOpenPresetTab,
              ),
              _CatToggleBtn(
                icon: Icons.person,
                label: 'User',
                active: engine.activeKitPreset == 'User',
                color: const Color(0xFF00E5FF),
                onTap: () => engine.setActiveKitPreset('User'),
              ),
              _CatToggleBtn(
                key: const ValueKey('style_quick_menu_popup_btn'),
                icon: Icons.settings,
                label: 'Menu',
                active: true,
                color: const Color(0xFFE040FB),
                onTap: onOpenMenuPopup,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// B1. TENGAH KIRI — VOICE TYPE
// =============================================================================

class _MidLeftVoiceTypeCard extends StatelessWidget {
  final StyleEngine engine;
  const _MidLeftVoiceTypeCard({required this.engine});

  static IconData _iconForVoice(String v) => switch (v) {
        'Piano' => Icons.piano,
        'E.Piano' => Icons.electric_bolt,
        'Organ' => Icons.view_column,
        'Guitar' => Icons.music_note,
        'Strings' => Icons.waves,
        'Brass' => Icons.campaign,
        'Synth' => Icons.memory,
        'Ethnic' => Icons.public,
        'Choir' => Icons.record_voice_over,
        'Bass' => Icons.graphic_eq,
        'Drum Kit' => Icons.album,
        _ => Icons.blur_on,
      };

  @override
  Widget build(BuildContext context) {
    return _PanelBox(
      title: 'VOICE TYPE',
      icon: Icons.piano_rounded,
      accent: const Color(0xFF40C4FF),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: StyleEngine.voiceTypes.map((v) {
          final selected = engine.selectedVoiceType == v;
          return InkWell(
            key: ValueKey('style_voice_type_$v'),
            borderRadius: BorderRadius.circular(6),
            onTap: () => engine.selectVoiceType(v),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
              decoration: BoxDecoration(
                color: selected ? const Color(0xFF40C4FF) : const Color(0xFF141D2E),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: selected ? Colors.white : const Color(0xFF283652)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_iconForVoice(v), size: 12, color: selected ? Colors.black : const Color(0xFF40C4FF)),
                  const SizedBox(width: 4),
                  Text(
                    v,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      color: selected ? Colors.black : Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// =============================================================================
// B2. TENGAH TENGAH — MINI MIXER (Shortcut ke Tab Volume Full Mixer)
// =============================================================================

class _MidCenterMiniMixerCard extends StatelessWidget {
  final StyleEngine engine;
  final VoidCallback onOpenFullMixer;

  const _MidCenterMiniMixerCard({
    required this.engine,
    required this.onOpenFullMixer,
  });

  @override
  Widget build(BuildContext context) {
    return _PanelBox(
      title: 'MINI MIXER',
      icon: Icons.equalizer_rounded,
      accent: const Color(0xFF00E676),
      trailing: InkWell(
        key: const ValueKey('style_open_full_mixer_btn'),
        borderRadius: BorderRadius.circular(5),
        onTap: onOpenFullMixer,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFF00E676).withValues(alpha: 0.18),
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: const Color(0xFF00E676)),
          ),
          child: const Text(
            'Full Mixer (16-Ch) ↗',
            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF00E676)),
          ),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: List.generate(engine.mixerStrips.length, (i) {
            final strip = engine.mixerStrips[i];
            final accent = strip.id == 'upper'
                ? const Color(0xFF40C4FF)
                : (strip.id == 'drum' || strip.id == 'perc'
                    ? const Color(0xFFFF5252)
                    : (strip.id == 'bass' ? const Color(0xFF00E676) : const Color(0xFFE040FB)));
            return Container(
              width: 64,
              margin: const EdgeInsets.only(right: 5),
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFF131B2B),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: strip.muted ? Colors.white12 : accent.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    strip.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w900,
                      color: strip.muted ? Colors.white38 : accent,
                    ),
                  ),
                  Text(
                    '${strip.volume}',
                    style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Colors.white),
                  ),
                  DoubleTapResetWrapper(
                    tooltip: 'Double-klik reset ${strip.label}',
                    onReset: () => engine.setMixerVolume(i, 100),
                    child: SizedBox(
                      height: 76,
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: SliderTheme(
                          data: SliderThemeData(
                            trackHeight: 3.5,
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                            overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                            activeTrackColor: strip.muted ? Colors.white24 : accent,
                            inactiveTrackColor: const Color(0xFF253147),
                            thumbColor: Colors.white,
                          ),
                          child: Slider(
                            value: strip.volume.toDouble(),
                            min: 0,
                            max: 127,
                            onChanged: (v) => engine.setMixerVolume(i, v.round()),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _TinyPill(
                        label: 'M',
                        active: strip.muted,
                        color: const Color(0xFFFF5252),
                        onTap: () => engine.toggleMixerMute(i),
                      ),
                      const SizedBox(width: 3),
                      _TinyPill(
                        label: 'S',
                        active: strip.solo,
                        color: const Color(0xFFFFC107),
                        onTap: () => engine.toggleMixerSolo(i),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }
}

// =============================================================================
// B3. TENGAH KANAN — SAMPLING PADS (Rec / Open / Stop)
// =============================================================================

class _MidRightSamplingPadsCard extends StatelessWidget {
  final StyleEngine engine;
  const _MidRightSamplingPadsCard({required this.engine});

  Future<void> _openAudioSample(BuildContext context) async {
    final result = await FilePicker.pickFiles(
      dialogTitle: 'Open Sample Audio (WAV / OGG / MP3 / FLAC)',
      type: FileType.custom,
      allowedExtensions: AudioSampleRouter.supportedAudioExtensions,
    );
    if (result.isEmpty) return;
    final path = result.first.path;
    if (path == null || path.isEmpty) return;
    // Isi slot pad kosong pertama (atau Pad 1)
    var slot = engine.samplePads.indexWhere((p) => !p.hasAudioFile);
    if (slot < 0) slot = 0;
    engine.assignSamplePadFile(slot, filePath: path, label: result.first.name);
  }

  @override
  Widget build(BuildContext context) {
    final pads = engine.samplePads.take(8).toList();
    return _PanelBox(
      title: 'SAMPLING PADS',
      icon: Icons.grid_view_rounded,
      accent: const Color(0xFFE040FB),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _MiniActionBtn(
            key: const ValueKey('style_pad_rec_btn'),
            icon: Icons.fiber_manual_record,
            label: 'Rec',
            color: engine.samplePadRecording ? const Color(0xFFFF1744) : const Color(0xFF281A24),
            onTap: engine.toggleSamplePadRecording,
          ),
          const SizedBox(width: 3),
          _MiniActionBtn(
            key: const ValueKey('style_pad_open_btn'),
            icon: Icons.folder_open,
            label: 'Open',
            color: const Color(0xFF1F2B42),
            onTap: () => _openAudioSample(context),
          ),
          const SizedBox(width: 3),
          _MiniActionBtn(
            key: const ValueKey('style_pad_stop_btn'),
            icon: Icons.stop_rounded,
            label: 'Stop',
            color: const Color(0xFF3A1F28),
            onTap: engine.stopAllSamplePads,
          ),
        ],
      ),
      child: GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          mainAxisSpacing: 5,
          crossAxisSpacing: 5,
          childAspectRatio: 1.55,
        ),
        itemCount: pads.length,
        itemBuilder: (_, i) {
          final pad = pads[i];
          return InkWell(
            key: ValueKey('style_sample_pad_${i + 1}'),
            borderRadius: BorderRadius.circular(7),
            onTap: () => pad.isPlaying ? engine.stopSamplePad(i) : engine.triggerSamplePad(i),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              decoration: BoxDecoration(
                color: pad.isPlaying ? const Color(0xFFE040FB) : const Color(0xFF161F32),
                borderRadius: BorderRadius.circular(7),
                border: Border.all(
                  color: pad.isPlaying
                      ? Colors.white
                      : (pad.hasAudioFile ? const Color(0xFF00E5FF) : const Color(0xFF2C3B58)),
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                pad.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                  color: pad.isPlaying ? Colors.black : Colors.white,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// =============================================================================
// C. BAGIAN BAWAH — ARRANGER CONTROL (15 SECTION) & REGISTRATION MEMORY 1–10
// =============================================================================

class _BottomArrangerAndRegistrationBar extends StatelessWidget {
  final StyleEngine engine;
  const _BottomArrangerAndRegistrationBar({required this.engine});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1420),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF24324D)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // 15 Sections in 4 groups
          _SectionCluster(
            title: 'INTRO',
            accent: const Color(0xFF40C4FF),
            sections: const [StyleSectionId.intro1, StyleSectionId.intro2, StyleSectionId.intro3],
            engine: engine,
          ),
          _SectionCluster(
            title: 'MAIN',
            accent: const Color(0xFF00E676),
            sections: const [
              StyleSectionId.mainA,
              StyleSectionId.mainB,
              StyleSectionId.mainC,
              StyleSectionId.mainD,
            ],
            engine: engine,
          ),
          _SectionCluster(
            title: 'FILL & BREAK',
            accent: const Color(0xFFFFC107),
            sections: const [
              StyleSectionId.fillA,
              StyleSectionId.fillB,
              StyleSectionId.fillC,
              StyleSectionId.fillD,
              StyleSectionId.breakFill,
            ],
            engine: engine,
          ),
          _SectionCluster(
            title: 'ENDING',
            accent: const Color(0xFFFF5252),
            sections: const [StyleSectionId.ending1, StyleSectionId.ending2, StyleSectionId.ending3],
            engine: engine,
          ),

          // Aksi Arranger: [Sync Start] [Sync Stop] [AutoFill] [Maj-Min] [Fill 7th]
          Container(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 5),
            decoration: BoxDecoration(
              color: const Color(0xFF131B2B),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: const Color(0xFF2A3955)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('ARRANGER', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF))),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    _ArrangerActionBtn(
                      key: const ValueKey('style_sync_start_btn'),
                      label: 'Sync Start',
                      active: engine.syncStart,
                      color: const Color(0xFF00E676),
                      onTap: engine.toggleSyncStart,
                    ),
                    _ArrangerActionBtn(
                      key: const ValueKey('style_sync_stop_btn'),
                      label: 'Sync Stop',
                      active: engine.syncStop,
                      color: const Color(0xFFFF5252),
                      onTap: engine.toggleSyncStop,
                    ),
                    _ArrangerActionBtn(
                      key: const ValueKey('style_auto_fill_btn'),
                      label: 'AutoFill',
                      active: engine.autoFill,
                      color: const Color(0xFFFFC107),
                      onTap: engine.toggleAutoFill,
                    ),
                    _ArrangerActionBtn(
                      key: const ValueKey('style_maj_min_btn'),
                      label: 'Maj-Min',
                      active: engine.majMinMinorMode,
                      color: const Color(0xFF40C4FF),
                      onTap: engine.toggleMajMinMode,
                    ),
                    _ArrangerActionBtn(
                      key: const ValueKey('style_fill7_btn'),
                      label: 'Fill 7th',
                      active: engine.fillChord7Enabled,
                      color: const Color(0xFFE040FB),
                      onTap: engine.toggleFillChord7,
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Memory: [Bank] [Registration Memory 1–10] [Memorize]
          Container(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 5),
            decoration: BoxDecoration(
              color: const Color(0xFF131B2B),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: const Color(0xFFFFC107).withValues(alpha: 0.4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'REGISTRATION MEMORY · BANK ${engine.registrationBank}',
                  style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Color(0xFFFFC107)),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _ArrangerActionBtn(
                      key: const ValueKey('style_reg_bank_btn'),
                      label: 'Bank ${engine.registrationBank}',
                      active: true,
                      color: const Color(0xFF283652),
                      textColor: const Color(0xFFFFC107),
                      onTap: engine.cycleRegistrationBank,
                    ),
                    ...List.generate(10, (i) {
                      final hasSaved = engine.registrations[i] != null;
                      final active = engine.activeRegistrationIndex == i;
                      return InkWell(
                        key: ValueKey('style_reg_${i + 1}'),
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => engine.recallRegistration(i),
                        onLongPress: () => engine.storeRegistration(i),
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 34),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: engine.memorizeModeArmed
                                ? const Color(0xFFFF5252).withValues(alpha: 0.25)
                                : (active
                                    ? const Color(0xFFFFC107)
                                    : (hasSaved ? const Color(0xFF22304C) : const Color(0xFF151E30))),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: active
                                  ? Colors.white
                                  : (hasSaved ? const Color(0xFFFFC107) : const Color(0xFF2C3B58)),
                            ),
                          ),
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: active ? Colors.black : (hasSaved ? Colors.white : Colors.white54),
                            ),
                          ),
                        ),
                      );
                    }),
                    _ArrangerActionBtn(
                      key: const ValueKey('style_reg_mem_toggle'),
                      label: engine.memorizeModeArmed ? 'Save...' : 'Memorize',
                      active: engine.memorizeModeArmed,
                      color: const Color(0xFFFF5252),
                      onTap: engine.toggleMemorizeMode,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// D. BAGIAN PALING BAWAH — EXPRESSION BAR (XY-PAD + SCALE / OCTAVE / EXPR)
// =============================================================================

class _ExpressionBottomBar extends StatelessWidget {
  final StyleEngine engine;
  final VoidCallback onOpenScaleTab;

  const _ExpressionBottomBar({
    required this.engine,
    required this.onOpenScaleTab,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1420),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF24324D)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Interactive XY-Pad + X/Y Target Dropdowns
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _InteractiveXyPad(
                key: const ValueKey('style_xy_pad'),
                x: engine.xyX,
                y: engine.xyY,
                onChanged: engine.setXyPad,
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 155,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('XY-PAD TARGETS', style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF))),
                    const SizedBox(height: 4),
                    _CompactDropdown(
                      prefix: 'X:',
                      value: engine.xyTargetX,
                      items: StyleEngine.xyTargets,
                      onChanged: engine.setXyTargetX,
                    ),
                    const SizedBox(height: 4),
                    _CompactDropdown(
                      prefix: 'Y:',
                      value: engine.xyTargetY,
                      items: StyleEngine.xyTargets,
                      onChanged: engine.setXyTargetY,
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Quick Sliders: Scale, Range Octave, Expression
          SizedBox(
            width: 195,
            child: _QuickExprSlider(
              label: 'Scale (${engine.activeScalePreset})',
              valueText: '${engine.scaleTuningCents[4]}¢',
              value: (engine.scaleTuningCents[4] + 50).toDouble(),
              min: 0,
              max: 100,
              accent: const Color(0xFFFFC107),
              onLabelTap: onOpenScaleTab,
              onChanged: (v) => engine.setScaleNoteCents(4, (v - 50).round()),
            ),
          ),
          SizedBox(
            width: 175,
            child: _QuickExprSlider(
              label: 'Range Octave',
              valueText: '${engine.rangeOctave} Oct',
              value: engine.rangeOctave.toDouble(),
              min: 1,
              max: 4,
              divisions: 3,
              accent: const Color(0xFF40C4FF),
              onChanged: (v) => engine.setRangeOctave(v.round()),
            ),
          ),
          SizedBox(
            width: 195,
            child: _QuickExprSlider(
              label: 'Expression (CC#11)',
              valueText: '${engine.expressionLevel.round()}',
              value: engine.expressionLevel,
              min: 0,
              max: 127,
              accent: const Color(0xFFE040FB),
              onChanged: engine.setExpressionLevel,
            ),
          ),
        ],
      ),
    );
  }
}

class _InteractiveXyPad extends StatelessWidget {
  final double x;
  final double y;
  final void Function(double x, double y) onChanged;

  const _InteractiveXyPad({
    super.key,
    required this.x,
    required this.y,
    required this.onChanged,
  });

  void _update(Offset local, Size size) {
    final nx = (local.dx / size.width).clamp(0.0, 1.0);
    final ny = (1.0 - (local.dy / size.height)).clamp(0.0, 1.0);
    onChanged(nx, ny);
  }

  @override
  Widget build(BuildContext context) {
    const size = Size(92, 74);
    return GestureDetector(
      onPanDown: (d) => _update(d.localPosition, size),
      onPanUpdate: (d) => _update(d.localPosition, size),
      child: Container(
        width: size.width,
        height: size.height,
        decoration: BoxDecoration(
          color: const Color(0xFF070C15),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF00E5FF), width: 1.1),
        ),
        child: CustomPaint(
          painter: _XyPadPainter(x: x, y: y),
        ),
      ),
    );
  }
}

class _XyPadPainter extends CustomPainter {
  final double x;
  final double y;
  _XyPadPainter({required this.x, required this.y});

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = Colors.white12
      ..strokeWidth = 0.8;
    canvas.drawLine(Offset(size.width / 2, 0), Offset(size.width / 2, size.height), gridPaint);
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), gridPaint);

    final pt = Offset(x * size.width, (1.0 - y) * size.height);
    final crossPaint = Paint()
      ..color = const Color(0xFF00E5FF).withValues(alpha: 0.4)
      ..strokeWidth = 1.0;
    canvas.drawLine(Offset(pt.dx, 0), Offset(pt.dx, size.height), crossPaint);
    canvas.drawLine(Offset(0, pt.dy), Offset(size.width, pt.dy), crossPaint);

    canvas.drawCircle(pt, 7, Paint()..color = const Color(0xFF00E5FF).withValues(alpha: 0.35));
    canvas.drawCircle(pt, 4, Paint()..color = const Color(0xFF00E5FF));
  }

  @override
  bool shouldRepaint(covariant _XyPadPainter oldDelegate) => oldDelegate.x != x || oldDelegate.y != y;
}

// =============================================================================
// SHARED COMPACT SUB-WIDGETS
// =============================================================================

class _PanelBox extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color accent;
  final Widget? trailing;
  final Widget child;

  const _PanelBox({
    required this.title,
    required this.icon,
    required this.accent,
    this.trailing,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF0E1420),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: accent),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.6, color: accent),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 6),
          child,
        ],
      ),
    );
  }
}

class _VoiceTag extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _VoiceTag({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF131D30),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        '$label: $value',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}

class _MonitorModeBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _MonitorModeBtn({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(5),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF00E5FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: selected ? Colors.black : Colors.white60),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w900,
                color: selected ? Colors.black : Colors.white60,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusReadout extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final Key? valueKey;

  const _StatusReadout({
    required this.label,
    required this.value,
    required this.color,
    this.valueKey,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF131D2E),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: const Color(0xFF23324D)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label ', style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: Colors.white54)),
          Text(
            value,
            key: valueKey,
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w900, color: color),
          ),
        ],
      ),
    );
  }
}

class _MiniActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final bool darkText;
  final VoidCallback onTap;

  const _MiniActionBtn({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    this.darkText = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final fg = darkText ? Colors.black : Colors.white;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.white24, width: 0.7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: fg),
            const SizedBox(width: 3),
            Text(label, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: fg)),
          ],
        ),
      ),
    );
  }
}

class _CatToggleBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  const _CatToggleBtn({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: active ? color : const Color(0xFF141D2E),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: active ? Colors.white70 : const Color(0xFF283652)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 11, color: active ? Colors.black : color),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w900,
                color: active ? Colors.black : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TinyPill extends StatelessWidget {
  final String label;
  final bool active;
  final Color color;
  final VoidCallback onTap;

  const _TinyPill({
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
        width: 22,
        height: 19,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? color : const Color(0xFF1C263B),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w900,
            color: active ? Colors.black : Colors.white60,
          ),
        ),
      ),
    );
  }
}

class _SectionCluster extends StatelessWidget {
  final String title;
  final Color accent;
  final List<StyleSectionId> sections;
  final StyleEngine engine;

  const _SectionCluster({
    required this.title,
    required this.accent,
    required this.sections,
    required this.engine,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 5),
      decoration: BoxDecoration(
        color: const Color(0xFF131B2B),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: accent)),
          const SizedBox(height: 4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: sections.map((sec) {
              final avail = engine.style.hasSection(sec);
              final isActive = engine.activeSection == sec;
              final isPending = engine.pendingSection == sec;
              return Padding(
                padding: const EdgeInsets.only(right: 4),
                child: InkWell(
                  key: ValueKey('style_sec_${sec.name}'),
                  borderRadius: BorderRadius.circular(6),
                  onTap: avail ? () => engine.selectSection(sec) : null,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 36, minHeight: 34),
                    padding: const EdgeInsets.symmetric(horizontal: 7),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: !avail
                          ? const Color(0xFF0D111A)
                          : (isActive
                              ? accent
                              : (isPending ? accent.withValues(alpha: 0.28) : const Color(0xFF1A2438))),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: !avail
                            ? const Color(0xFF1D2434)
                            : (isActive ? Colors.white : (isPending ? accent : const Color(0xFF2D3E5E))),
                      ),
                    ),
                    child: Text(
                      sec.shortLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: !avail ? Colors.white24 : (isActive ? Colors.black : Colors.white),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _ArrangerActionBtn extends StatelessWidget {
  final String label;
  final bool active;
  final Color color;
  final Color? textColor;
  final VoidCallback onTap;

  const _ArrangerActionBtn({
    super.key,
    required this.label,
    required this.active,
    required this.color,
    this.textColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? color : const Color(0xFF1A2438),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: active ? Colors.white70 : const Color(0xFF2C3C5A)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w900,
            color: textColor ?? (active ? Colors.black : Colors.white70),
          ),
        ),
      ),
    );
  }
}

class _CompactDropdown extends StatelessWidget {
  final String prefix;
  final String value;
  final List<String> items;
  final ValueChanged<String> onChanged;

  const _CompactDropdown({
    required this.prefix,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF141D2E),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: const Color(0xFF283652)),
      ),
      child: Row(
        children: [
          Text(prefix, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF))),
          const SizedBox(width: 4),
          Expanded(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: items.contains(value) ? value : items.first,
                isDense: true,
                isExpanded: true,
                dropdownColor: const Color(0xFF141D2E),
                style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white),
                items: items
                    .map((it) => DropdownMenuItem<String>(
                          value: it,
                          child: Text(it, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) onChanged(v);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickExprSlider extends StatelessWidget {
  final String label;
  final String valueText;
  final double value;
  final double min;
  final double max;
  final int? divisions;
  final Color accent;
  final VoidCallback? onLabelTap;
  final ValueChanged<double> onChanged;

  const _QuickExprSlider({
    required this.label,
    required this.valueText,
    required this.value,
    required this.min,
    required this.max,
    this.divisions,
    required this.accent,
    this.onLabelTap,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: GestureDetector(
                onTap: onLabelTap,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white70),
                ),
              ),
            ),
            Text(valueText, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: accent)),
          ],
        ),
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 3,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 11),
            activeTrackColor: accent,
            inactiveTrackColor: const Color(0xFF25324B),
            thumbColor: Colors.white,
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

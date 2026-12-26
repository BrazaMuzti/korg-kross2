import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'chord_recognizer.dart';
import 'parsers/style_loader.dart';
import 'style_engine.dart';
import 'style_model.dart';

/// Antarmuka panggung (Stage UI) kontras tinggi & ramah sentuh untuk
/// **Universal Style Arranger (Auto-Accompaniment)** Korg KROSS 2 Mode **`COMBI` 16-Channel**.
///
/// Terinspirasi tata letak sentuh `ensembles-app/StyleControllerView.vala`:
/// - **Baris Status**: Chord Display besar, Beat LEDs (`1–4`), tombol **Start/Stop**,
///   **Load Style (`.sty/.prs/.stl`)**, **BPM**, `ACMP`, `SYNC START`, `SYNC STOP`,
///   `AUTO FILL`, **`FILL 7th`**, dan `SPLIT POINT`.
/// - **Baris 15 Section Lengkap (4 Grup)**:
///   - **INTRO:** `[I1] [I2] [I3]`
///   - **MAIN:** `[A] [B] [C] [D]`
///   - **FILL & BREAK:** `[FA] [FB] [FC] [FD] [BRK]`
///   - **ENDING:** `[E1] [E2] [E3]`
class StyleControlBar extends StatelessWidget {
  final bool showChannelMapAndChordPads;

  const StyleControlBar({
    super.key,
    this.showChannelMapAndChordPads = false,
  });

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<StyleEngine>();

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0D121D),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: engine.isPlaying
              ? const Color(0xFF00E5FF).withValues(alpha: 0.7)
              : const Color(0xFF232F46),
          width: engine.isPlaying ? 1.3 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // BARIS 1: STATUS, CHORD DISPLAY BESAR, LOAD STYLE, BPM & TOGGLE KONTROL
          _StatusAndTransportRow(engine: engine),
          if (engine.lastLoadError != null) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.red.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: Colors.redAccent.withValues(alpha: 0.6)),
              ),
              child: Text(
                engine.lastLoadError!,
                style: const TextStyle(fontSize: 11, color: Colors.redAccent, fontWeight: FontWeight.w700),
              ),
            ),
          ],
          const SizedBox(height: 10),

          // BARIS 2: 15 TOMBOL SECTION TERKELOMPOK RAPI (INTRO / MAIN / FILL & BREAK / ENDING)
          _SectionButtonGroupsRow(engine: engine),

          if (showChannelMapAndChordPads) ...[
            const SizedBox(height: 12),
            _QuickChordPreviewRow(engine: engine),
            const SizedBox(height: 10),
            const _Combi16ChannelLegend(),
          ],
        ],
      ),
    );
  }
}

/// Halaman penuh dedikasi **Universal Style Arranger (COMBI 16-Ch)** untuk mode panggung.
class StyleArrangerScreen extends StatelessWidget {
  const StyleArrangerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(10),
      children: const [
        StyleControlBar(showChannelMapAndChordPads: true),
      ],
    );
  }
}

class _StatusAndTransportRow extends StatelessWidget {
  final StyleEngine engine;
  const _StatusAndTransportRow({required this.engine});

  Future<void> _pickStyleFile(BuildContext context) async {
    try {
      final result = await FilePicker.pickFiles(
        dialogTitle: 'Pilih File Style (.sty / .prs / .stl / .mid)',
        type: FileType.custom,
        allowedExtensions: StyleLoader.allSupportedExtensions,
      );
      if (result.isEmpty) return;

      final file = result.first;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;

      final ok = engine.loadStyleBytes(bytes, fileName: file.name);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 2),
            content: Text(
              ok
                  ? 'Style dimuat: ${engine.style.name} (${engine.style.sourceFormat})'
                  : 'Gagal memuat style: ${engine.lastLoadError ?? "format tidak didukung"}',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal membuka file style: $e')),
        );
      }
    }
  }

  Future<void> _showSplitPointDialog(BuildContext context) async {
    const presets = [
      (note: 48, label: 'C2 (48)'),
      (note: 53, label: 'F2 (53)'),
      (note: 55, label: 'G2 (55)'),
      (note: 59, label: 'B2 (59) · Default'),
      (note: 60, label: 'C3 (60)'),
      (note: 64, label: 'E3 (64)'),
      (note: 66, label: 'F#3 (66)'),
      (note: 71, label: 'B3 (71)'),
    ];
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF101521),
        title: const Text('Split Point Zona Akor Kiri', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
        content: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: presets.map((p) {
            final selected = engine.splitPoint == p.note;
            return ChoiceChip(
              selected: selected,
              selectedColor: const Color(0xFF00E5FF),
              label: Text(
                p.label,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.black : Colors.white,
                ),
              ),
              onSelected: (_) => Navigator.pop(ctx, p.note),
            );
          }).toList(),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tutup')),
        ],
      ),
    );
    if (picked != null) {
      engine.setSplitPoint(picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isFill7Live = engine.isFillChord7ActiveNow;
    final beatsInBar = engine.style.timeSigNumerator.clamp(2, 8);

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // 1. CHORD DISPLAY BESAR + BEAT LEDS + ACTIVE STYLE INFO
        Container(
          constraints: const BoxConstraints(minWidth: 168),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isFill7Live
                  ? [const Color(0xFF2D1938), const Color(0xFF1A1026)]
                  : [const Color(0xFF101C2E), const Color(0xFF0B1320)],
            ),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isFill7Live ? const Color(0xFFE040FB) : const Color(0xFF00E5FF),
              width: 1.3,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    engine.chordDisplayText,
                    key: const ValueKey('arranger_chord_display'),
                    style: TextStyle(
                      fontSize: 24,
                      height: 1.05,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.5,
                      color: isFill7Live ? const Color(0xFFE040FB) : const Color(0xFF00E5FF),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (isFill7Live)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE040FB),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: const Text(
                        '7th FILL',
                        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w900, color: Colors.black),
                      ),
                    ),
                  const SizedBox(width: 6),
                  // Beat LEDs (1..4)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: List.generate(beatsInBar, (i) {
                      final active = engine.isPlaying && engine.currentBeat == (i + 1);
                      final isDownbeat = i == 0;
                      return Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(right: 3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: active
                              ? (isDownbeat ? const Color(0xFFFF5252) : const Color(0xFF00E676))
                              : const Color(0xFF26334A),
                        ),
                      );
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 3),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1D293E),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      engine.style.brand.label,
                      style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.w900, color: Color(0xFFFFC107)),
                    ),
                  ),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 165),
                    child: Text(
                      engine.style.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white70),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // 2. START / STOP BESAR RAMAH SENTUH
        SizedBox(
          height: 52,
          child: FilledButton.icon(
            key: const ValueKey('arranger_start_stop_btn'),
            style: FilledButton.styleFrom(
              backgroundColor: engine.isPlaying ? const Color(0xFFFF5252) : const Color(0xFF00E676),
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: engine.toggleStartStop,
            icon: Icon(engine.isPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 22),
            label: Text(
              engine.isPlaying ? 'STOP' : 'START',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900),
            ),
          ),
        ),

        // 3. LOAD STYLE (.sty / .prs / .stl / .mid)
        SizedBox(
          height: 44,
          child: OutlinedButton.icon(
            key: const ValueKey('arranger_load_style_btn'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFFFC107),
              side: const BorderSide(color: Color(0xFFFFC107)),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () => _pickStyleFile(context),
            icon: const Icon(Icons.folder_open_rounded, size: 17),
            label: const Text('Load Style\n(.sty/.prs/.stl)', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, height: 1.1)),
          ),
        ),

        // 4. BPM STEPPER
        Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: const Color(0xFF141B29),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: const Color(0xFF28354E)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'BPM -1',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 32),
                icon: const Icon(Icons.remove, size: 16, color: Colors.white70),
                onPressed: () => engine.nudgeBpm(-1),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('BPM', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: Colors.white54)),
                    Text(
                      engine.bpm.round().toString(),
                      key: const ValueKey('arranger_bpm_text'),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w900, color: Color(0xFF00E5FF)),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'BPM +1',
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 32),
                icon: const Icon(Icons.add, size: 16, color: Colors.white70),
                onPressed: () => engine.nudgeBpm(1),
              ),
            ],
          ),
        ),

        // 5. STAGE TOGGLE PILLS: ACMP, SYNC START, SYNC STOP, AUTO FILL, FILL 7th, SPLIT POINT
        _StageTogglePill(
          key: const ValueKey('arranger_acmp_btn'),
          label: 'ACMP',
          active: engine.acmpOn,
          activeColor: const Color(0xFF00E5FF),
          onTap: engine.toggleAcmp,
        ),
        _StageTogglePill(
          key: const ValueKey('arranger_sync_start_btn'),
          label: 'SYNC START',
          active: engine.syncStart,
          activeColor: const Color(0xFF00E676),
          onTap: engine.toggleSyncStart,
        ),
        _StageTogglePill(
          key: const ValueKey('arranger_sync_stop_btn'),
          label: 'SYNC STOP',
          active: engine.syncStop,
          activeColor: const Color(0xFFFF5252),
          onTap: engine.toggleSyncStop,
        ),
        _StageTogglePill(
          key: const ValueKey('arranger_auto_fill_btn'),
          label: 'AUTO FILL',
          active: engine.autoFill,
          activeColor: const Color(0xFFFFC107),
          onTap: engine.toggleAutoFill,
        ),
        _StageTogglePill(
          key: const ValueKey('arranger_fill7_btn'),
          label: 'FILL 7th',
          active: engine.fillChord7Enabled,
          activeColor: const Color(0xFFE040FB),
          onTap: engine.toggleFillChord7,
        ),
        InkWell(
          key: const ValueKey('arranger_split_btn'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => _showSplitPointDialog(context),
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF141B29),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF28354E)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('SPLIT POINT', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.w800, color: Colors.white54)),
                Text(
                  '${engine.splitPointName} (${engine.splitPoint})',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w900, color: Colors.white),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StageTogglePill extends StatelessWidget {
  final String label;
  final bool active;
  final Color activeColor;
  final VoidCallback onTap;

  const _StageTogglePill({
    super.key,
    required this.label,
    required this.active,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 11),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? activeColor : const Color(0xFF141B29),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: active ? Colors.white70 : const Color(0xFF28354E),
            width: active ? 1.2 : 0.9,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w900,
            color: active ? Colors.black : Colors.white70,
          ),
        ),
      ),
    );
  }
}

class _SectionButtonGroupsRow extends StatelessWidget {
  final StyleEngine engine;
  const _SectionButtonGroupsRow({required this.engine});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _SectionGroupBox(
          title: 'INTRO',
          accent: const Color(0xFF40C4FF),
          sections: const [StyleSectionId.intro1, StyleSectionId.intro2, StyleSectionId.intro3],
          engine: engine,
        ),
        _SectionGroupBox(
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
        _SectionGroupBox(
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
        _SectionGroupBox(
          title: 'ENDING',
          accent: const Color(0xFFFF5252),
          sections: const [StyleSectionId.ending1, StyleSectionId.ending2, StyleSectionId.ending3],
          engine: engine,
        ),
      ],
    );
  }
}

class _SectionGroupBox extends StatelessWidget {
  final String title;
  final Color accent;
  final List<StyleSectionId> sections;
  final StyleEngine engine;

  const _SectionGroupBox({
    required this.title,
    required this.accent,
    required this.sections,
    required this.engine,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 7),
      decoration: BoxDecoration(
        color: const Color(0xFF121826),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.8,
              color: accent,
            ),
          ),
          const SizedBox(height: 5),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: sections.map((sec) {
              final available = engine.style.hasSection(sec);
              final isActive = engine.activeSection == sec;
              final isPending = engine.pendingSection == sec;
              final isMainArmed = !isActive && sec.isMain && engine.activeMainVariation == sec;

              final Color bg;
              final Color fg;
              final Color border;
              if (!available) {
                bg = const Color(0xFF0E121B);
                fg = Colors.white24;
                border = const Color(0xFF1C2333);
              } else if (isActive) {
                bg = accent;
                fg = Colors.black;
                border = Colors.white;
              } else if (isPending) {
                bg = accent.withValues(alpha: 0.28);
                fg = Colors.white;
                border = accent;
              } else if (isMainArmed) {
                bg = const Color(0xFF172634);
                fg = accent;
                border = accent.withValues(alpha: 0.65);
              } else {
                bg = const Color(0xFF192234);
                fg = Colors.white;
                border = const Color(0xFF2D3C59);
              }

              return Padding(
                padding: const EdgeInsets.only(right: 5),
                child: InkWell(
                  key: ValueKey('arranger_sec_${sec.name}'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: available ? () => engine.selectSection(sec) : null,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 110),
                    constraints: const BoxConstraints(minWidth: 44, minHeight: 40),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: border, width: isActive || isPending ? 1.5 : 1.0),
                    ),
                    child: Text(
                      sec.shortLabel,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                        color: fg,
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

class _QuickChordPreviewRow extends StatelessWidget {
  final StyleEngine engine;
  const _QuickChordPreviewRow({required this.engine});

  static const _quickChords = [
    RecognizedChord(root: 0, quality: ChordQuality.major), // C
    RecognizedChord(root: 9, quality: ChordQuality.minor), // Am
    RecognizedChord(root: 5, quality: ChordQuality.major7), // Fmaj7
    RecognizedChord(root: 7, quality: ChordQuality.dominant7), // G7
    RecognizedChord(root: 2, quality: ChordQuality.minor7), // Dm7
    RecognizedChord(root: 0, bass: 4, quality: ChordQuality.major), // C/E
    RecognizedChord(root: 7, quality: ChordQuality.sus4), // Gsus4
    RecognizedChord(root: 11, quality: ChordQuality.minor7b5), // Bm7b5
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF101624),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF232F46)),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text(
            'QUICK CHORD TEST:',
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: Colors.white54),
          ),
          ..._quickChords.map((chord) {
            final selected = engine.currentChord == chord;
            return ActionChip(
              visualDensity: VisualDensity.compact,
              backgroundColor: selected ? const Color(0xFF00E5FF) : const Color(0xFF182235),
              side: BorderSide(color: selected ? Colors.white : const Color(0xFF2D3C59)),
              label: Text(
                chord.displayName,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w900,
                  color: selected ? Colors.black : Colors.white,
                ),
              ),
              onPressed: () => engine.triggerManualChord(chord),
            );
          }),
        ],
      ),
    );
  }
}

class _Combi16ChannelLegend extends StatelessWidget {
  const _Combi16ChannelLegend();

  @override
  Widget build(BuildContext context) {
    const items = [
      (ch: 'Ch 1–3', role: 'Melodi Tangan Kanan (Bebas)', color: Color(0xFF40C4FF)),
      (ch: 'Ch 9', role: 'Percussion (No Transpose)', color: Color(0xFFFFAB40)),
      (ch: 'Ch 10', role: 'Drum Kit (No Transpose)', color: Color(0xFFFF5252)),
      (ch: 'Ch 11', role: 'Bass (Root / Slash Bass)', color: Color(0xFF00E676)),
      (ch: 'Ch 12–16', role: 'Guitar, Piano, Strings, Brass/Arp (Chord Transpose)', color: Color(0xFFE040FB)),
    ];

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF0F1522),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF232F46)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        children: items.map((it) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: it.color.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: it.color.withValues(alpha: 0.6)),
                ),
                child: Text(
                  it.ch,
                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: it.color),
                ),
              ),
              const SizedBox(width: 5),
              Text(it.role, style: const TextStyle(fontSize: 10.5, color: Colors.white70)),
            ],
          );
        }).toList(),
      ),
    );
  }
}

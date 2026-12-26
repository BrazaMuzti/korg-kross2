import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../arranger/style_engine.dart';
import 'style_tabs/style_main_screen.dart';
import 'style_tabs/style_secondary_tabs.dart';

/// Halaman tab mandiri **`STYLE` (Universal Style Arranger)** dengan **10 Tab Internal berikon**
/// yang dapat digulir horizontal serta responsif untuk Linux/Windows Desktop, Tablet, dan HP Android.
///
/// **ATURAN ISOLASI:** Terisolasi penuh dari tab `COMBI`, `PROG`, `SEQ`, dan `GLOBAL`.
class StyleArrangerPage extends StatefulWidget {
  const StyleArrangerPage({super.key});

  @override
  State<StyleArrangerPage> createState() => _StyleArrangerPageState();
}

class _StyleArrangerPageState extends State<StyleArrangerPage> {
  int _activeTabIndex = 0;

  static const List<({String label, IconData icon, Color color})> _tabs = [
    (label: 'Layar Utama', icon: Icons.dashboard, color: Color(0xFF00E5FF)),
    (label: 'Volume', icon: Icons.tune, color: Color(0xFF00E676)),
    (label: 'EQ', icon: Icons.equalizer, color: Color(0xFF00E5FF)),
    (label: 'Reverb', icon: Icons.waves, color: Color(0xFF40C4FF)),
    (label: 'Key Setting', icon: Icons.piano, color: Color(0xFFFFC107)),
    (label: 'Tempo & Tone', icon: Icons.speed, color: Color(0xFFFFAB40)),
    (label: 'Scale', icon: Icons.music_note, color: Color(0xFFFFC107)),
    (label: 'Preset', icon: Icons.folder_open, color: Color(0xFFFFC107)),
    (label: 'Piano Roll', icon: Icons.grid_on, color: Color(0xFFE040FB)),
    (label: 'Menu', icon: Icons.settings, color: Color(0xFFE040FB)),
  ];

  void _jumpToTab(int index) {
    final safe = index.clamp(0, _tabs.length - 1);
    if (_activeTabIndex == safe) return;
    setState(() => _activeTabIndex = safe);
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF080B12),
      child: Column(
        children: [
          // BARIS 10 TAB INTERNAL `STYLE` (IKON + SCROLL HORIZONTAL)
          Container(
            height: 44,
            decoration: const BoxDecoration(
              color: Color(0xFF0C111C),
              border: Border(bottom: BorderSide(color: Color(0xFF1F2A40))),
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              child: Row(
                children: List.generate(_tabs.length, (i) {
                  final tab = _tabs[i];
                  final selected = _activeTabIndex == i;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: InkWell(
                      key: ValueKey('style_tab_$i'),
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _jumpToTab(i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 110),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: selected ? tab.color : const Color(0xFF141C2E),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: selected ? Colors.white : const Color(0xFF283652),
                            width: selected ? 1.2 : 0.9,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              tab.icon,
                              size: 15,
                              color: selected ? Colors.black : tab.color,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              tab.label,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: selected ? Colors.black : Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),

          // KONTEN TAB AKTIF
          Expanded(
            child: switch (_activeTabIndex) {
              0 => StyleMainScreen(
                  onJumpToTab: _jumpToTab,
                  onOpenMenuPopup: () => showStyleQuickMenuDialog(context),
                  onBackExit: () => context.read<StyleEngine>().stop(),
                ),
              1 => const StyleVolumeMixerTab(),
              2 => const StyleEqTab(),
              3 => const StyleReverbTab(),
              4 => const StyleKeySettingTab(),
              5 => const StyleTempoToneTab(),
              6 => const StyleScaleTab(),
              7 => const StylePresetTab(),
              8 => const StylePianoRollTab(),
              _ => const StyleMenuTab(),
            },
          ),
        ],
      ),
    );
  }
}

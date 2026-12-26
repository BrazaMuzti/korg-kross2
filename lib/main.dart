import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'arranger/style_engine.dart';
import 'core/app_info.dart';
import 'core/audio/ambient_drone_engine.dart';
import 'core/diagnostics/kross2_diagnostic_service.dart';
import 'core/midi/kross2_midi_service.dart';
import 'data/repositories/voice_database_repository.dart';
import 'services/custom_mapping_service.dart';
import 'services/patch_rating_service.dart';
import 'features/connection/midi_connection_sheet.dart';
import 'features/stage_worship/stage_worship_screen.dart';
import 'features/voice_browser/voice_browser_screen.dart';
import 'state/kross2_editor_state.dart';
import 'state/kross2_stage_controller.dart';
import 'ui/panels/basic_page.dart';
import 'ui/panels/cc_performance_panel.dart';
import 'ui/panels/combi_seq_pages.dart';
import 'ui/panels/deep_edit_pages.dart';
import 'ui/panels/filter_amp_lfo_pages.dart';
import 'ui/panels/osc_pitch_page.dart';
import 'ui/panels/performance_tools.dart';
import 'ui/panels/play_page.dart';
import 'ui/panels/style_arranger_page.dart';
import 'ui/panels/top_control_bar.dart';
import 'ui/widgets/about_app_dialog.dart';
import 'ui/widgets/diagnostic_overlay.dart';
import 'ui/widgets/favorites_selector_dialog.dart';
import 'ui/widgets/quick_setup_dialog.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  Kross2DiagnosticService.instance.installGlobalErrorHooks();
  await Future.wait([
    CustomMappingService.instance.init(),
    PatchRatingService.instance.init(),
  ]);
  runApp(const Kross2ControllerApp());
}

class Kross2ControllerApp extends StatelessWidget {
  const Kross2ControllerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<Kross2DiagnosticService>.value(
          value: Kross2DiagnosticService.instance,
        ),
        ChangeNotifierProvider(create: (_) => Kross2MidiService()),
        ChangeNotifierProvider(create: (_) => VoiceDatabaseRepository()..load()),
        ChangeNotifierProvider(create: (_) => AmbientDroneEngine()),
        ChangeNotifierProxyProvider<Kross2MidiService, Kross2StageController>(
          create: (ctx) => Kross2StageController(ctx.read<Kross2MidiService>()),
          update: (_, midi, prev) => prev ?? Kross2StageController(midi),
        ),
        ChangeNotifierProxyProvider<Kross2MidiService, Kross2EditorState>(
          create: (ctx) => Kross2EditorState(ctx.read<Kross2MidiService>()),
          update: (_, midi, prev) => prev ?? Kross2EditorState(midi),
        ),
        ChangeNotifierProxyProvider<Kross2MidiService, StyleEngine>(
          create: (ctx) => StyleEngine(ctx.read<Kross2MidiService>()),
          update: (_, midi, prev) => prev ?? StyleEngine(midi),
        ),
      ],
      child: MaterialApp(
        title: 'KORG KROSS 2 Full Editor & Stage',
        debugShowCheckedModeBanner: false,
        themeMode: ThemeMode.dark,
        darkTheme: ThemeData(
          useMaterial3: true,
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF0A0D14),
          colorScheme: const ColorScheme.dark(
            primary: Color(0xFF00E5FF),
            secondary: Color(0xFF7C4DFF),
            surface: Color(0xFF141923),
          ),
        ),
        home: const _Kross2MasterShell(),
      ),
    );
  }
}

class _Kross2MasterShell extends StatefulWidget {
  const _Kross2MasterShell();

  @override
  State<_Kross2MasterShell> createState() => _Kross2MasterShellState();
}

class _Kross2MasterShellState extends State<_Kross2MasterShell> {
  // 0 = KROSS 2 Mode Editor (PROG / COMBI / SEQ / GLOBAL), 1 = Stage & Worship, 2 = Voice Browser
  int _workspaceIndex = 2; // 0 = Editor, 1 = Stage & Worship, 2 = Browse Combi / Prog (Main)
  bool _checklistShown = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleShiftKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_checklistShown && mounted) {
        _checklistShown = true;
        showDialog<void>(
          context: context,
          barrierDismissible: true,
          builder: (_) => const QuickSetupDialog(),
        );
      }
    });
  }

  bool _handleShiftKey(KeyEvent event) {
    if (!mounted) return false;
    final pressed = HardwareKeyboard.instance.isShiftPressed;
    context.read<Kross2EditorState>().setShiftHeld(pressed);
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleShiftKey);
    super.dispose();
  }

  void _navigateToWorkspace(int nextWorkspace, {String? nextMode}) {
    final leavingStyle = _workspaceIndex == 4 && nextWorkspace != 4;
    if (leavingStyle) {
      // Isolasi tab STYLE: kirim All Notes Off (CC#123) pada channel style saat keluar tab STYLE
      // kecuali opsi Background Style Play diaktifkan.
      context.read<StyleEngine>().onLeaveStyleTab();
    }
    if (nextMode != null) {
      context.read<Kross2EditorState>().setMode(nextMode);
    }
    setState(() => _workspaceIndex = nextWorkspace);
  }

  String _titleForShell(Kross2EditorState editor) {
    if (_workspaceIndex == 1) return 'Stage & Worship View';
    if (_workspaceIndex == 2) return 'KROSS 2 Voice Database';
    if (_workspaceIndex == 3) return 'CC Performance & 16-Ch Mixer';
    if (_workspaceIndex == 4) return 'STYLE · Universal Arranger';
    return switch (editor.mode) {
      'COMBI' => 'KROSS 2 · COMBI Mode',
      'SEQ' => 'KROSS 2 · SEQ Mode',
      'GLOBAL' => 'KROSS 2 · GLOBAL / MEDIA',
      _ => 'KROSS 2 · PROG · ${editor.activePage.label}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final midi = context.watch<Kross2MidiService>();
    final editor = context.watch<Kross2EditorState>();
    final db = context.watch<VoiceDatabaseRepository>();

    // Pasang VoiceDatabaseRepository & picu auto-sync begitu KROSS 2 tersambung
    if (db.isLoaded) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) editor.attachVoiceDatabase(db);
      });
    }

    final screenSize = MediaQuery.sizeOf(context);
    final isCompactHeader = screenSize.width < 840;

    final zoomPill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: const Color(0xFF141B29),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF28354E)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: editor.zoomOut,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 5, vertical: 3),
              child: Icon(Icons.zoom_out, size: 14, color: Colors.white70),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: editor.resetZoom,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
              child: Text(
                '${(editor.zoomScale * 100).round()}%',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: (editor.zoomScale - 1.0).abs() < 0.01
                      ? Colors.white70
                      : const Color(0xFF00E5FF),
                ),
              ),
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: editor.zoomIn,
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 5, vertical: 3),
              child: Icon(Icons.zoom_in, size: 14, color: Colors.white70),
            ),
          ),
        ],
      ),
    );

    final midiStatusChip = ActionChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      avatar: Icon(
        Icons.usb,
        size: 14,
        color: midi.isConnected ? Colors.black : const Color(0xFFFFC107),
      ),
      backgroundColor: midi.isConnected
          ? const Color(0xFF00E5FF)
          : const Color(0xFF1B2335),
      label: Text(
        midi.isConnected ? 'ONLINE' : 'MIDI',
        style: TextStyle(
          color: midi.isConnected ? Colors.black : Colors.white,
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
        ),
      ),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => const MidiConnectionSheet(),
      ),
    );

    final utilityIcons = <Widget>[
      zoomPill,
      IconButton(
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        padding: const EdgeInsets.all(4),
        tooltip: 'Quick Setup Checklist & Pengaturan Hold-to-Edit',
        onPressed: () => showDialog<void>(
          context: context,
          barrierDismissible: true,
          builder: (_) => const QuickSetupDialog(),
        ),
        icon: Icon(
          Icons.checklist_rtl,
          size: 19,
          color: midi.sysexVerified ? const Color(0xFF00E676) : Colors.white70,
        ),
      ),
      IconButton(
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        padding: const EdgeInsets.all(4),
        tooltip: _workspaceIndex == 4 ? 'Kembali ke Editor' : 'Tab STYLE · Universal Style Arranger',
        onPressed: () => _navigateToWorkspace(_workspaceIndex == 4 ? 0 : 4),
        icon: Icon(
          Icons.music_note_rounded,
          size: 19,
          color: _workspaceIndex == 4 ? const Color(0xFFE040FB) : Colors.white70,
        ),
      ),
      IconButton(
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        padding: const EdgeInsets.all(4),
        tooltip: _workspaceIndex == 3 ? 'Kembali ke Editor' : 'CC Performance & 16-Ch Mixer',
        onPressed: () => _navigateToWorkspace(_workspaceIndex == 3 ? 0 : 3),
        icon: Icon(
          Icons.graphic_eq,
          size: 19,
          color: _workspaceIndex == 3 ? const Color(0xFF00E676) : Colors.white70,
        ),
      ),
      IconButton(
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        padding: const EdgeInsets.all(4),
        tooltip: _workspaceIndex == 0 ? 'Buka Stage & Worship View' : 'Kembali ke Editor',
        onPressed: () => _navigateToWorkspace(_workspaceIndex == 0 ? 1 : 0),
        icon: Icon(
          _workspaceIndex == 0 ? Icons.tune : Icons.equalizer,
          size: 19,
          color: const Color(0xFF00E5FF),
        ),
      ),
      IconButton(
        key: const ValueKey('header_about_info_btn'),
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        padding: const EdgeInsets.all(4),
        tooltip: 'Tentang Aplikasi (${AppInfo.appName} ${AppInfo.appVersion})',
        onPressed: () => showAboutAppDialog(context),
        icon: const Icon(
          Icons.info_outline_rounded,
          size: 19,
          color: Colors.white70,
        ),
      ),
    ];

    return Scaffold(
      drawer: _EditorNavigationDrawer(
        activePage: editor.activePage,
        activeMode: editor.mode,
        workspaceIndex: _workspaceIndex,
        onSelectBrowseMain: () {
          _navigateToWorkspace(2);
          Navigator.pop(context);
        },
        onSelectStageView: () {
          _navigateToWorkspace(1);
          Navigator.pop(context);
        },
        onSelectCcPerformance: () {
          _navigateToWorkspace(3);
          Navigator.pop(context);
        },
        onSelectStyleArranger: () {
          _navigateToWorkspace(4);
          Navigator.pop(context);
        },
        onSelectMode: (mode) {
          _navigateToWorkspace(0, nextMode: mode);
          Navigator.pop(context);
        },
        onSelectProgPage: (page) {
          final ed = context.read<Kross2EditorState>();
          if (ed.mode != 'PROG') ed.setMode('PROG');
          ed.setActivePage(page);
          _navigateToWorkspace(0);
          Navigator.pop(context);
        },
      ),
      appBar: isCompactHeader
          ? AppBar(
              key: const ValueKey('portrait_multiline_header'),
              backgroundColor: const Color(0xFF0E131E),
              toolbarHeight: 40,
              titleSpacing: 0,
              title: Text(
                _titleForShell(editor),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: Colors.white),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Center(child: midiStatusChip),
                ),
              ],
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(62),
                child: SafeArea(
                  top: false,
                  bottom: false,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(8, 2, 8, 5),
                    decoration: const BoxDecoration(
                      color: Color(0xFF0E131E),
                      border: Border(bottom: BorderSide(color: Color(0xFF1E2638))),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Baris 2: Mode Utama (Combi, Prog, Seq, Global/Media, Style)
                        _buildAppBarModeSelector(editor, compact: true),
                        const SizedBox(height: 4),
                        // Baris 3: Zoom + Quick Tools
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: utilityIcons,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : AppBar(
              backgroundColor: const Color(0xFF0E131E),
              toolbarHeight: 48,
              titleSpacing: 0,
              title: SafeArea(
                top: false,
                bottom: false,
                right: false,
                child: Row(
                  children: [
                    Flexible(flex: 0, child: _buildAppBarModeSelector(editor)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _titleForShell(editor),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: Colors.white70),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                ...utilityIcons,
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: SafeArea(
                    top: false,
                    bottom: false,
                    left: false,
                    child: Center(child: midiStatusChip),
                  ),
                ),
              ],
            ),
      body: SafeArea(
        key: const ValueKey('app_root_safe_area'),
        top: false,
        left: true,
        right: true,
        bottom: true,
        child: Listener(
        // Desktop Ctrl + Scroll Zoom In / Zoom Out
        onPointerSignal: (event) {
          if (event is PointerScrollEvent && HardwareKeyboard.instance.isControlPressed) {
            if (event.scrollDelta.dy < 0) {
              editor.zoomIn();
            } else if (event.scrollDelta.dy > 0) {
              editor.zoomOut();
            }
          }
        },
        child: Column(
          children: [
            Expanded(
              child: DiagnosticWorkspaceOverlayHost(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final scale = editor.zoomScale;
                    final content = switch (_workspaceIndex) {
                      1 => const StageWorshipScreen(),
                      2 => const VoiceBrowserScreen(),
                      3 => const CcPerformancePanel(),
                      4 => const StyleArrangerPage(),
                      _ => _buildFullEditorBody(context, editor),
                    };
                    if ((scale - 1.0).abs() < 0.005) return content;
                    return ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.topLeft,
                        minWidth: constraints.maxWidth / scale,
                        maxWidth: constraints.maxWidth / scale,
                        minHeight: constraints.maxHeight / scale,
                        maxHeight: constraints.maxHeight / scale,
                        child: Transform.scale(
                          scale: scale,
                          alignment: Alignment.topLeft,
                          child: SizedBox(
                            width: constraints.maxWidth / scale,
                            height: constraints.maxHeight / scale,
                            child: content,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const PerformanceToolsDock(),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildAppBarModeSelector(Kross2EditorState editor, {bool compact = false}) {
    const modes = [
      (id: 'COMBI', label: 'COMBI', icon: Icons.layers, color: Color(0xFFFFC107)),
      (id: 'PROG', label: 'PROG', icon: Icons.piano, color: Color(0xFF00E5FF)),
      (id: 'SEQ', label: 'SEQ', icon: Icons.queue_music, color: Color(0xFF00E676)),
      (id: 'GLOBAL', label: 'GLOBAL/MEDIA', icon: Icons.settings, color: Color(0xFFB388FF)),
      (id: 'STYLE', label: 'STYLE', icon: Icons.music_note_rounded, color: Color(0xFFE040FB)),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: modes.map((m) {
          final isStyleTab = m.id == 'STYLE';
          final selected = isStyleTab
              ? _workspaceIndex == 4
              : (_workspaceIndex == 0 && editor.mode == m.id);
          return Padding(
            padding: const EdgeInsets.only(right: 4),
            child: InkWell(
              key: ValueKey('nav_mode_${m.id}'),
              borderRadius: BorderRadius.circular(7),
              onTap: () {
                if (isStyleTab) {
                  _navigateToWorkspace(4);
                } else {
                  _navigateToWorkspace(0, nextMode: m.id);
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8, vertical: compact ? 3.5 : 5),
                decoration: BoxDecoration(
                  color: selected ? m.color : const Color(0xFF141B29),
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(
                    color: selected ? Colors.white70 : const Color(0xFF28354E),
                    width: selected ? 1.2 : 0.8,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(m.icon, size: compact ? 11.5 : 13, color: selected ? Colors.black : m.color),
                    const SizedBox(width: 3),
                    Text(
                      compact && m.id == 'GLOBAL' ? 'GLOBAL' : m.label,
                      style: TextStyle(
                        fontSize: compact ? 10 : 11,
                        fontWeight: FontWeight.w900,
                        color: selected ? Colors.black : Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildProgTabDivider({bool accent = false}) {
    return Container(
      height: 18,
      width: 1.5,
      margin: const EdgeInsets.symmetric(horizontal: 5),
      color: accent
          ? const Color(0xFFFFC107).withValues(alpha: 0.55)
          : const Color(0xFF00E5FF).withValues(alpha: 0.38),
    );
  }

  Widget _buildProgUnifiedNavBar(Kross2EditorState editor) {
    return Container(
      key: const ValueKey('prog_unified_nav_bar'),
      height: 36,
      width: double.infinity,
      decoration: const BoxDecoration(
        color: Color(0xFF0B0F18),
        border: Border(bottom: BorderSide(color: Color(0xFF1E2638))),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (int pIdx = 0; pIdx < EditorPageId.values.length; pIdx++) ...[
              if (pIdx > 0) const SizedBox(width: 4),
              Builder(
                builder: (_) {
                  final page = EditorPageId.values[pIdx];
                  final isActive = editor.activePage == page;
                  return ChoiceChip(
                    key: ValueKey('prog_main_tab_${page.name}'),
                    label: Text(
                      page.label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: isActive ? Colors.black : Colors.white70,
                      ),
                    ),
                    selected: isActive,
                    selectedColor: const Color(0xFF00E5FF),
                    backgroundColor: const Color(0xFF141A26),
                    visualDensity: const VisualDensity(horizontal: -2, vertical: -3),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onSelected: (_) => editor.setActivePage(page),
                  );
                },
              ),
              if (editor.activePage == EditorPageId.values[pIdx] &&
                  EditorPageId.values[pIdx].subTabs.isNotEmpty) ...[
                _buildProgTabDivider(accent: true),
                for (var i = 0; i < EditorPageId.values[pIdx].subTabs.length; i++) ...[
                  if (i > 0) const SizedBox(width: 4),
                  ChoiceChip(
                    key: ValueKey('prog_sub_tab_${EditorPageId.values[pIdx].name}_$i'),
                    label: Text(
                      EditorPageId.values[pIdx].subTabs[i],
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: editor.activeSubTabIndex == i
                            ? Colors.black
                            : const Color(0xFFB8C4DA),
                      ),
                    ),
                    selected: editor.activeSubTabIndex == i,
                    selectedColor: const Color(0xFFFFC107),
                    backgroundColor: const Color(0xFF182032),
                    side: BorderSide(
                      color: editor.activeSubTabIndex == i
                          ? const Color(0xFFFFC107)
                          : const Color(0xFF28354E),
                    ),
                    visualDensity: const VisualDensity(horizontal: -2, vertical: -3),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onSelected: (_) => editor.setActiveSubTab(i),
                  ),
                ],
                if (pIdx < EditorPageId.values.length - 1) _buildProgTabDivider(),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFullEditorBody(BuildContext context, Kross2EditorState editor) {
    final pageBody = switch (editor.mode) {
      'COMBI' => const CombiModePage(),
      'SEQ' => const SeqModePage(),
      'GLOBAL' => const GlobalModePage(),
      _ => switch (editor.activePage) {
          EditorPageId.play => const PlayPage(),
          EditorPageId.basic => const BasicPage(),
          EditorPageId.oscPitch => const OscPitchPage(),
          EditorPageId.filter => const FilterPage(),
          EditorPageId.amp => const AmpPage(),
          EditorPageId.lfo => const LfoPage(),
          EditorPageId.amsMix => const AmsMixPage(),
          EditorPageId.stepSeq => const StepSeqPage(),
          EditorPageId.ifx => const IfxPage(),
          EditorPageId.mfx => const MfxPage(),
        },
    };

    return NestedScrollView(
      key: const ValueKey('editor_nested_scroll_view'),
      headerSliverBuilder: (ctx, _) => [
        SliverToBoxAdapter(
          child: TopControlBar(
            onOpenBrowse: () => setState(() => _workspaceIndex = 2),
            onOpenStageView: () => setState(() => _workspaceIndex = 1),
            onOpenFavorites: () => showDialog<void>(
              context: context,
              barrierDismissible: true,
              builder: (_) => const FavoritesSelectorDialog(),
            ),
          ),
        ),
        if (editor.isHardwareSyncing)
          SliverToBoxAdapter(
            child: LinearProgressIndicator(
              value: editor.hardwareSyncProgress,
              minHeight: 3,
              backgroundColor: const Color(0xFF141B29),
              color: const Color(0xFF00E5FF),
            ),
          ),
        if (editor.mode == 'PROG')
          SliverPersistentHeader(
            pinned: true,
            delegate: _PinnedBarSliverDelegate(
              height: 36,
              child: _buildProgUnifiedNavBar(editor),
            ),
          ),
      ],
      body: pageBody,
    );
  }
}

class _PinnedBarSliverDelegate extends SliverPersistentHeaderDelegate {
  final double height;
  final Widget child;

  const _PinnedBarSliverDelegate({required this.height, required this.child});

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => child;

  @override
  bool shouldRebuild(covariant _PinnedBarSliverDelegate oldDelegate) =>
      oldDelegate.height != height || oldDelegate.child != child;
}

class _EditorNavigationDrawer extends StatelessWidget {
  final EditorPageId activePage;
  final String activeMode;
  final int workspaceIndex;
  final VoidCallback onSelectBrowseMain;
  final VoidCallback onSelectStageView;
  final VoidCallback onSelectCcPerformance;
  final VoidCallback onSelectStyleArranger;
  final ValueChanged<String> onSelectMode;
  final ValueChanged<EditorPageId> onSelectProgPage;

  const _EditorNavigationDrawer({
    required this.activePage,
    required this.activeMode,
    required this.workspaceIndex,
    required this.onSelectBrowseMain,
    required this.onSelectStageView,
    required this.onSelectCcPerformance,
    required this.onSelectStyleArranger,
    required this.onSelectMode,
    required this.onSelectProgPage,
  });

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: const Color(0xFF0E131E),
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const DrawerHeader(
            decoration: BoxDecoration(color: Color(0xFF141B2B)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Icon(Icons.piano, color: Color(0xFF00E5FF), size: 32),
                SizedBox(height: 8),
                Text('KORG KROSS 2 Studio', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                Text('Stage · Prog (A–J) · Combi · Seq · Global', style: TextStyle(fontSize: 11.5, color: Colors.white60)),
              ],
            ),
          ),
          // 0. Browse Combi / Prog (Main Menu)
          ListTile(
            leading: const Icon(Icons.library_music, color: Color(0xFFFFC107)),
            title: const Text('Browse Combi / Prog', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('Tampilan Utama · Bank & Kategori Preset', style: TextStyle(fontSize: 11)),
            selected: workspaceIndex == 2,
            selectedColor: const Color(0xFFFFC107),
            onTap: onSelectBrowseMain,
          ),
          // 1. Stage & Worship View
          ListTile(
            leading: const Icon(Icons.tune, color: Color(0xFF00E5FF)),
            title: const Text('Stage & Worship View', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('16 Faders, Drone Pad & Quick Setlist', style: TextStyle(fontSize: 11)),
            selected: workspaceIndex == 1,
            selectedColor: const Color(0xFF00E5FF),
            onTap: onSelectStageView,
          ),
          // 1b. CC Performance & 16-Ch Mixer
          ListTile(
            leading: const Icon(Icons.graphic_eq, color: Color(0xFF00E676)),
            title: const Text('CC Performance & 16-Ch Mixer', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('Tone/EG CC, XY Expression, 16-Ch Mixer, FX Send', style: TextStyle(fontSize: 11)),
            selected: workspaceIndex == 3,
            selectedColor: const Color(0xFF00E676),
            onTap: onSelectCcPerformance,
          ),
          // 1c. Tab Mandiri STYLE (Universal Style Arranger)
          ListTile(
            leading: const Icon(Icons.music_note_rounded, color: Color(0xFFE040FB)),
            title: const Text('STYLE (Arranger)', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('Auto-Accompaniment · Yamaha/Korg/Roland · Terisolasi', style: TextStyle(fontSize: 11)),
            selected: workspaceIndex == 4,
            selectedColor: const Color(0xFFE040FB),
            onTap: onSelectStyleArranger,
          ),
          const Divider(height: 1),
          // 2. Prog (Expandable with A–J Editor Pages)
          ExpansionTile(
            initiallyExpanded: workspaceIndex == 0 && activeMode == 'PROG',
            leading: const Icon(Icons.piano, color: Color(0xFF00E5FF)),
            title: const Text('Prog', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('Program Mode · Edit Pages A–J', style: TextStyle(fontSize: 11)),
            childrenPadding: const EdgeInsets.only(left: 16),
            children: EditorPageId.values
                .map(
                  (page) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.chevron_right, size: 17),
                    title: Text(page.label),
                    selected: workspaceIndex == 0 && activeMode == 'PROG' && activePage == page,
                    selectedColor: const Color(0xFF00E5FF),
                    onTap: () => onSelectProgPage(page),
                  ),
                )
                .toList(),
          ),
          // 3. Combi
          ListTile(
            leading: const Icon(Icons.layers, color: Color(0xFF7C4DFF)),
            title: const Text('Combi', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('Combination Mode · 16 Timbres & Key/Vel Zone', style: TextStyle(fontSize: 11)),
            selected: workspaceIndex == 0 && activeMode == 'COMBI',
            selectedColor: const Color(0xFF7C4DFF),
            onTap: () => onSelectMode('COMBI'),
          ),
          // 4. Seq
          ListTile(
            leading: const Icon(Icons.album, color: Color(0xFFFFC107)),
            title: const Text('Seq', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('Sequencer Mode · 16-Track Song & Transport', style: TextStyle(fontSize: 11)),
            selected: workspaceIndex == 0 && activeMode == 'SEQ',
            selectedColor: const Color(0xFFFFC107),
            onTap: () => onSelectMode('SEQ'),
          ),
          // 5. Global
          ListTile(
            leading: const Icon(Icons.settings_applications, color: Color(0xFF00E676)),
            title: const Text('Global', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('Global / Media Settings (SysEx 4E 06)', style: TextStyle(fontSize: 11)),
            selected: workspaceIndex == 0 && activeMode == 'GLOBAL',
            selectedColor: const Color(0xFF00E676),
            onTap: () => onSelectMode('GLOBAL'),
          ),
          const Divider(height: 1),
          // 6. Tentang Aplikasi (About)
          ListTile(
            key: const ValueKey('drawer_about_tile'),
            leading: const Icon(Icons.info_outline_rounded, color: Color(0xFF00E5FF)),
            title: const Text('Tentang Aplikasi', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text(
              '${AppInfo.appName} · ${AppInfo.appVersion}',
              style: TextStyle(fontSize: 11),
            ),
            onTap: () {
              Navigator.pop(context);
              showAboutAppDialog(context);
            },
          ),
        ],
      ),
    );
  }
}

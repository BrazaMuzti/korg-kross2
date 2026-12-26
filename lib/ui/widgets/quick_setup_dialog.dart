import 'package:flutter/material.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'package:provider/provider.dart';

import '../../core/midi/kross2_midi_service.dart';
import '../../data/repositories/voice_database_repository.dart';
import '../../state/kross2_editor_state.dart';
import 'double_tap_reset_wrapper.dart';

/// Halaman/Dialog Awal: "Quick Setup & Connection Checklist"
/// dengan Auto-Connect USB MIDI + Batch Auto-Sync Massal (berjalan otomatis di latar belakang).
class QuickSetupDialog extends StatefulWidget {
  const QuickSetupDialog({super.key});

  @override
  State<QuickSetupDialog> createState() => _QuickSetupDialogState();
}

class _QuickSetupDialogState extends State<QuickSetupDialog> {
  bool _audio48kChecked = false;
  bool _testingHandshake = false;
  bool _autoBatchDispatched = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final midi = context.read<Kross2MidiService>();
      if (!midi.isConnected) {
        midi.refreshDevices(autoConnect: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final midi = context.watch<Kross2MidiService>();
    final editor = context.watch<Kross2EditorState>();
    final db = context.watch<VoiceDatabaseRepository>();

    // Koneksi Instan (< 1 detik): hanya sinkronisasi patch aktif tanpa bulk scan 512 preset!
    if (midi.isConnected &&
        midi.sysexVerified &&
        db.isLoaded &&
        !_autoBatchDispatched) {
      _autoBatchDispatched = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) editor.quickSyncCurrentState();
      });
    }

    final krossDevices = midi.krossDevices;
    final krossDevice = krossDevices.isNotEmpty ? krossDevices.first : null;

    return AlertDialog(
      backgroundColor: const Color(0xFF111622),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFF00E5FF), width: 1.1),
      ),
      title: const Row(
        children: [
          Icon(Icons.usb, color: Color(0xFF00E5FF)),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              'Quick Setup & Connection Checklist',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _CheckRow(
                checked: midi.devices.isNotEmpty || midi.isConnected,
                title: '1. Koneksi Kabel USB / USB OTG terdeteksi',
                subtitle: midi.devices.isEmpty
                    ? (midi.isScanning
                        ? 'Memindai port MIDI sistem (ALSA / JACK / USB OTG)...'
                        : 'Belum ada perangkat MIDI. Sambungkan kabel USB lalu tekan Refresh.')
                    : '${midi.devices.length} port MIDI ditemukan (Auto-Connect aktif untuk KROSS/KORG).',
                trailing: IconButton(
                  tooltip: 'Refresh & Auto-Connect USB-MIDI',
                  onPressed: () => midi.refreshDevices(autoConnect: true),
                  icon: const Icon(Icons.refresh, size: 18),
                ),
              ),
              _CheckRow(
                checked: midi.isConnected,
                title: '2. Port MIDI IN & OUT KROSS2 terhubung',
                subtitle: midi.isConnected
                    ? 'Tersambung Otomatis: ${midi.connectedDevice!.name}'
                    : (krossDevice != null
                        ? 'Terdeteksi: ${krossDevice.name}'
                        : 'Port KROSS/KORG belum terdeteksi'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (midi.devices.length > 1)
                      PopupMenuButton<MidiDevice>(
                        tooltip: 'Pilih Port MIDI Manual',
                        color: const Color(0xFF151C2B),
                        onSelected: (dev) => midi.connect(dev),
                        itemBuilder: (_) => midi.devices
                            .map((d) => PopupMenuItem<MidiDevice>(
                                  value: d,
                                  child: Text(d.name, style: const TextStyle(fontSize: 12)),
                                ))
                            .toList(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF1E283D),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text('Manual', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    if (krossDevice != null && !midi.isConnected) ...[
                      const SizedBox(width: 4),
                      FilledButton(
                        onPressed: () => midi.connect(krossDevice),
                        child: const Text('Connect', style: TextStyle(fontSize: 11)),
                      ),
                    ],
                  ],
                ),
              ),
              _CheckRow(
                checked: midi.sysexVerified,
                title: '3. Hardware KROSS 2: GLOBAL -> MIDI -> Enable Exclusive = ON',
                subtitle: midi.identitySummary,
                trailing: FilledButton.tonal(
                  onPressed: _testingHandshake
                      ? null
                      : () async {
                          setState(() => _testingHandshake = true);
                          await midi.testSysExHandshake();
                          if (mounted) setState(() => _testingHandshake = false);
                        },
                  child: Text(
                    _testingHandshake ? 'Testing...' : 'Test SysEx Handshake',
                    style: const TextStyle(fontSize: 10.5),
                  ),
                ),
              ),
              // 4. Baris Status Batch Data Sync (Otomatis + Progress Bar + Tombol Sync Ulang)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFF171E2E),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: editor.batchSyncCompleted
                        ? const Color(0xFF00E676)
                        : (editor.isHardwareSyncing ? const Color(0xFF00E5FF) : const Color(0xFF28354E)),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          editor.batchSyncCompleted
                              ? Icons.check_circle
                              : (editor.isHardwareSyncing ? Icons.sync : Icons.cloud_download_outlined),
                          color: editor.batchSyncCompleted
                              ? const Color(0xFF00E676)
                              : const Color(0xFF00E5FF),
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '4. Koneksi Instan & Cache Lokal (Lazy Loading)',
                                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                              ),
                              Text(
                                'Cache: ${db.loadedUserProgramCount}/512 User Prog • Preset di-load per bank saat buka Browse (tanpa kedip).',
                                style: const TextStyle(fontSize: 10.5, color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
                          onPressed: () => editor.quickSyncCurrentState(),
                          icon: const Icon(Icons.bolt, size: 14),
                          label: const Text('Sync Patch Aktif', style: TextStyle(fontSize: 10)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: editor.isHardwareSyncing
                          ? editor.hardwareSyncProgress
                          : (editor.batchSyncCompleted ? 1.0 : 0.0),
                      minHeight: 5,
                      borderRadius: BorderRadius.circular(4),
                      backgroundColor: const Color(0xFF0B0F17),
                      color: editor.batchSyncCompleted
                          ? const Color(0xFF00E676)
                          : const Color(0xFF00E5FF),
                    ),
                  ],
                ),
              ),
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _audio48kChecked,
                activeColor: const Color(0xFF00E5FF),
                title: const Text(
                  '5. Sinkronisasi Audio / PipeWire 48 kHz (Opsional)',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                subtitle: const Text(
                  'Korg KROSS 2 USB Audio beroperasi pada 48 kHz / 16-bit stereo.',
                  style: TextStyle(fontSize: 11, color: Colors.white60),
                ),
                onChanged: (v) => setState(() => _audio48kChecked = v ?? false),
              ),
              const Divider(height: 18),
              // Pengaturan Hold-to-Edit & Fine Precision
              Row(
                children: [
                  const Text(
                    'Hold-to-Edit Grafik:',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  Expanded(
                    child: DoubleTapResetWrapper(
                      tooltip: 'Double-klik untuk reset Hold-to-Edit (400 ms)',
                      onReset: () => editor.setHoldToEditMs(400),
                      child: Slider(
                        min: 100,
                        max: 1000,
                        divisions: 18,
                        value: editor.holdToEditMs.toDouble(),
                        label: '${editor.holdToEditMs} ms',
                        onChanged: (v) => editor.setHoldToEditMs(v.round()),
                      ),
                    ),
                  ),
                  Text('${editor.holdToEditMs} ms', style: const TextStyle(fontSize: 11.5)),
                ],
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Fine Precision Mode (Langkah 0.01 / 1 Step)',
                  style: TextStyle(fontSize: 12),
                ),
                subtitle: const Text(
                  'Di Desktop, menahan tombol Shift juga mengaktifkan mode presisi ini.',
                  style: TextStyle(fontSize: 10.5, color: Colors.white54),
                ),
                value: editor.fineModeToggle,
                onChanged: editor.setFineModeToggle,
              ),
            ],
          ),
        ),
      ),
      actions: [
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Mode Demo Offline'),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.login, size: 16),
          label: Text(
            editor.isHardwareSyncing
                ? 'Lanjut ke Editor (Background Sync)'
                : 'Lanjut ke Editor',
          ),
        ),
      ],
    );
  }
}

class _CheckRow extends StatelessWidget {
  final bool checked;
  final String title;
  final String subtitle;
  final Widget? trailing;

  const _CheckRow({
    required this.checked,
    required this.title,
    required this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFF171E2E),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: checked ? const Color(0xFF00E676) : const Color(0xFF28354E),
        ),
      ),
      child: Row(
        children: [
          Icon(
            checked ? Icons.check_circle : Icons.radio_button_unchecked,
            color: checked ? const Color(0xFF00E676) : Colors.white38,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                Text(subtitle, style: const TextStyle(fontSize: 10.5, color: Colors.white60)),
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 6), trailing!],
        ],
      ),
    );
  }
}

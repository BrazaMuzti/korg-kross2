import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/midi/kross2_midi_service.dart';

/// Bottom sheet pemilihan port USB-MIDI Korg KROSS 2 + Live MIDI Log Monitor.
class MidiConnectionSheet extends StatelessWidget {
  const MidiConnectionSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final midi = context.watch<Kross2MidiService>();

    return Container(
      height: MediaQuery.of(context).size.height * 0.72,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: const BoxDecoration(
        color: Color(0xFF111622),
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.usb, color: Color(0xFF00E5FF)),
              const SizedBox(width: 8),
              const Text(
                'Koneksi USB-MIDI Korg KROSS 2',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              IconButton(
                onPressed: midi.refreshDevices,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          Text(
            midi.statusMessage,
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Text('Global MIDI Ch: '),
              DropdownButton<int>(
                value: midi.globalChannel,
                dropdownColor: const Color(0xFF1A2233),
                items: List.generate(
                  16,
                  (i) => DropdownMenuItem(value: i, child: Text('Ch ${i + 1}')),
                ),
                onChanged: (v) {
                  if (v != null) midi.setGlobalChannel(v);
                },
              ),
              const Spacer(),
              if (midi.isConnected)
                OutlinedButton(
                  onPressed: midi.disconnect,
                  child: const Text('Putuskan'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (midi.devices.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'Belum ada port MIDI ditemukan. Sambungkan kabel USB Korg KROSS 2 lalu tekan Refresh.',
                style: TextStyle(color: Colors.white54),
              ),
            )
          else
            SizedBox(
              height: 150,
              child: ListView.builder(
                itemCount: midi.devices.length,
                itemBuilder: (context, index) {
                  final dev = midi.devices[index];
                  final connected = midi.connectedDevice?.id == dev.id;
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.piano,
                      color: connected ? const Color(0xFF00E5FF) : Colors.white54,
                    ),
                    title: Text(dev.name),
                    subtitle: Text('${dev.type} · ${dev.id}'),
                    trailing: FilledButton(
                      onPressed: () => midi.connect(dev),
                      child: Text(connected ? 'Connected' : 'Connect'),
                    ),
                  );
                },
              ),
            ),
          const Divider(height: 18),
          const Text(
            'Live MIDI TX/RX Monitor',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF090C12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: ListView.builder(
                itemCount: midi.midiLog.length,
                itemBuilder: (context, index) => Text(
                  midi.midiLog[index],
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: Color(0xFF80D8FF),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

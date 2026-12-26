import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../state/kross2_stage_controller.dart';

/// Dialog Cloud & QR Setlist Sharing (ekspor JSON -> QR Code & impor JSON).
class QrSetlistDialog extends StatefulWidget {
  const QrSetlistDialog({super.key});

  @override
  State<QrSetlistDialog> createState() => _QrSetlistDialogState();
}

class _QrSetlistDialogState extends State<QrSetlistDialog> {
  final TextEditingController _importCtrl = TextEditingController();
  String? _status;

  @override
  void dispose() {
    _importCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final stage = context.watch<Kross2StageController>();
    final payload = stage.exportSetlistJson('Sunday Worship Set');

    return AlertDialog(
      backgroundColor: const Color(0xFF141923),
      title: const Row(
        children: [
          Icon(Icons.qr_code_2, color: Color(0xFF00E5FF)),
          SizedBox(width: 8),
          Text('QR & JSON Setlist Share'),
        ],
      ),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: QrImageView(
                  data: payload,
                  version: QrVersions.auto,
                  size: 200,
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: payload));
                  setState(() => _status = 'JSON Setlist disalin ke clipboard!');
                },
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('Salin JSON Setlist'),
              ),
              const Divider(height: 24),
              TextField(
                controller: _importCtrl,
                maxLines: 3,
                style: const TextStyle(fontSize: 12),
                decoration: const InputDecoration(
                  labelText: 'Impor Setlist JSON',
                  hintText: 'Tempel JSON dari QR/Cloud di sini...',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_status != null) ...[
                const SizedBox(height: 8),
                Text(
                  _status!,
                  style: const TextStyle(
                    color: Color(0xFF00E5FF),
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Tutup'),
        ),
        FilledButton(
          onPressed: () {
            try {
              stage.importSetlistJson(_importCtrl.text.trim());
              setState(() => _status = 'Setlist berhasil diimpor!');
            } catch (e) {
              setState(() => _status = 'Format JSON tidak valid: $e');
            }
          },
          child: const Text('Impor'),
        ),
      ],
    );
  }
}

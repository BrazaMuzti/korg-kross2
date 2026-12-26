import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/app_info.dart';

/// Membuka dialog **Tentang Aplikasi (About)** responsif untuk Desktop & Android.
Future<void> showAboutAppDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => const AboutAppDialog(),
  );
}

/// Dialog **Tentang Aplikasi** yang membaca seluruh konfigurasi dari [AppInfo]
/// (`lib/core/app_info.dart`).
class AboutAppDialog extends StatelessWidget {
  /// Opsional untuk pengujian unit/widget agar peluncuran URL bisa diintersepsi.
  final Future<bool> Function(Uri uri)? onLaunchUrl;

  const AboutAppDialog({
    super.key,
    this.onLaunchUrl,
  });

  Future<void> _openExternalUrl(BuildContext context, String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) {
      _showSnack(context, 'Tautan tidak valid: $rawUrl');
      return;
    }
    try {
      final launched = onLaunchUrl != null
          ? await onLaunchUrl!(uri)
          : await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && context.mounted) {
        _showSnack(context, 'Tidak dapat membuka tautan. Disalin ke clipboard.');
        await Clipboard.setData(ClipboardData(text: rawUrl));
      }
    } catch (_) {
      if (context.mounted) {
        await Clipboard.setData(ClipboardData(text: rawUrl));
        if (context.mounted) {
          _showSnack(context, 'Tautan disalin ke clipboard');
        }
      }
    }
  }

  Future<void> _copyText(BuildContext context, String value, {String? detail}) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (!context.mounted) return;
    _showSnack(
      context,
      detail == null ? 'Berhasil disalin' : 'Berhasil disalin ($detail)',
    );
  }

  void _showSnack(BuildContext context, String message) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontWeight: FontWeight.w700)),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  (IconData, Color) _socialStyle(String kind) => switch (kind) {
        'github' => (Icons.code_rounded, const Color(0xFFE2E8F0)),
        'youtube' => (Icons.play_circle_fill_rounded, const Color(0xFFFF3D57)),
        'instagram' => (Icons.camera_alt_rounded, const Color(0xFFE040FB)),
        'tiktok' => (Icons.music_video_rounded, const Color(0xFF00E5FF)),
        'facebook' => (Icons.public_rounded, const Color(0xFF42A5F5)),
        'email' => (Icons.email_rounded, const Color(0xFF00E676)),
        _ => (Icons.open_in_new_rounded, const Color(0xFF00E5FF)),
      };

  IconData _donationIcon(String platform) => switch (platform) {
        'saweria' => Icons.volunteer_activism_rounded,
        'trakteer' => Icons.local_cafe_rounded,
        'kofi' => Icons.coffee_rounded,
        'bmc' => Icons.local_cafe_outlined,
        _ => Icons.favorite_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final isWide = screen.width >= 780 && screen.height >= 440;
    final dialogW = (screen.width * 0.94).clamp(300.0, 920.0);
    final dialogH = (screen.height * 0.88).clamp(280.0, 740.0);

    final identityCard = _SectionCard(
      accentColor: const Color(0xFF00E5FF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF00E5FF), Color(0xFF7C4DFF)],
                  ),
                  borderRadius: BorderRadius.circular(13),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF00E5FF).withValues(alpha: 0.32),
                      blurRadius: 12,
                    ),
                  ],
                ),
                child: const Icon(Icons.piano, color: Colors.black, size: 28),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          AppInfo.appName,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: Colors.white,
                          ),
                        ),
                        Container(
                          key: const ValueKey('about_app_version_badge'),
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFF00E5FF).withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: const Color(0xFF00E5FF).withValues(alpha: 0.7),
                            ),
                          ),
                          child: const Text(
                            AppInfo.appVersion,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFF00E5FF),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      AppInfo.appTagline,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            AppInfo.shortDescription,
            style: TextStyle(fontSize: 12, height: 1.4, color: Color(0xFFD0D9EA)),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF0A0F1A),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: const Color(0xFF22304C)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(Icons.person_rounded, size: 15, color: Color(0xFF00E5FF)),
                    ),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: 'Pengembang: ',
                              style: TextStyle(fontSize: 11, color: Colors.white60),
                            ),
                            TextSpan(
                              text: AppInfo.developerName,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (AppInfo.developerLocation.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: EdgeInsets.only(top: 1),
                        child: Icon(Icons.location_on_rounded, size: 14, color: Color(0xFFFFC107)),
                      ),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          AppInfo.developerLocation,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white70,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    final releaseAndLicenseCard = _SectionCard(
      accentColor: const Color(0xFF7C4DFF),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionHeader(
            icon: Icons.new_releases_rounded,
            title: 'Catatan Rilis Beta & Lisensi',
            color: Color(0xFFB388FF),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              for (final feat in AppInfo.betaHighlights)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF7C4DFF).withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(
                      color: const Color(0xFF7C4DFF).withValues(alpha: 0.55),
                      width: 0.85,
                    ),
                  ),
                  child: Text(
                    feat,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFE0D4FF),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: const Color(0xFF0A0E17),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFF28344E)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 15, color: Colors.white54),
                SizedBox(width: 7),
                Expanded(
                  child: Text(
                    AppInfo.disclaimer,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.35,
                      color: Colors.white60,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('about_open_source_licenses_btn'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF00E5FF),
                side: BorderSide(color: const Color(0xFF00E5FF).withValues(alpha: 0.6)),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => showLicensePage(
                context: context,
                applicationName: AppInfo.appName,
                applicationVersion: AppInfo.appVersion,
                applicationLegalese: AppInfo.disclaimer,
                applicationIcon: const Padding(
                  padding: EdgeInsets.all(8),
                  child: Icon(Icons.piano, size: 36, color: Color(0xFF00E5FF)),
                ),
              ),
              icon: const Icon(Icons.gavel_rounded, size: 15),
              label: const Text(
                'Lisensi Open Source',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
    );

    final socialCard = _SectionCard(
      accentColor: const Color(0xFF00E676),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionHeader(
            icon: Icons.hub_rounded,
            title: 'Media Sosial & Tautan Komunitas',
            color: Color(0xFF00E676),
          ),
          const SizedBox(height: 8),
          for (int i = 0; i < AppInfo.socialLinks.length; i++) ...[
            if (i > 0) const SizedBox(height: 5),
            Builder(
              builder: (_) {
                final link = AppInfo.socialLinks[i];
                final (icon, color) = _socialStyle(link.kind);
                return InkWell(
                  key: ValueKey('about_social_${link.id}'),
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _openExternalUrl(context, link.url),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B101C),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF202D46)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Icon(icon, size: 16, color: color),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                link.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                link.subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 10,
                                  color: Colors.white60,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (link.kind == 'email')
                          IconButton(
                            key: const ValueKey('about_copy_email_btn'),
                            tooltip: 'Salin Email',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                            padding: const EdgeInsets.all(2),
                            onPressed: () => _copyText(
                              context,
                              AppInfo.contactEmail,
                              detail: 'Email',
                            ),
                            icon: const Icon(Icons.copy_rounded, size: 14, color: Colors.white60),
                          ),
                        const Icon(Icons.open_in_new_rounded, size: 14, color: Colors.white38),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );

    final donationCard = _SectionCard(
      accentColor: const Color(0xFFFFC107),
      backgroundColor: const Color(0xFF17160F),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionHeader(
            icon: Icons.volunteer_activism_rounded,
            title: AppInfo.donationTitle,
            color: Color(0xFFFFC107),
          ),
          const SizedBox(height: 6),
          const Text(
            AppInfo.donationMessage,
            style: TextStyle(fontSize: 11.5, height: 1.38, color: Color(0xFFF3E5AB)),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: [
              for (final d in AppInfo.donationLinks) ...[
                FilledButton.icon(
                  key: ValueKey('about_donation_${d.id}'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFFFC107),
                    foregroundColor: Colors.black,
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => _openExternalUrl(context, d.url),
                  icon: Icon(_donationIcon(d.platform), size: 15),
                  label: Text(
                    '${d.label} · ${d.subtitle}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900),
                  ),
                ),
                OutlinedButton.icon(
                  key: ValueKey('about_copy_donation_${d.id}'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFFD54F),
                    side: BorderSide(color: const Color(0xFFFFC107).withValues(alpha: 0.6)),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: () => _copyText(context, d.url, detail: d.label),
                  icon: const Icon(Icons.copy_rounded, size: 14),
                  label: Text(
                    'Salin Link ${d.label}',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ],
          ),
          if (AppInfo.donationAccounts.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final acc in AppInfo.donationAccounts)
              Container(
                margin: const EdgeInsets.only(top: 5),
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF0E121B),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: const Color(0xFFFFC107).withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            acc.label,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFFFC107),
                            ),
                          ),
                          Text(
                            acc.accountHolder.isEmpty
                                ? acc.accountNumber
                                : '${acc.accountNumber} · a.n. ${acc.accountHolder}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontFamily: 'monospace',
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _copyText(
                        context,
                        acc.accountNumber,
                        detail: acc.label,
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 14),
                      label: const Text('Salin', style: TextStyle(fontSize: 11)),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );

    return Dialog(
      key: const ValueKey('about_app_dialog'),
      backgroundColor: const Color(0xFF0E131E),
      insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFF00E5FF), width: 1.1),
      ),
      child: SizedBox(
        width: dialogW,
        height: dialogH,
        child: Column(
          children: [
            // Header Modal
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
              decoration: const BoxDecoration(
                color: Color(0xFF131A29),
                borderRadius: BorderRadius.vertical(top: Radius.circular(15)),
                border: Border(bottom: BorderSide(color: Color(0xFF22304C))),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 19, color: Color(0xFF00E5FF)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Tentang Aplikasi',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Tutup',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 19, color: Colors.white70),
                  ),
                ],
              ),
            ),

            // Body Responsif (2 kolom di Desktop/Tablet Landscape, 1 kolom di HP/Portrait)
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(12),
                child: isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 52,
                            child: Column(
                              children: [
                                identityCard,
                                const SizedBox(height: 10),
                                donationCard,
                                const SizedBox(height: 10),
                                releaseAndLicenseCard,
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 48,
                            child: socialCard,
                          ),
                        ],
                      )
                    : Column(
                        children: [
                          identityCard,
                          const SizedBox(height: 10),
                          donationCard,
                          const SizedBox(height: 10),
                          socialCard,
                          const SizedBox(height: 10),
                          releaseAndLicenseCard,
                        ],
                      ),
              ),
            ),

            // Footer
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: const BoxDecoration(
                color: Color(0xFF0B0F17),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(15)),
                border: Border(top: BorderSide(color: Color(0xFF1F2A40))),
              ),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      '${AppInfo.appName} · ${AppInfo.appVersion} · ${AppInfo.developerName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: Colors.white54),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF00E5FF),
                      foregroundColor: Colors.black,
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Tutup', style: TextStyle(fontWeight: FontWeight.w900)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final Color accentColor;
  final Color backgroundColor;
  final Widget child;

  const _SectionCard({
    required this.accentColor,
    this.backgroundColor = const Color(0xFF121826),
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: child,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final Color color;

  const _SectionHeader({
    required this.icon,
    required this.title,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

// Konfigurasi terpusat identitas aplikasi, pengembang, media sosial, donasi,
// catatan rilis, dan disclaimer untuk halaman Tentang Aplikasi (About).
//
// Seluruh teks, tautan komunitas, dan opsi donasi cukup diperbarui di file ini
// tanpa perlu mengubah kode UI.

class AppSocialLink {
  final String id;
  final String label;
  final String subtitle;
  final String url;

  /// Jenis ikon: `'github'`, `'youtube'`, `'instagram'`, `'tiktok'`, `'facebook'`, `'email'`.
  final String kind;

  const AppSocialLink({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.url,
    required this.kind,
  });
}

class AppDonationLink {
  final String id;
  final String label;
  final String subtitle;
  final String url;

  /// Platform donasi: `'saweria'`, `'trakteer'`, `'kofi'`, `'bmc'`, `'other'`.
  final String platform;

  const AppDonationLink({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.url,
    required this.platform,
  });
}

class AppDonationAccount {
  /// Nama bank atau e-wallet, misal `'BCA'`, `'DANA'`, `'GoPay'`, `'OVO'`.
  final String label;

  /// Nomor rekening / nomor e-wallet yang disalin ke clipboard.
  final String accountNumber;

  /// Nama penerima (opsional).
  final String accountHolder;

  const AppDonationAccount({
    required this.label,
    required this.accountNumber,
    this.accountHolder = '',
  });
}

class AppInfo {
  const AppInfo._();

  // ---------------------------------------------------------------------------
  // 1. IDENTITAS APLIKASI
  // ---------------------------------------------------------------------------
  static const String appName = 'Korg Kross 2 Editor';
  static const String appTagline =
      'Companion & Controller dua arah untuk Korg Kross 2';
  static const String appVersion = 'v0.9.0-beta';
  static const String developerName = 'Indra Nur Muhammad';
  static const String developerLocation = 'Kota Banjar, Jawa Barat Indonesia';
  static const String shortDescription =
      'Aplikasi kendali dua arah (SysEx/MIDI CC), Step Sequencer, Mixer 16-Channel, '
      'dan Custom Mapping. Mode Combi, Program, Sequencer, Style, Song, Live Stage '
      'untuk Korg Kross 2 di Linux, Windows, dan Android.';
  static const String contactEmail = 'indranurmuhammad@email.com';

  // ---------------------------------------------------------------------------
  // 2. MEDIA SOSIAL & TAUTAN KOMUNITAS
  // ---------------------------------------------------------------------------
  static const List<AppSocialLink> socialLinks = [
    AppSocialLink(
      id: 'github',
      label: 'GitHub Repository',
      subtitle: 'github.com/BrazaMuzti/korg-kross2 · Kode sumber, bug & rilis',
      url: 'https://github.com/BrazaMuzti/korg-kross2',
      kind: 'github',
    ),
    AppSocialLink(
      id: 'youtube',
      label: 'YouTube',
      subtitle: '@musikgram123 · Tutorial & demo Korg Kross 2',
      url: 'https://www.youtube.com/@musikgram123',
      kind: 'youtube',
    ),
    AppSocialLink(
      id: 'instagram_personal',
      label: 'Instagram · @indra_nurm',
      subtitle: 'instagram.com/indra_nurm',
      url: 'https://instagram.com/indra_nurm',
      kind: 'instagram',
    ),
    AppSocialLink(
      id: 'instagram_musikgram',
      label: 'Instagram · @_musik.gram',
      subtitle: 'instagram.com/_musik.gram',
      url: 'https://instagram.com/_musik.gram',
      kind: 'instagram',
    ),
    AppSocialLink(
      id: 'tiktok',
      label: 'TikTok · @indra_nm',
      subtitle: 'tiktok.com/@indra_nm',
      url: 'https://tiktok.com/@indra_nm',
      kind: 'tiktok',
    ),
    AppSocialLink(
      id: 'facebook_personal',
      label: 'Facebook · Indra Muhammad',
      subtitle: 'facebook.com/indra.muhammad.5',
      url: 'https://facebook.com/indra.muhammad.5',
      kind: 'facebook',
    ),
    AppSocialLink(
      id: 'facebook_musikgram',
      label: 'Facebook · Musikgram Musik',
      subtitle: 'facebook.com/musikgrammusik',
      url: 'https://facebook.com/musikgrammusik',
      kind: 'facebook',
    ),
    AppSocialLink(
      id: 'email',
      label: 'Email Kontak / Laporan Bug',
      subtitle: contactEmail,
      url: 'mailto:$contactEmail?subject=Korg%20Kross%202%20Editor%20($appVersion)',
      kind: 'email',
    ),
  ];

  // ---------------------------------------------------------------------------
  // 3. DUKUNGAN & DONASI
  // ---------------------------------------------------------------------------
  static const String donationTitle = 'Dukung Pengembangan';
  static const String donationMessage =
      'Dukungan Anda membantu pengembangan fitur baru dan pemeliharaan aplikasi ini.';

  static const List<AppDonationLink> donationLinks = [
    AppDonationLink(
      id: 'saweria',
      label: 'Saweria',
      subtitle: 'saweria.co/brazamuzti',
      url: 'https://saweria.co/brazamuzti',
      platform: 'saweria',
    ),
    // Tambahkan tautan lain jika ingin diaktifkan (Trakteer / Ko-fi / Buy Me a Coffee):
    // AppDonationLink(
    //   id: 'trakteer',
    //   label: 'Trakteer',
    //   subtitle: 'trakteer.id/...',
    //   url: 'https://trakteer.id/...',
    //   platform: 'trakteer',
    // ),
  ];

  /// Opsional: Daftar nomor rekening / e-wallet dengan tombol cepat "Salin".
  /// Biarkan kosong jika hanya memakai Saweria; isi kapan saja di sini.
  static const List<AppDonationAccount> donationAccounts = [
    // Contoh:
    // AppDonationAccount(
    //   label: 'DANA / GoPay / BCA',
    //   accountNumber: '081234567890',
    //   accountHolder: developerName,
    // ),
  ];

  // ---------------------------------------------------------------------------
  // 4. CATATAN RILIS & DISCLAIMER
  // ---------------------------------------------------------------------------
  static const List<String> betaHighlights = [
    'COMBI',
    'PROG',
    'SEQ',
    'Custom SysEx/CC Assign Persisten',
    'Android Gyroscope Lock',
    'Mode Combi, Program, Sequencer, Style, Song, Live Stage',
  ];

  static const String disclaimer =
      'Aplikasi ini adalah proyek independen oleh penggemar dan tidak berafiliasi '
      'secara resmi dengan Korg Inc.';
}

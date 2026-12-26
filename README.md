# Korg Kross 2 Editor (`kross2_controller`)

**Status:** Versi Beta (**`v0.9.0-beta`**)  
**Platform:** Linux Desktop · Windows · Android (Portrait & Landscape)

Aplikasi kendali dua arah (**SysEx / MIDI CC**), **Step Sequencer**, **Mixer 16-Channel**, dan **Custom Mapping** untuk synthesizer **Korg Kross 2** di Linux, Windows, dan Android.

---

## Fitur Utama Saat Ini (`v0.9.0-beta`)

- **Mode `COMBI` (Navigasi 1 Baris Terpadu `A–G`):**
  - **`A. Play`**: **16 Timbre Live Mixer** padat 1 layar ala Reaper (`INT/OFF/EXT`, `Volume`, `Pan`, `Mute/Solo` sejajar di samping fader, `Pad Sampler`, `Step`, serta Mini Monitor `Timbre / ARP / IFX-MFX`), **`Arp` A & B** (`Run 1–16`, `Scan Zone`), **`Audio / Controller`**, dan **`Realtime Controls`**.
  - **`B. Timbre`**: Grid matriks `Channel 1–16` (`Tone Adjust`, `MIDI / OSC`, `Pitch / Other`, `Delay`, `MIDI Filter`) dengan split otomatis `1–8` & `9–16` di mode Portrait.
  - **`C. Key / Vel Zone`**: Tabel matriks `Key Zone` & `Velocity Zone` + **Grafik Piano interaktif** (`Shift` multi-select, klik garis zona & velocity).
  - **`D. Drum Track`**: Pemilih pola drum melebar (`000 Off`–`772`), `Shift`, `MIDI Out Ch`, `Trigger`, `Zone`, dan Grafik Piano.
  - **`E. Step` (Step Sequencer `12 × 64`)**: Sinkronisasi **SysEx Bitmask 12-bit TX/RX**, Playback Engine internal (`Korg Kross 2 MIDI Out` & `Custom App Sampler`), auto-detect status `PLAY/RUN` dari MIDI masuk, Preset Genre/Dinamika, serta ekspor/impor **JSON & MIDI (`.mid`)**.
  - **`F. IFX` & `G. MFX`**: Routing `IFX1–5`, `DKit IFX Patch`, `Post-IFX Mixer`, dan editor parameter efek lengkap.
- **Mode `PROG` & `SEQ`:**
  - **`PROG` (`A–J`)**: Navigasi 1 baris terpadu, editor mendalam (`Basic`, `OSC/Pitch`, `Filter`, `Amp`, `LFO`, `AMS Mix`, `Step Seq`, `IFX`, `MFX`), dan popup **Browse Prog** dengan sistem rating bintang persisten (`1–5★`).
  - **`SEQ` (`A–G`)**: **`A1. Track Mixer`** 16-channel padat 1 layar ala Reaper dengan state terisolasi dari `COMBI`, transport bar, `A2. Loop / Pattern`, `A3. Realtime Controls`, `B. Track Edit / Event`, `C. Key/Vel Zone`, `D. Drum Track`, `E. Step`, `F. IFX`, `G. MFX`.
- **Mode Tambahan:** `Stage & Worship View`, `CC Performance & 16-Ch Mixer`, `STYLE (Universal Arranger)`, dan `GLOBAL / MEDIA`.
- **`Diagnosis` (`SysEx/CC Learn`) & Mode `ASSIGN` Persisten:**
  - Tangkap paket SysEx (`17B`/`18B`) & MIDI CC real-time dari hardware (mendukung mode *Float / Split-Screen*).
  - Fitur **`ASSIGN`** pada `F. IFX` & `G. MFX` dengan penyimpanan lokal permanen (**auto-save / auto-load** + Export/Import JSON).
- **Android Touch & Gyroscope / Tilt Controller:**
  - Kunci orientasi layar otomatis (*Orientation Locked*) saat **Gyroscope / Tilt Controller** aktif, serta overlay **Kaca Pembesar (*Magnifier Preview*)** saat menggeser knob & fader.

---

## Cara Menjalankan dari Source Code

Pastikan **Flutter SDK** (`>= 3.3.0`) sudah terpasang (`flutter doctor`), lalu jalankan perintah berikut dari folder proyek:

```bash
# 1. Unduh dependensi
flutter pub get

# 2. Jalankan verifikasi & unit test
flutter analyze --no-fatal-infos
flutter test

# 3. Jalankan aplikasi sesuai platform target
flutter run -d linux      # Linux Desktop
flutter run -d windows    # Windows Desktop (jalankan `flutter create --platforms=windows .` bila folder windows/ belum ada)
flutter run -d android    # Android (hubungkan Korg Kross 2 via kabel USB OTG)
```

> **Catatan Koneksi Korg Kross 2:** Pastikan opsi **`Enable Exclusive = ON`** aktif di menu `GLOBAL > G-MIDI > FILTER` pada Korg Kross 2 agar komunikasi SysEx dua arah berjalan optimal.  
> **Catatan Linux Desktop:** Diperlukan pustaka pengembangan ALSA & GTK (`libasound2-dev` / `alsa-lib`, `gtk3`).

---

## Pengembang & Dukungan

- **Pengembang:** Indra Nur Muhammad (`Kota Banjar, Jawa Barat Indonesia`)
- **Repositori:** [github.com/BrazaMuzti/korg-kross2](https://github.com/BrazaMuzti/korg-kross2)
- **YouTube:** [@musikgram123](https://www.youtube.com/@musikgram123)
- **Dukung Pengembangan (Saweria):** [saweria.co/brazamuzti](https://saweria.co/brazamuzti)

---

## Disclaimer

*Aplikasi ini adalah proyek independen oleh penggemar dan tidak berafiliasi secara resmi dengan Korg Inc. Semua merek dagang seperti KORG dan KROSS 2 adalah milik pemegang hak masing-masing.*

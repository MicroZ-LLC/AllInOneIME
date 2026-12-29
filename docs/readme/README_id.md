<div align="center">

[English](../../README.md) · [简体中文](../../README.zh-CN.md) · [繁體中文](README_zh-TW.md) · [日本語](README_ja.md) · [한국어](README_ko.md) · [Français](README_fr.md) · [Deutsch](README_de.md) · [Español](README_es.md) · [Português (Brasil)](README_pt-BR.md) · [Italiano](README_it.md) · [Русский](README_ru.md) · [Tiếng Việt](README_vi.md) · [ไทย](README_th.md) · **Bahasa Indonesia** · [हिन्दी](README_hi.md) · [العربية](README_ar.md) · [Türkçe](README_tr.md)

*Ini adalah terjemahan dari README berbahasa Inggris; jika keduanya berbeda, [versi bahasa Inggris](../../README.md) yang berlaku.*

<br>

<img src="../../Resources/AppIcon.png" width="112" alt="Ikon AllInOneIME">

# AllInOneIME

## Di mana pun Anda mengetik, AI menyala.

**Di aplikasi apa pun, ketik `@` dan apa pun yang Anda punya. Daftarnya menyarankan apa yang bisa dilakukan dengannya, yang paling mungkin lebih dulu. ⏎ dan selesai.**

**[Unduh](https://allinoneime.com/download)** · **[Panduan pengguna](https://allinoneime.com/guide/)** · **[Situs web](https://allinoneime.com)**

[![Rilis](https://img.shields.io/github/v/release/MicroZ-LLC/AllInOneIME?label=release&color=3b82f6)](https://github.com/MicroZ-LLC/AllInOneIME/releases/latest)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-111?logo=apple&logoColor=white)](#instalasi)
[![Dinotarisasi oleh Apple](https://img.shields.io/badge/Apple-notarized-0a84ff?logo=apple&logoColor=white)](#instalasi)
[![Lisensi: FSL-1.1-ALv2](https://img.shields.io/badge/license-FSL--1.1--ALv2-f59e0b)](../../LICENSE)

<img src="../media/agent-slack-en.webp" width="100%" alt="Serahkan tugas ke @agent di Slack, kerjakan hal lain, dan hasilnya kembali ke kotak pesan.">

**Serahkan tugas ke `@agent` di Slack, kerjakan hal lain, dan hasilnya kembali ke kotak pesan.**

</div>

## Fitur

- **[Pelengkapan otomatis](../input.md#autocomplete-beta-new)**: ketik saja. `3+5=` menjadi `8`, `5 miles` menjadi kilometer, `3pm PST` menjadi waktu setempat Anda, dan `Tab` memasukkannya. Tulis janji beserta waktunya, lalu `Tab` menambahkan pengingat. Kalimat yang belum selesai juga dilengkapi. Masuk, lalu aktifkan di pengaturan.
- **Tulis seadanya, pilih yang lebih baik**: `@improve` memperhalus, `@translate` menerjemahkan, dan `@reply` membalas pesan. Anda juga bisa memilih teks yang sudah ada lalu mengetik `@`.
- **Untuk meminta sesuatu, `@`**: Ajukan pertanyaan, buka aplikasi, atau serahkan tugas ke Claude Code dengan `@agent`. Tidak ada perintah yang perlu dihafal: daftarnya memberi tahu apa yang dilakukan `⏎`.
- **Bahasa Mandarin dan Inggris tanpa beralih**: Bisa mengetik bahasa Inggris, Mandarin (Pinyin, Shuangpin, Zhuyin, Wubi, Quick), Prancis, Korea, dan Hindi.
- **[Riwayat papan klip](../input.md#clipboard-history-new)**: ⌃V menampilkan teks dan gambar yang baru Anda salin dan memasukkan yang Anda pilih.
- **[Perintah buatan sendiri](../own-commands.md)**: Tambahkan perintah di pengaturan: instruksi AI, program, halaman web, teks, atau saran dari program.

## Baru di 0.8.0

- **[`@agent` di Slack](../guide/commands/agent.md)**: Claude Code bekerja di latar belakang dan menaruh jawabannya kembali ke kotak pesan, untuk Anda baca dan kirim. Di aplikasi lain, klik tugas yang selesai untuk kembali ke tempat Anda memintanya, dan jawabannya tampil di samping kursor.
- **[Bahasa Mandarin setelah `@`](../guide/features/typing-chinese.md)** diketik seperti di tempat lain, dan ⏎ memasukkan huruf apa adanya, sehingga kata bahasa Inggris masuk ke kalimat Mandarin tanpa beralih. Huruf seperti `xswl` yang Anda masukkan dengan ⏎ akan diingat.
- **Pinyin yang keliru diketik dalam bahasa Inggris**: pilih hurufnya, ketik `@`, lalu ⏎ mengubahnya menjadi aksara Mandarin, di Mac ini, tanpa AI.
- **[Kunci papan ketik](../guide/features/clean-keyboard.md)** (dari panel bilah menu) untuk membersihkannya; tahan gembok di layar selama 3 detik untuk membukanya.
- **[Pengaturan](../settings.md)** kini lima halaman yang lebih ringkas, dan ⓘ kecil menjelaskan kegunaan sebuah fitur.
- **Tampilan baru** untuk panel perintah, panel bilah menu, dan pengaturan, dengan kursor yang memancarkan cahaya lembut.

[Semua perubahan](../../CHANGELOG.md)

## Instalasi

1. [Unduh](https://allinoneime.com/download), buka berkasnya, lalu klik dua kali **Install AllInOneIME**. Perlu macOS 14 atau yang lebih baru, dengan chip Apple atau Intel.
2. Lalu tambahkan AllInOneIME ke sumber input Anda sekali (System Settings → Keyboard → Text Input → Input Sources → Edit… → + → **English** → AllInOneIME), dan beralih ke sana dengan Ctrl+Space. Saat pertama dijalankan, ia meminta izin Accessibility yang dibutuhkannya. Cara menambahkannya, pertama kali menjalankan, memperbarui, menghapus instalasi, dan membangun dari kode sumber: [Detail instalasi](../install.md).

## Menyiapkan AI

Masuk ke AllInOneIME Cloud untuk 200 permintaan gratis per hari, atau pakai AI Anda sendiri: Claude, Gemini, layanan yang kompatibel dengan OpenAI, Amazon Bedrock, Apple Intelligence di Mac ini, atau CLI yang sudah Anda punya, seperti Claude Code. [Menyiapkan AI](../ai-setup.md)

## Privasi

Pengetikan bersifat lokal. Teks keluar saat Anda sengaja mengirimnya (tombol aksi pada perintah), atau dengan fitur yang Anda aktifkan yang menyatakan mengirim teks, seperti pelengkapan otomatis, dan hanya ke penyedia AI atau layanan yang disebutkan untuknya. Log tidak mencatat apa yang Anda ketik. Pelengkapan otomatis adalah pengecualian: selalu memakai AllInOneIME Cloud, apa pun AI yang Anda pilih, dan mati secara bawaan. [Privasi](../privacy.md)

## Selengkapnya

- [Panduan pengguna](https://allinoneime.com/guide/)
- [Aplikasi tempat ia bekerja](../app-support.md)
- [Referensi terperinci (bahasa Inggris)](../README.md)
- [Tanya jawab dan pemecahan masalah](https://github.com/MicroZ-LLC/AllInOneIME/wiki)
- Cara membangun, menguji, dan mengubah AllInOneIME: [Detail pengembangan](../development.md), dan [AGENTS.md](../../AGENTS.md), aturan yang diikuti setiap perubahan.

## Lisensi

Copyright © 2026 MicroZ LLC. Kode sumber tersedia di bawah [Functional Source License 1.1](../../LICENSE) (FSL-1.1-ALv2): gunakan, baca, ubah, dan bagikan untuk apa pun selain produk pesaing. Setiap versi menjadi Apache-2.0 dua tahun setelah dirilis. Versi sampai 0.6.1 dirilis di bawah GPL-3.0 dan tetap tersedia di bawahnya.

Komponen pihak ketiga (librime dan plugin-nya di bawah BSD-3-Clause; paket bahasa Mandarin, data dan skrip Lua rime-ice di bawah GPL-3.0 dan data Quick di bawah LGPL-3.0, tidak satu pun ada di dalam aplikasi; data Zhuyin, rime-bopomofo, rime-terra-pinyin, rime-stroke, dan rime-essay, serta milik Wubi, rime-wubi, di bawah LGPL-3.0) tercantum di [THIRD_PARTY_NOTICES.md](../../THIRD_PARTY_NOTICES.md).

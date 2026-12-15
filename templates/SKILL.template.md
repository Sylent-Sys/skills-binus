---
name: binus-nama-skill
description: Apa yang dikerjakan skill ini, dalam satu atau dua kalimat. Lalu kapan agent harus memakainya, dengan kata-kata yang benar-benar diketik pengguna, misalnya "bawa ke prod", "cek pipeline UAT". Maksimal 1024 karakter, tanpa tanda kurung siku lancip.
compatibility: Tulis hanya kalau perlu, misalnya "Needs git and PowerShell 7 (pwsh); the az CLI for PRs."
metadata:
  owner: BINUS IT
  version: "1.0"
---

# Judul skill

Satu paragraf: masalah apa yang diselesaikan, dan kesalahan mahal apa yang ingin dihindari. Jelaskan alasannya, bukan hanya aturannya, supaya agent bisa menilai sendiri kasus yang tidak tertulis.

Baca [references/contoh.md](references/contoh.md) sebelum ... (hapus baris ini kalau tidak ada file referensi).

## Pengaturan pribadi

Kalau skill butuh nilai per orang (nama branch, author git, folder kerja), jangan tulis nilainya di sini. Jelaskan cara agent menemukannya (memori, file instruksi pengguna, perintah git) dan minta pengguna mengonfirmasi sekali.

## Aturan dasar

- Hal yang tidak boleh dilakukan tanpa izin pengguna (push, membuat PR, menghapus, dll.).
- Rahasia: jangan mencetak token atau key; pakai placeholder.

## Langkah

### 1. ...

### 2. ...

## Laporan akhir

Format jawaban untuk pengguna, dalam bahasa pengguna.

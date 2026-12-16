# Aturan untuk agent yang mengedit repo ini

Repo ini adalah kumpulan skill agent AI untuk tim BINUS IT, publik di GitHub (Sylent-Sys/skills-binus), dipakai bersama oleh rekan kerja lewat `npx skills`, plugin Claude Code, atau `tools/install.ps1`. Setiap perubahan di sini langsung sampai ke laptop orang lain pada update berikutnya, jadi perlakukan isi skill seperti kode produksi.

## Struktur

- `skills/<nama>/SKILL.md`: satu skill per folder, format [Agent Skills](https://agentskills.io/specification). File pendukung di `references/` (dibaca agent saat perlu), `scripts/` (dijalankan agent), `assets/`.
- `.claude-plugin/marketplace.json`: katalog plugin Claude Code. Daftar `skills` di dalamnya dibuat oleh `tools/validate.ps1 -UpdateMarketplace`, jangan diedit manual.
- `templates/SKILL.template.md`: titik awal skill baru.
- `tools/`: `validate.ps1` (cek), `install.ps1`/`install.sh` (pasang), `package.ps1` (zip untuk claude.ai). `dist/` adalah hasil build dan tidak di-commit.

## Membuat atau mengubah skill

- **Nama:** folder dan `name` sama persis, huruf kecil, angka dan tanda hubung tunggal, maksimal 64 karakter, diawali `binus-`.
- **Deskripsi** (maksimal 1024 karakter, tanpa `<` atau `>`): apa yang dikerjakan dan kapan dipakai, dengan frasa yang benar-benar diketik pengguna dalam bahasa Indonesia dan Inggris. Ini satu-satunya bagian yang dilihat agent saat memilih skill, jadi buat agak "memaksa" supaya skill tidak terlewat.
- **Isi:** tulis untuk agent mana pun, bukan hanya satu produk. Sebut tindakan secara umum ("tanya pengguna", "simpan di memori atau file instruksi pengguna"), bukan nama tool internal agent tertentu. Jelaskan alasan di balik aturan supaya agent bisa menilai kasus yang tidak tertulis. Di bawah 500 baris; detail dipindah ke `references/` dengan tautan relatif satu tingkat.
- **Nilai pribadi** (nama branch, author git, email, path lokal) tidak boleh ditulis di skill. Ikuti pola bagian "Personal settings" di `skills/binus-promote-to-prod/SKILL.md`: jelaskan cara menemukannya dan minta konfirmasi pengguna.
- **Keamanan:** tidak ada secret, connection string, token, data mahasiswa, atau data pegawai, termasuk sebagai contoh. Pakai placeholder yang jelas palsu. Karena repo ini publik, detail keamanan sistem (celah, bypass, konfigurasi auth) serta ID dan alamat internal yang tidak diperlukan skill juga tidak boleh masuk; pengetahuan seperti itu tinggal di memori lokal pengguna. Skill yang bisa push, membuat PR, menghapus, atau mengubah sistem harus menyuruh agent meminta izin pengguna dulu.
- **Skrip:** utamakan PowerShell 7 (jalan di Windows, macOS, Linux), mandiri tanpa dependensi tambahan, aman dijalankan ulang, dan beri pesan error yang jelas. Skrip yang hanya membaca lebih disukai. Uji di repo uji buatan, jangan di repo kerja yang asli. File `.sh` harus LF.
- **Skill dari riwayat kerja pengguna:** ikuti `skills/binus-skill-from-history/SKILL.md`. Riwayat (transkrip agent, memori, shell history) dibaca hanya seizin pengguna, dan draf dipindai dengan `scripts/Test-SkillDraft.ps1` milik skill itu sebelum masuk repo.
- **Pustaka atau layanan baru:** sebutkan di PR supaya lisensinya dicek dan melewati review teknologi Divisi IT.

## Sebelum selesai

1. `pwsh -NoProfile -File tools/validate.ps1 -UpdateMarketplace`, lalu pastikan tidak ada `ERROR`. Skrip ini merender setiap diagram Mermaid di markdown repo dengan mermaid-cli (`mmdc`), karena GitHub menampilkan diagram yang rusak sebagai kotak error. Kalau `mmdc` belum terpasang dan perubahan menyentuh diagram, pasang dulu (`npm i -g @mermaid-js/mermaid-cli`); jangan lewati dengan `-SkipMermaid`. Placeholder di dalam diagram harus berada di label berkutip.
2. Tambahkan atau perbarui baris skill di tabel "Daftar skill" di `README.md`.
3. Naikkan `metadata.version` di frontmatter skill yang berubah.
4. Jangan commit atau push tanpa diminta pengguna. Commit memakai identitas git kerja pengguna.

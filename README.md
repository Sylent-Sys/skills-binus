# skills-binus

> Repo pribadi yang dikelola [Sylent-Sys](https://github.com/Sylent-Sys) untuk rekan kerja di BINUS IT. Bukan rilis resmi BINUS.

Kumpulan skill agent AI untuk pekerjaan tim BINUS IT. Setiap skill adalah satu folder `skills/<nama>/` berisi `SKILL.md` (instruksi untuk agent) plus file pendukung opsional (`references/`, `scripts/`). Formatnya mengikuti standar terbuka [Agent Skills](https://agentskills.io/specification), jadi skill yang sama bisa dipakai di Claude Code, Codex, Cursor, GitHub Copilot, Gemini CLI, OpenCode, Windsurf, Kiro, dan agent lain yang mendukung standar itu.

## Daftar skill

| Skill | Kegunaan | Butuh |
|---|---|---|
| [binus-promote-to-prod](skills/binus-promote-to-prod/SKILL.md) | Membawa perubahan dari dev/UAT ke prod di repo Azure DevOps: memilih commit, cherry-pick ke branch prod pribadi, cek build dan dampak ke pengguna prod, lalu membuat atau memperbarui satu PR ke prod (tidak pernah di-complete). Juga menjawab "commit/fitur ini sudah masuk prod belum?" | git, PowerShell 7 (`pwsh`), `az` CLI atau web UI Azure DevOps |
| [binus-prod-incident](skills/binus-prod-incident/SKILL.md) | Investigasi masalah di prod/UAT sampai ketemu akar masalahnya, tanpa mengubah apa pun di prod: menelusuri kode yang benar-benar ter-deploy di semua lapisan, query data prod read-only yang sempit, memeriksa klaim analisis orang lain atau AI lain satu per satu, menyiapkan query KQL plus panduan membaca hasilnya untuk tim Infra, dan laporan dengan bukti E1…En yang sudah bersih dari data pribadi (skrip `Protect-Evidence.ps1`) | git, akses baca repo; PowerShell 7 untuk skrip bukti |
| [binus-skill-from-history](skills/binus-skill-from-history/SKILL.md) | Menjadikan pekerjaan yang sering diulang bersama agent sebagai skill baru, dari riwayat kerja pengguna sendiri: sesi agent sebelumnya, memori dan file instruksi, git log, PR, atau percakapan saat ini. Riwayat hanya dibaca seizin pengguna; pesan pengguna di transkrip Claude Code dan Codex diambil tanpa output tool (skrip `Get-UserMessages.ps1`). Mencari kandidat, menjadikan koreksi pengguna aturan beserta alasannya, membersihkan secret, data pribadi, dan detail internal (skrip `Test-SkillDraft.ps1`), menguji draf pada kasus lama, lalu mengusulkannya ke repo ini lewat PR atau menyimpannya sebagai skill pribadi | PowerShell 7 (`pwsh`), git; `gh` CLI atau web UI GitHub untuk PR |
| [binus-leave-request](skills/binus-leave-request/SKILL.md) | Menyusun email permohonan cuti, izin, atau sick leave ke atasan dengan format yang biasa dipakai pengguna sendiri (penerima, Cc, urutannya, sapaan, subjek), dipelajari dari email cuti di Sent Items seizin pengguna atau dari memori. Mengecek tanggal dan nama hari, jarak pemberitahuan, dan jadwal tugas tim seperti standby ujian. Tidak mengarang alasan atau aturan HR, dan hanya mengirim setelah pengguna menyetujui teks akhirnya | Akses ke mailbox (Outlook web atau desktop) hanya untuk mempelajari format atau menaruh draf; opsional PowerShell 7 untuk nama hari |
| [binus-bipo](skills/binus-bipo/SKILL.md) | Mengoperasikan BiPo (BIPO Cloud HRMS) lewat browser: mengajukan cuti, sick leave, atau jenis cuti lain, mengecek saldo, pending approval, dan riwayat cuti, lalu memastikan pengajuan benar-benar tercatat di Leave Record. Mencari menu dan field berdasarkan fungsinya dan membaca ulang setiap nilai, supaya tetap jalan kalau tampilan BiPo berubah; label yang terakhir terlihat dipisah di `references/ui-notes.md`. Pengguna login sendiri, dan Submit hanya dilakukan setelah pengguna menyetujui nilai akhirnya | Browser yang bisa dikendalikan agent (browser bawaan atau ekstensi Chrome) |
| [binus-system-design](skills/binus-system-design/SKILL.md) | Dokumen desain sistem lengkap ala system analyst, dari permintaan unit, dokumen lama, dan kode yang ada: lingkup, proses as-is dan to-be, kebutuhan ber-ID (FR/BR/NFR) dengan kriteria penerimaan, model data, kontrak API, arsitektur di stack Azure tim, keamanan dan privasi, rilis dan migrasi, skenario uji yang tertelusur ke kebutuhan, keputusan desain, dan pertanyaan terbuka. Markdown + Mermaid, mode Full atau Light, dengan skrip pemeriksa `Test-DesignDoc.ps1` | Markdown; PowerShell 7 untuk skrip pemeriksa; opsional mermaid-cli (`npm i -g @mermaid-js/mermaid-cli`) untuk merender diagram |

Semua skill di atas kecuali leave-request dan bipo bisa memakai [skill pendamping](#skill-pendamping-opsional) superpowers kalau terpasang, dan promote-to-prod, prod-incident, serta system-design juga memakai anti-slop, tanpa mewajibkannya. Leave-request sengaja tidak memakai keduanya karena format email pengguna sendiri yang diikuti, dan bipo hanya mengoperasikan aplikasi sehingga tidak membutuhkannya.

## Cara pasang

Repo: [github.com/Sylent-Sys/skills-binus](https://github.com/Sylent-Sys/skills-binus). Repo ini publik, jadi tidak perlu login GitHub untuk memasangnya.

Pilih **satu** cara per agent. Kalau satu skill terpasang dua kali (misalnya lewat `npx skills` dan lewat plugin Claude Code), agent akan melihat dua salinan.

### A. `npx skills` — untuk semua agent sekaligus

Memakai CLI `skills` ([vercel-labs/skills](https://github.com/vercel-labs/skills), lisensi MIT, butuh Node.js 22.20 atau lebih baru). CLI ini mendeteksi agent yang terpasang dan menautkan skill ke folder masing-masing. Tim memakai versi yang dikunci, saat ini **1.11.0**.

```powershell
$env:DISABLE_TELEMETRY = '1'
npx skills@1.11.0 add Sylent-Sys/skills-binus -g
```

- `-g` memasang untuk semua proyek di laptop Anda. Tanpa `-g`, skill dipasang ke proyek di folder aktif.
- `--list` hanya menampilkan isi repo; `-s binus-promote-to-prod` memilih satu skill; `-a claude-code` memilih agent. Lihat `npx skills@1.11.0 add --help`.
- Perbarui dengan `npx skills@1.11.0 update -g`, hapus dengan `npx skills@1.11.0 remove binus-promote-to-prod -g`.
- **Kenapa `DISABLE_TELEMETRY`:** CLI ini mengirim telemetri anonim ke skills.sh. Untuk repo GitHub publik, telemetri itu memuat nama repo dan skill, sehingga instalasi rekan kerja tercatat di direktori skills.sh. Matikan kalau tidak perlu. Variabel ini juga mematikan permintaan audit keamanan ke skills.sh. Supaya permanen, set variabel `DISABLE_TELEMETRY=1` di environment user Anda.
- **Kenapa versinya dikunci:** `npx skills` tanpa versi mengunduh rilis terbaru dari npm setiap kali dijalankan, jadi kode yang berjalan di laptop rekan bisa berubah tanpa ada yang mengeceknya. Untuk menaikkan versi: lihat versi terbaru dengan `npm view skills version`, baca catatan rilisnya di repo vercel-labs/skills, lalu ganti angka versi di README ini lewat PR.

### B. Plugin Claude Code

Di Claude Code:

```text
/plugin marketplace add Sylent-Sys/skills-binus
/plugin install binus-skills@binus-it
```

Skill muncul dengan nama `binus-skills:<nama-skill>`. Perbarui dengan `/plugin marketplace update binus-it`.

### C. Clone + skrip install — tanpa Node, tanpa telemetri

```powershell
git clone https://github.com/Sylent-Sys/skills-binus.git "$HOME\Documents\Project\skills-binus"
pwsh -NoProfile -File "$HOME\Documents\Project\skills-binus\tools\install.ps1"
```

Di macOS/Linux tanpa `pwsh`: `bash tools/install.sh`.

Skrip ini membuat tautan (junction di Windows) dari folder skill setiap agent yang terdeteksi ke clone ini, jadi cukup `git pull` untuk memperbarui semuanya. Opsi:

| Opsi (`install.ps1` / `install.sh`) | Fungsi |
|---|---|
| `-Agent claude,codex` / `--agent claude,codex` | Pilih agent: `claude`, `codex`, `cursor`, `copilot`, `gemini`, `opencode`, `windsurf`, `kiro`, `auto` (bawaan), `all` |
| `-Skill <nama>` / `--skill <nama>` | Pasang skill tertentu saja |
| `-Copy` / `--copy` | Salin, bukan tautkan. Jalankan ulang setelah `git pull` |
| `-Project <folder>` / `--project <folder>` | Salin ke `.claude/skills` dan `.agents/skills` sebuah repo proyek, supaya semua yang clone proyek itu ikut mendapatkannya |
| `-Uninstall` / `--uninstall` | Hapus yang dipasang skrip ini saja |
| `-WhatIf` (PowerShell) | Tampilkan rencana tanpa mengubah apa pun |

Skrip ini tidak pernah menimpa folder yang bukan buatannya, misalnya skill dengan nama sama yang dipasang lewat `npx skills`; folder seperti itu dilewati dan dilaporkan.

### D. Claude.ai / Claude Desktop (chat)

```powershell
pwsh -NoProfile -File tools/package.ps1
```

Hasilnya `dist/<nama-skill>.zip`, yang bisa diunggah di pengaturan skill Claude kalau organisasi mengizinkan. Catatan: `binus-promote-to-prod` butuh git dan repo lokal, jadi paling berguna di agent coding (Claude Code, Codex, Cursor, dll.).

### Folder skill per agent

Untuk referensi, atau kalau mau menyalin manual. Sumber: tabel agent di dokumentasi CLI `skills`.

| Agent | Global | Per proyek |
|---|---|---|
| Claude Code | `~/.claude/skills/` | `.claude/skills/` |
| Codex | `~/.agents/skills/` | `.agents/skills/` |
| Cursor | `~/.cursor/skills/` | `.agents/skills/` |
| GitHub Copilot | `~/.copilot/skills/` | `.agents/skills/` |
| Gemini CLI | `~/.gemini/skills/` | `.agents/skills/` |
| OpenCode | `~/.config/opencode/skills/` | `.agents/skills/` |
| Windsurf | `~/.codeium/windsurf/skills/` | `.windsurf/skills/` |
| Kiro CLI | `~/.kiro/skills/` | `.kiro/skills/` |

## Skill pendamping (opsional)

Skill di repo ini bisa memakai dua kumpulan skill pihak ketiga kalau sudah terpasang, dan tetap berjalan penuh tanpa keduanya.

| Kumpulan | Skill yang dipakai | Untuk |
|---|---|---|
| [obra/superpowers](https://github.com/obra/superpowers) (MIT) | brainstorming, writing-plans, systematic-debugging, verification-before-completion, using-git-worktrees, writing-skills | Dialog penggalian kebutuhan dan rencana implementasi (system-design), disiplin mencari akar masalah (prod-incident), worktree dan verifikasi sebelum PR (promote-to-prod), metode uji draf skill (skill-from-history) |
| [miqdadbadjuber/anti-slop](https://github.com/miqdadbadjuber/anti-slop) (MIT) | antislop-copywriting, antislop-ui, antislop-human, bersama inti antislop | Prosa dokumen desain, laporan insiden, dan deskripsi PR; bagian UI di dokumen desain |

Setiap skill BINUS punya bagian "Working with other skills" yang menyebut apa yang dipakai dari pendamping dan di mana aturan BINUS menang. Contohnya, brainstorming hanya dipakai untuk dialog penggalian kebutuhan sementara dokumennya tetap template BINUS, dan finishing-a-development-branch tidak dipakai karena PR prod tidak pernah di-complete.

Pasang dengan versi yang dikunci (saat dicek: superpowers v7.1.0, anti-slop v4.1.1). Untuk naik versi, ganti tag di perintah ini lewat PR setelah membaca catatan rilisnya.

```powershell
$env:DISABLE_TELEMETRY = '1'
npx skills@1.11.0 add https://github.com/obra/superpowers/tree/v7.1.0 -g
npx skills@1.11.0 add https://github.com/miqdadbadjuber/anti-slop/tree/v4.1.1 -g
```

Di Claude Code keduanya juga tersedia sebagai plugin (lihat README masing-masing repo); plugin mengikuti versi terbaru, bukan versi yang dikunci.

Pertimbangkan sebelum memasang:

- superpowers mengubah cara kerja agent secara menyeluruh: agent diminta memeriksa skill sebelum setiap jawaban, dan beberapa skillnya mewajibkan dirinya dipakai, misalnya brainstorming sebelum pekerjaan kreatif apa pun. Versi pluginnya juga memasang hook yang berjalan setiap sesi dimulai; lewat `npx skills` yang terpasang hanya folder skill.
- anti-slop menyatakan dirinya bukan untuk pekerjaan backend, data, atau infrastruktur, jadi di sini perannya terbatas pada tulisan dan UI.
- superpowers mendahulukan instruksi pengguna (CLAUDE.md, AGENTS.md) atas skillnya. Kalau ingin urutan prioritas ini berlaku di semua pekerjaan, bukan hanya saat skill BINUS aktif, tambahkan di file instruksi Anda:

```markdown
## Skill pendamping
- Desain sistem BINUS memakai template binus-system-design; brainstorming hanya untuk dialog penggalian kebutuhan.
- PR ke prod tidak pernah di-complete atau di-merge, apa pun saran skill lain.
- Saat investigasi insiden, prod hanya dibaca; perbaikan adalah langkah terpisah yang disetujui.
```

## Pengaturan pribadi

Skill di repo ini tidak menyimpan nilai per orang (nama di branch pribadi, nama author git, identitas git kerja, folder kerja). Saat pertama dipakai, agent mencarinya di memori atau file instruksi Anda, atau menebaknya dari git lalu meminta konfirmasi. Supaya tidak ditanya lagi, simpan di file instruksi global agent Anda (misalnya `~/.claude/CLAUDE.md` untuk Claude Code):

```markdown
## Pengaturan pribadi untuk skill BINUS
- Nama di branch pribadi: budi (dev-budi, prod-budi, prod-budi-universal)
- Nama author git: Budi Santoso, budis
- Identitas git kerja: Budi Santoso <email kerja>
- Folder kerja repo: C:\Users\<user>\Documents\Project
```

## Menambah atau mengubah skill

Kalau skill yang ingin Anda tambahkan berasal dari pekerjaan yang sering Anda ulang bersama agent, pasang skill ini lalu minta agent Anda "buatkan skill dari riwayat saya" atau "jadikan yang barusan kita kerjakan sebagai skill". [binus-skill-from-history](skills/binus-skill-from-history/SKILL.md) meminta izin sebelum membaca riwayat, membersihkan isinya, menguji draf, dan menjalankan langkah di bawah. Commit, push, dan PR tetap menunggu persetujuan Anda.

Langkah manualnya:

1. Buat branch, lalu salin [templates/SKILL.template.md](templates/SKILL.template.md) ke `skills/<nama-skill>/SKILL.md`. Nama folder = `name` di frontmatter: huruf kecil, angka, dan tanda hubung, diawali `binus-`.
2. Tulis `description` yang menyebut apa yang dikerjakan dan kapan dipakai, dengan kalimat yang benar-benar diketik pengguna (Indonesia dan Inggris). Agent memutuskan memakai skill hanya dari deskripsi ini.
3. Jaga `SKILL.md` di bawah 500 baris; detail per repo atau per sistem taruh di `references/`, skrip di `scripts/` (utamakan PowerShell 7 supaya jalan di Windows, macOS, dan Linux).
4. Jangan menulis secret, connection string, data pribadi, atau path dan nama Anda sendiri. Pakai placeholder seperti `<nama>` dan `<user>`.
5. Jalankan pemeriksaan, lalu tambahkan baris di tabel "Daftar skill" di atas:

   ```powershell
   pwsh -NoProfile -File tools/validate.ps1 -UpdateMarketplace
   ```

   Pemeriksaan ini juga merender setiap diagram Mermaid di markdown repo, supaya diagram yang rusak tidak tampil sebagai kotak error di GitHub. Untuk itu butuh mermaid-cli (`npm i -g @mermaid-js/mermaid-cli`); tanpanya, muncul peringatan.

6. Buat PR ke `main` (fork repo ini dulu kalau Anda bukan collaborator). Reviewer membaca isi skill seperti membaca kode, terutama `scripts/`, karena skill menjalankan perintah di laptop rekan kerja.

Agent yang membantu Anda mengedit repo ini membaca aturan yang sama di [AGENTS.md](AGENTS.md).

## Keamanan

- Repo ini **publik**. Jangan menambahkan secret, data pribadi, data mahasiswa atau pegawai, maupun detail keamanan sistem (celah, bypass, konfigurasi auth, ID atau alamat internal yang tidak diperlukan skill). Pengetahuan seperti itu simpan di memori atau file instruksi lokal masing-masing, bukan di skill.
- `tools/validate.ps1` mencari pola secret dan data pribadi yang umum, tetapi tidak menjamin bersih. Review tetap wajib.
- Kalau secret terlanjur ter-commit, menghapusnya dari file tidak cukup: rotasi secret itu, dan ikuti prosedur insiden BINUS bersama IT Security.
- CLI `skills` berlisensi MIT, jadi aman dipakai. Yang perlu dijaga: matikan telemetri (`DISABLE_TELEMETRY=1`) dan pakai versi yang dikunci di bagian "Cara pasang", bukan `npx skills` tanpa versi.
- Skill pendamping berasal dari repo pihak ketiga dan dijalankan oleh agent di laptop Anda. Baca perubahannya sebelum menaikkan tag versinya, sama seperti review skill di repo ini.

## Struktur repo

```text
skills-binus/
├── skills/<nama-skill>/       satu folder per skill (SKILL.md, references/, scripts/)
├── .claude-plugin/
│   └── marketplace.json       katalog plugin Claude Code (diperbarui oleh validate.ps1)
├── templates/SKILL.template.md
├── tools/
│   ├── install.ps1 / .sh      pasang ke folder skill agent (tautan atau salinan)
│   ├── validate.ps1           cek format, link, secret; -UpdateMarketplace
│   └── package.ps1            buat dist/<skill>.zip untuk claude.ai
├── AGENTS.md                  aturan untuk agent yang mengedit repo ini
└── CLAUDE.md                  mengimpor AGENTS.md untuk Claude Code
```

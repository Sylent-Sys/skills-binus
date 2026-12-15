# Desain Sistem: {{nama fitur atau sistem}}

| | |
|---|---|
| Sistem | {{sistem utama yang terdampak}} |
| Mode | {{Full / Light}} |
| Status | Draft |
| Versi | 0.1 |
| Tanggal | {{yyyy-mm-dd}} |
| Peminta | {{unit dan peran peminta}} |
| Penyusun | {{nama atau peran}} |
| Reviewer | {{nama atau peran}} |
| Referensi | {{tiket, dokumen, repo dan branch yang dibaca}} |

<!--
Cara memakai template ini:
- Isi atau hapus setiap {{...}}. Pemeriksa dokumen gagal kalau masih ada yang tertinggal.
- Di diagram, placeholder sengaja ditaruh di label berkutip (`A["{{langkah}}"]`, `state "{{status awal}}" as S1`)
  supaya template tetap bisa dirender. Pertahankan bentuk itu saat mengisinya.
- Petunjuk di dalam komentar seperti ini tidak tampil saat dirender; boleh dibiarkan atau dihapus.
- Mode Light: bagian bertanda [Full] boleh diisi "Tidak berlaku: <alasan satu kalimat>".
- ID dipakai untuk ketertelusuran: FR (kebutuhan fungsional), BR (aturan bisnis), NFR, D (keputusan),
  R (risiko), A (asumsi), Q (pertanyaan), T (skenario uji). Jangan mengganti ID yang sudah dipakai;
  kebutuhan yang dibatalkan ditandai "Dibatalkan", bukan dihapus.
- ID didefinisikan di kolom pertama tabel bagiannya sendiri. Tabel lain, misalnya matriks
  ketertelusuran, boleh memakai ID di kolom pertama.
- Sebut FR dan BR di bagian desain yang mewujudkannya (proses to-be, arsitektur, interaksi, data,
  API, UI, keamanan), dan di kolom "Menguji" pada rencana pengujian.
-->

## 1. Ringkasan

<!-- [Full/Light] 3–5 kalimat: masalahnya, solusinya, dampak ke pengguna, dan keputusan terbesar. -->

{{ringkasan}}

## 2. Latar belakang dan permintaan

<!-- [Full/Light] Kutip permintaan unit apa adanya, lalu jelaskan pemicunya dan tenggatnya. -->

> {{kutipan permintaan}}

{{latar belakang}}

## 3. Lingkup

<!-- [Full/Light] -->

**Termasuk:**
- {{...}}

**Tidak termasuk:**
- {{...}}

## 4. Peran dan pemangku kepentingan

<!-- [Full] Semua aktor, termasuk sistem lain dan job terjadwal. -->

| Peran | Siapa | Yang boleh dilakukan |
|---|---|---|
| {{peran}} | {{unit/jabatan}} | {{aksi}} |

## 5. Kondisi saat ini (as-is)

<!-- [Full; Light bila mengubah fitur yang sudah ada] Dari kode dan dokumen, bukan dari ingatan.
Sebutkan branch/commit yang dibaca dan kutip path:line. Pisahkan yang terverifikasi dari yang disimpulkan. -->

{{deskripsi as-is}}

```mermaid
flowchart TD
    A["{{langkah}}"] --> B["{{langkah}}"]
```

## 6. Proses yang diusulkan (to-be)

<!-- [Full] Alur utama dan alur gagal/batal. -->

```mermaid
flowchart TD
    A["{{langkah}}"] --> B{"{{keputusan}}"}
    B -- "ya" --> C["{{langkah}}"]
    B -- "tidak" --> D["{{langkah}}"]
```

## 7. Kebutuhan fungsional

<!-- [Full/Light] Satu perilaku per baris. Prioritas MoSCoW: Must / Should / Could / Won't.
Kriteria penerimaan dalam Given/When/Then, termasuk jalur tidak bahagia. -->

| ID | Kebutuhan | Peran | Prioritas | Kriteria penerimaan |
|---|---|---|---|---|
| FR-01 | {{sistem harus ...}} | {{peran}} | Must | Given {{...}} When {{...}} Then {{...}} |

## 8. Aturan bisnis

<!-- [Full/Light] Aturan yang berlaku apa pun layarnya. Sumber: siapa yang menyatakan, dokumen, atau path:line. -->

| ID | Aturan | Sumber |
|---|---|---|
| BR-01 | {{aturan}} | {{sumber}} |

## 9. Kebutuhan non-fungsional

<!-- [Full] Target terukur. Perhatikan beban puncak di momen akademik (registrasi, publish nilai, penjadwalan sidang). -->

| ID | Kategori | Target | Cara verifikasi |
|---|---|---|---|
| NFR-01 | Performa | {{mis. p95 < 2 detik pada 500 pengguna bersamaan}} | {{uji beban / App Insights}} |

## 10. Arsitektur

<!-- [Full] Diagram konteks lalu diagram kontainer. Tandai komponen baru, diubah, atau tetap. -->

```mermaid
flowchart LR
    user(["{{pengguna}}"]) --> fe["{{frontend}}"]
    fe --> api["{{API}}"]
    api --> db[("{{penyimpanan}}")]
```

| Komponen | Teknologi | Tanggung jawab | Status |
|---|---|---|---|
| {{komponen}} | {{teknologi}} | {{tanggung jawab}} | Baru / Diubah / Tetap |

## 11. Desain interaksi

<!-- [Full/Light] Satu sequence diagram per use case yang melintasi komponen, termasuk jalur gagal. -->

```mermaid
sequenceDiagram
    actor U as {{peran}}
    participant FE as {{frontend}}
    participant API as {{API}}
    U->>FE: {{aksi}}
    FE->>API: {{request}}
    alt berhasil
        API-->>FE: 200
    else gagal
        API-->>FE: {{kode error}}
    end
```

## 12. Model data

<!-- [Full/Light] ERD, lalu per penyimpanan: pola akses yang harus dilayani, kunci/partition key, perkiraan volume.
Setiap field status punya diagram state. Untuk Cosmos DB, tunjukkan contoh bentuk dokumen. -->

```mermaid
erDiagram
    ENTITAS_A ||--o{ ENTITAS_B : "{{relasi}}"
```

| Penyimpanan | Container/Tabel | Partition key / PK | Pola akses | Perkiraan volume |
|---|---|---|---|---|
| {{Cosmos DB / SQL}} | {{nama}} | {{kunci}} | {{query utama}} | {{jumlah dan pertumbuhan}} |

```mermaid
stateDiagram-v2
    state "{{status awal}}" as S1
    state "{{status berikutnya}}" as S2
    [*] --> S1
    S1 --> S2: {{pemicu}}
    S2 --> [*]
```

## 13. Kontrak API dan event

<!-- [Full/Light] Per endpoint: method, route, peran yang boleh, contoh request/response, error, idempotensi.
Per event: skema, produsen, konsumen, perilaku retry. -->

| Method | Route | Peran | Keterangan | Idempoten |
|---|---|---|---|---|
| {{POST}} | {{/api/...}} | {{peran}} | {{...}} | {{ya/tidak, kunci}} |

```json
{{contoh request dan response}}
```

## 14. Antarmuka pengguna

<!-- [Full] Daftar layar, isi utama, dan keadaan khusus: kosong, memuat, error, tanpa hak akses, periode ditutup. -->

{{layar dan keadaannya}}

## 15. Keamanan dan privasi

<!-- [Full/Light] Matriks peran × aksi, klasifikasi data, masa simpan, log audit, risiko OWASP yang relevan.
Data pribadi: hanya yang perlu, siapa yang melihat, berapa lama disimpan (UU PDP No. 27/2022). -->

| Aksi | {{peran 1}} | {{peran 2}} |
|---|---|---|
| {{aksi}} | Ya | Tidak |

{{klasifikasi data, retensi, audit, risiko}}

## 16. Observabilitas

<!-- [Full] Telemetri (request, dependency, custom event), log yang dibutuhkan, alert, dashboard, korelasi antar komponen. -->

{{observabilitas}}

## 17. Konfigurasi dan lingkungan

<!-- [Full/Light] Nama setting dan secret (bukan nilainya), feature flag, perbedaan dev/UAT/prod,
setting yang hanya terbaca saat startup (perlu restart). -->

| Setting / secret | Lokasi | Keterangan |
|---|---|---|
| {{nama}} | {{App Settings / Key Vault}} | {{...}} |

## 18. Migrasi data dan rilis

<!-- [Full/Light] Urutan deploy (backend sebelum frontend), langkah migrasi: dry-run, backup, jalankan,
verifikasi, rollback. Rencana kembali bila rilis gagal. -->

{{rencana rilis dan migrasi}}

## 19. Rencana pengujian

<!-- [Full/Light] Setiap FR dan BR muncul minimal di satu skenario. Tambahkan skenario UAT dengan bahasa unit. -->

| ID | Menguji | Skenario | Hasil yang diharapkan |
|---|---|---|---|
| T-01 | FR-01 | {{skenario}} | {{hasil}} |

## 20. Keputusan desain

<!-- [Full/Light] Satu blok per keputusan nyata. Minimal dua opsi. -->

### D-01: {{judul keputusan}}
- **Konteks:** {{...}}
- **Opsi:** {{A}}; {{B}}
- **Dipilih:** {{...}}, karena {{...}}
- **Konsekuensi:** {{yang diterima tim}}

## 21. Risiko

<!-- [Full] -->

| ID | Risiko | Dampak | Kemungkinan | Mitigasi |
|---|---|---|---|---|
| R-01 | {{risiko}} | {{T/S/R}} | {{T/S/R}} | {{mitigasi}} |

## 22. Asumsi dan batasan

<!-- [Full/Light] Default yang dipakai sampai dikonfirmasi, diurutkan dari yang paling mengubah desain bila salah.
Lalu daftar yang tidak bisa dicek penyusun: kode yang tidak dibaca, angka yang diperkirakan, perilaku yang
disimpulkan dan belum diuji, diagram yang belum dirender. -->

| ID | Asumsi | Perlu konfirmasi dari |
|---|---|---|
| A-01 | {{asumsi}} | {{siapa}} |

**Belum diverifikasi:**
- {{hal yang belum dicek dan cara mengeceknya}}

## 23. Pertanyaan terbuka

<!-- [Full/Light] Tulis "Tidak ada" bila semua sudah terjawab. -->

| ID | Pertanyaan | Usulan default | Ditujukan ke | Menghambat? |
|---|---|---|---|---|
| Q-01 | {{pertanyaan}} | {{jawaban yang dipakai desain sampai dikonfirmasi}} | {{siapa}} | Ya / Tidak |

## 24. Riwayat perubahan

| Versi | Tanggal | Perubahan | Oleh |
|---|---|---|---|
| 0.1 | {{yyyy-mm-dd}} | Draft awal | {{nama atau peran}} |

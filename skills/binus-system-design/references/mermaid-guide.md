# Mermaid diagrams that render

GitHub renders fenced code blocks tagged `mermaid`. An Azure DevOps wiki uses its own block instead:

```text
::: mermaid
flowchart TD
    A --> B
:::
```

The Azure DevOps wiki may run an older Mermaid version and support fewer diagram types. If a diagram doesn't render there, try `graph TD` instead of `flowchart TD` and `stateDiagram` instead of `stateDiagram-v2`, and check the page after publishing.

Don't paste internal designs into public online editors to check them. Render locally instead: `Test-DesignDoc.ps1 -Render` runs every block through `mmdc` (npm package `@mermaid-js/mermaid-cli`, MIT, which downloads a headless Chrome on install) and reports the parse error with its document line.

## Rules that prevent most rendering errors

- **Quote labels** that contain anything but letters, digits and spaces: `A["Ajukan cuti (mahasiswa)"]`, `B{"Disetujui?"}`, edge labels `-- "ya" -->`.
- **Simple node IDs:** letters and digits only (`A`, `api`, `db1`). Never use `end` as an ID; it closes blocks.
- **State names are IDs too.** In a state diagram, a status with spaces or symbols (`Menunggu PA`) needs a declaration: `state "Menunggu PA" as MenungguPA`, then transitions use the ID.
- **Close every block** with `end`: `subgraph`, and in sequence diagrams `alt`, `else` (inside `alt`), `opt`, `loop`, `par`, `critical`, `rect`.
- **Avoid `;` and `#`** inside sequence messages and labels; they are parsed as syntax.
- **Keep symbols out of messages when unsure.** Write `POST /api/requests/ID/decisions` rather than `{id}`, and give the exact route in the API section. A diagram that explains the flow doesn't need the exact syntax.
- **One idea per diagram,** about 15 nodes at most. Split large flows by use case.
- **Entity names** in ER diagrams without spaces (`THESIS_SCHEDULE`); relationship labels in quotes.

## Patterns

### Context and containers (architecture)

Flowcharts are more widely supported than Mermaid's C4 syntax.

```mermaid
flowchart LR
    student(["Mahasiswa"]) --> web["Web app (React)"]
    staff(["Staf prodi"]) --> web
    web --> api["Backend API (.NET)"]
    api --> db[("Cosmos DB")]
    api --> cache[("Redis")]
    api -- "event" --> eg["Event Grid"]
    eg --> fn["Function: notifikasi"]
    fn --> mail["Layanan email"]
    subgraph existing["Sistem yang sudah ada"]
        sis["Sistem akademik"]
    end
    api --> sis
```

### Process with a decision and a failure path

```mermaid
flowchart TD
    A["Mahasiswa mengajukan"] --> B{"Dalam periode pengajuan?"}
    B -- "tidak" --> X["Tolak dengan pesan periode ditutup"]
    B -- "ya" --> C["Simpan sebagai Diajukan"]
    C --> D{"Dosen menyetujui?"}
    D -- "ya" --> E["Status Disetujui, notifikasi"]
    D -- "tidak" --> F["Status Ditolak dengan alasan"]
```

### Sequence with alternatives

```mermaid
sequenceDiagram
    actor M as Mahasiswa
    participant FE as Web app
    participant API as Backend API
    participant DB as Cosmos DB
    M->>FE: Kirim pengajuan
    FE->>API: POST /api/requests (Idempotency-Key)
    API->>DB: Cek pengajuan aktif
    alt sudah ada pengajuan aktif
        API-->>FE: 409 Conflict
        FE-->>M: Tampilkan pengajuan yang ada
    else belum ada
        API->>DB: Simpan status Diajukan
        API-->>FE: 201 Created
    end
```

### Data model

For Cosmos DB documents with nested arrays, keep `erDiagram` for the relationships between stored documents and containers, and show the nesting as a JSON example of the document. Forcing embedded objects into separate entities suggests tables that don't exist.

```mermaid
erDiagram
    REQUEST ||--o{ APPROVAL : "punya"
    REQUEST }o--|| ACADEMIC_PERIOD : "dalam"
    REQUEST {
        string id PK
        string studentId FK
        string periodId FK
        string status
        datetime submittedAt
    }
    APPROVAL {
        string id PK
        string requestId FK
        string approverRole
        string decision
        datetime decidedAt
    }
```

### Status lifecycle

```mermaid
stateDiagram-v2
    [*] --> Draft
    Draft --> Diajukan: mahasiswa mengirim
    Diajukan --> Disetujui: dosen setuju
    Diajukan --> Ditolak: dosen menolak
    Diajukan --> Dibatalkan: mahasiswa membatalkan
    Disetujui --> [*]
    Ditolak --> [*]
    Dibatalkan --> [*]
```

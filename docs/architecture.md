# Arsitektur MVVM Sela

`ReminderEngine` menjalankan aturan timer. `ReminderViewModel` menerima aksi pengguna dan mengubah hasil Model menjadi state untuk UI. View merender state tersebut; controller AppKit meneruskan klik, input, dan event keyboard ke ViewModel.

## Struktur

```text
Sources/
├── SelaCore/
│   ├── Models/
│   │   ├── AppIdentity.swift
│   │   ├── ReminderEngine.swift
│   │   └── ReminderKind.swift
│   ├── ViewModels/
│   │   ├── ReminderViewModel.swift
│   │   ├── ReminderContent.swift
│   │   └── ReminderViewState.swift
│   └── Services/
│       └── ReminderPreferencesStore.swift
└── Sela/
    ├── Application/
    │   ├── App.swift
    │   ├── AppDelegate.swift
    │   └── AppCoordinator.swift
    ├── Views/
    │   ├── SettingsView.swift
    │   ├── IslandView.swift
    │   └── Components.swift
    ├── Controllers/
    │   ├── SettingsWindowController.swift
    │   ├── IslandWindowController.swift
    │   └── MenuBarController.swift
    ├── Services/
    │   └── MacOSReminderService.swift
    └── Diagnostics/
        └── SmokeTestRunner.swift
```

## Alur data

```mermaid
flowchart LR
    View[View AppKit] -->|Event pengguna| Controller[Controller]
    Controller -->|Aksi| VM[ReminderViewModel]
    VM -->|Aturan timer| Model[ReminderEngine]
    VM -->|Baca dan simpan| Preferences[ReminderPreferencesStore]
    Model -->|onChange| VM
    VM -->|onChange| Coordinator[AppCoordinator]
    Coordinator -->|render state| View
    OS[MacOSReminderService] -->|Tick dan wake| VM
```

Satu instance ViewModel dipakai pengaturan, island, dan menu bar agar ketiganya memperlihatkan timer yang sama. Binding menggunakan callback `onChange`; `AppCoordinator` meneruskan perubahan ke renderer ketiga tampilan. Tidak ada dependency framework tambahan.

## Tanggung jawab

**Model:** `ReminderEngine` menyimpan deadline, sisa waktu saat jeda, serta state idle/running/paused/reminding. Ia menangani mulai, jeda, pengakuan pengingat, tunda, dan wake. Model tidak mengenal window, warna, atau teks tombol.

**ViewModel:** `ReminderViewModel` memiliki Model dan menerima `ReminderPreferencesStore`. Ia menangani validasi menit, draft input yang sedang diedit, penyimpanan pilihan, aksi timer, ekspansi island, dan format countdown. `ReminderKind` menentukan satu jenis aktif; `ReminderContent` memasok teks serta simbol untuk tiap jenis. Mengganti jenis mempertahankan state dan deadline engine. Properti `settings`, `island`, dan `menuBar` mengeluarkan struct state dengan nilai immutable. ViewModel hanya memakai Foundation.

**View:** `SettingsView` dan `IslandView` mengatur layout serta warna dan menerima state lewat `render`. View tidak membaca UserDefaults atau memanggil Model. `Components.swift` memuat komponen gambar, tombol, label, dan tipe window bersama.

**Controller:** controller menghubungkan target-action, editor teks, fokus keyboard, presentasi window, dan posisi panel terhadap layar. Perhitungan notch memakai AppKit sehingga berada di `IslandWindowController`. Teks dan keputusan state timer berasal dari ViewModel.

**Application:** `AppDelegate` menangani launch, reopen, dan termination. `AppCoordinator` menyusun controller dan binding serta menghubungkan permintaan navigasi dan event platform. Keduanya tidak memvalidasi interval atau menghitung deadline.

**Services:** `UserDefaultsReminderPreferences` mengimplementasikan kontrak preferensi. `MacOSReminderService` menangani Timer, notifikasi wake/perubahan layar, dan suara. `onRequestSettings` dan `onPlayReminderSound` menghubungkan kebutuhan ViewModel ke integrasi macOS tanpa mengimpor AppKit ke core.

## Pomodoro

`PomodoroEngine` menyimpan aturan sesi (idle, focusing, paused, onBreak) dan alarm. `PomodoroViewModel` menyelaraskan musik dan alarm setiap kali state engine berubah, lalu memintanya lewat callback. `SpotifyService` menjalankan AppleScript ke aplikasi Spotify lokal, dan `AlarmService` memutar alarm maksimal 30 detik.

`IslandViewModel` menentukan isi island: alarm pomodoro lebih dulu, lalu pengingat yang jatuh tempo, lalu pomodoro yang berjalan, dan terakhir status pengingat biasa.

## Lirik

Jika diaktifkan, `SpotifyService` membaca lagu dan posisinya tiap 5 detik. `LyricsViewModel` meminta lirik sekali per lagu lewat `LyricsService` (LRCLIB), lalu menghitung baris yang aktif. `AppCoordinator` menjadwalkan render tepat saat baris berikutnya tiba.

## Lokasi perubahan

| Perubahan | File utama |
| --- | --- |
| Aturan deadline, jeda, atau tunda | `SelaCore/Models/ReminderEngine.swift` |
| Validasi input, teks state, atau aksi pengguna | `SelaCore/ViewModels/ReminderViewModel.swift` |
| Bentuk state untuk tampilan | `SelaCore/ViewModels/ReminderViewState.swift` |
| Penyimpanan interval dan suara | `SelaCore/Services/ReminderPreferencesStore.swift` |
| Layout pengaturan atau island | `Sela/Views/SettingsView.swift`, `IslandView.swift` |
| Posisi notch dan pengelolaan window | `Sela/Controllers/` |
| Aturan sesi, musik, dan alarm pomodoro | `SelaCore/Models/PomodoroEngine.swift`, `SelaCore/ViewModels/PomodoroViewModel.swift` |
| Kontrol Spotify | `Sela/Services/SpotifyService.swift` |
| Event sistem macOS | `Sela/Services/MacOSReminderService.swift` |

## Pengujian

```sh
zsh scripts/test.sh
zsh scripts/test.sh --ui
```

Tes engine memeriksa aturan timer. Tes ViewModel memakai preferensi dalam memori dan jam yang diinjeksi agar bisa memeriksa draft input, validasi, deadline, perubahan state, routing, dan permintaan suara tanpa AppKit. Smoke test menjalankan kontrol View dan controller asli melalui coordinator yang sama dengan aplikasi, dengan jam uji tanpa mengganti Model saat aplikasi berjalan.

Render delapan state UI dibandingkan dengan file preview sebelum refactor. Pemeriksaan ini membedakan refactor struktur dari perubahan tampilan; pengujian desktop fisik tetap mengikuti batas yang dijelaskan di README.

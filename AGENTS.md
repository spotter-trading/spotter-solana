# AGENTS.md — Spotter Engineering Guide

This file provides operating rules, architectural invariants, and workflow conventions for AI agents and contributors working on **Spotter**.

---

## 1. Product Identity & Non-Negotiable Principles

Spotter is a **local-first Flutter trading rule spotter and voice journal** (Android & iOS). Every change MUST preserve these core invariants:

1. **No trading advice — ever.** Nothing in the UI, prompts, or model output may suggest what to buy/sell, when to enter/exit, how to size, or where price is going.
2. **No trade/broker/P&L bloat.** Do not add broker integrations, P&L charts, social feeds, leaderboards, or gamified streak guilt.
3. **The model describes; code counts.** Gemini (`firebase_ai`) only transcribes and proposes structured observations. All counts, clean-day runs, and pattern metrics MUST be computed deterministically in pure Dart (`lib/domain/services/patterns_calculator.dart`).
4. **You confirm, then it counts.** Model-proposed rule mentions and early-warning signs always start as `ConfirmationStatus.pending`. Only user-confirmed records and closed-day results feed streaks and patterns.
5. **Verbatim quote grounding.** Every `ruleMention` and `sign` proposed by Gemini MUST include a verbatim substring of the transcript validated by `GeminiNoteInterpretation.isVerbatimQuoteInTranscript`.
6. **Honest small-data presentation.** Show raw counts (`Kept 3 of 4 days`), never misleading percentages.
7. **Calm, minimalist, OLED-safe UX.** Dark-first palette (`#0B0E11` obsidian canvas, `#5EA880` calm sage, `#D99B26` warm amber), minimal chrome, and subtle pixel drift + wakelock in Session Mode. Keep screens uncluttered.
8. **Private & local-first by default.** All rules, sessions, audio files (`.m4a`), and SQLite records stay on-device. Only note audio/text and active rules are sent to Gemini when processing a note.

---

## 2. Architecture & Codebase Map

```text
lib/
├── main.dart                     # Safe Firebase/App Check/Auth init & queue recovery
├── core/
│   ├── providers/app_providers.dart   # Riverpod providers & VoiceRecordingController
│   ├── router/app_router.dart         # GoRouter routes & unfinished-session auto-resume
│   ├── services/                      # Gemini, NoteQueueProcessor, recorder, player, notifications, wakelock
│   └── theme/spotter_theme.dart       # Dark/light ThemeData & SpotterSemanticColors
├── data/
│   ├── local/app_database.dart        # Drift SQLite tables & migrations (run build_runner on change)
│   └── repositories/                  # Drift implementations (rules, day/session, notes)
├── domain/
│   ├── clock/clock.dart               # Injectable Clock (never call DateTime.now() directly in domain/repos)
│   ├── models/                        # Immutable pure-Dart models & Gemini JSON validator
│   ├── repositories/                  # Repository interfaces
│   └── services/patterns_calculator.dart # Pure-Dart streak, rule, and sign statistics
└── features/
    ├── rules/                         # TodayRulesScreen, RuleEditorSheet, ArchivedRulesScreen
    ├── session/                       # SessionModeScreen (portrait/landscape, OLED drift, wakelock)
    ├── close/                         # DailyCloseScreen (proposed outcomes, snapshots, tomorrow focus)
    ├── notes/                         # VoiceRecorderBar, JournalNoteCard, QuietObservationCard
    ├── timeline/                      # TimelineScreen & DayDetailScreen
    ├── patterns/                      # PatternsScreen & drill-down sheets
    └── settings/                      # SettingsScreen (reminders, privacy, data deletion)
```

---

## 3. Engineering Guardrails

- **Injectable time:** Always use `Clock` (`clockProvider`) in domain logic, repositories, and date calculations so midnight/day-rollover behavior stays deterministically testable.
- **Immutable historical snapshots:** Never rewrite past closed days when a rule is edited. `day_rule_results` stores `rule_text_snapshot` and `rule_reason_snapshot`.
- **Non-destructive Drift migrations:** Increment `schemaVersion` in `lib/data/local/app_database.dart` and write explicit `onUpgrade` steps. Regenerate `.g.dart` with:
  ```bash
  dart run build_runner build --delete-conflicting-outputs
  ```
- **Audio & privacy safety:**
  - Never delete audio files for notes that have not finished transcription (`waitingToUpload` / `failed`).
  - Keep `android:allowBackup="false"` in `android/app/src/main/AndroidManifest.xml` so private journals are not silently backed up unencrypted.
  - Never ship a release Android build signed with the debug keystore (`android/app/build.gradle.kts`).
- **Notifications & DST:** Schedule local reminders in the device's local IANA timezone (`tz.local`), never fixed `tz.UTC`. Only skip today's post-session reminder when closing *today*, not when amending a past day.
- **Model configuration:** Keep `kSpotterGeminiModelName` in `lib/core/services/gemini_note_service.dart` aligned with a verified stable Firebase AI Logic model and `README.md`.

---

## 4. Verification Commands

Run before committing any code change:

```bash
flutter analyze
flutter test
```

For Drift schema or generated code changes:

```bash
dart run build_runner build --delete-conflicting-outputs
```

---

## 5. Active Improvement Roadmap

See [`docs/IMPROVEMENT_RECOMMENDATIONS.md`](docs/IMPROVEMENT_RECOMMENDATIONS.md) for the current prioritized backlog:
- **P0:** Fix `kSpotterGeminiModelName` mismatch, notification DST/past-day-close bugs, safe audio deletion for queued notes, and recorder lifecycle/error handling.
- **P1:** Generalize NQ-specific prompt + configurable vocabulary, queue retry backoff & diagnostics, SQLite indexes, persist `themeModeProvider`, remove unused `theme_preview_screen.dart`, and simplify Today's AppBar.
- **P2:** Release signing + R8 minification, `android:allowBackup="false"`, iOS `UIBackgroundModes` audit, explicit first-recording AI disclosure, and Firebase App Check release keys.
- **P3:** Pre-session micro-briefing, local JSON/Markdown export & backup, optional biometric lock, and automatic audio retention window.

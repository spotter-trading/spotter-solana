# GEMINI.md — Spotter Project Context

> This file orients Gemini-based agents working on **Spotter** (`/Users/diop/dev/mobile/spotter`). Follow [`AGENTS.md`](AGENTS.md) for full engineering rules and [`docs/IMPROVEMENT_RECOMMENDATIONS.md`](docs/IMPROVEMENT_RECOMMENDATIONS.md) for the prioritized backlog.

## Project Summary

**Spotter** is a local-first Flutter app (Android & iOS) for traders:
1. Keep personal trading rules legible at arm's length during live sessions (**Session Mode** with wakelock and OLED pixel drift).
2. Capture 1-tap voice notes (offline-queued `.m4a` recordings) or typed notes before, during, and after a session.
3. Use Firebase AI Logic (Gemini Flash with structured JSON schema) to transcribe and surface calm, verbatim-quote-backed observations (`kept`, `broken`, `at_risk`, and early-warning signs) that the user confirms or dismisses.
4. Compute all clean-day runs, rule counts, and sign frequencies deterministically in pure Dart (`PatternsCalculator`).

## Key Constraints for Gemini Agents

- **Respect the aesthetic:** Calm, minimalistic, Apple-like, dark-first (`#0B0E11`), zero clutter, zero gamification, zero trading advice.
- **Keep AI strictly bounded:** Gemini transcribes and proposes; pure Dart validates verbatim quotes (`GeminiNoteInterpretation.parseAndValidate`) and counts confirmed metrics.
- **Local-first safety:** Never break offline recording/queueing (`NoteQueueProcessor`), never destroy user data during migrations, and never delete untranscribed audio files.
- **Test everything:** Use `AppDatabase.inMemory()`, injectable `Clock`, and `NoopReminderNotificationService` in tests. Always verify with `flutter analyze` and `flutter test`.

## Key Files

- Entry & Firebase init: `lib/main.dart`
- Routing & session auto-resume: `lib/core/router/app_router.dart`
- State & voice controller: `lib/core/providers/app_providers.dart`
- Gemini integration: `lib/core/services/gemini_note_service.dart`
- Offline queue: `lib/core/services/note_queue_processor.dart`
- Local reminders: `lib/core/services/reminder_notification_service.dart`
- SQLite schema (Drift): `lib/data/local/app_database.dart`
- Deterministic metrics: `lib/domain/services/patterns_calculator.dart`
- Prioritized improvements: `docs/IMPROVEMENT_RECOMMENDATIONS.md`
- Operator manual: `OPERATOR.md`

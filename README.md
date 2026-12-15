# Spotter — Solana Mobile Edition

![Spotter Banner](docs/store-assets/spotter-solana-banner-1200x600.png)

**Your trading rules, kept in sight. Calm voice-first journaling + CoinGecko Solana Volatility Guard for Solana Seeker & Android.**

Built for the **Long Tail: Seeker Mobile Apps with CoinGecko Data** hackathon on Superteam Earn.

- **Live on Solana dApp Store (Seeker / Saga):** `solanadappstore://details?id=com.spotter.spotter` (`v1.0.1`, build 2)
- **Installable Signed APK:** [Download v1.0.1 Release APK](https://github.com/spotter-trading/spotter-solana/releases/tag/v1.0.1)
- **Website:** [spotter.trading](https://spotter.trading)
- **Operator Manual & Judge Walkthrough:** [docs/OPERATOR.md](docs/OPERATOR.md)

Spotter is a local-first Flutter app for active traders whose plan is sound, but who break their own rules when markets get noisy—overtrading, sizing up, chasing green candles, or holding losers past invalidation.

---

## Screenshots (Solana Mobile Edition)

<table>
  <tr>
    <td align="center">
      <img src="docs/store-assets/screenshots/01-home-dark.png" width="240" alt="Home screen with live Solana Volatility Guard" /><br />
      <sub><b>Home + Solana Volatility Guard</b></sub>
    </td>
    <td align="center">
      <img src="docs/store-assets/screenshots/02-session-mode.png" width="240" alt="Awake OLED Session Mode" /><br />
      <sub><b>Awake OLED Session Mode</b></sub>
    </td>
    <td align="center">
      <img src="docs/store-assets/screenshots/03-daily-close.png" width="240" alt="Daily Close rule review" /><br />
      <sub><b>Daily Close Review</b></sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="docs/store-assets/screenshots/04-solana-settings.png" width="240" alt="Solana Volatility Guard settings and long-tail SPL mint" /><br />
      <sub><b>SPL Presets &amp; Long-Tail Mint</b></sub>
    </td>
    <td align="center">
      <img src="docs/store-assets/screenshots/05-timeline.png" width="240" alt="Trading day Timeline" /><br />
      <sub><b>Timeline</b></sub>
    </td>
    <td align="center">
      <img src="docs/store-assets/screenshots/06-patterns.png" width="240" alt="Deterministic Patterns analytics" /><br />
      <sub><b>Patterns &amp; Clean Runs</b></sub>
    </td>
  </tr>
</table>

---

## What's New in the Solana Mobile Edition (CoinGecko Integration)

Long-tail Solana SPL tokens move fast, and thin liquidity + sudden volatility spikes are the #1 trigger for rule-breaking. Spotter integrates **CoinGecko's Solana Onchain API** directly into **Session Mode** as a calm, strictly non-advisory **Solana Volatility Guard**:

- **Live Solana Onchain Token Data (`lib/core/services/coingecko_solana_service.dart`):**
  - Queries `https://pro-api.coingecko.com/api/v3/onchain/networks/solana/tokens/{mint}?include=top_pools` (with `x-cg-pro-api-key`) and falls back seamlessly to CoinGecko's public `https://api.geckoterminal.com/api/v2/networks/solana/tokens/{mint}?include=top_pools` endpoint when no API key is configured.
  - Supports **6 Solana presets** (`SOL`, `JUP`, `BONK`, `WIF`, `RAY`, `PYTH`) plus **any long-tail Solana SPL mint address** (with client-side base58 validation).
- **Deterministic, Non-Advisory Market Regime Classification:**
  - Classifies each watched token into a calm behavioral regime (`Calm`, `Elevated`, `High Volatility`, or `Thin Liquidity < $100K`) using 24h price change, 24h volume, and pool liquidity.
  - Surfaces a quiet reminder next to your trading rules during Session Mode—never buy/sell signals, never trade advice, never P&L clutter.
- **Zero-Dependency HTTP Client:** Pure `dart:io` `HttpClient` with 60-second refresh, clean attribution (`Powered by CoinGecko`), and full unit test coverage in `test/coingecko_solana_hackathon_test.dart`.

---

## Core Spotter Features

1. **Rules First (`TodayRulesScreen`):** Keep 3–5 personal trading rules in your own words front and center, with a single daily focus rule.
2. **Awake Session Mode (`SessionModeScreen`):** Full-screen dark-first OLED-safe display (wake lock + subtle pixel drift) showing your rules alongside the **Solana Volatility Guard** and one-tap voice notes.
3. **Voice-First Journal (`VoiceRecorderBar` + `NoteQueueProcessor`):** Record AAC-LC `.m4a` notes in one tap—even offline. Gemini (`gemini-3.5-flash-lite` via Firebase AI Logic) transcribes and extracts rule mentions and early-warning signs (`FOMO`, `revenge trading`, `sizing up`, `overtrading`) backed by verbatim quotes.
4. **You Confirm, Then It Counts (`DailyCloseScreen` & `PatternsScreen`):** Nothing proposed by AI counts toward your history or patterns until you confirm it with one tap.
5. **Local-First & Private:** All rules, sessions, audio files, and SQLite records (`Drift`) stay on your device.

---

## Quick Start (Judges & Contributors)

### Prerequisites
- Flutter SDK (`3.x` / Dart `3.11+`)
- Android Studio / Xcode (for device builds)

### 1. Install Dependencies & Run Tests (Works Out of the Box)

```bash
flutter pub get
flutter analyze
flutter test
```

All **37 unit & widget tests** (including CoinGecko Solana Onchain parsing, base58 mint validation, and deterministic regime classification) run locally with zero external credentials required.

### 2. Run on Android / Solana Seeker

1. **Optional — CoinGecko Pro API Key:**
   Spotter works out of the box using CoinGecko's public Solana onchain endpoint. To use a CoinGecko Pro / Analyst key, pass it at build time or enter it in **Settings → Solana Volatility Guard**:
   ```bash
   flutter run --dart-define=COINGECKO_API_KEY=your_key_here
   ```
2. **Optional — Firebase AI Logic (Voice Transcription):**
   Live Firebase credentials are excluded from this public repository. To enable Gemini voice note transcription in your own build, connect your own Firebase project with [FlutterFire CLI](https://firebase.flutter.dev/docs/cli/):
   ```bash
   flutterfire configure
   ```
   Reference templates are provided at `android/app/google-services.json.example` and `ios/Runner/GoogleService-Info.plist.example`.

### 3. Build Release APK for Solana dApp Store (`arm64-v8a`)

```bash
flutter build apk --release --target-platform android-arm64
```

See [docs/SOLANA_HACKATHON_SUBMISSION.md](docs/SOLANA_HACKATHON_SUBMISSION.md) for the full architecture and Solana dApp Store submission checklist.

---

## Attribution & License

- Market & on-chain Solana token data **Powered by CoinGecko**.
- Licensed under the [MIT License](LICENSE).

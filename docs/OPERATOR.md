# Spotter — Solana Mobile Edition Operator Manual

**Your rules, kept in sight.**  
This operator manual explains exactly how **Spotter (Solana Mobile Edition)** works—from first launch and live **CoinGecko Solana Volatility Guard** monitoring through awake **Session Mode**, one-tap voice journaling, daily close review, and deterministic pattern tracking.

Built for the **Long Tail: Seeker Mobile Apps with CoinGecko Data** hackathon on Solana Mobile.

---

## 1. Core Philosophy & What Spotter Is (and Is Not)

A spotter in the gym does not lift the weight. They stand next to you, watch your form, and speak up when it slips.

Active Solana and long-tail SPL token traders rarely fail because they lack a plan—they fail because thin liquidity, sudden wicks, and rapid 1h volatility spikes trigger **FOMO, revenge trading, sizing up, and overtrading** in the middle of a session.

Spotter closes that gap with a single calm daily loop:

```mermaid
flowchart LR
    A["1. First Launch\nWrite 3–5 trading rules"] --> B["2. Home (Today)\nLive Solana Volatility Guard\n& pick today's focus"]
    B --> C["3. Session Mode\nAwake OLED screen + live guard\n+ 1-tap voice notes"]
    C --> D["4. Daily Close\nConfirm Kept/Broken\nwith your own quotes"]
    D --> E["5. Timeline & Patterns\nClean runs, rule counts\n& confirmed early signs"]
    D -.->|"Next trading day"| B
```

### Strict Non-Advisory Guardrails
- **No trading advice:** Never recommends entries, exits, direction, or position size.
- **No broker/wallet bloat:** Does not connect wallets, execute swaps, import trades, or compute P&L.
- **No guilt or gamification:** No red alarm screens, streaks that shame you, or social feeds. Broken rules are recorded plainly as data.
- **You confirm, then it counts:** AI observations are always proposals backed by your verbatim words. Nothing enters your history or patterns until you confirm it with one tap.

---

## 2. Solana Volatility Guard (Powered by CoinGecko)

Spotter integrates **CoinGecko's Solana Onchain API** directly into the **Home screen** (`TodayRulesScreen`), **Session Mode** (`SessionModeScreen`), and **Settings** (`SettingsScreen`) so you always have calm, factual market-regime context right beside your personal trading rules.

### 2.1 How Data Is Fetched (`lib/core/services/coingecko_solana_service.dart`)
- **Primary Endpoint (with CoinGecko Pro / Analyst key):**
  `https://pro-api.coingecko.com/api/v3/onchain/networks/solana/tokens/{mint}?include=top_pools` (sent with header `x-cg-pro-api-key`)
- **Automatic Public Fallback (zero-config out of the box):**
  `https://api.geckoterminal.com/api/v2/networks/solana/tokens/{mint}?include=top_pools` (CoinGecko's public Solana onchain endpoint)
- **Zero-dependency client:** Built on pure `dart:io` `HttpClient` with a 10-second timeout and automatic 60-second refresh while Session Mode is active.
- **Attribution:** Every surface displaying live token data carries clear **`Powered by CoinGecko`** attribution.

### 2.2 Watched Tokens & Long-Tail SPL Support
You can watch up to **3 Solana tokens** simultaneously (capped at 3 to keep your screen calm and readable at arm's length):
- **6 built-in Solana presets:**
  - `SOL` (`So11111111111111111111111111111111111111112`)
  - `JUP` (`JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN`)
  - `BONK` (`DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263`)
  - `WIF` (`EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm`)
  - `RAY` (`4k3Dyjzvzp8eMZWUXbBCjEvwSkkk59S5iCNLY3QrkX6R`)
  - `PYTH` (`HZ1JovNiVvGrGNiiYvEozEVgZ58xaU3RKwX8eACQBCt3`)
- **Any long-tail Solana SPL mint:** Tap **`+ Add long-tail mint`** in **Settings → Solana Volatility Guard (CoinGecko)** and paste any valid base58 SPL mint address (32–44 base58 characters, validated client-side).

### 2.3 Deterministic Behavioral Market Regimes
All regime classification runs in pure, tested Dart (`SolanaTokenSnapshot.classifyRegime`)—never guessed by an LLM:

| Regime | Deterministic Trigger | Calm Behavioral Guidance |
| :--- | :--- | :--- |
| **Thin liquidity** *(Alert)* | Top pool liquidity `> $0` and `< $100,000` | *"Thin pool liquidity — watch slippage & size rules."* |
| **High volatility** *(Alert)* | `|1h change| >= 5.0%` **or** `|24h change| >= 12.0%` | *"Elevated volatility — pause before sizing up or chasing."* |
| **Elevated** | `|1h change| >= 2.5%` **or** `|24h change| >= 6.0%` | *"Active tape — stay anchored to today's focus rule."* |
| **Calm** | Below all thresholds above | *"Calm conditions"* |

When multiple tokens are watched, Spotter sorts snapshots by severity (highest risk regime first) so any `Thin liquidity` or `High volatility` token surfaces immediately at the top of the card.

### 2.4 Optional CoinGecko API Key
Spotter works out of the box with no API key. If you have a CoinGecko Pro/Analyst key, supply it either:
- At build time: `flutter run --dart-define=COINGECKO_API_KEY=your_key`, or
- At runtime in **Settings → Solana Volatility Guard (CoinGecko) → CoinGecko API key (optional)** (stored locally in SQLite).

---

## 3. Screen-by-Screen Operating Guide

### 3.1 First Launch — Writing Your Rules
No account creation, no login wall, and no onboarding carousel. On a fresh install you land directly on **Write your first rules**:
- Adopt any of the 5 Solana-native starter inspirations (e.g., *"Cut size in half on thin-liquidity SPL tokens (< $100K pool)."*, *"Wait for a 5-minute candle close before chasing a breakout."*) and edit it into your own words, or tap **`+`** to write from scratch.
- Each rule has two fields:
  1. **Rule text** *(required)* — short enough to read from a metre away.
  2. **Why this rule exists** *(optional one-line reason)* — reminds you *why* you wrote it when emotion spikes.
- Spotter works best with **3 to 7 active rules**. Above 7 active rules, Spotter shows a one-time gentle reminder (*"Fewer rules are easier to keep in view"*) without blocking you.

### 3.2 Home Screen (`TodayRulesScreen`)
- **Solana Volatility Guard card:** Sits calmly at the top of the Home screen with live CoinGecko prices, signed 1h/24h moves, regime status, and a quick tune (`sliders`) button that jumps directly to **Settings**.
- **Today's Focus:** Tap **Focus today** on any rule to pin it into the highlighted **TODAY'S FOCUS** card (automatically carried forward from yesterday's close if still active).
- **Pre-Session Micro-Briefing:** Once you have confirmed history, a single deterministic summary line appears above the mic bar (e.g., *"Current clean run: 3 days · Watch for: FOMO"*).
- **Primary actions:**
  - **Record voice note** / **Type**: Capture a pre-session check-in (automatically tagged `Before the open`).
  - **Start session**: Enter awake **Session Mode**.
  - **Close day**: Jump straight to **Daily Close** (even if you didn't start a session).

### 3.3 Awake Session Mode (`SessionModeScreen`)
Prop your Solana Seeker or Android phone beside your desk in **portrait** or **landscape** orientation:
- **Wake Lock:** Keeps the screen awake continuously for the entire session.
- **OLED Burn-In Protection:** Every 60 seconds, the canvas shifts imperceptibly by up to `±4dp` horizontally and `±6dp` vertically along a Lissajous curve so static pixels never burn in.
- **Persistent Session Timer:** Computed from the session's `started_at` timestamp in SQLite. If your phone locks, takes a call, or restarts, relaunching Spotter automatically resumes the active session with the exact elapsed time intact.
- **Live Solana Volatility Guard:** Refreshes automatically every 60 seconds right above your rules.
- **One-Tap Voice Notes:** Tap **Tap to speak** once to record an AAC-LC `.m4a` note (up to 3 minutes, auto-saved if interrupted/backgrounded) and tap **Stop** once.

### 3.4 Voice-First Journaling, Offline Queue & AI Observations
1. **Local-first recording:** Audio is saved immediately to device storage and queued in SQLite (`NoteQueueProcessor`).
2. **Offline resilience:** If your connection drops, notes stay safely in `waitingToUpload` and process automatically as soon as connectivity returns.
3. **Structured interpretation (`gemini-3.5-flash-lite` via Firebase AI Logic):** Transcribes your note (using your optional **Trading Vocabulary** preset—defaulting to Solana terms like `SOL, JUP, BONK, SPL, slippage, liquidity, perp`) and returns structured JSON containing:
   - A 1–2 sentence calm summary
   - Optional emotional state badge (`calm`, `rushed`, `frustrated`, `tired`, etc.)
   - **Rule Mentions** (`kept`, `broken`, `atRisk`) with verbatim quotes from your note
   - **Early-Warning Signs** (`fomo`, `revengeTrading`, `sizingUp`, `holdingLoser`, `overtrading`, `hesitation`) with verbatim quotes
4. **Quiet Observation Cards:** Appear beside the relevant rule with **Confirm** / **Dismiss** buttons. Unconfirmed proposals never affect your streaks or pattern counts.

### 3.5 Daily Close (`DailyCloseScreen`)
When you tap **End session** (or **Close day**):
- Spotter proposes `Kept`, `Broken`, or `Didn't come up` for each active rule based on your confirmed session observations, quoting your own words.
- Flip any rule with one tap, optionally record a closing reflection note, and pick **Tomorrow's Focus Rule**.
- Closing a day writes immutable **rule text & reason snapshots** into `day_rule_results` in SQLite—so editing or archiving a rule weeks later never rewrites your historical record.

### 3.6 Timeline & Patterns (`TimelineScreen`, `PatternsScreen`)
- **Timeline:** Reverse-chronological log of every trading day (`Open` or `Clean day` / rule outcomes + note count). Tap any day to inspect notes, audio playback, and rule snapshots, or reopen and amend a past close.
- **Patterns:** 100% deterministic pure-Dart analytics (`PatternsCalculator`) computed strictly from confirmed records:
  - **Run of clean days** (current & longest run, honest raw counts—never misleading percentages on tiny samples).
  - **Rules kept vs. days they came up** (tap any rule to drill into the exact days and quotes).
  - **Confirmed early-warning signs** (frequency of signs you confirmed).

### 3.7 Settings & Privacy (`SettingsScreen`)
- **Solana Volatility Guard (CoinGecko):** Toggle presets, add/remove custom long-tail SPL mints, or set an optional CoinGecko API key.
- **Appearance:** Dark (default OLED-first), Light, or System.
- **Trading Vocabulary:** Quick presets (`Solana`, `Crypto`, `Futures`, `Options`, `Equities`, `Forex`) or custom terms to improve voice transcription accuracy.
- **Session Reminders:** Optional local-only pre-session and post-session reminders (zero push servers).
- **Privacy & Security:**
  - **Biometric App Lock:** Optional fingerprint/face lock on resume (`local_auth`).
  - **Audio Retention:** Auto-delete audio files after 7/30 days or delete all audio immediately while keeping transcripts.
  - **Export & Backup:** Export a human-readable Markdown journal or full JSON backup/restore.

---

## 4. 60-Second Walkthrough for Hackathon Judges

1. **Launch Spotter:** Immediately verify the live **SOLANA VOLATILITY GUARD** card (`Powered by CoinGecko`) at the top of the Home screen.
2. **Customize a Long-Tail SPL Mint:** Tap the tune icon on the Volatility Guard card → toggle any of `SOL`, `JUP`, `BONK`, `WIF`, `RAY`, `PYTH` or tap **`+ Add long-tail mint`** and paste any valid Solana SPL mint address.
3. **Enter Awake Session Mode:** Tap **Start session** → observe the dark-first OLED layout, live CoinGecko guard card, wake-lock session timer, and one-tap **Tap to speak** / **Type** bar.
4. **Close the Day & Inspect History:** Tap **End session** → review rule outcomes on **Daily Close** → tap **Close day** → inspect **Timeline** and **Patterns**.
5. **Verify Offline & Tests Locally:** From the open-source repository (`spotter-trading/spotter-solana`), run:
   ```bash
   flutter pub get
   flutter analyze
   flutter test
   ```
   All **37 unit & widget tests** (including CoinGecko Solana Onchain parsing, base58 mint validation, and deterministic regime classification) pass locally with zero credentials required.

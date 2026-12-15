# Spotter × Solana Mobile Seeker — "Long Tail" Hackathon Submission

**Track:** [Long Tail: Seeker Mobile Apps with CoinGecko Data](https://superteam.fun/earn/listing/long-tail-seeker-mobile-apps-with-coingecko-data)  
**Branch:** `solana-mobile-hackathon`

---

## 1. Pitch Summary

Most crypto trading apps show more charts, louder alerts, and faster ways to ape into long-tail tokens—which is exactly how traders blow up during volatility spikes.

**Spotter for Solana** is a calm, mobile-first **trading rule spotter, 1-tap voice journal, and CoinGecko-powered Volatility & Tilt Guard** built natively for Android / Solana Seeker:

- **CoinGecko Solana Onchain Data (51M+ long-tail tokens):** Watch up to 3 Solana majors (`SOL`, `JUP`, `BONK`, `WIF`, `RAY`, `PYTH`) or paste **any long-tail Solana SPL mint address**. Spotter fetches live price, 1h/24h movement, 24h volume, and DEX pool liquidity via CoinGecko Onchain (`pro-api.coingecko.com/api/v3/onchain/networks/solana/tokens/{address}?include=top_pools` with automatic fallback to CoinGecko's `api.geckoterminal.com/api/v2`).
- **Deterministic, Non-Advisory Tilt Guard:** In Session Mode, Spotter quietly flags peak FOMO/tilt regimes (`High volatility` when `|1h| >= 5%` or `|24h| >= 12%`, and `Thin liquidity` when a long-tail pool has `< $100K` liquidity) right above the trader's own rules—never giving buy/sell advice.
- **Native Mobile Hardware First:** 1-tap microphone voice capture with haptics, OLED burn-in-safe desk wake-lock mode (portrait & landscape), DST-aware local push reminders, and optional biometric app lock.
- **Grounded AI + Deterministic Counting:** Gemini transcribes voice notes and proposes verbatim-quote-backed rule observations; pure Dart counts clean-day runs, rule adherence, and confirmed early-warning signs.

---

## 2. Building the Signed Release APK for Solana dApp Store

1. (Optional) Pass your complimentary hackathon CoinGecko Analyst API key at build time (or enter it inside **Settings → Solana Volatility Guard**):
   ```bash
   flutter build apk --release \
     --target-platform android-arm64 \
     --dart-define=COINGECKO_API_KEY=CG-YOUR-KEY
   ```
   *(Requires `android/key.properties` pointing to a dedicated Solana dApp Store keystore—never reuse your Google Play keystore.)*

2. Verify the output APK:
   ```bash
   ls -lh build/app/outputs/flutter-apk/app-release.apk
   ```

---

## 3. 60-Second Demo Video Script (For Superteam Submission)

1. **0:00–0:15 (Problem & Setup):** Open Spotter on Android/Seeker, show **Today's Focus** rule (*"No chasing green candles after a 5% spike"*), open **Settings → Solana Volatility Guard**, toggle `SOL` + `WIF` and paste a long-tail Solana mint address.
2. **0:15–0:35 (Session Mode + CoinGecko Tilt Guard):** Tap **Start session**. Show the calm OLED-safe desk display with the live **CoinGecko Volatility Guard** card highlighting volatility/liquidity right above Today's Focus.
3. **0:35–0:50 (1-Tap Voice Note + Quiet Observation):** Tap the mic once, speak a quick note about feeling FOMO on a spike, tap stop, and show the verbatim-quote **Quiet Observation Card** appearing beside the rule.
4. **0:50–1:00 (Daily Close & Patterns):** End session, confirm outcomes with 1 tap, and show the deterministic **Patterns** screen.

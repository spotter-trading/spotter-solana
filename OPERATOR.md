# Spotter Operator Manual

This manual walks you through operating **Spotter** from the moment you open the app for the very first time through your daily pre-market routine, live trading sessions, post-close review, and multi-week pattern analysis.

---

## 1. Philosophy: How to Use Spotter at the Desk

A spotter in the gym does not lift the weight. They stand next to you, watch your form, and speak up when it slips.

Spotter is designed around a single loop:
1. **Before the open (30 seconds)**: Look at your rules, pick one rule as today's focus, and optionally say how you're coming into the day.
2. **During the session (hands-off + 1-tap voice notes)**: Prop your phone beside your monitors in **Session Mode**. Your rules stay awake in large type. When you take a trade or feel the urge to break form, tap the mic once and talk.
3. **After the close (under 2 minutes)**: End the session, review the proposed status for each rule (`Kept`, `Broken`, `Didn't come up`) backed by your own quotes, correct anything with one tap, and pick tomorrow's focus.
4. **Over weeks**: Review your run of clean days, which rules you break most, and which early-warning signs keep showing up—counted strictly from items you confirmed.

```mermaid
flowchart LR
    A["1. First Launch\nWrite your rules"] --> B["2. Before the Open\nPick focus & pre-session note"]
    B --> C["3. Session Mode\nRules on screen + 1-tap voice notes"]
    C --> D["4. Daily Close\nConfirm Kept/Broken & tomorrow's focus"]
    D --> E["5. Timeline & Patterns\nDrill into clean runs, rules & signs"]
    D -.->|"Next trading day"| B
```

---

## 2. First Launch: Writing Your First Rules

When you open Spotter for the very first time, there is no onboarding tour, no account sign-up, and no setup wizard. You land directly on the **First-Run Rules Screen** (`Write the rules you want in front of you while you trade`).

### Step 2.1 — Adopt an Inspiration Rule or Write Your Own
You have two ways to add your first rule:

1. **Tap an inspiration card (`START FROM AN EXAMPLE`)**:
   - Spotter displays five common futures trading rules as inspiration:
     - *"Stop for the day after 2 consecutive losses"* — *"Because my worst days all start with a third trade trying to get even."*
     - *"No trades in the first 5 minutes after the 9:30 open"* — *"Let the opening range form before committing risk."*
     - *"Never add to a losing position"* — *"Averaging down turns a normal stop-out into a blown account."*
     - *"Max 1 contract after a red morning"* — *"Earn back size with clean execution, not frustration."*
     - *"Move stop only in the direction of the trade"* — *"Widening a stop is just refusing to admit I am wrong."*
   - Tapping any inspiration card opens the **New Rule** sheet pre-filled with that sentence and reason so you can edit it into your own words before saving.
2. **Write from scratch**:
   - Tap **Write a rule** (in the hero card) or the **`+ Add rule`** button in the bottom-right corner.

### Step 2.2 — Fill In the Rule Editor Sheet
In the rule editor sheet:
- **Rule in your own words** *(required)*: Write a short, plain sentence you can read at a glance from a metre away (e.g., `"Hard stop at 3 trades before 11:00 AM"`).
- **Why this rule exists** *(optional one-line reason)*: Add the personal reason behind the rule (e.g., `"Every blown eval started with trade #4 in chop"`).
- Tap **Add rule** (or press Done on the keyboard).

> **How many rules should I add?**
> Spotter works best with **3 to 7 active rules** so every rule fits comfortably on screen at arm's length. If you add more than 7 active rules, Spotter shows a one-time gentle notice (*"Fewer rules are easier to keep in view"*), which you can dismiss with **Got it**—it will never block you from adding more.

### Step 2.3 — First-Recording Privacy Notice & AI Disclosure
Once you have at least one active rule, the **Today** screen appears with a quiet privacy card above your notes:
> *"When you record, your audio and active rules are sent to Google's Gemini service to be transcribed and interpreted. Everything else stays on this phone."*

In addition, the very first time you tap **Record voice note** or **Type** outside Session Mode, Spotter displays a one-time **"Before your first note"** disclosure sheet so you can explicitly confirm (**Continue**) or **Cancel** before anything is sent to Gemini.

---

## 3. Before the Open: Pre-Market Routine

When you open Spotter before the market opens, you land on the **Today** tab (`TodayRulesScreen`).

### What You See on the Today Screen
- **Top App Bar** (3 calm controls):
  - Today's date (e.g., `Tuesday, Nov 10`).
  - **`+` (Add rule)**: Create a new trading rule.
  - **`⋯` (More menu)**: Access **Reorder rules** (when you have 2+ active rules) and **Archived rules**.
  - **Settings (`⚙`)**: Open **Settings & privacy** (Spotter Pro, Appearance, Trading Vocabulary, Reminders, Biometric Lock, Audio Retention, and Export/Backup).
- **Today's Focus Card**:
  - If you picked a focus rule during yesterday's close (or on your most recent trading day) and that rule is still active, Spotter automatically carries it forward as **Today's Focus**.
  - If no focus rule is selected yet, you'll see: *"Pick one rule as today's focus so it stands out during your session."*
- **Active Rules List**:
  - Each rule card shows its wording, its optional one-line reason in italics, and a **Focus today** button on the right.
- **Pre-Session Micro-Briefing**:
  - Once you have confirmed history, a single calm deterministic line appears right above the voice bar—for example: *"Focus rule kept 4 of 5 days · Watch for: Sizing up (2× in 14d)"*—turning your Patterns into quiet pre-market awareness without leaving Today.

### Step 3.1 — Pick or Change Today's Focus Rule
- Tap **Focus today** on any active rule card to pin it to the top inside the accented **TODAY'S FOCUS** card.
- To clear today's focus without picking another, tap **Clear** in the top-right corner of the **TODAY'S FOCUS** card.

### Step 3.2 — Record a Pre-Session Note (Optional, ~30 Seconds)
At the bottom of the **Today** tab sits the **Voice Recorder Bar**:
- **Speak a note (1 tap)**:
  1. Tap **Record voice note** once. You'll feel a light haptic click and the bar switches immediately to recording mode with a live timer (`0:01 / 3:00`), a recording dot, and a live waveform.
  2. Say how you are coming into the day—how you slept, whether you're still annoyed about yesterday, or what market condition you're watching for.
  3. Tap **Stop** once.
- **Or type a note**:
  - Tap **Type** to the right of the mic button, type your note in the bottom sheet, and tap **Save note**.

> **Free Core & Spotter Pro**: Free Core includes unlimited rules, full Session Mode, local typed notes, and **5 free AI-analyzed voice notes** (no credit card required). After 5 AI notes, tapping the mic opens the **Spotter Pro** sheet, while typed notes continue saving locally on-device with zero AI calls.

> **Automatic Moment Tagging**: Because you are not in an active session and the day is not closed, Spotter automatically tags this note as **`Before the open`** without asking you any questions.

Within a few seconds, the note card updates in **TODAY'S NOTES** with:
- A 1–2 sentence second-person summary.
- A detected state badge (e.g., `calm`, `tired`, `focused`) if evident in your voice.
- Any rule mentions or early-warning signs heard, each with your exact quote and **Confirm** / **Dismiss** buttons.

---

## 4. During the Session: Operating Session Mode

When you sit down to trade, tap **Start session** at the bottom of the **Today** screen and prop your phone beside your monitors (in either **portrait** or **landscape** orientation).

### What Happens When Session Mode Starts
1. **Wake Lock Engaged**: Your screen stays awake continuously until you end the session or leave the screen.
2. **Distance-Legible Layout**:
   - **Portrait**: Pinned **TODAY'S FOCUS** hero card at the top, scrollable active rules below (`22sp` semi-bold), and the large `72dp` mic bar at the bottom.
   - **Landscape**: Two-column layout with **TODAY'S FOCUS** pinned on the left (42% width) and your remaining active rules on the right (58% width) above a compact bottom mic bar.
3. **Persistent Session Timer**:
   - Shown in tabular monospace digits (`00:42` or `01:15:08`) in the top bar.
   - Derived from the session's `started_at` timestamp in SQLite—if your phone locks, a call comes in, or the app is killed by the OS, relaunching Spotter automatically resumes your unfinished session with the exact elapsed time intact.
4. **OLED Burn-In Protection**:
   - Every 60 seconds, the session canvas shifts imperceptibly by up to `±4dp` horizontally and `±6dp` vertically along a smooth Lissajous path so static borders and text never sit on the exact same OLED subpixels for hours.

### Recording Notes During the Session
Whenever you finish a trade, move a stop, or feel the urge to break a rule:
1. **Tap the mic button once** (`Tap to speak`).
2. Talk naturally—Spotter supports general active trading jargon out of the box, and you can add your own instruments or shorthand (e.g., Futures, Options, Equities, Crypto, Forex) under **Settings → Trading Vocabulary** for even tighter transcription accuracy.
3. **Tap once to stop**.
   - *Maximum length*: Each note is capped at **3 minutes (`3:00`)**. If you reach `3:00`, Spotter stops and saves the recording cleanly and shows a quiet banner: *"Reached 3-minute note limit. Processing your note."*
   - *Interruption protection*: If a phone call arrives, you lock the screen, or the app is backgrounded mid-recording, `VoiceRecordingController` listens to the app lifecycle pause, immediately finalizes and saves the audio captured so far, and queues it so a recording in progress is never lost.

### Reading & Acting on Quiet Observation Cards
Spotter never interrupts your session with pop-up dialogs, alarms, or sounds. When Gemini hears something relevant in a session note, a **Quiet Observation Card** appears silently:

| What Gemini Heard | Where the Quiet Card Appears | Visual Accent |
| :--- | :--- | :--- |
| **Rule Kept** (`Kept`) | Directly beneath that rule's card in Session Mode | Calm Sage (`#5EA880`) |
| **Rule At Risk** (`At risk`) | Directly beneath that rule's card in Session Mode | Warm Amber (`#D99B26`) |
| **Rule Broken** (`Broken`) | Directly beneath that rule's card in Session Mode | Terracotta (`#D4785A`) |
| **Early-Warning Sign** (`Revenge trading`, `FOMO`, `Hesitation`, `Sizing up`, `Holding a loser / moving a stop`, `Overtrading`, `Boredom trading`, `Overconfidence after a win`, `Fatigue`) | At the top of the Session Mode list (`EARLY SIGNS HEARD`) | Warm Amber (`#D99B26`) |

Every observation card shows:
- The signal or sign label.
- **Your verbatim quote** in quotation marks (the exact words you said that made Spotter flag it).
- Two one-tap actions:
  - **Checkmark (`Confirm`)**: Accepts the observation. Confirmed items are marked with a `Confirmed` badge and feed your daily close proposals and multi-week **Patterns**.
  - **Close (`×` / `Dismiss`)**: Dismisses the observation with one tap. It disappears immediately from Session Mode and is never counted in your stats.

### Working Offline & Transient Retries
If your internet drops or you trade in airplane mode:
- Voice notes record normally to local storage and show **`Waiting to upload`**.
- As soon as network connectivity returns, Spotter's background queue processor (`NoteQueueProcessor`) automatically uploads and processes queued notes in chronological order.
- If Gemini returns a temporary network or rate-limit hiccup (`429` / `503`), `NoteQueueProcessor` automatically retries with exponential backoff (`2s → 6s`) before marking a note `Failed` for manual retry.

---

## 5. After the Close: The Daily Close Routine

When your trading session is over, tap **End session** in the top-right corner of **Session Mode** (or tap **Close day** on the **Today** screen if you traded without starting Session Mode).

You are taken directly to the **Close Day** screen (`DailyCloseScreen`), designed to take under two minutes.

```mermaid
flowchart TD
    End["Tap 'End session' or 'Close day'"] --> Proposals["1. Review Proposed Rule Outcomes\n(Kept / Broken / Didn't come up + Quote)"]
    Proposals --> Correct["2. One-Tap Corrections\n(Tap any segment to override)"]
    Correct --> CloseNote["3. Optional Closing Note\n(Speak or type at the close)"]
    CloseNote --> NextFocus["4. Pick Tomorrow's Focus Rule"]
    NextFocus --> Save["5. Tap 'Complete daily close'\n(Snapshots rule wording & saves)"]
```

### Step 5.1 — Review Proposed Rule Statuses
Under **HOW DID YOUR RULES HOLD UP?**, every active rule is listed with a pre-selected 3-way segmented control:
- **`Kept`**
- **`Broken`**
- **`Didn't come up`**

How Spotter proposes the initial status for each rule:
1. If you already closed this day earlier and are amending it, your saved choices are loaded.
2. Otherwise, Spotter inspects today's notes (giving priority to observations you explicitly **Confirmed**, then unconfirmed model proposals, and ignoring anything you **Dismissed**):
   - Any **`Broken`** mention proposes **`Broken`** (along with the supporting quote).
   - Otherwise, any **`Kept`** mention proposes **`Kept`** (along with the supporting quote).
   - If a rule only had an **`At risk`** mention or was never mentioned, Spotter proposes **`Didn't come up`** (while still showing the at-risk quote for context so you can decide).
3. If you recorded no notes today, every rule defaults cleanly to **`Didn't come up`**.

**To change any rule's status**: Tap **`Kept`**, **`Broken`**, or **`Didn't come up`** on that rule's card—one tap updates it.

### Step 5.2 — Record a Closing Voice Note (Optional)
Under **CLOSING NOTE (OPTIONAL)**, use the embedded mic bar (or keyboard icon) to record a quick post-session reflection. Any note recorded here is automatically tagged with moment **`At the close`**.

### Step 5.3 — Pick Tomorrow's Focus Rule
Under **TOMORROW'S FOCUS RULE**, tap the radio card for the rule you want pinned as your focus on your next trading day (it defaults to today's focus rule, or you can pick **No focus selected yet**).

### Step 5.4 — Complete the Daily Close
Tap **Close day** (or **Save amended day** when editing a past day) at the bottom of the screen.
- Spotter saves each rule's outcome along with a **snapshot of the rule's exact wording and reason on that day** (`ruleTextSnapshot` / `ruleReasonSnapshot`). If you reword a rule next month, today's historical record remains untouched.
- If you closed **today** and had a post-session close reminder scheduled, today's reminder is automatically skipped. Amending a **past** day while today is still open leaves today's close reminder intact.

---

## 6. Over Weeks: Timeline, Day Detail & Patterns

Once you have a few days logged, use the bottom navigation bar on the home screen to switch between **Today**, **Timeline**, and **Patterns**.

### 6.1 — Timeline Tab (`TimelineScreen`)
Shows all your trading days in reverse-chronological order (newest first). Each day card displays:
- **Date header** (e.g., `Tue, Nov 10, 2026`).
- **Day status badge**:
  - **`Clean day`** (Sage): Day is closed and `0` rules were marked broken.
  - **`N broken`** (Terracotta): Day is closed and `1` or more rules were marked broken.
  - **`Open`** (Neutral): Day has not been closed yet.
- **Focus snapshot**: Which rule was your focus on that day.
- **Summary pills**: `X kept`, `Y broken`, `N notes`, and chips for any **confirmed** early-warning signs on that day.

### 6.2 — Day Detail & Amending a Past Day (`DayDetailScreen`)
Tap any day card in the **Timeline** to open its full **Day Detail** screen:
- View every rule's saved outcome (`Kept`, `Broken`, `Didn't come up`) and the quote behind it.
- View all confirmed early-warning signs for that day.
- Replay audio, read/edit transcripts, or confirm/dismiss observations on any note recorded that day.
- **Amend or Reopen a Past Day**:
  - Tap **Amend close** in the top-right app bar to open the **Close Day** screen for that date, adjust any rule outcomes, and tap **Save changes**.
  - Or tap the **`⋮` (More)** menu in the top-right corner and select **Reopen day** to mark the day open again.

### 6.3 — Patterns Tab (`PatternsScreen`)
Every number on the **Patterns** screen is computed in tested Dart code from **confirmed data only**—never invented by the model, and never showing percentages on small data.

1. **RUN OF CLEAN DAYS**:
   - **Current run**: Consecutive closed days (up to the most recent closed day) with zero broken rules.
   - **Longest run**: Your best streak of clean closed days, plus total `Clean: X of Y closed days`.
   - *Note*: Unclosed days are ignored rather than penalizing or inflating your run.
   - **Tap the card** to open a bottom sheet listing every closed day and its status (`Clean` vs. `N broken`), and tap any day to jump to its **Day Detail**.
2. **RULES (KEPT VS. DAYS IT CAME UP)**:
   - Lists each rule sorted by most broken first, then most days it came up.
   - Shows honest raw counts: **`Kept X of Y days it came up`** and a **`Z broken`** badge (or `All kept` / `0 days`).
   - **Tap any rule card** to open a drill-down sheet showing every closed day where that rule came up (`Kept` or `Broken`) along with the quote recorded on that day.
3. **CONFIRMED EARLY SIGNS**:
   - Lists every early-warning sign you have **confirmed** (`Revenge trading`, `Fear of missing out`, `Hesitation`, `Sizing up`, `Holding a loser / moving a stop`, `Overtrading`).
   - Pending or dismissed model suggestions are **strictly excluded**.
   - Shows two raw counts for each sign: **`Last 14d: X`** and **`All-time: Y`**.
   - **Tap any sign card** to open a drill-down sheet showing the exact notes and verbatim quotes where you confirmed that sign, and tap any entry to open that day's detail view.

---

## 7. Managing Your Rules Over Time

Your rules evolve as your trading evolves. Here is how to change them without losing history:

| Action | How to Do It | What Happens to History & Sessions |
| :--- | :--- | :--- |
| **Edit a rule's wording or reason** | Tap any rule card on the **Today** screen → edit text/reason → **Save changes** | Updates the rule going forward. Past closed days keep their original snapshotted wording. |
| **Reorder rules** | Tap **`⋯` (More)** in the top bar of the **Today** screen → **Reorder rules** → drag rules by the handle → tap **Done** | Changes the display order on the **Today**, **Session Mode**, and **Close Day** screens. |
| **Pause a rule** | Tap a rule card on the **Today** screen → tap **Pause** at the bottom of the sheet | Moves the rule into the collapsed **Paused (N)** section at the bottom of the Today screen. Hidden from Session Mode and Daily Close until resumed. If it was Today's Focus, today's focus is cleared. |
| **Resume a paused rule** | Expand **Paused (N)** at the bottom of the Today screen → tap **Resume** | Restores the rule to your active list immediately. |
| **Archive a rule** | Tap a rule card on the **Today** screen → tap **Archive** at the bottom of the sheet | Removes the rule from active/paused lists while preserving all past notes and closed-day results linked to it. |
| **Restore an archived rule** | Tap **`⋯` (More)** in the top bar of the **Today** screen → **Archived rules** → tap **Restore** beside any archived rule | Returns the rule to your active rules list. |

---

## 8. Working with Voice & Text Notes

Every note card (`JournalNoteCard`) on the **Today** screen or **Day Detail** screen gives you full control over your recordings and transcripts:

- **Replay Audio**: Tap **Listen** (or the play button) on any voice note to play or pause the `.m4a` recording with a live progress bar.
- **Edit Transcript**: If Gemini misheard a ticker or term, tap **Edit transcript** (pencil icon) on the note card, fix the text in the bottom sheet, and tap **Save transcript**.
- **Confirm or Dismiss Observations Later**: Every rule mention and early-warning sign on a note card shows **Confirm** and **Dismiss** buttons (or a subtle **Undo** button if you already confirmed/dismissed it and want to change your mind).
- **Retry a Failed Note**: If a note fails processing (for example, due to a network timeout), its audio stays safely on disk and the card shows **`Failed`** with a **Retry** button. Tap **Retry** anytime to re-process it.
- **Delete a Note**: Tap the **Trash icon** in the top-right corner of a note card to soft-delete the note and remove its audio file from disk.

---

## 9. Settings: Pro, Appearance, Vocabulary, Reminders, Privacy & Data Controls

Tap the **Settings (`⚙`)** icon in the top-right corner of the **Today** screen to open **Settings & privacy** (`SettingsScreen`).

### 9.1 — Spotter Pro (Free Core + Pro)
- Shows your current plan (**Free Core** with remaining count of the **5 free AI voice notes**, or **Spotter Pro**).
- Tap **Upgrade to Pro** to open the calm **Spotter Pro** sheet (`$79.99/yr` with 7-day free trial, `$9.99/mo`, or `$149.99` Founding Trader one-time launch offer), or tap **Restore** to restore a previous purchase.

### 9.2 — Appearance
- Choose **System**, **Dark**, or **Light**. Your selection is persisted locally in SQLite so it survives app restarts.

### 9.3 — Trading Vocabulary
- Optional list of tickers, instruments, and trading shorthand sent as transcription hints to Gemini so your voice notes transcribe cleanly.
- Includes one-tap presets for **Futures**, **Options**, **Equities**, **Crypto**, and **Forex**, or you can enter your own custom terms.

### 9.4 — Optional Session Reminders
Reminders are **off by default** until you enable them:
1. Toggle **Before session start** on and pick your pre-market reminder time.
2. Toggle **After session end (if not closed)** on and pick your post-close reminder time.
- Reminders are scheduled in your device's **DST-aware local timezone** (so market-open times never drift by an hour across Daylight Saving Time changes) and automatically resync on app launch and daily close.
- If you close **today** before your post-session reminder time, today's notification is automatically skipped.

### 9.5 — Privacy & Biometric / Device Lock
- **What stays on your phone vs. what is sent**:
  - Your SQLite database (`spotter.sqlite`), rules, sessions, confirmed history, and `.m4a` voice recordings live locally in your phone's private application directory (with Android cloud auto-backup disabled via `android:allowBackup="false"`).
  - Only when an AI note is processed does Spotter send that note's audio (or text), moment (`before` / `during` / `close`), optional trading vocabulary, and active rules to Google's Gemini service (`gemini-2.5-flash` via Firebase AI Logic).
- **Biometric / device lock**:
  - Toggle on to protect your rules and journal with Face ID, Touch ID, fingerprint, or device passcode.
  - When enabled, Spotter locks on launch and automatically re-locks whenever you switch apps or lock your screen.

### 9.6 — Your Data (Audio Retention, Export/Backup & Deletion)
- **Automatic Audio Retention (`Keep` / `7d` / `30d` / `90d`)**:
  - Optionally auto-delete `.m4a` audio files for already-transcribed (`done`) notes older than 7, 30, or 90 days on launch, while keeping every transcript, summary, and confirmed pattern forever. Pending or failed notes are never pruned before transcription.
- **Copy Markdown journal export**:
  - Generates a clean, readable Markdown export of your active rules, trading days, rule outcomes, quotes, notes, and confirmed signs and copies it to your clipboard.
- **Copy JSON backup** & **Restore from JSON backup**:
  - Exports a versioned JSON snapshot of your entire local database so you can back up or move phones without cloud sync. Pasting a backup into **Restore from JSON backup** validates and restores all tables atomically inside a single SQLite transaction.
- **Delete all audio while keeping transcripts**:
  - Deletes `.m4a` audio files for all already-transcribed (`done`) notes to free space while preserving transcripts, summaries, patterns, and any queued/failed notes that haven't uploaded yet.
- **Delete everything on this phone**:
  - Permanently deletes all audio files, notes, sessions, closed days, rules, and preferences, cancels all scheduled reminders, and resets Spotter to first launch. Both destructive actions require confirmation.

---

## 10. Quick Reference: Edge Cases & Day Boundaries

| Scenario | How Spotter Handles It |
| :--- | :--- |
| **Trading past midnight (e.g., Globex / overnight session)** | A session belongs to the local calendar date it **started on**, even if it runs past midnight. Any notes recorded during that session belong to that session's day. |
| **Phone locks or app is killed mid-session** | The session timer is calculated from `started_at` in SQLite. Reopening Spotter automatically returns you to **Session Mode** with the accurate elapsed time. |
| **Phone locks or call arrives mid-recording** | `VoiceRecordingController` catches the app lifecycle pause, stops and saves the recording in progress, and queues the note so your audio is never lost. |
| **Daylight Saving Time (DST) transitions** | Session reminders are scheduled in a DST-aware local timezone (`tz.local`) and resynced on launch, keeping market-open alerts pinned to local wall-clock time. |
| **Switching apps with Biometric Lock enabled** | Backgrounding Spotter immediately re-locks the app; returning displays the calm lock screen until you unlock with biometrics or device passcode. |
| **No session or no notes on a trading day** | You can still tap **Close day** on the **Today** screen, mark each rule `Kept`, `Broken`, or `Didn't come up`, pick tomorrow's focus, and log a clean or broken day. |
| **Skipped / non-trading days (weekends, holidays)** | Unclosed days are simply ignored by the **Patterns** calculator—they never break your run of clean days. |

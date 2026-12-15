import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/app_providers.dart';
import '../../core/services/app_preferences_service.dart';
import '../../core/services/coingecko_solana_service.dart';
import '../../core/services/data_portability_service.dart';
import '../../core/services/entitlement_service.dart';
import '../../domain/models/reminder_settings.dart';
import '../../domain/models/trading_day.dart';
import '../pro/spotter_pro_sheet.dart';

/// Settings, Reminders (§5.7), and Privacy & Data Controls (§8) screen.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  Future<void> _updateReminders(
    BuildContext context,
    WidgetRef ref,
    ReminderSettings next,
  ) async {
    final dayRepo = ref.read(daySessionRepositoryProvider);
    final notifService = ref.read(reminderNotificationServiceProvider);
    if (next.hasAnyActiveReminder) {
      await notifService.requestPermission();
    }
    await dayRepo.saveReminderSettings(next);
    final TradingDay today = await dayRepo.ensureToday();
    final DateTime now = ref.read(clockProvider).now();
    await notifService.syncReminders(
      settings: next,
      isTodayClosed: today.isClosed,
      now: now,
    );
  }

  Future<void> _pickTime({
    required BuildContext context,
    required WidgetRef ref,
    required ReminderSettings current,
    required bool isStartTime,
  }) async {
    final int initialMinutes = isStartTime
        ? (current.sessionStartMinutes ?? (9 * 60 + 25))
        : (current.sessionEndMinutes ?? (16 * 60 + 5));
    final TimeOfDay initialTime = TimeOfDay(
      hour: initialMinutes ~/ 60,
      minute: initialMinutes % 60,
    );

    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
      helpText: isStartTime
          ? 'Select pre-session reminder time'
          : 'Select daily close reminder time',
    );
    if (picked == null) return;

    final int minutes = picked.hour * 60 + picked.minute;
    final ReminderSettings next = isStartTime
        ? current.copyWith(
            beforeSessionEnabled: true,
            sessionStartMinutes: minutes,
          )
        : current.copyWith(
            afterSessionEnabled: true,
            sessionEndMinutes: minutes,
          );
    if (context.mounted) {
      await _updateReminders(context, ref, next);
    }
  }

  Future<void> _confirmDeleteAllAudio(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ColorScheme scheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: const Text('Delete all audio files?'),
          content: const Text(
            'This removes all recorded voice audio files from your phone to free space while keeping every transcript, summary, rule result, and pattern intact.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm_delete_all_audio_button'),
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete audio'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      final int count = await ref
          .read(notesRepositoryProvider)
          .deleteAllAudioKeepTranscripts();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              count == 0
                  ? 'No audio files were stored on this device.'
                  : 'Deleted audio from $count ${count == 1 ? 'note' : 'notes'}. Transcripts kept.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _confirmDeleteEverything(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        final ColorScheme scheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: const Text('Delete everything?'),
          content: const Text(
            'This permanently deletes all rules, trading days, sessions, voice recordings, and transcripts from this phone. This cannot be undone.',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              key: const Key('confirm_delete_everything_button'),
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Delete everything'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await ref.read(notesRepositoryProvider).deleteEverything();
      await ref.read(reminderNotificationServiceProvider).cancelAll();
      ref.invalidate(todayProvider);
      if (context.mounted) {
        context.go('/');
      }
    }
  }

  Future<void> _openVocabularyEditor(
    BuildContext context,
    WidgetRef ref,
    String currentVocabulary,
  ) async {
    final String? updated = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _TradingVocabularySheet(initialValue: currentVocabulary),
    );
    if (updated != null) {
      await ref
          .read(appPreferencesServiceProvider)
          .setTradingVocabulary(updated);
    }
  }

  Future<void> _toggleAppLock(
    BuildContext context,
    WidgetRef ref,
    bool enable,
  ) async {
    final lockService = ref.read(appLockServiceProvider);
    if (enable) {
      final supported = await lockService.isDeviceSupported();
      if (!supported) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Biometric or device passcode lock is not set up on this phone.',
              ),
            ),
          );
        }
        return;
      }
      final authenticated = await lockService.authenticate(
        reason: 'Confirm biometrics or passcode to enable Spotter lock.',
      );
      if (!authenticated) return;
    }
    await ref.read(appPreferencesServiceProvider).setAppLockEnabled(enable);
  }

  Future<void> _exportMarkdown(BuildContext context, WidgetRef ref) async {
    final md =
        await ref.read(dataPortabilityServiceProvider).exportMarkdown();
    await Clipboard.setData(ClipboardData(text: md));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Markdown trading journal copied to clipboard.'),
        ),
      );
    }
  }

  Future<void> _exportJsonBackup(BuildContext context, WidgetRef ref) async {
    final jsonText =
        await ref.read(dataPortabilityServiceProvider).exportBackupJson();
    await Clipboard.setData(ClipboardData(text: jsonText));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('JSON backup copied to clipboard. Save it somewhere safe.'),
        ),
      );
    }
  }

  Future<void> _restoreJsonBackup(BuildContext context, WidgetRef ref) async {
    final String? pasted = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _RestoreBackupSheet(),
    );
    if (pasted == null || pasted.trim().isEmpty) return;

    try {
      final summary = await ref
          .read(dataPortabilityServiceProvider)
          .importBackupJson(pasted);
      ref.invalidate(todayProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Restored ${summary.rulesCount} rules, ${summary.daysCount} days, and ${summary.notesCount} notes.',
            ),
          ),
        );
      }
    } on BackupFormatException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
      }
    }
  }

  Future<void> _toggleSolanaMint(
    BuildContext context,
    WidgetRef ref,
    List<String> current,
    String mint,
  ) async {
    final List<String> next = List<String>.of(current);
    if (next.contains(mint)) {
      next.remove(mint);
    } else {
      if (next.length >= kMaxWatchedSolanaTokens) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Watch up to $kMaxWatchedSolanaTokens tokens to keep Session Mode calm.',
            ),
          ),
        );
        return;
      }
      next.add(mint);
    }
    await ref.read(appPreferencesServiceProvider).setSolanaWatchlist(next);
  }

  Future<void> _openAddSolanaMintSheet(
    BuildContext context,
    WidgetRef ref,
    List<String> current,
  ) async {
    final String? mint = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _AddSolanaMintSheet(),
    );
    if (mint == null || !context.mounted) return;
    final trimmed = mint.trim();
    if (!isValidSolanaMintAddress(trimmed)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid Solana token mint address (base58).'),
        ),
      );
      return;
    }
    if (!current.contains(trimmed)) {
      final next = <String>[...current, trimmed].take(kMaxWatchedSolanaTokens).toList();
      await ref.read(appPreferencesServiceProvider).setSolanaWatchlist(next);
    }
  }

  Future<void> _openCoinGeckoKeySheet(
    BuildContext context,
    WidgetRef ref,
    String currentKey,
  ) async {
    final String? updated = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CoinGeckoApiKeySheet(initialValue: currentKey),
    );
    if (updated != null) {
      await ref.read(appPreferencesServiceProvider).setCoinGeckoApiKey(updated);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final ReminderSettings reminders =
        ref.watch(reminderSettingsProvider).valueOrNull ??
            const ReminderSettings();
    final EntitlementState entitlement =
        ref.watch(entitlementProvider).valueOrNull ?? const EntitlementState();
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    final String tradingVocabulary =
        ref.watch(tradingVocabularyProvider).valueOrNull ?? '';
    final List<String> solanaWatchlist =
        ref.watch(solanaWatchlistProvider).valueOrNull ?? const <String>[];
    final String coinGeckoApiKey =
        ref.watch(coinGeckoApiKeyProvider).valueOrNull ?? '';
    final int audioRetentionDays =
        ref.watch(audioRetentionDaysProvider).valueOrNull ?? 0;
    final bool appLockEnabled =
        ref.watch(appLockEnabledProvider).valueOrNull ?? false;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings & privacy'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: scheme.outlineVariant, height: 1),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 36),
        children: <Widget>[
          // 0. Spotter Pro (Free Core + Pro)
          Text(
            'SPOTTER PRO',
            style: theme.textTheme.labelMedium?.copyWith(
              letterSpacing: 1.0,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            key: const Key('settings_pro_card'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        entitlement.plan.label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: entitlement.isPro
                            ? scheme.primaryContainer
                            : scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        entitlement.isPro
                            ? 'Active'
                            : '${entitlement.freeAiNotesRemaining}/$kFreeAiNotesLimit free AI notes left',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: entitlement.isPro
                              ? scheme.onPrimaryContainer
                              : scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  entitlement.isPro
                      ? 'Unlimited voice journaling, verbatim-quote observations, and early-warning sign detection are active.'
                      : 'Free Core includes unlimited rules, Session Mode, and local typed notes. Upgrade for unlimited AI voice journaling.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                if (!entitlement.isPro) ...<Widget>[
                  const SizedBox(height: 14),
                  Row(
                    children: <Widget>[
                      FilledButton(
                        key: const Key('settings_upgrade_pro_button'),
                        onPressed: () => SpotterProSheet.show(context),
                        child: const Text('Upgrade to Pro'),
                      ),
                      const SizedBox(width: 10),
                      TextButton(
                        key: const Key('settings_restore_purchases_button'),
                        onPressed: () async {
                          final restored = await ref
                              .read(entitlementServiceProvider)
                              .restorePurchases();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  restored
                                      ? 'Spotter Pro restored.'
                                      : 'No previous Spotter Pro purchase found.',
                                ),
                              ),
                            );
                          }
                        },
                        child: const Text('Restore'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          const SizedBox(height: 28),
          // Appearance (persisted in SQLite)
          Text(
            'APPEARANCE',
            style: theme.textTheme.labelMedium?.copyWith(
              letterSpacing: 1.0,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          SegmentedButton<ThemeMode>(
            key: const Key('settings_theme_mode_selector'),
            segments: const <ButtonSegment<ThemeMode>>[
              ButtonSegment<ThemeMode>(
                value: ThemeMode.system,
                label: Text('System'),
              ),
              ButtonSegment<ThemeMode>(
                value: ThemeMode.dark,
                label: Text('Dark'),
              ),
              ButtonSegment<ThemeMode>(
                value: ThemeMode.light,
                label: Text('Light'),
              ),
            ],
            selected: <ThemeMode>{themeMode},
            onSelectionChanged: (Set<ThemeMode> next) {
              if (next.isEmpty) return;
              ref
                  .read(appPreferencesServiceProvider)
                  .setThemeMode(next.first);
            },
          ),

          const SizedBox(height: 28),
          // Optional trading vocabulary for Gemini transcription accuracy
          Text(
            'TRADING VOCABULARY',
            style: theme.textTheme.labelMedium?.copyWith(
              letterSpacing: 1.0,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Optional tickers or shorthand so voice notes transcribe your terminology accurately.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: ListTile(
              key: const Key('settings_trading_vocabulary_tile'),
              title: Text(
                tradingVocabulary.isEmpty
                    ? 'General active trader (default)'
                    : tradingVocabulary,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.edit_outlined, size: 18),
              onTap: () => _openVocabularyEditor(
                context,
                ref,
                tradingVocabulary,
              ),
            ),
          ),

          const SizedBox(height: 28),
          // Solana Volatility Guard (CoinGecko API)
          Text(
            'SOLANA VOLATILITY GUARD (COINGECKO)',
            style: theme.textTheme.labelMedium?.copyWith(
              letterSpacing: 1.0,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Watch up to $kMaxWatchedSolanaTokens Solana or long-tail tokens. Session Mode quietly flags high volatility or thin liquidity—never trading advice.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          Container(
            key: const Key('settings_solana_watchlist_card'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    for (final preset in kSolanaTokenPresets)
                      FilterChip(
                        key: Key('solana_preset_${preset.symbol}'),
                        label: Text(preset.symbol),
                        selected: solanaWatchlist.contains(preset.mintAddress),
                        onSelected: (_) => _toggleSolanaMint(
                          context,
                          ref,
                          solanaWatchlist,
                          preset.mintAddress,
                        ),
                      ),
                    for (final customMint in solanaWatchlist.where(
                      (m) => !kSolanaTokenPresets.any((p) => p.mintAddress == m),
                    ))
                      InputChip(
                        label: Text(
                          '${customMint.substring(0, 4)}…${customMint.substring(customMint.length - 4)}',
                        ),
                        onDeleted: () => _toggleSolanaMint(
                          context,
                          ref,
                          solanaWatchlist,
                          customMint,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: <Widget>[
                    OutlinedButton.icon(
                      key: const Key('add_solana_mint_button'),
                      onPressed: () => _openAddSolanaMintSheet(
                        context,
                        ref,
                        solanaWatchlist,
                      ),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add long-tail mint'),
                    ),
                    TextButton.icon(
                      key: const Key('coingecko_api_key_button'),
                      onPressed: () => _openCoinGeckoKeySheet(
                        context,
                        ref,
                        coinGeckoApiKey,
                      ),
                      icon: const Icon(Icons.key_outlined, size: 16),
                      label: Text(
                        coinGeckoApiKey.isEmpty
                            ? 'CoinGecko API key (optional)'
                            : 'CoinGecko API key saved',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),
          // 1. Session Reminders (§5.7)
          Text(
            'SESSION REMINDERS',
            style: theme.textTheme.labelMedium?.copyWith(
              letterSpacing: 1.0,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Off until you set your session times. Spotter sends no other notifications.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              children: <Widget>[
                SwitchListTile(
                  key: const Key('before_session_reminder_switch'),
                  title: const Text('Before session start'),
                  subtitle: Text(
                    reminders.sessionStartMinutes != null
                        ? 'Remind me at ${ReminderSettings.formatMinutesOfDay(reminders.sessionStartMinutes!)} to open Spotter'
                        : 'Tap to set your pre-session reminder time',
                  ),
                  value: reminders.beforeSessionEnabled,
                  onChanged: (bool enabled) async {
                    if (enabled && reminders.sessionStartMinutes == null) {
                      await _pickTime(
                        context: context,
                        ref: ref,
                        current: reminders,
                        isStartTime: true,
                      );
                    } else {
                      await _updateReminders(
                        context,
                        ref,
                        reminders.copyWith(beforeSessionEnabled: enabled),
                      );
                    }
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: const Key('pick_session_start_time_button'),
                      onPressed: () => _pickTime(
                        context: context,
                        ref: ref,
                        current: reminders,
                        isStartTime: true,
                      ),
                      icon: const Icon(Icons.access_time_rounded, size: 18),
                      label: Text(
                        reminders.sessionStartMinutes != null
                            ? 'Change time (${ReminderSettings.formatMinutesOfDay(reminders.sessionStartMinutes!)})'
                            : 'Set session start time',
                      ),
                    ),
                  ),
                ),
                Divider(color: scheme.outlineVariant, height: 1),
                SwitchListTile(
                  key: const Key('after_session_reminder_switch'),
                  title: const Text('After session end (if not closed)'),
                  subtitle: Text(
                    reminders.sessionEndMinutes != null
                        ? 'Remind me at ${ReminderSettings.formatMinutesOfDay(reminders.sessionEndMinutes!)} if today is still open'
                        : 'Tap to set your post-session reminder time',
                  ),
                  value: reminders.afterSessionEnabled,
                  onChanged: (bool enabled) async {
                    if (enabled && reminders.sessionEndMinutes == null) {
                      await _pickTime(
                        context: context,
                        ref: ref,
                        current: reminders,
                        isStartTime: false,
                      );
                    } else {
                      await _updateReminders(
                        context,
                        ref,
                        reminders.copyWith(afterSessionEnabled: enabled),
                      );
                    }
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      key: const Key('pick_session_end_time_button'),
                      onPressed: () => _pickTime(
                        context: context,
                        ref: ref,
                        current: reminders,
                        isStartTime: false,
                      ),
                      icon: const Icon(Icons.access_time_rounded, size: 18),
                      label: Text(
                        reminders.sessionEndMinutes != null
                            ? 'Change time (${ReminderSettings.formatMinutesOfDay(reminders.sessionEndMinutes!)})'
                            : 'Set session end time',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 28),
          // 2. Privacy explanation (§8)
          Text(
            'PRIVACY',
            style: theme.textTheme.labelMedium?.copyWith(
              letterSpacing: 1.0,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            key: const Key('settings_privacy_card'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.shield_outlined,
                      size: 20,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Private on this phone by default',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Your rules, sessions, daily results, and voice recordings are stored in a local SQLite database on this phone.\n\n'
                  'Only when you record or submit a note, that note\'s audio (or text) and your current rules list are sent to Google\'s Gemini service to be transcribed and interpreted. Nothing else is sent anywhere—no analytics, no crash reporting, and no trade or account data.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: SwitchListTile(
              key: const Key('settings_app_lock_switch'),
              title: const Text('Biometric / device lock'),
              subtitle: const Text(
                'Require Face ID, fingerprint, or device passcode when returning to Spotter.',
              ),
              value: appLockEnabled,
              onChanged: (bool enabled) => _toggleAppLock(context, ref, enabled),
            ),
          ),

          const SizedBox(height: 28),
          // 3. Data Controls (§8)
          Text(
            'YOUR DATA',
            style: theme.textTheme.labelMedium?.copyWith(
              letterSpacing: 1.0,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Automatically clear old audio files while keeping transcripts and patterns forever.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          SegmentedButton<int>(
            key: const Key('settings_audio_retention_selector'),
            segments: const <ButtonSegment<int>>[
              ButtonSegment<int>(value: 0, label: Text('Keep')),
              ButtonSegment<int>(value: 7, label: Text('7d')),
              ButtonSegment<int>(value: 30, label: Text('30d')),
              ButtonSegment<int>(value: 90, label: Text('90d')),
            ],
            selected: <int>{audioRetentionDays},
            onSelectionChanged: (Set<int> next) async {
              if (next.isEmpty) return;
              final int days = next.first;
              await ref
                  .read(appPreferencesServiceProvider)
                  .setAudioRetentionDays(days);
              if (days > 0) {
                await ref
                    .read(notesRepositoryProvider)
                    .pruneExpiredAudio(retentionDays: days);
              }
            },
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            key: const Key('export_markdown_button'),
            onPressed: () => _exportMarkdown(context, ref),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            icon: const Icon(Icons.description_outlined),
            label: const Text('Copy Markdown journal export'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('export_json_backup_button'),
            onPressed: () => _exportJsonBackup(context, ref),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            icon: const Icon(Icons.download_outlined),
            label: const Text('Copy JSON backup'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            key: const Key('restore_json_backup_button'),
            onPressed: () => _restoreJsonBackup(context, ref),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            icon: const Icon(Icons.restore_rounded),
            label: const Text('Restore from JSON backup'),
          ),
          const SizedBox(height: 16),
          Text(
            'You can also delete any single note from its menu on Today or Timeline.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('delete_all_audio_button'),
            onPressed: () => _confirmDeleteAllAudio(context, ref),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
            icon: const Icon(Icons.graphic_eq_rounded),
            label: const Text('Delete all audio while keeping transcripts'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('delete_everything_button'),
            onPressed: () => _confirmDeleteEverything(context, ref),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              foregroundColor: scheme.error,
              side: BorderSide(color: scheme.error.withValues(alpha: 0.7)),
            ),
            icon: Icon(Icons.delete_forever_outlined, color: scheme.error),
            label: const Text('Delete everything on this phone'),
          ),
        ],
      ),
    );
  }
}

class _TradingVocabularySheet extends StatefulWidget {
  const _TradingVocabularySheet({required this.initialValue});

  final String initialValue;

  @override
  State<_TradingVocabularySheet> createState() =>
      _TradingVocabularySheetState();
}

class _TradingVocabularySheetState extends State<_TradingVocabularySheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Trading vocabulary',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Pick a preset or enter instruments and shorthand you say out loud.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: <Widget>[
              for (final preset in kTradingVocabularyPresets)
                ActionChip(
                  label: Text(preset.label),
                  onPressed: () {
                    _controller.text = preset.terms;
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('trading_vocabulary_text_field'),
            controller: _controller,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              hintText: 'e.g. SOL, JUP, BONK, SPL, slippage, liquidity, perp',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('save_trading_vocabulary_button'),
                onPressed: () => Navigator.of(context).pop(_controller.text),
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RestoreBackupSheet extends StatefulWidget {
  const _RestoreBackupSheet();

  @override
  State<_RestoreBackupSheet> createState() => _RestoreBackupSheetState();
}

class _RestoreBackupSheetState extends State<_RestoreBackupSheet> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Restore JSON backup',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Paste a Spotter JSON backup below. This replaces current data on this phone.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('restore_backup_json_field'),
            controller: _controller,
            minLines: 4,
            maxLines: 8,
            decoration: const InputDecoration(
              hintText: '{ "schemaVersion": 1, ... }',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('confirm_restore_backup_button'),
                onPressed: () => Navigator.of(context).pop(_controller.text),
                child: const Text('Restore'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AddSolanaMintSheet extends StatefulWidget {
  const _AddSolanaMintSheet();

  @override
  State<_AddSolanaMintSheet> createState() => _AddSolanaMintSheetState();
}

class _AddSolanaMintSheetState extends State<_AddSolanaMintSheet> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'Add long-tail Solana token',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Paste any Solana SPL token mint address tracked by CoinGecko Onchain.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('solana_mint_text_field'),
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'e.g. EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('save_solana_mint_button'),
                onPressed: () => Navigator.of(context).pop(_controller.text),
                child: const Text('Add token'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CoinGeckoApiKeySheet extends StatefulWidget {
  const _CoinGeckoApiKeySheet({required this.initialValue});

  final String initialValue;

  @override
  State<_CoinGeckoApiKeySheet> createState() => _CoinGeckoApiKeySheetState();
}

class _CoinGeckoApiKeySheetState extends State<_CoinGeckoApiKeySheet> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            'CoinGecko Pro / Analyst API key',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Optional. Uses CoinGecko Pro Onchain API when set, or CoinGecko’s public Solana on-chain endpoint when left blank.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('coingecko_key_text_field'),
            controller: _controller,
            obscureText: true,
            decoration: const InputDecoration(
              hintText: 'CG-...',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('save_coingecko_key_button'),
                onPressed: () => Navigator.of(context).pop(_controller.text),
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

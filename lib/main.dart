import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'core/providers/app_providers.dart';
import 'core/router/app_router.dart';
import 'core/theme/spotter_theme.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _initializeFirebaseSafely();
  runApp(
    const ProviderScope(
      child: SpotterApp(),
    ),
  );
}

Future<void> _initializeFirebaseSafely() async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    if (FirebaseAuth.instance.currentUser == null) {
      FirebaseAuth.instance.signInAnonymously().ignore();
    }
  } on Object catch (e) {
    // Local-first app always boots even when offline or in test environments.
    if (kDebugMode) {
      debugPrint('[Spotter] Firebase init skipped or failed: $e');
    }
  }
}

class SpotterApp extends ConsumerStatefulWidget {
  const SpotterApp({super.key});

  @override
  ConsumerState<SpotterApp> createState() => _SpotterAppState();
}

class _SpotterAppState extends ConsumerState<SpotterApp>
    with WidgetsBindingObserver {
  bool _isLocked = false;
  bool _isAuthenticating = false;
  bool _handledInitialLockState = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(noteQueueProcessorProvider).initializeAndRecover());
      unawaited(_syncRemindersOnLaunch());
      unawaited(_pruneExpiredAudioOnLaunch());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      final bool lockEnabled =
          ref.read(appLockEnabledProvider).valueOrNull ?? false;
      if (lockEnabled && !_isLocked && mounted) {
        setState(() => _isLocked = true);
      }
    }
  }

  Future<void> _unlockApp() async {
    if (_isAuthenticating) return;
    setState(() => _isAuthenticating = true);
    try {
      final bool ok = await ref.read(appLockServiceProvider).authenticate(
            reason: 'Unlock Spotter to access your trading journal.',
          );
      if (ok && mounted) {
        setState(() => _isLocked = false);
      }
    } finally {
      if (mounted) {
        setState(() => _isAuthenticating = false);
      }
    }
  }

  Future<void> _pruneExpiredAudioOnLaunch() async {
    try {
      final int days =
          await ref.read(appPreferencesServiceProvider).getAudioRetentionDays();
      if (days <= 0) return;
      await ref
          .read(notesRepositoryProvider)
          .pruneExpiredAudio(retentionDays: days);
    } on Object {
      // Never block app boot if audio pruning fails.
    }
  }

  Future<void> _syncRemindersOnLaunch() async {
    try {
      final dayRepo = ref.read(daySessionRepositoryProvider);
      final settings = await dayRepo.getReminderSettings();
      if (!settings.hasAnyActiveReminder) return;
      final today = await dayRepo.ensureToday();
      final now = ref.read(clockProvider).now();
      await ref.read(reminderNotificationServiceProvider).syncReminders(
            settings: settings,
            isTodayClosed: today.isClosed,
            now: now,
          );
    } on Object {
      // Never block app boot if reminders cannot sync.
    }
  }

  @override
  Widget build(BuildContext context) {
    final GoRouter router = ref.watch(appRouterProvider);
    final ThemeMode themeMode = ref.watch(themeModeProvider);
    final AsyncValue<bool> lockAsync = ref.watch(appLockEnabledProvider);
    if (!_handledInitialLockState && lockAsync.hasValue) {
      _handledInitialLockState = true;
      if (lockAsync.value == true) {
        _isLocked = true;
      }
    }

    return MaterialApp.router(
      title: 'Spotter',
      debugShowCheckedModeBanner: false,
      theme: SpotterTheme.light,
      darkTheme: SpotterTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      builder: (BuildContext context, Widget? child) {
        if (!_isLocked) return child ?? const SizedBox.shrink();
        final ThemeData theme = Theme.of(context);
        final ColorScheme scheme = theme.colorScheme;
        return Stack(
          children: <Widget>[
            ?child,
            Positioned.fill(
              child: Material(
                key: const Key('app_lock_overlay'),
                color: scheme.surface,
                child: SafeArea(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.lock_outline_rounded,
                            size: 40,
                            color: scheme.primary,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Spotter is locked',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Unlock with biometrics or device passcode to view your rules and journal.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 24),
                          FilledButton.icon(
                            key: const Key('unlock_spotter_button'),
                            onPressed: _isAuthenticating ? null : _unlockApp,
                            icon: const Icon(Icons.fingerprint_rounded),
                            label: const Text('Unlock Spotter'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

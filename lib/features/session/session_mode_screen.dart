import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/app_providers.dart';
import '../../core/services/coingecko_solana_service.dart';
import '../../core/services/wakelock_service.dart';
import '../../core/theme/spotter_theme.dart';
import '../../domain/models/journal_note.dart';
import '../../domain/models/rule.dart';
import '../../domain/models/trading_day.dart';
import '../../domain/models/trading_session.dart';
import '../notes/quiet_observation_card.dart';
import '../notes/voice_recorder_bar.dart';

/// Full-screen Session Mode (§5.2, §5.3, §5.5): keeps the screen awake,
/// displays active rules readable at arm's length in portrait or landscape,
/// derives the session timer from `started_at`, provides one-tap voice
/// recording, and surfaces quiet observation cards beside affected rules.
class SessionModeScreen extends ConsumerStatefulWidget {
  const SessionModeScreen({super.key});

  @override
  ConsumerState<SessionModeScreen> createState() => _SessionModeScreenState();
}

class _SessionModeScreenState extends ConsumerState<SessionModeScreen>
    with WidgetsBindingObserver {
  static const List<Offset> _pixelShiftSteps = <Offset>[
    Offset.zero,
    Offset(2, 1),
    Offset(0, 2),
    Offset(-2, 1),
  ];

  Timer? _minuteTimer;
  Timer? _chromeDimTimer;
  int _pixelShiftIndex = 0;
  bool _isChromeDimmed = false;
  bool _isEnding = false;
  late final WakelockService _wakelockService;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _wakelockService = ref.read(wakelockServiceProvider);
    unawaited(_wakelockService.enable());
    _startTimers();
  }

  void _startTimers() {
    _minuteTimer?.cancel();
    _minuteTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (!mounted) return;
      setState(() {
        _pixelShiftIndex = (_pixelShiftIndex + 1) % _pixelShiftSteps.length;
      });
      final watchlist =
          ref.read(solanaWatchlistProvider).valueOrNull ?? const <String>[];
      if (watchlist.isNotEmpty) {
        ref.invalidate(solanaMarketSnapshotsProvider);
      }
    });
    _resetChromeDimTimer();
  }

  void _resetChromeDimTimer() {
    _chromeDimTimer?.cancel();
    if (_isChromeDimmed && mounted) {
      setState(() => _isChromeDimmed = false);
    }
    _chromeDimTimer = Timer(const Duration(seconds: 30), () {
      if (mounted) {
        setState(() => _isChromeDimmed = true);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_wakelockService.enable());
      _resetChromeDimTimer();
      if (mounted) {
        setState(() {});
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _minuteTimer?.cancel();
    _chromeDimTimer?.cancel();
    unawaited(_wakelockService.disable());
    super.dispose();
  }

  Future<void> _endSession(TradingSession? session) async {
    if (_isEnding) return;
    setState(() => _isEnding = true);

    final recNotifier = ref.read(voiceRecordingControllerProvider.notifier);
    if (ref.read(voiceRecordingControllerProvider).isRecording) {
      await recNotifier.stopRecording();
    }

    String? targetDayId = session?.dayId;
    if (session != null) {
      await ref.read(daySessionRepositoryProvider).endSession(session.id);
    } else {
      final today = await ref.read(daySessionRepositoryProvider).ensureToday();
      targetDayId = today.id;
    }
    await _wakelockService.disable();

    if (mounted) {
      context.go('/close/$targetDayId');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final bool reduceMotion = MediaQuery.disableAnimationsOf(context);
    final Offset shift = reduceMotion
        ? Offset.zero
        : _pixelShiftSteps[_pixelShiftIndex];

    final TradingSession? session =
        ref.watch(activeSessionProvider).valueOrNull;
    final List<TradingRule> activeRules =
        ref.watch(activeRulesProvider).valueOrNull ?? const <TradingRule>[];

    // Resolve the TradingDay for this session's dayId (so a session running
    // past midnight still uses the focus rule of the day it started on).
    final TradingDay? sessionDay = session != null
        ? ref.watch(dayByIdProvider(session.dayId)).valueOrNull
        : ref.watch(todayProvider).valueOrNull;

    final List<JournalNote> dayNotes = sessionDay != null
        ? (ref.watch(notesForDayProvider(sessionDay.id)).valueOrNull ??
            const <JournalNote>[])
        : const <JournalNote>[];

    final List<SolanaTokenSnapshot> solanaSnapshots =
        ref.watch(solanaMarketSnapshotsProvider).valueOrNull ??
            const <SolanaTokenSnapshot>[];

    // Collect pending rule mentions by ruleId and pending early-warning signs.
    final Map<String, List<NoteRuleMention>> mentionsByRuleId =
        <String, List<NoteRuleMention>>{};
    final List<NoteSignDetection> pendingSigns = <NoteSignDetection>[];
    for (final note in dayNotes) {
      for (final mention in note.ruleMentions) {
        if (mention.isActionableInSession) {
          mentionsByRuleId
              .putIfAbsent(mention.ruleId, () => <NoteRuleMention>[])
              .add(mention);
        }
      }
      for (final sign in note.signs) {
        if (sign.isActionableInSession) {
          pendingSigns.add(sign);
        }
      }
    }

    final String? focusRuleId = sessionDay?.focusRuleId;
    TradingRule? focusRule;
    final List<TradingRule> otherRules = <TradingRule>[];
    for (final TradingRule rule in activeRules) {
      if (rule.id == focusRuleId) {
        focusRule = rule;
      } else {
        otherRules.add(rule);
      }
    }

    final DateTime now = ref.watch(clockProvider).now();
    final String elapsedLabel = session != null
        ? 'SESSION · ${session.formatElapsed(now)}'
        : 'SESSION · 0m';
    final double chromeOpacity = _isChromeDimmed ? 0.55 : 1.0;

    return Scaffold(
      backgroundColor: scheme.surface,
      body: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => _resetChromeDimTimer(),
        child: SafeArea(
          child: Transform.translate(
            offset: shift,
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final bool isLandscape =
                    constraints.maxWidth > constraints.maxHeight;
                if (isLandscape) {
                  return _LandscapeSessionLayout(
                    elapsedLabel: elapsedLabel,
                    chromeOpacity: chromeOpacity,
                    reduceMotion: reduceMotion,
                    focusRule: focusRule,
                    otherRules: otherRules,
                    dayNotes: dayNotes,
                    solanaSnapshots: solanaSnapshots,
                    mentionsByRuleId: mentionsByRuleId,
                    pendingSigns: pendingSigns,
                    onEndSession: () => _endSession(session),
                    onInteraction: _resetChromeDimTimer,
                  );
                }
                return _PortraitSessionLayout(
                  elapsedLabel: elapsedLabel,
                  chromeOpacity: chromeOpacity,
                  reduceMotion: reduceMotion,
                  focusRule: focusRule,
                  otherRules: otherRules,
                  dayNotes: dayNotes,
                  solanaSnapshots: solanaSnapshots,
                  mentionsByRuleId: mentionsByRuleId,
                  pendingSigns: pendingSigns,
                  onEndSession: () => _endSession(session),
                  onInteraction: _resetChromeDimTimer,
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _PortraitSessionLayout extends ConsumerWidget {
  const _PortraitSessionLayout({
    required this.elapsedLabel,
    required this.chromeOpacity,
    required this.reduceMotion,
    required this.focusRule,
    required this.otherRules,
    required this.dayNotes,
    required this.solanaSnapshots,
    required this.mentionsByRuleId,
    required this.pendingSigns,
    required this.onEndSession,
    required this.onInteraction,
  });

  final String elapsedLabel;
  final double chromeOpacity;
  final bool reduceMotion;
  final TradingRule? focusRule;
  final List<TradingRule> otherRules;
  final List<JournalNote> dayNotes;
  final List<SolanaTokenSnapshot> solanaSnapshots;
  final Map<String, List<NoteRuleMention>> mentionsByRuleId;
  final List<NoteSignDetection> pendingSigns;
  final VoidCallback onEndSession;
  final VoidCallback onInteraction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SpotterSessionTypography sessionType = context.sessionTypography;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AnimatedOpacity(
          opacity: chromeOpacity,
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 300),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 16, 8),
            child: Row(
              children: <Widget>[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    elapsedLabel,
                    key: const Key('session_timer_text'),
                    style: sessionType.timerText,
                  ),
                ),
                _SessionQueueStatusPill(notes: dayNotes),
                const SizedBox(width: 8),
                Semantics(
                  button: true,
                  label: 'End session',
                  child: OutlinedButton(
                    key: const Key('end_session_button'),
                    onPressed: onEndSession,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(88, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                    ),
                    child: Text(
                      'End session',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            children: <Widget>[
              if (solanaSnapshots.isNotEmpty) ...<Widget>[
                _SolanaVolatilityGuardCard(snapshots: solanaSnapshots),
                const SizedBox(height: 14),
              ],
              if (focusRule != null) ...<Widget>[
                _SessionFocusRuleCard(
                  rule: focusRule!,
                  mentions: mentionsByRuleId[focusRule!.id] ??
                      const <NoteRuleMention>[],
                ),
                if (otherRules.isNotEmpty || pendingSigns.isNotEmpty)
                  const SizedBox(height: 20),
              ],
              for (final sign in pendingSigns)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: QuietObservationCard(
                    badgeLabel: 'Sign · ${sign.sign.label}',
                    quote: sign.supportingQuote,
                    onConfirm: () {
                      ref.read(notesRepositoryProvider).setSignConfirmation(
                            signDetectionId: sign.id,
                            status: ConfirmationStatus.confirmed,
                          );
                    },
                    onDismiss: () {
                      ref.read(notesRepositoryProvider).setSignConfirmation(
                            signDetectionId: sign.id,
                            status: ConfirmationStatus.dismissed,
                          );
                    },
                  ),
                ),
              for (int i = 0; i < otherRules.length; i++) ...<Widget>[
                _SessionActiveRuleRow(
                  rule: otherRules[i],
                  mentions: mentionsByRuleId[otherRules[i].id] ??
                      const <NoteRuleMention>[],
                ),
                if (i < otherRules.length - 1)
                  Divider(color: scheme.outlineVariant, height: 1),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: VoiceRecorderBar(
            inSessionMode: true,
            dimmedOpacity: chromeOpacity,
            onInteraction: onInteraction,
          ),
        ),
      ],
    );
  }
}

class _LandscapeSessionLayout extends ConsumerWidget {
  const _LandscapeSessionLayout({
    required this.elapsedLabel,
    required this.chromeOpacity,
    required this.reduceMotion,
    required this.focusRule,
    required this.otherRules,
    required this.dayNotes,
    required this.solanaSnapshots,
    required this.mentionsByRuleId,
    required this.pendingSigns,
    required this.onEndSession,
    required this.onInteraction,
  });

  final String elapsedLabel;
  final double chromeOpacity;
  final bool reduceMotion;
  final TradingRule? focusRule;
  final List<TradingRule> otherRules;
  final List<JournalNote> dayNotes;
  final List<SolanaTokenSnapshot> solanaSnapshots;
  final Map<String, List<NoteRuleMention>> mentionsByRuleId;
  final List<NoteSignDetection> pendingSigns;
  final VoidCallback onEndSession;
  final VoidCallback onInteraction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SpotterSessionTypography sessionType = context.sessionTypography;

    final TradingRule? leftRule =
        focusRule ?? (otherRules.isNotEmpty ? otherRules.first : null);
    final List<TradingRule> rightRules = focusRule != null
        ? otherRules
        : (otherRules.length > 1
            ? otherRules.sublist(1)
            : const <TradingRule>[]);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AnimatedOpacity(
                  opacity: chromeOpacity,
                  duration: reduceMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 300),
                  child: Row(
                    children: <Widget>[
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          elapsedLabel,
                          key: const Key('session_timer_text'),
                          style: sessionType.timerText,
                        ),
                      ),
                      _SessionQueueStatusPill(notes: dayNotes),
                      const SizedBox(width: 8),
                      Semantics(
                        button: true,
                        label: 'End session',
                        child: OutlinedButton(
                          key: const Key('end_session_button'),
                          onPressed: onEndSession,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(84, 48),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                          ),
                          child: Text(
                            'End session',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        if (solanaSnapshots.isNotEmpty) ...<Widget>[
                          _SolanaVolatilityGuardCard(
                            snapshots: solanaSnapshots,
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (leftRule != null)
                          focusRule != null
                              ? _SessionFocusRuleCard(
                                  rule: leftRule,
                                  mentions: mentionsByRuleId[leftRule.id] ??
                                      const <NoteRuleMention>[],
                                )
                              : _SessionActiveRuleRow(
                                  rule: leftRule,
                                  mentions: mentionsByRuleId[leftRule.id] ??
                                      const <NoteRuleMention>[],
                                ),
                        for (final sign in pendingSigns)
                          QuietObservationCard(
                            badgeLabel: 'Sign · ${sign.sign.label}',
                            quote: sign.supportingQuote,
                            onConfirm: () {
                              ref
                                  .read(notesRepositoryProvider)
                                  .setSignConfirmation(
                                    signDetectionId: sign.id,
                                    status: ConfirmationStatus.confirmed,
                                  );
                            },
                            onDismiss: () {
                              ref
                                  .read(notesRepositoryProvider)
                                  .setSignConfirmation(
                                    signDetectionId: sign.id,
                                    status: ConfirmationStatus.dismissed,
                                  );
                            },
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                VoiceRecorderBar(
                  inSessionMode: true,
                  dimmedOpacity: chromeOpacity,
                  onInteraction: onInteraction,
                ),
              ],
            ),
          ),
          if (rightRules.isNotEmpty) ...<Widget>[
            const SizedBox(width: 20),
            VerticalDivider(color: scheme.outlineVariant, width: 1),
            const SizedBox(width: 20),
            Expanded(
              flex: 6,
              child: ListView(
                children: <Widget>[
                  for (int i = 0; i < rightRules.length; i++) ...<Widget>[
                    _SessionActiveRuleRow(
                      rule: rightRules[i],
                      mentions: mentionsByRuleId[rightRules[i].id] ??
                          const <NoteRuleMention>[],
                    ),
                    if (i < rightRules.length - 1)
                      Divider(color: scheme.outlineVariant, height: 1),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SessionQueueStatusPill extends ConsumerWidget {
  const _SessionQueueStatusPill({required this.notes});

  final List<JournalNote> notes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sem = context.spotterColors;

    final processingCount = notes
        .where((n) => n.processingState == NoteProcessingState.processing)
        .length;
    final waitingCount = notes
        .where((n) => n.processingState == NoteProcessingState.waitingToUpload)
        .length;
    final failedNotes = notes
        .where((n) => n.processingState == NoteProcessingState.failed)
        .toList();

    if (processingCount > 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: sem.keptContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          'Processing note…',
          style: theme.textTheme.labelSmall?.copyWith(
            color: sem.keptForeground,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    if (failedNotes.isNotEmpty) {
      return InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () {
          for (final n in failedNotes) {
            ref.read(noteQueueProcessorProvider).retryNote(n.id);
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: sem.signContainer,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            'Note failed · Tap to retry',
            style: theme.textTheme.labelSmall?.copyWith(
              color: sem.signForeground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }

    if (waitingCount > 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: sem.signContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          '$waitingCount queued offline',
          style: theme.textTheme.labelSmall?.copyWith(
            color: sem.signForeground,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }
}

class _SessionFocusRuleCard extends ConsumerWidget {
  const _SessionFocusRuleCard({
    required this.rule,
    required this.mentions,
  });

  final TradingRule rule;
  final List<NoteRuleMention> mentions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SpotterSemanticColors semantic = context.spotterColors;
    final SpotterSessionTypography sessionType = context.sessionTypography;

    return Container(
      key: Key('session_focus_card_${rule.id}'),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.65),
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: semantic.keptContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'TODAY’S FOCUS',
              style: theme.textTheme.labelSmall?.copyWith(
                color: semantic.keptForeground,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            rule.text,
            style: sessionType.focusRuleTitle,
          ),
          if (rule.reason != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              rule.reason!,
              style: sessionType.ruleReason,
            ),
          ],
          for (final mention in mentions)
            QuietObservationCard(
              isBrokenRule: mention.status == RuleMentionStatus.broken,
              badgeLabel: mention.status == RuleMentionStatus.broken
                  ? 'Rule broken'
                  : 'Rule at risk',
              quote: mention.supportingQuote,
              onConfirm: () {
                ref.read(notesRepositoryProvider).setRuleMentionConfirmation(
                      mentionId: mention.id,
                      status: ConfirmationStatus.confirmed,
                    );
              },
              onDismiss: () {
                ref.read(notesRepositoryProvider).setRuleMentionConfirmation(
                      mentionId: mention.id,
                      status: ConfirmationStatus.dismissed,
                    );
              },
            ),
        ],
      ),
    );
  }
}

class _SessionActiveRuleRow extends ConsumerWidget {
  const _SessionActiveRuleRow({
    required this.rule,
    required this.mentions,
  });

  final TradingRule rule;
  final List<NoteRuleMention> mentions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SpotterSessionTypography sessionType = context.sessionTypography;

    return Padding(
      key: Key('session_rule_row_${rule.id}'),
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            rule.text,
            style: sessionType.activeRuleTitle,
          ),
          if (rule.reason != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(
              rule.reason!,
              style: sessionType.ruleReason,
            ),
          ],
          for (final mention in mentions)
            QuietObservationCard(
              isBrokenRule: mention.status == RuleMentionStatus.broken,
              badgeLabel: mention.status == RuleMentionStatus.broken
                  ? 'Rule broken'
                  : 'Rule at risk',
              quote: mention.supportingQuote,
              onConfirm: () {
                ref.read(notesRepositoryProvider).setRuleMentionConfirmation(
                      mentionId: mention.id,
                      status: ConfirmationStatus.confirmed,
                    );
              },
              onDismiss: () {
                ref.read(notesRepositoryProvider).setRuleMentionConfirmation(
                      mentionId: mention.id,
                      status: ConfirmationStatus.dismissed,
                    );
              },
            ),
        ],
      ),
    );
  }
}

class _SolanaVolatilityGuardCard extends StatelessWidget {
  const _SolanaVolatilityGuardCard({required this.snapshots});

  final List<SolanaTokenSnapshot> snapshots;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SpotterSemanticColors sem = context.spotterColors;

    final SolanaTokenSnapshot lead = snapshots.first;
    final bool isAlert = lead.regime.isAlert;

    return Container(
      key: const Key('solana_volatility_guard_card'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isAlert ? sem.signContainer : scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isAlert
              ? sem.signForeground.withValues(alpha: 0.65)
              : scheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                isAlert
                    ? Icons.warning_amber_rounded
                    : Icons.show_chart_rounded,
                size: 16,
                color: isAlert ? sem.signForeground : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  lead.calmGuidance,
                  key: const Key('solana_volatility_guidance_text'),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: isAlert ? sem.signForeground : scheme.onSurface,
                    fontWeight: isAlert ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              for (final snap in snapshots)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surface.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Text(
                    '${snap.symbol} ${snap.formattedPrice} · ${snap.signedMoveLabel}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
              Text(
                'Powered by CoinGecko',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                  fontSize: 10,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

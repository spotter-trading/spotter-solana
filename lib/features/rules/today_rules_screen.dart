import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/app_providers.dart';
import '../../core/services/coingecko_solana_service.dart';
import '../../core/theme/spotter_theme.dart';
import '../../domain/models/journal_note.dart';
import '../../domain/models/rule.dart';
import '../../domain/models/trading_day.dart';
import '../../domain/models/trading_session.dart';
import '../../domain/services/patterns_calculator.dart';
import '../notes/note_card.dart';
import '../notes/voice_recorder_bar.dart';
import '../patterns/patterns_screen.dart';
import '../timeline/timeline_screen.dart';
import 'rule_editor_sheet.dart';

/// Main screen opened before the session: shows today's date, active rules,
/// one-tap focus rule selection, paused rules, first-run inspiration,
/// one-tap voice notes, the primary "Start session" / "Close day" actions,
/// and top-level navigation to Timeline and Patterns.
class TodayRulesScreen extends ConsumerStatefulWidget {
  const TodayRulesScreen({super.key});

  @override
  ConsumerState<TodayRulesScreen> createState() => _TodayRulesScreenState();
}

class _TodayRulesScreenState extends ConsumerState<TodayRulesScreen> {
  bool _isReordering = false;
  int _selectedTab = 0;

  static const List<String> _weekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> _months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _formatDateHeader(DateTime date) {
    final String weekday = _weekdays[date.weekday - 1];
    final String month = _months[date.month - 1];
    return '$weekday, $month ${date.day}';
  }

  Future<void> _startOrResumeSession() async {
    await ref.read(daySessionRepositoryProvider).startSession();
    if (mounted) {
      context.go('/session');
    }
  }

  Future<void> _openDailyClose(TradingDay? today) async {
    final TradingDay targetDay =
        today ?? await ref.read(daySessionRepositoryProvider).ensureToday();
    if (mounted) {
      await context.push('/close/${targetDay.id}');
    }
  }

  String _appBarTitle(DateTime now) {
    switch (_selectedTab) {
      case 1:
        return 'Timeline';
      case 2:
        return 'Patterns';
      default:
        return _formatDateHeader(now);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DateTime now = ref.watch(clockProvider).now();

    final AsyncValue<List<TradingRule>> allRulesAsync =
        ref.watch(allRulesProvider);
    final List<TradingRule> activeRules =
        ref.watch(activeRulesProvider).valueOrNull ?? const <TradingRule>[];
    final List<TradingRule> pausedRules =
        ref.watch(pausedRulesProvider).valueOrNull ?? const <TradingRule>[];
    final TradingDay? today = ref.watch(todayProvider).valueOrNull;
    final TradingSession? activeSession =
        ref.watch(activeSessionProvider).valueOrNull;
    final bool noticeDismissed =
        ref.watch(sevenRulesNoticeDismissedProvider).valueOrNull ?? false;
    final PatternsReport? patternsReport =
        ref.watch(patternsReportProvider).valueOrNull;
    final String? preSessionBriefing = patternsReport != null
        ? PatternsCalculator.buildPreSessionBriefing(
            report: patternsReport,
            focusRuleId: today?.focusRuleId,
          )
        : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(_appBarTitle(now)),
        actions: <Widget>[
          if (_isReordering)
            TextButton(
              key: const Key('done_reordering_button'),
              onPressed: () => setState(() => _isReordering = false),
              style: TextButton.styleFrom(
                minimumSize: const Size(64, 48),
              ),
              child: const Text('Done'),
            )
          else ...<Widget>[
            if (_selectedTab == 0) ...<Widget>[
              Semantics(
                button: true,
                label: 'Add rule',
                child: IconButton(
                  key: const Key('add_rule_appbar_button'),
                  tooltip: 'Add rule',
                  onPressed: () => RuleEditorSheet.show(context),
                  icon: const Icon(Icons.add_rounded),
                ),
              ),
              PopupMenuButton<String>(
                key: const Key('today_more_menu_button'),
                tooltip: 'More rule options',
                icon: const Icon(Icons.more_horiz_rounded),
                onSelected: (String value) {
                  if (value == 'reorder') {
                    setState(() => _isReordering = true);
                  } else if (value == 'archived') {
                    context.push('/archived');
                  }
                },
                itemBuilder: (BuildContext menuContext) =>
                    <PopupMenuEntry<String>>[
                  if (activeRules.length >= 2)
                    const PopupMenuItem<String>(
                      key: Key('reorder_rules_menu_item'),
                      value: 'reorder',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.swap_vert_rounded),
                        title: Text('Reorder rules'),
                      ),
                    ),
                  const PopupMenuItem<String>(
                    key: Key('archived_rules_menu_item'),
                    value: 'archived',
                    child: ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.archive_outlined),
                      title: Text('Archived rules'),
                    ),
                  ),
                ],
              ),
            ],
            Semantics(
              button: true,
              label: 'Settings and privacy',
              child: IconButton(
                key: const Key('settings_appbar_button'),
                tooltip: 'Settings & privacy',
                onPressed: () => context.push('/settings'),
                icon: const Icon(Icons.settings_outlined),
              ),
            ),
          ],
          const SizedBox(width: 4),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: scheme.outlineVariant, height: 1),
        ),
      ),
      body: allRulesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object err, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Unable to load rules.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ),
        data: (List<TradingRule> allRules) {
          if (allRules.isEmpty) {
            return const _FirstRunView();
          }

          if (_isReordering) {
            return _ReorderRulesView(
              activeRules: activeRules,
              onReorderItem: (int oldIndex, int newIndex) {
                final List<TradingRule> copy =
                    List<TradingRule>.of(activeRules);
                final TradingRule moved = copy.removeAt(oldIndex);
                copy.insert(newIndex, moved);
                ref.read(rulesRepositoryProvider).reorderRules(
                      copy.map((TradingRule r) => r.id).toList(growable: false),
                    );
              },
            );
          }

          if (_selectedTab == 1) {
            return const TimelineBody();
          }
          if (_selectedTab == 2) {
            return const PatternsBody();
          }

          return _RulesListBody(
            activeRules: activeRules,
            pausedRules: pausedRules,
            today: today,
            showSevenRulesNotice: activeRules.length > 7 && !noticeDismissed,
          );
        },
      ),
      bottomNavigationBar: activeRules.isEmpty || _isReordering
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (_selectedTab == 0)
                  Container(
                    decoration: BoxDecoration(
                      color: scheme.surface,
                      border: Border(
                        top: BorderSide(color: scheme.outlineVariant),
                      ),
                    ),
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (preSessionBriefing != null) ...<Widget>[
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Row(
                              children: <Widget>[
                                Icon(
                                  Icons.insights_rounded,
                                  size: 15,
                                  color: scheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    preSessionBriefing,
                                    key: const Key('pre_session_briefing_text'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelMedium?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const VoiceRecorderBar(inSessionMode: false),
                        const SizedBox(height: 10),
                        Row(
                          children: <Widget>[
                            Expanded(
                              flex: 3,
                              child: FilledButton.icon(
                                key: const Key('start_session_button'),
                                onPressed: _startOrResumeSession,
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 52),
                                ),
                                icon: const Icon(Icons.visibility_outlined),
                                label: Text(
                                  activeSession != null
                                      ? 'Resume session'
                                      : 'Start session',
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: OutlinedButton.icon(
                                key: const Key('open_daily_close_button'),
                                onPressed: () => _openDailyClose(today),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 52),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                                icon: Icon(
                                  today?.isClosed == true
                                      ? Icons.check_circle_rounded
                                      : Icons.task_alt_rounded,
                                  size: 18,
                                  color: today?.isClosed == true
                                      ? scheme.primary
                                      : null,
                                ),
                                label: Text(
                                  today?.isClosed == true
                                      ? 'Closed'
                                      : 'Close day',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                NavigationBar(
                  key: const Key('main_bottom_navigation_bar'),
                  selectedIndex: _selectedTab,
                  onDestinationSelected: (int nextIndex) {
                    setState(() => _selectedTab = nextIndex);
                  },
                  destinations: const <NavigationDestination>[
                    NavigationDestination(
                      key: Key('nav_today_tab'),
                      icon: Icon(Icons.rule_rounded),
                      selectedIcon: Icon(Icons.rule_rounded),
                      label: 'Today',
                    ),
                    NavigationDestination(
                      key: Key('nav_timeline_tab'),
                      icon: Icon(Icons.history_rounded),
                      selectedIcon: Icon(Icons.history_rounded),
                      label: 'Timeline',
                    ),
                    NavigationDestination(
                      key: Key('nav_patterns_tab'),
                      icon: Icon(Icons.insights_rounded),
                      selectedIcon: Icon(Icons.insights_rounded),
                      label: 'Patterns',
                    ),
                  ],
                ),
              ],
            ),
    );
  }
}

/// First-run experience (§5.1): write your first rules, with tappable example
/// sentences as inspiration that open pre-filled in the editor.
class _FirstRunView extends StatelessWidget {
  const _FirstRunView();

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 36),
      children: <Widget>[
        Text(
          'Write your first rules',
          style: theme.textTheme.displaySmall,
        ),
        const SizedBox(height: 10),
        Text(
          'Put your trading rules in your own words so they sit in front of you while you trade. Tap an example below to edit and make it yours, or write from scratch.',
          style: theme.textTheme.bodyLarge?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const Key('first_run_write_rule_button'),
            onPressed: () => RuleEditorSheet.show(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Write a rule from scratch'),
          ),
        ),
        const SizedBox(height: 32),
        Text(
          'EXAMPLES TO ADAPT',
          style: theme.textTheme.labelSmall?.copyWith(
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 12),
        for (int i = 0; i < kStarterRuleInspirations.length; i++) ...<Widget>[
          _InspirationRuleCard(
            key: Key('inspiration_card_$i'),
            inspiration: kStarterRuleInspirations[i],
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _InspirationRuleCard extends StatelessWidget {
  const _InspirationRuleCard({
    super.key,
    required this.inspiration,
  });

  final StarterRuleInspiration inspiration;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => RuleEditorSheet.show(
          context,
          initialText: inspiration.text,
          initialReason: inspiration.reason,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      inspiration.text,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      inspiration.reason,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                Icons.north_west_rounded,
                size: 18,
                color: scheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReorderRulesView extends StatelessWidget {
  const _ReorderRulesView({
    required this.activeRules,
    required this.onReorderItem,
  });

  final List<TradingRule> activeRules;
  final void Function(int oldIndex, int newIndex) onReorderItem;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          color: scheme.surfaceContainer,
          child: Text(
            'Drag the handles to change the order your rules appear.',
            style: theme.textTheme.bodySmall,
          ),
        ),
        Divider(color: scheme.outlineVariant, height: 1),
        Expanded(
          child: ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            itemCount: activeRules.length,
            onReorderItem: onReorderItem,
            itemBuilder: (BuildContext context, int index) {
              final TradingRule rule = activeRules[index];
              return Padding(
                key: ValueKey<String>(rule.id),
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    title: Text(
                      rule.text,
                      style: theme.textTheme.titleMedium,
                    ),
                    subtitle: rule.reason == null
                        ? null
                        : Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              rule.reason!,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                    trailing: ReorderableDragStartListener(
                      index: index,
                      child: const Padding(
                        padding: EdgeInsets.all(8),
                        child: Icon(Icons.drag_handle_rounded),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _RulesListBody extends ConsumerWidget {
  const _RulesListBody({
    required this.activeRules,
    required this.pausedRules,
    required this.today,
    required this.showSevenRulesNotice,
  });

  final List<TradingRule> activeRules;
  final List<TradingRule> pausedRules;
  final TradingDay? today;
  final bool showSevenRulesNotice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final String? focusRuleId = today?.focusRuleId;
    final bool hasSeenPrivacy =
        ref.watch(hasSeenPrivacyNoticeProvider).valueOrNull ?? true;
    final List<JournalNote> todayNotes = today != null
        ? (ref.watch(notesForDayProvider(today!.id)).valueOrNull ??
            const <JournalNote>[])
        : const <JournalNote>[];
    final List<SolanaTokenSnapshot> solanaSnapshots =
        ref.watch(solanaMarketSnapshotsProvider).valueOrNull ??
            const <SolanaTokenSnapshot>[];

    TradingRule? focusRule;
    final List<TradingRule> otherActiveRules = <TradingRule>[];
    for (final TradingRule rule in activeRules) {
      if (rule.id == focusRuleId) {
        focusRule = rule;
      } else {
        otherActiveRules.add(rule);
      }
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: <Widget>[
        // Calm CoinGecko Solana Volatility Guard strip on Home
        if (solanaSnapshots.isNotEmpty) ...<Widget>[
          _SolanaVolatilityHomeCard(
            snapshots: solanaSnapshots,
            onConfigure: () => context.push('/settings'),
          ),
          const SizedBox(height: 16),
        ],

        // One-time gentle notice when > 7 active rules (§5.1)
        if (showSevenRulesNotice) ...<Widget>[
          _SevenRulesGentleNotice(
            onDismiss: () {
              ref.read(rulesRepositoryProvider).dismissSevenRulesNotice();
            },
          ),
          const SizedBox(height: 16),
        ],

        if (activeRules.isEmpty) ...<Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'No active rules',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Resume a paused rule below or add a new rule to start a session.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () => RuleEditorSheet.show(context),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add a rule'),
                  ),
                ],
              ),
            ),
          ),
        ] else ...<Widget>[
          // Pinned Today's Focus card if one is selected
          if (focusRule != null) ...<Widget>[
            _TodayFocusCard(
              rule: focusRule,
              onEdit: () => RuleEditorSheet.show(
                context,
                existingRule: focusRule,
              ),
              onClearFocus: today == null
                  ? null
                  : () {
                      ref.read(daySessionRepositoryProvider).setFocusRule(
                            dayId: today!.id,
                            ruleId: null,
                          );
                    },
            ),
            const SizedBox(height: 24),
          ] else ...<Widget>[
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Pick one rule as today’s focus so it stands out during your session.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],

          if (otherActiveRules.isNotEmpty) ...<Widget>[
            Text(
              focusRule != null ? 'ACTIVE RULES' : 'YOUR RULES',
              style: theme.textTheme.labelSmall?.copyWith(
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 10),
            for (int i = 0; i < otherActiveRules.length; i++) ...<Widget>[
              _ActiveRuleCard(
                rule: otherActiveRules[i],
                onEdit: () => RuleEditorSheet.show(
                  context,
                  existingRule: otherActiveRules[i],
                ),
                onSelectFocus: today == null
                    ? null
                    : () {
                        ref.read(daySessionRepositoryProvider).setFocusRule(
                              dayId: today!.id,
                              ruleId: otherActiveRules[i].id,
                            );
                      },
              ),
              if (i < otherActiveRules.length - 1) const SizedBox(height: 10),
            ],
          ],
        ],

        if (!hasSeenPrivacy && activeRules.isNotEmpty) ...<Widget>[
          const SizedBox(height: 20),
          Container(
            key: const Key('first_recording_privacy_notice'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Icon(
                  Icons.lock_outline_rounded,
                  size: 16,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'When you record, your audio and active rules are sent to Google\'s Gemini service to be transcribed and interpreted. Everything else stays on this phone.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton(
                  key: const Key('acknowledge_privacy_notice_button'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(48, 32),
                  ),
                  onPressed: () {
                    ref.read(notesRepositoryProvider).markPrivacyNoticeSeen();
                  },
                  child: const Text('Got it'),
                ),
              ],
            ),
          ),
        ],

        // Today's Notes section (§5.3, §5.4)
        if (todayNotes.isNotEmpty) ...<Widget>[
          const SizedBox(height: 28),
          Text(
            'TODAY’S NOTES (${todayNotes.length})',
            style: theme.textTheme.labelSmall?.copyWith(
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 10),
          for (final note in todayNotes) JournalNoteCard(note: note),
        ],

        // Paused rules section (collapsed by default per user's specification)
        if (pausedRules.isNotEmpty) ...<Widget>[
          const SizedBox(height: 28),
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Theme(
              data: theme.copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                key: const Key('paused_rules_tile'),
                tilePadding: const EdgeInsets.symmetric(horizontal: 16),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                title: Text(
                  'Paused (${pausedRules.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                children: <Widget>[
                  for (int i = 0; i < pausedRules.length; i++) ...<Widget>[
                    const Divider(height: 16),
                    _PausedRuleRow(rule: pausedRules[i]),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SevenRulesGentleNotice extends StatelessWidget {
  const _SevenRulesGentleNotice({required this.onDismiss});

  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Container(
      key: const Key('seven_rules_gentle_notice'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Fewer rules work better in the moment. Most traders find five to seven active rules easiest to keep in view while trading.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const Key('dismiss_seven_rules_notice_button'),
              onPressed: onDismiss,
              style: TextButton.styleFrom(
                minimumSize: const Size(64, 48),
              ),
              child: const Text('Got it'),
            ),
          ),
        ],
      ),
    );
  }
}

class _TodayFocusCard extends StatelessWidget {
  const _TodayFocusCard({
    required this.rule,
    required this.onEdit,
    required this.onClearFocus,
  });

  final TradingRule rule;
  final VoidCallback onEdit;
  final VoidCallback? onClearFocus;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SpotterSemanticColors semantic = context.spotterColors;
    final SpotterSessionTypography sessionType = context.sessionTypography;

    return Container(
      key: Key('today_focus_card_${rule.id}'),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: scheme.primary.withValues(alpha: 0.65),
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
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
                  const Spacer(),
                  if (onClearFocus != null)
                    Semantics(
                      button: true,
                      label: 'Clear today’s focus rule',
                      child: TextButton(
                        key: const Key('clear_focus_button'),
                        onPressed: onClearFocus,
                        style: TextButton.styleFrom(
                          minimumSize: const Size(64, 48),
                          foregroundColor: scheme.onSurfaceVariant,
                        ),
                        child: const Text('Change'),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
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
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveRuleCard extends StatelessWidget {
  const _ActiveRuleCard({
    required this.rule,
    required this.onEdit,
    required this.onSelectFocus,
  });

  final TradingRule rule;
  final VoidCallback onEdit;
  final VoidCallback? onSelectFocus;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Card(
      key: Key('active_rule_card_${rule.id}'),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                rule.text,
                style: theme.textTheme.headlineMedium,
              ),
              if (rule.reason != null) ...<Widget>[
                const SizedBox(height: 6),
                Text(
                  rule.reason!,
                  style: theme.textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: Semantics(
                  button: true,
                  label: 'Set as today’s focus rule: ${rule.text}',
                  child: TextButton.icon(
                    key: Key('focus_rule_button_${rule.id}'),
                    onPressed: onSelectFocus,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(88, 48),
                      foregroundColor: scheme.primary,
                    ),
                    icon: const Icon(Icons.center_focus_strong_outlined, size: 18),
                    label: const Text('Focus today'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PausedRuleRow extends ConsumerWidget {
  const _PausedRuleRow({required this.rule});

  final TradingRule rule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => RuleEditorSheet.show(context, existingRule: rule),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  rule.text,
                  style: theme.textTheme.bodyLarge,
                ),
                if (rule.reason != null) ...<Widget>[
                  const SizedBox(height: 2),
                  Text(
                    rule.reason!,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            key: Key('resume_rule_button_${rule.id}'),
            onPressed: () {
              ref.read(rulesRepositoryProvider).setRuleStatus(
                    id: rule.id,
                    status: RuleStatus.active,
                  );
            },
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(76, 48),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            child: const Text('Resume'),
          ),
        ],
      ),
    );
  }
}

class _SolanaVolatilityHomeCard extends StatelessWidget {
  const _SolanaVolatilityHomeCard({
    required this.snapshots,
    required this.onConfigure,
  });

  final List<SolanaTokenSnapshot> snapshots;
  final VoidCallback onConfigure;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SpotterSemanticColors sem = context.spotterColors;

    final SolanaTokenSnapshot lead = snapshots.first;
    final bool isAlert = lead.regime.isAlert;
    final Color accentColor =
        isAlert ? sem.signForeground : scheme.primary;

    return Container(
      key: const Key('home_solana_volatility_guard_card'),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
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
                    : Icons.shield_outlined,
                size: 15,
                color: accentColor,
              ),
              const SizedBox(width: 6),
              Text(
                'SOLANA VOLATILITY GUARD',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: accentColor,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                'Powered by CoinGecko',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                  fontSize: 10,
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                key: const Key('home_solana_guard_settings_button'),
                onTap: onConfigure,
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.tune_rounded,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            lead.calmGuidance,
            style: theme.textTheme.bodySmall?.copyWith(
              color: isAlert ? sem.signForeground : scheme.onSurface,
              fontWeight: isAlert ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: <Widget>[
              for (final SolanaTokenSnapshot snap in snapshots)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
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
            ],
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/spotter_theme.dart';
import '../../domain/models/journal_note.dart';
import '../../domain/models/rule.dart';
import '../../domain/models/trading_day.dart';
import '../notes/note_card.dart';
import '../notes/voice_recorder_bar.dart';

/// Daily Close screen (§4, §5.5):
/// - Every active rule with its proposed status (`Kept`, `Broken`, `Didn't come up`)
///   and the verbatim quote behind it, changeable with one tap.
/// - Works even when a day has zero notes ("A day with no notes can still be closed by hand").
/// - Supports recording a closing voice note (`NoteMoment.close`).
/// - Ends with choosing tomorrow's focus rule.
/// - Supports reopening and amending a past day without rewriting snapshotted rule text.
class DailyCloseScreen extends ConsumerStatefulWidget {
  const DailyCloseScreen({
    super.key,
    required this.dayId,
  });

  final String dayId;

  @override
  ConsumerState<DailyCloseScreen> createState() => _DailyCloseScreenState();
}

class _DailyCloseScreenState extends ConsumerState<DailyCloseScreen> {
  final Map<String, DayRuleOutcome> _userOverrides = <String, DayRuleOutcome>{};
  String? _selectedTomorrowFocusRuleId;
  bool _initializedTomorrowFocus = false;
  bool _isSaving = false;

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

  String _formatDateKey(String dateKey) {
    final List<String> parts = dateKey.split('-');
    if (parts.length != 3) return dateKey;
    final int? y = int.tryParse(parts[0]);
    final int? m = int.tryParse(parts[1]);
    final int? d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return dateKey;
    final DateTime dt = DateTime(y, m, d);
    final String weekday = _weekdays[dt.weekday - 1];
    final String month = _months[dt.month - 1];
    return '$weekday, $month ${dt.day}';
  }

  Future<void> _submitClose({
    required List<ProposedDayRuleOutcome> effectiveOutcomes,
    required TradingDay? day,
  }) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      final dayRepo = ref.read(daySessionRepositoryProvider);
      await dayRepo.closeDay(
        dayId: widget.dayId,
        ruleOutcomes: effectiveOutcomes,
        tomorrowFocusRuleId: _selectedTomorrowFocusRuleId,
      );

      // Update post-session reminder schedule using today's actual closed state
      // so amending a past day never suppresses today's close reminder.
      final settings = await dayRepo.getReminderSettings();
      final today = await dayRepo.ensureToday();
      final now = ref.read(clockProvider).now();
      await ref.read(reminderNotificationServiceProvider).syncReminders(
            settings: settings,
            isTodayClosed: today.isClosed,
            now: now,
          );

      if (mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/');
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SpotterSemanticColors spotter = context.spotterColors;

    final TradingDay? day = ref.watch(dayByIdProvider(widget.dayId)).valueOrNull;
    final List<TradingRule> activeRules =
        ref.watch(activeRulesProvider).valueOrNull ?? const <TradingRule>[];
    final List<DayRuleResult> savedResults =
        ref.watch(ruleResultsForDayProvider(widget.dayId)).valueOrNull ??
            const <DayRuleResult>[];
    final List<JournalNote> dayNotes =
        ref.watch(notesForDayProvider(widget.dayId)).valueOrNull ??
            const <JournalNote>[];

    if (!_initializedTomorrowFocus &&
        (day != null || activeRules.isNotEmpty)) {
      _initializedTomorrowFocus = true;
      final String? currentFocus = day?.focusRuleId;
      if (currentFocus != null &&
          activeRules.any((TradingRule r) => r.id == currentFocus)) {
        _selectedTomorrowFocusRuleId = currentFocus;
      } else if (activeRules.isNotEmpty) {
        _selectedTomorrowFocusRuleId = activeRules.first.id;
      }
    }

    final List<ProposedDayRuleOutcome> baseProposed =
        buildProposedDayRuleOutcomes(
      activeRules: activeRules,
      existingResults: savedResults,
      dayNotes: dayNotes,
    );

    final List<ProposedDayRuleOutcome> effectiveOutcomes = baseProposed
        .map(
          (ProposedDayRuleOutcome item) => item.copyWith(
            outcome: _userOverrides[item.ruleId] ?? item.outcome,
          ),
        )
        .toList(growable: false);

    final int brokenCount = effectiveOutcomes
        .where((ProposedDayRuleOutcome o) => o.outcome == DayRuleOutcome.broken)
        .length;
    final bool isCleanPreview = brokenCount == 0;

    final List<JournalNote> closeNotes = dayNotes
        .where((JournalNote n) => n.moment == NoteMoment.close)
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const Key('daily_close_back_button'),
          tooltip: 'Back',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
          icon: const Icon(Icons.close_rounded),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('Daily close'),
            if (day != null)
              Text(
                _formatDateKey(day.dateKey),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: scheme.outlineVariant, height: 1),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: <Widget>[
          // Calm outcome summary banner
          Container(
            key: const Key('daily_close_outcome_preview'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: isCleanPreview
                  ? scheme.primaryContainer
                  : spotter.brokenContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isCleanPreview
                    ? scheme.primary.withValues(alpha: 0.5)
                    : spotter.brokenForeground.withValues(alpha: 0.5),
              ),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  isCleanPreview
                      ? Icons.check_circle_outline_rounded
                      : Icons.info_outline_rounded,
                  size: 20,
                  color: isCleanPreview
                      ? scheme.onPrimaryContainer
                      : spotter.brokenForeground,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    isCleanPreview
                        ? 'Clean day — no rules marked broken'
                        : '$brokenCount ${brokenCount == 1 ? 'rule' : 'rules'} marked broken today',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: isCleanPreview
                          ? scheme.onPrimaryContainer
                          : spotter.brokenForeground,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'HOW YOUR RULES HELD UP',
            style: theme.textTheme.labelMedium?.copyWith(
              letterSpacing: 1.0,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Confirm or change each rule with one tap.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 14),
          if (effectiveOutcomes.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Text(
                'No active rules for this day.',
                style: theme.textTheme.bodyMedium,
              ),
            )
          else
            ...effectiveOutcomes.map(
              (ProposedDayRuleOutcome item) => Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: _DailyCloseRuleCard(
                  item: item,
                  onSelectOutcome: (DayRuleOutcome nextOutcome) {
                    setState(() {
                      _userOverrides[item.ruleId] = nextOutcome;
                    });
                  },
                ),
              ),
            ),
          const SizedBox(height: 14),
          Text(
            'CLOSING REFLECTION (OPTIONAL)',
            style: theme.textTheme.labelMedium?.copyWith(
              letterSpacing: 1.0,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          VoiceRecorderBar(
            inSessionMode: false,
            overrideDayId: widget.dayId,
            overrideMoment: NoteMoment.close,
            micButtonLabel: 'Record closing note',
          ),
          if (closeNotes.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            ...closeNotes.map(
              (JournalNote note) => JournalNoteCard(note: note),
            ),
          ],
          if (activeRules.isNotEmpty) ...<Widget>[
            const SizedBox(height: 24),
            Text(
              'TOMORROW\'S FOCUS RULE',
              style: theme.textTheme.labelMedium?.copyWith(
                letterSpacing: 1.0,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Pick one rule to keep at the top tomorrow.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            ...activeRules.map((TradingRule rule) {
              final bool isSelected = _selectedTomorrowFocusRuleId == rule.id;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Semantics(
                  button: true,
                  selected: isSelected,
                  label: 'Set tomorrow focus rule: ${rule.text}',
                  child: InkWell(
                    key: Key('tomorrow_focus_option_${rule.id}'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      setState(() {
                        _selectedTomorrowFocusRuleId =
                            isSelected ? null : rule.id;
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? scheme.surfaceContainerHigh
                            : scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color:
                              isSelected ? scheme.primary : scheme.outlineVariant,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            isSelected
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            size: 20,
                            color: isSelected
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              rule.text,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: isSelected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ],
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(
            top: BorderSide(color: scheme.outlineVariant),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: SafeArea(
          top: false,
          child: FilledButton.icon(
            key: const Key('confirm_close_day_button'),
            onPressed: _isSaving
                ? null
                : () => _submitClose(
                      effectiveOutcomes: effectiveOutcomes,
                      day: day,
                    ),
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 54),
            ),
            icon: const Icon(Icons.check_rounded),
            label: Text(
              day?.isClosed == true ? 'Save amended day' : 'Close day',
            ),
          ),
        ),
      ),
    );
  }
}

class _DailyCloseRuleCard extends StatelessWidget {
  const _DailyCloseRuleCard({
    required this.item,
    required this.onSelectOutcome,
  });

  final ProposedDayRuleOutcome item;
  final ValueChanged<DayRuleOutcome> onSelectOutcome;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SpotterSemanticColors spotter = context.spotterColors;

    Color borderColor = scheme.outlineVariant;
    if (item.outcome == DayRuleOutcome.kept) {
      borderColor = scheme.primary.withValues(alpha: 0.7);
    } else if (item.outcome == DayRuleOutcome.broken) {
      borderColor = spotter.brokenForeground.withValues(alpha: 0.75);
    }

    return Container(
      key: Key('daily_close_rule_card_${item.ruleId}'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            item.ruleTextSnapshot,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          if (item.ruleReasonSnapshot != null &&
              item.ruleReasonSnapshot!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              item.ruleReasonSnapshot!,
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (item.supportingQuote != null &&
              item.supportingQuote!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    Icons.format_quote_rounded,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '"${item.supportingQuote}"',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontStyle: FontStyle.italic,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: _OutcomeOptionChip(
                  buttonKey: Key('close_rule_kept_${item.ruleId}'),
                  label: DayRuleOutcome.kept.label,
                  isSelected: item.outcome == DayRuleOutcome.kept,
                  selectedBackground: scheme.primaryContainer,
                  selectedForeground: scheme.onPrimaryContainer,
                  selectedBorder: scheme.primary,
                  onTap: () => onSelectOutcome(DayRuleOutcome.kept),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _OutcomeOptionChip(
                  buttonKey: Key('close_rule_broken_${item.ruleId}'),
                  label: DayRuleOutcome.broken.label,
                  isSelected: item.outcome == DayRuleOutcome.broken,
                  selectedBackground: spotter.brokenContainer,
                  selectedForeground: spotter.brokenForeground,
                  selectedBorder: spotter.brokenForeground,
                  onTap: () => onSelectOutcome(DayRuleOutcome.broken),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _OutcomeOptionChip(
                  buttonKey: Key('close_rule_did_not_come_up_${item.ruleId}'),
                  label: DayRuleOutcome.didNotComeUp.label,
                  isSelected: item.outcome == DayRuleOutcome.didNotComeUp,
                  selectedBackground: scheme.surfaceContainerHigh,
                  selectedForeground: scheme.onSurface,
                  selectedBorder: scheme.onSurfaceVariant,
                  onTap: () => onSelectOutcome(DayRuleOutcome.didNotComeUp),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _OutcomeOptionChip extends StatelessWidget {
  const _OutcomeOptionChip({
    required this.buttonKey,
    required this.label,
    required this.isSelected,
    required this.selectedBackground,
    required this.selectedForeground,
    required this.selectedBorder,
    required this.onTap,
  });

  final Key buttonKey;
  final String label;
  final bool isSelected;
  final Color selectedBackground;
  final Color selectedForeground;
  final Color selectedBorder;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: InkWell(
        key: buttonKey,
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isSelected ? selectedBackground : scheme.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? selectedBorder : scheme.outlineVariant,
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelMedium?.copyWith(
              color: isSelected ? selectedForeground : scheme.onSurfaceVariant,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

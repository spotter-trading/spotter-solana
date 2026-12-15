import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/spotter_theme.dart';
import '../../domain/models/journal_note.dart';
import '../../domain/models/trading_day.dart';
import '../notes/note_card.dart';
import 'timeline_screen.dart';

/// Full detail view for a single trading day (`/day/:dayId`, §5.5, §5.6):
/// Shows the day's result, focus rule snapshot, snapshotted rule outcomes,
/// confirmed signs, and all notes from that day, plus a button to close or
/// reopen & amend the day.
class DayDetailScreen extends ConsumerWidget {
  const DayDetailScreen({
    super.key,
    required this.dayId,
  });

  final String dayId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SpotterSemanticColors spotter = context.spotterColors;

    final TradingDay? day = ref.watch(dayByIdProvider(dayId)).valueOrNull;
    final List<DayRuleResult> results =
        ref.watch(ruleResultsForDayProvider(dayId)).valueOrNull ??
            const <DayRuleResult>[];
    final List<JournalNote> notes =
        ref.watch(notesForDayProvider(dayId)).valueOrNull ??
            const <JournalNote>[];

    if (day == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Day detail')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    final DaySummary summary = DaySummary(
      day: day,
      results: results,
      notes: notes,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(TimelineBody.formatDateKey(day.dateKey)),
        actions: <Widget>[
          TextButton.icon(
            key: const Key('amend_or_close_day_button'),
            onPressed: () async {
              if (day.isClosed) {
                await ref.read(daySessionRepositoryProvider).reopenDay(day.id);
              }
              if (context.mounted) {
                await context.push('/close/${day.id}');
              }
            },
            icon: Icon(
              day.isClosed ? Icons.edit_outlined : Icons.check_circle_outline,
              size: 18,
            ),
            label: Text(day.isClosed ? 'Amend day' : 'Close day'),
          ),
          const SizedBox(width: 8),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: scheme.outlineVariant, height: 1),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        children: <Widget>[
          // Status card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: summary.isClean
                  ? scheme.primaryContainer
                  : summary.hasBrokenRule
                      ? spotter.brokenContainer
                      : scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: summary.isClean
                    ? scheme.primary.withValues(alpha: 0.5)
                    : summary.hasBrokenRule
                        ? spotter.brokenForeground.withValues(alpha: 0.5)
                        : scheme.outlineVariant,
              ),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  !summary.isClosed
                      ? Icons.schedule_rounded
                      : summary.isClean
                          ? Icons.check_circle_outline_rounded
                          : Icons.info_outline_rounded,
                  color: !summary.isClosed
                      ? scheme.onSurfaceVariant
                      : summary.isClean
                          ? scheme.onPrimaryContainer
                          : spotter.brokenForeground,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    !summary.isClosed
                        ? 'Day not closed yet'
                        : summary.isClean
                            ? 'Clean day — all rules kept'
                            : '${summary.brokenCount} ${summary.brokenCount == 1 ? 'rule' : 'rules'} marked broken',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: !summary.isClosed
                          ? scheme.onSurface
                          : summary.isClean
                              ? scheme.onPrimaryContainer
                              : spotter.brokenForeground,
                    ),
                  ),
                ),
              ],
            ),
          ),

          if (day.focusRuleTextSnapshot != null &&
              day.focusRuleTextSnapshot!.isNotEmpty) ...<Widget>[
            const SizedBox(height: 22),
            Text(
              'FOCUS RULE',
              style: theme.textTheme.labelMedium?.copyWith(
                letterSpacing: 1.0,
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.primary, width: 1.2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    day.focusRuleTextSnapshot!,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (day.focusRuleReasonSnapshot != null &&
                      day.focusRuleReasonSnapshot!.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      day.focusRuleReasonSnapshot!,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
          ],

          if (results.isNotEmpty) ...<Widget>[
            const SizedBox(height: 24),
            Text(
              'RULE RESULTS',
              style: theme.textTheme.labelMedium?.copyWith(
                letterSpacing: 1.0,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            ...results.map((DayRuleResult result) {
              final bool isKept = result.outcome == DayRuleOutcome.kept;
              final bool isBroken = result.outcome == DayRuleOutcome.broken;
              return Container(
                key: Key('day_detail_rule_result_${result.ruleId}'),
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isBroken
                        ? spotter.brokenForeground.withValues(alpha: 0.6)
                        : isKept
                            ? scheme.primary.withValues(alpha: 0.5)
                            : scheme.outlineVariant,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            result.ruleTextSnapshot,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isBroken
                                ? spotter.brokenContainer
                                : isKept
                                    ? scheme.primaryContainer
                                    : scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            result.outcome.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: isBroken
                                  ? spotter.brokenForeground
                                  : isKept
                                      ? scheme.onPrimaryContainer
                                      : scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (result.quote != null &&
                        result.quote!.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      Text(
                        '"${result.quote}"',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontStyle: FontStyle.italic,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],

          const SizedBox(height: 24),
          Text(
            'NOTES (${notes.length})',
            style: theme.textTheme.labelMedium?.copyWith(
              letterSpacing: 1.0,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          if (notes.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Text(
                'No voice or typed notes recorded on this day.',
                style: theme.textTheme.bodySmall,
              ),
            )
          else
            ...notes.map((JournalNote note) => JournalNoteCard(note: note)),
        ],
      ),
    );
  }
}

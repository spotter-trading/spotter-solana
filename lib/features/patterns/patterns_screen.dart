import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/spotter_theme.dart';
import '../../domain/models/trading_day.dart';
import '../../domain/services/patterns_calculator.dart';
import '../notes/note_card.dart';
import '../timeline/timeline_screen.dart';

/// Patterns view (§5.6):
/// - Current and longest run of clean days.
/// - For each rule, days kept against days it came up (honest raw counts, zero percentages).
/// - For each sign, how often it was confirmed recently.
/// - Every figure is tappable to see the actual days and notes behind it.
class PatternsBody extends ConsumerWidget {
  const PatternsBody({super.key});

  void _showCleanRunDrillDown(
    BuildContext context,
    CleanDayRunStats cleanRun,
  ) {
    final List<DaySummary> targetDays = cleanRun.currentRunDays.isNotEmpty
        ? cleanRun.currentRunDays
        : cleanRun.allClosedDays;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        final ColorScheme scheme = theme.colorScheme;

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          builder: (BuildContext context, ScrollController scrollController) {
            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              children: <Widget>[
                Text(
                  cleanRun.currentRunDays.isNotEmpty
                      ? 'Current clean run (${cleanRun.currentRun} ${cleanRun.currentRun == 1 ? 'day' : 'days'})'
                      : 'Closed trading days (${cleanRun.totalClosedDays})',
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  cleanRun.cleanDaysRatioLabel,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                if (targetDays.isEmpty)
                  Text(
                    'Close your first trading day to start tracking clean runs.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                else
                  ...targetDays.map(
                    (DaySummary d) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        key: Key('clean_run_drilldown_day_${d.day.dateKey}'),
                        tileColor: scheme.surfaceContainer,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: scheme.outlineVariant),
                        ),
                        title: Text(
                          TimelineBody.formatDateKey(d.day.dateKey),
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          d.isClean
                              ? 'Clean day · ${d.notes.length} ${d.notes.length == 1 ? 'note' : 'notes'}'
                              : '${d.brokenCount} broken · ${d.notes.length} ${d.notes.length == 1 ? 'note' : 'notes'}',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          context.push('/day/${d.day.id}');
                        },
                      ),
                    ),
                  ),
              ],
            );
          },
        );
      },
    );
  }

  void _showRuleDrillDown(
    BuildContext context,
    RulePatternStats stat,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        final ColorScheme scheme = theme.colorScheme;
        final SpotterSemanticColors spotter = sheetContext.spotterColors;

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          builder: (BuildContext context, ScrollController scrollController) {
            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              children: <Widget>[
                Text(
                  stat.ruleText,
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  stat.keptVsCameUpLabel,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),
                if (stat.occurrences.isEmpty)
                  Text(
                    'This rule has not been marked kept or broken on a closed day yet.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  )
                else
                  ...stat.occurrences.map((RuleDayOccurrence occ) {
                    final bool isBroken =
                        occ.result.outcome == DayRuleOutcome.broken;
                    return Container(
                      key: Key('rule_drilldown_occurrence_${occ.day.dateKey}'),
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isBroken
                              ? spotter.brokenForeground.withValues(alpha: 0.6)
                              : scheme.primary.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  TimelineBody.formatDateKey(occ.day.dateKey),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: isBroken
                                      ? spotter.brokenContainer
                                      : scheme.primaryContainer,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  occ.result.outcome.label,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: isBroken
                                        ? spotter.brokenForeground
                                        : scheme.onPrimaryContainer,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Open day',
                                onPressed: () {
                                  Navigator.of(sheetContext).pop();
                                  context.push('/day/${occ.day.id}');
                                },
                                icon: const Icon(
                                  Icons.open_in_new_rounded,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                          if (occ.result.quote != null &&
                              occ.result.quote!.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 6),
                            Text(
                              '"${occ.result.quote}"',
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontStyle: FontStyle.italic,
                                color: scheme.onSurface,
                              ),
                            ),
                          ],
                          if (occ.notes.isNotEmpty) ...<Widget>[
                            const SizedBox(height: 10),
                            ...occ.notes.map((n) => JournalNoteCard(note: n)),
                          ],
                        ],
                      ),
                    );
                  }),
              ],
            );
          },
        );
      },
    );
  }

  void _showSignDrillDown(
    BuildContext context,
    SignPatternStats stat,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (BuildContext sheetContext) {
        final ThemeData theme = Theme.of(sheetContext);
        final ColorScheme scheme = theme.colorScheme;
        final SpotterSemanticColors spotter = sheetContext.spotterColors;

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.45,
          maxChildSize: 0.92,
          builder: (BuildContext context, ScrollController scrollController) {
            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: spotter.signContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        stat.sign.label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: spotter.signForeground,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '${stat.recentCountLabel} · ${stat.totalConfirmedCount} total',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ...stat.entries.map(
                  (ConfirmedSignNoteEntry entry) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Text(
                            TimelineBody.formatDateKey(entry.dateKey),
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          TextButton(
                            onPressed: () {
                              Navigator.of(sheetContext).pop();
                              context.push('/day/${entry.dayId}');
                            },
                            child: const Text('View day'),
                          ),
                        ],
                      ),
                      JournalNoteCard(note: entry.note),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SpotterSemanticColors spotter = context.spotterColors;

    final AsyncValue<PatternsReport> reportAsync =
        ref.watch(patternsReportProvider);

    return reportAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object _, StackTrace _) => Center(
        child: Text(
          'Unable to compute patterns.',
          style: theme.textTheme.bodyMedium,
        ),
      ),
      data: (PatternsReport report) {
        final CleanDayRunStats cleanRun = report.cleanRun;

        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: <Widget>[
            // 1. Run of clean days
            Text(
              'RUN OF CLEAN DAYS',
              style: theme.textTheme.labelMedium?.copyWith(
                letterSpacing: 1.0,
                color: scheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Semantics(
              button: true,
              label:
                  'Current clean run ${cleanRun.currentRun} days, longest run ${cleanRun.longestRun} days. Tap to view days.',
              child: InkWell(
                key: const Key('patterns_clean_run_card'),
                borderRadius: BorderRadius.circular(16),
                onTap: () => _showCleanRunDrillDown(context, cleanRun),
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: scheme.primary.withValues(alpha: 0.65),
                      width: 1.4,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: _RunMetricColumn(
                              label: 'Current run',
                              value:
                                  '${cleanRun.currentRun} ${cleanRun.currentRun == 1 ? 'day' : 'days'}',
                              accentColor: scheme.primary,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 44,
                            color: scheme.outlineVariant,
                          ),
                          const SizedBox(width: 20),
                          Expanded(
                            child: _RunMetricColumn(
                              label: 'Longest run',
                              value:
                                  '${cleanRun.longestRun} ${cleanRun.longestRun == 1 ? 'day' : 'days'}',
                              accentColor: scheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Divider(color: scheme.outlineVariant, height: 1),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              cleanRun.cleanDaysRatioLabel,
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 28),
            // 2. Rules kept vs days they came up
            Text(
              'RULES KEPT VS. DAYS THEY CAME UP',
              style: theme.textTheme.labelMedium?.copyWith(
                letterSpacing: 1.0,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'From closed days only. Tap any rule to see the days and notes behind it.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (report.ruleStats.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Text(
                  'Close a trading day to see how each rule holds up over time.',
                  style: theme.textTheme.bodySmall,
                ),
              )
            else
              ...report.ruleStats.map((RulePatternStats stat) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    key: Key('patterns_rule_card_${stat.ruleId}'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _showRuleDrillDown(context, stat),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  stat.ruleText,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: scheme.onSurfaceVariant,
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: <Widget>[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: stat.daysCameUp > 0
                                      ? scheme.primaryContainer
                                      : scheme.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  stat.keptVsCameUpLabel,
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: stat.daysCameUp > 0
                                        ? scheme.onPrimaryContainer
                                        : scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (stat.brokenCountLabel != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: spotter.brokenContainer,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    stat.brokenCountLabel!,
                                    style:
                                        theme.textTheme.labelMedium?.copyWith(
                                      color: spotter.brokenForeground,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),

            const SizedBox(height: 28),
            // 3. Confirmed early-warning signs
            Text(
              'CONFIRMED EARLY-WARNING SIGNS',
              style: theme.textTheme.labelMedium?.copyWith(
                letterSpacing: 1.0,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Only signs you confirmed ("That\'s right") are counted.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (report.signStats.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Text(
                  'No confirmed early-warning signs yet.',
                  style: theme.textTheme.bodySmall,
                ),
              )
            else
              ...report.signStats.map((SignPatternStats stat) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    key: Key('patterns_sign_card_${stat.sign.dbValue}'),
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _showSignDrillDown(context, stat),
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: spotter.signForeground.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: <Widget>[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: spotter.signContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              stat.sign.label,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: spotter.signForeground,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  stat.recentCountLabel,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${stat.totalConfirmedCount} total confirmed',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }
}

class _RunMetricColumn extends StatelessWidget {
  const _RunMetricColumn({
    required this.label,
    required this.value,
    required this.accentColor,
  });

  final String label;
  final String value;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelMedium,
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.headlineMedium?.copyWith(
            color: accentColor,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/spotter_theme.dart';
import '../../domain/models/journal_note.dart';
import '../../domain/models/trading_day.dart';

/// Timeline view (§5.6):
/// Days in reverse chronological order, each showing its result, focus rule,
/// and notes. Tapping a day opens [DayDetailScreen] with everything from that day.
class TimelineBody extends ConsumerWidget {
  const TimelineBody({super.key});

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

  static String formatDateKey(String dateKey) {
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AsyncValue<List<DaySummary>> summariesAsync =
        ref.watch(daySummariesProvider);

    return summariesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (Object _, StackTrace _) => Center(
        child: Text(
          'Unable to load timeline.',
          style: theme.textTheme.bodyMedium,
        ),
      ),
      data: (List<DaySummary> summaries) {
        if (summaries.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Your trading days will appear here as you use Spotter.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          itemCount: summaries.length,
          separatorBuilder: (BuildContext _, int _) =>
              const SizedBox(height: 14),
          itemBuilder: (BuildContext context, int index) {
            final DaySummary summary = summaries[index];
            return _TimelineDayCard(
              summary: summary,
              onTap: () => context.push('/day/${summary.day.id}'),
            );
          },
        );
      },
    );
  }
}

class _TimelineDayCard extends StatelessWidget {
  const _TimelineDayCard({
    required this.summary,
    required this.onTap,
  });

  final DaySummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SpotterSemanticColors spotter = context.spotterColors;

    final TradingDay day = summary.day;
    final List<JournalNote> notes = summary.notes;
    final List<NoteSignDetection> confirmedSigns = summary.confirmedSigns;

    return Semantics(
      button: true,
      label: 'View ${TimelineBody.formatDateKey(day.dateKey)}',
      child: InkWell(
        key: Key('timeline_day_card_${day.dateKey}'),
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: summary.isClean
                  ? scheme.primary.withValues(alpha: 0.45)
                  : summary.hasBrokenRule
                      ? spotter.brokenForeground.withValues(alpha: 0.45)
                      : scheme.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      TimelineBody.formatDateKey(day.dateKey),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  _DayResultBadge(summary: summary),
                ],
              ),
              if (day.focusRuleTextSnapshot != null &&
                  day.focusRuleTextSnapshot!.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      Icons.center_focus_strong_rounded,
                      size: 16,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        day.focusRuleTextSnapshot!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              if (day.isClosed && summary.results.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: <Widget>[
                    Text(
                      'Kept ${summary.keptCount}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (summary.brokenCount > 0)
                      Text(
                        '· Broken ${summary.brokenCount}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: spotter.brokenForeground,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (summary.didNotComeUpCount > 0)
                      Text(
                        '· Didn\'t come up ${summary.didNotComeUpCount}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ],
              if (confirmedSigns.isNotEmpty) ...<Widget>[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: confirmedSigns
                      .map(
                        (NoteSignDetection sign) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: spotter.signContainer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            sign.sign.label,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: spotter.signForeground,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      )
                      .toList(growable: false),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Icon(
                    Icons.mic_none_rounded,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      notes.isEmpty
                          ? 'No notes recorded'
                          : '${notes.length} ${notes.length == 1 ? 'note' : 'notes'} · ${notes.first.summary ?? notes.first.transcript ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
    );
  }
}

class _DayResultBadge extends StatelessWidget {
  const _DayResultBadge({required this.summary});

  final DaySummary summary;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final SpotterSemanticColors spotter = context.spotterColors;

    if (!summary.isClosed) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Text(
          'Open',
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    if (summary.isClean) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          'Clean day',
          style: theme.textTheme.labelSmall?.copyWith(
            color: scheme.onPrimaryContainer,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: spotter.brokenContainer,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '${summary.brokenCount} broken',
        style: theme.textTheme.labelSmall?.copyWith(
          color: spotter.brokenForeground,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

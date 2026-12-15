/// Calm in-session observation card quoting the trader's own words with
/// one-tap "That's right" (confirm) and "Dismiss" actions (§3.3, §3.4, §5.5).
library;

import 'package:flutter/material.dart';

import '../../core/theme/spotter_theme.dart';

class QuietObservationCard extends StatelessWidget {
  const QuietObservationCard({
    super.key,
    required this.badgeLabel,
    required this.quote,
    required this.onConfirm,
    required this.onDismiss,
    this.isBrokenRule = false,
    this.compact = false,
  });

  final String badgeLabel;
  final String quote;
  final VoidCallback onConfirm;
  final VoidCallback onDismiss;
  final bool isBrokenRule;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sem = context.spotterColors;
    final sessionType = context.sessionTypography;

    final accentFg = isBrokenRule ? sem.brokenForeground : sem.signForeground;
    final accentBg = isBrokenRule ? sem.brokenContainer : sem.signContainer;

    return Container(
      margin: EdgeInsets.only(top: compact ? 8 : 10),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 14,
        vertical: compact ? 10 : 12,
      ),
      decoration: BoxDecoration(
        color: accentBg.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: accentFg.withValues(alpha: 0.55),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: accentFg,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  badgeLabel.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: accentFg,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '\u201C$quote\u201D',
            style: sessionType.observationQuote,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: onDismiss,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  foregroundColor: colors.onSurfaceVariant,
                ),
                child: const Text('Dismiss'),
              ),
              FilledButton.tonal(
                onPressed: onConfirm,
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  backgroundColor: accentFg.withValues(alpha: 0.2),
                  foregroundColor: colors.onSurface,
                ),
                child: const Text("That's right"),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

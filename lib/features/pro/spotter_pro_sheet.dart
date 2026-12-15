import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/services/entitlement_service.dart';

/// Calm, single-screen Spotter Pro upgrade sheet for Free Core + Pro billing.
class SpotterProSheet extends ConsumerStatefulWidget {
  const SpotterProSheet({super.key});

  static Future<bool?> show(BuildContext context) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const SpotterProSheet(),
    );
  }

  @override
  ConsumerState<SpotterProSheet> createState() => _SpotterProSheetState();
}

class _SpotterProSheetState extends ConsumerState<SpotterProSheet> {
  SpotterPlan _selectedPlan = SpotterPlan.proAnnual;
  bool _isBusy = false;

  Future<void> _handleSubscribe() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final bool activated =
          await ref.read(entitlementServiceProvider).purchasePlan(
                _selectedPlan,
              );
      if (mounted) {
        Navigator.of(context).pop(activated);
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _handleRestore() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      final bool restored =
          await ref.read(entitlementServiceProvider).restorePurchases();
      if (!mounted) return;
      if (restored) {
        Navigator.of(context).pop(true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No previous Spotter Pro purchase found.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final EntitlementState entitlement =
        ref.watch(entitlementProvider).valueOrNull ?? const EntitlementState();

    return SingleChildScrollView(
      key: const Key('spotter_pro_sheet'),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.mic_rounded, color: scheme.primary, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Spotter Pro',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(false),
                icon: const Icon(Icons.close_rounded),
                tooltip: 'Close',
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            entitlement.freeAiNotesRemaining == 0
                ? 'You’ve used your $kFreeAiNotesLimit free AI voice notes. Your rules, Session Mode, and local typed notes stay free forever.'
                : 'Unlimited voice journaling, verbatim-quote observations, and early-warning sign tracking. Free Core stays free forever.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 18),
          _PlanOptionTile(
            tileKey: const Key('pro_plan_annual'),
            title: 'Annual',
            subtitle: '7-day free trial · \$6.67/mo billed yearly',
            price: '\$79.99/yr',
            badge: 'BEST VALUE',
            selected: _selectedPlan == SpotterPlan.proAnnual,
            onTap: () => setState(() => _selectedPlan = SpotterPlan.proAnnual),
          ),
          const SizedBox(height: 10),
          _PlanOptionTile(
            tileKey: const Key('pro_plan_monthly'),
            title: 'Monthly',
            subtitle: 'Flexible month-to-month, cancel anytime',
            price: '\$9.99/mo',
            selected: _selectedPlan == SpotterPlan.proMonthly,
            onTap: () => setState(() => _selectedPlan = SpotterPlan.proMonthly),
          ),
          const SizedBox(height: 10),
          _PlanOptionTile(
            tileKey: const Key('pro_plan_founding'),
            title: 'Founding Trader',
            subtitle: 'One-time launch offer · Lifetime Pro access',
            price: '\$149.99',
            selected: _selectedPlan == SpotterPlan.founding,
            onTap: () => setState(() => _selectedPlan = SpotterPlan.founding),
          ),
          const SizedBox(height: 20),
          FilledButton(
            key: const Key('pro_sheet_continue_button'),
            onPressed: _isBusy ? null : _handleSubscribe,
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
            ),
            child: Text(
              _selectedPlan == SpotterPlan.proAnnual
                  ? 'Start 7-day free trial'
                  : 'Continue with ${_selectedPlan.label}',
            ),
          ),
          const SizedBox(height: 10),
          TextButton(
            key: const Key('pro_sheet_restore_button'),
            onPressed: _isBusy ? null : _handleRestore,
            child: const Text('Restore purchases'),
          ),
        ],
      ),
    );
  }
}

class _PlanOptionTile extends StatelessWidget {
  const _PlanOptionTile({
    required this.tileKey,
    required this.title,
    required this.subtitle,
    required this.price,
    this.badge,
    required this.selected,
    required this.onTap,
  });

  final Key tileKey;
  final String title;
  final String subtitle;
  final String price;
  final String? badge;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;

    return InkWell(
      key: tileKey,
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: selected ? scheme.surfaceContainerHigh : scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          children: <Widget>[
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: selected ? scheme.primary : scheme.onSurfaceVariant,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (badge != null) ...<Widget>[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            badge!,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                              fontSize: 10,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              price,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

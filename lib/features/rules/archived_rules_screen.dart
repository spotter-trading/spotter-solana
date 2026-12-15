import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../domain/models/rule.dart';
import 'rule_editor_sheet.dart';

class ArchivedRulesScreen extends ConsumerWidget {
  const ArchivedRulesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final AsyncValue<List<TradingRule>> archivedAsync =
        ref.watch(archivedRulesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Archived rules'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(color: scheme.outlineVariant, height: 1),
        ),
      ),
      body: archivedAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (Object error, StackTrace _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Could not load archived rules.',
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ),
        data: (List<TradingRule> rules) {
          if (rules.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Icon(
                      Icons.archive_outlined,
                      size: 40,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'No archived rules',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Rules you retire appear here. Past days and notes linked to them are always preserved.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            itemCount: rules.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (BuildContext context, int index) {
              final TradingRule rule = rules[index];
              return Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => RuleEditorSheet.show(
                    context,
                    existingRule: rule,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          rule.text,
                          style: theme.textTheme.titleMedium,
                        ),
                        if (rule.reason != null) ...<Widget>[
                          const SizedBox(height: 6),
                          Text(
                            rule.reason!,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton.icon(
                            onPressed: () {
                              ref.read(rulesRepositoryProvider).setRuleStatus(
                                    id: rule.id,
                                    status: RuleStatus.active,
                                  );
                            },
                            icon: const Icon(
                              Icons.restore_rounded,
                              size: 18,
                            ),
                            label: const Text('Restore to active'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../domain/models/rule.dart';
import '../../domain/repositories/rules_repository.dart';

/// Modal bottom sheet for creating a new rule (from scratch or pre-filled from
/// a starter inspiration) or editing an existing rule.
class RuleEditorSheet extends ConsumerStatefulWidget {
  const RuleEditorSheet({
    super.key,
    this.existingRule,
    this.initialText,
    this.initialReason,
  });

  final TradingRule? existingRule;
  final String? initialText;
  final String? initialReason;

  static Future<void> show(
    BuildContext context, {
    TradingRule? existingRule,
    String? initialText,
    String? initialReason,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (BuildContext context) {
        return RuleEditorSheet(
          existingRule: existingRule,
          initialText: initialText,
          initialReason: initialReason,
        );
      },
    );
  }

  @override
  ConsumerState<RuleEditorSheet> createState() => _RuleEditorSheetState();
}

class _RuleEditorSheetState extends ConsumerState<RuleEditorSheet> {
  late final TextEditingController _textController;
  late final TextEditingController _reasonController;
  bool _canSave = false;
  bool _isSaving = false;

  bool get _isEditing => widget.existingRule != null;

  @override
  void initState() {
    super.initState();
    final String startText =
        widget.existingRule?.text ?? widget.initialText ?? '';
    final String startReason =
        widget.existingRule?.reason ?? widget.initialReason ?? '';
    _textController = TextEditingController(text: startText);
    _reasonController = TextEditingController(text: startReason);
    _canSave = startText.trim().isNotEmpty;
    _textController.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    final bool nonEmpty = _textController.text.trim().isNotEmpty;
    if (nonEmpty != _canSave) {
      setState(() => _canSave = nonEmpty);
    }
  }

  @override
  void dispose() {
    _textController
      ..removeListener(_onTextChanged)
      ..dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_canSave || _isSaving) return;
    setState(() => _isSaving = true);

    final RulesRepository repo = ref.read(rulesRepositoryProvider);
    final String text = _textController.text.trim();
    final String reason = _reasonController.text.trim();

    if (_isEditing) {
      await repo.updateRule(
        id: widget.existingRule!.id,
        text: text,
        reason: reason.isEmpty ? null : reason,
      );
    } else {
      await repo.createRule(
        text: text,
        reason: reason.isEmpty ? null : reason,
      );
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _setStatus(RuleStatus status) async {
    if (!_isEditing || _isSaving) return;
    setState(() => _isSaving = true);

    final RulesRepository repo = ref.read(rulesRepositoryProvider);
    await repo.setRuleStatus(
      id: widget.existingRule!.id,
      status: status,
    );

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final EdgeInsets viewInsets = MediaQuery.viewInsetsOf(context);
    final TradingRule? existing = widget.existingRule;

    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: viewInsets.bottom + 24,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    _isEditing ? 'Edit rule' : 'New rule',
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                Semantics(
                  button: true,
                  label: 'Close rule editor',
                  child: IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Rule in your own words',
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('rule_text_input'),
              controller: _textController,
              autofocus: true,
              minLines: 2,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              style: theme.textTheme.titleMedium,
              decoration: InputDecoration(
                hintText: 'e.g., Stop after two losses before 10:30 AM.',
                hintStyle: theme.textTheme.bodyLarge?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
                ),
                filled: true,
                fillColor: scheme.surfaceContainerHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: scheme.outlineVariant),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: scheme.outlineVariant),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: scheme.primary, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Why this rule exists (optional)',
              style: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('rule_reason_input'),
              controller: _reasonController,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                hintText:
                    'e.g., Because my worst days all start with a third trade before 10:30.',
                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
                ),
                filled: true,
                fillColor: scheme.surfaceContainerHigh,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: scheme.outlineVariant),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: scheme.outlineVariant),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: scheme.primary, width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              key: const Key('save_rule_button'),
              onPressed: _canSave && !_isSaving ? _save : null,
              child: Text(_isEditing ? 'Save changes' : 'Save rule'),
            ),
            if (existing != null) ...<Widget>[
              const SizedBox(height: 16),
              Divider(color: scheme.outlineVariant, height: 1),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                children: <Widget>[
                  if (existing.status == RuleStatus.active)
                    OutlinedButton.icon(
                      key: const Key('pause_rule_button'),
                      onPressed: _isSaving
                          ? null
                          : () => _setStatus(RuleStatus.paused),
                      icon: const Icon(Icons.pause_circle_outline, size: 18),
                      label: const Text('Pause rule'),
                    )
                  else
                    OutlinedButton.icon(
                      key: const Key('resume_rule_button'),
                      onPressed: _isSaving
                          ? null
                          : () => _setStatus(RuleStatus.active),
                      icon: const Icon(Icons.play_circle_outline, size: 18),
                      label: const Text('Make active'),
                    ),
                  if (existing.status != RuleStatus.archived)
                    OutlinedButton.icon(
                      key: const Key('archive_rule_button'),
                      onPressed: _isSaving
                          ? null
                          : () => _setStatus(RuleStatus.archived),
                      icon: const Icon(Icons.archive_outlined, size: 18),
                      label: const Text('Archive'),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Paused rules stay on your main screen to toggle back on anytime. Archived rules are tucked away while keeping past history intact.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

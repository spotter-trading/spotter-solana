/// One-tap voice recording control bar with live waveform feedback,
/// secondary typed-note entry, and first-recording privacy notice (§3.2, §5.3, §8).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/spotter_theme.dart';
import '../../domain/models/journal_note.dart';
import '../pro/spotter_pro_sheet.dart';

class VoiceRecorderBar extends ConsumerWidget {
  const VoiceRecorderBar({
    super.key,
    required this.inSessionMode,
    this.dimmedOpacity = 1.0,
    this.onInteraction,
    this.overrideDayId,
    this.overrideMoment,
    this.micButtonLabel,
  });

  final bool inSessionMode;
  final double dimmedOpacity;
  final VoidCallback? onInteraction;
  final String? overrideDayId;
  final NoteMoment? overrideMoment;
  final String? micButtonLabel;

  Future<bool> _ensureAiDisclosureAccepted(
    BuildContext context,
    WidgetRef ref,
  ) async {
    if (inSessionMode) return true;
    final notesRepo = ref.read(notesRepositoryProvider);
    if (await notesRepo.hasSeenPrivacyNotice()) {
      return true;
    }
    if (!context.mounted) return false;

    final accepted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final colors = theme.colorScheme;
        return Padding(
          key: const Key('ai_disclosure_sheet'),
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    Icons.shield_outlined,
                    size: 22,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Before your first note',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Your rules, sessions, and recordings stay on this phone by default.\n\n'
                'When you record or submit a note, only that note\'s audio (or text) and your active rules are sent to Google\'s Gemini service to be transcribed and checked against your rules. Nothing else is shared.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  TextButton(
                    key: const Key('ai_disclosure_cancel_button'),
                    onPressed: () => Navigator.of(sheetContext).pop(false),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('ai_disclosure_accept_button'),
                    onPressed: () => Navigator.of(sheetContext).pop(true),
                    child: const Text('Continue'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );

    if (accepted == true) {
      await notesRepo.markPrivacyNoticeSeen();
      return true;
    }
    return false;
  }

  Future<void> _openTypeNoteSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    onInteraction?.call();
    if (!await _ensureAiDisclosureAccepted(context, ref)) return;
    if (!context.mounted) return;
    final submitted = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _TypeNoteSheet(inSessionMode: inSessionMode),
    );

    if (submitted != null && submitted.trim().isNotEmpty) {
      await ref.read(voiceRecordingControllerProvider.notifier).submitTextNote(
            submitted,
            inSessionMode: inSessionMode,
            overrideDayId: overrideDayId,
            overrideMoment: overrideMoment,
          );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recState = ref.watch(voiceRecordingControllerProvider);
    final recNotifier = ref.read(voiceRecordingControllerProvider.notifier);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sem = context.spotterColors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (recState.bannerMessage != null)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: sem.signContainer,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: sem.signForeground.withValues(alpha: 0.6),
              ),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: sem.signForeground,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    recState.bannerMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: recNotifier.clearBanner,
                  icon: const Icon(Icons.close, size: 16),
                  tooltip: 'Dismiss notice',
                ),
              ],
            ),
          ),
        if (recState.isRecording)
          _ActiveRecordingDock(
            state: recState,
            onStop: () {
              onInteraction?.call();
              recNotifier.stopRecording();
            },
          )
        else
          AnimatedOpacity(
            duration: const Duration(milliseconds: 400),
            opacity: dimmedOpacity,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: SizedBox(
                    height: inSessionMode ? 58 : 52,
                    child: FilledButton.icon(
                      key: ValueKey<String>(
                        inSessionMode
                            ? 'session_mic_button'
                            : 'today_mic_button',
                      ),
                      onPressed: () async {
                        onInteraction?.call();
                        if (!recState.isRecording) {
                          final entitlement = await ref
                              .read(entitlementServiceProvider)
                              .getEntitlement();
                          if (!entitlement.canUseAi) {
                            if (context.mounted) {
                              await SpotterProSheet.show(context);
                            }
                            return;
                          }
                          if (!context.mounted) return;
                          if (!await _ensureAiDisclosureAccepted(
                            context,
                            ref,
                          )) {
                            return;
                          }
                        }
                        await recNotifier.toggleRecording(
                          inSessionMode: inSessionMode,
                          overrideDayId: overrideDayId,
                          overrideMoment: overrideMoment,
                        );
                      },
                      icon: const Icon(Icons.mic_rounded, size: 24),
                      label: Text(
                        micButtonLabel ??
                            (inSessionMode
                                ? 'Tap to speak'
                                : 'Record voice note'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: colors.onPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  height: inSessionMode ? 58 : 52,
                  child: OutlinedButton(
                    key: ValueKey<String>(
                      inSessionMode
                          ? 'session_type_note_button'
                          : 'today_type_note_button',
                    ),
                    onPressed: () => _openTypeNoteSheet(context, ref),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(Icons.keyboard_alt_outlined, size: 20),
                        SizedBox(width: 6),
                        Text('Type'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ActiveRecordingDock extends StatelessWidget {
  const _ActiveRecordingDock({
    required this.state,
    required this.onStop,
  });

  final VoiceRecordingUiState state;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sem = context.spotterColors;
    final sessionType = context.sessionTypography;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: sem.brokenForeground.withValues(alpha: 0.7),
          width: 1.5,
        ),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: sem.brokenForeground,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${state.formattedElapsed} / 3:00',
            style: sessionType.timerText.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 28,
              child: CustomPaint(
                painter: _WaveformPainter(
                  levels: state.recentLevels,
                  color: sem.brokenForeground,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton.icon(
            key: const ValueKey<String>('stop_recording_button'),
            onPressed: onStop,
            style: FilledButton.styleFrom(
              backgroundColor: sem.brokenForeground,
              foregroundColor: colors.surface,
              minimumSize: const Size(0, 44),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            icon: const Icon(Icons.stop_rounded, size: 18),
            label: const Text('Stop'),
          ),
        ],
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({
    required this.levels,
    required this.color,
  });

  final List<double> levels;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (levels.isEmpty || size.width <= 4) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    const barWidth = 3.5;
    const minGap = 3.0;
    final maxBars =
        ((size.width + minGap) / (barWidth + minGap)).floor().clamp(1, levels.length);
    final visible = levels.skip(levels.length - maxBars).toList(growable: false);
    final totalBarsWidth = maxBars * barWidth;
    final gap = maxBars > 1
        ? ((size.width - totalBarsWidth) / (maxBars - 1)).clamp(2.0, 12.0)
        : 0.0;
    final usedWidth = totalBarsWidth + gap * (maxBars - 1);
    var x = (size.width - usedWidth) / 2;

    for (final level in visible) {
      final h = (6.0 + (level * (size.height - 6.0))).clamp(6.0, size.height);
      final top = (size.height - h) / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, top, barWidth, h),
          const Radius.circular(2),
        ),
        paint,
      );
      x += barWidth + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) {
    return oldDelegate.levels != levels || oldDelegate.color != color;
  }
}

class _TypeNoteSheet extends StatefulWidget {
  const _TypeNoteSheet({required this.inSessionMode});

  final bool inSessionMode;

  @override
  State<_TypeNoteSheet> createState() => _TypeNoteSheetState();
}

class _TypeNoteSheetState extends State<_TypeNoteSheet> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            widget.inSessionMode ? 'Type session note' : 'Type journal note',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('type_note_text_field'),
            controller: _controller,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              hintText:
                  'Say what happened or how you are feeling (e.g. "Chased a green candle on a thin SPL token...")',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('submit_typed_note_button'),
                onPressed: () => Navigator.of(context).pop(_controller.text),
                child: const Text('Save note'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

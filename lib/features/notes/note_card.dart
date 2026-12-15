/// Card displaying a recorded or typed journal note, its honest processing
/// state, audio playback controls, transcript editing, and model observations
/// (§5.3, §5.4).
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/spotter_theme.dart';
import '../../domain/models/journal_note.dart';
import 'quiet_observation_card.dart';

class JournalNoteCard extends ConsumerWidget {
  const JournalNoteCard({
    super.key,
    required this.note,
  });

  final JournalNote note;

  String _formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    final hour24 = local.hour;
    final minute = local.minute.toString().padLeft(2, '0');
    final period = hour24 >= 12 ? 'PM' : 'AM';
    final hour12 = hour24 == 0 ? 12 : (hour24 > 12 ? hour24 - 12 : hour24);
    return '$hour12:$minute $period';
  }

  Future<void> _showEditTranscriptSheet(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final controller = TextEditingController(text: note.transcript ?? '');
    var reprocess = true;

    final result = await showModalBottomSheet<({String text, bool reprocess})>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.viewInsetsOf(sheetContext).bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Edit transcript',
                    style: Theme.of(sheetContext)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    key: const Key('edit_transcript_text_field'),
                    controller: controller,
                    autofocus: true,
                    minLines: 3,
                    maxLines: 7,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      hintText: 'Fix any transcription errors...',
                    ),
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: reprocess,
                    onChanged: (val) {
                      setModalState(() {
                        reprocess = val ?? true;
                      });
                    },
                    title: const Text('Re-check against my rules'),
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: <Widget>[
                      TextButton(
                        onPressed: () => Navigator.of(sheetContext).pop(),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        key: const Key('save_edited_transcript_button'),
                        onPressed: () => Navigator.of(sheetContext).pop((
                          text: controller.text,
                          reprocess: reprocess,
                        )),
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    if (result != null && result.text.trim().isNotEmpty) {
      await ref.read(notesRepositoryProvider).updateTranscript(
            noteId: note.id,
            transcript: result.text,
            queueForReprocessing: result.reprocess,
          );
      if (result.reprocess) {
        await ref.read(noteQueueProcessorProvider).processQueue();
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sem = context.spotterColors;
    final playbackAsync = ref.watch(voicePlaybackStateProvider);
    final isPlayingThis = playbackAsync.valueOrNull?.playingNoteId == note.id &&
        (playbackAsync.valueOrNull?.isPlaying ?? false);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // Header row: Moment + Time + Honest State Badge
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    note.moment.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  _formatTimestamp(note.createdAt),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                _ProcessingStateBadge(state: note.processingState),
                if (note.detectedState != null &&
                    note.detectedState!.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: sem.keptContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      note.detectedState!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: sem.keptForeground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),

            // Audio playback bar (if voice note)
            if (note.hasAudio) ...<Widget>[
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  OutlinedButton.icon(
                    key: ValueKey<String>('play_note_${note.id}'),
                    onPressed: () {
                      ref.read(voiceAudioPlayerServiceProvider).togglePlay(
                            noteId: note.id,
                            filePath: note.audioFilePath!,
                          );
                    },
                    style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: Icon(
                      isPlayingThis
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 18,
                    ),
                    label: Text(
                      isPlayingThis
                          ? 'Pause (${note.formattedDuration})'
                          : 'Play audio (${note.formattedDuration})',
                    ),
                  ),
                ],
              ),
            ],

            // Summary (second-person)
            if (note.summary != null && note.summary!.isNotEmpty) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                note.summary!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],

            // Verbatim transcript
            if (note.transcript != null &&
                note.transcript!.isNotEmpty) ...<Widget>[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '\u201C${note.transcript!}\u201D',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                    height: 1.4,
                  ),
                ),
              ),
            ],

            // Honest error & retry control for failed notes (§5.3)
            if (note.processingState == NoteProcessingState.failed) ...<Widget>[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: sem.signContainer.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: sem.signForeground.withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.sync_problem_rounded,
                      size: 18,
                      color: sem.signForeground,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        note.errorMessage ??
                            'Could not process note. Audio is saved.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      key: ValueKey<String>('retry_note_${note.id}'),
                      onPressed: () {
                        ref
                            .read(noteQueueProcessorProvider)
                            .retryNote(note.id);
                      },
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      icon: const Icon(Icons.refresh_rounded, size: 16),
                      label: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ],

            // Pending or confirmed rule mentions on this note
            for (final mention in note.ruleMentions)
              if (mention.confirmationStatus == ConfirmationStatus.pending)
                QuietObservationCard(
                  compact: true,
                  isBrokenRule: mention.status == RuleMentionStatus.broken,
                  badgeLabel:
                      'Rule ${mention.status.label} · ${mention.ruleTextSnapshot}',
                  quote: mention.supportingQuote,
                  onConfirm: () {
                    ref
                        .read(notesRepositoryProvider)
                        .setRuleMentionConfirmation(
                          mentionId: mention.id,
                          status: ConfirmationStatus.confirmed,
                        );
                  },
                  onDismiss: () {
                    ref
                        .read(notesRepositoryProvider)
                        .setRuleMentionConfirmation(
                          mentionId: mention.id,
                          status: ConfirmationStatus.dismissed,
                        );
                  },
                )
              else if (mention.confirmationStatus ==
                  ConfirmationStatus.confirmed)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        mention.status == RuleMentionStatus.kept
                            ? Icons.check_circle_outline_rounded
                            : Icons.bookmark_added_outlined,
                        size: 15,
                        color: mention.status == RuleMentionStatus.kept
                            ? sem.keptForeground
                            : (mention.status == RuleMentionStatus.broken
                                ? sem.brokenForeground
                                : sem.signForeground),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Confirmed ${mention.status.label.toLowerCase()}: ${mention.ruleTextSnapshot}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

            // Pending or confirmed early-warning signs on this note
            for (final sign in note.signs)
              if (sign.confirmationStatus == ConfirmationStatus.pending)
                QuietObservationCard(
                  compact: true,
                  badgeLabel: 'Sign · ${sign.sign.label}',
                  quote: sign.supportingQuote,
                  onConfirm: () {
                    ref.read(notesRepositoryProvider).setSignConfirmation(
                          signDetectionId: sign.id,
                          status: ConfirmationStatus.confirmed,
                        );
                  },
                  onDismiss: () {
                    ref.read(notesRepositoryProvider).setSignConfirmation(
                          signDetectionId: sign.id,
                          status: ConfirmationStatus.dismissed,
                        );
                  },
                )
              else if (sign.confirmationStatus == ConfirmationStatus.confirmed)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    children: <Widget>[
                      Icon(
                        Icons.visibility_outlined,
                        size: 15,
                        color: sem.signForeground,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Confirmed sign: ${sign.sign.label}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

            // Footer actions: Edit transcript & Delete note
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                if (note.transcript != null)
                  TextButton.icon(
                    key: ValueKey<String>('edit_transcript_${note.id}'),
                    onPressed: () => _showEditTranscriptSheet(context, ref),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: colors.onSurfaceVariant,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: const Text('Edit transcript'),
                  ),
                TextButton.icon(
                  key: ValueKey<String>('delete_note_${note.id}'),
                  onPressed: () {
                    ref.read(notesRepositoryProvider).deleteNote(note.id);
                  },
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: colors.onSurfaceVariant,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 15),
                  label: const Text('Delete'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProcessingStateBadge extends StatelessWidget {
  const _ProcessingStateBadge({required this.state});

  final NoteProcessingState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sem = context.spotterColors;

    final (Color bg, Color fg) = switch (state) {
      NoteProcessingState.recording => (
          sem.brokenContainer,
          sem.brokenForeground,
        ),
      NoteProcessingState.waitingToUpload => (
          sem.signContainer,
          sem.signForeground,
        ),
      NoteProcessingState.processing => (
          sem.keptContainer,
          sem.keptForeground,
        ),
      NoteProcessingState.done => (
          sem.keptContainer,
          sem.keptForeground,
        ),
      NoteProcessingState.failed => (
          sem.signContainer,
          sem.signForeground,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        state.label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

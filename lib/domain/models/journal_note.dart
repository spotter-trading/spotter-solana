/// Pure-Dart domain models and validators for voice/text journal notes,
/// Gemini structured output parsing, verbatim quote verification, and
/// in-session observations.
library;

import 'dart:convert';

/// The moment in the trading day when a note was recorded, inferred from
/// context without asking the user.
enum NoteMoment {
  before('before', 'Before the open'),
  during('during', 'During session'),
  close('close', 'After the close');

  const NoteMoment(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static NoteMoment fromDb(String value) {
    return NoteMoment.values.firstWhere(
      (m) => m.dbValue == value,
      orElse: () => NoteMoment.before,
    );
  }
}

/// Whether the note originated from voice recording or text entry.
enum NoteInputKind {
  voice('voice'),
  text('text');

  const NoteInputKind(this.dbValue);
  final String dbValue;

  static NoteInputKind fromDb(String value) {
    return NoteInputKind.values.firstWhere(
      (k) => k.dbValue == value,
      orElse: () => NoteInputKind.voice,
    );
  }
}

/// Honest lifecycle state of a journal note (§5.3).
enum NoteProcessingState {
  recording('recording', 'Recording'),
  waitingToUpload('waiting_to_upload', 'Waiting to upload'),
  processing('processing', 'Processing'),
  done('done', 'Done'),
  failed('failed', 'Failed');

  const NoteProcessingState(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static NoteProcessingState fromDb(String value) {
    return NoteProcessingState.values.firstWhere(
      (s) => s.dbValue == value,
      orElse: () => NoteProcessingState.failed,
    );
  }
}

/// How a note bears on a specific trading rule (§5.4).
enum RuleMentionStatus {
  kept('kept', 'Kept'),
  broken('broken', 'Broken'),
  atRisk('at_risk', 'At risk');

  const RuleMentionStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static RuleMentionStatus? tryFromDb(String? value) {
    if (value == null) return null;
    for (final status in RuleMentionStatus.values) {
      if (status.dbValue == value) return status;
    }
    return null;
  }
}

/// User confirmation state for a model-proposed rule mention or sign (§3.3, §3.4).
/// Everything the model returns starts as [pending] ("unconfirmed") until the
/// user confirms or dismisses it.
enum ConfirmationStatus {
  pending('pending'),
  confirmed('confirmed'),
  dismissed('dismissed');

  const ConfirmationStatus(this.dbValue);
  final String dbValue;

  static ConfirmationStatus fromDb(String value) {
    return ConfirmationStatus.values.firstWhere(
      (s) => s.dbValue == value,
      orElse: () => ConfirmationStatus.pending,
    );
  }
}

/// Fixed list of early-warning trading behaviors (§5.4).
enum EarlyWarningSign {
  revengeTrading('revenge_trading', 'Revenge trading'),
  fearOfMissingOut('fear_of_missing_out', 'Fear of missing out'),
  hesitation('hesitation', 'Hesitation'),
  sizingUp('sizing_up', 'Sizing up'),
  holdingLoserOrMovingStop(
    'holding_loser_or_moving_stop',
    'Holding a loser or moving a stop',
  ),
  overtrading('overtrading', 'Overtrading'),
  boredomTrading('boredom_trading', 'Boredom trading'),
  overconfidenceAfterWin(
    'overconfidence_after_win',
    'Overconfidence after a win',
  ),
  fatigue('fatigue', 'Fatigue');

  const EarlyWarningSign(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static EarlyWarningSign? tryFromDb(String? value) {
    if (value == null) return null;
    for (final sign in EarlyWarningSign.values) {
      if (sign.dbValue == value) return sign;
    }
    return null;
  }
}

/// A model-proposed observation linking a note's words to a specific rule.
final class NoteRuleMention {
  const NoteRuleMention({
    required this.id,
    required this.noteId,
    required this.ruleId,
    required this.ruleTextSnapshot,
    required this.status,
    required this.supportingQuote,
    required this.confirmationStatus,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String noteId;
  final String ruleId;
  final String ruleTextSnapshot;
  final RuleMentionStatus status;
  final String supportingQuote;
  final ConfirmationStatus confirmationStatus;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Whether this mention should surface as an in-session quiet observation card.
  bool get isActionableInSession =>
      (status == RuleMentionStatus.atRisk ||
          status == RuleMentionStatus.broken) &&
      confirmationStatus == ConfirmationStatus.pending;
}

/// A model-proposed early-warning sign detected in a note.
final class NoteSignDetection {
  const NoteSignDetection({
    required this.id,
    required this.noteId,
    required this.sign,
    required this.supportingQuote,
    required this.confirmationStatus,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String noteId;
  final EarlyWarningSign sign;
  final String supportingQuote;
  final ConfirmationStatus confirmationStatus;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isActionableInSession =>
      confirmationStatus == ConfirmationStatus.pending;
}

/// A voice or text journal note belonging to a trading day.
final class JournalNote {
  const JournalNote({
    required this.id,
    required this.dayId,
    this.sessionId,
    required this.moment,
    required this.inputKind,
    required this.processingState,
    this.audioFilePath,
    this.durationMs,
    this.transcript,
    this.summary,
    this.detectedState,
    this.errorMessage,
    this.ruleMentions = const [],
    this.signs = const [],
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  final String id;
  final String dayId;
  final String? sessionId;
  final NoteMoment moment;
  final NoteInputKind inputKind;
  final NoteProcessingState processingState;
  final String? audioFilePath;
  final int? durationMs;
  final String? transcript;
  final String? summary;
  final String? detectedState;
  final String? errorMessage;
  final List<NoteRuleMention> ruleMentions;
  final List<NoteSignDetection> signs;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  bool get hasAudio => audioFilePath != null && audioFilePath!.isNotEmpty;

  String get formattedDuration {
    final ms = durationMs ?? 0;
    final totalSeconds = (ms / 1000).round();
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }
}

/// Raw validated mention candidate from Gemini before database persistence.
final class ValidatedRuleMentionCandidate {
  const ValidatedRuleMentionCandidate({
    required this.ruleId,
    required this.status,
    required this.supportingQuote,
  });

  final String ruleId;
  final RuleMentionStatus status;
  final String supportingQuote;
}

/// Raw validated sign candidate from Gemini before database persistence.
final class ValidatedSignCandidate {
  const ValidatedSignCandidate({
    required this.sign,
    required this.supportingQuote,
  });

  final EarlyWarningSign sign;
  final String supportingQuote;
}

/// Exception thrown when Gemini returns malformed JSON or violates schema constraints.
final class MalformedGeminiResponseException implements Exception {
  const MalformedGeminiResponseException(this.message);
  final String message;

  @override
  String toString() => 'MalformedGeminiResponseException: $message';
}

/// Pure-Dart validated result of Gemini's structured JSON output (§5.4).
final class GeminiNoteInterpretation {
  const GeminiNoteInterpretation({
    required this.transcript,
    required this.summary,
    this.state,
    required this.ruleMentions,
    required this.signs,
  });

  final String transcript;
  final String summary;
  final String? state;
  final List<ValidatedRuleMentionCandidate> ruleMentions;
  final List<ValidatedSignCandidate> signs;

  /// Parses and validates raw JSON from Gemini against the Spotter schema.
  ///
  /// - Throws [MalformedGeminiResponseException] if JSON is invalid, missing
  ///   required fields, or contains prohibited trading advice.
  /// - Filters out any rule mention whose `ruleId` is not in [validRuleIds] or
  ///   whose `supportingQuote` does not appear verbatim in `transcript`.
  /// - Filters out any sign whose `supportingQuote` does not appear verbatim in
  ///   `transcript`.
  static GeminiNoteInterpretation parseAndValidate({
    required String rawJson,
    required Set<String> validRuleIds,
    String? transcriptOverride,
  }) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawJson);
    } on FormatException catch (e) {
      throw MalformedGeminiResponseException('Invalid JSON: ${e.message}');
    }

    if (decoded is! Map<String, Object?>) {
      throw const MalformedGeminiResponseException(
        'Expected top-level JSON object.',
      );
    }

    final rawTranscript = transcriptOverride ?? decoded['transcript'];
    if (rawTranscript is! String || rawTranscript.trim().isEmpty) {
      throw const MalformedGeminiResponseException(
        'Missing or empty transcript in response.',
      );
    }
    final transcript = rawTranscript.trim();

    final rawSummary = decoded['summary'];
    if (rawSummary is! String || rawSummary.trim().isEmpty) {
      throw const MalformedGeminiResponseException(
        'Missing or empty summary in response.',
      );
    }
    final summary = rawSummary.trim();

    if (containsProhibitedTradingAdvice(summary)) {
      throw const MalformedGeminiResponseException(
        'Response summary contained prohibited trading advice.',
      );
    }

    String? state;
    final rawState = decoded['state'];
    if (rawState is String && rawState.trim().isNotEmpty) {
      final words = rawState.trim().split(RegExp(r'\s+'));
      if (words.length <= 3 &&
          rawState.trim().toLowerCase() != 'none' &&
          rawState.trim().toLowerCase() != 'null') {
        state = rawState.trim().toLowerCase();
      }
    }

    final validMentions = <ValidatedRuleMentionCandidate>[];
    final seenRuleIds = <String>{};
    final rawMentions = decoded['ruleMentions'];
    if (rawMentions != null) {
      if (rawMentions is! List<Object?>) {
        throw const MalformedGeminiResponseException(
          'Expected ruleMentions to be a list.',
        );
      }
      for (final item in rawMentions) {
        if (item is! Map<String, Object?>) continue;
        final ruleId = item['ruleId'];
        final statusStr = item['status'];
        final quote = item['supportingQuote'];
        if (ruleId is! String || !validRuleIds.contains(ruleId)) continue;
        if (seenRuleIds.contains(ruleId)) continue;
        final status = RuleMentionStatus.tryFromDb(
          statusStr is String ? statusStr : null,
        );
        if (status == null) continue;
        if (quote is! String ||
            !isVerbatimQuoteInTranscript(
              quote: quote,
              transcript: transcript,
            )) {
          continue;
        }
        seenRuleIds.add(ruleId);
        validMentions.add(
          ValidatedRuleMentionCandidate(
            ruleId: ruleId,
            status: status,
            supportingQuote: quote.trim(),
          ),
        );
      }
    }

    final validSigns = <ValidatedSignCandidate>[];
    final seenSigns = <EarlyWarningSign>{};
    final rawSigns = decoded['signs'];
    if (rawSigns != null) {
      if (rawSigns is! List<Object?>) {
        throw const MalformedGeminiResponseException(
          'Expected signs to be a list.',
        );
      }
      for (final item in rawSigns) {
        if (item is! Map<String, Object?>) continue;
        final signStr = item['sign'];
        final quote = item['supportingQuote'];
        final sign = EarlyWarningSign.tryFromDb(
          signStr is String ? signStr : null,
        );
        if (sign == null) continue;
        if (seenSigns.contains(sign)) continue;
        if (quote is! String ||
            !isVerbatimQuoteInTranscript(
              quote: quote,
              transcript: transcript,
            )) {
          continue;
        }
        seenSigns.add(sign);
        validSigns.add(
          ValidatedSignCandidate(
            sign: sign,
            supportingQuote: quote.trim(),
          ),
        );
      }
    }

    return GeminiNoteInterpretation(
      transcript: transcript,
      summary: summary,
      state: state,
      ruleMentions: validMentions,
      signs: validSigns,
    );
  }

  /// Checks that [quote] appears verbatim inside [transcript] (§5.4).
  ///
  /// Normalizes curly apostrophes/quotes and collapses runs of whitespace so
  /// minor formatting differences don't reject exact words, while strictly
  /// rejecting paraphrased or invented quotes.
  static bool isVerbatimQuoteInTranscript({
    required String quote,
    required String transcript,
  }) {
    final normalizedQuote = _normalizeForQuoteMatch(quote);
    if (normalizedQuote.isEmpty) return false;
    final normalizedTranscript = _normalizeForQuoteMatch(transcript);
    return normalizedTranscript.contains(normalizedQuote);
  }

  static String _normalizeForQuoteMatch(String input) {
    return input
        .replaceAll('\u2018', "'")
        .replaceAll('\u2019', "'")
        .replaceAll('\u201C', '"')
        .replaceAll('\u201D', '"')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ')
        .toLowerCase();
  }

  /// Post-check enforcing Principle §2 ("Nothing in the app, including anything
  /// the model writes, may suggest what to buy or sell, when to enter or exit,
  /// how to size, or where price is going").
  static bool containsProhibitedTradingAdvice(String text) {
    final lower = text.toLowerCase();
    final prohibitedPatterns = <RegExp>[
      RegExp(r'\byou should (buy|sell|short|long|enter|exit|size|scale)\b'),
      RegExp(r'\bi recommend (buying|selling|shorting|longing|entering|exiting)\b'),
      RegExp(r'\btry (buying|selling|shorting|longing|entering at)\b'),
      RegExp(r'\bprice (will|is going to) (rally|drop|break|bounce|reverse)\b'),
      RegExp(r'\bnext trade should be\b'),
    ];
    for (final pattern in prohibitedPatterns) {
      if (pattern.hasMatch(lower)) return true;
    }
    return false;
  }
}

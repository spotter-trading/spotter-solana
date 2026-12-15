/// Gemini note interpretation service using Firebase AI Logic (`firebase_ai`)
/// with `gemini-3.5-flash-lite`, structured JSON output schema, verbatim quote
/// enforcement, and strict no-trading-advice rules (§5.4).
library;

import 'dart:io';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/models/journal_note.dart';
import '../../domain/models/rule.dart';

/// Current stable Flash model from Firebase AI Logic documentation.
const String kSpotterGeminiModelName = 'gemini-3.5-flash-lite';

abstract interface class GeminiNoteService {
  /// Transcribes (if audio) and interprets [note] against [activeRules],
  /// returning a validated [GeminiNoteInterpretation].
  Future<GeminiNoteInterpretation> interpretNote({
    required JournalNote note,
    required List<TradingRule> activeRules,
    String? tradingVocabulary,
  });
}

final class FirebaseGeminiNoteService implements GeminiNoteService {
  FirebaseGeminiNoteService({
    this.modelName = kSpotterGeminiModelName,
  });

  final String modelName;

  static const String _systemInstructionText = '''
You are Spotter, a calm rule spotter for an active trader.
Your job is to transcribe the trader's note verbatim and identify how their own words relate to their personal trading rules and early-warning signs.

STRICT RULES:
1. NEVER give trading advice. Never suggest what to buy or sell, when to enter or exit, how to size, or where price is going. Talk only about the trader and their rules.
2. Preserve trading jargon verbatim in the transcript (tickers, instruments, setups, options/futures/equities/crypto terms, "stopped out", "runner", point, tick, and R values).
3. Summary must be 1 or 2 plain, calm sentences in the second person ("You..."). No judgment, no scolding, no excitement.
4. State must be at most 1 or 2 words describing how the trader sounds (e.g., "calm", "frustrated", "rushed"), or empty string if not evident.
5. Every supportingQuote for a ruleMention or sign MUST be an exact, verbatim substring copied directly from the transcript. Never paraphrase a quote.
6. Only include a ruleMention when the trader's words clearly bear on that rule ("kept", "broken", or "at_risk").
7. Only include a sign from the allowed enum when clearly supported by a verbatim quote. Returning no signs ([]) is the normal case.
''';

  static Schema _buildResponseSchema() {
    final signValues =
        EarlyWarningSign.values.map((s) => s.dbValue).toList(growable: false);
    final mentionStatusValues =
        RuleMentionStatus.values.map((s) => s.dbValue).toList(growable: false);

    return Schema.object(
      properties: <String, Schema>{
        'transcript': Schema.string(
          description:
              'Verbatim transcript of what the trader said, including trading jargon (NQ, MNQ, VWAP, ORB, stopped out, runner, points, ticks).',
        ),
        'summary': Schema.string(
          description:
              'One or two plain sentences in the second person summarizing the note without any trading advice.',
        ),
        'state': Schema.string(
          description:
              'At most one or two words for how the trader sounds (for example calm, frustrated, rushed), or empty string if not evident.',
          nullable: true,
        ),
        'ruleMentions': Schema.array(
          items: Schema.object(
            properties: <String, Schema>{
              'ruleId': Schema.string(
                description: 'Exact id of the rule from the provided rules list.',
              ),
              'status': Schema.enumString(
                enumValues: mentionStatusValues,
                description:
                    'Whether the rule sounds kept, broken, or at_risk based on the note.',
              ),
              'supportingQuote': Schema.string(
                description:
                    'Exact verbatim substring from transcript supporting this rule mention.',
              ),
            },
          ),
        ),
        'signs': Schema.array(
          items: Schema.object(
            properties: <String, Schema>{
              'sign': Schema.enumString(
                enumValues: signValues,
                description: 'Early-warning behavior from the fixed list.',
              ),
              'supportingQuote': Schema.string(
                description:
                    'Exact verbatim substring from transcript supporting this sign.',
              ),
            },
          ),
        ),
      },
      optionalProperties: const <String>['state'],
    );
  }

  Future<void> _ensureAuthenticated() async {
    try {
      final auth = FirebaseAuth.instance;
      if (auth.currentUser == null) {
        await auth.signInAnonymously();
      }
    } on Object {
      // Best-effort anonymous sign-in: never block Firebase AI Logic
      // transcription if anonymous auth is unavailable on a reviewer device.
    }
  }

  @override
  Future<GeminiNoteInterpretation> interpretNote({
    required JournalNote note,
    required List<TradingRule> activeRules,
    String? tradingVocabulary,
  }) async {
    await _ensureAuthenticated();

    final googleAI = FirebaseAI.googleAI();
    final model = googleAI.generativeModel(
      model: modelName,
      systemInstruction: Content.system(_systemInstructionText),
      generationConfig: GenerationConfig(
        responseMimeType: 'application/json',
        responseSchema: _buildResponseSchema(),
        temperature: 0.1,
      ),
    );

    final rulesPromptBuffer = StringBuffer()
      ..writeln('Note moment: ${note.moment.dbValue} (${note.moment.label})');
    final vocab = tradingVocabulary?.trim();
    if (vocab != null && vocab.isNotEmpty) {
      rulesPromptBuffer.writeln(
        'Trader vocabulary / instruments to transcribe accurately: $vocab',
      );
    }
    rulesPromptBuffer
        .writeln('Active trading rules (JSON list of {id, text, reason}):');
    if (activeRules.isEmpty) {
      rulesPromptBuffer.writeln('[]');
    } else {
      for (final rule in activeRules) {
        final reasonPart = (rule.reason != null && rule.reason!.isNotEmpty)
            ? ' | reason: "${rule.reason}"'
            : '';
        rulesPromptBuffer.writeln(
          '- id: "${rule.id}" | text: "${rule.text}"$reasonPart',
        );
      }
    }

    final validRuleIds = activeRules.map((r) => r.id).toSet();
    final parts = <Part>[];

    // If the user typed a note or edited the transcript already, interpret the text directly.
    final hasExistingTranscript =
        note.transcript != null && note.transcript!.trim().isNotEmpty;

    if (note.hasAudio && !hasExistingTranscript) {
      final audioFile = File(note.audioFilePath!);
      if (!audioFile.existsSync()) {
        throw const MalformedGeminiResponseException(
          'Audio file not found on device.',
        );
      }
      final bytes = await audioFile.readAsBytes();
      if (bytes.isEmpty) {
        throw const MalformedGeminiResponseException(
          'Recorded audio file is empty.',
        );
      }
      parts.add(InlineDataPart('audio/mp4', bytes));
      rulesPromptBuffer.writeln(
        '\nTranscribe the attached voice note verbatim and extract summary, state, ruleMentions, and signs.',
      );
    } else if (hasExistingTranscript) {
      rulesPromptBuffer
        ..writeln('\nTrader note transcript (use this exact transcript):')
        ..writeln(note.transcript!.trim());
    } else {
      throw const MalformedGeminiResponseException(
        'Note has neither audio nor transcript text.',
      );
    }

    parts.add(TextPart(rulesPromptBuffer.toString()));

    final response = await model.generateContent(<Content>[
      Content.multi(parts),
    ]);

    final rawText = response.text;
    if (rawText == null || rawText.trim().isEmpty) {
      throw const MalformedGeminiResponseException(
        'Empty response from Gemini.',
      );
    }

    return GeminiNoteInterpretation.parseAndValidate(
      rawJson: rawText,
      validRuleIds: validRuleIds,
      transcriptOverride:
          hasExistingTranscript ? note.transcript!.trim() : null,
    );
  }
}

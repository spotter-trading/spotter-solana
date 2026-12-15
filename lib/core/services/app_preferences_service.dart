/// Local SQLite-backed user preferences (`theme_mode`, `trading_vocabulary`)
/// stored in `app_settings`.
library;

import 'package:flutter/material.dart';

import '../../data/local/app_database.dart';
import '../../domain/clock/clock.dart';

/// Quick vocabulary presets for optional Gemini transcription hints.
final class TradingVocabularyPreset {
  const TradingVocabularyPreset({
    required this.label,
    required this.terms,
  });

  final String label;
  final String terms;
}

const List<TradingVocabularyPreset> kTradingVocabularyPresets =
    <TradingVocabularyPreset>[
  TradingVocabularyPreset(
    label: 'Solana',
    terms:
        'SOL, JUP, BONK, WIF, RAY, PYTH, SPL, slippage, liquidity, perp, wick, stopped out',
  ),
  TradingVocabularyPreset(
    label: 'Crypto',
    terms: 'BTC, ETH, SOL, perps, funding, liquidation, wick, spot',
  ),
  TradingVocabularyPreset(
    label: 'Futures',
    terms: 'NQ, MNQ, ES, MES, VWAP, ORB, ticks, points, runner, stopped out',
  ),
  TradingVocabularyPreset(
    label: 'Options',
    terms: '0DTE, calls, puts, spreads, IV, theta, delta, SPX, SPY, QQQ',
  ),
  TradingVocabularyPreset(
    label: 'Equities',
    terms: 'VWAP, HOD, LOD, pre-market, gap up, halt, tape, R-multiple',
  ),
  TradingVocabularyPreset(
    label: 'Forex',
    terms: 'EURUSD, GBPUSD, USDJPY, pips, London open, NY session, spread',
  ),
];

abstract interface class AppPreferencesService {
  Stream<ThemeMode> watchThemeMode();
  Future<ThemeMode> getThemeMode();
  Future<void> setThemeMode(ThemeMode mode);

  Stream<String> watchTradingVocabulary();
  Future<String> getTradingVocabulary();
  Future<void> setTradingVocabulary(String vocabulary);

  /// `0` = keep forever; otherwise delete `done` audio older than N days (7/30/90).
  Stream<int> watchAudioRetentionDays();
  Future<int> getAudioRetentionDays();
  Future<void> setAudioRetentionDays(int days);

  /// Whether optional biometric/device app lock is enabled.
  Stream<bool> watchAppLockEnabled();
  Future<bool> getAppLockEnabled();
  Future<void> setAppLockEnabled(bool enabled);

  /// Up to 3 watched Solana token mint addresses for CoinGecko Volatility Guard.
  Stream<List<String>> watchSolanaWatchlist();
  Future<List<String>> getSolanaWatchlist();
  Future<void> setSolanaWatchlist(List<String> mintAddresses);

  /// Optional CoinGecko Pro / Analyst API key entered in Settings.
  Stream<String> watchCoinGeckoApiKey();
  Future<String> getCoinGeckoApiKey();
  Future<void> setCoinGeckoApiKey(String apiKey);
}

final class DriftAppPreferencesService implements AppPreferencesService {
  DriftAppPreferencesService({
    required AppDatabase db,
    required Clock clock,
  }) : this._(db: db, clock: clock);

  DriftAppPreferencesService._({
    required this._db,
    required this._clock,
  });

  static const String _kThemeModeKey = 'theme_mode';
  static const String _kTradingVocabularyKey = 'trading_vocabulary';
  static const String _kAudioRetentionDaysKey = 'audio_retention_days';
  static const String _kAppLockEnabledKey = 'app_lock_enabled';
  static const String _kSolanaWatchlistKey = 'solana_watchlist_mints';
  static const String _kCoinGeckoApiKey = 'coingecko_api_key';

  final AppDatabase _db;
  final Clock _clock;

  static ThemeMode _parseThemeMode(String? raw) {
    switch (raw) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  static String _encodeThemeMode(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }

  @override
  Stream<ThemeMode> watchThemeMode() {
    final query = _db.select(_db.appSettingsTable)
      ..where((t) => t.key.equals(_kThemeModeKey));
    return query.watchSingleOrNull().map((row) => _parseThemeMode(row?.value));
  }

  @override
  Future<ThemeMode> getThemeMode() async {
    final row = await (_db.select(_db.appSettingsTable)
          ..where((t) => t.key.equals(_kThemeModeKey))
          ..limit(1))
        .getSingleOrNull();
    return _parseThemeMode(row?.value);
  }

  @override
  Future<void> setThemeMode(ThemeMode mode) async {
    await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
          AppSettingsTableCompanion.insert(
            key: _kThemeModeKey,
            value: _encodeThemeMode(mode),
            updatedAt: _clock.now(),
          ),
        );
  }

  @override
  Stream<String> watchTradingVocabulary() {
    final query = _db.select(_db.appSettingsTable)
      ..where((t) => t.key.equals(_kTradingVocabularyKey));
    return query.watchSingleOrNull().map((row) => row?.value ?? '');
  }

  @override
  Future<String> getTradingVocabulary() async {
    final row = await (_db.select(_db.appSettingsTable)
          ..where((t) => t.key.equals(_kTradingVocabularyKey))
          ..limit(1))
        .getSingleOrNull();
    return row?.value ?? '';
  }

  @override
  Future<void> setTradingVocabulary(String vocabulary) async {
    await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
          AppSettingsTableCompanion.insert(
            key: _kTradingVocabularyKey,
            value: vocabulary.trim(),
            updatedAt: _clock.now(),
          ),
        );
  }

  @override
  Stream<int> watchAudioRetentionDays() {
    final query = _db.select(_db.appSettingsTable)
      ..where((t) => t.key.equals(_kAudioRetentionDaysKey));
    return query
        .watchSingleOrNull()
        .map((row) => int.tryParse(row?.value ?? '') ?? 0);
  }

  @override
  Future<int> getAudioRetentionDays() async {
    final row = await (_db.select(_db.appSettingsTable)
          ..where((t) => t.key.equals(_kAudioRetentionDaysKey))
          ..limit(1))
        .getSingleOrNull();
    return int.tryParse(row?.value ?? '') ?? 0;
  }

  @override
  Future<void> setAudioRetentionDays(int days) async {
    await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
          AppSettingsTableCompanion.insert(
            key: _kAudioRetentionDaysKey,
            value: '${days < 0 ? 0 : days}',
            updatedAt: _clock.now(),
          ),
        );
  }

  @override
  Stream<bool> watchAppLockEnabled() {
    final query = _db.select(_db.appSettingsTable)
      ..where((t) => t.key.equals(_kAppLockEnabledKey));
    return query.watchSingleOrNull().map((row) => row?.value == 'true');
  }

  @override
  Future<bool> getAppLockEnabled() async {
    final row = await (_db.select(_db.appSettingsTable)
          ..where((t) => t.key.equals(_kAppLockEnabledKey))
          ..limit(1))
        .getSingleOrNull();
    return row?.value == 'true';
  }

  @override
  Future<void> setAppLockEnabled(bool enabled) async {
    await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
          AppSettingsTableCompanion.insert(
            key: _kAppLockEnabledKey,
            value: enabled ? 'true' : 'false',
            updatedAt: _clock.now(),
          ),
        );
  }

  static List<String> _parseMints(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const <String>[];
    return raw
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }

  @override
  Stream<List<String>> watchSolanaWatchlist() {
    final query = _db.select(_db.appSettingsTable)
      ..where((t) => t.key.equals(_kSolanaWatchlistKey));
    return query.watchSingleOrNull().map((row) => _parseMints(row?.value));
  }

  @override
  Future<List<String>> getSolanaWatchlist() async {
    final row = await (_db.select(_db.appSettingsTable)
          ..where((t) => t.key.equals(_kSolanaWatchlistKey))
          ..limit(1))
        .getSingleOrNull();
    return _parseMints(row?.value);
  }

  @override
  Future<void> setSolanaWatchlist(List<String> mintAddresses) async {
    final cleaned = mintAddresses
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .take(3)
        .join(',');
    await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
          AppSettingsTableCompanion.insert(
            key: _kSolanaWatchlistKey,
            value: cleaned,
            updatedAt: _clock.now(),
          ),
        );
  }

  @override
  Stream<String> watchCoinGeckoApiKey() {
    final query = _db.select(_db.appSettingsTable)
      ..where((t) => t.key.equals(_kCoinGeckoApiKey));
    return query.watchSingleOrNull().map((row) => row?.value ?? '');
  }

  @override
  Future<String> getCoinGeckoApiKey() async {
    final row = await (_db.select(_db.appSettingsTable)
          ..where((t) => t.key.equals(_kCoinGeckoApiKey))
          ..limit(1))
        .getSingleOrNull();
    return row?.value ?? '';
  }

  @override
  Future<void> setCoinGeckoApiKey(String apiKey) async {
    await _db.into(_db.appSettingsTable).insertOnConflictUpdate(
          AppSettingsTableCompanion.insert(
            key: _kCoinGeckoApiKey,
            value: apiKey.trim(),
            updatedAt: _clock.now(),
          ),
        );
  }
}

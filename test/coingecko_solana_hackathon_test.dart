import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spotter/core/providers/app_providers.dart';
import 'package:spotter/core/services/app_preferences_service.dart';
import 'package:spotter/core/services/coingecko_solana_service.dart';
import 'package:spotter/core/services/wakelock_service.dart';
import 'package:spotter/core/theme/spotter_theme.dart';
import 'package:spotter/data/local/app_database.dart';
import 'package:spotter/data/repositories/drift_day_session_repository.dart';
import 'package:spotter/data/repositories/drift_rules_repository.dart';
import 'package:spotter/domain/clock/clock.dart';
import 'package:spotter/features/session/session_mode_screen.dart';

final class _FixedClock implements Clock {
  @override
  DateTime now() => DateTime(2026, 12, 7, 10, 0);
}

final class _NoopWakelock implements WakelockService {
  @override
  Future<void> enable() async {}

  @override
  Future<void> disable() async {}
}

final class _FakeCoinGeckoService implements CoinGeckoSolanaService {
  _FakeCoinGeckoService(this.snapshots);
  final List<SolanaTokenSnapshot> snapshots;

  @override
  Future<List<SolanaTokenSnapshot>> fetchTokenSnapshots({
    required List<String> mintAddresses,
    String? apiKey,
  }) async =>
      snapshots;
}

void main() {
  group('CoinGecko Solana Volatility & Tilt Guard Tests', () {
    test('Validates Solana base58 mint addresses', () {
      expect(
        isValidSolanaMintAddress('So11111111111111111111111111111111111111112'),
        isTrue,
      );
      expect(
        isValidSolanaMintAddress('EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm'),
        isTrue,
      );
      expect(isValidSolanaMintAddress('not-a-mint'), isFalse);
      expect(isValidSolanaMintAddress('0OIl_invalid_chars_123456789012345678'),
          isFalse);
    });

    test(
      'Parses CoinGecko Onchain JSON:API token + top_pools response and classifies MarketRegime',
      () {
        final Map<String, Object?> sample = <String, Object?>{
          'data': <String, Object?>{
            'id': 'solana_EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm',
            'type': 'token',
            'attributes': <String, Object?>{
              'address': 'EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm',
              'name': 'dogwifhat',
              'symbol': 'wif',
              'price_usd': '2.451',
              'total_reserve_in_usd': '18500000',
              'volume_usd': <String, Object?>{'h24': '95000000'},
            },
          },
          'included': <Object?>[
            <String, Object?>{
              'type': 'pool',
              'attributes': <String, Object?>{
                'reserve_in_usd': '12400000',
                'price_change_percentage': <String, Object?>{
                  'h1': '6.4',
                  'h24': '15.2',
                },
              },
            },
          ],
        };

        final snap = HttpCoinGeckoSolanaService.parseOnchainTokenResponse(
          json: sample,
          fallbackMint: 'EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm',
          fetchedAt: DateTime(2026, 12, 7, 10, 0),
        );

        expect(snap, isNotNull);
        expect(snap!.symbol, 'WIF');
        expect(snap.priceUsd, closeTo(2.451, 0.0001));
        expect(snap.priceChange1hPct, closeTo(6.4, 0.01));
        expect(snap.regime, MarketRegime.highVolatility);
        expect(snap.calmGuidance, contains('High volatility on WIF'));
      },
    );

    test('Classifies long-tail pools below \$100K liquidity as thinLiquidity',
        () {
      final regime = SolanaTokenSnapshot.classifyRegime(
        priceChange1hPct: 1.2,
        priceChange24hPct: 3.0,
        poolLiquidityUsd: 42000,
      );
      expect(regime, MarketRegime.thinLiquidity);
    });

    testWidgets(
      'SessionModeScreen displays calm Volatility & Tilt Guard card for watched Solana tokens',
      (WidgetTester tester) async {
        final AppDatabase db = AppDatabase.inMemory();
        final _FixedClock clock = _FixedClock();
        final DriftRulesRepository rulesRepo =
            DriftRulesRepository(db: db, clock: clock);
        final DriftDaySessionRepository dayRepo =
            DriftDaySessionRepository(db: db, clock: clock);
        final DriftAppPreferencesService prefs =
            DriftAppPreferencesService(db: db, clock: clock);

        await tester.runAsync(() async {
          final rule = await rulesRepo.createRule(
            text: 'No chasing green candles after a 5% spike.',
          );
          final today = await dayRepo.ensureToday();
          await dayRepo.setFocusRule(dayId: today.id, ruleId: rule.id);
          await dayRepo.startSession();
          await prefs.setSolanaWatchlist(<String>[
            'EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm',
          ]);
        });

        final fakeSnapshots = <SolanaTokenSnapshot>[
          SolanaTokenSnapshot(
            mintAddress: 'EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm',
            symbol: 'WIF',
            name: 'dogwifhat',
            priceUsd: 2.45,
            priceChange1hPct: 6.8,
            priceChange24hPct: 14.2,
            poolLiquidityUsd: 12000000,
            fetchedAt: clock.now(),
          ),
        ];

        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              appDatabaseProvider.overrideWithValue(db),
              clockProvider.overrideWithValue(clock),
              wakelockServiceProvider.overrideWithValue(_NoopWakelock()),
              coinGeckoSolanaServiceProvider.overrideWithValue(
                _FakeCoinGeckoService(fakeSnapshots),
              ),
            ],
            child: MaterialApp(
              theme: SpotterTheme.light,
              darkTheme: SpotterTheme.dark,
              themeMode: ThemeMode.dark,
              home: const SessionModeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('solana_volatility_guard_card')),
          findsOneWidget,
        );
        expect(
          find.textContaining('High volatility on WIF'),
          findsOneWidget,
        );
        expect(find.text('Powered by CoinGecko'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        final Future<void> closeFuture = db.close();
        await tester.pump(const Duration(seconds: 1));
        await closeFuture;
      },
    );
  });
}

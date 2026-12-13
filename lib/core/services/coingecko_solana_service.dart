/// CoinGecko API (Solana Onchain / GeckoTerminal) market regime service for
/// Spotter's calm Volatility & Tilt Guard.
///
/// Strictly non-advisory: surfaces only factual volatility and pool-liquidity
/// context so traders stay anchored to their own rules during peak FOMO/tilt
/// regimes. Never suggests entries, exits, direction, or sizing.
library;

import 'dart:convert';
import 'dart:io';

/// Optional compile-time CoinGecko Pro / Analyst API key (`--dart-define`).
const String kCompileTimeCoinGeckoApiKey =
    String.fromEnvironment('COINGECKO_API_KEY');

/// Maximum number of watched Solana tokens to keep Session Mode calm.
const int kMaxWatchedSolanaTokens = 3;

final class SolanaTokenPreset {
  const SolanaTokenPreset({
    required this.symbol,
    required this.name,
    required this.mintAddress,
  });

  final String symbol;
  final String name;
  final String mintAddress;
}

const List<SolanaTokenPreset> kSolanaTokenPresets = <SolanaTokenPreset>[
  SolanaTokenPreset(
    symbol: 'SOL',
    name: 'Wrapped SOL',
    mintAddress: 'So11111111111111111111111111111111111111112',
  ),
  SolanaTokenPreset(
    symbol: 'JUP',
    name: 'Jupiter',
    mintAddress: 'JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN',
  ),
  SolanaTokenPreset(
    symbol: 'BONK',
    name: 'Bonk',
    mintAddress: 'DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263',
  ),
  SolanaTokenPreset(
    symbol: 'WIF',
    name: 'dogwifhat',
    mintAddress: 'EKpQGSJtjMFqKZ9KQanSqYXRcF8fBopzLHYxdM65zcjm',
  ),
  SolanaTokenPreset(
    symbol: 'RAY',
    name: 'Raydium',
    mintAddress: '4k3Dyjzvzp8eMZWUXbBCjEvwSkkk59S5iCNLY3QrkX6R',
  ),
  SolanaTokenPreset(
    symbol: 'PYTH',
    name: 'Pyth Network',
    mintAddress: 'HZ1JovNiVvGrGNiiYvEozEVgZ58xaU3RKwX8eACQBCt3',
  ),
];

/// Pure-Dart behavioral market regime derived deterministically from
/// CoinGecko on-chain volatility and liquidity data.
enum MarketRegime {
  calm('Calm', 0),
  elevated('Elevated', 1),
  highVolatility('High volatility', 2),
  thinLiquidity('Thin liquidity', 3);

  const MarketRegime(this.label, this.severity);
  final String label;
  final int severity;

  bool get isAlert =>
      this == MarketRegime.highVolatility || this == MarketRegime.thinLiquidity;
}

final class SolanaTokenSnapshot {
  const SolanaTokenSnapshot({
    required this.mintAddress,
    required this.symbol,
    required this.name,
    this.priceUsd,
    this.priceChange1hPct,
    this.priceChange24hPct,
    this.volume24hUsd,
    this.poolLiquidityUsd,
    required this.fetchedAt,
  });

  final String mintAddress;
  final String symbol;
  final String name;
  final double? priceUsd;
  final double? priceChange1hPct;
  final double? priceChange24hPct;
  final double? volume24hUsd;
  final double? poolLiquidityUsd;
  final DateTime fetchedAt;

  /// Deterministic, strictly non-advisory regime classification.
  MarketRegime get regime => classifyRegime(
        priceChange1hPct: priceChange1hPct,
        priceChange24hPct: priceChange24hPct,
        poolLiquidityUsd: poolLiquidityUsd,
      );

  static MarketRegime classifyRegime({
    double? priceChange1hPct,
    double? priceChange24hPct,
    double? poolLiquidityUsd,
  }) {
    if (poolLiquidityUsd != null &&
        poolLiquidityUsd > 0 &&
        poolLiquidityUsd < 100000) {
      return MarketRegime.thinLiquidity;
    }
    final double abs1h = (priceChange1hPct ?? 0).abs();
    final double abs24h = (priceChange24hPct ?? 0).abs();
    if (abs1h >= 5.0 || abs24h >= 12.0) {
      return MarketRegime.highVolatility;
    }
    if (abs1h >= 2.5 || abs24h >= 6.0) {
      return MarketRegime.elevated;
    }
    return MarketRegime.calm;
  }

  String get formattedPrice {
    final p = priceUsd;
    if (p == null) return '--';
    if (p >= 100) return '\$${p.toStringAsFixed(2)}';
    if (p >= 1) return '\$${p.toStringAsFixed(3)}';
    if (p >= 0.01) return '\$${p.toStringAsFixed(4)}';
    return '\$${p.toStringAsFixed(6)}';
  }

  String get signedMoveLabel {
    if (priceChange1hPct != null && priceChange1hPct!.abs() >= 2.5) {
      final sign = priceChange1hPct! >= 0 ? '+' : '';
      return '$sign${priceChange1hPct!.toStringAsFixed(1)}% / 1h';
    }
    if (priceChange24hPct != null) {
      final sign = priceChange24hPct! >= 0 ? '+' : '';
      return '$sign${priceChange24hPct!.toStringAsFixed(1)}% / 24h';
    }
    return 'live';
  }

  static String formatUsdCompact(double value) {
    if (value >= 1e9) return '\$${(value / 1e9).toStringAsFixed(1)}B';
    if (value >= 1e6) return '\$${(value / 1e6).toStringAsFixed(1)}M';
    if (value >= 1e3) return '\$${(value / 1e3).toStringAsFixed(0)}K';
    return '\$${value.toStringAsFixed(0)}';
  }

  /// Single calm, non-advisory line shown in Session Mode.
  String get calmGuidance {
    switch (regime) {
      case MarketRegime.thinLiquidity:
        final liq = poolLiquidityUsd != null
            ? ' (${formatUsdCompact(poolLiquidityUsd!)} pool)'
            : '';
        return 'Thin liquidity on $symbol$liq — check your size and stop rules.';
      case MarketRegime.highVolatility:
        return 'High volatility on $symbol ($signedMoveLabel) — stay anchored to Today’s Focus.';
      case MarketRegime.elevated:
        return 'Elevated move on $symbol ($signedMoveLabel) — stick to your plan.';
      case MarketRegime.calm:
        return '$symbol $formattedPrice ($signedMoveLabel) · Calm conditions';
    }
  }
}

/// Validates a Solana base58 mint address (32–44 alphanumeric chars, no 0/O/I/l).
bool isValidSolanaMintAddress(String input) {
  final trimmed = input.trim();
  return RegExp(r'^[1-9A-HJ-NP-Za-km-z]{32,44}$').hasMatch(trimmed);
}

abstract interface class CoinGeckoSolanaService {
  Future<List<SolanaTokenSnapshot>> fetchTokenSnapshots({
    required List<String> mintAddresses,
    String? apiKey,
  });
}

final class NoopCoinGeckoSolanaService implements CoinGeckoSolanaService {
  const NoopCoinGeckoSolanaService();

  @override
  Future<List<SolanaTokenSnapshot>> fetchTokenSnapshots({
    required List<String> mintAddresses,
    String? apiKey,
  }) async =>
      const <SolanaTokenSnapshot>[];
}

final class HttpCoinGeckoSolanaService implements CoinGeckoSolanaService {
  const HttpCoinGeckoSolanaService();

  static const String _proOnchainBase =
      'https://pro-api.coingecko.com/api/v3/onchain';
  static const String _publicOnchainBase = 'https://api.geckoterminal.com/api/v2';

  @override
  Future<List<SolanaTokenSnapshot>> fetchTokenSnapshots({
    required List<String> mintAddresses,
    String? apiKey,
  }) async {
    final cleaned = mintAddresses
        .map((m) => m.trim())
        .where(isValidSolanaMintAddress)
        .take(kMaxWatchedSolanaTokens)
        .toList(growable: false);
    if (cleaned.isEmpty) return const <SolanaTokenSnapshot>[];

    final effectiveKey = (apiKey != null && apiKey.trim().isNotEmpty)
        ? apiKey.trim()
        : kCompileTimeCoinGeckoApiKey;

    final List<SolanaTokenSnapshot> results = <SolanaTokenSnapshot>[];
    final DateTime now = DateTime.now();

    for (final mint in cleaned) {
      try {
        final Map<String, Object?>? payload = await _fetchSingleTokenJson(
          mintAddress: mint,
          apiKey: effectiveKey,
        );
        if (payload != null) {
          final parsed = parseOnchainTokenResponse(
            json: payload,
            fallbackMint: mint,
            fetchedAt: now,
          );
          if (parsed != null) {
            results.add(parsed);
          }
        }
      } on Object {
        // Offline-resilient: skip unreachable tokens without interrupting Session Mode.
      }
    }

    // Sort highest-severity regime first so the calm banner highlights what matters.
    results.sort(
      (a, b) => b.regime.severity.compareTo(a.regime.severity),
    );
    return results;
  }

  Future<Map<String, Object?>?> _fetchSingleTokenJson({
    required String mintAddress,
    required String apiKey,
  }) async {
    final encodedMint = Uri.encodeComponent(mintAddress);
    final path = '/networks/solana/tokens/$encodedMint?include=top_pools';

    if (apiKey.isNotEmpty) {
      final pro = await _getJson(
        Uri.parse('$_proOnchainBase$path'),
        headers: <String, String>{'x-cg-pro-api-key': apiKey},
      );
      if (pro != null) return pro;
    }

    return _getJson(
      Uri.parse('$_publicOnchainBase$path'),
      headers: const <String, String>{'Accept': 'application/json'},
    );
  }

  Future<Map<String, Object?>?> _getJson(
    Uri uri, {
    required Map<String, String> headers,
  }) async {
    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 6);
    try {
      final request = await client.getUrl(uri);
      headers.forEach(request.headers.set);
      final response = await request.close().timeout(
            const Duration(seconds: 8),
          );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await response.drain<void>();
        return null;
      }
      final body = await utf8.decoder.bind(response).join();
      final decoded = jsonDecode(body);
      return decoded is Map<String, Object?> ? decoded : null;
    } finally {
      client.close();
    }
  }

  /// Pure-Dart parser for CoinGecko Onchain / GeckoTerminal
  /// `/networks/solana/tokens/{address}?include=top_pools` responses.
  static SolanaTokenSnapshot? parseOnchainTokenResponse({
    required Map<String, Object?> json,
    required String fallbackMint,
    required DateTime fetchedAt,
  }) {
    final data = json['data'];
    if (data is! Map<String, Object?>) return null;
    final attrs = data['attributes'];
    if (attrs is! Map<String, Object?>) return null;

    final String address = (attrs['address'] as String?) ?? fallbackMint;
    final String symbol = ((attrs['symbol'] as String?) ?? 'TOKEN').toUpperCase();
    final String name = (attrs['name'] as String?) ?? symbol;
    final double? priceUsd = _parseDouble(attrs['price_usd']);
    final double? totalReserveUsd = _parseDouble(attrs['total_reserve_in_usd']);

    double? volume24hUsd;
    final rawVol = attrs['volume_usd'];
    if (rawVol is Map<String, Object?>) {
      volume24hUsd = _parseDouble(rawVol['h24']);
    }

    // Extract 1h / 24h % change and top pool liquidity from `included` top_pools.
    double? change1hPct;
    double? change24hPct;
    double? topPoolLiquidityUsd;

    final included = json['included'];
    if (included is List<Object?>) {
      for (final item in included.whereType<Map<String, Object?>>()) {
        if (item['type'] != 'pool') continue;
        final poolAttrs = item['attributes'];
        if (poolAttrs is! Map<String, Object?>) continue;

        final poolReserve = _parseDouble(poolAttrs['reserve_in_usd']);
        if (poolReserve != null &&
            (topPoolLiquidityUsd == null || poolReserve > topPoolLiquidityUsd)) {
          topPoolLiquidityUsd = poolReserve;
          final pct = poolAttrs['price_change_percentage'];
          if (pct is Map<String, Object?>) {
            change1hPct = _parseDouble(pct['h1']);
            change24hPct = _parseDouble(pct['h24']);
          }
        }
      }
    }

    return SolanaTokenSnapshot(
      mintAddress: address,
      symbol: symbol,
      name: name,
      priceUsd: priceUsd,
      priceChange1hPct: change1hPct,
      priceChange24hPct: change24hPct,
      volume24hUsd: volume24hUsd,
      poolLiquidityUsd: topPoolLiquidityUsd ?? totalReserveUsd,
      fetchedAt: fetchedAt,
    );
  }

  static double? _parseDouble(Object? raw) {
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw);
    return null;
  }
}

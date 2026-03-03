import '../models/ohlc_data.dart';
import '../models/signal_data.dart';
import '../config/constants.dart';
import 'indicators/supertrend.dart';
import 'indicators/macd.dart';
import 'indicators/heiken_ashi.dart';
import 'indicators/sma.dart';
import 'indicators/sar.dart';
import 'indicators/tsi.dart';
import 'indicators/swing.dart';

/// Decision Engine — runs all 7 indicators and produces a scored summary
class DecisionEngine {
  final SuperTrendCalculator _supertrend;
  final MACDCalculator _macd;
  final HeikenAshiCalculator _heikenAshi;
  final SMACalculator _sma;
  final SARCalculator _sar;
  final TSICalculator _tsi;
  final SwingCalculator _swing;

  DecisionEngine()
      : _supertrend = SuperTrendCalculator(
          period: AppConstants.supertrendPeriod,
          multiplier: AppConstants.supertrendMultiplier,
        ),
        _macd = MACDCalculator(
          fastPeriod: AppConstants.macdFast,
          slowPeriod: AppConstants.macdSlow,
          signalPeriod: AppConstants.macdSignal,
        ),
        _heikenAshi = HeikenAshiCalculator(),
        _sma = SMACalculator(period: AppConstants.smaPeriod),
        _sar = SARCalculator(
          accelerationStart: AppConstants.sarAcceleration,
          accelerationMax: AppConstants.sarMaxAcceleration,
        ),
        _tsi = TSICalculator(),
        _swing = SwingCalculator();

  /// Generate a full signal summary for a stock
  StockSignalSummary generateSignal({
    required String symbol,
    required String name,
    required List<OhlcData> ohlcData,
    required double currentPrice,
  }) {
    // SuperTrend
    final stResult = _supertrend.getLatestSignal(ohlcData);
    final stSignal = stResult != null ? stResult['signal'] : 'Neutral';
    final stScore = stSignal == 'Buy'
        ? AppConstants.supertrendBuyScore
        : (stSignal == 'Sell' ? -AppConstants.supertrendBuyScore : 0);

    // MACD
    final macdResult = _macd.getLatestSignal(ohlcData);
    final macdTrend = macdResult != null ? macdResult['trend'] : 'Neutral';
    final macdScore = macdTrend == 'Bullish'
        ? AppConstants.macdBullishScore
        : (macdTrend == 'Bearish' ? -AppConstants.macdBullishScore : 0);

    // Heiken Ashi MA (Smoothed)
    final haResult = _heikenAshi.getLatestSignal(ohlcData);
    final haSignal = haResult != null ? haResult['signal'] : 'Neutral';
    final haScore = haSignal == 'Buy'
        ? AppConstants.haBullishScore
        : (haSignal == 'Sell' ? -AppConstants.haBullishScore : 0);

    // SMA 50
    final smaResult = _sma.getLatestSignal(ohlcData);
    final smaSignal = smaResult != null ? smaResult['signal'] : 'Neutral';
    final smaScore = smaSignal == 'Buy'
        ? AppConstants.smaBullishScore
        : (smaSignal == 'Sell' ? -AppConstants.smaBullishScore : 0);

    // SAR
    final sarResult = _sar.getLatestSignal(ohlcData);
    final sarSignal = sarResult != null ? sarResult['signal'] : 'Neutral';
    final sarScore = sarSignal == 'Buy'
        ? AppConstants.sarBullishScore
        : (sarSignal == 'Sell' ? -AppConstants.sarBullishScore : 0);

    // TSI
    final tsiResult = _tsi.getLatestSignal(ohlcData);
    final tsiTrend = tsiResult != null ? tsiResult['trend'] : 'Neutral';
    final tsiSignal = tsiTrend == 'Bullish' ? 'Buy' : (tsiTrend == 'Bearish' ? 'Sell' : 'Neutral');
    final tsiScore = tsiSignal == 'Buy'
        ? AppConstants.tsiBullishScore
        : (tsiSignal == 'Sell' ? -AppConstants.tsiBullishScore : 0);

    // Swing
    final swingResult = _swing.getLatestSignal(ohlcData);
    final swingSignal = swingResult != null ? swingResult['signal'] : 'Neutral';
    final swingScore = swingSignal == 'Buy'
        ? AppConstants.swingBullishScore
        : (swingSignal == 'Sell' ? -AppConstants.swingBullishScore : 0);

    return StockSignalSummary(
      symbol: symbol,
      name: name,
      currentPrice: currentPrice,
      supertrend: IndicatorSignal(
        name: 'SuperTrend',
        signal: stSignal,
        signalPrice: stResult?['signalPrice']?.toDouble(),
        signalDate: stResult?['signalDate'],
        signalTime: stResult?['signalTime'] as String?,
        score: stScore,
      ),
      haMovingAvg: IndicatorSignal(
        name: 'HA Moving Avg',
        signal: haSignal,
        signalPrice: haResult?['signalPrice']?.toDouble(),
        currentValue: haResult?['haMA']?.toDouble(),
        signalDate: haResult?['signalDate'],
        signalTime: haResult?['signalTime'] as String?,
        score: haScore,
      ),
      macd: IndicatorSignal(
        name: 'MACD',
        signal: macdTrend == 'Bullish' ? 'Buy' : (macdTrend == 'Bearish' ? 'Sell' : 'Neutral'),
        signalPrice: macdResult?['signalPrice']?.toDouble(),
        currentValue: macdResult?['macd']?.toDouble(),
        signalDate: macdResult?['signalDate'],
        signalTime: macdResult?['signalTime'] as String?,
        score: macdScore,
      ),
      sar: IndicatorSignal(
        name: 'SAR',
        signal: sarSignal,
        signalPrice: sarResult?['signalPrice']?.toDouble(),
        currentValue: sarResult?['sar']?.toDouble(),
        signalDate: sarResult?['signalDate'],
        signalTime: sarResult?['signalTime'] as String?,
        score: sarScore,
      ),
      tsi: IndicatorSignal(
        name: 'TSI',
        signal: tsiSignal,
        signalPrice: tsiResult?['signalPrice']?.toDouble(),
        currentValue: tsiResult?['tsi']?.toDouble(),
        signalDate: tsiResult?['signalDate'],
        signalTime: tsiResult?['signalTime'] as String?,
        score: tsiScore,
      ),
      sma50: IndicatorSignal(
        name: 'SMA 50',
        signal: smaSignal,
        signalPrice: smaResult?['signalPrice']?.toDouble(),
        currentValue: smaResult?['sma']?.toDouble(),
        signalDate: smaResult?['signalDate'],
        signalTime: smaResult?['signalTime'] as String?,
        score: smaScore,
      ),
      swing: IndicatorSignal(
        name: 'Swing',
        signal: swingSignal,
        signalPrice: swingResult?['signalPrice']?.toDouble(),
        currentValue: swingResult?['supres']?.toDouble(),
        signalDate: swingResult?['signalDate'],
        signalTime: swingResult?['signalTime'] as String?,
        score: swingScore,
      ),
    );
  }

  /// Generate signals for all stocks
  List<StockSignalSummary> generateAllSignals(
    Map<String, List<OhlcData>> stockOhlcData,
    Map<String, double> currentPrices,
    Map<String, String> stockNames,
  ) {
    return stockOhlcData.keys.map((symbol) {
      return generateSignal(
        symbol: symbol,
        name: stockNames[symbol] ?? symbol,
        ohlcData: stockOhlcData[symbol]!,
        currentPrice: currentPrices[symbol] ?? 0,
      );
    }).toList();
  }
}

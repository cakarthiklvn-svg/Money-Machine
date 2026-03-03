class AppConstants {
  // App
  static const String appName = 'Money Machine AI';
  static const String appTagline = 'Indian Stock Market Intelligence';

  // Data source
  static const String dataSource = 'Zerodha Kite Connect';

  // Zerodha Kite Connect
  static const String kiteBaseUrl = 'https://api.kite.trade';
  static const String kiteLoginUrl = 'https://kite.zerodha.com/connect/login';

  // Supported Indices (including ALL STOCKS for local DB)
  static const List<String> supportedIndices = [
    'ALL STOCKS',
    'NIFTY 50',
    'NIFTY BANK',
    'NIFTY IT',
    'NIFTY MIDCAP 50',
    'NIFTY NEXT 50',
  ];

  // Indicator defaults
  static const int supertrendPeriod = 10;
  static const double supertrendMultiplier = 2.0;
  static const int macdFast = 12;
  static const int macdSlow = 26;
  static const int macdSignal = 9;
  static const int smaPeriod = 50;
  static const double sarAcceleration = 0.02;
  static const double sarMaxAcceleration = 0.2;

  // Decision scoring — all indicators score ±1, total 7 indicators
  static const int totalIndicators = 7;
  static const int supertrendBuyScore = 1;
  static const int macdBullishScore = 1;
  static const int haBullishScore = 1;
  static const int smaBullishScore = 1;
  static const int sarBullishScore = 1;
  static const int tsiBullishScore = 1;
  static const int swingBullishScore = 1;

  // Pagination
  static const int defaultPageSize = 20;
}

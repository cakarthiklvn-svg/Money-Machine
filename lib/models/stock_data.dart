/// Represents a single stock's market data
class StockData {
  final String symbol;
  final String name;
  final double open;
  final double high;
  final double low;
  final double prevClose;
  final double lastPrice;
  final double pctChange;
  final double volume;
  final String series;

  StockData({
    required this.symbol,
    required this.name,
    required this.open,
    required this.high,
    required this.low,
    required this.prevClose,
    required this.lastPrice,
    required this.pctChange,
    this.volume = 0,
    this.series = 'EQ',
  });

  bool get isPositive => pctChange >= 0;
  double get change => lastPrice - prevClose;

  factory StockData.fromMap(Map<String, dynamic> map) {
    return StockData(
      symbol: map['symbol'] ?? '',
      name: map['name'] ?? map['symbol'] ?? '',
      open: (map['open'] ?? 0).toDouble(),
      high: (map['high'] ?? 0).toDouble(),
      low: (map['low'] ?? 0).toDouble(),
      prevClose: (map['prevClose'] ?? 0).toDouble(),
      lastPrice: (map['lastPrice'] ?? 0).toDouble(),
      pctChange: (map['pctChange'] ?? 0).toDouble(),
      volume: (map['volume'] ?? 0).toDouble(),
      series: map['series'] ?? 'EQ',
    );
  }

  Map<String, dynamic> toMap() => {
        'symbol': symbol,
        'name': name,
        'open': open,
        'high': high,
        'low': low,
        'prevClose': prevClose,
        'lastPrice': lastPrice,
        'pctChange': pctChange,
        'volume': volume,
        'series': series,
      };

  /// Default demo data (NIFTY 50 subset for backward compat)
  static List<StockData> get demoData => demoIndexStocks['NIFTY 50']!;

  /// Complete stock lists for every supported index
  static Map<String, List<StockData>> get demoIndexStocks => {
    'NIFTY 50': _nifty50,
    'NIFTY BANK': _niftyBank,
    'NIFTY IT': _niftyIT,
    'NIFTY MIDCAP 50': _niftyMidcap50,
    'NIFTY NEXT 50': _niftyNext50,
  };

  // ─── NIFTY 50 ───
  static final List<StockData> _nifty50 = [
    StockData(symbol: 'RELIANCE', name: 'Reliance Industries', open: 2456.0, high: 2489.5, low: 2441.2, prevClose: 2445.3, lastPrice: 2478.9, pctChange: 1.37),
    StockData(symbol: 'TCS', name: 'Tata Consultancy Services', open: 3845.0, high: 3892.0, low: 3830.5, prevClose: 3856.7, lastPrice: 3878.4, pctChange: 0.56),
    StockData(symbol: 'HDFCBANK', name: 'HDFC Bank', open: 1678.0, high: 1695.0, low: 1665.3, prevClose: 1682.4, lastPrice: 1670.5, pctChange: -0.71),
    StockData(symbol: 'INFY', name: 'Infosys', open: 1567.0, high: 1598.0, low: 1560.2, prevClose: 1572.3, lastPrice: 1589.6, pctChange: 1.10),
    StockData(symbol: 'ICICIBANK', name: 'ICICI Bank', open: 1023.0, high: 1045.0, low: 1018.5, prevClose: 1028.7, lastPrice: 1038.2, pctChange: 0.92),
    StockData(symbol: 'HINDUNILVR', name: 'Hindustan Unilever', open: 2567.0, high: 2578.0, low: 2545.3, prevClose: 2570.4, lastPrice: 2552.8, pctChange: -0.68),
    StockData(symbol: 'SBIN', name: 'State Bank of India', open: 623.0, high: 638.5, low: 620.2, prevClose: 625.3, lastPrice: 635.7, pctChange: 1.66),
    StockData(symbol: 'BHARTIARTL', name: 'Bharti Airtel', open: 1234.0, high: 1256.0, low: 1228.5, prevClose: 1240.2, lastPrice: 1248.9, pctChange: 0.70),
    StockData(symbol: 'KOTAKBANK', name: 'Kotak Mahindra Bank', open: 1789.0, high: 1805.0, low: 1775.3, prevClose: 1792.4, lastPrice: 1780.1, pctChange: -0.69),
    StockData(symbol: 'LT', name: 'Larsen & Toubro', open: 3456.0, high: 3502.0, low: 3445.2, prevClose: 3460.3, lastPrice: 3489.7, pctChange: 0.85),
    StockData(symbol: 'WIPRO', name: 'Wipro', open: 456.0, high: 468.0, low: 452.3, prevClose: 458.4, lastPrice: 464.2, pctChange: 1.27),
    StockData(symbol: 'AXISBANK', name: 'Axis Bank', open: 1123.0, high: 1138.0, low: 1115.5, prevClose: 1128.7, lastPrice: 1112.3, pctChange: -1.45),
    StockData(symbol: 'TATAMOTORS', name: 'Tata Motors', open: 678.0, high: 695.0, low: 672.3, prevClose: 680.4, lastPrice: 690.8, pctChange: 1.53),
    StockData(symbol: 'MARUTI', name: 'Maruti Suzuki India', open: 10234.0, high: 10456.0, low: 10198.5, prevClose: 10280.2, lastPrice: 10389.7, pctChange: 1.07),
    StockData(symbol: 'SUNPHARMA', name: 'Sun Pharmaceutical', open: 1345.0, high: 1358.0, low: 1335.2, prevClose: 1348.3, lastPrice: 1340.5, pctChange: -0.58),
    StockData(symbol: 'ITC', name: 'ITC Limited', open: 432.5, high: 438.0, low: 430.1, prevClose: 433.8, lastPrice: 436.2, pctChange: 0.55),
    StockData(symbol: 'BAJFINANCE', name: 'Bajaj Finance', open: 6890.0, high: 6945.0, low: 6860.2, prevClose: 6905.3, lastPrice: 6920.7, pctChange: 0.22),
    StockData(symbol: 'BAJAJFINSV', name: 'Bajaj Finserv', open: 1567.0, high: 1589.0, low: 1555.3, prevClose: 1570.4, lastPrice: 1582.6, pctChange: 0.78),
    StockData(symbol: 'HCLTECH', name: 'HCL Technologies', open: 1456.0, high: 1478.0, low: 1448.5, prevClose: 1460.2, lastPrice: 1472.3, pctChange: 0.83),
    StockData(symbol: 'ASIANPAINT', name: 'Asian Paints', open: 2890.0, high: 2912.0, low: 2878.3, prevClose: 2895.4, lastPrice: 2882.1, pctChange: -0.46),
    StockData(symbol: 'TITAN', name: 'Titan Company', open: 3234.0, high: 3278.0, low: 3220.5, prevClose: 3240.3, lastPrice: 3265.8, pctChange: 0.79),
    StockData(symbol: 'ULTRACEMCO', name: 'UltraTech Cement', open: 9876.0, high: 9945.0, low: 9845.3, prevClose: 9890.4, lastPrice: 9912.5, pctChange: 0.22),
    StockData(symbol: 'TECHM', name: 'Tech Mahindra', open: 1234.0, high: 1258.0, low: 1225.5, prevClose: 1238.3, lastPrice: 1250.7, pctChange: 1.00),
    StockData(symbol: 'NESTLEIND', name: 'Nestle India', open: 2345.0, high: 2367.0, low: 2335.2, prevClose: 2348.4, lastPrice: 2340.6, pctChange: -0.33),
    StockData(symbol: 'TATASTEEL', name: 'Tata Steel', open: 123.5, high: 127.8, low: 122.3, prevClose: 124.2, lastPrice: 126.5, pctChange: 1.85),
    StockData(symbol: 'POWERGRID', name: 'Power Grid Corp', open: 245.0, high: 249.5, low: 243.2, prevClose: 246.3, lastPrice: 248.1, pctChange: 0.73),
    StockData(symbol: 'NTPC', name: 'NTPC Limited', open: 289.0, high: 295.0, low: 287.3, prevClose: 290.4, lastPrice: 293.5, pctChange: 1.07),
    StockData(symbol: 'ADANIENT', name: 'Adani Enterprises', open: 2345.0, high: 2389.0, low: 2330.5, prevClose: 2350.3, lastPrice: 2375.8, pctChange: 1.08),
    StockData(symbol: 'ADANIPORTS', name: 'Adani Ports', open: 890.0, high: 905.0, low: 885.3, prevClose: 892.4, lastPrice: 900.5, pctChange: 0.91),
    StockData(symbol: 'ONGC', name: 'Oil & Natural Gas', open: 178.0, high: 182.5, low: 176.3, prevClose: 179.2, lastPrice: 181.4, pctChange: 1.23),
    StockData(symbol: 'JSWSTEEL', name: 'JSW Steel', open: 789.0, high: 802.0, low: 785.3, prevClose: 791.4, lastPrice: 798.5, pctChange: 0.90),
    StockData(symbol: 'M&M', name: 'Mahindra & Mahindra', open: 1567.0, high: 1589.0, low: 1558.5, prevClose: 1570.3, lastPrice: 1582.7, pctChange: 0.79),
    StockData(symbol: 'COALINDIA', name: 'Coal India', open: 234.0, high: 238.5, low: 232.3, prevClose: 235.2, lastPrice: 237.1, pctChange: 0.81),
    StockData(symbol: 'BPCL', name: 'Bharat Petroleum', open: 345.0, high: 352.0, low: 342.5, prevClose: 347.3, lastPrice: 349.8, pctChange: 0.72),
    StockData(symbol: 'GRASIM', name: 'Grasim Industries', open: 2123.0, high: 2145.0, low: 2110.5, prevClose: 2128.3, lastPrice: 2115.7, pctChange: -0.59),
    StockData(symbol: 'CIPLA', name: 'Cipla', open: 1234.0, high: 1248.0, low: 1228.3, prevClose: 1237.4, lastPrice: 1242.5, pctChange: 0.41),
    StockData(symbol: 'DRREDDY', name: 'Dr. Reddys Labs', open: 5678.0, high: 5720.0, low: 5660.5, prevClose: 5685.3, lastPrice: 5710.2, pctChange: 0.44),
    StockData(symbol: 'EICHERMOT', name: 'Eicher Motors', open: 3890.0, high: 3935.0, low: 3875.3, prevClose: 3895.4, lastPrice: 3918.6, pctChange: 0.60),
    StockData(symbol: 'HEROMOTOCO', name: 'Hero MotoCorp', open: 4123.0, high: 4168.0, low: 4100.5, prevClose: 4130.3, lastPrice: 4155.8, pctChange: 0.62),
    StockData(symbol: 'HINDALCO', name: 'Hindalco Industries', open: 456.0, high: 465.0, low: 453.3, prevClose: 458.4, lastPrice: 462.5, pctChange: 0.89),
    StockData(symbol: 'INDUSINDBK', name: 'IndusInd Bank', open: 1234.0, high: 1245.0, low: 1220.5, prevClose: 1238.3, lastPrice: 1225.7, pctChange: -1.02),
    StockData(symbol: 'DIVISLAB', name: 'Divis Laboratories', open: 3567.0, high: 3598.0, low: 3550.3, prevClose: 3572.4, lastPrice: 3585.6, pctChange: 0.37),
    StockData(symbol: 'BRITANNIA', name: 'Britannia Industries', open: 4890.0, high: 4925.0, low: 4878.5, prevClose: 4895.3, lastPrice: 4910.2, pctChange: 0.30),
    StockData(symbol: 'APOLLOHOSP', name: 'Apollo Hospitals', open: 5678.0, high: 5725.0, low: 5660.3, prevClose: 5685.4, lastPrice: 5702.5, pctChange: 0.30),
    StockData(symbol: 'TATACONSUM', name: 'Tata Consumer Products', open: 890.0, high: 898.0, low: 885.5, prevClose: 892.3, lastPrice: 895.7, pctChange: 0.38),
    StockData(symbol: 'SBILIFE', name: 'SBI Life Insurance', open: 1345.0, high: 1358.0, low: 1338.3, prevClose: 1348.4, lastPrice: 1340.5, pctChange: -0.59),
    StockData(symbol: 'HDFCLIFE', name: 'HDFC Life Insurance', open: 567.0, high: 575.0, low: 563.5, prevClose: 569.3, lastPrice: 572.8, pctChange: 0.61),
    StockData(symbol: 'BAJAJ-AUTO', name: 'Bajaj Auto', open: 5234.0, high: 5278.0, low: 5215.3, prevClose: 5240.4, lastPrice: 5260.5, pctChange: 0.38),
    StockData(symbol: 'SHRIRAMFIN', name: 'Shriram Finance', open: 2345.0, high: 2378.0, low: 2335.5, prevClose: 2350.3, lastPrice: 2365.8, pctChange: 0.66),
    StockData(symbol: 'WIPRO', name: 'Wipro', open: 456.0, high: 468.0, low: 452.3, prevClose: 458.4, lastPrice: 464.2, pctChange: 1.27),
  ];

  // ─── NIFTY BANK ───
  static final List<StockData> _niftyBank = [
    StockData(symbol: 'HDFCBANK', name: 'HDFC Bank', open: 1678.0, high: 1695.0, low: 1665.3, prevClose: 1682.4, lastPrice: 1670.5, pctChange: -0.71),
    StockData(symbol: 'ICICIBANK', name: 'ICICI Bank', open: 1023.0, high: 1045.0, low: 1018.5, prevClose: 1028.7, lastPrice: 1038.2, pctChange: 0.92),
    StockData(symbol: 'KOTAKBANK', name: 'Kotak Mahindra Bank', open: 1789.0, high: 1805.0, low: 1775.3, prevClose: 1792.4, lastPrice: 1780.1, pctChange: -0.69),
    StockData(symbol: 'AXISBANK', name: 'Axis Bank', open: 1123.0, high: 1138.0, low: 1115.5, prevClose: 1128.7, lastPrice: 1112.3, pctChange: -1.45),
    StockData(symbol: 'SBIN', name: 'State Bank of India', open: 623.0, high: 638.5, low: 620.2, prevClose: 625.3, lastPrice: 635.7, pctChange: 1.66),
    StockData(symbol: 'INDUSINDBK', name: 'IndusInd Bank', open: 1234.0, high: 1245.0, low: 1220.5, prevClose: 1238.3, lastPrice: 1225.7, pctChange: -1.02),
    StockData(symbol: 'BANDHANBNK', name: 'Bandhan Bank', open: 198.0, high: 203.5, low: 196.3, prevClose: 199.4, lastPrice: 201.8, pctChange: 1.20),
    StockData(symbol: 'FEDERALBNK', name: 'Federal Bank', open: 156.0, high: 159.5, low: 154.8, prevClose: 157.2, lastPrice: 158.5, pctChange: 0.83),
    StockData(symbol: 'IDFCFIRSTB', name: 'IDFC First Bank', open: 67.5, high: 69.2, low: 66.8, prevClose: 68.0, lastPrice: 68.8, pctChange: 1.18),
    StockData(symbol: 'PNB', name: 'Punjab National Bank', open: 78.5, high: 80.2, low: 77.8, prevClose: 79.0, lastPrice: 79.8, pctChange: 1.01),
    StockData(symbol: 'BANKBARODA', name: 'Bank of Baroda', open: 212.0, high: 216.5, low: 210.3, prevClose: 213.4, lastPrice: 215.2, pctChange: 0.84),
    StockData(symbol: 'AUBANK', name: 'AU Small Finance Bank', open: 578.0, high: 585.0, low: 574.3, prevClose: 580.4, lastPrice: 582.5, pctChange: 0.36),
  ];

  // ─── NIFTY IT ───
  static final List<StockData> _niftyIT = [
    StockData(symbol: 'TCS', name: 'Tata Consultancy Services', open: 3845.0, high: 3892.0, low: 3830.5, prevClose: 3856.7, lastPrice: 3878.4, pctChange: 0.56),
    StockData(symbol: 'INFY', name: 'Infosys', open: 1567.0, high: 1598.0, low: 1560.2, prevClose: 1572.3, lastPrice: 1589.6, pctChange: 1.10),
    StockData(symbol: 'HCLTECH', name: 'HCL Technologies', open: 1456.0, high: 1478.0, low: 1448.5, prevClose: 1460.2, lastPrice: 1472.3, pctChange: 0.83),
    StockData(symbol: 'WIPRO', name: 'Wipro', open: 456.0, high: 468.0, low: 452.3, prevClose: 458.4, lastPrice: 464.2, pctChange: 1.27),
    StockData(symbol: 'TECHM', name: 'Tech Mahindra', open: 1234.0, high: 1258.0, low: 1225.5, prevClose: 1238.3, lastPrice: 1250.7, pctChange: 1.00),
    StockData(symbol: 'LTIM', name: 'LTIMindtree', open: 5123.0, high: 5178.0, low: 5100.5, prevClose: 5130.3, lastPrice: 5165.8, pctChange: 0.69),
    StockData(symbol: 'PERSISTENT', name: 'Persistent Systems', open: 4567.0, high: 4612.0, low: 4545.3, prevClose: 4575.4, lastPrice: 4598.5, pctChange: 0.50),
    StockData(symbol: 'COFORGE', name: 'Coforge', open: 5890.0, high: 5935.0, low: 5870.5, prevClose: 5900.3, lastPrice: 5920.7, pctChange: 0.35),
    StockData(symbol: 'MPHASIS', name: 'Mphasis', open: 2345.0, high: 2378.0, low: 2330.5, prevClose: 2350.4, lastPrice: 2365.2, pctChange: 0.63),
    StockData(symbol: 'LTTS', name: 'L&T Technology Services', open: 4890.0, high: 4925.0, low: 4870.3, prevClose: 4895.4, lastPrice: 4910.5, pctChange: 0.31),
  ];

  // ─── NIFTY MIDCAP 50 ───
  static final List<StockData> _niftyMidcap50 = [
    StockData(symbol: 'MUTHOOTFIN', name: 'Muthoot Finance', open: 1456.0, high: 1478.0, low: 1445.3, prevClose: 1460.4, lastPrice: 1472.5, pctChange: 0.83),
    StockData(symbol: 'VOLTAS', name: 'Voltas', open: 890.0, high: 905.0, low: 885.3, prevClose: 892.4, lastPrice: 900.5, pctChange: 0.91),
    StockData(symbol: 'IPCALAB', name: 'IPCA Laboratories', open: 1123.0, high: 1145.0, low: 1115.5, prevClose: 1128.3, lastPrice: 1138.7, pctChange: 0.92),
    StockData(symbol: 'CUMMINSIND', name: 'Cummins India', open: 1678.0, high: 1698.0, low: 1668.3, prevClose: 1682.4, lastPrice: 1692.5, pctChange: 0.60),
    StockData(symbol: 'ASHOKLEY', name: 'Ashok Leyland', open: 167.0, high: 172.0, low: 165.5, prevClose: 168.3, lastPrice: 170.8, pctChange: 1.49),
    StockData(symbol: 'AUROPHARMA', name: 'Aurobindo Pharma', open: 890.0, high: 905.0, low: 885.3, prevClose: 892.4, lastPrice: 898.5, pctChange: 0.68),
    StockData(symbol: 'ASTRAL', name: 'Astral', open: 1890.0, high: 1912.0, low: 1878.5, prevClose: 1895.3, lastPrice: 1885.7, pctChange: -0.51),
    StockData(symbol: 'BHEL', name: 'Bharat Heavy Electricals', open: 234.0, high: 240.0, low: 232.3, prevClose: 235.4, lastPrice: 238.5, pctChange: 1.32),
    StockData(symbol: 'CANBK', name: 'Canara Bank', open: 98.5, high: 101.2, low: 97.8, prevClose: 99.2, lastPrice: 100.5, pctChange: 1.31),
    StockData(symbol: 'CONCOR', name: 'Container Corp of India', open: 789.0, high: 798.0, low: 785.3, prevClose: 791.4, lastPrice: 795.5, pctChange: 0.52),
    StockData(symbol: 'CROMPTON', name: 'Crompton Greaves CE', open: 345.0, high: 352.0, low: 342.5, prevClose: 347.3, lastPrice: 350.2, pctChange: 0.83),
    StockData(symbol: 'ESCORTS', name: 'Escorts Kubota', open: 3234.0, high: 3268.0, low: 3220.5, prevClose: 3240.3, lastPrice: 3255.8, pctChange: 0.48),
    StockData(symbol: 'GMRINFRA', name: 'GMR Airports Infra', open: 78.5, high: 80.2, low: 77.8, prevClose: 79.0, lastPrice: 79.8, pctChange: 1.01),
    StockData(symbol: 'GODREJCP', name: 'Godrej Consumer Products', open: 1123.0, high: 1138.0, low: 1115.5, prevClose: 1128.3, lastPrice: 1120.7, pctChange: -0.67),
    StockData(symbol: 'GODREJPROP', name: 'Godrej Properties', open: 2123.0, high: 2158.0, low: 2110.5, prevClose: 2130.3, lastPrice: 2148.5, pctChange: 0.85),
    StockData(symbol: 'GUJGASLTD', name: 'Gujarat Gas', open: 456.0, high: 463.0, low: 452.3, prevClose: 458.4, lastPrice: 460.5, pctChange: 0.46),
    StockData(symbol: 'HAL', name: 'Hindustan Aeronautics', open: 3456.0, high: 3512.0, low: 3440.5, prevClose: 3462.3, lastPrice: 3498.7, pctChange: 1.05),
    StockData(symbol: 'HONAUT', name: 'Honeywell Automation', open: 45678.0, high: 46012.0, low: 45500.5, prevClose: 45720.3, lastPrice: 45890.5, pctChange: 0.37),
    StockData(symbol: 'IDFCFIRSTB', name: 'IDFC First Bank', open: 67.5, high: 69.2, low: 66.8, prevClose: 68.0, lastPrice: 68.8, pctChange: 1.18),
    StockData(symbol: 'INDIANB', name: 'Indian Bank', open: 456.0, high: 463.0, low: 453.5, prevClose: 458.2, lastPrice: 461.3, pctChange: 0.68),
    StockData(symbol: 'IOC', name: 'Indian Oil Corp', open: 123.0, high: 126.5, low: 122.3, prevClose: 124.2, lastPrice: 125.8, pctChange: 1.29),
    StockData(symbol: 'IRCTC', name: 'IRCTC', open: 890.0, high: 905.0, low: 885.3, prevClose: 892.4, lastPrice: 898.5, pctChange: 0.68),
    StockData(symbol: 'JUBLFOOD', name: 'Jubilant FoodWorks', open: 567.0, high: 575.0, low: 563.5, prevClose: 569.3, lastPrice: 572.8, pctChange: 0.61),
    StockData(symbol: 'L&TFH', name: 'L&T Finance', open: 123.0, high: 126.0, low: 122.5, prevClose: 124.0, lastPrice: 125.5, pctChange: 1.21),
    StockData(symbol: 'LICHSGFIN', name: 'LIC Housing Finance', open: 456.0, high: 463.0, low: 453.5, prevClose: 458.4, lastPrice: 460.8, pctChange: 0.52),
    StockData(symbol: 'LUPIN', name: 'Lupin', open: 1567.0, high: 1585.0, low: 1555.5, prevClose: 1570.3, lastPrice: 1580.5, pctChange: 0.65),
    StockData(symbol: 'MANAPPURAM', name: 'Manappuram Finance', open: 178.0, high: 182.5, low: 176.3, prevClose: 179.2, lastPrice: 181.4, pctChange: 1.23),
    StockData(symbol: 'MARICO', name: 'Marico', open: 567.0, high: 575.0, low: 563.5, prevClose: 569.3, lastPrice: 572.2, pctChange: 0.51),
    StockData(symbol: 'MFSL', name: 'Max Financial Services', open: 890.0, high: 905.0, low: 885.5, prevClose: 893.2, lastPrice: 900.5, pctChange: 0.82),
    StockData(symbol: 'MGL', name: 'Mahanagar Gas', open: 1234.0, high: 1248.0, low: 1225.5, prevClose: 1238.3, lastPrice: 1242.5, pctChange: 0.34),
    StockData(symbol: 'MOTHERSON', name: 'Samvardhana Motherson', open: 123.0, high: 126.0, low: 122.2, prevClose: 124.2, lastPrice: 125.3, pctChange: 0.89),
    StockData(symbol: 'NAM-INDIA', name: 'Nippon Life AMC', open: 345.0, high: 352.0, low: 342.5, prevClose: 347.3, lastPrice: 350.5, pctChange: 0.92),
    StockData(symbol: 'NATIONALUM', name: 'National Aluminium', open: 98.5, high: 101.0, low: 97.8, prevClose: 99.2, lastPrice: 100.2, pctChange: 1.01),
    StockData(symbol: 'NMDC', name: 'NMDC', open: 167.0, high: 170.5, low: 165.5, prevClose: 168.3, lastPrice: 169.8, pctChange: 0.89),
    StockData(symbol: 'OBEROIRLTY', name: 'Oberoi Realty', open: 1345.0, high: 1365.0, low: 1338.5, prevClose: 1348.3, lastPrice: 1358.5, pctChange: 0.76),
    StockData(symbol: 'OFSS', name: 'Oracle Financial Services', open: 4567.0, high: 4612.0, low: 4550.5, prevClose: 4575.4, lastPrice: 4595.5, pctChange: 0.44),
    StockData(symbol: 'PAGEIND', name: 'Page Industries', open: 38901.0, high: 39234.0, low: 38750.5, prevClose: 38950.3, lastPrice: 39100.5, pctChange: 0.39),
    StockData(symbol: 'PEL', name: 'Piramal Enterprises', open: 890.0, high: 905.0, low: 885.5, prevClose: 893.4, lastPrice: 898.5, pctChange: 0.57),
    StockData(symbol: 'PETRONET', name: 'Petronet LNG', open: 234.0, high: 238.5, low: 232.3, prevClose: 235.4, lastPrice: 237.2, pctChange: 0.76),
    StockData(symbol: 'PFC', name: 'Power Finance Corp', open: 345.0, high: 352.0, low: 342.5, prevClose: 347.3, lastPrice: 350.8, pctChange: 1.01),
    StockData(symbol: 'POLYCAB', name: 'Polycab India', open: 5234.0, high: 5278.0, low: 5215.5, prevClose: 5240.3, lastPrice: 5265.5, pctChange: 0.48),
    StockData(symbol: 'RECLTD', name: 'REC Limited', open: 456.0, high: 463.0, low: 453.5, prevClose: 458.4, lastPrice: 461.5, pctChange: 0.68),
    StockData(symbol: 'SAIL', name: 'Steel Authority of India', open: 98.5, high: 101.0, low: 97.3, prevClose: 99.2, lastPrice: 100.5, pctChange: 1.31),
    StockData(symbol: 'SUPREMEIND', name: 'Supreme Industries', open: 4567.0, high: 4598.0, low: 4545.5, prevClose: 4572.3, lastPrice: 4585.5, pctChange: 0.29),
    StockData(symbol: 'TATAPOWER', name: 'Tata Power', open: 345.0, high: 352.0, low: 342.5, prevClose: 347.3, lastPrice: 350.8, pctChange: 1.01),
    StockData(symbol: 'TORNTPHARM', name: 'Torrent Pharmaceuticals', open: 2345.0, high: 2378.0, low: 2335.5, prevClose: 2350.3, lastPrice: 2368.5, pctChange: 0.77),
    StockData(symbol: 'TRENT', name: 'Trent', open: 4890.0, high: 4935.0, low: 4875.5, prevClose: 4895.3, lastPrice: 4920.5, pctChange: 0.51),
    StockData(symbol: 'UPL', name: 'UPL', open: 456.0, high: 463.0, low: 452.5, prevClose: 458.4, lastPrice: 460.5, pctChange: 0.46),
    StockData(symbol: 'VEDL', name: 'Vedanta', open: 345.0, high: 355.0, low: 342.5, prevClose: 347.3, lastPrice: 352.5, pctChange: 1.50),
    StockData(symbol: 'ZYDUSLIFE', name: 'Zydus Lifesciences', open: 567.0, high: 575.0, low: 563.5, prevClose: 569.3, lastPrice: 572.5, pctChange: 0.56),
  ];

  // ─── NIFTY NEXT 50 ───
  static final List<StockData> _niftyNext50 = [
    StockData(symbol: 'ABB', name: 'ABB India', open: 4567.0, high: 4612.0, low: 4545.3, prevClose: 4575.4, lastPrice: 4598.5, pctChange: 0.50),
    StockData(symbol: 'AMBUJACEM', name: 'Ambuja Cements', open: 567.0, high: 575.0, low: 563.5, prevClose: 569.3, lastPrice: 572.8, pctChange: 0.61),
    StockData(symbol: 'DMART', name: 'Avenue Supermarts', open: 3890.0, high: 3935.0, low: 3875.5, prevClose: 3895.3, lastPrice: 3918.5, pctChange: 0.60),
    StockData(symbol: 'BERGEPAINT', name: 'Berger Paints India', open: 567.0, high: 575.0, low: 563.5, prevClose: 569.3, lastPrice: 565.8, pctChange: -0.61),
    StockData(symbol: 'BOSCHLTD', name: 'Bosch', open: 19234.0, high: 19456.0, low: 19100.5, prevClose: 19280.3, lastPrice: 19389.5, pctChange: 0.57),
    StockData(symbol: 'CHOLAFIN', name: 'Cholamandalam Investment', open: 1234.0, high: 1258.0, low: 1225.5, prevClose: 1238.3, lastPrice: 1250.5, pctChange: 0.99),
    StockData(symbol: 'COLPAL', name: 'Colgate-Palmolive', open: 2567.0, high: 2590.0, low: 2555.5, prevClose: 2572.3, lastPrice: 2582.5, pctChange: 0.40),
    StockData(symbol: 'DLF', name: 'DLF', open: 678.0, high: 690.0, low: 672.5, prevClose: 680.3, lastPrice: 685.5, pctChange: 0.76),
    StockData(symbol: 'GAIL', name: 'GAIL India', open: 145.0, high: 148.5, low: 143.5, prevClose: 146.2, lastPrice: 147.8, pctChange: 1.09),
    StockData(symbol: 'HAVELLS', name: 'Havells India', open: 1456.0, high: 1478.0, low: 1445.5, prevClose: 1460.3, lastPrice: 1472.5, pctChange: 0.84),
    StockData(symbol: 'ICICIPRULI', name: 'ICICI Prudential Life', open: 567.0, high: 575.0, low: 563.5, prevClose: 569.3, lastPrice: 572.5, pctChange: 0.56),
    StockData(symbol: 'ICICIGI', name: 'ICICI Lombard GI', open: 1456.0, high: 1472.0, low: 1448.5, prevClose: 1460.3, lastPrice: 1465.5, pctChange: 0.36),
    StockData(symbol: 'INDUSTOWER', name: 'Indus Towers', open: 234.0, high: 238.5, low: 232.3, prevClose: 235.4, lastPrice: 237.2, pctChange: 0.76),
    StockData(symbol: 'INDIGO', name: 'InterGlobe Aviation', open: 3890.0, high: 3935.0, low: 3875.5, prevClose: 3895.3, lastPrice: 3920.5, pctChange: 0.65),
    StockData(symbol: 'JIOFIN', name: 'Jio Financial Services', open: 234.0, high: 238.5, low: 232.3, prevClose: 235.4, lastPrice: 237.5, pctChange: 0.89),
    StockData(symbol: 'LICI', name: 'Life Insurance Corp', open: 890.0, high: 905.0, low: 885.5, prevClose: 893.4, lastPrice: 900.5, pctChange: 0.79),
    StockData(symbol: 'LODHA', name: 'Macrotech Developers', open: 1234.0, high: 1258.0, low: 1225.5, prevClose: 1238.3, lastPrice: 1250.5, pctChange: 0.99),
    StockData(symbol: 'MAXHEALTH', name: 'Max Healthcare', open: 789.0, high: 798.0, low: 785.5, prevClose: 791.3, lastPrice: 795.5, pctChange: 0.53),
    StockData(symbol: 'NAUKRI', name: 'Info Edge India', open: 5890.0, high: 5935.0, low: 5870.5, prevClose: 5900.3, lastPrice: 5920.5, pctChange: 0.34),
    StockData(symbol: 'PEL', name: 'Piramal Enterprises', open: 890.0, high: 905.0, low: 885.5, prevClose: 893.4, lastPrice: 898.5, pctChange: 0.57),
    StockData(symbol: 'PIDILITIND', name: 'Pidilite Industries', open: 2890.0, high: 2912.0, low: 2878.5, prevClose: 2895.3, lastPrice: 2905.5, pctChange: 0.35),
    StockData(symbol: 'PIIND', name: 'PI Industries', open: 3567.0, high: 3598.0, low: 3550.5, prevClose: 3572.3, lastPrice: 3585.5, pctChange: 0.37),
    StockData(symbol: 'SIEMENS', name: 'Siemens', open: 4234.0, high: 4278.0, low: 4218.5, prevClose: 4240.3, lastPrice: 4265.5, pctChange: 0.59),
    StockData(symbol: 'SRF', name: 'SRF', open: 2345.0, high: 2378.0, low: 2330.5, prevClose: 2350.3, lastPrice: 2365.5, pctChange: 0.65),
    StockData(symbol: 'TATACOMM', name: 'Tata Communications', open: 1678.0, high: 1698.0, low: 1668.5, prevClose: 1682.3, lastPrice: 1692.5, pctChange: 0.61),
    StockData(symbol: 'TORNTPOWER', name: 'Torrent Power', open: 678.0, high: 690.0, low: 675.5, prevClose: 680.3, lastPrice: 685.5, pctChange: 0.76),
    StockData(symbol: 'TVSMOTOR', name: 'TVS Motor Company', open: 1890.0, high: 1912.0, low: 1878.5, prevClose: 1895.3, lastPrice: 1905.5, pctChange: 0.54),
    StockData(symbol: 'UNIONBANK', name: 'Union Bank of India', open: 112.0, high: 115.5, low: 111.2, prevClose: 113.2, lastPrice: 114.5, pctChange: 1.15),
    StockData(symbol: 'ZOMATO', name: 'Zomato', open: 178.0, high: 182.5, low: 176.5, prevClose: 179.3, lastPrice: 181.5, pctChange: 1.23),
    StockData(symbol: 'ACC', name: 'ACC', open: 2234.0, high: 2258.0, low: 2220.5, prevClose: 2238.3, lastPrice: 2248.5, pctChange: 0.46),
    StockData(symbol: 'ATGL', name: 'Adani Total Gas', open: 678.0, high: 690.0, low: 672.5, prevClose: 680.3, lastPrice: 685.5, pctChange: 0.76),
    StockData(symbol: 'BALKRISIND', name: 'Balkrishna Industries', open: 2567.0, high: 2590.0, low: 2555.5, prevClose: 2572.3, lastPrice: 2582.5, pctChange: 0.40),
    StockData(symbol: 'BEL', name: 'Bharat Electronics', open: 156.0, high: 159.5, low: 154.8, prevClose: 157.2, lastPrice: 158.5, pctChange: 0.83),
    StockData(symbol: 'BIOCON', name: 'Biocon', open: 234.0, high: 238.5, low: 232.3, prevClose: 235.4, lastPrice: 237.5, pctChange: 0.89),
    StockData(symbol: 'CANBK', name: 'Canara Bank', open: 98.5, high: 101.2, low: 97.8, prevClose: 99.2, lastPrice: 100.5, pctChange: 1.31),
    StockData(symbol: 'CGPOWER', name: 'CG Power & Ind Solutions', open: 456.0, high: 465.0, low: 453.5, prevClose: 458.4, lastPrice: 462.5, pctChange: 0.89),
    StockData(symbol: 'DABUR', name: 'Dabur India', open: 567.0, high: 575.0, low: 563.5, prevClose: 569.3, lastPrice: 565.5, pctChange: -0.67),
    StockData(symbol: 'DIXON', name: 'Dixon Technologies', open: 5890.0, high: 5935.0, low: 5870.5, prevClose: 5900.3, lastPrice: 5925.5, pctChange: 0.43),
    StockData(symbol: 'IRFC', name: 'Indian Railway Finance', open: 123.0, high: 126.5, low: 122.3, prevClose: 124.2, lastPrice: 125.5, pctChange: 1.05),
    StockData(symbol: 'JINDALSTEL', name: 'Jindal Steel & Power', open: 678.0, high: 690.0, low: 675.5, prevClose: 680.3, lastPrice: 688.5, pctChange: 1.21),
    StockData(symbol: 'MAZDOCK', name: 'Mazagon Dock Shipbuilders', open: 3234.0, high: 3278.0, low: 3218.5, prevClose: 3240.3, lastPrice: 3268.5, pctChange: 0.87),
    StockData(symbol: 'NHPC', name: 'NHPC', open: 67.5, high: 69.0, low: 66.8, prevClose: 68.0, lastPrice: 68.5, pctChange: 0.74),
    StockData(symbol: 'PAYTM', name: 'One97 Communications', open: 678.0, high: 690.0, low: 672.5, prevClose: 680.3, lastPrice: 685.5, pctChange: 0.76),
    StockData(symbol: 'POWERGRID', name: 'Power Grid Corp', open: 245.0, high: 249.5, low: 243.2, prevClose: 246.3, lastPrice: 248.1, pctChange: 0.73),
    StockData(symbol: 'SHREECEM', name: 'Shree Cement', open: 26789.0, high: 27012.0, low: 26700.5, prevClose: 26830.3, lastPrice: 26920.5, pctChange: 0.34),
    StockData(symbol: 'SOLARINDS', name: 'Solar Industries India', open: 7890.0, high: 7935.0, low: 7870.5, prevClose: 7900.3, lastPrice: 7920.5, pctChange: 0.26),
    StockData(symbol: 'SONACOMS', name: 'Sona BLW Precision', open: 567.0, high: 575.0, low: 563.5, prevClose: 569.3, lastPrice: 572.5, pctChange: 0.56),
    StockData(symbol: 'TATAELXSI', name: 'Tata Elxsi', open: 6890.0, high: 6935.0, low: 6870.5, prevClose: 6900.3, lastPrice: 6920.5, pctChange: 0.29),
    StockData(symbol: 'VBL', name: 'Varun Beverages', open: 1456.0, high: 1478.0, low: 1445.5, prevClose: 1460.3, lastPrice: 1472.5, pctChange: 0.84),
    StockData(symbol: 'YESBANK', name: 'Yes Bank', open: 23.5, high: 24.2, low: 23.2, prevClose: 23.8, lastPrice: 24.0, pctChange: 0.84),
  ];
}

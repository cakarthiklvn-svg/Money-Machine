import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;

/// CSV/Excel export utility — saves to Desktop on Windows
class CsvExporter {
  /// Export stock list data as CSV
  static Future<void> exportStocks(List<Map<String, dynamic>> stocks, {String filename = 'stocks'}) async {
    final headers = ['Symbol', 'Name', 'Open', 'High', 'Low', 'Prev Close', 'Price', '% Change'];
    final rows = stocks.map((s) => [
      s['symbol'] ?? '',
      s['name'] ?? '',
      s['open'] ?? 0,
      s['high'] ?? 0,
      s['low'] ?? 0,
      s['prevClose'] ?? 0,
      s['lastPrice'] ?? 0,
      s['pctChange'] ?? 0,
    ]).toList();

    await _saveCsv([headers, ...rows], filename);
  }

  /// Export watchlist data as CSV
  static Future<void> exportWatchlist(String watchlistName, List<Map<String, dynamic>> stocks) async {
    final headers = ['Symbol', 'Price', 'Signal', 'Score', 'Decision'];
    final rows = stocks.map((s) => [
      s['symbol'] ?? '',
      s['price'] ?? 0,
      s['signal'] ?? '',
      s['score'] ?? 0,
      s['decision'] ?? '',
    ]).toList();

    await _saveCsv([headers, ...rows], 'watchlist_$watchlistName');
  }

  /// Export signal summary data as CSV (7 indicators)
  static Future<void> exportSignals(List<Map<String, dynamic>> signals, {String filename = 'signals'}) async {
    final headers = [
      'Symbol', 'Price', 'SuperTrend', 'ST Date',
      'HA MA', 'HA Date', 'MACD', 'MACD Date',
      'SAR', 'SAR Date', 'TSI', 'TSI Date',
      'SMA 50', 'SMA Date', 'Swing', 'Swing Date',
      'Score', 'Decision',
    ];
    final rows = signals.map((s) => [
      s['symbol'] ?? '',
      s['price'] ?? 0,
      s['supertrend'] ?? '',
      s['stDate'] ?? '',
      s['haMA'] ?? '',
      s['haDate'] ?? '',
      s['macd'] ?? '',
      s['macdDate'] ?? '',
      s['sar'] ?? '',
      s['sarDate'] ?? '',
      s['tsi'] ?? '',
      s['tsiDate'] ?? '',
      s['sma50'] ?? '',
      s['smaDate'] ?? '',
      s['swing'] ?? '',
      s['swingDate'] ?? '',
      s['score'] ?? 0,
      s['decision'] ?? '',
    ]).toList();

    await _saveCsv([headers, ...rows], filename);
  }

  /// Get the last exported file path (for showing in UI)
  static String? lastExportedPath;

  /// Convert rows to CSV string
  static String _toCsv(List<List<dynamic>> rows) {
    return rows.map((row) {
      return row.map((cell) {
        final s = cell.toString();
        // Escape cells with commas, quotes, or newlines
        if (s.contains(',') || s.contains('"') || s.contains('\n')) {
          return '"${s.replaceAll('"', '""')}"';
        }
        return s;
      }).join(',');
    }).join('\n');
  }

  /// Save CSV to Desktop folder (Windows) or Documents
  static Future<void> _saveCsv(List<List<dynamic>> rows, String filename) async {
    final csvData = _toCsv(rows);
    // Add BOM for Excel compatibility
    final content = '\uFEFF$csvData';

    // Determine export directory — Desktop on Windows
    final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'] ?? '.';
    final exportDir = Directory(p.join(home, 'Desktop'));
    if (!exportDir.existsSync()) {
      await exportDir.create(recursive: true);
    }

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final filePath = p.join(exportDir.path, '${filename}_$timestamp.csv');

    final file = File(filePath);
    await file.writeAsString(content, encoding: utf8);

    lastExportedPath = filePath;
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../config/constants.dart';
import '../../config/routes.dart';
import '../../providers/market_provider.dart';
import '../../utils/formatters.dart';
import '../../utils/csv_exporter.dart';

class StockListScreen extends StatefulWidget {
  const StockListScreen({super.key});

  @override
  State<StockListScreen> createState() => _StockListScreenState();
}

class _StockListScreenState extends State<StockListScreen> {
  String _searchQuery = '';
  String _sortColumn = 'symbol';
  bool _sortAscending = true;
  int _currentPage = 0;
  final int _pageSize = AppConstants.defaultPageSize;

  @override
  Widget build(BuildContext context) {
    final market = context.watch<MarketProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Filter stocks by search
    var filteredStocks = market.stocks.where((s) {
      final q = _searchQuery.toLowerCase();
      return s.symbol.toLowerCase().contains(q) ||
          s.name.toLowerCase().contains(q);
    }).toList();

    // Sort
    filteredStocks.sort((a, b) {
      int result;
      switch (_sortColumn) {
        case 'symbol':
          result = a.symbol.compareTo(b.symbol);
          break;
        case 'lastPrice':
          result = a.lastPrice.compareTo(b.lastPrice);
          break;
        case 'pctChange':
          result = a.pctChange.compareTo(b.pctChange);
          break;
        case 'open':
          result = a.open.compareTo(b.open);
          break;
        case 'high':
          result = a.high.compareTo(b.high);
          break;
        case 'low':
          result = a.low.compareTo(b.low);
          break;
        default:
          result = a.symbol.compareTo(b.symbol);
      }
      return _sortAscending ? result : -result;
    });

    // Paginate
    final totalPages = (filteredStocks.length / _pageSize).ceil();
    final pagedStocks = filteredStocks
        .skip(_currentPage * _pageSize)
        .take(_pageSize)
        .toList();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Index-wise Stock Movement',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
              ),
              ElevatedButton.icon(
                onPressed: () async {
                  await CsvExporter.exportStocks(
                    filteredStocks.map((s) => {
                      'symbol': s.symbol,
                      'name': s.name,
                      'open': s.open,
                      'high': s.high,
                      'low': s.low,
                      'prevClose': s.prevClose,
                      'lastPrice': s.lastPrice,
                      'pctChange': s.pctChange,
                    }).toList(),
                    filename: 'stocks_${market.selectedIndex.replaceAll(' ', '_')}',
                  );
                },
                icon: const Icon(Icons.download, size: 16),
                label: const Text('Export CSV'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  textStyle: const TextStyle(fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Controls row
          Row(
            children: [
              // Index Dropdown
              Expanded(
                flex: 2,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.darkCard : AppColors.lightCard,
                    borderRadius: BorderRadius.circular(12),
                    border: isDark
                        ? Border.all(color: AppColors.darkCardBorder)
                        : null,
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: market.selectedIndex,
                      isExpanded: true,
                      items: AppConstants.supportedIndices
                          .map((idx) => DropdownMenuItem(
                                value: idx,
                                child: Text(idx, style: const TextStyle(fontSize: 14)),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) market.setSelectedIndex(v);
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Search
              Expanded(
                flex: 3,
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Search stocks...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                        vertical: 12, horizontal: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                    filled: true,
                    fillColor: isDark ? AppColors.darkCard : AppColors.lightBg,
                  ),
                  onChanged: (v) => setState(() {
                    _searchQuery = v;
                    _currentPage = 0;
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Table with Frozen Header
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: isDark ? AppColors.darkCard : AppColors.lightCard,
                borderRadius: BorderRadius.circular(16),
                border: isDark
                    ? Border.all(color: AppColors.darkCardBorder)
                    : null,
                boxShadow: isDark
                    ? null
                    : [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 10,
                        ),
                      ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Column(
                  children: [
                    // FROZEN HEADER
                    Container(
                      color: isDark ? AppColors.darkBg.withOpacity(0.5) : AppColors.lightBg,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _frozenHeaderCell('Stock', 120),
                            _frozenHeaderCell('Open', 90),
                            _frozenHeaderCell('High', 90),
                            _frozenHeaderCell('Low', 90),
                            _frozenHeaderCell('Prev Close', 100),
                            _frozenHeaderCell('Price', 100),
                            _frozenHeaderCell('% Change', 100),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    // SCROLLABLE DATA ROWS
                    Expanded(
                      child: SingleChildScrollView(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Column(
                            children: pagedStocks.map((stock) {
                              return Container(
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: isDark ? AppColors.darkCardBorder : Colors.grey[200]!,
                                      width: 0.5,
                                    ),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    // Stock symbol (clickable)
                                    SizedBox(
                                      width: 120,
                                      height: 44,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 10),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: InkWell(
                                            onTap: () {
                                              Navigator.pushNamed(context, AppRoutes.stockDetail, arguments: stock.symbol);
                                            },
                                            child: Text(
                                              stock.symbol,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                                color: isDark ? AppColors.neon : AppColors.accent,
                                                decoration: TextDecoration.underline,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    _frozenDataCell(Formatters.number(stock.open), 90),
                                    _frozenDataCell(Formatters.number(stock.high), 90),
                                    _frozenDataCell(Formatters.number(stock.low), 90),
                                    _frozenDataCell(Formatters.number(stock.prevClose), 100),
                                    _frozenDataCell(Formatters.number(stock.lastPrice), 100, bold: true),
                                    // % Change with colored badge
                                    SizedBox(
                                      width: 100,
                                      height: 44,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 8),
                                        child: Align(
                                          alignment: Alignment.centerLeft,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: stock.isPositive ? AppColors.profitBg : AppColors.lossBg,
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              Formatters.percent(stock.pctChange),
                                              style: TextStyle(
                                                color: stock.isPositive ? AppColors.profit : AppColors.loss,
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Pagination
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Showing ${_currentPage * _pageSize + 1}-${(_currentPage * _pageSize + pagedStocks.length)} of ${filteredStocks.length}',
                style: TextStyle(
                  fontSize: 13,
                  color: isDark
                      ? AppColors.darkSubtext
                      : AppColors.lightSubtext,
                ),
              ),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left),
                    onPressed: _currentPage > 0
                        ? () => setState(() => _currentPage--)
                        : null,
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.accent : AppColors.neon,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${_currentPage + 1} / $totalPages',
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 13),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right),
                    onPressed: _currentPage < totalPages - 1
                        ? () => setState(() => _currentPage++)
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _frozenHeaderCell(String text, double width) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Text(
          text,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ),
    );
  }

  Widget _frozenDataCell(String text, double width, {bool bold = false}) {
    return SizedBox(
      width: width,
      height: 44,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            text,
            style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w600 : FontWeight.normal),
          ),
        ),
      ),
    );
  }
}

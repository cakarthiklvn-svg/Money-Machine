import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../config/theme.dart';
import '../../providers/market_provider.dart';
import '../../utils/formatters.dart';

class AdvanceDeclineScreen extends StatefulWidget {
  const AdvanceDeclineScreen({super.key});

  @override
  State<AdvanceDeclineScreen> createState() => _AdvanceDeclineScreenState();
}

class _AdvanceDeclineScreenState extends State<AdvanceDeclineScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MarketProvider>().startAdvanceDeclineRefresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final market = context.watch<MarketProvider>();
    final data = market.advanceDecline;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (data == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Advance & Decline',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Auto-refreshes every 2 minutes',
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark
                          ? AppColors.darkSubtext
                          : AppColors.lightSubtext,
                    ),
                  ),
                ],
              ),
              Text(
                'Updated ${Formatters.time(data.updatedAt)}',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark
                      ? AppColors.darkSubtext
                      : AppColors.lightSubtext,
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Pre-Open Market Section
          _SectionHeader(
            title: 'Pre-Open Market',
            icon: Icons.schedule,
            isDark: isDark,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _NumberCard(
                label: 'Advance',
                value: data.preOpenAdvance,
                color: AppColors.profit,
                icon: Icons.trending_up,
                isDark: isDark,
              ),
              const SizedBox(width: 12),
              _NumberCard(
                label: 'Decline',
                value: data.preOpenDecline,
                color: AppColors.loss,
                icon: Icons.trending_down,
                isDark: isDark,
              ),
              const SizedBox(width: 12),
              _NumberCard(
                label: 'Unchanged',
                value: data.preOpenUnchanged,
                color: AppColors.neutral,
                icon: Icons.trending_flat,
                isDark: isDark,
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Regular Market Section
          _SectionHeader(
            title: 'Regular Market',
            icon: Icons.show_chart,
            isDark: isDark,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _NumberCard(
                label: 'Advance',
                value: data.marketAdvance,
                color: AppColors.profit,
                icon: Icons.trending_up,
                isDark: isDark,
              ),
              const SizedBox(width: 12),
              _NumberCard(
                label: 'Decline',
                value: data.marketDecline,
                color: AppColors.loss,
                icon: Icons.trending_down,
                isDark: isDark,
              ),
              const SizedBox(width: 12),
              _NumberCard(
                label: 'Unchanged',
                value: data.unchanged,
                color: AppColors.neutral,
                icon: Icons.trending_flat,
                isDark: isDark,
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Summary Table
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkCard : AppColors.lightCard,
              borderRadius: BorderRadius.circular(14),
              border: isDark
                  ? Border.all(color: AppColors.darkCardBorder)
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Summary',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const SizedBox(height: 12),
                _SummaryRow(
                  label: 'Total Stocks',
                  preOpen: data.preOpenAdvance + data.preOpenDecline + data.preOpenUnchanged,
                  regular: data.totalStocks,
                  isDark: isDark,
                ),
                const Divider(height: 16),
                _SummaryRow(
                  label: 'Advancing',
                  preOpen: data.preOpenAdvance,
                  regular: data.marketAdvance,
                  isDark: isDark,
                  color: AppColors.profit,
                ),
                const Divider(height: 16),
                _SummaryRow(
                  label: 'Declining',
                  preOpen: data.preOpenDecline,
                  regular: data.marketDecline,
                  isDark: isDark,
                  color: AppColors.loss,
                ),
                const Divider(height: 16),
                _SummaryRow(
                  label: 'Unchanged',
                  preOpen: data.preOpenUnchanged,
                  regular: data.unchanged,
                  isDark: isDark,
                  color: AppColors.neutral,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool isDark;

  const _SectionHeader({
    required this.title,
    required this.icon,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 20, color: isDark ? AppColors.neon : AppColors.accent),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }
}

class _NumberCard extends StatelessWidget {
  final String label;
  final int value;
  final Color color;
  final IconData icon;
  final bool isDark;

  const _NumberCard({
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? AppColors.darkCard : AppColors.lightCard,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 8),
            Text(
              '$value',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final int preOpen;
  final int regular;
  final bool isDark;
  final Color? color;

  const _SummaryRow({
    required this.label,
    required this.preOpen,
    required this.regular,
    required this.isDark,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final textColor = color ?? (isDark ? AppColors.darkText : AppColors.lightText);
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: isDark ? AppColors.darkSubtext : AppColors.lightSubtext,
            ),
          ),
        ),
        Expanded(
          flex: 2,
          child: Text(
            '$preOpen',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
        ),
        Expanded(
          flex: 2,
          child: Text(
            '$regular',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: textColor,
            ),
          ),
        ),
      ],
    );
  }
}

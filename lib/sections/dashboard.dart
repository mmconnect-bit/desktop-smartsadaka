import 'package:material_ui/material_ui.dart';

import '../ui/data_grid.dart';
import '../ui/fmt.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Website: Dashboard (dashboard.admin).
class DashboardSection extends StatelessWidget {
  const DashboardSection({super.key});

  @override
  Widget build(BuildContext context) {
    return ApiPage(
      path: '/dashboard/admin',
      builder: (context, d, ctl) {
        final from = dateOf(d['from']), to = dateOf(d['to']);
        final totals = mapOf(d['contributionTotals']);
        final reports = listOf(d['contributionReports']);
        final accounts = listOf(d['accountContributions']);
        final months = listOf(d['months']);
        final trend = (d['monthlyTrend'] as List? ?? const []).map(mapOf).toList();
        final query = {'from_date': from == null ? null : ymd(from), 'to_date': to == null ? null : ymd(to), 'payment_method': d['paymentMethod']};

        return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          SectionHeader('Dashboard', subtitle: '${day(from)} - ${day(to)}', actions: [
            DateRangeButton(
              from: from,
              to: to,
              onChanged: (a, b) => ctl.merge({'from_date': ymd(a), 'to_date': ymd(b)}),
            ),
            FilterSelect<String>(
              value: strOf(d['paymentMethod']),
              items: const [
                DropdownMenuItem(value: '', child: Text('All payment methods')),
                DropdownMenuItem(value: 'Cash', child: Text('Cash')),
                DropdownMenuItem(value: 'Bank', child: Text('Bank')),
                DropdownMenuItem(value: 'Mobile Money', child: Text('Mobile Money')),
              ],
              onChanged: (v) => ctl.merge({'payment_method': v}),
            ),
            IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh), tooltip: 'Refresh'),
          ]),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Wrap(children: [
              StatCard('Total contributions', tsh(d['total_amount']), icon: Icons.payments, color: Brand.primary),
              StatCard('Church share', tsh(d['church_amount']), icon: Icons.church, color: Brand.ok),
              StatCard('Conference share', tsh(d['conf_amount']), icon: Icons.account_balance, color: Brand.gold),
              StatCard('Spending', tsh(d['total_expenses']), icon: Icons.trending_down, color: Brand.bad),
              StatCard('Net balance', tsh(d['net_balance']), icon: Icons.savings, color: Brand.primary),
              StatCard('Pledged / paid', '${money(d['totalPledgeAmount'])} / ${money(d['pledgeAmountPaid'])}', icon: Icons.volunteer_activism, color: Brand.gold),
              StatCard('Goals / paid', '${money(d['totalGoalAmount'])} / ${money(d['goalAmountPaid'])}', icon: Icons.flag, color: Brand.info),
              StatCard('Budget this year', tsh(d['thisYearBudgetTotal']), icon: Icons.pie_chart),
            ]),
          ),
          if (totals.isNotEmpty) ...[
            const _Title('By contribution type'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Wrap(children: [
                for (final e in totals.entries)
                  Container(
                    width: 300,
                    margin: const EdgeInsets.all(6),
                    padding: const EdgeInsets.fromLTRB(18, 14, 8, 14),
                    decoration: Brand.card(),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(e.key.toUpperCase(), style: Brand.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                          const SizedBox(height: 6),
                          Text(tsh(pick(e.value, 'sum')), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Brand.ink)),
                          const SizedBox(height: 4),
                          Text('${pick(e.value, 'count')} payments · ${pick(e.value, 'members_count')} members',
                              style: const TextStyle(fontSize: 12, color: Brand.muted)),
                        ]),
                      ),
                      IconButton(
                        tooltip: 'Download Excel',
                        icon: const Icon(Icons.file_download_outlined, size: 20),
                        onPressed: () => saveDownload(context, '/dashboard/contributions/export', query: {
                          ...query,
                          'contribution_id': pick(e.value, 'id'),
                          'contribution_name': e.key,
                        }),
                      ),
                    ]),
                  ),
              ]),
            ),
          ],
          if (months.isNotEmpty) ...[
            const _Title('Last 12 months (verified)'),
            Panel(
              padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
              child: _MonthlyChart(labels: [for (final m in months) strOf(m['label'])], values: [
                for (final t in trend) t.values.fold<double>(0, (a, b) => a + numOf(b)),
              ]),
            ),
          ],
          const _Title('Church and conference split'),
          SizedBox(
            height: 64.0 + 52 * (reports.length.clamp(1, 12)),
            child: DataGrid(
              searchable: false,
              rows: reports,
              emptyText: 'No contributions in this period.',
              columns: [
                Col.field('Contribution', 'name'),
                Col.field('Received', 'member_contrib', money: true),
                Col('Church %', (r) => '${money(r['church_pct'])}%', numeric: true),
                Col.field('Church amount', 'total_church_amount', money: true),
                Col('Conf. %', (r) => '${money(r['conf_pct'])}%', numeric: true),
                Col.field('Conference', 'conf_amount', money: true),
                Col.field('Payroll', 'payroll_spending', money: true),
                Col.field('Other spending', 'other_spending', money: true),
                Col.field('Church balance', 'church_balance', money: true),
              ],
            ),
          ),
          if (accounts.isNotEmpty) ...[
            const _Title('By payment account (verified)'),
            SizedBox(
              height: 64.0 + 52 * accounts.length.clamp(1, 10),
              child: DataGrid(searchable: false, rows: accounts, columns: [
                Col.field('Type', 'type_label'),
                Col.field('Account', 'display_info'),
                Col.field('Holder', 'holder_name'),
                Col.field('Receipts', 'stewardship_count', numeric: true),
                Col.field('Total', 'total_amount', money: true),
              ]),
            ),
          ],
        ]);
      },
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 26, 24, 10),
        child: Text(text, style: const TextStyle(fontFamily: Brand.display, fontSize: 22, fontWeight: FontWeight.w700, color: Brand.ink)),
      );
}

class _MonthlyChart extends StatelessWidget {
  const _MonthlyChart({required this.labels, required this.values});
  final List<String> labels;
  final List<double> values;

  @override
  Widget build(BuildContext context) {
    final max = values.fold<double>(0, (a, b) => b > a ? b : a);
    final top = values.isEmpty ? -1 : values.indexOf(max);
    return SizedBox(
      height: 200,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Tooltip(
                message: '${labels[i]}: ${tsh(i < values.length ? values[i] : 0)}',
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Text(i < values.length && values[i] > 0 ? _short(values[i]) : '',
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Brand.muted)),
                  const SizedBox(height: 4),
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 6),
                    height: max == 0 || i >= values.length ? 2 : 2 + 136 * values[i] / max,
                    decoration: BoxDecoration(
                      color: i == top ? Brand.gold : Brand.primary.withValues(alpha: 0.85),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(labels[i], style: const TextStyle(fontSize: 11, color: Brand.muted)),
                ]),
              ),
            ),
        ]),
      ),
    );
  }

  static String _short(double v) =>
      v >= 1e6 ? '${(v / 1e6).toStringAsFixed(1)}M' : (v >= 1e3 ? '${(v / 1e3).toStringAsFixed(0)}K' : v.toStringAsFixed(0));
}

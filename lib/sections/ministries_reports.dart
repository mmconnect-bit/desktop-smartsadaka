import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../ui/data_grid.dart';
import '../ui/fmt.dart';
import '../ui/form_dialog.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

// ───────────────────────────── Ministries ─────────────────────────────

const _leaderRoles = ['chairman', 'secretary', 'spiritual_leader', 'senior_ministry_elder'];

/// Website: Ministries (ministries.index).
class MinistriesSection extends StatelessWidget {
  const MinistriesSection({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/ministries',
      builder: (context, d, ctl) {
        final year = intOf(d['year']) ?? DateTime.now().year;
        final users = listOf(d['members']);
        Future<void> edit([Map<String, dynamic>? m]) async {
          final leaders = {for (final l in listOf(m?['leaders'])) strOf(l['role']): l['member_id']};
          final budget = listOf(m?['budgets']).where((b) => intOf(b['year']) == year).firstOrNull;
          final ok = await showFormDialog(context, title: m == null ? 'New ministry' : 'Edit ${m['name']}', width: 720, fields: [
            F('name', 'Name', required: true, initial: m?['name']),
            F('abbreviation', 'Abbreviation', initial: m?['abbreviation']),
            F('theme', 'Theme', initial: m?['theme']),
            F('mission_statement', 'Mission statement', initial: m?['mission_statement']),
            F('description', 'Description', type: FieldType.multiline, initial: m?['description']),
            const F.heading('Leaders'),
            for (final role in _leaderRoles)
              F('leaders[$role]', humanize(role), type: FieldType.select, options: opts(users, 'id', 'name'), initial: leaders[role]),
            const F.heading('Budget'),
            F('budget[amount]', 'Budget amount', type: FieldType.number, required: true, initial: budget == null ? null : money(budget['amount']).replaceAll(',', '')),
            F('budget[year]', 'Budget year', type: FieldType.number, required: true, initial: '$year'),
          ], onSubmit: (v, _) {
            // Field names like leaders[chairman] are sent as they are.
            return m == null
                ? app.api.submit('/ministries', fields: v)
                : app.api.submit('/ministries/${m['id']}', method: 'PUT', fields: v);
          });
          if (ok) await ctl.reload();
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader('Ministries', subtitle: 'Year $year', actions: [
            FilterSelect<int>(
              value: year,
              items: [for (var y = DateTime.now().year - 4; y <= DateTime.now().year + 1; y++) DropdownMenuItem(value: y, child: Text('$y'))],
              onChanged: (v) => ctl.merge({'year': v}),
            ),
            FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('New ministry')),
            IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
          ]),
          Expanded(
            child: DataGrid(
              rows: listOf(d['ministries']),
              onRowTap: (m) => _spending(context, m['id'], year),
              columns: [
                Col.field('Ministry', 'name'),
                Col.field('Abbr.', 'abbreviation'),
                Col('Leaders', (m) => [for (final l in listOf(m['leaders'])) '${humanize(strOf(l['role']))}: ${pick(l, 'member.name') ?? '-'}'].join('\n')),
                Col('Budget $year', (m) => numOf(listOf(m['budgets']).where((b) => intOf(b['year']) == year).firstOrNull?['amount']), numeric: true),
                Col('Approved spending', (m) => numOf(m['approved_spending']), numeric: true),
                Col('Requests', (m) => listOf(m['money_requests']).length, numeric: true),
              ],
              actions: (m) => [
                RowAction(Icons.query_stats, 'Spending', () => _spending(context, m['id'], year)),
                RowAction(Icons.edit_outlined, 'Edit', () => edit(m)),
                RowAction(Icons.delete_outline, 'Delete', () async {
                  if (await confirm(context, 'Delete ministry', 'Delete ${m['name']}?', yes: 'Delete', destructive: true) && context.mounted) {
                    if (await runAction(context, () => app.api.delete('/ministries/${m['id']}'))) await ctl.reload();
                  }
                }, color: Brand.bad),
              ],
            ),
          ),
        ]);
      },
    );
  }
}

Future<void> _spending(BuildContext context, Object id, int year) => showPanel(context, title: 'Ministry spending', width: 900, builder: (_) {
      return ApiPage(
        path: '/ministries/$id/spending',
        query: {'year': year},
        builder: (context, d, ctl) {
          final budget = numOf(pick(d, 'budget.amount'));
          final spent = numOf(d['totalApproved']);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionHeader(strOf(pick(d, 'ministry.name')), subtitle: 'Year ${d['year']}'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Wrap(children: [
                StatCard('Budget', tsh(budget), icon: Icons.pie_chart),
                StatCard('Approved spending', tsh(spent), icon: Icons.trending_down, color: Brand.bad),
                StatCard('Remaining', tsh(budget - spent), icon: Icons.savings, color: Brand.ok),
              ]),
            ),
            Expanded(
              child: DataGrid(rows: listOf(d['moneyRequests']), columns: [
                Col('Date', (r) => day(r['created_at'])),
                Col.field('Purpose', 'purpose'),
                Col('Requested by', (r) => strOf(pick(r, 'requester.name'), '-')),
                Col.field('Amount', 'amount_requested', money: true),
                Col('Status', (r) => StatusChip(r['status'])),
              ]),
            ),
          ]);
        },
      );
    });

// ───────────────────────────── Reports ─────────────────────────────

/// Website: Reports & statements (reports.index).
class ReportsSection extends StatelessWidget {
  const ReportsSection({super.key});

  static const _tabs = [('church', 'Church report'), ('member', 'Member statement'), ('conference', 'Conference reports'), ('zaka_sadaka', 'Zaka & Sadaka')];

  @override
  Widget build(BuildContext context) {
    return ApiPage(
      path: '/reports',
      builder: (context, d, ctl) {
        final tab = strOf(d['tab'], 'church');
        final q = {
          'tab': tab,
          'period_type': d['periodType'],
          'start_date': d['startDate'],
          'end_date': d['endDate'],
          if (d['selectedMemberId'] != null) 'member_id': d['selectedMemberId'],
        };
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader('Reports & statements', subtitle: strOf(d['dateLabel']), actions: [
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'monthly', label: Text('Monthly')),
                ButtonSegment(value: 'weekly', label: Text('Weekly')),
                ButtonSegment(value: 'custom', label: Text('Custom')),
              ],
              selected: {strOf(d['periodType'], 'monthly')},
              onSelectionChanged: (s) => ctl.merge({...q, 'period_type': s.first}),
            ),
            DateRangeButton(
              from: dateOf(d['startDate']),
              to: dateOf(d['endDate']),
              onChanged: (a, b) => ctl.merge({...q, 'period_type': 'custom', 'start_date': ymd(a), 'end_date': ymd(b)}),
            ),
            IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
          ]),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SegmentedButton<String>(
              segments: [for (final (k, l) in _tabs) ButtonSegment(value: k, label: Text(l))],
              selected: {_tabs.any((t) => t.$1 == tab) ? tab : 'church'},
              onSelectionChanged: (s) => ctl.merge({...q, 'tab': s.first}),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: switch (tab) {
              'member' => _MemberStatement(d: d, ctl: ctl, q: q),
              'conference' => _ConferenceReports(d: d, ctl: ctl),
              'zaka_sadaka' => _ZakaSadaka(d: d, q: q),
              _ => _ChurchReport(d: d, q: q),
            },
          ),
        ]);
      },
    );
  }
}

class _ChurchReport extends StatelessWidget {
  const _ChurchReport({required this.d, required this.q});
  final Map<String, dynamic> d;
  final Map<String, dynamic> q;

  @override
  Widget build(BuildContext context) {
    return ListView(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18),
        child: Wrap(children: [
          StatCard('Church income', tsh(d['totalChurchIncome']), icon: Icons.church),
          StatCard('Tithes & offerings', tsh(d['totalTithesOfferings']), icon: Icons.payments),
          StatCard('Expenses', tsh(d['totalExpenses']), icon: Icons.trending_down, color: Brand.bad),
          StatCard('Net balance', tsh(d['netBalance']), icon: Icons.savings, color: Brand.ok),
          StatCard('Year ${d['year']} income', tsh(d['yearlyIncome']), icon: Icons.calendar_month),
          StatCard('Year tithes', tsh(d['yearlyTithes']), icon: Icons.calendar_month),
          StatCard('Year expenses', tsh(d['yearlyExpenses']), icon: Icons.calendar_month),
          StatCard('Year balance', tsh(d['yearlyBalance']), icon: Icons.calendar_month),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
        child: Wrap(spacing: 8, children: [
          OutlinedButton.icon(onPressed: () => saveDownload(context, '/reports/church/pdf', query: q), icon: const Icon(Icons.picture_as_pdf), label: const Text('PDF')),
          OutlinedButton.icon(onPressed: () => saveDownload(context, '/reports/export/excel', query: q), icon: const Icon(Icons.grid_on), label: const Text('Excel')),
        ]),
      ),
      SizedBox(
        height: 480,
        child: DataGrid(searchable: false, rows: listOf(d['contributionReports']), emptyText: 'No contributions in this period.', columns: [
          Col.field('Contribution', 'name'),
          Col.field('Received', 'member_contrib', money: true),
          Col('Church %', (r) => '${money(r['church_pct'])}%', numeric: true),
          Col.field('Church amount', 'total_church_amount', money: true),
          Col('Conf. %', (r) => '${money(r['conf_pct'])}%', numeric: true),
          Col.field('Conference', 'conf_amount', money: true),
          Col.field('Payroll', 'payroll_spending', money: true),
          Col.field('Other spending', 'other_spending', money: true),
          Col.field('Total spending', 'total_spending', money: true),
          Col.field('Church balance', 'church_balance', money: true),
        ]),
      ),
    ]);
  }
}

class _MemberStatement extends StatelessWidget {
  const _MemberStatement({required this.d, required this.ctl, required this.q});
  final Map<String, dynamic> d;
  final PageCtl ctl;
  final Map<String, dynamic> q;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.read(context);
    final members = listOf(d['members']);
    final memberId = strOf(d['selectedMemberId']);
    // Stewardships, possibly grouped (e.g. by month) on the website.
    final raw = d['memberContributions'];
    final rows = raw is Map ? [for (final v in raw.values) ...listOf(v)] : listOf(raw);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 340,
            child: DropdownMenu<String>(
              initialSelection: memberId.isEmpty ? null : memberId,
              enableFilter: true,
              requestFocusOnTap: true,
              width: 340,
              label: const Text('Member'),
              dropdownMenuEntries: [for (final m in members) DropdownMenuEntry(value: strOf(m['id']), label: '${m['full_name']} ${m['phone_number'] ?? ''}')],
              onSelected: (v) => ctl.merge({...q, 'member_id': v}),
            ),
          ),
          if (memberId.isNotEmpty) ...[
            OutlinedButton.icon(
              onPressed: () => saveDownload(context, '/reports/member/export', query: {...q, 'format': 'pdf'}),
              icon: const Icon(Icons.picture_as_pdf),
              label: const Text('PDF statement'),
            ),
            if (app.profile!.feature('whatsapp_enabled'))
              OutlinedButton.icon(
                onPressed: () => runAction(context, () => app.api.submit('/reports/member/send-whatsapp', fields: q)),
                icon: const Icon(Icons.chat_outlined),
                label: const Text('Send on WhatsApp'),
              ),
          ],
          Text('Total: ${tsh(d['memberTotal'])}', style: const TextStyle(fontWeight: FontWeight.bold)),
        ]),
      ),
      Expanded(
        child: memberId.isEmpty
            ? const EmptyState('Choose a member to see their statement.', icon: Icons.person_search)
            : DataGrid(rows: rows, emptyText: 'No contributions in this period.', columns: [
                Col('Date', (r) => day(r['created_at'])),
                Col.field('Receipt', 'id', numeric: true),
                Col('Contributions', (r) => [
                      for (final tx in listOf(r['transactions'])) '${pick(tx, 'contribution_type.contribution_name') ?? pick(tx, 'contribution.contribution_name') ?? ''} ${money(tx['amount'])}',
                    ].join(', ')),
                Col.field('Method', 'payment_method'),
                Col.field('Reference', 'transaction_reference'),
                Col.field('Total', 'total_amount', money: true),
              ]),
      ),
    ]);
  }
}

class _ConferenceReports extends StatelessWidget {
  const _ConferenceReports({required this.d, required this.ctl});
  final Map<String, dynamic> d;
  final PageCtl ctl;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.read(context);
    return DataGrid(
      rows: listOf(d['conferenceReports']),
      toolbar: [
        FilledButton.icon(
          onPressed: () async {
            final ok = await showFormDialog(context, title: 'Generate conference report', submitLabel: 'Generate', fields: [
              F('start_date', 'From', type: FieldType.date, required: true, initial: strOf(d['startDate'])),
              F('end_date', 'To', type: FieldType.date, required: true, initial: strOf(d['endDate'])),
            ], onSubmit: (v, _) => app.api.submit('/reports/generate-conference', fields: v));
            if (ok) await ctl.reload();
          },
          icon: const Icon(Icons.add_chart),
          label: const Text('Generate report'),
        ),
      ],
      columns: [
        Col('Period', (r) => '${day(r['start_date'])} - ${day(r['end_date'])}'),
        Col('Report', (r) => strOf(pick(r, 'report_data.period'), '-')),
        Col('Status', (r) => StatusChip(r['status'])),
        Col('Elder', (r) => r['elder_verified_at'] == null ? '-' : day(r['elder_verified_at'])),
        Col('Pastor', (r) => r['pastor_verified_at'] == null ? '-' : day(r['pastor_verified_at'])),
        Col('Created', (r) => day(r['created_at'])),
      ],
      actions: (r) => [
        RowAction(Icons.verified_outlined, 'Verify', () async {
          if (await runAction(context, () => app.api.submit('/reports/conference/${r['id']}/verify'))) await ctl.reload();
        }),
        RowAction(Icons.picture_as_pdf_outlined, 'PDF', () => saveDownload(context, '/reports/conference/${r['id']}/download/pdf')),
        RowAction(Icons.grid_on, 'Excel', () => saveDownload(context, '/reports/conference/${r['id']}/download/excel')),
      ],
    );
  }
}

class _ZakaSadaka extends StatelessWidget {
  const _ZakaSadaka({required this.d, required this.q});
  final Map<String, dynamic> d;
  final Map<String, dynamic> q;

  @override
  Widget build(BuildContext context) {
    return DataGrid(
      rows: listOf(d['zakaSadakaData']),
      emptyText: 'No zaka or sadaka in this period.',
      toolbar: [
        Text('Zaka ${tsh(d['zakaTotal'])}  -  Sadaka ${tsh(d['sadakaTotal'])}', style: const TextStyle(fontWeight: FontWeight.bold)),
        OutlinedButton.icon(
          onPressed: () => saveDownload(context, '/reports/zaka-sadaka/export', query: {...q, 'tab': 'zaka_sadaka'}),
          icon: const Icon(Icons.grid_on),
          label: const Text('Excel'),
        ),
      ],
      columns: [
        Col('Member', (r) => strOf(pick(r, 'member.full_name') ?? r['member'], '-')),
        Col.field('Zaka', 'zaka_total', money: true),
        Col.field('Sadaka', 'sadaka_total', money: true),
        Col.field('Total', 'grand_total', money: true),
      ],
    );
  }
}

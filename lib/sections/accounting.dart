import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../app_state.dart';
import '../ui/data_grid.dart';
import '../ui/fmt.dart';
import '../ui/form_dialog.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

const _types = ['asset', 'liability', 'equity', 'income', 'expense'];

String _acc(Object? a) => a is Map ? '${a['code'] ?? ''} ${a['name'] ?? ''}'.trim() : strOf(a, '-');

/// Website: Accounting dashboard (accounting.dashboard).
class AccountingDashboardSection extends StatelessWidget {
  const AccountingDashboardSection({super.key});

  @override
  Widget build(BuildContext context) {
    return ApiPage(
      path: '/accounting',
      builder: (context, d, ctl) => ListView(children: [
        SectionHeader('Accounting', actions: [IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh))]),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Wrap(children: [
            StatCard('Cash balance', tsh(d['cashBalance']), icon: Icons.account_balance_wallet),
            StatCard('Total contributions', tsh(d['totalContributions']), icon: Icons.volunteer_activism),
            StatCard('Total expenses', tsh(d['totalExpenses']), icon: Icons.trending_down, color: Brand.bad),
            StatCard('Church balance', tsh(d['churchBalance']), icon: Icons.church, color: Brand.ok),
            StatCard('Conference payable', tsh(d['conferencePayable']), icon: Icons.account_balance),
            StatCard('Church fund', tsh(d['churchFund']), icon: Icons.savings),
          ]),
        ),
        const Padding(padding: EdgeInsets.fromLTRB(20, 16, 20, 0), child: Text('Recent journal entries')),
        SizedBox(
          height: 460,
          child: DataGrid(
            rows: listOf(d['recentEntries']),
            searchable: false,
            onRowTap: (r) => _entry(context, r['id']),
            columns: _entryCols,
          ),
        ),
      ]),
    );
  }
}

final _entryCols = [
  Col('Date', (r) => day(r['entry_date'])),
  Col.field('Reference', 'reference'),
  Col.field('Description', 'description'),
  Col('Source', (r) => strOf(r['source_type']).split('\\').last),
  Col.field('Lines', 'lines_count', numeric: true),
  Col('Manual', (r) => boolOf(r['is_manual']) ? 'Yes' : ''),
];

Future<void> _entry(BuildContext context, Object id) => showPanel(context, title: 'Journal entry #$id', width: 860, builder: (_) {
      return ApiPage(
        path: '/accounting/journal/$id',
        builder: (context, d, ctl) {
          final e = mapOf(d['entry']);
          final lines = listOf(e['lines']);
          return ListView(padding: const EdgeInsets.all(20), children: [
            InfoTable([
              ('Date', day(e['entry_date'])),
              ('Reference', e['reference']),
              ('Description', e['description']),
              ('Source', '${strOf(e['source_type']).split('\\').last} ${e['source_id'] ?? ''}'),
              ('Created by', pick(e, 'creator.name')),
            ]),
            const SizedBox(height: 12),
            SizedBox(
              height: 420,
              child: DataGrid(
                rows: lines,
                searchable: false,
                footer: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: Text(
                    'Debit ${tsh(lines.fold<double>(0, (a, l) => a + numOf(l['debit'])))}  -  Credit ${tsh(lines.fold<double>(0, (a, l) => a + numOf(l['credit'])))}',
                    textAlign: TextAlign.end,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                columns: [
                  Col('Account', (l) => _acc(l['account'])),
                  Col.field('Description', 'description'),
                  Col.field('Debit', 'debit', money: true),
                  Col.field('Credit', 'credit', money: true),
                ],
              ),
            ),
          ]);
        },
      );
    });

/// Website: Chart of accounts (accounting.accounts.index).
class ChartOfAccountsSection extends StatelessWidget {
  const ChartOfAccountsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final canManage = app.profile!.can('accounting.manage');
    return ApiPage(
      path: '/accounting/accounts',
      builder: (context, d, ctl) {
        Future<void> edit([Map<String, dynamic>? a]) async {
          final ok = await showFormDialog(context, title: a == null ? 'New account' : 'Edit ${a['code']}', fields: [
            if (a == null) const F('code', 'Code', required: true),
            F('name', 'Name', required: true, initial: a?['name']),
            F('type', 'Type', type: FieldType.select, required: true, options: [for (final t in _types) Opt(t, humanize(t))], initial: a?['type']),
            F('normal_balance', 'Normal balance', type: FieldType.select, required: true, options: const [Opt('debit', 'Debit'), Opt('credit', 'Credit')], initial: a?['normal_balance']),
            F('description', 'Description', type: FieldType.multiline, initial: a?['description']),
            if (a != null) F('is_active', 'Active', type: FieldType.checkbox, initial: boolOf(a['is_active'])),
          ], onSubmit: (v, _) {
            if (a != null) v['is_active'] = boolOf(v['is_active']);
            return a == null ? app.api.submit('/accounting/accounts', fields: v) : app.api.submit('/accounting/accounts/${a['id']}', method: 'PUT', fields: v);
          });
          if (ok) await ctl.reload();
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader('Chart of accounts', actions: [
            if (canManage) FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('New account')),
            IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
          ]),
          Expanded(
            child: DataGrid(
              rows: listOf(d['accounts']),
              columns: [
                Col.field('Code', 'code'),
                Col.field('Name', 'name'),
                Col('Type', (r) => humanize(strOf(r['type']))),
                Col('Normal balance', (r) => humanize(strOf(r['normal_balance']))),
                Col.field('Lines', 'lines_count', numeric: true),
                Col('System', (r) => boolOf(r['is_system']) ? 'Yes' : ''),
                Col('Active', (r) => StatusChip(boolOf(r['is_active']) ? 'active' : 'inactive')),
              ],
              actions: canManage
                  ? (r) => [
                        RowAction(Icons.edit_outlined, 'Edit', () => edit(r)),
                        if (!boolOf(r['is_system']))
                          RowAction(Icons.delete_outline, 'Delete', () async {
                            if (await confirm(context, 'Delete account', 'Delete ${r['code']} ${r['name']}?', yes: 'Delete', destructive: true) && context.mounted) {
                              if (await runAction(context, () => app.api.delete('/accounting/accounts/${r['id']}'))) await ctl.reload();
                            }
                          }, color: Brand.bad),
                      ]
                  : null,
            ),
          ),
        ]);
      },
    );
  }
}

/// Website: Journal entries (accounting.journal.index) and manual entries.
class JournalSection extends StatelessWidget {
  const JournalSection({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/accounting/journal',
      builder: (context, d, ctl) {
        final q = ctl.query;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader('Journal entries', actions: [
            FilterSelect<String>(
              value: strOf(q['source_type']),
              items: [
                const DropdownMenuItem(value: '', child: Text('All sources')),
                for (final s in (d['sourceTypes'] as List? ?? const [])) DropdownMenuItem(value: strOf(s), child: Text(strOf(s).split('\\').last)),
              ],
              onChanged: (v) => ctl.merge({'source_type': v, 'page': null}),
            ),
            DateRangeButton(
              from: dateOf(q['start_date']),
              to: dateOf(q['end_date']),
              label: 'Any date',
              onChanged: (a, b) => ctl.merge({'start_date': ymd(a), 'end_date': ymd(b), 'page': null}),
            ),
            if (app.profile!.can('accounting.manage'))
              FilledButton.icon(
                onPressed: () async {
                  final Map<String, dynamic> accounts;
                  try {
                    accounts = await app.api.page('/accounting/accounts');
                  } on ApiException catch (e) {
                    if (context.mounted) showMessage(context, e.details, error: true);
                    return;
                  }
                  if (!context.mounted) return;
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (_) => _JournalDialog(accounts: listOf(accounts['accounts']).where((a) => boolOf(a['is_active'] ?? true)).toList()),
                  );
                  if (ok == true) await ctl.reload();
                },
                icon: const Icon(Icons.add),
                label: const Text('Manual entry'),
              ),
            IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
          ]),
          Expanded(
            child: DataGrid(
              rows: listOf(d['entries']),
              paginator: mapOf(d['entries']),
              onPage: (p) => ctl.merge({'page': p}),
              onRowTap: (r) => _entry(context, r['id']),
              columns: _entryCols,
            ),
          ),
        ]);
      },
    );
  }
}

class _JournalDialog extends StatefulWidget {
  const _JournalDialog({required this.accounts});
  final List<Map<String, dynamic>> accounts;

  @override
  State<_JournalDialog> createState() => _JournalDialogState();
}

class _Line {
  String? account;
  final debit = TextEditingController();
  final credit = TextEditingController();
  final description = TextEditingController();
  void dispose() {
    debit.dispose();
    credit.dispose();
    description.dispose();
  }
}

class _JournalDialogState extends State<_JournalDialog> {
  DateTime _date = DateTime.now();
  final _reference = TextEditingController();
  final _description = TextEditingController();
  final _lines = [_Line(), _Line()];
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _reference.dispose();
    _description.dispose();
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  double _sum(TextEditingController Function(_Line) f) => _lines.fold(0, (a, l) => a + numOf(f(l).text));

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final res = await AppScope.read(context).api.submit('/accounting/journal', fields: {
        'entry_date': ymd(_date),
        'reference': _reference.text.trim(),
        'description': _description.text.trim(),
        'lines': [
          for (final l in _lines)
            {
              'account_id': l.account,
              'debit': l.debit.text.replaceAll(',', '').trim(),
              'credit': l.credit.text.replaceAll(',', '').trim(),
              'description': l.description.text.trim(),
            },
        ],
      });
      if (!mounted) return;
      Navigator.pop(context, true);
      showMessage(context, strOf(res['message'], 'Journal entry saved.'));
    } on ApiException catch (e) {
      setState(() {
        _saving = false;
        _error = e.details;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dr = _sum((l) => l.debit), cr = _sum((l) => l.credit);
    InputDecoration deco(String label) => InputDecoration(labelText: label, isDense: true);
    return AlertDialog(
      title: const Text('Manual journal entry'),
      content: SizedBox(
        width: 900,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 8),
            Row(children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.event),
                label: Text(day(_date)),
                onPressed: () async {
                  final d = await showDatePicker(context: context, firstDate: DateTime(2015), lastDate: DateTime(DateTime.now().year + 1), initialDate: _date);
                  if (d != null) setState(() => _date = d);
                },
              ),
              const SizedBox(width: 8),
              Expanded(child: TextField(controller: _reference, decoration: deco('Reference'))),
              const SizedBox(width: 8),
              Expanded(flex: 2, child: TextField(controller: _description, decoration: deco('Description *'))),
            ]),
            const SizedBox(height: 12),
            for (var i = 0; i < _lines.length; i++)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: [
                  Expanded(
                    flex: 3,
                    child: DropdownButtonFormField<String>(
                      initialValue: _lines[i].account,
                      isExpanded: true,
                      decoration: deco('Account *'),
                      items: [for (final a in widget.accounts) DropdownMenuItem(value: strOf(a['id']), child: Text(_acc(a), overflow: TextOverflow.ellipsis))],
                      onChanged: (v) => setState(() => _lines[i].account = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(controller: _lines[i].debit, decoration: deco('Debit'), onChanged: (_) => setState(() {}))),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(controller: _lines[i].credit, decoration: deco('Credit'), onChanged: (_) => setState(() {}))),
                  const SizedBox(width: 8),
                  Expanded(flex: 2, child: TextField(controller: _lines[i].description, decoration: deco('Line note'))),
                  IconButton(
                    onPressed: _lines.length <= 2 ? null : () => setState(() => _lines.removeAt(i).dispose()),
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                ]),
              ),
            Row(children: [
              TextButton.icon(onPressed: () => setState(() => _lines.add(_Line())), icon: const Icon(Icons.add), label: const Text('Add line')),
              const Spacer(),
              Text('Debit ${tsh(dr)}  -  Credit ${tsh(cr)}',
                  style: TextStyle(fontWeight: FontWeight.bold, color: (dr - cr).abs() < 0.005 ? Brand.ok : Brand.bad)),
            ]),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _saving || (dr - cr).abs() >= 0.005 || dr == 0 ? null : _save, child: const Text('Save entry')),
      ],
    );
  }
}

/// Website: Accounting reports – trial balance, ledger, balance sheet,
/// income statement – plus accounting settings.
class AccountingReportsSection extends StatelessWidget {
  const AccountingReportsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = AppScope.of(context).profile!.can('accounting.settings');
    return DefaultTabController(
      length: settings ? 5 : 4,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionHeader('Accounting reports'),
        TabBar(isScrollable: true, tabs: [
          const Tab(text: 'Trial balance'),
          const Tab(text: 'General ledger'),
          const Tab(text: 'Balance sheet'),
          const Tab(text: 'Income statement'),
          if (settings) const Tab(text: 'Settings'),
        ]),
        Expanded(
          child: TabBarView(children: [
            const _TrialBalance(),
            const _Ledger(),
            const _BalanceSheet(),
            const _IncomeStatement(),
            if (settings) const _AccountingSettings(),
          ]),
        ),
      ]),
    );
  }
}

Widget _asOfButton(BuildContext context, Map<String, dynamic> d, PageCtl ctl) => OutlinedButton.icon(
      icon: const Icon(Icons.event),
      label: Text('As of ${day(d['asOf'])}'),
      onPressed: () async {
        final picked = await showDatePicker(context: context, firstDate: DateTime(2015), lastDate: DateTime(DateTime.now().year + 1), initialDate: dateOf(d['asOf']) ?? DateTime.now());
        if (picked != null) await ctl.merge({'as_of': ymd(picked)});
      },
    );

class _TrialBalance extends StatelessWidget {
  const _TrialBalance();

  @override
  Widget build(BuildContext context) => ApiPage(
        path: '/accounting/reports/trial-balance',
        builder: (context, d, ctl) => DataGrid(
          rows: listOf(d['rows']),
          toolbar: [_asOfButton(context, d, ctl)],
          footer: Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Text('Total debit ${tsh(d['totalDebit'])}  -  Total credit ${tsh(d['totalCredit'])}', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          columns: [
            Col('Account', (r) => _acc(r['account'])),
            Col('Type', (r) => humanize(strOf(pick(r, 'account.type')))),
            Col.field('Debit', 'debit', money: true),
            Col.field('Credit', 'credit', money: true),
          ],
        ),
      );
}

class _Ledger extends StatelessWidget {
  const _Ledger();

  @override
  Widget build(BuildContext context) => ApiPage(
        path: '/accounting/reports/ledger',
        builder: (context, d, ctl) => DataGrid(
          rows: listOf(d['lines']),
          emptyText: d['accountId'] == null ? 'Choose an account.' : 'No entries for this account in the period.',
          toolbar: [
            SizedBox(
              width: 320,
              child: DropdownButtonFormField<String>(
                initialValue: d['accountId'] == null ? null : strOf(d['accountId']),
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Account', isDense: true),
                items: [for (final a in listOf(d['accounts'])) DropdownMenuItem(value: strOf(a['id']), child: Text(_acc(a), overflow: TextOverflow.ellipsis))],
                onChanged: (v) => ctl.merge({'account_id': v}),
              ),
            ),
            DateRangeButton(
              from: dateOf(d['startDate']),
              to: dateOf(d['endDate']),
              label: 'Any date',
              onChanged: (a, b) => ctl.merge({'start_date': ymd(a), 'end_date': ymd(b)}),
            ),
          ],
          columns: [
            Col('Date', (r) => day(pick(r, 'journal_entry.entry_date'))),
            Col('Description', (r) => strOf(pick(r, 'journal_entry.description') ?? r['description'], '-')),
            Col.field('Debit', 'debit', money: true),
            Col.field('Credit', 'credit', money: true),
            Col.field('Balance', 'running_balance', money: true),
          ],
        ),
      );
}

class _BalanceSheet extends StatelessWidget {
  const _BalanceSheet();

  @override
  Widget build(BuildContext context) => ApiPage(
        path: '/accounting/reports/balance-sheet',
        builder: (context, d, ctl) {
          Widget part(String title, Object? rows, Object? total, {List<(String, Object?)> extra = const []}) => Card(
                margin: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    for (final r in listOf(rows)) Row(children: [Expanded(child: Text(_acc(r['account']))), Text(money(r['balance']))]),
                    for (final (l, v) in extra) Row(children: [Expanded(child: Text(l)), Text(money(v))]),
                    const Divider(),
                    Row(children: [Expanded(child: Text('Total $title', style: const TextStyle(fontWeight: FontWeight.bold))), Text(tsh(total), style: const TextStyle(fontWeight: FontWeight.bold))]),
                  ]),
                ),
              );
          return ListView(children: [
            Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 0), child: Align(alignment: Alignment.centerLeft, child: _asOfButton(context, d, ctl))),
            part('Assets', d['assets'], d['totalAssets']),
            part('Liabilities', d['liabilities'], d['totalLiabilities']),
            part('Equity', d['equity'], d['totalEquity'], extra: [('Net income to date', d['netIncomeToDate'])]),
          ]);
        },
      );
}

class _IncomeStatement extends StatelessWidget {
  const _IncomeStatement();

  @override
  Widget build(BuildContext context) => ApiPage(
        path: '/accounting/reports/income-statement',
        builder: (context, d, ctl) {
          Widget part(String title, Object? rows, [Object? total]) => Card(
                margin: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    for (final r in listOf(rows)) Row(children: [Expanded(child: Text(_acc(r['account']))), Text(money(r['amount']))]),
                    if (listOf(rows).isEmpty) const Text('-'),
                    if (total != null) ...[
                      const Divider(),
                      Row(children: [Expanded(child: Text('Total $title', style: const TextStyle(fontWeight: FontWeight.bold))), Text(tsh(total), style: const TextStyle(fontWeight: FontWeight.bold))]),
                    ],
                  ]),
                ),
              );
          return ListView(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: DateRangeButton(from: dateOf(d['startDate']), to: dateOf(d['endDate']), onChanged: (a, b) => ctl.merge({'start_date': ymd(a), 'end_date': ymd(b)})),
              ),
            ),
            part('Income', d['income'], d['totalIncome']),
            part('Expenses', d['expenses'], d['totalExpenses']),
            if (listOf(d['allocations']).isNotEmpty) part('Allocations', d['allocations']),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text('Net result: ${tsh(d['netProfit'])}', style: Theme.of(context).textTheme.titleLarge),
            ),
          ]);
        },
      );
}

class _AccountingSettings extends StatelessWidget {
  const _AccountingSettings();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/accounting/settings',
      builder: (context, d, ctl) {
        final settings = listOf(d['settings']);
        final accounts = opts(listOf(d['accounts']), 'code', (Map<String, dynamic> a) => _acc(a));
        return ListView(padding: const EdgeInsets.all(20), children: [
          InfoTable([for (final s in settings) (strOf(s['label'], strOf(s['key'])), s['value'])]),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              icon: const Icon(Icons.edit),
              label: const Text('Change accounts'),
              onPressed: () async {
                final ok = await showFormDialog(context, title: 'Accounting settings', width: 720, fields: [
                  for (final s in settings) F('settings[${s['key']}]', strOf(s['label'], strOf(s['key'])), type: FieldType.select, options: accounts, initial: s['value']),
                ], onSubmit: (v, _) => app.api.submit('/accounting/settings', fields: v));
                if (ok) await ctl.reload();
              },
            ),
          ),
        ]);
      },
    );
  }
}

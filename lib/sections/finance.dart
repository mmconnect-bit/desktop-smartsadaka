import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../app_state.dart';
import '../ui/data_grid.dart';
import '../ui/fmt.dart';
import '../ui/form_dialog.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

String? _d(Object? v) => v == null ? null : strOf(v).split('T').first;
String _amt(Object? v) => v == null ? '' : money(v).replaceAll(',', '');

Map<String, dynamic> _range(Map<String, dynamic> d, {String fromKey = 'from', String toKey = 'to'}) {
  final from = dateOf(d[fromKey]), to = dateOf(d[toKey]);
  return {'from_date': from == null ? null : ymd(from), 'to_date': to == null ? null : ymd(to)};
}

Future<void> _delete(BuildContext context, PageCtl ctl, String what, String path) async {
  if (!await confirm(context, 'Delete $what', 'Delete this $what? This cannot be undone.', yes: 'Delete', destructive: true)) return;
  if (!context.mounted) return;
  if (await runAction(context, () => AppScope.read(context).api.delete(path))) await ctl.reload();
}

// ───────────────────────────── Money requests ─────────────────────────────

/// Website: Money requests (money-requests.index) with the approval flow.
class MoneyRequestsSection extends StatelessWidget {
  const MoneyRequestsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/money-requests',
      builder: (context, d, ctl) {
        final rows = listOf(d['requests']);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader('Money requests', subtitle: 'Approval flow: ${humanize(strOf(d['flow'], 'direct'))}', actions: [
            FilledButton.icon(
              onPressed: () async {
                final Map<String, dynamic> form;
                try {
                  form = await app.api.page('/money-requests/create');
                } on ApiException catch (e) {
                  if (context.mounted) {
                    showMessage(context, e.isForbidden ? 'Only ministry leaders can create money requests.' : e.details, error: true);
                  }
                  return;
                }
                if (!context.mounted) return;
                final ok = await showDialog<bool>(context: context, builder: (_) => _MoneyRequestDialog(ministries: listOf(form['ministries'])));
                if (ok == true) await ctl.reload();
              },
              icon: const Icon(Icons.add),
              label: const Text('New request'),
            ),
            IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
          ]),
          Expanded(
            child: DataGrid(
              rows: rows,
              paginator: mapOf(d['requests']),
              onPage: (p) => ctl.merge({'page': p}),
              onRowTap: (r) => _moneyRequest(context, r['id'], ctl),
              columns: [
                Col.field('No.', 'id', numeric: true),
                Col('Date', (r) => day(r['created_at'])),
                Col('Ministry', (r) => strOf(pick(r, 'ministry.name'), '-')),
                Col.field('Purpose', 'purpose'),
                Col('Requested by', (r) => strOf(pick(r, 'requester.name'), '-')),
                Col.field('Amount', 'amount_requested', money: true),
                Col('Status', (r) => StatusChip(r['status'])),
              ],
              actions: (r) => [
                RowAction(Icons.visibility_outlined, 'Open', () => _moneyRequest(context, r['id'], ctl)),
                RowAction(Icons.delete_outline, 'Delete', () => _delete(context, ctl, 'request', '/money-requests/${r['id']}'), color: Brand.bad),
              ],
            ),
          ),
        ]);
      },
    );
  }
}

Future<void> _moneyRequest(BuildContext context, Object id, PageCtl listCtl) => showPanel(context, title: 'Money request #$id', builder: (_) {
      return ApiPage(
        path: '/money-requests/$id',
        builder: (context, d, ctl) {
          final app = AppScope.read(context);
          final r = mapOf(d['request']);
          final status = strOf(r['status']);
          final open = status != 'approved' && status != 'rejected';
          final items = listOf(r['items']);
          Future<void> done() async {
            await ctl.reload();
            await listCtl.reload();
          }

          return ListView(padding: const EdgeInsets.all(20), children: [
            InfoTable([
              ('Ministry', pick(r, 'ministry.name')),
              ('Purpose', r['purpose']),
              ('Description', r['description']),
              ('Amount requested', tsh(r['amount_requested'])),
              ('Requested by', pick(r, 'requester.name')),
              ('Date', dayTime(r['created_at'])),
              ('Status', StatusChip(status)),
              if (r['elder'] != null) ('Elder', '${pick(r, 'elder.name')} - ${dayTime(r['elder_approved_at'])}'),
              if (r['pastor'] != null) ('Pastor', '${pick(r, 'pastor.name')} - ${dayTime(r['pastor_approved_at'])}'),
              if (r['treasurer'] != null) ('Treasurer', '${pick(r, 'treasurer.name')} - ${dayTime(r['treasurer_approved_at'])}'),
              if (r['rejection_reason'] != null) ('Rejection reason', r['rejection_reason']),
            ]),
            if (items.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Items', style: Theme.of(context).textTheme.titleMedium),
              for (final i in items) ListTile(dense: true, title: Text(strOf(i['description'])), subtitle: Text(strOf(i['details'], '')), trailing: Text(tsh(i['amount']))),
            ],
            if (open) ...[
              const SizedBox(height: 20),
              Wrap(spacing: 12, children: [
                FilledButton.icon(
                  icon: const Icon(Icons.check),
                  label: const Text('Approve'),
                  onPressed: () async {
                    // The treasurer's final approval says which funds pay for it.
                    final ok = await showFormDialog(context, title: 'Approve request', submitLabel: 'Approve', fields: [
                      F('sources', 'Treasurer: amount from each fund (must add up to ${tsh(r['amount_requested'])})',
                          type: FieldType.amounts, options: opts(listOf(d['contributionTypes']), 'id', 'contribution_name')),
                    ], onSubmit: (v, _) => app.api.submit('/money-requests/$id/approve', fields: v));
                    if (ok) await done();
                  },
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.close),
                  label: const Text('Reject'),
                  onPressed: () async {
                    final reason = await askText(context, 'Reject request', 'Reason');
                    if (reason == null || !context.mounted) return;
                    if (await runAction(context, () => app.api.submit('/money-requests/$id/reject', fields: {'reason': reason}))) await done();
                  },
                ),
              ]),
            ],
          ]);
        },
      );
    });

class _MoneyRequestDialog extends StatefulWidget {
  const _MoneyRequestDialog({required this.ministries});
  final List<Map<String, dynamic>> ministries;

  @override
  State<_MoneyRequestDialog> createState() => _MoneyRequestDialogState();
}

class _MoneyRequestDialogState extends State<_MoneyRequestDialog> {
  String? _ministry;
  final _purpose = TextEditingController();
  final _items = <List<TextEditingController>>[];
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _addItem();
  }

  void _addItem() => setState(() => _items.add([TextEditingController(), TextEditingController(), TextEditingController()]));

  @override
  void dispose() {
    _purpose.dispose();
    for (final i in _items) {
      for (final c in i) {
        c.dispose();
      }
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final res = await AppScope.read(context).api.submit('/money-requests', fields: {
        'ministry_id': _ministry,
        'overall_purpose': _purpose.text.trim(),
        'items': [
          for (final i in _items) {'description': i[0].text.trim(), 'details': i[1].text.trim(), 'amount': i[2].text.replaceAll(',', '').trim()},
        ],
      });
      if (!mounted) return;
      Navigator.pop(context, true);
      showMessage(context, strOf(res['message'], 'Request sent.'));
    } on ApiException catch (e) {
      setState(() {
        _saving = false;
        _error = e.details;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _items.fold<double>(0, (a, i) => a + numOf(i[2].text));
    return AlertDialog(
      title: const Text('New money request'),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _ministry,
              decoration: const InputDecoration(labelText: 'Ministry *', isDense: true),
              items: [for (final m in widget.ministries) DropdownMenuItem(value: strOf(m['id']), child: Text(strOf(m['name'])))],
              onChanged: (v) => setState(() => _ministry = v),
            ),
            const SizedBox(height: 12),
            TextField(controller: _purpose, decoration: const InputDecoration(labelText: 'Overall purpose *', isDense: true)),
            const SizedBox(height: 16),
            Text('Items', style: Theme.of(context).textTheme.titleSmall),
            for (var n = 0; n < _items.length; n++)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(children: [
                  Expanded(flex: 3, child: TextField(controller: _items[n][0], decoration: const InputDecoration(labelText: 'Description *', isDense: true))),
                  const SizedBox(width: 8),
                  Expanded(flex: 3, child: TextField(controller: _items[n][1], decoration: const InputDecoration(labelText: 'Details', isDense: true))),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _items[n][2],
                      onChanged: (_) => setState(() {}),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                      decoration: const InputDecoration(labelText: 'Amount *', isDense: true),
                    ),
                  ),
                  IconButton(onPressed: _items.length == 1 ? null : () => setState(() => _items.removeAt(n)), icon: const Icon(Icons.remove_circle_outline)),
                ]),
              ),
            Row(children: [
              TextButton.icon(onPressed: _addItem, icon: const Icon(Icons.add), label: const Text('Add item')),
              const Spacer(),
              Text('Total: ${tsh(total)}', style: const TextStyle(fontWeight: FontWeight.bold)),
            ]),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Send request')),
      ],
    );
  }
}

// ───────────────────────────── Expenditure ─────────────────────────────

/// Website: Expenditure (expenditures.index).
class ExpendituresSection extends StatelessWidget {
  const ExpendituresSection({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/expenditures',
      builder: (context, d, ctl) {
        final rows = listOf(d['expenditures']);
        final q = ctl.query;
        Future<void> edit([Map<String, dynamic>? r]) async {
          final Map<String, dynamic> form;
          try {
            form = await app.api.page('/expenditures/create');
          } on ApiException catch (e) {
            if (context.mounted) showMessage(context, e.details, error: true);
            return;
          }
          if (!context.mounted) return;
          final current = {for (final t in listOf(r?['contribution_types'])) strOf(t['id']): _amt(pick(t, 'pivot.amount'))};
          final ok = await showFormDialog(context, title: r == null ? 'New expenditure' : 'Edit expenditure', width: 720, fields: [
            F('ministry_id', 'Ministry', type: FieldType.select, required: true, options: opts(listOf(form['ministries']), 'id', 'name'), initial: r?['ministry_id']),
            F('purpose', 'Purpose', required: true, initial: r?['purpose']),
            F('description', 'Description', type: FieldType.multiline, initial: r?['description']),
            if (r == null) F('expenditure_date', 'Date', type: FieldType.date, initial: ymd(DateTime.now())),
            F('allocations', 'Amount from each fund', type: FieldType.amounts, options: opts(listOf(form['contributionTypes']), 'id', 'contribution_name'), initial: current),
          ], onSubmit: (v, _) => r == null
              ? app.api.submit('/expenditures', fields: v)
              : app.api.submit('/expenditures/${r['id']}', method: 'PUT', fields: v));
          if (ok) await ctl.reload();
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader('Expenditure', actions: [
            FilterSelect<String>(
              value: strOf(q['ministry_id']),
              items: [
                const DropdownMenuItem(value: '', child: Text('All ministries')),
                for (final m in listOf(d['ministries'])) DropdownMenuItem(value: strOf(m['id']), child: Text(strOf(m['name']))),
              ],
              onChanged: (v) => ctl.merge({'ministry_id': v}),
            ),
            DateRangeButton(
              from: dateOf(q['start_date']),
              to: dateOf(q['end_date']),
              label: 'Any date',
              onChanged: (a, b) => ctl.merge({'start_date': ymd(a), 'end_date': ymd(b)}),
            ),
            FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('New expenditure')),
            OutlinedButton.icon(onPressed: () => saveDownload(context, '/expenditures/export', query: q), icon: const Icon(Icons.download), label: const Text('Excel')),
            IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
          ]),
          Expanded(
            child: DataGrid(
              rows: rows,
              paginator: mapOf(d['expenditures']),
              onPage: (p) => ctl.merge({'page': p}),
              columns: [
                Col('Date', (r) => day(r['created_at'])),
                Col('Ministry', (r) => strOf(pick(r, 'ministry.name'), '-')),
                Col.field('Purpose', 'purpose'),
                Col('Funds', (r) => [for (final t in listOf(r['contribution_types'])) '${t['contribution_name']} ${money(pick(t, 'pivot.amount'))}'].join(', ')),
                Col.field('Amount', 'amount', money: true),
                Col('By', (r) => r['created_by'] is Map ? strOf(pick(r, 'created_by.name')) : '-'),
              ],
              actions: (r) => [
                RowAction(Icons.edit_outlined, 'Edit', () => edit(r)),
                RowAction(Icons.delete_outline, 'Delete', () => _delete(context, ctl, 'expenditure', '/expenditures/${r['id']}'), color: Brand.bad),
              ],
            ),
          ),
        ]);
      },
    );
  }
}

// ───────────────────────────── Expenses ─────────────────────────────

const _expenseCategories = ['Salaries', 'Utilities', 'Maintenance', 'Event', 'Project', 'Supplies', 'Other'];
const _expenseMethods = ['Cash', 'Bank', 'Mobile Money', 'Cheque', 'Other'];

/// Website: Expenses (expenses.index).
class ExpensesSection extends StatelessWidget {
  const ExpensesSection({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/expenses',
      builder: (context, d, ctl) {
        final rows = listOf(d['expenses']);
        final range = _range(d);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader('Expenses', subtitle: '${day(d['from'])} - ${day(d['to'])}', actions: [
            DateRangeButton(from: dateOf(d['from']), to: dateOf(d['to']), onChanged: (a, b) => ctl.merge({'from_date': ymd(a), 'to_date': ymd(b)})),
            FilledButton.icon(
              onPressed: () async {
                final ok = await showFormDialog(context, title: 'New expense', fields: [
                  F('ministry_id', 'Ministry', type: FieldType.select, options: opts(listOf(d['ministries']), 'id', 'name')),
                  F('category', 'Category', type: FieldType.select, required: true, options: optsOf(_expenseCategories)),
                  const F('amount', 'Amount', type: FieldType.number, required: true),
                  F('payment_method', 'Payment method', type: FieldType.select, required: true, options: optsOf(_expenseMethods)),
                  F('date_incurred', 'Date', type: FieldType.date, required: true, initial: ymd(DateTime.now())),
                  const F('transaction_reference', 'Reference'),
                  const F('receipt_number', 'Receipt number'),
                  const F('description', 'Description', type: FieldType.multiline),
                ], onSubmit: (v, _) => app.api.submit('/expenses', fields: v));
                if (ok) await ctl.reload();
              },
              icon: const Icon(Icons.add),
              label: const Text('New expense'),
            ),
            OutlinedButton.icon(onPressed: () => saveDownload(context, '/expenses/export', query: range), icon: const Icon(Icons.download), label: const Text('Excel')),
            IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
          ]),
          Expanded(
            child: DataGrid(
              rows: rows,
              paginator: mapOf(d['expenses']),
              onPage: (p) => ctl.merge({'page': p}),
              columns: [
                Col('Date', (r) => day(r['date_incurred'])),
                Col.field('Category', 'category'),
                Col('Ministry', (r) => strOf(pick(r, 'ministry.name'), '-')),
                Col.field('Description', 'description'),
                Col.field('Method', 'payment_method'),
                Col.field('Amount', 'amount', money: true),
              ],
              actions: (r) => [
                RowAction(Icons.delete_outline, 'Delete', () => _delete(context, ctl, 'expense', '/expenses/${r['id']}'), color: Brand.bad),
              ],
            ),
          ),
        ]);
      },
    );
  }
}

// ───────────────────────────── Other income ─────────────────────────────

/// Website: Other income (income.index).
class IncomeSection extends StatelessWidget {
  const IncomeSection({super.key});

  static List<F> _fields(List<Map<String, dynamic>> types, [Map<String, dynamic>? r]) => [
        if (r == null)
          F('contribution_type_id', 'Income type', type: FieldType.select, required: true, options: opts(types, 'id', 'contribution_name')),
        F('source_name', 'Received from', required: r == null, initial: r?['source_name']),
        F('source_contact', 'Contact', initial: r?['source_contact']),
        F('amount', 'Amount', type: FieldType.number, required: r == null, initial: r == null ? null : _amt(r['amount'])),
        F('date_received', 'Date received', type: FieldType.date, required: r == null, initial: _d(r?['date_received']) ?? ymd(DateTime.now())),
        F('payment_method', 'Payment method', type: FieldType.select, required: r == null, options: optsOf(['Cash', 'Mobile Money', 'Bank']), initial: r?['payment_method']),
        F('transaction_reference', 'Reference', initial: r?['transaction_reference']),
        F('receipt_number', 'Receipt number', initial: r?['receipt_number']),
        F('bank_name', 'Bank name', initial: r?['bank_name']),
        F('account_name', 'Account name', initial: r?['account_name']),
        F('account_number', 'Account number', initial: r?['account_number']),
        F('description', 'Description', type: FieldType.multiline, initial: r?['description']),
        if (r != null) F('is_verified', 'Verified', type: FieldType.checkbox, initial: r['is_verified']),
      ];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/income',
      builder: (context, d, ctl) {
        final rows = listOf(d['incomes']);
        final types = listOf(d['contributionTypes']);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader('Other income', subtitle: '${day(d['from'])} - ${day(d['to'])}', actions: [
            DateRangeButton(from: dateOf(d['from']), to: dateOf(d['to']), onChanged: (a, b) => ctl.merge({'from_date': ymd(a), 'to_date': ymd(b)})),
            FilledButton.icon(
              onPressed: () async {
                final ok = await showFormDialog(context, title: 'Record income', width: 720, fields: _fields(types),
                    onSubmit: (v, _) => app.api.submit('/income', fields: v));
                if (ok) await ctl.reload();
              },
              icon: const Icon(Icons.add),
              label: const Text('Record income'),
            ),
            OutlinedButton.icon(onPressed: () => saveDownload(context, '/income/export', query: _range(d)), icon: const Icon(Icons.download), label: const Text('Excel')),
            IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
          ]),
          Expanded(
            child: DataGrid(
              rows: rows,
              paginator: mapOf(d['incomes']),
              onPage: (p) => ctl.merge({'page': p}),
              columns: [
                Col('Date', (r) => day(r['date_received'])),
                Col('Type', (r) => strOf(pick(r, 'stewardship.transactions.0.contribution_type.contribution_name'), '-')),
                Col.field('From', 'source_name'),
                Col.field('Method', 'payment_method'),
                Col.field('Reference', 'transaction_reference'),
                Col.field('Amount', 'amount', money: true),
                Col('Verified', (r) => StatusChip(boolOf(r['is_verified']) ? 'verified' : 'pending')),
              ],
              actions: (r) => [
                RowAction(Icons.edit_outlined, 'Edit', () async {
                  final ok = await showFormDialog(context, title: 'Edit income', width: 720, fields: _fields(types, r),
                      onSubmit: (v, _) => app.api.submit('/income/${r['id']}', method: 'PUT', fields: v));
                  if (ok) await ctl.reload();
                }),
                RowAction(Icons.delete_outline, 'Delete', () => _delete(context, ctl, 'income', '/income/${r['id']}'), color: Brand.bad),
              ],
            ),
          ),
        ]);
      },
    );
  }
}

// ───────────────────────────── Foreign currency ─────────────────────────────

/// Website: Foreign currency (foreign-currencies.index).
class ForeignCurrencySection extends StatelessWidget {
  const ForeignCurrencySection({super.key});

  @override
  Widget build(BuildContext context) {
    return ApiPage(
      path: '/currencies/view',
      builder: (context, d, ctl) {
        final codes = [for (final c in (d['availableCurrencies'] as List? ?? const [])) strOf(c)];
        return ListView(children: [
          SectionHeader('Foreign currency contributions', subtitle: '${day(d['start'])} - ${day(d['end'])}', actions: [
            FilterSelect<String>(
              value: strOf(d['currencyCode']),
              items: [const DropdownMenuItem(value: '', child: Text('All currencies')), for (final c in codes) DropdownMenuItem(value: c, child: Text(c))],
              onChanged: (v) => ctl.merge({'currency': v}),
            ),
            DateRangeButton(from: dateOf(d['start']), to: dateOf(d['end']), onChanged: (a, b) => ctl.merge({'start': ymd(a), 'end': ymd(b)})),
          ]),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Wrap(children: [
              for (final s in listOf(d['currencySummary']))
                StatCard('${s['code']} (${s['count']} payments)', '${money(s['total_foreign'])} = ${tsh(s['equivalent_tzs'])}', icon: Icons.currency_exchange, width: 300),
            ]),
          ),
          SizedBox(
            height: 520,
            child: DataGrid(rows: listOf(d['contributors']), emptyText: 'No foreign currency contributions in this period.', columns: [
              Col.field('Member', 'name'),
              Col.field('Membership no.', 'membership_no'),
              Col.field('Phone', 'phone'),
              Col.field('Currencies', 'currencies'),
              Col.field('Payments', 'transaction_count', numeric: true),
              Col.field('Total (foreign)', 'total_foreign', money: true),
            ]),
          ),
        ]);
      },
    );
  }
}

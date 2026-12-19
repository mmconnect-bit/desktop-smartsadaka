import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../ui/data_grid.dart';
import '../ui/fmt.dart';
import '../ui/form_dialog.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Member goals and pledges work the same way on the website: a target per
/// member and contribution type, with payments recorded against it.
class _Kind {
  const _Kind({
    required this.title,
    required this.single,
    required this.list,
    required this.listKey,
    required this.showKey,
    required this.show,
    required this.update,
    required this.delete,
    required this.payment,
    required this.tx,
    required this.amountField,
    required this.startField,
    required this.endField,
    required this.startRequired,
    required this.txRefField,
    required this.minAmount,
  });

  final String title;
  final String single;
  final String list;
  final String listKey;
  final String showKey;
  final String Function(Object id) show;
  final (String, String) Function(Object id) update; // path, method
  final (String, String) Function(Object id) delete;
  final String Function(Object id) payment;
  final String Function(Object id, Object tx) tx;
  final String amountField;
  final String startField;
  final String endField;
  final bool startRequired;
  final String txRefField;
  final String minAmount;
}

final _goals = _Kind(
  title: 'Member goals',
  single: 'goal',
  list: '/member-goals',
  listKey: 'goals',
  showKey: 'goal',
  show: (id) => '/member-goals/$id/show',
  update: (id) => ('/goal/$id/edit', 'PUT'),
  delete: (id) => ('/member-goals/$id/delete', 'DELETE'),
  payment: (id) => '/goal/$id/payment',
  tx: (id, tx) => '/goal/$id/transactions/$tx',
  amountField: 'target_amount',
  startField: 'start_date',
  endField: 'end_date',
  startRequired: false,
  txRefField: 'reference',
  minAmount: '1',
);

final _pledges = _Kind(
  title: 'Pledges',
  single: 'pledge',
  list: '/pledges',
  listKey: 'pledges',
  showKey: 'pledge',
  show: (id) => '/pledges/$id',
  update: (id) => ('/pledges/$id', 'PUT'),
  delete: (id) => ('/pledges/$id', 'DELETE'),
  payment: (id) => '/pledges/$id/payment',
  tx: (id, tx) => '/pledges/$id/transactions/$tx',
  amountField: 'pledged_amount',
  startField: 'pledge_date',
  endField: 'due_date',
  startRequired: true,
  txRefField: 'transaction_reference',
  minAmount: '0.01',
);

/// Website: Member goals (member-goals.index).
class GoalsSection extends StatelessWidget {
  const GoalsSection({super.key});
  @override
  Widget build(BuildContext context) => _CommitmentList(kind: _goals);
}

/// Website: Pledges (pledges.index).
class PledgesSection extends StatelessWidget {
  const PledgesSection({super.key});
  @override
  Widget build(BuildContext context) => _CommitmentList(kind: _pledges);
}

String? _d(Object? v) => v == null ? null : strOf(v).split('T').first;

class _CommitmentList extends StatelessWidget {
  const _CommitmentList({required this.kind});
  final _Kind kind;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: kind.list,
      builder: (context, d, ctl) {
        final rows = listOf(d[kind.listKey]);

        Future<void> edit([Map<String, dynamic>? row]) async {
          // Members and contribution types come from the website's create page.
          final Map<String, dynamic> form;
          try {
            form = await app.api.page('${kind.list}/create');
          } catch (e) {
            if (context.mounted) showMessage(context, '$e', error: true);
            return;
          }
          if (!context.mounted) return;
          final r = row ?? const <String, dynamic>{};
          final (path, method) = row == null ? (kind.list, 'POST') : kind.update(row['id']);
          final ok = await showFormDialog(
            context,
            title: row == null ? 'New ${kind.single}' : 'Edit ${kind.single}',
            fields: [
              F('member_id', 'Member', type: FieldType.select, required: true, options: opts(listOf(form['members']), 'id', 'full_name'),
                  initial: r['member_id']),
              F('contribution_type_id', 'Contribution type', type: FieldType.select, required: true,
                  options: opts(listOf(form['contributionTypes']), 'id', 'contribution_name'), initial: r['contribution_type_id']),
              F(kind.amountField, 'Amount', type: FieldType.number, required: true, initial: r[kind.amountField] == null ? null : money(r[kind.amountField]).replaceAll(',', '')),
              F(kind.startField, kind == _pledges ? 'Pledge date' : 'Start date', type: FieldType.date, required: kind.startRequired,
                  initial: _d(r[kind.startField]) ?? (row == null && kind.startRequired ? ymd(DateTime.now()) : null)),
              F(kind.endField, kind == _pledges ? 'Due date' : 'End date', type: FieldType.date, initial: _d(r[kind.endField])),
              F('notes', 'Notes', type: FieldType.multiline, initial: r['notes']),
            ],
            onSubmit: (v, _) => app.api.submit(path, method: method, fields: v),
          );
          if (ok) await ctl.reload();
        }

        final total = rows.fold<double>(0, (a, r) => a + numOf(r[kind.amountField]));
        final paid = rows.fold<double>(0, (a, r) => a + numOf(r['paid_amount'] ?? r['transactions_sum_amount']));

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader(kind.title, subtitle: 'Total ${tsh(total)} - paid ${tsh(paid)}', actions: [
            FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: Text('New ${kind.single}')),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await showFormDialog(context, title: 'Import ${kind.title.toLowerCase()}', submitLabel: 'Import', fields: const [
                  F('excel_file', 'Excel / CSV file', type: FieldType.file, required: true, extensions: ['xlsx', 'xls', 'csv']),
                ], onSubmit: (v, files) => app.api.submit('${kind.list}/import', files: files));
                if (ok) await ctl.reload();
              },
              icon: const Icon(Icons.upload_file),
              label: const Text('Import'),
            ),
            OutlinedButton.icon(
              onPressed: () => saveDownload(context, '${kind.list}/import-template'),
              icon: const Icon(Icons.description_outlined),
              label: const Text('Template'),
            ),
            IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
          ]),
          Expanded(
            child: DataGrid(
              rows: rows,
              paginator: mapOf(d[kind.listKey]),
              onPage: (p) => ctl.merge({'page': p}),
              onRowTap: (r) => _openDetails(context, kind, r['id'], ctl),
              columns: [
                Col('Member', (r) => strOf(pick(r, 'member.full_name'), '-')),
                Col('Contribution', (r) => strOf(pick(r, 'contribution_type.contribution_name'), '-')),
                Col.field('Amount', kind.amountField, money: true),
                Col('Paid', (r) => numOf(r['paid_amount'] ?? r['transactions_sum_amount']), numeric: true),
                Col('Remaining', (r) => numOf(r[kind.amountField]) - numOf(r['paid_amount'] ?? r['transactions_sum_amount']), numeric: true),
                Col('From', (r) => day(r[kind.startField])),
                Col('To', (r) => day(r[kind.endField])),
                Col('Status', (r) => StatusChip(r['status'])),
              ],
              actions: (r) => [
                RowAction(Icons.visibility_outlined, 'Details & payments', () => _openDetails(context, kind, r['id'], ctl)),
                RowAction(Icons.edit_outlined, 'Edit', () => edit(r)),
                RowAction(Icons.delete_outline, 'Delete', () async {
                  if (!await confirm(context, 'Delete ${kind.single}', 'Delete this ${kind.single} and its payments?', yes: 'Delete', destructive: true)) return;
                  final (path, method) = kind.delete(r['id']);
                  if (context.mounted && await runAction(context, () => app.api.submit(path, method: method))) await ctl.reload();
                }, color: Brand.bad),
              ],
            ),
          ),
        ]);
      },
    );
  }
}

Future<void> _openDetails(BuildContext context, _Kind kind, Object id, PageCtl listCtl) async {
  await showPanel(context, title: kind == _goals ? 'Goal details' : 'Pledge details', width: 820, builder: (_) {
    return ApiPage(
      path: kind.show(id),
      builder: (context, d, ctl) {
        final app = AppScope.read(context);
        final item = mapOf(d[kind.showKey]);
        final txs = listOf(item['transactions']);
        final accounts = listOf(d['paymentAccounts']);
        final currencies = listOf(d['currencies']);

        Future<void> pay() async {
          final ok = await showFormDialog(context, title: 'Record payment', fields: [
            F('amount', 'Amount', type: FieldType.number, required: true),
            F('payment_date', 'Payment date', type: FieldType.date, initial: ymd(DateTime.now())),
            F('payment_method', 'Payment method', type: FieldType.select, required: true, initial: 'cash', options: [
              const Opt('cash', 'Cash'),
              ...opts(accounts, 'id', (Map<String, dynamic> a) => '${a['provider']} - ${a['account_number']}'),
            ]),
            F('currency_code', 'Currency', type: FieldType.select, initial: 'TZS', options: [
              const Opt('TZS', 'TZS'),
              ...[for (final c in currencies) if (strOf(c['code']).toUpperCase() != 'TZS') Opt(strOf(c['code']).toUpperCase(), strOf(c['code']))],
            ]),
            const F('transaction_reference', 'Reference'),
            const F('notes', 'Notes', type: FieldType.multiline),
          ], onSubmit: (v, _) => app.api.submit(kind.payment(id), fields: v));
          if (ok) {
            await ctl.reload();
            await listCtl.reload();
          }
        }

        Future<void> editTx(Map<String, dynamic> t) async {
          final ok = await showFormDialog(context, title: 'Edit payment', fields: [
            F('amount', 'Amount', type: FieldType.number, required: true, initial: money(t['amount']).replaceAll(',', '')),
            F('payment_date', 'Payment date', type: FieldType.date, required: true, initial: _d(t['payment_date'])),
            F('payment_method', 'Payment method', type: FieldType.select, options: optsOf(['Cash', 'Bank', 'Mobile Money']), initial: t['payment_method']),
            F(kind.txRefField, 'Reference', initial: t[kind.txRefField] ?? t['reference'] ?? t['transaction_reference']),
            F('notes', 'Notes', type: FieldType.multiline, initial: t['notes']),
          ], onSubmit: (v, _) => app.api.submit(kind.tx(id, t['id']), method: 'PUT', fields: v));
          if (ok) {
            await ctl.reload();
            await listCtl.reload();
          }
        }

        final target = numOf(item[kind.amountField]);
        final paid = txs.fold<double>(0, (a, t) => a + numOf(t['amount']));
        return ListView(padding: const EdgeInsets.all(20), children: [
          InfoTable([
            ('Member', pick(item, 'member.full_name')),
            ('Phone', pick(item, 'member.phone_number')),
            ('Contribution', pick(item, 'contribution_type.contribution_name')),
            ('Amount', tsh(target)),
            ('Paid', tsh(paid)),
            ('Remaining', tsh(target - paid)),
            ('Period', '${day(item[kind.startField])} - ${day(item[kind.endField])}'),
            ('Status', StatusChip(item['status'])),
            ('Notes', item['notes']),
          ]),
          const SizedBox(height: 12),
          LinearProgressIndicator(value: target <= 0 ? 0 : (paid / target).clamp(0, 1), minHeight: 8),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: Text('Payments', style: Theme.of(context).textTheme.titleMedium)),
            FilledButton.icon(onPressed: pay, icon: const Icon(Icons.add), label: const Text('Record payment')),
          ]),
          if (txs.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No payments yet.')),
          for (final t in txs)
            Card(
              child: ListTile(
                title: Text('${tsh(t['amount'])} - ${strOf(t['payment_method'], '')}'),
                subtitle: Text([day(t['payment_date']), strOf(t[kind.txRefField] ?? t['reference'] ?? t['transaction_reference'], ''), strOf(t['notes'], '')]
                    .where((s) => s.isNotEmpty)
                    .join(' - ')),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  RowAction(Icons.edit_outlined, 'Edit', () => editTx(t)),
                  RowAction(Icons.delete_outline, 'Delete', () async {
                    if (!await confirm(context, 'Delete payment', 'Delete this payment of ${tsh(t['amount'])}?', yes: 'Delete', destructive: true)) return;
                    if (context.mounted && await runAction(context, () => app.api.delete(kind.tx(id, t['id'])))) {
                      await ctl.reload();
                      await listCtl.reload();
                    }
                  }, color: Brand.bad),
                ]),
              ),
            ),
        ]);
      },
    );
  });
}

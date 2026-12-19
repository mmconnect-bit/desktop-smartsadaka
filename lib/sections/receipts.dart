import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../screens/printer_settings_screen.dart';
import '../ui/data_grid.dart';
import '../ui/fmt.dart';
import '../ui/form_dialog.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Website: Receipts (receipts.index) – verify, reject, edit, print to the
/// thermal printer, send SMS / WhatsApp.
class ReceiptsSection extends StatelessWidget {
  const ReceiptsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return ApiPage(
      path: '/receipts',
      builder: (context, d, ctl) => _ReceiptTabs(data: d, ctl: ctl),
    );
  }
}

class _Tab {
  const _Tab(this.key, this.label, this.icon, this.kind);
  final String key;
  final String label;
  final IconData icon;
  final _Kind kind;
}

enum _Kind { review, rejected, print, sms }

const _tabs = [
  _Tab('mobileReceipts', 'From mobile', Icons.phone_android, _Kind.review),
  _Tab('unverifiedReceipts', 'Pending', Icons.hourglass_empty, _Kind.review),
  _Tab('rejectedReceipts', 'Rejected', Icons.block, _Kind.rejected),
  _Tab('printingReceipts', 'Verified / print', Icons.print, _Kind.print),
  _Tab('messageQueue', 'Send SMS', Icons.sms, _Kind.sms),
];

class _ReceiptTabs extends StatefulWidget {
  const _ReceiptTabs({required this.data, required this.ctl});
  final Map<String, dynamic> data;
  final PageCtl ctl;

  @override
  State<_ReceiptTabs> createState() => _ReceiptTabsState();
}

class _ReceiptTabsState extends State<_ReceiptTabs> with SingleTickerProviderStateMixin {
  late final _tab = TabController(length: _tabs.length, vsync: this);
  final _selected = <String, Set<int>>{};
  bool _busy = false;

  Map<String, dynamic> get d => widget.data;

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_ReceiptTabs old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _selected.clear();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final q = widget.ctl.query;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionHeader('Receipts', actions: [
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'all', label: Text('All users')),
            ButtonSegment(value: 'mine', label: Text('Recorded by me')),
          ],
          selected: {strOf(d['userFilter'], 'all')},
          onSelectionChanged: (s) => widget.ctl.merge({'filter_user': s.first}),
        ),
        SizedBox(
          width: 200,
          child: TextField(
            controller: TextEditingController(text: strOf(q['search'])),
            decoration: const InputDecoration(isDense: true, hintText: 'Receipt no. or member', prefixIcon: Icon(Icons.search)),
            onSubmitted: (v) => widget.ctl.merge({'search': v.trim()}),
          ),
        ),
        DateRangeButton(
          from: dateOf(q['from_date']),
          to: dateOf(q['to_date']),
          label: 'Any date',
          onChanged: (a, b) => widget.ctl.merge({'from_date': ymd(a), 'to_date': ymd(b)}),
        ),
        if (q.isNotEmpty) TextButton(onPressed: () => widget.ctl.setQuery({}), child: const Text('Clear filters')),
        IconButton(onPressed: widget.ctl.reload, icon: const Icon(Icons.refresh), tooltip: 'Refresh'),
        OutlinedButton.icon(onPressed: () => _signature(context), icon: const Icon(Icons.draw_outlined), label: const Text('Signature')),
      ]),
      TabBar(
        controller: _tab,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        tabs: [
          for (final t in _tabs)
            Tab(
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(t.icon, size: 18),
                const SizedBox(width: 6),
                Text(t.label),
                const SizedBox(width: 6),
                Badge(label: Text('${listOf(d[t.key]).length}'), backgroundColor: Theme.of(context).colorScheme.secondary),
              ]),
            ),
        ],
      ),
      // The server sends the latest 500 verified receipts (ReceiptController::TAB_LIMIT).
      if (listOf(d['printingReceipts']).length >= 500 || listOf(d['messageQueue']).length >= 500)
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 6, 20, 0),
          child: Text('Showing the latest 500. Use the date filter or search to find older receipts.'),
        ),
      Expanded(
        child: AbsorbPointer(
          absorbing: _busy,
          child: TabBarView(controller: _tab, children: [for (final t in _tabs) _table(context, app, t)]),
        ),
      ),
    ]);
  }

  Widget _table(BuildContext context, AppState app, _Tab t) {
    final rows = listOf(d[t.key]);
    final selected = _selected.putIfAbsent(t.key, () => <int>{});
    final ids = selected.toList();
    final canRollback = app.profile!.can('can_rollback_receipt');

    final toolbar = <Widget>[
      if (t.kind == _Kind.review && t.key == 'unverifiedReceipts')
        FilledButton.icon(
          onPressed: ids.isEmpty ? null : () => _do(context, () => app.api.submit('/verify/bulk-receipt', fields: {'receipt_ids': ids})),
          icon: const Icon(Icons.done_all),
          label: const Text('Verify selected'),
        ),
      if (t.kind == _Kind.print)
        FilledButton.icon(
          onPressed: ids.isEmpty ? null : () => _print(context, app, rows, selected),
          icon: const Icon(Icons.print),
          label: Text('Print selected (${ids.length})'),
        ),
      if (t.kind == _Kind.print || t.kind == _Kind.sms)
        OutlinedButton.icon(
          onPressed: ids.isEmpty ? null : () => _sendSms(context, app, ids),
          icon: const Icon(Icons.sms_outlined),
          label: const Text('Send SMS'),
        ),
      if ((t.kind == _Kind.print || t.kind == _Kind.sms) && d['whatsappOn'] == true)
        OutlinedButton.icon(
          onPressed: ids.isEmpty ? null : () => _do(context, () => app.api.submit('/receipts/send-whatsapp', fields: {'ids': ids})),
          icon: const Icon(Icons.chat_outlined),
          label: const Text('Send WhatsApp'),
        ),
    ];

    return DataGrid(
      rows: rows,
      selected: selected,
      onSelectionChanged: (s) => setState(() => _selected[t.key] = s),
      onRowTap: (r) => _details(context, r),
      emptyText: 'No receipts here.',
      toolbar: toolbar,
      columns: [
        Col.field('No.', 'id', numeric: true),
        Col('Date', (r) => dayTime(r['created_at'])),
        Col('Member', (r) => strOf(pick(r, 'member.full_name'), '-')),
        Col('Phone', (r) => strOf(pick(r, 'member.phone_number'), '')),
        Col('Contributions', (r) => [
              for (final tx in listOf(r['transactions']))
                '${pick(tx, 'contribution_type.contribution_name') ?? ''} ${money(tx['amount_foreign'] ?? tx['amount'])}',
            ].join(', ')),
        Col.field('Total', 'total_amount', money: true),
        Col.field('Method', 'payment_method'),
        Col.field('Reference', 'transaction_reference'),
        Col('Status', (r) => StatusChip(r['status'])),
        if (t.kind == _Kind.print || t.kind == _Kind.sms) Col('SMS', (r) => listOf(r['messages']).isEmpty ? '-' : 'Sent (${listOf(r['messages']).length})'),
        if (t.kind == _Kind.rejected) Col.field('Reason', 'rejected_reason'),
      ],
      actions: (r) {
        final id = intOf(r['id'])!;
        final verified = strOf(r['status']).toUpperCase() == 'VERIFIED';
        return [
          if (t.kind == _Kind.review || t.kind == _Kind.rejected)
            RowAction(Icons.check_circle_outline, 'Verify', () => _do(context, () => app.api.submit('/receipts/verify/$id')),
                color: Brand.ok),
          if (t.kind == _Kind.review)
            RowAction(Icons.cancel_outlined, 'Reject', () async {
              final reason = await askText(context, 'Reject receipt #$id', 'Reason');
              if (reason != null && context.mounted) {
                await _do(context, () => app.api.submit('/receipts/unverify/$id', fields: {'unverify_reason': reason}));
              }
            }, color: Brand.bad),
          if (!verified) RowAction(Icons.edit_outlined, 'Edit', () => _edit(context, app, r)),
          if (verified && canRollback)
            RowAction(Icons.undo, 'Roll back (reject)', () async {
              if (await confirm(context, 'Roll back receipt #$id', 'Mark this verified receipt as rejected and reverse its ledger entries?',
                  destructive: true)) {
                if (context.mounted) await _do(context, () => app.api.submit('/receipts/$id/rollback'));
              }
            }),
          RowAction(Icons.print_outlined, 'Print this receipt', () => _print(context, app, rows, {id})),
        ];
      },
    );
  }

  Future<void> _do(BuildContext context, Future<Map<String, dynamic>> Function() call) async {
    setState(() => _busy = true);
    final ok = await runAction(context, call);
    if (mounted) setState(() => _busy = false);
    if (ok) await widget.ctl.reload();
  }

  Future<void> _sendSms(BuildContext context, AppState app, List<int> ids) async {
    if (!await confirm(context, 'Send SMS', 'Send the receipt SMS to ${ids.length} member(s)?', yes: 'Send')) return;
    if (context.mounted) await _do(context, () => app.api.submit('/receipts/send-message', fields: {'ids': ids}));
  }

  /// Prints straight to the receipt printer, in the order shown in the table.
  Future<void> _print(BuildContext context, AppState app, List<Map<String, dynamic>> rows, Set<int> ids) async {
    var config = app.store.printer;
    if (!config.isConfigured) {
      final setup = await confirm(context, 'No receipt printer selected',
          'Choose the 80mm thermal printer connected to this computer first.', yes: 'Choose printer');
      if (!setup || !context.mounted) return;
      await showPanel(context, title: 'Receipt printer', builder: (_) => const PrinterSettingsScreen());
      config = app.store.printer;
      if (!config.isConfigured || !context.mounted) return;
    }
    final ordered = [for (final r in rows) intOf(r['id'])].where((id) => ids.contains(id)).cast<int>().toList();
    setState(() => _busy = true);
    showMessage(context, 'Printing ${ordered.length} receipt(s) on ${config.printerName}...');
    final result = await app.printer.printReceipts(ordered, config);
    if (!mounted) return;
    setState(() => _busy = false);
    if (context.mounted) {
      showMessage(context, result.ok ? 'Printed ${result.printed} receipt(s).' : result.error!, error: !result.ok);
    }
  }

  Future<void> _edit(BuildContext context, AppState app, Map<String, dynamic> r) async {
    final id = intOf(r['id']);
    final types = listOf(d['contributionTypes']);
    final current = {
      for (final tx in listOf(r['transactions'])) strOf(tx['contribution_type_id']): money(tx['amount_foreign'] ?? tx['amount']).replaceAll(',', ''),
    };
    final saved = await showFormDialog(
      context,
      title: 'Edit receipt #$id',
      width: 720,
      fields: [
        F('amounts', 'Amounts', type: FieldType.amounts, options: opts(types, 'id', 'contribution_name'), initial: current),
        F('payment_method', 'Payment method (empty = cash)', type: FieldType.select,
            options: opts(listOf(d['paymentAccounts']), 'id', (Map<String, dynamic> a) => '${a['provider']} - ${a['account_number']}')),
        F('transaction_reference', 'Reference', initial: r['transaction_reference']),
        F('edit_reason', 'Reason for the change', type: FieldType.multiline),
        const F('attachment', 'Attachment (image)', type: FieldType.file, extensions: ['jpg', 'jpeg', 'png', 'gif']),
      ],
      onSubmit: (v, files) => app.api.submit('/receipts/$id/edit-transactions', fields: v, files: files),
    );
    if (saved) await widget.ctl.reload();
  }

  Future<void> _signature(BuildContext context) async {
    final app = AppScope.read(context);
    await showFormDialog(
      context,
      title: 'Receipt signature',
      fields: const [F('signature', 'Signature image (PNG/JPG)', type: FieldType.file, required: true, extensions: ['png', 'jpg', 'jpeg'])],
      onSubmit: (v, files) => app.api.submit('/receipt-settings', method: 'PUT', files: files),
    );
  }

  void _details(BuildContext context, Map<String, dynamic> r) {
    showPanel(context, title: 'Receipt #${r['id']}', builder: (_) => ListView(padding: const EdgeInsets.all(20), children: [
          InfoTable([
            ('Member', pick(r, 'member.full_name')),
            ('Phone', pick(r, 'member.phone_number')),
            ('Date', dayTime(r['created_at'])),
            ('Status', StatusChip(r['status'])),
            ('Payment method', r['payment_method']),
            ('Reference', r['transaction_reference']),
            ('Total', tsh(r['total_amount'])),
            ('Description', r['description']),
            if (r['edit_reason'] != null) ('Edit reason', r['edit_reason']),
            if (r['rejected_reason'] != null) ('Rejection reason', r['rejected_reason']),
          ]),
          const SizedBox(height: 16),
          Text('Contributions', style: Theme.of(context).textTheme.titleMedium),
          for (final tx in listOf(r['transactions']))
            ListTile(
              dense: true,
              title: Text(strOf(pick(tx, 'contribution_type.contribution_name'))),
              trailing: Text('${tx['currency_code'] ?? 'TZS'} ${money(tx['amount_foreign'] ?? tx['amount'])}'),
            ),
          if (listOf(r['messages']).isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Messages sent', style: Theme.of(context).textTheme.titleMedium),
            for (final m in listOf(r['messages']))
              ListTile(dense: true, title: Text(strOf(m['message'])), subtitle: Text('${dayTime(m['created_at'])} - ${m['status'] ?? ''}')),
          ],
        ]));
  }
}

import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../app_state.dart';
import '../printing/windows_printer.dart';
import '../ui/data_grid.dart';
import '../ui/fmt.dart';
import '../ui/form_dialog.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

Future<void> _delete(BuildContext context, PageCtl ctl, String what, String path) async {
  if (!await confirm(context, 'Delete $what', 'Delete this $what? This cannot be undone.', yes: 'Delete', destructive: true)) return;
  if (!context.mounted) return;
  if (await runAction(context, () => AppScope.read(context).api.delete(path))) await ctl.reload();
}

// ───────────────────────────── Settings ─────────────────────────────

/// Website: Settings (users.settings) – church, receipt message, payment
/// accounts, contribution types, currencies, reminders and approval flows.
class SettingsSection extends StatelessWidget {
  const SettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    return ApiPage(
      path: '/user/settings',
      builder: (context, d, ctl) => DefaultTabController(
        length: 6,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader('Settings', actions: [IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh))]),
          const TabBar(isScrollable: true, tabs: [
            Tab(text: 'Church'),
            Tab(text: 'Receipt message'),
            Tab(text: 'Payment accounts'),
            Tab(text: 'Contribution types'),
            Tab(text: 'Currencies'),
            Tab(text: 'Reminders & approvals'),
          ]),
          Expanded(
            child: TabBarView(children: [
              const _ChurchTab(),
              _ReceiptMessageTab(message: strOf(d['receiptMessage'])),
              _AccountsTab(rows: listOf(d['accounts']), ctl: ctl),
              _ContributionTypesTab(rows: listOf(d['contributions']), ctl: ctl),
              _CurrenciesTab(rows: listOf(d['currencies']), ctl: ctl),
              const _RemindersTab(),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Settings read from /desktop/settings (the website reads them in Blade).
class _ChurchTab extends StatelessWidget {
  const _ChurchTab();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/desktop/settings',
      builder: (context, d, ctl) {
        final c = mapOf(d['church']);
        return ListView(padding: const EdgeInsets.all(20), children: [
          InfoTable([
            ('Church name', c['church_name']),
            ('Conference', '${c['conference_name'] ?? ''} (${c['conference_abbr'] ?? ''})'),
            ('Address', c['address']),
            ('Phone', c['phone']),
            ('E-mail', c['email']),
            ('Currency', c['currency']),
          ]),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              icon: const Icon(Icons.edit),
              label: const Text('Edit church details'),
              onPressed: () async {
                final ok = await showFormDialog(context, title: 'Church details', width: 680, fields: [
                  F('church_name', 'Church name', required: true, initial: c['church_name']),
                  F('conference_name', 'Conference name', required: true, initial: c['conference_name']),
                  F('conference_abbr', 'Conference abbreviation', required: true, initial: c['conference_abbr']),
                  F('address', 'Address', type: FieldType.multiline, initial: c['address']),
                  F('phone', 'Phone', initial: c['phone']),
                  F('email', 'E-mail', initial: c['email']),
                  F('currency', 'Currency (3 letters)', initial: c['currency'] ?? 'TZS'),
                  const F('logo', 'Logo', type: FieldType.file, extensions: ['png', 'jpg', 'jpeg', 'gif', 'svg']),
                ], onSubmit: (v, files) => app.api.submit('/church-settings', fields: v, files: files));
                if (ok) {
                  await ctl.reload();
                  await app.refreshProfile();
                }
              },
            ),
          ),
          const SizedBox(height: 8),
          Text('Receipts from this computer print on the printer chosen under "This computer > Printer".',
              style: Theme.of(context).textTheme.bodySmall),
        ]);
      },
    );
  }
}

class _ReceiptMessageTab extends StatefulWidget {
  const _ReceiptMessageTab({required this.message});
  final String message;

  @override
  State<_ReceiptMessageTab> createState() => _ReceiptMessageTabState();
}

class _ReceiptMessageTabState extends State<_ReceiptMessageTab> {
  late final _text = TextEditingController(text: widget.message);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(padding: const EdgeInsets.all(20), children: [
      const Text('Message sent with each receipt (SMS / WhatsApp).'),
      const SizedBox(height: 8),
      TextField(controller: _text, maxLines: 6, decoration: const InputDecoration()),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: FilledButton.icon(
          icon: const Icon(Icons.save),
          label: const Text('Save message'),
          onPressed: () => runAction(context, () => AppScope.read(context).api.submit('/messageSetting/controller', fields: {'receipt_message': _text.text})),
        ),
      ),
    ]);
  }
}

class _AccountsTab extends StatelessWidget {
  const _AccountsTab({required this.rows, required this.ctl});
  final List<Map<String, dynamic>> rows;
  final PageCtl ctl;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.read(context);
    Future<void> edit([Map<String, dynamic>? a]) async {
      final ok = await showFormDialog(context, title: a == null ? 'New payment account' : 'Edit account', fields: [
        if (a == null) F('type', 'Type', type: FieldType.select, required: true, options: const [Opt('bank', 'Bank'), Opt('mobile_money', 'Mobile money')]),
        F('provider', 'Bank / provider', required: true, initial: a?['provider']),
        F('account_number', 'Account / phone number', required: true, initial: a?['account_number']),
        F('holder_name', 'Account holder', required: true, initial: a?['holder_name']),
        F('branch', 'Branch', initial: a?['branch']),
        F('notes', 'Notes', type: FieldType.multiline, initial: a?['notes']),
        if (a != null) F('is_active', 'Active', type: FieldType.checkbox, initial: boolOf(a['is_active'])),
      ], onSubmit: (v, _) => a == null ? app.api.submit('/accounts', fields: v) : app.api.submit('/accounts/${a['id']}', method: 'PUT', fields: v));
      if (ok) await ctl.reload();
    }

    return DataGrid(
      rows: rows,
      toolbar: [FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('New account'))],
      columns: [
        Col('Type', (r) => humanize(strOf(r['type']))),
        Col.field('Provider', 'provider'),
        Col.field('Number', 'account_number'),
        Col.field('Holder', 'holder_name'),
        Col.field('Branch', 'branch'),
        Col('Active', (r) => StatusChip(boolOf(r['is_active']) ? 'active' : 'inactive')),
      ],
      actions: (r) => [
        RowAction(Icons.edit_outlined, 'Edit', () => edit(r)),
        RowAction(Icons.delete_outline, 'Delete', () => _delete(context, ctl, 'account', '/accounts/${r['id']}'), color: Brand.bad),
      ],
    );
  }
}

class _ContributionTypesTab extends StatelessWidget {
  const _ContributionTypesTab({required this.rows, required this.ctl});
  final List<Map<String, dynamic>> rows;
  final PageCtl ctl;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.read(context);
    Future<void> edit([Map<String, dynamic>? t]) async {
      final ok = await showFormDialog(context, title: t == null ? 'New contribution type' : 'Edit contribution type', fields: [
        F('contribution_name', 'Name', required: true, initial: t?['contribution_name']),
        F('church_percentage', 'Church %', type: FieldType.number, required: true, initial: t?['church_percentage'] ?? 100),
        F('conference_percentage', 'Conference %', type: FieldType.number, required: true, initial: t?['conference_percentage'] ?? 0),
        F('level', 'Level', type: FieldType.select, required: true, options: const [Opt('A', 'A - members contribute'), Opt('B', 'B - other income')], initial: t?['level'] ?? 'A'),
        F('description', 'Description', type: FieldType.multiline, initial: t?['description']),
      ], onSubmit: (v, _) => t == null ? app.api.submit('/contribution/store', fields: v) : app.api.submit('/contribution/edit/${t['id']}', method: 'PUT', fields: v));
      if (ok) await ctl.reload();
    }

    return DataGrid(
      rows: rows,
      toolbar: [FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('New type'))],
      columns: [
        Col.field('Name', 'contribution_name'),
        Col('Church %', (r) => numOf(r['church_percentage']), numeric: true),
        Col('Conference %', (r) => numOf(r['conference_percentage']), numeric: true),
        Col.field('Level', 'level'),
        Col.field('Description', 'description'),
      ],
      actions: (r) => [
        RowAction(Icons.edit_outlined, 'Edit', () => edit(r)),
        RowAction(Icons.delete_outline, 'Delete', () => _delete(context, ctl, 'contribution type', '/contribution/${r['id']}'), color: Brand.bad),
      ],
    );
  }
}

class _CurrenciesTab extends StatelessWidget {
  const _CurrenciesTab({required this.rows, required this.ctl});
  final List<Map<String, dynamic>> rows;
  final PageCtl ctl;

  static Object? _rate(Map<String, dynamic> c) {
    final rates = listOf(c['rates']);
    return rates.isEmpty ? null : rates.first['rate'];
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.read(context);
    return DataGrid(
      rows: rows,
      toolbar: [
        FilledButton.icon(
          onPressed: () async {
            final ok = await showFormDialog(context, title: 'New currency', fields: const [
              F('code', 'Code (e.g. USD)', required: true),
              F('name', 'Name', required: true),
              F('rate', 'Rate in TZS', type: FieldType.number, required: true),
            ], onSubmit: (v, _) => app.api.submit('/settings/currencies', fields: v));
            if (ok) await ctl.reload();
          },
          icon: const Icon(Icons.add),
          label: const Text('New currency'),
        ),
      ],
      columns: [
        Col.field('Code', 'code'),
        Col.field('Name', 'name'),
        Col('Rate (TZS)', (r) => r['is_base'] == true || r['is_base'] == 1 ? 'Base' : money(_rate(r)), numeric: true),
        Col('Active', (r) => StatusChip(boolOf(r['active']) ? 'active' : 'inactive')),
      ],
      actions: (r) => [
        RowAction(Icons.currency_exchange, 'Update rate', () async {
          final rate = await askText(context, 'Rate for ${r['code']}', '1 ${r['code']} = ? TZS', maxLines: 1, initial: strOf(_rate(r)));
          if (rate == null || !context.mounted) return;
          if (await runAction(context, () => app.api.submit('/settings/currencies/${r['id']}/rate', method: 'PATCH', fields: {'rate': rate}))) await ctl.reload();
        }),
        RowAction(Icons.delete_outline, 'Delete', () => _delete(context, ctl, 'currency', '/settings/currencies/${r['id']}'), color: Brand.bad),
      ],
    );
  }
}

class _RemindersTab extends StatelessWidget {
  const _RemindersTab();

  static const _freq = [Opt('daily', 'Daily'), Opt('weekly', 'Weekly'), Opt('monthly', 'Monthly')];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/desktop/settings',
      builder: (context, d, ctl) {
        final c = mapOf(d['church']);
        String time(Object? v) => strOf(v).length >= 5 ? strOf(v).substring(0, 5) : strOf(v);
        return ListView(padding: const EdgeInsets.all(20), children: [
          Text('Reminders', style: Theme.of(context).textTheme.titleMedium),
          InfoTable([
            ('Goal reminders', boolOf(c['goal_reminder_enabled']) ? '${humanize(strOf(c['goal_reminder_frequency']))} at ${time(c['goal_reminder_time'])}' : 'Off'),
            ('Pledge reminders', boolOf(c['pledge_reminder_enabled']) ? '${humanize(strOf(c['pledge_reminder_frequency']))} at ${time(c['pledge_reminder_time'])}' : 'Off'),
          ]),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.alarm),
              label: const Text('Edit reminders'),
              onPressed: () async {
                final ok = await showFormDialog(context, title: 'Reminders', width: 720, fields: [
                  const F.heading('Goals'),
                  F('goal_reminder_enabled', 'Send goal reminders', type: FieldType.checkbox, initial: boolOf(c['goal_reminder_enabled'])),
                  F('goal_reminder_frequency', 'How often', type: FieldType.select, options: _freq, initial: c['goal_reminder_frequency']),
                  F('goal_reminder_time', 'Time (HH:MM)', type: FieldType.time, initial: time(c['goal_reminder_time'])),
                  F('goal_reminder_message', 'Message ({name} {church} {type} {target} {paid} {remaining})', type: FieldType.multiline, required: true, initial: d['goal_reminder_message']),
                  const F.heading('Pledges'),
                  F('pledge_reminder_enabled', 'Send pledge reminders', type: FieldType.checkbox, initial: boolOf(c['pledge_reminder_enabled'])),
                  F('pledge_reminder_frequency', 'How often', type: FieldType.select, options: _freq, initial: c['pledge_reminder_frequency']),
                  F('pledge_reminder_time', 'Time (HH:MM)', type: FieldType.time, initial: time(c['pledge_reminder_time'])),
                  F('pledge_reminder_message', 'Message ({name} {church} {type} {pledged} {paid} {remaining} {due_date})', type: FieldType.multiline, required: true, initial: d['pledge_reminder_message']),
                ], onSubmit: (v, _) => app.api.submit('/settings/reminders', fields: v));
                if (ok) await ctl.reload();
              },
            ),
          ),
          const Divider(height: 40),
          Text('Approval flows', style: Theme.of(context).textTheme.titleMedium),
          InfoTable([
            ('Money requests', humanize(strOf(c['money_request_flow'], 'direct'))),
            ('Conference reports', humanize(strOf(c['report_verification_flow'], 'elder_pastor'))),
            ('Payroll', humanize(strOf(d['payroll_approval_flow'], 'two_step'))),
          ]),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              icon: const Icon(Icons.account_tree_outlined),
              label: const Text('Edit approval flows'),
              onPressed: () async {
                final ok = await showFormDialog(context, title: 'Approval flows', fields: [
                  F('money_request_flow', 'Money requests', type: FieldType.select, required: true, initial: c['money_request_flow'] ?? 'direct', options: const [
                    Opt('direct', 'Treasurer only'),
                    Opt('elder_treasurer', 'Elder, then treasurer'),
                    Opt('elder_pastor_treasurer', 'Elder, pastor, then treasurer'),
                    Opt('full_chain', 'Full chain'),
                  ]),
                  F('report_verification_flow', 'Conference report verification', type: FieldType.select, required: true, initial: c['report_verification_flow'] ?? 'elder_pastor', options: const [
                    Opt('none', 'No verification'),
                    Opt('elder_only', 'Elder only'),
                    Opt('pastor_only', 'Pastor only'),
                    Opt('elder_pastor', 'Elder, then pastor'),
                  ]),
                  F('payroll_approval_flow', 'Payroll approval', type: FieldType.select, required: true, initial: d['payroll_approval_flow'] ?? 'two_step', options: const [
                    Opt('none', 'No approval'),
                    Opt('one_step', 'One step'),
                    Opt('two_step', 'Review, then approve'),
                  ]),
                ], onSubmit: (v, _) => app.api.submit('/settings/workflow', fields: v));
                if (ok) await ctl.reload();
              },
            ),
          ),
        ]);
      },
    );
  }
}

// ───────────────────────────── Users & roles ─────────────────────────────

/// Website: User management (users.index) with roles and permissions.
class UsersSection extends StatelessWidget {
  const UsersSection({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/users',
      builder: (context, d, ctl) {
        final roles = listOf(d['roles']);
        Future<void> edit([Map<String, dynamic>? u]) async {
          final ok = await showFormDialog(context, title: u == null ? 'New user' : 'Edit ${u['name']}', fields: [
            F('name', 'Name', required: true, initial: u?['name']),
            F('email', 'E-mail', required: true, initial: u?['email']),
            F('phone', 'Phone', required: true, initial: u?['phone']),
            F('roles', 'Roles', type: FieldType.multiSelect, required: true, options: opts(roles, 'name', 'name'),
                initial: [for (final r in listOf(u?['roles'])) r['name']]),
            if (u != null) ...[
              const F('password', 'New password (leave empty to keep)', type: FieldType.password),
              const F('password_confirmation', 'Confirm new password', type: FieldType.password),
            ],
          ], onSubmit: (v, _) => u == null ? app.api.submit('/users', fields: v) : app.api.submit('/users/${u['id']}', method: 'PUT', fields: v));
          if (ok) await ctl.reload();
        }

        return DefaultTabController(
          length: 2,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionHeader('Users', actions: [
              FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.person_add), label: const Text('New user')),
              IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
            ]),
            const TabBar(isScrollable: true, tabs: [Tab(text: 'Users'), Tab(text: 'Roles & permissions')]),
            Expanded(
              child: TabBarView(children: [
                DataGrid(
                  rows: listOf(d['users']),
                  paginator: mapOf(d['users']),
                  onPage: (p) => ctl.merge({'page': p}),
                  onRowTap: edit,
                  columns: [
                    Col.field('Name', 'name'),
                    Col.field('E-mail', 'email'),
                    Col.field('Phone', 'phone'),
                    Col('Roles', (r) => [for (final x in listOf(r['roles'])) x['name']].join(', ')),
                    Col('Active', (r) => StatusChip(r['is_active'] == null || boolOf(r['is_active']) ? 'active' : 'inactive')),
                  ],
                  actions: (r) => [
                    RowAction(Icons.edit_outlined, 'Edit', () => edit(r)),
                    RowAction(r['is_active'] == null || boolOf(r['is_active']) ? Icons.block : Icons.check_circle_outline,
                        r['is_active'] == null || boolOf(r['is_active']) ? 'Deactivate' : 'Reactivate', () async {
                      if (await runAction(context, () => app.api.submit('/users/${r['id']}/toggle-active'))) await ctl.reload();
                    }),
                    RowAction(Icons.delete_outline, 'Delete', () => _delete(context, ctl, 'user', '/users/${r['id']}'), color: Brand.bad),
                  ],
                ),
                const _RolesTab(),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

class _RolesTab extends StatelessWidget {
  const _RolesTab();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/desktop/permissions',
      builder: (context, d, ctl) {
        final perms = listOf(d['permissions']);
        Future<void> edit([Map<String, dynamic>? r]) async {
          final ok = await showFormDialog(context, title: r == null ? 'New role' : 'Edit role ${r['name']}', width: 760, fields: [
            F('name', 'Role name', required: true, initial: r?['name']),
            F('permissions', 'Permissions', type: FieldType.multiSelect, options: opts(perms, 'id', 'name'), initial: r?['permission_ids'] ?? const []),
          ], onSubmit: (v, _) => r == null ? app.api.submit('/roles/store', fields: v) : app.api.submit('/roles/${r['id']}/update', fields: v));
          if (ok) await ctl.reload();
        }

        final names = {for (final p in perms) strOf(p['id']): strOf(p['name'])};
        return DataGrid(
          rows: listOf(d['roles']),
          onRowTap: edit,
          toolbar: [FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add_moderator), label: const Text('New role'))],
          columns: [
            Col.field('Role', 'name'),
            Col('Permissions', (r) => [for (final id in (r['permission_ids'] as List? ?? const [])) names['$id'] ?? '$id'].join(', ')),
          ],
          actions: (r) => [RowAction(Icons.edit_outlined, 'Edit', () => edit(r))],
        );
      },
    );
  }
}

// ───────────────────────────── Purchases ─────────────────────────────

/// Website: Purchase messages / purchase history (purchase.index, purchase.history).
class PurchasesSection extends StatelessWidget {
  const PurchasesSection({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/purchase-history',
      builder: (context, d, ctl) {
        final b = mapOf(d['balance']);
        final channels = [for (final c in (d['channels'] as List? ?? const [])) strOf(c)];
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader('Buy messages', actions: [IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh))]),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Wrap(children: [
              StatCard('SMS credits', '${intOf(b['normal_credits']) ?? 0}', icon: Icons.sms),
              StatCard('WhatsApp credits', '${intOf(b['whatsapp_credits']) ?? 0}', icon: Icons.chat),
              for (final c in channels)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: FilledButton.icon(
                    icon: const Icon(Icons.shopping_cart),
                    label: Text(c == 'whatsapp' ? 'Buy WhatsApp messages (30 TZS each)' : 'Buy SMS (20 TZS each)'),
                    onPressed: () async {
                      final qty = await askText(context, 'How many messages?', 'Quantity', maxLines: 1);
                      if (qty == null || !context.mounted) return;
                      try {
                        final res = await app.api.submit('/create-checkout-session', fields: {'type': c, 'quantity': qty});
                        final url = strOf(res['redirect']);
                        if (url.startsWith('http')) {
                          openWithShell(url);
                          if (context.mounted) showMessage(context, 'Payment page opened in your browser. Refresh here after paying.');
                        }
                      } on ApiException catch (e) {
                        if (context.mounted) showMessage(context, e.details, error: true);
                      }
                    },
                  ),
                ),
            ]),
          ),
          Expanded(
            child: DataGrid(rows: listOf(d['purchases']), emptyText: 'No purchases yet.', columns: [
              Col('Date', (r) => dayTime(r['created_at'])),
              Col('Type', (r) => strOf(r['type']) == 'whatsapp' ? 'WhatsApp' : 'SMS'),
              Col.field('Messages', 'quantity', numeric: true),
              Col.field('Amount', 'amount_tzs', money: true),
            ]),
          ),
        ]);
      },
    );
  }
}

// ───────────────────────────── Messaging settings ─────────────────────────────

/// Website: Messaging settings (super admin) – SMS gateway, WhatsApp, toggles.
class MessagingSettingsSection extends StatelessWidget {
  const MessagingSettingsSection({super.key});

  static String _pairs(Object? rows) => [for (final r in listOf(rows)) '${r['key']}=${r['value']}'].join('\n');

  static List<Map<String, String>> _parsePairs(Object? text) => [
        for (final line in strOf(text).split('\n'))
          if (line.contains('=')) {'key': line.substring(0, line.indexOf('=')).trim(), 'value': line.substring(line.indexOf('=') + 1).trim()},
      ];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/messaging-settings',
      builder: (context, d, ctl) {
        final sms = mapOf(d['smsConfig']);
        final wa = mapOf(pick(d, 'whatsappIntegration.credentials'));
        final church = mapOf(d['churchSetting']);
        return ListView(padding: const EdgeInsets.only(bottom: 20), children: [
          SectionHeader('Messaging settings', actions: [IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh))]),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('SMS gateway', style: Theme.of(context).textTheme.titleMedium),
              InfoTable([
                ('Provider', pick(d, 'smsIntegration.provider_name')),
                ('Request', '${sms['method'] ?? ''} ${sms['url'] ?? ''}'),
                ('Body', sms['body_type']),
                ('Success words', sms['success_keywords']),
              ]),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.edit),
                label: const Text('Edit SMS gateway'),
                onPressed: () async {
                  final ok = await showFormDialog(context, title: 'SMS gateway', width: 760, fields: [
                    F('provider_name', 'Provider name', initial: pick(d, 'smsIntegration.provider_name')),
                    F('method', 'Method', type: FieldType.select, required: true, options: optsOf(['GET', 'POST']), initial: sms['method'] ?? 'GET'),
                    F('url', 'URL', required: true, initial: sms['url']),
                    F('body_type', 'Body type', type: FieldType.select, options: optsOf(['form', 'json']), initial: sms['body_type'] ?? 'form'),
                    F('success_keywords', 'Success keywords (comma separated)', initial: sms['success_keywords']),
                    F('variables', 'Variables (one key=value per line)', type: FieldType.multiline, initial: _pairs(sms['variables'])),
                    F('headers', 'Headers (one key=value per line)', type: FieldType.multiline, initial: _pairs(sms['headers'])),
                    F('params', 'Parameters (one key=value per line; use {{phone}} {{message}} {{variable}})', type: FieldType.multiline, initial: _pairs(sms['params'])),
                  ], onSubmit: (v, _) => app.api.submit('/messaging-settings/integrations/sms', fields: {
                        ...v,
                        'variables': _parsePairs(v['variables']),
                        'headers': _parsePairs(v['headers']),
                        'params': _parsePairs(v['params']),
                      }));
                  if (ok) await ctl.reload();
                },
              ),
              const Divider(height: 40),
              Text('WhatsApp (Meta Cloud API)', style: Theme.of(context).textTheme.titleMedium),
              InfoTable([
                ('Provider', pick(d, 'whatsappIntegration.provider_name')),
                ('Phone number ID', wa['phone_number_id']),
                ('Token', strOf(wa['token']).isEmpty ? 'Not set' : 'Saved'),
              ]),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.edit),
                label: const Text('Edit WhatsApp'),
                onPressed: () async {
                  final ok = await showFormDialog(context, title: 'WhatsApp', fields: [
                    F('provider_name', 'Provider name', initial: pick(d, 'whatsappIntegration.provider_name')),
                    F('phone_number_id', 'Phone number ID', required: true, initial: wa['phone_number_id']),
                    F('token', 'Access token', type: FieldType.password, required: true, initial: wa['token']),
                  ], onSubmit: (v, _) => app.api.submit('/messaging-settings/integrations/whatsapp', fields: v));
                  if (ok) await ctl.reload();
                },
              ),
              const Divider(height: 40),
              Text('Features', style: Theme.of(context).textTheme.titleMedium),
              InfoTable([
                ('WhatsApp receipts', boolOf(church['whatsapp_enabled']) ? 'On' : 'Off'),
                ('SMS must be bought', boolOf(church['sms_purchases_enabled']) ? 'Yes' : 'No'),
                ('WhatsApp must be bought', boolOf(church['whatsapp_purchases_enabled']) ? 'Yes' : 'No'),
              ]),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.toggle_on_outlined),
                label: const Text('Change'),
                onPressed: () async {
                  final ok = await showFormDialog(context, title: 'Messaging features', fields: [
                    F('whatsapp_enabled', 'WhatsApp receipts', type: FieldType.checkbox, initial: boolOf(church['whatsapp_enabled'])),
                    F('sms_purchases_enabled', 'Church must buy SMS credits', type: FieldType.checkbox, initial: boolOf(church['sms_purchases_enabled'])),
                    F('whatsapp_purchases_enabled', 'Church must buy WhatsApp credits', type: FieldType.checkbox, initial: boolOf(church['whatsapp_purchases_enabled'])),
                  ], onSubmit: (v, _) => app.api.submit('/messaging-settings/toggles', fields: {
                        for (final k in ['whatsapp_enabled', 'sms_purchases_enabled', 'whatsapp_purchases_enabled']) k: boolOf(v[k]),
                      }));
                  if (ok) {
                    await ctl.reload();
                    await app.refreshProfile();
                  }
                },
              ),
            ]),
          ),
        ]);
      },
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../ui/data_grid.dart';
import '../ui/fmt.dart';
import '../ui/form_dialog.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

String _amt(Object? v) => v == null ? '' : money(v).replaceAll(',', '');

/// Website: Employees (employees.index).
class EmployeesSection extends StatelessWidget {
  const EmployeesSection({super.key});

  static List<F> _fields([Map<String, dynamic> e = const {}]) => [
        const F.heading('Employee'),
        F('name', 'Name', required: true, initial: e['name']),
        F('position', 'Position', required: true, initial: e['position']),
        F('email', 'E-mail', initial: e['email']),
        F('phone', 'Phone', initial: e['phone']),
        F('hire_date', 'Hire date', type: FieldType.date, required: true, initial: strOf(e['hire_date']).split('T').first),
        F('status', 'Status', type: FieldType.select, required: true, options: optsOf(['active', 'inactive', 'terminated']), initial: e['status'] ?? 'active'),
        const F.heading('Salary'),
        F('basic_salary', 'Basic salary', type: FieldType.number, required: true, initial: _amt(e['basic_salary'])),
        F('allowance', 'Allowance', type: FieldType.number, initial: _amt(e['allowance'])),
        F('nssf_number', 'NSSF number', initial: e['nssf_number']),
        F('bank_name', 'Bank', initial: e['bank_name']),
        F('bank_account_number', 'Bank account number', initial: e['bank_account_number']),
        const F.heading('Loan'),
        F('loan_taken', 'Loan taken', type: FieldType.number, initial: _amt(e['loan_taken'])),
        F('remaining_loan_balance', 'Remaining balance', type: FieldType.number, initial: _amt(e['remaining_loan_balance'])),
        F('monthly_loan_deduction', 'Monthly deduction', type: FieldType.number, initial: _amt(e['monthly_loan_deduction'])),
        F('notes', 'Notes', type: FieldType.multiline, initial: e['notes']),
      ];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/employees',
      builder: (context, d, ctl) {
        Future<void> edit([Map<String, dynamic>? e]) async {
          final ok = await showFormDialog(context, title: e == null ? 'New employee' : 'Edit ${e['name']}', width: 720, fields: _fields(e ?? const {}),
              onSubmit: (v, _) => e == null ? app.api.submit('/employees', fields: v) : app.api.submit('/employees/${e['id']}', method: 'PUT', fields: v));
          if (ok) await ctl.reload();
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader('Employees', actions: [
            FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.person_add), label: const Text('New employee')),
            IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
          ]),
          Expanded(
            child: DataGrid(
              rows: listOf(d['employees']),
              onRowTap: edit,
              columns: [
                Col.field('Name', 'name'),
                Col.field('Position', 'position'),
                Col.field('Phone', 'phone'),
                Col.field('Basic salary', 'basic_salary', money: true),
                Col.field('Allowance', 'allowance', money: true),
                Col.field('Loan balance', 'remaining_loan_balance', money: true),
                Col('Hired', (r) => day(r['hire_date'])),
                Col('Status', (r) => StatusChip(r['status'])),
              ],
              actions: (r) => [
                RowAction(Icons.edit_outlined, 'Edit', () => edit(r)),
                RowAction(Icons.delete_outline, 'Delete', () async {
                  if (await confirm(context, 'Delete employee', 'Delete ${r['name']}?', yes: 'Delete', destructive: true) && context.mounted) {
                    if (await runAction(context, () => app.api.delete('/employees/${r['id']}'))) await ctl.reload();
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

/// Website: Payroll (payroll.index) – review, approve, export.
class PayrollSection extends StatelessWidget {
  const PayrollSection({super.key});

  @override
  Widget build(BuildContext context) {
    return ApiPage(
      path: '/payroll',
      builder: (context, d, ctl) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionHeader('Payroll', actions: [IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh))]),
        Expanded(
          child: DataGrid(
            rows: listOf(d['payrollGroups']),
            idOf: (r) => intOf(r['sample_id']),
            onRowTap: (r) => _payroll(context, r['sample_id'], ctl),
            columns: [
              Col('Period', (r) => '${monthName(r['month'])} ${r['year']}'),
              Col('Paid from', (r) => strOf(pick(r, 'contribution_type.contribution_name'), '-')),
              Col.field('Employees', 'employee_count', numeric: true),
              Col.field('Total net pay', 'total_net_pay', money: true),
              Col('Status', (r) => StatusChip(r['status'])),
              Col.field('Prepared by', 'prepared_by'),
              Col.field('Reviewed by', 'reviewed_by'),
              Col.field('Approved by', 'approved_by'),
            ],
            actions: (r) => [
              RowAction(Icons.visibility_outlined, 'Open', () => _payroll(context, r['sample_id'], ctl)),
              RowAction(Icons.download, 'Excel', () => saveDownload(context, '/employees-payroll/${r['sample_id']}/export')),
            ],
          ),
        ),
      ]),
    );
  }
}

Future<void> _payroll(BuildContext context, Object id, PageCtl listCtl) => showPanel(context, title: 'Payroll', width: 1100, builder: (_) {
      return ApiPage(
        path: '/payroll/$id',
        builder: (context, d, ctl) {
          final app = AppScope.read(context);
          final p = mapOf(d['payroll']);
          final rows = listOf(d['payrolls']);
          final status = strOf(p['status']).toLowerCase();
          Future<void> act(String action, String label) async {
            if (!await confirm(context, '$label payroll', '$label the whole payroll for ${monthName(p['month'])} ${p['year']}?', yes: label)) return;
            if (!context.mounted) return;
            if (await runAction(context, () => app.api.submit('/$id/$action'))) {
              await ctl.reload();
              await listCtl.reload();
            }
          }

          double sum(String k) => rows.fold<double>(0, (a, r) => a + numOf(r[k]));
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionHeader('${monthName(p['month'])} ${p['year']}', subtitle: 'Status: $status', actions: [
              if (status != 'reviewed' && status != 'approved')
                FilledButton.icon(onPressed: () => act('review', 'Review'), icon: const Icon(Icons.fact_check_outlined), label: const Text('Review')),
              if (status == 'reviewed')
                FilledButton.icon(onPressed: () => act('approve', 'Approve'), icon: const Icon(Icons.verified_outlined), label: const Text('Approve')),
              OutlinedButton.icon(onPressed: () => saveDownload(context, '/employees-payroll/$id/export'), icon: const Icon(Icons.download), label: const Text('Excel')),
            ]),
            Expanded(
              child: DataGrid(
                rows: rows,
                footer: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: Text('Gross ${tsh(sum('gross_salary'))}  -  PAYE ${tsh(sum('paye'))}  -  NSSF ${tsh(sum('nssf_employee'))}  -  Net ${tsh(sum('net_salary'))}',
                      textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
                columns: [
                  Col('Employee', (r) => strOf(pick(r, 'employee.name'), '-')),
                  Col.field('Basic', 'basic_salary', money: true),
                  Col.field('Allowance', 'allowance', money: true),
                  Col.field('Gross', 'gross_salary', money: true),
                  Col.field('NSSF (employee)', 'nssf_employee', money: true),
                  Col.field('NSSF (employer)', 'nssf_employer', money: true),
                  Col.field('PAYE', 'paye', money: true),
                  Col.field('WCF', 'wcf', money: true),
                  Col.field('Loan', 'loan_deduction_this_month', money: true),
                  Col.field('Net', 'net_salary', money: true),
                  Col('Status', (r) => StatusChip(r['status'])),
                ],
              ),
            ),
          ]);
        },
      );
    });

/// Website: Generate payroll (payroll.generate).
class GeneratePayrollSection extends StatefulWidget {
  const GeneratePayrollSection({super.key});

  @override
  State<GeneratePayrollSection> createState() => _GeneratePayrollSectionState();
}

class _GeneratePayrollSectionState extends State<GeneratePayrollSection> {
  int _year = DateTime.now().year;
  int _month = DateTime.now().month;
  String? _fund;
  final _loans = <String, TextEditingController>{};
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _loans.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ApiPage(
      path: '/payroll/generate',
      builder: (context, d, ctl) {
        final employees = listOf(d['employees']);
        return ListView(children: [
          const SectionHeader('Generate payroll'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
              FilterSelect<int>(
                value: _month,
                items: [for (var m = 1; m <= 12; m++) DropdownMenuItem(value: m, child: Text(monthName(m)))],
                onChanged: (v) => setState(() => _month = v!),
              ),
              FilterSelect<int>(
                value: _year,
                items: [for (var y = DateTime.now().year - 3; y <= DateTime.now().year + 1; y++) DropdownMenuItem(value: y, child: Text('$y'))],
                onChanged: (v) => setState(() => _year = v!),
              ),
              SizedBox(
                width: 280,
                child: DropdownButtonFormField<String>(
                  initialValue: _fund,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Pay from fund *', isDense: true),
                  items: [
                    for (final t in listOf(d['contributionTypes']))
                      DropdownMenuItem(value: strOf(t['id']), child: Text(strOf(t['contribution_name']), overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _fund = v),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 20),
          Panel(
            title: 'Loan deduction this month',
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Leave empty to deduct the usual amount.', style: TextStyle(color: Brand.muted, fontSize: 12.5)),
              const SizedBox(height: 6),
              if (employees.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No employees yet.', style: TextStyle(color: Brand.muted))),
              for (final e in employees)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Avatar(name: strOf(e['name']), size: 34),
                  title: Text(strOf(e['name']), style: const TextStyle(fontWeight: FontWeight.w600, color: Brand.ink)),
                  subtitle: Text('${e['position'] ?? ''} · basic ${tsh(e['basic_salary'])} · loan balance ${tsh(e['remaining_loan_balance'])}',
                      overflow: TextOverflow.ellipsis),
                  trailing: SizedBox(
                    width: 180,
                    child: TextField(
                      controller: _loans.putIfAbsent(strOf(e['id']), () => TextEditingController()),
                      decoration: InputDecoration(isDense: true, hintText: money(e['monthly_loan_deduction'])),
                    ),
                  ),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
            child: Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _busy || _fund == null
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        await runAction(context, () => AppScope.read(context).api.submit('/payroll/generate', fields: {
                              'year': _year,
                              'month': _month,
                              'contribution_id': _fund,
                              'loan_deductions': {
                                for (final e in _loans.entries)
                                  if (e.value.text.trim().isNotEmpty) e.key: e.value.text.replaceAll(',', '').trim(),
                              },
                            }));
                        if (mounted) setState(() => _busy = false);
                      },
                icon: const Icon(Icons.calculate),
                label: Text('Generate payroll for ${monthName(_month)} $_year'),
              ),
            ),
          ),
        ]);
      },
    );
  }
}

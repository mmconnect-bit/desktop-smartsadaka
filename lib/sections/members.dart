import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../ui/data_grid.dart';
import '../ui/fmt.dart';
import '../ui/form_dialog.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Website: Members (members.index).
class MembersSection extends StatelessWidget {
  const MembersSection({super.key});

  static List<F> fields([Map<String, dynamic> m = const {}]) => [
        F('full_name', 'Full name', required: true, initial: m['full_name']),
        F('phone_number', 'Phone number', required: true, initial: m['phone_number']),
        F('email', 'E-mail', initial: m['email']),
        F('membership_number', 'Membership number', initial: m['membership_number']),
        F('gender', 'Gender', type: FieldType.select, options: optsOf(['Male', 'Female']), required: m.isEmpty, initial: m['gender']),
        F('dob', 'Date of birth', type: FieldType.date, initial: _date(m['dob'])),
        F('membership_status', 'Membership status', type: FieldType.select, options: optsOf(['Active', 'Guest', 'Inactive']),
            initial: m['membership_status']),
        F('baptism_status', 'Baptism status', type: FieldType.select, options: optsOf(['Active', 'Inactive']), initial: m['baptism_status']),
        F('baptism_date', 'Baptism date', type: FieldType.date, initial: _date(m['baptism_date'])),
        F('marital_status', 'Marital status', type: FieldType.select, options: optsOf(['Single', 'Married', 'Divorced', 'Widowed']),
            initial: m['marital_status']),
        F('address', 'Address', type: FieldType.multiline, initial: m['address']),
        const F('photo', 'Photo', type: FieldType.file, extensions: ['jpg', 'jpeg', 'png']),
      ];

  static String? _date(Object? v) => v == null ? null : strOf(v).split('T').first;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/members',
      builder: (context, d, ctl) {
        final rows = listOf(d['members']);
        Future<void> save(String title, String path, String method, [Map<String, dynamic> m = const {}]) async {
          final ok = await showFormDialog(context, title: title, fields: fields(m), width: 720,
              onSubmit: (v, files) => app.api.submit(path, method: method, fields: v, files: files));
          if (ok) await ctl.reload();
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader('Members', subtitle: '${rows.length} members', actions: [
            FilledButton.icon(onPressed: () => save('Add member', '/members/store', 'POST'), icon: const Icon(Icons.person_add), label: const Text('Add member')),
            OutlinedButton.icon(
              onPressed: () async {
                final ok = await showFormDialog(context, title: 'Import members from Excel', submitLabel: 'Import', fields: const [
                  F('excel_file', 'Excel file (.xlsx)', type: FieldType.file, required: true, extensions: ['xlsx']),
                ], onSubmit: (v, files) => app.api.submit('/members/import', files: files));
                if (ok) await ctl.reload();
              },
              icon: const Icon(Icons.upload_file),
              label: const Text('Import'),
            ),
            OutlinedButton.icon(onPressed: () => saveDownload(context, '/members/export'), icon: const Icon(Icons.download), label: const Text('Export')),
            IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
          ]),
          Expanded(
            child: DataGrid(
              rows: rows,
              columns: [
                Col.field('Name', 'full_name'),
                Col.field('Phone', 'phone_number'),
                Col.field('Membership no.', 'membership_number'),
                Col.field('Gender', 'gender'),
                Col('Status', (r) => StatusChip(r['membership_status'])),
                Col('PIN', (r) => StatusChip(r['pin_status'])),
                Col('Joined', (r) => day(r['created_at'])),
              ],
              onRowTap: (r) => save('Edit ${r['full_name']}', '/members/${r['id']}', 'PUT', r),
              actions: (r) => [
                RowAction(Icons.edit_outlined, 'Edit', () => save('Edit ${r['full_name']}', '/members/${r['id']}', 'PUT', r)),
                RowAction(Icons.password, 'Reset PIN', () async {
                  if (await confirm(context, 'Reset PIN', 'Reset the mobile app PIN of ${r['full_name']}?', yes: 'Reset') && context.mounted) {
                    if (await runAction(context, () => app.api.submit('/members/${r['id']}/reset-pin'))) await ctl.reload();
                  }
                }),
                RowAction(Icons.delete_outline, 'Delete', () async {
                  if (await confirm(context, 'Delete member', 'Delete ${r['full_name']}?', yes: 'Delete', destructive: true) && context.mounted) {
                    if (await runAction(context, () => app.api.submit('/members/delete/${r['id']}'))) await ctl.reload();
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

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../ui/data_grid.dart';
import '../ui/fmt.dart';
import '../ui/form_dialog.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Website: Announcements (announcements.index).
class AnnouncementsSection extends StatelessWidget {
  const AnnouncementsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/announcements',
      builder: (context, d, ctl) {
        Future<void> edit([Map<String, dynamic>? a]) async {
          final ok = await showFormDialog(context, title: a == null ? 'New announcement' : 'Edit announcement', width: 720, fields: [
            F('title', 'Title', required: true, initial: a?['title']),
            F('content', 'Content', type: FieldType.multiline, required: true, initial: a?['content']),
            F('category', 'Category', initial: a?['category']),
            F('publish_date', 'Publish date', type: FieldType.date, initial: strOf(a?['publish_date']).split('T').first),
            F('expiry_date', 'Expiry date', type: FieldType.date, initial: strOf(a?['expiry_date']).split('T').first),
            F('is_published', 'Published', type: FieldType.checkbox, initial: a == null ? true : boolOf(a['is_published'])),
            const F('image_url', 'Image', type: FieldType.file, extensions: ['jpg', 'jpeg', 'png', 'webp']),
          ], onSubmit: (v, files) {
            // The website checks only whether is_published was sent at all.
            final fields = {...v}..remove('is_published');
            if (boolOf(v['is_published'])) fields['is_published'] = 1;
            return app.api.submit(a == null ? '/announcements/store' : '/announcements/edit/${a['id']}', fields: fields, files: files);
          });
          if (ok) await ctl.reload();
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SectionHeader('Announcements', actions: [
            FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.campaign), label: const Text('New announcement')),
            IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
          ]),
          Expanded(
            child: DataGrid(
              rows: listOf(d['announcements']),
              onRowTap: edit,
              columns: [
                Col.field('Title', 'title'),
                Col.field('Category', 'category'),
                Col('Content', (r) {
                  final s = strOf(r['content']);
                  return s.length > 90 ? '${s.substring(0, 90)}...' : s;
                }),
                Col('Publish', (r) => day(r['publish_date'])),
                Col('Expires', (r) => day(r['expiry_date'])),
                Col('Published', (r) => StatusChip(boolOf(r['is_published']) ? 'active' : 'draft')),
              ],
              actions: (r) => [
                RowAction(Icons.edit_outlined, 'Edit', () => edit(r)),
                RowAction(Icons.delete_outline, 'Delete', () async {
                  if (await confirm(context, 'Delete announcement', 'Delete "${r['title']}"?', yes: 'Delete', destructive: true) && context.mounted) {
                    if (await runAction(context, () => app.api.delete('/announcements/${r['id']}'))) await ctl.reload();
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

/// Website: Messages (messages.index) – SMS / WhatsApp log and bulk SMS.
class MessagesSection extends StatelessWidget {
  const MessagesSection({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/messages',
      builder: (context, d, ctl) {
        final whatsapp = app.profile!.feature('whatsapp_enabled');
        List<Col> cols() => [
              Col('Date', (r) => dayTime(r['created_at'])),
              Col.field('To', 'receiver_name'),
              Col.field('Phone', 'phone_number'),
              Col.field('Category', 'category'),
              Col.field('Message', 'message'),
              Col('Status', (r) => StatusChip(boolOf(r['success']) ? 'sent' : 'failed')),
              Col.field('Error', 'error_message'),
            ];
        return DefaultTabController(
          length: whatsapp ? 2 : 1,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionHeader('Messages', actions: [
              DateRangeButton(
                from: dateOf(d['startDate']),
                to: dateOf(d['endDate']),
                label: 'All dates',
                onChanged: (a, b) => ctl.setQuery({'start_date': ymd(a), 'end_date': '${ymd(b)} 23:59:59'}),
              ),
              FilledButton.icon(
                onPressed: () async {
                  final members = listOf(app.store.bootstrap?['members']);
                  final ok = await showFormDialog(context, title: 'Send SMS', width: 720, submitLabel: 'Send', fields: [
                    F('members', 'Members (leave empty to send to all members)', type: FieldType.multiSelect,
                        options: opts(members, 'id', (Map<String, dynamic> m) => '${m['full_name']} ${m['phone_number'] ?? ''}')),
                    const F('message', 'Message', type: FieldType.multiline, required: true),
                  ], onSubmit: (v, _) => app.api.submit('/messages/send', fields: v));
                  if (ok) await ctl.reload();
                },
                icon: const Icon(Icons.send),
                label: const Text('Send SMS'),
              ),
              IconButton(onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
            ]),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Wrap(children: [
                StatCard('SMS sent', '${intOf(d['totalSms']) ?? 0} (${intOf(d['totalSmsParts']) ?? 0} parts)', icon: Icons.sms),
                StatCard('SMS cost', tsh(d['totalSmsCost']), icon: Icons.payments),
                if (whatsapp) ...[
                  StatCard('WhatsApp sent', '${intOf(d['totalWhatsapp']) ?? 0}', icon: Icons.chat),
                  StatCard('WhatsApp cost', tsh(d['totalWaCost']), icon: Icons.payments),
                ],
              ]),
            ),
            TabBar(isScrollable: true, tabs: [const Tab(text: 'SMS'), if (whatsapp) const Tab(text: 'WhatsApp')]),
            Expanded(
              child: TabBarView(children: [
                DataGrid(rows: listOf(d['smsLogs']), columns: cols(), paginator: mapOf(d['smsLogs']), onPage: (p) => ctl.merge({'sms_page': p})),
                if (whatsapp)
                  DataGrid(rows: listOf(d['waLogs']), columns: cols(), paginator: mapOf(d['waLogs']), onPage: (p) => ctl.merge({'wa_page': p})),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

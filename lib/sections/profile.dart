import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../ui/fmt.dart';
import '../ui/form_dialog.dart';
import '../ui/widgets.dart';

/// Website: My profile (profile.edit) – name, e-mail, photo and the signature
/// printed on receipts.
class ProfileSection extends StatelessWidget {
  const ProfileSection({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ApiPage(
      path: '/profile',
      builder: (context, d, ctl) {
        final u = mapOf(d['user']);
        String url(Object? path) {
          final p = strOf(path);
          if (p.isEmpty || p.startsWith('http')) return p;
          return '${app.baseUrl}/storage/${p.replaceFirst(RegExp(r'^/?(storage/)?'), '')}';
        }

        Widget image(String label, Object? path) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 6),
              Container(
                width: 220,
                height: 120,
                decoration: BoxDecoration(border: Border.all(color: Theme.of(context).dividerColor), borderRadius: BorderRadius.circular(8)),
                alignment: Alignment.center,
                child: url(path).isEmpty
                    ? const Text('None')
                    : Image.network(url(path), fit: BoxFit.contain, errorBuilder: (_, _, _) => const Text('Could not load')),
              ),
            ]);

        return ListView(children: [
          const SectionHeader('My profile'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              InfoTable([
                ('Name', u['name']),
                ('E-mail', u['email']),
                ('Phone', u['phone']),
                ('Roles', [for (final r in listOf(u['roles'])) r['name']].join(', ')),
                ('Church', app.profile?.churchName),
                ('Server', app.baseUrl),
              ]),
              const SizedBox(height: 16),
              Wrap(spacing: 24, runSpacing: 16, children: [
                image('Photo', u['profile_photo_url']),
                image('Signature (printed on receipts)', u['signature_url']),
              ]),
              const SizedBox(height: 20),
              FilledButton.icon(
                icon: const Icon(Icons.edit),
                label: const Text('Edit profile'),
                onPressed: () async {
                  final ok = await showFormDialog(context, title: 'Edit profile', fields: [
                    F('name', 'Name', required: true, initial: u['name']),
                    F('email', 'E-mail', required: true, initial: u['email']),
                    const F('profile_photo', 'New photo', type: FieldType.file, extensions: ['jpg', 'jpeg', 'png']),
                    const F('signature', 'New signature image', type: FieldType.file, extensions: ['jpg', 'jpeg', 'png']),
                  ], onSubmit: (v, files) => app.api.submit('/profile', fields: v, files: files));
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

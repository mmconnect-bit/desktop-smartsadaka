import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app_state.dart';
import '../sections/registry.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

/// Main window: light sidebar with the website's menu on the left, a top bar
/// with the page title, and the chosen section on the ivory canvas.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.onChangeSite, this.initialSection});
  final VoidCallback onChangeSite;

  /// Section id to open first (default: the first one the user may see).
  final String? initialSection;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  late String? _current = widget.initialSection;
  StreamSubscription<int>? _synced;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _synced ??= AppScope.read(context).sync.saved.listen((n) {
      if (mounted) showMessage(context, '$n contribution(s) recorded offline were sent to the server.');
    });
  }

  @override
  void dispose() {
    _synced?.cancel();
    super.dispose();
  }

  void _open(String id) => setState(() => _current = id);

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final profile = app.profile!;
    final groups = [for (final g in menu) (g, g.allowed(profile))].where((e) => e.$2.isNotEmpty).toList();
    final all = [for (final g in groups) ...g.$2];
    final current = all.firstWhere((s) => s.id == _current, orElse: () => all.first);

    return Scaffold(
      body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Sidebar(groups: groups, current: current.id, onOpen: _open),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _TopBar(title: current.label, onChangeSite: widget.onChangeSite, onOpen: _open),
            Expanded(child: KeyedSubtree(key: ValueKey(current.id), child: current.builder(context))),
          ]),
        ),
      ]),
    );
  }
}

/// Smart Sadaka logo: the church mark on a white tile plus the wordmark.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.tagline, this.size = 38});
  final String? tagline;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * 0.12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(size * 0.28),
          border: Border.all(color: Brand.line),
          boxShadow: [BoxShadow(color: Brand.primary.withValues(alpha: 0.25), blurRadius: 12, offset: const Offset(0, 4), spreadRadius: -4)],
        ),
        child: Image.asset('assets/sda_logo.jpg', fit: BoxFit.contain),
      ),
      const SizedBox(width: 10),
      Flexible(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'smart', style: TextStyle(color: Brand.ink)),
              TextSpan(text: 'sadaka', style: TextStyle(color: Brand.primary.withValues(alpha: 0.95))),
            ]),
            style: TextStyle(fontFamily: Brand.sans, fontSize: size * 0.5, fontWeight: FontWeight.w800, letterSpacing: -0.6, height: 1),
          ),
          if (tagline != null && tagline!.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(tagline!.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFamily: Brand.sans, fontSize: 9, fontWeight: FontWeight.w600, letterSpacing: 1.8, color: Brand.muted)),
          ],
        ]),
      ),
    ]);
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.groups, required this.current, required this.onOpen});
  final List<(SectionGroup, List<Section>)> groups;
  final String current;
  final void Function(String id) onOpen;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final profile = app.profile!;
    return Container(
      width: 256,
      decoration: const BoxDecoration(color: Colors.white, border: Border(right: BorderSide(color: Brand.line))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 72,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Align(alignment: Alignment.centerLeft, child: BrandLogo(tagline: profile.churchName)),
          ),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(12, 0, 12, 16), children: [
            for (final (i, (group, sections)) in groups.indexed) ...[
              // A group holding just its namesake (Dashboard) needs no heading.
              if (!(sections.length == 1 && sections.first.label == group.label))
              Padding(
                padding: EdgeInsets.fromLTRB(12, i == 0 ? 6 : 20, 12, 6),
                child: Text(group.label.toUpperCase(),
                    style: const TextStyle(fontFamily: Brand.sans, fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: 1.8, color: Brand.muted)),
              ),
              for (final s in sections)
                _NavItem(
                  icon: s.icon,
                  label: s.label,
                  active: s.id == current,
                  trailing: s.id == 'stewardship' ? _QueueBadge(app: app) : null,
                  onTap: () => onOpen(s.id),
                ),
            ],
          ]),
        ),
        // Account card
        Container(
          padding: const EdgeInsets.all(12),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Brand.line))),
          child: Material(
            color: current == 'profile' ? Brand.fill : Colors.transparent,
            borderRadius: BorderRadius.circular(Brand.radius),
            child: InkWell(
              borderRadius: BorderRadius.circular(Brand.radius),
              hoverColor: Brand.fill,
              onTap: () => onOpen('profile'),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(children: [
                  Avatar(name: profile.name, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(profile.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Brand.ink)),
                      Text(profile.roles.map(_roleLabel).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: Brand.muted)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right, size: 18, color: Brand.muted),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

String _roleLabel(String r) => r.isEmpty ? r : r.split('_').map((w) => w.isEmpty ? w : w[0] + w.substring(1).toLowerCase()).join(' ');

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.active, required this.onTap, this.trailing});
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final color = active ? Brand.primaryHover : Brand.body;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: active ? Brand.primary.withValues(alpha: 0.10) : Colors.transparent,
        borderRadius: BorderRadius.circular(Brand.radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(Brand.radius),
          hoverColor: Brand.fill,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              Icon(icon, size: 20, color: active ? Brand.primary : Brand.muted),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: active ? FontWeight.w600 : FontWeight.w500, color: color)),
              ),
              ?trailing,
            ]),
          ),
        ),
      ),
    );
  }
}

class _QueueBadge extends StatelessWidget {
  const _QueueBadge({required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app.queue,
        builder: (context, _) => app.queue.pendingCount == 0
            ? const SizedBox.shrink()
            : Pill('${app.queue.pendingCount}', color: Brand.gold, solid: true),
      );
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.onChangeSite, required this.onOpen});
  final String title;
  final VoidCallback onChangeSite;
  final void Function(String id) onOpen;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final profile = app.profile!;
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Brand.line))),
      child: Row(children: [
        Expanded(
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Brand.ink)),
        ),
        ListenableBuilder(
          listenable: Listenable.merge([app.online, app.queue]),
          builder: (context, _) {
            final online = app.online.value;
            final waiting = app.queue.pendingCount;
            return Tooltip(
              message: waiting > 0 ? '$waiting contribution(s) waiting to be sent' : (online ? 'Connected to the server' : 'No connection to the server'),
              child: InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => onOpen('stewardship'),
                child: Pill(
                  online ? (waiting > 0 ? 'Online · $waiting waiting' : 'Online') : (waiting > 0 ? 'Offline · $waiting waiting' : 'Offline'),
                  color: online ? (waiting > 0 ? Brand.warn : Brand.ok) : Brand.bad,
                  dot: true,
                ),
              ),
            );
          },
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'Receipt printer',
          onPressed: () => onOpen('printer'),
          style: IconButton.styleFrom(side: const BorderSide(color: Brand.line), fixedSize: const Size(38, 38)),
          icon: const Icon(Icons.print_outlined, size: 19),
        ),
        const SizedBox(width: 8),
        PopupMenuButton<String>(
          tooltip: 'Account',
          offset: const Offset(0, 46),
          constraints: const BoxConstraints(minWidth: 240),
          onSelected: (v) async {
            switch (v) {
              case 'profile':
                onOpen('profile');
              case 'printer':
                onOpen('printer');
              case 'site':
                onChangeSite();
              case 'logout':
                if (await confirm(context, 'Log out', 'Log out of Smart Sadaka on this computer?', yes: 'Log out')) {
                  await app.logout();
                }
            }
          },
          itemBuilder: (c) => [
            PopupMenuItem(
              enabled: false,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(profile.name, style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.ink)),
                Text(app.baseUrl.replaceFirst(RegExp(r'^https?://'), ''), style: const TextStyle(fontSize: 12, color: Brand.muted)),
              ]),
            ),
            const PopupMenuDivider(),
            _menuItem('profile', Icons.person_outline, 'My profile'),
            _menuItem('printer', Icons.print_outlined, 'Receipt printer'),
            _menuItem('site', Icons.link, 'Church address'),
            const PopupMenuDivider(),
            _menuItem('logout', Icons.logout, 'Log out', color: Brand.bad),
          ],
          child: Avatar(name: profile.name, size: 38),
        ),
      ]),
    );
  }

  PopupMenuItem<String> _menuItem(String value, IconData icon, String label, {Color? color}) => PopupMenuItem(
        value: value,
        height: 42,
        child: Row(children: [
          Icon(icon, size: 19, color: color ?? Brand.muted),
          const SizedBox(width: 12),
          Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: color ?? Brand.ink)),
        ]),
      );
}

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../app_state.dart';
import '../printing/windows_printer.dart' show openWithShell;
import 'fmt.dart';
import 'theme.dart';

/// Controls an [ApiPage]: reload it or change its filters.
class PageCtl {
  PageCtl._(this._state);
  final _ApiPageState _state;

  Map<String, dynamic> get query => Map.unmodifiable(_state._query);
  Future<void> reload() => _state._load();
  Future<void> setQuery(Map<String, dynamic> query) {
    _state._query = {...query}..removeWhere((k, v) => v == null || v == '');
    return _state._load();
  }

  Future<void> merge(Map<String, dynamic> changes) => setQuery({..._state._query, ...changes});
}

/// Loads a website page's data from the API and builds a screen with it.
class ApiPage extends StatefulWidget {
  const ApiPage({super.key, required this.path, this.query, required this.builder});

  final String path;
  final Map<String, dynamic>? query;
  final Widget Function(BuildContext context, Map<String, dynamic> data, PageCtl ctl) builder;

  @override
  State<ApiPage> createState() => _ApiPageState();
}

class _ApiPageState extends State<ApiPage> {
  late Map<String, dynamic> _query = {...?widget.query};
  Map<String, dynamic>? _data;
  ApiException? _error;
  bool _loading = false;
  late final _ctl = PageCtl._(this);
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ApiPage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) {
      _query = {...?widget.query};
      _data = null;
      _load();
    }
  }

  Future<void> _load() async {
    final gen = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await AppScope.read(context).api.page(widget.path, query: _query);
      if (!mounted || gen != _generation) return;
      setState(() => _data = data);
    } on ApiException catch (e) {
      if (!mounted || gen != _generation) return;
      setState(() => _error = e);
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_data == null) {
      if (_error != null) return ErrorView(error: _error!, onRetry: _load);
      return const Center(child: CircularProgressIndicator());
    }
    return Column(children: [
      SizedBox(height: 3, child: _loading ? const LinearProgressIndicator() : null),
      if (_error != null)
        Container(
          margin: const EdgeInsets.fromLTRB(24, 12, 24, 0),
          padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
          decoration: BoxDecoration(
            color: Brand.bad.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(Brand.radius),
            border: Border.all(color: Brand.bad.withValues(alpha: 0.25)),
          ),
          child: Row(children: [
            const Icon(Icons.error_outline, color: Brand.bad, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(_error!.details, style: const TextStyle(color: Brand.bad))),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ]),
        ),
      Expanded(child: widget.builder(context, _data!, _ctl)),
    ]);
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, required this.onRetry});
  final ApiException error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    // 404: the page is switched off for this church (e.g. message purchases).
    final missing = error.status == 404;
    final icon = error.isOffline
        ? Icons.wifi_off_rounded
        : (error.isForbidden ? Icons.lock_outline : (missing ? Icons.toggle_off_outlined : Icons.error_outline));
    final title = error.isOffline ? 'No connection' : (error.isForbidden ? 'No access' : (missing ? 'Not available' : 'Something went wrong'));
    final details = missing ? 'This feature is not turned on for this church on the website.' : error.details;
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 460),
        margin: const EdgeInsets.all(32),
        padding: const EdgeInsets.all(28),
        decoration: Brand.card(),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CircleAvatar(radius: 28, backgroundColor: Brand.fill, child: Icon(icon, size: 26, color: Brand.muted)),
          const SizedBox(height: 14),
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(details, textAlign: TextAlign.center),
          const SizedBox(height: 18),
          if (!error.isForbidden && !missing) FilledButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh, size: 18), label: const Text('Try again')),
        ]),
      ),
    );
  }
}

/// Title bar of a section: serif page title, optional subtitle, buttons on the right.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.subtitle, this.actions = const []});
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 22, 24, 14),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 12,
        children: [
          Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: Brand.title),
            if (subtitle != null && subtitle!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: const TextStyle(fontSize: 13, color: Brand.muted)),
            ],
          ]),
          if (actions.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
        ],
      ),
    );
  }
}

/// KPI card with a coloured bar down the left edge (the web app's .kz-stat).
class StatCard extends StatelessWidget {
  const StatCard(this.label, this.value, {super.key, this.icon, this.color, this.width = 232});
  final String label;
  final String value;
  final IconData? icon;
  final Color? color;
  final double width;

  @override
  Widget build(BuildContext context) {
    final tone = color ?? Brand.primary;
    return Container(
      width: width,
      margin: const EdgeInsets.all(6),
      decoration: Brand.card(),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(width: 4, color: tone),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label.toUpperCase(), style: Brand.label, maxLines: 2),
                    const SizedBox(height: 6),
                    Text(value,
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: Brand.ink, letterSpacing: -0.2),
                        maxLines: 2),
                  ]),
                ),
                if (icon != null)
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(color: tone.withValues(alpha: 0.09), borderRadius: BorderRadius.circular(10)),
                    child: Icon(icon, color: tone, size: 19),
                  ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Rounded label ("chip" utility). [dot] adds a coloured status dot.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key, this.color = Brand.muted, this.dot = false, this.solid = false});
  final String text;
  final Color color;
  final bool dot;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: solid ? color : color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (dot) ...[
          Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
        ],
        Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: solid ? Colors.white : Color.lerp(color, Colors.black, 0.25))),
      ]),
    );
  }
}

/// Coloured label for statuses like PENDING / VERIFIED / approved.
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final Object? status;

  @override
  Widget build(BuildContext context) {
    final s = strOf(status).toLowerCase();
    final color = switch (s) {
      'verified' || 'approved' || 'paid' || 'completed' || 'active' || 'sent' || 'success' || 'fully_verified' || '1' || 'true' => Brand.ok,
      'pending' || 'reviewed' || 'partial' || 'in_progress' || 'draft' || 'generated' || 'pending_api' || 'elder_verified' => Brand.warn,
      'rejected' || 'failed' || 'inactive' || 'cancelled' || 'overdue' || 'terminated' || '0' || 'false' => Brand.bad,
      _ => Brand.info,
    };
    final text = s == '1' || s == 'true' ? 'Yes' : (s == '0' || s == 'false' ? 'No' : humanize(strOf(status, '-')));
    return Pill(text, color: color);
  }
}

/// Initials in a rounded square (the web app's avatar).
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.name, this.size = 36});
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    final initials = parts.isEmpty ? '?' : (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: Brand.primary, borderRadius: BorderRadius.circular(size * 0.3)),
      child: Text(initials, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.36)),
    );
  }
}

/// White rounded panel with a hairline border (the web app's .card), for
/// grouping content on the ivory canvas.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.title, this.padding = const EdgeInsets.all(20), this.margin = const EdgeInsets.fromLTRB(24, 0, 24, 16)});
  final Widget child;
  final String? title;
  final EdgeInsets padding;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: Brand.card(),
      child: title == null
          ? child
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Text(title!, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              child,
            ]),
    );
  }
}

/// Label / value rows for detail views.
class InfoTable extends StatelessWidget {
  const InfoTable(this.rows, {super.key});
  final List<(String, Object?)> rows;

  @override
  Widget build(BuildContext context) {
    return Table(
      columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
      children: [
        for (final (label, value) in rows)
          TableRow(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 7, 20, 7),
              child: Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Brand.muted)),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: value is Widget
                  ? Align(alignment: Alignment.centerLeft, child: value)
                  : SelectableText(strOf(value, '-'), style: const TextStyle(fontSize: 13.5, color: Brand.ink)),
            ),
          ]),
      ],
    );
  }
}

void showMessage(BuildContext context, String text, {bool error = false}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(SnackBar(
    content: Text(text),
    backgroundColor: error ? Theme.of(context).colorScheme.error : null,
    duration: Duration(seconds: error ? 8 : 4),
  ));
}

/// Runs a server action and tells the user how it went (the website's flash
/// message). Returns true when it worked.
Future<bool> runAction(BuildContext context, Future<Map<String, dynamic>> Function() call, {String? success}) async {
  try {
    final res = await call();
    if (!context.mounted) return true;
    final msg = res['message'];
    showMessage(context, msg is String && msg.isNotEmpty ? msg : (success ?? 'Done.'));
    return true;
  } on ApiException catch (e) {
    if (context.mounted) showMessage(context, e.details, error: true);
    return false;
  }
}

Future<bool> confirm(BuildContext context, String title, String message,
    {String yes = 'Yes', bool destructive = false}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        FilledButton(
          style: destructive ? FilledButton.styleFrom(backgroundColor: Theme.of(c).colorScheme.error) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(yes),
        ),
      ],
    ),
  );
  return ok == true;
}

/// Asks for one piece of text (a reason, a message...). Null when cancelled.
Future<String?> askText(BuildContext context, String title, String label,
    {bool required = true, int maxLines = 3, String? initial}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: TextField(
          controller: controller,
          autofocus: true,
          maxLines: maxLines,
          decoration: InputDecoration(labelText: label),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (required && controller.text.trim().isEmpty) return;
            Navigator.pop(c, controller.text.trim());
          },
          child: const Text('OK'),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}

/// Downloads an export (Excel/PDF) and saves it where the user chooses.
Future<void> saveDownload(BuildContext context, String path, {Map<String, dynamic>? query}) async {
  final api = AppScope.read(context).api;
  showMessage(context, 'Downloading...');
  try {
    final file = await api.download(path, query: query);
    final ext = file.filename.contains('.') ? file.filename.split('.').last : '';
    final location = await getSaveLocation(
      suggestedName: file.filename,
      acceptedTypeGroups: [if (ext.isNotEmpty) XTypeGroup(label: ext.toUpperCase(), extensions: [ext])],
    );
    if (location == null) return;
    await File(location.path).writeAsBytes(file.bytes);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Saved ${file.filename}'),
      action: SnackBarAction(label: 'Open', onPressed: () => openWithShell(location.path)),
    ));
  } on ApiException catch (e) {
    if (context.mounted) showMessage(context, e.details, error: true);
  } on FileSystemException catch (e) {
    if (context.mounted) showMessage(context, 'Could not save the file: ${e.message}', error: true);
  }
}

/// Lets the user choose a file to upload. Null when cancelled.
Future<String?> pickFile({String label = 'Files', List<String> extensions = const []}) async {
  final file = await openFile(acceptedTypeGroups: [XTypeGroup(label: label, extensions: extensions)]);
  return file?.path;
}

/// Button showing a date range; tapping it opens a range picker.
class DateRangeButton extends StatelessWidget {
  const DateRangeButton({super.key, required this.from, required this.to, required this.onChanged, this.label});
  final DateTime? from;
  final DateTime? to;
  final void Function(DateTime from, DateTime to) onChanged;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final text = from == null || to == null ? (label ?? 'Choose dates') : '${day(from)} - ${day(to)}';
    return OutlinedButton.icon(
      icon: const Icon(Icons.date_range),
      label: Text(text),
      onPressed: () async {
        final now = DateTime.now();
        final range = await showDateRangePicker(
          context: context,
          firstDate: DateTime(2015),
          lastDate: DateTime(now.year + 2),
          initialDateRange: from != null && to != null ? DateTimeRange(start: from!, end: to!) : null,
        );
        if (range != null) onChanged(range.start, range.end);
      },
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = Icons.inbox_outlined});
  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(color: Brand.fill, borderRadius: BorderRadius.circular(16)),
              child: Icon(icon, size: 26, color: Brand.muted),
            ),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Brand.muted)),
          ]),
        ),
      );
}

/// Opens a full-height side panel (details of one row).
Future<T?> showPanel<T>(BuildContext context, {required String title, required Widget Function(BuildContext) builder, double width = 720}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: const Color(0x661B1D30),
    transitionDuration: const Duration(milliseconds: 220),
    transitionBuilder: (c, anim, _, child) => SlideTransition(
      position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
      child: FadeTransition(opacity: anim, child: child),
    ),
    pageBuilder: (c, _, _) => Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: Brand.canvas,
        elevation: 16,
        shadowColor: const Color(0x551B1D30),
        child: SizedBox(
          width: width,
          height: double.infinity,
          child: ScaffoldMessenger(
            child: Scaffold(
              backgroundColor: Brand.canvas,
              body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  height: 64,
                  padding: const EdgeInsets.fromLTRB(24, 0, 12, 0),
                  decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Brand.line))),
                  child: Row(children: [
                    Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(c).textTheme.headlineSmall)),
                    IconButton(tooltip: 'Close', onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close)),
                  ]),
                ),
                Expanded(child: builder(c)),
              ]),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Filter dropdown in a bordered rounded box (matches inputs and outlined buttons).
class FilterSelect<T> extends StatelessWidget {
  const FilterSelect({super.key, required this.value, required this.items, required this.onChanged, this.expanded = false});
  final T? value;

  /// Fill the given width and shorten long text (needs a bounded width).
  final bool expanded;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  @override
  Widget build(BuildContext context) {
    // A value that is not in the list (e.g. a stale filter) shows the hint instead of failing.
    final known = items.any((i) => i.value == value);
    return Container(
      height: 46,
      padding: const EdgeInsets.only(left: 14, right: 8),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(Brand.radius), border: Border.all(color: Brand.line)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: known ? value : null,
          isExpanded: expanded,
          items: items,
          onChanged: onChanged,
          borderRadius: BorderRadius.circular(Brand.cardRadius),
          dropdownColor: Colors.white,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Brand.muted),
          style: const TextStyle(fontFamily: Brand.sans, fontSize: 14, fontWeight: FontWeight.w600, color: Brand.ink),
        ),
      ),
    );
  }
}

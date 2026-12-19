import 'package:material_ui/material_ui.dart';

import 'fmt.dart';
import 'theme.dart';

typedef JsonRow = Map<String, dynamic>;

/// One table column. [cell] returns text/number or a widget.
class Col {
  const Col(this.label, this.cell, {this.numeric = false, this.money = false});

  /// Column showing a field (dotted path allowed: 'member.full_name').
  Col.field(this.label, String path, {this.numeric = false, this.money = false}) : cell = ((r) => pick(r, path));

  final String label;
  final Object? Function(JsonRow row) cell;
  final bool numeric;

  /// Format numbers as money (1,250,000).
  final bool money;
}

/// A searchable, paged table of rows from the server, with optional
/// checkboxes and per-row action buttons.
class DataGrid extends StatefulWidget {
  const DataGrid({
    super.key,
    required this.rows,
    required this.columns,
    this.actions,
    this.selected,
    this.onSelectionChanged,
    this.idOf,
    this.onRowTap,
    this.toolbar = const [],
    this.emptyText = 'Nothing to show.',
    this.pageSize = 50,
    this.searchable = true,
    this.paginator,
    this.onPage,
    this.footer,
  });

  final List<JsonRow> rows;
  final List<Col> columns;
  final List<Widget> Function(JsonRow row)? actions;

  /// When set, rows get checkboxes. Ids come from [idOf] (default row['id']).
  final Set<int>? selected;
  final void Function(Set<int> ids)? onSelectionChanged;
  final int? Function(JsonRow row)? idOf;
  final void Function(JsonRow row)? onRowTap;
  final List<Widget> toolbar;
  final String emptyText;
  final int pageSize;
  final bool searchable;

  /// Laravel paginator JSON when the server pages the list itself.
  final Map<String, dynamic>? paginator;
  final void Function(int page)? onPage;

  /// Shown under the table (totals).
  final Widget? footer;

  @override
  State<DataGrid> createState() => _DataGridState();
}

class _DataGridState extends State<DataGrid> {
  String _search = '';
  int _page = 0;
  int? _sortColumn;
  bool _sortAsc = true;
  final _hScroll = ScrollController();

  int? _id(JsonRow r) => widget.idOf != null ? widget.idOf!(r) : intOf(r['id']);

  String _text(Object? v) => v is Widget ? '' : (v is num ? money(v) : strOf(v));

  List<JsonRow> get _filtered {
    var rows = widget.rows;
    if (_search.isNotEmpty) {
      final q = _search.toLowerCase();
      rows = rows.where((r) => widget.columns.any((c) => _text(c.cell(r)).toLowerCase().contains(q))).toList();
    }
    if (_sortColumn != null) {
      final col = widget.columns[_sortColumn!];
      rows = [...rows]
        ..sort((a, b) {
          final va = col.cell(a), vb = col.cell(b);
          final c = (va is num || vb is num || col.numeric) ? numOf(va).compareTo(numOf(vb)) : _text(va).toLowerCase().compareTo(_text(vb).toLowerCase());
          return _sortAsc ? c : -c;
        });
    }
    return rows;
  }

  @override
  void didUpdateWidget(DataGrid old) {
    super.didUpdateWidget(old);
    if (old.rows != widget.rows) _page = 0;
  }

  @override
  void dispose() {
    _hScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _filtered;
    final pages = (rows.length / widget.pageSize).ceil().clamp(1, 1 << 30);
    if (_page >= pages) _page = pages - 1;
    final shown = rows.skip(_page * widget.pageSize).take(widget.pageSize).toList();
    final selectable = widget.selected != null;
    final selected = widget.selected ?? const <int>{};
    final shownIds = [for (final r in shown) _id(r)].whereType<int>().toSet();
    final allShownSelected = shownIds.isNotEmpty && shownIds.every(selected.contains);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.searchable || widget.toolbar.isNotEmpty || (selectable && selected.isNotEmpty))
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (widget.searchable)
                  SizedBox(
                    width: 300,
                    child: TextField(
                      decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search, size: 20), hintText: 'Search this list'),
                      onChanged: (v) => setState(() {
                        _search = v.trim();
                        _page = 0;
                      }),
                    ),
                  ),
                if (selectable && selected.isNotEmpty)
                  Chip(
                    backgroundColor: Brand.primary.withValues(alpha: 0.10),
                    label: Text('${selected.length} selected', style: const TextStyle(color: Brand.primaryHover)),
                    deleteIconColor: Brand.primaryHover,
                    onDeleted: () => widget.onSelectionChanged?.call({}),
                  ),
                ...widget.toolbar,
              ],
            ),
          ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 24),
            decoration: Brand.card(),
            clipBehavior: Clip.antiAlias,
            child: rows.isEmpty
                ? _empty(_search.isEmpty ? widget.emptyText : 'No match for "$_search".')
                : LayoutBuilder(
                    builder: (context, box) => Scrollbar(
                      controller: _hScroll,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: _hScroll,
                        scrollDirection: Axis.horizontal,
                        child: SingleChildScrollView(
                          // Fill the card even when the columns are narrow.
                          child: ConstrainedBox(
                            constraints: BoxConstraints(minWidth: box.maxWidth),
                            child: DataTable(
                              showCheckboxColumn: selectable,
                              headingRowHeight: 46,
                              dataRowMinHeight: 50,
                              dataRowMaxHeight: 72,
                              border: const TableBorder(horizontalInside: BorderSide(color: Brand.lineSoft)),
                              sortColumnIndex: _sortColumn,
                              sortAscending: _sortAsc,
                              onSelectAll: selectable
                                  ? (v) {
                                      final next = {...selected};
                                      v == true && !allShownSelected ? next.addAll(shownIds) : next.removeAll(shownIds);
                                      widget.onSelectionChanged?.call(next);
                                    }
                                  : null,
                              columns: [
                                for (var i = 0; i < widget.columns.length; i++)
                                  DataColumn(
                                    label: Text(widget.columns[i].label.toUpperCase()),
                                    numeric: widget.columns[i].numeric || widget.columns[i].money,
                                    onSort: (index, asc) => setState(() {
                                      _sortColumn = index;
                                      _sortAsc = asc;
                                    }),
                                  ),
                                if (widget.actions != null) const DataColumn(label: Text('')),
                              ],
                              rows: [
                                for (final r in shown)
                                  DataRow(
                                    selected: selectable && selected.contains(_id(r)),
                                    onSelectChanged: selectable
                                        ? (v) {
                                            final id = _id(r);
                                            if (id == null) return;
                                            final next = {...selected};
                                            v == true ? next.add(id) : next.remove(id);
                                            widget.onSelectionChanged?.call(next);
                                          }
                                        : (widget.onRowTap == null ? null : (_) => widget.onRowTap!(r)),
                                    cells: [
                                      for (final c in widget.columns)
                                        DataCell(_cell(c, r), onTap: selectable && widget.onRowTap != null ? () => widget.onRowTap!(r) : null),
                                      if (widget.actions != null) DataCell(Row(mainAxisSize: MainAxisSize.min, children: widget.actions!(r))),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ),
        if (widget.footer != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: widget.footer!),
        _pager(context, rows.length, pages),
      ],
    );
  }

  Widget _empty(String text) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(color: Brand.fill, borderRadius: BorderRadius.circular(16)),
          child: const Icon(Icons.inbox_outlined, color: Brand.muted),
        ),
        const SizedBox(height: 10),
        Text(text, style: const TextStyle(color: Brand.muted)),
      ],
    ),
  );

  Widget _cell(Col c, JsonRow r) {
    final v = c.cell(r);
    if (v is Widget) return v;
    final text = c.money ? money(v) : (v is double ? money(v) : strOf(v, '-'));
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Text(
        text,
        overflow: TextOverflow.ellipsis,
        maxLines: 2,
        style: c.money || c.numeric ? const TextStyle(fontFeatures: [FontFeature.tabularFigures()], fontWeight: FontWeight.w600, color: Brand.ink) : null,
      ),
    );
  }

  Widget _pager(BuildContext context, int count, int pages) {
    final p = widget.paginator;
    final style = Theme.of(context).textTheme.bodySmall;
    final children = <Widget>[];
    if (p != null && intOf(p['last_page']) != null && intOf(p['last_page'])! > 1) {
      final current = intOf(p['current_page']) ?? 1;
      final last = intOf(p['last_page'])!;
      children.addAll([
        Text('Page $current of $last (${p['total']} rows on the server)', style: style),
        IconButton(onPressed: current > 1 ? () => widget.onPage?.call(current - 1) : null, icon: const Icon(Icons.chevron_left)),
        IconButton(onPressed: current < last ? () => widget.onPage?.call(current + 1) : null, icon: const Icon(Icons.chevron_right)),
      ]);
    } else {
      children.add(Text('$count row(s)', style: style));
    }
    if (pages > 1) {
      children.addAll([
        const SizedBox(width: 16),
        Text('Showing ${_page + 1} / $pages', style: style),
        IconButton(onPressed: _page > 0 ? () => setState(() => _page--) : null, icon: const Icon(Icons.navigate_before)),
        IconButton(onPressed: _page < pages - 1 ? () => setState(() => _page++) : null, icon: const Icon(Icons.navigate_next)),
      ]);
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 4, 16, 8),
      child: Row(mainAxisAlignment: MainAxisAlignment.end, children: children),
    );
  }
}

/// Small icon button for table rows.
class RowAction extends StatelessWidget {
  const RowAction(this.icon, this.tooltip, this.onPressed, {super.key, this.color});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final Color? color;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: Icon(icon, size: 19, color: onPressed == null ? null : (color ?? Brand.muted)),
    tooltip: tooltip,
    visualDensity: VisualDensity.compact,
    onPressed: onPressed,
  );
}

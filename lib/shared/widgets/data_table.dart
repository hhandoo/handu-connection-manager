import 'dart:math' as math;

import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/theme/app_theme.dart';

/// A column of a [DataTableView].
class DataTableColumn<T> {
  const DataTableColumn({
    required this.label,
    required this.text,
    this.cell,
    this.sortBy,
    this.numeric = false,
    this.width,
    this.flex = 1,
    this.minWidth = 72,
  });

  final String label;

  /// The cell as text. Shown unless [cell] is given, and read out by screen
  /// readers either way.
  final String Function(T row) text;

  /// A custom cell. Keep actions out of cells: put them in the row's menu.
  final Widget Function(BuildContext context, T row)? cell;

  /// The value to sort by. A column without one cannot be sorted. Rows
  /// without a value go last in either direction.
  final Comparable<Object>? Function(T row)? sortBy;

  /// Right-aligned with digits of equal width; sorts largest first.
  final bool numeric;

  /// A fixed width. Without one the column shares the remaining width by
  /// [flex], and is never narrower than [minWidth].
  final double? width;
  final int flex;
  final double minWidth;

  double get _min => width ?? minWidth;
}

/// A sortable table for many rows: processes, services, disks, samples.
///
/// Rows are built only as they scroll into view. Click a heading to sort by
/// it, and again to reverse. Click a row to select it; double-click it, or
/// press Enter, to open it. With the table focused, the arrow keys, Home,
/// End, Page Up and Page Down move the selection. When the columns do not
/// fit, the table scrolls sideways instead of squeezing them.
///
/// In a parent of unbounded height (inside a list), the table takes the
/// height of its rows; give it a bounded height for long tables.
class DataTableView<T> extends StatefulWidget {
  const DataTableView({
    super.key,
    required this.columns,
    required this.rows,
    required this.rowKey,
    this.onOpen,
    this.onSelect,
    this.selectedKey,
    this.menu,
    this.sortColumn,
    this.sortAscending,
    this.rowHeight = 34,
    this.emptyLabel = 'Nothing to show',
    this.semanticLabel,
  });

  final List<DataTableColumn<T>> columns;
  final List<T> rows;

  /// A stable key for a row, used to keep it selected while rows change.
  final String Function(T row) rowKey;

  final ValueChanged<T>? onOpen;
  final ValueChanged<T>? onSelect;

  /// The selected row's key, when the parent owns the selection.
  final String? selectedKey;

  /// The row's context menu (right-click or long-press).
  final List<MenuItem> Function(BuildContext context, T row)? menu;

  /// The column sorted by at first, by index.
  final int? sortColumn;

  /// The first direction; by default text sorts A to Z and numbers largest
  /// first.
  final bool? sortAscending;

  final double rowHeight;
  final String emptyLabel;
  final String? semanticLabel;

  /// Width of the accent bar at the leading edge of the selected row.
  static const selectedMarkerWidth = 3.0;

  @override
  State<DataTableView<T>> createState() => _DataTableViewState<T>();
}

class _DataTableViewState<T> extends State<DataTableView<T>> {
  static const _padding = Space.md;
  static const _gap = Space.md;
  static const _headerHeight = 32.0;

  final _focus = FocusNode(debugLabel: 'DataTableView');
  final _scroll = ScrollController();
  final _sideways = ScrollController();
  int? _sort;
  bool _ascending = true;
  String? _selected;
  bool _focused = false;

  List<T>? _sortedFor;
  int? _sortedBy;
  bool? _sortedAscending;
  List<T> _sorted = const [];

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
    final sort = widget.sortColumn;
    if (sort != null && sort >= 0 && sort < widget.columns.length && widget.columns[sort].sortBy != null) {
      _sort = sort;
      _ascending = widget.sortAscending ?? !widget.columns[sort].numeric;
    }
  }

  // The ring shows while the table itself has focus, not a sort heading in
  // it, which draws its own.
  void _focusChanged() {
    if (_focused != _focus.hasPrimaryFocus) setState(() => _focused = _focus.hasPrimaryFocus);
  }

  @override
  void dispose() {
    _focus.removeListener(_focusChanged);
    _focus.dispose();
    _scroll.dispose();
    _sideways.dispose();
    super.dispose();
  }

  String? get _selectedKey => widget.selectedKey ?? _selected;

  List<T> get _rows {
    if (identical(_sortedFor, widget.rows) && _sortedBy == _sort && _sortedAscending == _ascending) return _sorted;
    final sort = _sort;
    final key = sort == null ? null : widget.columns[sort].sortBy;
    if (key == null) {
      _sorted = widget.rows;
    } else {
      final list = [...widget.rows];
      mergeSort<T>(
        list,
        compare: (a, b) {
          final ka = key(a);
          final kb = key(b);
          if (ka == null || kb == null) return ka == null ? (kb == null ? 0 : 1) : -1;
          final c = ka.compareTo(kb);
          return _ascending ? c : -c;
        },
      );
      _sorted = list;
    }
    _sortedFor = widget.rows;
    _sortedBy = _sort;
    _sortedAscending = _ascending;
    return _sorted;
  }

  void _sortBy(int column) => setState(() {
    if (_sort == column) {
      _ascending = !_ascending;
    } else {
      _sort = column;
      _ascending = !widget.columns[column].numeric;
    }
  });

  void _select(T row) {
    setState(() => _selected = widget.rowKey(row));
    widget.onSelect?.call(row);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final rows = _rows;
    if (rows.isEmpty) return KeyEventResult.ignored;
    final current = rows.indexWhere((r) => widget.rowKey(r) == _selectedKey);
    final page = _scroll.hasClients ? math.max(1, (_scroll.position.viewportDimension / widget.rowHeight).floor()) : 10;
    final int target;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowDown:
        target = current < 0 ? 0 : current + 1;
      case LogicalKeyboardKey.arrowUp:
        target = current < 0 ? 0 : current - 1;
      case LogicalKeyboardKey.pageDown:
        target = current + page;
      case LogicalKeyboardKey.pageUp:
        target = current - page;
      case LogicalKeyboardKey.home:
        target = 0;
      case LogicalKeyboardKey.end:
        target = rows.length - 1;
      case LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter:
        if (current < 0 || widget.onOpen == null) return KeyEventResult.ignored;
        widget.onOpen!(rows[current]);
        return KeyEventResult.handled;
      default:
        return KeyEventResult.ignored;
    }
    final index = target.clamp(0, rows.length - 1);
    _select(rows[index]);
    _reveal(index);
    return KeyEventResult.handled;
  }

  void _reveal(int index) {
    if (!_scroll.hasClients) return;
    final top = index * widget.rowHeight;
    final position = _scroll.position;
    if (top < position.pixels) {
      _scroll.jumpTo(top);
    } else if (top + widget.rowHeight > position.pixels + position.viewportDimension) {
      _scroll.jumpTo(math.min(position.maxScrollExtent, top + widget.rowHeight - position.viewportDimension));
    }
  }

  List<double> _widths(double total) {
    final columns = widget.columns;
    final widths = [for (final c in columns) c.width];
    var free = total - _padding * 2 - _gap * (columns.length - 1) - columns.fold(0.0, (s, c) => s + (c.width ?? 0));
    final pending = [
      for (var i = 0; i < columns.length; i++)
        if (columns[i].width == null) i,
    ];
    while (pending.isNotEmpty) {
      final flex = pending.fold(0, (s, i) => s + columns[i].flex);
      final pinned = [
        for (final i in pending)
          if (free * columns[i].flex / flex < columns[i].minWidth) i,
      ];
      if (pinned.isEmpty) {
        for (final i in pending) {
          widths[i] = free * columns[i].flex / flex;
        }
        break;
      }
      for (final i in pinned) {
        widths[i] = columns[i].minWidth;
        free -= columns[i].minWidth;
        pending.remove(i);
      }
    }
    return [for (final w in widths) w ?? 0];
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return LayoutBuilder(
      builder: (context, constraints) {
        final needed =
            widget.columns.fold(0.0, (s, c) => s + c._min) + _padding * 2 + _gap * (widget.columns.length - 1);
        final available = constraints.hasBoundedWidth ? constraints.maxWidth : needed;
        final width = math.max(available, needed);
        final widths = _widths(width);
        final bounded = constraints.hasBoundedHeight;
        final Widget body = rows.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(Space.xl),
                child: Center(child: Text(widget.emptyLabel).small().muted()),
              )
            : ListView.builder(
                controller: _scroll,
                shrinkWrap: !bounded,
                physics: bounded ? null : const NeverScrollableScrollPhysics(),
                itemExtent: widget.rowHeight,
                itemCount: rows.length,
                itemBuilder: (context, i) => _row(context, rows[i], widths),
              );
        Widget table = SizedBox(
          width: width,
          child: Column(
            mainAxisSize: bounded ? MainAxisSize.max : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(context, widths),
              if (bounded) Expanded(child: body) else body,
            ],
          ),
        );
        if (width > available) {
          table = SingleChildScrollView(scrollDirection: Axis.horizontal, controller: _sideways, child: table);
        }
        // A ring round the whole table while it has keyboard focus, drawn
        // over it so that nothing moves.
        final cs = Theme.of(context).colorScheme;
        return Focus(
          focusNode: _focus,
          onKeyEvent: _onKey,
          child: Semantics(
            container: true,
            label: widget.semanticLabel,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: _focused ? Border.all(color: cs.ring, width: Targets.focusRingWidth) : null,
              ),
              child: table,
            ),
          ),
        );
      },
    );
  }

  Widget _header(BuildContext context, List<double> widths) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: _headerHeight,
      padding: const EdgeInsets.symmetric(horizontal: _padding),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: cs.border)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < widget.columns.length; i++) ...[
            if (i > 0) const SizedBox(width: _gap),
            SizedBox(
              width: widths[i],
              child: _HeaderCell(
                label: widget.columns[i].label,
                numeric: widget.columns[i].numeric,
                sorted: _sort == i ? _ascending : null,
                onSort: widget.columns[i].sortBy == null ? null : () => _sortBy(i),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, T row, List<double> widths) {
    final key = widget.rowKey(row);
    final selected = key == _selectedKey;
    final columns = widget.columns;
    final cells = [
      for (var i = 0; i < columns.length; i++) ...[
        if (i > 0) const SizedBox(width: _gap),
        SizedBox(
          width: widths[i],
          child: Align(
            alignment: columns[i].numeric ? Alignment.centerRight : Alignment.centerLeft,
            child: columns[i].cell?.call(context, row) ?? _CellText(columns[i].text(row), numeric: columns[i].numeric),
          ),
        ),
      ],
    ];
    Widget content = _TableRow(
      height: widget.rowHeight,
      padding: _padding,
      selected: selected,
      onTap: () {
        _select(row);
        _focus.requestFocus();
      },
      onDoubleTap: widget.onOpen == null ? null : () => widget.onOpen!(row),
      child: Row(children: cells),
    );
    final menu = widget.menu;
    if (menu != null) content = ContextMenu(items: menu(context, row), child: content);
    return Semantics(
      key: ValueKey(key),
      selected: selected,
      button: widget.onOpen != null,
      label: [for (final c in columns) '${c.label}: ${c.text(row)}'].join(', '),
      excludeSemantics: true,
      child: content,
    );
  }
}

class _HeaderCell extends StatelessWidget {
  const _HeaderCell({required this.label, required this.numeric, required this.sorted, required this.onSort});
  final String label;
  final bool numeric;

  /// null: not sorted by this column; true: ascending.
  final bool? sorted;
  final VoidCallback? onSort;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Flexible(
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: sorted == null ? cs.mutedForeground : cs.foreground,
        ),
      ),
    );
    final icon = sorted == null
        ? null
        : Icon(sorted! ? LucideIcons.arrowUp : LucideIcons.arrowDown, size: 12, color: cs.foreground);
    final row = Row(
      mainAxisAlignment: numeric ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: numeric
          ? [
              if (icon != null) ...[icon, const SizedBox(width: 2)],
              text,
            ]
          : [
              text,
              if (icon != null) ...[const SizedBox(width: 2), icon],
            ],
    );
    final sort = onSort;
    if (sort == null) return Semantics(header: true, child: row);
    return Semantics(
      header: true,
      button: true,
      label: sorted == null ? '$label, sort' : '$label, sorted ${sorted! ? 'ascending' : 'descending'}',
      excludeSemantics: true,
      child: Clickable(
        onPressed: sort,
        mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
        child: SizedBox(height: double.infinity, child: row),
      ),
    );
  }
}

class _CellText extends StatelessWidget {
  const _CellText(this.text, {required this.numeric});
  final String text;
  final bool numeric;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textAlign: numeric ? TextAlign.right : TextAlign.left,
    style: TextStyle(fontSize: 13, fontFeatures: numeric ? const [FontFeature.tabularFigures()] : null),
  );
}

class _TableRow extends StatefulWidget {
  const _TableRow({
    required this.height,
    required this.padding,
    required this.selected,
    required this.onTap,
    required this.onDoubleTap,
    required this.child,
  });
  final double height;
  final double padding;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onDoubleTap;
  final Widget child;

  @override
  State<_TableRow> createState() => _TableRowState();
}

class _TableRowState extends State<_TableRow> {
  bool _hover = false;
  DateTime? _lastTap;

  // A double-click is detected here rather than by a double-tap recogniser,
  // which would hold back every single click until it timed out.
  void _tap() {
    final now = DateTime.now();
    final last = _lastTap;
    _lastTap = now;
    widget.onTap();
    final open = widget.onDoubleTap;
    if (open != null && last != null && now.difference(last) < const Duration(milliseconds: 300)) {
      _lastTap = null;
      open();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        child: Container(
          height: widget.height,
          padding: EdgeInsets.symmetric(horizontal: widget.padding),
          decoration: BoxDecoration(
            color: widget.selected ? cs.muted : (_hover ? cs.muted.withValues(alpha: 0.5) : null),
            border: Border(bottom: BorderSide(color: cs.border.withValues(alpha: 0.6))),
          ),
          // The selected row is also marked by a bar in the accent at its
          // leading edge, since its tint alone is barely visible; drawn over
          // the row so the cells do not move.
          foregroundDecoration: widget.selected
              ? BoxDecoration(
                  border: BorderDirectional(
                    start: BorderSide(color: AppTheme.accentText(context), width: DataTableView.selectedMarkerWidth),
                  ),
                )
              : null,
          child: widget.child,
        ),
      ),
    );
  }
}

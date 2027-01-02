import 'dart:math' as math;

import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:presentation/utils/format.dart';
import 'package:ui_kit/ui_kit.dart';

/// One row of a [PagedTable]: the text a search looks in, and its cells, built only when shown.
typedef PagedRow = ({String search, List<Widget> Function() cells});

/// An [AppTable] that shows seven rows at a time ([PagedItems]).
class PagedTable extends StatelessWidget {
  final String id;
  final String searchHint;
  final String unit;
  final List<String> columns;
  final List<PagedRow> rows;
  final double minWidth;
  final Map<int, TableColumnWidth>? columnWidths;

  /// Space around the search box and the page numbers; the table itself goes edge to edge.
  final EdgeInsets padding;

  const PagedTable({
    super.key,
    required this.id,
    required this.searchHint,
    required this.unit,
    required this.columns,
    required this.rows,
    this.minWidth = 800,
    this.columnWidths,
    this.padding = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) => PagedItems<PagedRow>(
        id: id,
        searchHint: searchHint,
        unit: unit,
        items: rows,
        searchOf: (r) => r.search,
        padding: padding,
        builder: (shown) => AppTable(
          minWidth: minWidth,
          columnWidths: columnWidths,
          columns: columns,
          rows: [for (final r in shown) r.cells()],
        ),
      );
}

/// Shows [perPage] of [items] at a time, with a search box above them and page numbers below. A search
/// ignores accents and case and looks for every word typed, in any order.
class PagedItems<T> extends StatefulWidget {
  /// Starts the keys: `<id>-search`, `<id>-count`, `<id>-page:<n>`, `<id>-prev`, `<id>-next`.
  final String id;
  final String searchHint;

  /// What an item is, for the count: "nội dung", "đăng ký".
  final String unit;
  final List<T> items;
  /// Null: no search box, for a list its page already filters; a single page then shows no count.
  final String Function(T item)? searchOf;
  final Widget Function(List<T> shown) builder;
  final int perPage;

  /// The page to open on (from 0), and what to do when another one is picked.
  final int initialPage;
  final ValueChanged<int>? onPage;

  /// Space around the search box and the page numbers.
  final EdgeInsets padding;

  const PagedItems({
    super.key,
    required this.id,
    this.searchHint = '',
    required this.unit,
    required this.items,
    this.searchOf,
    required this.builder,
    this.perPage = 7,
    this.initialPage = 0,
    this.onPage,
    this.padding = EdgeInsets.zero,
  });

  @override
  State<PagedItems<T>> createState() => _PagedItemsState<T>();
}

class _PagedItemsState<T> extends State<PagedItems<T>> {
  final _search = TextEditingController();
  late int _page = widget.initialPage;

  void _open(int page) {
    setState(() => _page = page);
    widget.onPage?.call(page);
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static String _fold(String s) => foldVietnamese(composeVi(s));

  @override
  Widget build(BuildContext context) {
    final searchOf = widget.searchOf;
    final words = _fold(_search.text).split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final found = words.isEmpty || searchOf == null
        ? widget.items
        : [
            for (final r in widget.items)
              if (_fold(searchOf(r)) case final text when words.every(text.contains)) r,
          ];
    final pages = math.max(1, (found.length / widget.perPage).ceil());
    // rows deleted or filtered away can leave the page past the end
    final page = math.min(_page, pages - 1);
    final from = page * widget.perPage;
    final shown = found.skip(from).take(widget.perPage).toList();
    final count = found.isEmpty
        ? '0 ${widget.unit}'
        : '${from + 1}–${from + shown.length} trong ${found.length} ${widget.unit}'
            '${words.isEmpty ? '' : ' tìm thấy'}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (searchOf != null)
        Padding(
        padding: widget.padding.copyWith(bottom: 10),
        child: Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: AppTextField(
              key: ValueKey('${widget.id}-search'),
              controller: _search,
              hint: widget.searchHint,
              prefixIcon: Icons.search_rounded,
              onChanged: (_) => setState(() => _page = 0),
            ),
          ),
        ),
      ),
      if (found.isEmpty)
        Padding(
          padding: widget.padding.copyWith(top: 6, bottom: 6),
          child: Text('Không tìm thấy ${widget.unit} phù hợp.', style: AppTextStyle.muted),
        )
      else
        widget.builder(shown),
      if (searchOf != null || pages > 1)
        Padding(
        padding: widget.padding.copyWith(top: 10),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            Text(count, key: ValueKey('${widget.id}-count'), style: AppTextStyle.small),
            if (pages > 1) _pager(page, pages),
          ],
        ),
      ),
    ]);
  }

  /// "‹ 1 … 4 5 6 … 12 ›": the first and last page, and the ones around the current one.
  Widget _pager(int page, int pages) {
    final numbers = {0, pages - 1, for (var i = page - 1; i <= page + 1; i++) if (i >= 0 && i < pages) i}.toList()..sort();
    return Wrap(spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
      AppIconButton(
        key: ValueKey('${widget.id}-prev'),
        icon: Icons.chevron_left_rounded,
        tooltip: 'Trang trước',
        onPressed: page == 0 ? null : () => _open(page - 1),
      ),
      for (final (i, n) in numbers.indexed) ...[
        if (i > 0 && n - numbers[i - 1] > 1) Text('...', style: AppTextStyle.small),
        _number(n, current: n == page),
      ],
      AppIconButton(
        key: ValueKey('${widget.id}-next'),
        icon: Icons.chevron_right_rounded,
        tooltip: 'Trang sau',
        onPressed: page == pages - 1 ? null : () => _open(page + 1),
      ),
    ]);
  }

  Widget _number(int n, {required bool current}) => Semantics(
        selected: current,
        button: true,
        child: Material(
          color: current ? UIColor.red : UIColor.white,
          shape: RoundedRectangleBorder(
            side: BorderSide(color: current ? UIColor.red : UIColor.fieldLine),
            borderRadius: BorderRadius.circular(7),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('${widget.id}-page:${n + 1}'),
            onTap: current ? null : () => _open(n),
            child: SizedBox(
              width: 32,
              height: 32,
              child: Center(
                child: Text('${n + 1}', style: AppTextStyle.label.copyWith(color: current ? UIColor.white : null)),
              ),
            ),
          ),
        ),
      );
}

// File: lib/core/widgets/single_line_field_row.dart
// Purpose: Responsive single-line horizontal form row that stretches edge-to-edge
// on wide screens (>=900px) and scrolls horizontally with a visible scrollbar on
// narrow viewports (<900px) without wrapping fields across lines.
// Used by: consultation_medicines_card.dart, consultation_followup_card.dart, and tests.
// Security note: Pure layout widget; no data or network access.

import 'package:flutter/material.dart';

/// A single-line horizontal field specification used inside [SingleLineFieldRow].
class LineFieldItem {
  const LineFieldItem({
    required this.child,
    this.flex = 1,
    this.minWidth = 120,
  });

  final Widget child;
  final int flex;
  final double minWidth;
}

/// Renders [items] on a single horizontal line across desktop (>=900px) and
/// as a horizontally scrollable row with a visible scrollbar on narrow screens.
class SingleLineFieldRow extends StatefulWidget {
  const SingleLineFieldRow({super.key, required this.items, this.spacing = 10});

  final List<LineFieldItem> items;
  final double spacing;

  @override
  State<SingleLineFieldRow> createState() => _SingleLineFieldRowState();
}

class _SingleLineFieldRowState extends State<SingleLineFieldRow> {
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        if (isWide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (int i = 0; i < widget.items.length; i++) ...[
                if (i > 0) SizedBox(width: widget.spacing),
                Expanded(
                  flex: widget.items[i].flex,
                  child: widget.items[i].child,
                ),
              ],
            ],
          );
        }

        // Narrow screen: preserve one horizontal line with visible scrollbar.
        return Scrollbar(
          controller: _scrollCtrl,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: _scrollCtrl,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < widget.items.length; i++) ...[
                  if (i > 0) SizedBox(width: widget.spacing),
                  SizedBox(
                    width: widget.items[i].minWidth,
                    child: widget.items[i].child,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

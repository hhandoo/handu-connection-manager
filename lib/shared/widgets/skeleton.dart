import 'dart:async';

import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/theme/app_theme.dart';

/// A grey block standing in for content that is loading. Still, so it never
/// pulses at people.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, this.height = 12, this.radius});
  final double? width;
  final double height;
  final double? radius;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: theme.colorScheme.muted,
        borderRadius: BorderRadius.circular(radius ?? theme.radiusSm),
      ),
    );
  }
}

/// Placeholder rows for a list that is loading for the first time.
///
/// It appears only after [delay], so a list that loads at once does not
/// flash. When a loaded list refreshes, keep showing the old rows instead.
class SkeletonList extends StatefulWidget {
  const SkeletonList({
    super.key,
    this.rows = 6,
    this.rowHeight = 48,
    this.leading = true,
    this.delay = const Duration(milliseconds: 200),
    this.label = 'Loading…',
  });

  final int rows;
  final double rowHeight;
  final bool leading;
  final Duration delay;

  /// What screen readers announce while the rows are shown.
  final String label;

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList> {
  Timer? _timer;
  late bool _visible = widget.delay == Duration.zero;

  @override
  void initState() {
    super.initState();
    if (!_visible) _timer = Timer(widget.delay, () => setState(() => _visible = true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // Line widths that vary from row to row, so the placeholder reads as a list.
  static const _widths = [0.42, 0.3, 0.5, 0.36, 0.46, 0.28];

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.expand();
    return Semantics(
      label: widget.label,
      liveRegion: true,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, c) {
            final width = c.maxWidth.isFinite ? c.maxWidth : 600.0;
            final rows = c.maxHeight.isFinite
                ? (c.maxHeight / widget.rowHeight).floor().clamp(0, widget.rows)
                : widget.rows;
            return ClipRect(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < rows; i++)
                    SizedBox(
                      height: widget.rowHeight,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Space.lg),
                        child: Row(
                          children: [
                            if (widget.leading) ...[
                              const SkeletonBox(width: 16, height: 16, radius: 8),
                              const SizedBox(width: Space.md),
                            ],
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SkeletonBox(width: width * _widths[i % _widths.length], height: 10),
                                  const SizedBox(height: Space.sm - 2),
                                  SkeletonBox(width: width * _widths[(i + 3) % _widths.length] * 0.6, height: 8),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

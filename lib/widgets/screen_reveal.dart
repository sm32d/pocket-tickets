import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// Swaps one whole screen for another. Leaving from a button, the new screen
/// grows out of it while the old one sinks back; otherwise it fades in.
class ScreenReveal extends StatefulWidget {
  const ScreenReveal({
    super.key,
    required this.child,
    required this.takeOrigin,
  });

  final Widget child;

  /// Where the button that caused this swap is, if one did. Read once.
  final Rect? Function() takeOrigin;

  @override
  State<ScreenReveal> createState() => _ScreenRevealState();
}

class _ScreenRevealState extends State<ScreenReveal>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, value: 1)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed) setState(() => _old = null);
    });
  Widget? _old;
  Rect? _origin;
  int _id = 0;

  @override
  void didUpdateWidget(ScreenReveal old) {
    super.didUpdateWidget(old);
    if (Widget.canUpdate(old.child, widget.child)) return;
    _old = old.child;
    _id++;
    _origin = widget.takeOrigin();
    if (MediaQuery.disableAnimationsOf(context)) {
      _old = null;
      _controller.value = 1;
      return;
    }
    _controller.duration = Duration(milliseconds: _origin == null ? 350 : 700);
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Both screens are wrapped alike, so neither loses its state when the
  /// other is added or removed.
  Widget _layer(Widget child, {required int id, required bool leaving}) {
    final scheme = Theme.of(context).colorScheme;
    return KeyedSubtree(
      key: ValueKey(id),
      child: IgnorePointer(
        ignoring: leaving,
        child: ExcludeSemantics(
          excluding: leaving,
          child: LayoutBuilder(
            builder: (context, box) => AnimatedBuilder(
              animation: _controller,
              child: child,
              builder: (context, child) {
                final moving = _controller.value < 1;
                final grows = moving && _origin != null;
                final t = Curves.easeInOutCubicEmphasized
                    .transform(_controller.value);
                final entering = grows && !leaving;
                // The button's own colour, clearing as it opens up.
                final tint =
                    entering ? 1 - const Interval(0.15, 0.6).transform(t) : 0.0;
                // The screen left behind sinks and dims.
                final sunk = grows && leaving ? t : 0.0;
                return ClipPath(
                  clipper: _Opening(entering ? _origin : null, t),
                  clipBehavior: entering ? Clip.antiAlias : Clip.none,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Opacity(
                        opacity: moving && !leaving && _origin == null ? t : 1,
                        child: Transform.translate(
                          offset: Offset(0, entering ? 48 * (1 - t) : 0),
                          child: Transform.scale(
                            scale: 1 - 0.08 * sunk,
                            child: child,
                          ),
                        ),
                      ),
                      IgnorePointer(
                        child: ColoredBox(
                          color: leaving
                              ? scheme.scrim.withValues(alpha: 0.45 * sunk)
                              : scheme.primary.withValues(alpha: tint),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_old != null) _layer(_old!, id: _id - 1, leaving: true),
          _layer(widget.child, id: _id, leaving: false),
        ],
      ),
    );
  }
}

/// A pill the size of [from] that opens out to the whole screen.
class _Opening extends CustomClipper<Path> {
  const _Opening(this.from, this.t);

  final Rect? from;
  final double t;

  @override
  Path getClip(Size size) {
    final full = Offset.zero & size;
    final start = from;
    if (start == null) return Path()..addRect(full);
    return Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.lerp(start, full, t)!,
          Radius.circular(lerpDouble(start.height / 2, 0, t)!),
        ),
      );
  }

  @override
  bool shouldReclip(_Opening old) => old.from != from || old.t != t;
}

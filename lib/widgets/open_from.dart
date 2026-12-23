import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// The one set of timings every open and close shares, so the app moves as
/// a single thing. Matches the onboarding hand-off to sign-in.
class Motion {
  const Motion._();

  static const open = Duration(milliseconds: 520);
  static const close = Duration(milliseconds: 400);
  static const quick = Duration(milliseconds: 260);
  static const pageOpen = Duration(milliseconds: 320);
  static const pageClose = Duration(milliseconds: 240);
  static const pageCurve = Curves.easeInOut;
  static const sheetCurve = Cubic(0.16, 1, 0.3, 1);
}

/// Whether the system asks for no animation.
bool stillOf(BuildContext context) => MediaQuery.disableAnimationsOf(context);

/// Where a widget is on screen.
Rect? rectOf(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}

/// Remembers what was last touched, so whatever opens next can grow from it
/// without every caller passing a rectangle along.
class OpenOrigin {
  const OpenOrigin._();

  static Rect? _rect;
  static Offset? _point;
  static DateTime _at = DateTime.fromMillisecondsSinceEpoch(0);
  static bool _listening = false;

  /// Starts following touches. Safe to call more than once.
  static void listen() {
    if (_listening) return;
    _listening = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute((event) {
      if (event is PointerDownEvent) {
        _point = event.position;
        _at = DateTime.now();
      }
    });
  }

  /// A tapped card or button: its whole shape is what the next screen
  /// grows out of.
  static void mark(BuildContext context) {
    _rect = rectOf(context);
    _at = DateTime.now();
  }

  static bool get _fresh =>
      DateTime.now().difference(_at) < const Duration(seconds: 2);

  /// The rectangle marked just now, once.
  static Rect? takeRect() {
    final rect = _fresh ? _rect : null;
    _rect = null;
    return rect;
  }

  /// The marked rectangle, or failing that a pill round the last touch:
  /// for buttons that did not say where they are.
  static Rect? takeRectOrTouch() {
    final rect = takeRect();
    if (rect != null) return rect;
    final at = point;
    return at == null
        ? null
        : Rect.fromCenter(center: at, width: 96, height: 48);
  }

  /// Where the last touch landed, if it was just now.
  static Offset? get point => _fresh ? _point : null;
}

/// A screen that grows out of [origin] and, on the way back, shrinks into
/// it again. Without an origin it is the platform's own transition.
class OpenFromRoute<T> extends MaterialPageRoute<T> {
  OpenFromRoute({
    required super.builder,
    this.origin,
    this.radius = 16,
    this.tint,
    super.settings,
  });

  /// The card or button the screen opens from, in screen coordinates.
  final Rect? origin;
  final double radius;

  /// The colour of what was tapped, clearing as the screen opens.
  final Color? tint;

  @override
  Duration get transitionDuration =>
      origin == null ? super.transitionDuration : Motion.pageOpen;

  @override
  Duration get reverseTransitionDuration =>
      origin == null ? super.reverseTransitionDuration : Motion.pageClose;

  // Keep the source card still underneath the expanding screen.
  @override
  bool canTransitionFrom(TransitionRoute<dynamic> previousRoute) =>
      origin == null && super.canTransitionFrom(previousRoute);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final from = origin;
    if (stillOf(context)) return child;
    if (from == null) {
      return super
          .buildTransitions(context, animation, secondaryAnimation, child);
    }
    final scheme = Theme.of(context).colorScheme;
    return PageReveal(
      animation: animation,
      origin: from,
      radius: radius,
      tint: tint ?? scheme.surfaceContainerHigh,
      scrim: scheme.scrim,
      child: child,
    );
  }
}

class PageReveal extends StatelessWidget {
  const PageReveal({
    super.key,
    required this.animation,
    required this.origin,
    required this.radius,
    required this.tint,
    required this.scrim,
    required this.child,
  });

  final Animation<double> animation;
  final Rect origin;
  final double radius;
  final Color tint;
  final Color scrim;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = Motion.pageCurve.transform(animation.value);
        final shown = const Interval(0.08, 0.72).transform(t);
        return Stack(
          fit: StackFit.expand,
          children: [
            if (t < 1)
              IgnorePointer(
                child: ColoredBox(color: scrim.withValues(alpha: 0.4 * t)),
              ),
            ClipRRect(
              clipper: _Opening(origin, radius, t),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  child!,
                  // Fade a solid cover instead of compositing the whole page.
                  if (shown < 1)
                    IgnorePointer(
                      child: ColoredBox(
                        color: tint.withValues(alpha: 1 - shown),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Opening extends CustomClipper<RRect> {
  const _Opening(this.from, this.radius, this.t);

  final Rect from;
  final double radius;
  final double t;

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(
        Rect.lerp(from, Offset.zero & size, t)!,
        Radius.circular(radius * (1 - t)),
      );

  @override
  bool shouldReclip(_Opening old) =>
      old.from != from || old.radius != radius || old.t != t;
}

/// Opens [builder] as a dialog that grows from where it was asked for (the
/// [origin], or the last touch) and folds back into it.
Future<T?> showOpenFromDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Rect? origin,
}) {
  final size = MediaQuery.sizeOf(context);
  final at = origin?.center ?? OpenOrigin.point;
  final alignment = at == null
      ? Alignment.center
      : Alignment(
          (at.dx / size.width * 2 - 1).clamp(-1.0, 1.0),
          (at.dy / size.height * 2 - 1).clamp(-1.0, 1.0),
        );
  final still = stillOf(context);
  final scheme = Theme.of(context).colorScheme;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: scheme.scrim.withValues(alpha: 0.4),
    transitionDuration: still ? Duration.zero : Motion.open,
    pageBuilder: (context, _, __) => SafeArea(child: builder(context)),
    transitionBuilder: (context, animation, _, child) {
      if (still) return child;
      final grow = CurvedAnimation(
        parent: animation,
        curve: Motion.sheetCurve,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: CurvedAnimation(
          parent: animation,
          curve: const Interval(0, 0.5),
          reverseCurve: const Interval(0.3, 1),
        ),
        child: ScaleTransition(
          alignment: alignment,
          scale: Tween<double>(begin: 0.4, end: 1).animate(grow),
          child: child,
        ),
      );
    },
  );
}

/// The style every bottom sheet opens and closes with.
const sheetMotion = AnimationStyle(
  duration: Motion.open,
  reverseDuration: Motion.close,
  curve: Motion.sheetCurve,
  reverseCurve: Curves.easeInCubic,
);

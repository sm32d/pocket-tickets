import 'dart:math';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import 'issue_card.dart';

/// The moving picture above the onboarding text. Everything is a function
/// of [position] (the swipe, 0 to 2) and the three timed values, so it
/// follows a finger both ways. Its tickets are made up and marked SAMPLE.
class OnboardingStage extends StatelessWidget {
  const OnboardingStage({
    super.key,
    required this.position,
    required this.intro,
    required this.pulse,
    required this.typing,
    required this.status,
    required this.onMove,
  });

  final double position;

  /// The icon assembling on the first page, 0 to 1.
  final double intro;

  /// Rings round the status on the second page, 0 to 1.
  final double pulse;

  /// The search typing itself on the third page, 0 to 1.
  final double typing;

  /// Which of [_statuses] the demo ticket is in.
  final int status;
  final VoidCallback onMove;

  static const size = Size(320, 360);

  static const _statuses = [
    ('To Do', 'new'),
    ('In Progress', 'indeterminate'),
    ('Done', 'done'),
  ];

  // The app icon's colours and, on its 150 grid scaled up, its places.
  static const _violet = Color(0xFF2B2150);
  static const _amber = Color(0xFFFFB84D);
  static const _lilac = Color(0xFFF4EFFF);
  static const _tile = Rect.fromLTWH(50, 60, 220, 220);

  // Where the ticket is on each page.
  static const _inPocket = Rect.fromLTWH(116, 101, 88, 112);
  static const _asCard = Rect.fromLTWH(20, 84, 280, 184);
  static const _asRow = Rect.fromLTWH(20, 84, 280, 80);

  static double _part(double value, double from, double to,
          [Curve curve = Curves.easeOutCubic]) =>
      curve.transform(((value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const arrive = Cubic(0.16, 1, 0.3, 1);
    // Not eased again: the picture stays with the finger, and the Next
    // button's scroll has its own curve.
    final first = position.clamp(0.0, 1.0);
    final second = (position - 1).clamp(0.0, 1.0);

    final tileIn = _part(intro, 0, 0.35);
    final pocketIn = _part(intro, 0.12, 0.5, arrive);
    final drop = _part(intro, 0.3, 0.72, arrive);

    final ticket = position <= 1
        ? Rect.lerp(_inPocket, _asCard, first)!.translate(0, -190 * (1 - drop))
        : Rect.lerp(_asCard, _asRow, second)!;

    return MediaQuery.withNoTextScaling(
      child: SizedBox.fromSize(
        size: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // The icon's tile, which swells away as the ticket leaves.
            _layer(
              opacity: tileIn * (1 - first),
              child: Transform.scale(
                scale: lerpDouble(0.8, 1, tileIn)! + 0.35 * first,
                child: Stack(
                  children: [
                    Positioned.fromRect(
                      rect: _tile,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          color: _violet,
                          borderRadius: BorderRadius.all(Radius.circular(56)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // The ticket itself, behind the pocket.
            _layer(
              opacity: _part(intro, 0.3, 0.42),
              child: CustomPaint(
                painter: _TicketPainter(
                  rect: ticket,
                  color:
                      Color.lerp(_amber, scheme.surfaceContainerHigh, first)!,
                  check: _part(intro, 0.68, 1),
                  checkOpacity: 1 - _part(first, 0, 0.35),
                  checkColor: _violet,
                ),
              ),
            ),
            _layer(
              opacity: tileIn * (1 - _part(first, 0, 0.7)),
              child: CustomPaint(
                painter: _PocketPainter(
                  color: _lilac,
                  drop: 36 * (1 - pocketIn) + 150 * first,
                ),
              ),
            ),
            _cardContent(context, ticket, _part(first, 0.55, 1) - second * 2),
            _rows(context, ticket, second),
          ],
        ),
      ),
    );
  }

  /// A full-stage layer that never takes a touch.
  Widget _layer({required double opacity, required Widget child}) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Opacity(opacity: opacity.clamp(0.0, 1.0), child: child),
      ),
    );
  }

  Widget _cardContent(BuildContext context, Rect ticket, double opacity) {
    if (opacity <= 0) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final (name, category) = _statuses[status];
    final (background, foreground) = statusColors(context, name, category);
    final done = category == 'done';
    return Positioned(
      left: ticket.center.dx - _asCard.width / 2,
      top: ticket.center.dy - _asCard.height / 2,
      width: _asCard.width,
      height: _asCard.height,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned(
              left: 24,
              top: 18,
              right: 24,
              child: IgnorePointer(
                child: _Heading(
                  ticketKey: 'WEB-142',
                  summary: 'Fix the sign-in button on small screens',
                ),
              ),
            ),
            Positioned(
              left: 24,
              bottom: 22,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  // Rings that say "tap here".
                  if (pulse > 0 && pulse < 1)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: Transform.scale(
                          scale: 1 + 0.35 * (pulse * 3 % 1),
                          child: DecoratedBox(
                            decoration: ShapeDecoration(
                              shape: StadiumBorder(
                                side: BorderSide(
                                  width: 2,
                                  color: scheme.primary.withValues(
                                    alpha: 1 - (pulse * 3 % 1),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  // Only while the card is the thing on screen. Not by
                  // disabling the chip, which would change its colour.
                  IgnorePointer(
                    ignoring: opacity <= 0.9,
                    child: AnimatedSize(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeOutCubic,
                      child: ActionChip(
                        tooltip: 'Change status',
                        backgroundColor: background,
                        labelStyle: TextStyle(
                          color: foreground,
                          fontWeight: FontWeight.w700,
                        ),
                        label: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(name),
                            Icon(
                              Icons.arrow_drop_down,
                              size: 20,
                              color: foreground,
                            ),
                          ],
                        ),
                        onPressed: onMove,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              right: 24,
              bottom: 24,
              child: IgnorePointer(
                child: AnimatedScale(
                  scale: done ? 1 : 0,
                  duration: const Duration(milliseconds: 420),
                  curve: done ? Curves.easeOutBack : Curves.easeIn,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: done ? 1 : 0),
                    duration: const Duration(milliseconds: 520),
                    builder: (context, drawn, _) => CustomPaint(
                      size: const Size.square(44),
                      painter: _StampPainter(
                        drawn: drawn,
                        color: background,
                        check: foreground,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// The search page: the field drops in, the demo ticket becomes the
  /// first result, and what does not match what is typed falls away.
  Widget _rows(BuildContext context, Rect ticket, double second) {
    if (second <= 0) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    const word = 'sign';
    final typed =
        word.substring(0, (typing * 1.6 * word.length).floor().clamp(0, 4));
    final gone = _part(typing, 0.55, 1);

    Widget row(String key, String summary) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          child: _Heading(
            ticketKey: key,
            summary: summary,
            match: typed,
            lines: 1,
          ),
        );

    Widget result(double top, double late, double opacity, Widget child) =>
        Positioned(
          left: _asRow.left,
          top: top + late * (1 - second),
          width: _asRow.width,
          height: _asRow.height,
          child: Opacity(
            opacity: (opacity * second).clamp(0.0, 1.0),
            child: CustomPaint(
              painter: _TicketPainter(
                rect: Offset.zero & _asRow.size,
                color: scheme.surfaceContainerHigh,
              ),
              child: child,
            ),
          ),
        );

    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 20,
              right: 20,
              top: 20 - 40 * (1 - second),
              height: 52,
              child: Opacity(
                opacity: second,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: scheme.surfaceContainerHighest,
                    shape: StadiumBorder(
                      side: BorderSide(color: scheme.primary, width: 2),
                    ),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 16),
                      Icon(Icons.search, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 12),
                      Text(typed, style: const TextStyle(fontSize: 16)),
                      Container(width: 2, height: 20, color: scheme.primary),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: ticket.left,
              top: ticket.top,
              width: ticket.width,
              height: ticket.height,
              child: Opacity(
                opacity: _part(second, 0.5, 1),
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topLeft,
                    maxHeight: _asRow.height,
                    minHeight: _asRow.height,
                    child: row(
                      'WEB-142',
                      'Fix the sign-in button on small screens',
                    ),
                  ),
                ),
              ),
            ),
            result(172, 90, 1, row('OPS-31', 'Add a sign-out confirmation')),
            result(
              260 + 24 * gone,
              150,
              1 - gone,
              row('SUP-7', 'Update the pricing page'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({
    required this.ticketKey,
    required this.summary,
    this.match = '',
    this.lines = 2,
  });

  final String ticketKey;
  final String summary;

  /// Shown in the accent colour where it occurs in the summary.
  final String match;
  final int lines;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final at =
        match.isEmpty ? -1 : summary.toLowerCase().indexOf(match.toLowerCase());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Text(
              ticketKey,
              style: TextStyle(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
            ),
            const Spacer(),
            Text(
              'SAMPLE',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w800,
                fontSize: 10,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text.rich(
          TextSpan(
            children: at < 0
                ? [TextSpan(text: summary)]
                : [
                    TextSpan(text: summary.substring(0, at)),
                    TextSpan(
                      text: summary.substring(at, at + match.length),
                      style: TextStyle(color: scheme.primary),
                    ),
                    TextSpan(text: summary.substring(at + match.length)),
                  ],
          ),
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: scheme.onSurface,
            fontWeight: FontWeight.w600,
            fontSize: 15,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}

/// A rounded ticket with a notch bitten out of each side.
class _TicketPainter extends CustomPainter {
  const _TicketPainter({
    required this.rect,
    required this.color,
    this.check = 0,
    this.checkOpacity = 0,
    this.checkColor = Colors.transparent,
  });

  final Rect rect;
  final Color color;

  /// How much of the check mark is drawn.
  final double check;
  final double checkOpacity;
  final Color checkColor;

  @override
  void paint(Canvas canvas, Size size) {
    const notch = 11.5;
    final middle = rect.top + rect.height * 0.42;
    final body = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(16)));
    final bites = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(rect.left, middle), radius: notch),
      )
      ..addOval(
        Rect.fromCircle(center: Offset(rect.right, middle), radius: notch),
      );
    canvas.drawPath(
      Path.combine(PathOperation.difference, body, bites),
      Paint()..color = color,
    );

    if (check <= 0 || checkOpacity <= 0) return;
    Offset at(double x, double y) => Offset(
          rect.left + rect.width * x / 60,
          rect.top + rect.height * y / 76,
        );
    _drawCheck(
      canvas,
      [at(15, 28), at(26, 39), at(46, 18)],
      check,
      checkColor.withValues(alpha: checkOpacity),
      13,
    );
  }

  @override
  bool shouldRepaint(_TicketPainter old) =>
      old.rect != rect ||
      old.color != color ||
      old.check != check ||
      old.checkOpacity != checkOpacity;
}

/// Draws the first [fraction] of a check mark.
void _drawCheck(
  Canvas canvas,
  List<Offset> points,
  double fraction,
  Color color,
  double width,
) {
  final path = Path()..addPolygon(points, false);
  final metric = path.computeMetrics().first;
  canvas.drawPath(
    metric.extractPath(0, metric.length * min(fraction, 1)),
    Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round,
  );
}

/// The front of the icon's pocket.
class _PocketPainter extends CustomPainter {
  const _PocketPainter({required this.color, required this.drop});

  final Color color;
  final double drop;

  @override
  void paint(Canvas canvas, Size size) {
    const tile = OnboardingStage._tile;
    canvas
      ..translate(tile.left, tile.top + drop)
      ..scale(tile.width / 150);
    canvas.drawPath(
      Path()
        ..moveTo(29, 80)
        ..lineTo(48, 80)
        ..cubicTo(55, 80, 60, 95, 75, 95)
        ..cubicTo(90, 95, 95, 80, 102, 80)
        ..lineTo(121, 80)
        ..lineTo(121, 100)
        ..quadraticBezierTo(121, 125, 96, 125)
        ..lineTo(54, 125)
        ..quadraticBezierTo(29, 125, 29, 100)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_PocketPainter old) =>
      old.drop != drop || old.color != color;
}

/// The round "done" stamp.
class _StampPainter extends CustomPainter {
  const _StampPainter({
    required this.drawn,
    required this.color,
    required this.check,
  });

  final double drawn;
  final Color color;
  final Color check;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    canvas.drawCircle(size.center(Offset.zero), s / 2, Paint()..color = color);
    if (drawn <= 0) return;
    _drawCheck(
      canvas,
      [
        Offset(s * 0.28, s * 0.52),
        Offset(s * 0.43, s * 0.67),
        Offset(s * 0.72, s * 0.36),
      ],
      drawn,
      check,
      5,
    );
  }

  @override
  bool shouldRepaint(_StampPainter old) =>
      old.drawn != drawn || old.color != color;
}

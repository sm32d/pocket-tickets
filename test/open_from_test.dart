import 'package:flutter_test/flutter_test.dart';
import 'package:jira_mobile/widgets/open_from.dart';
import 'package:material_ui/material_ui.dart';

Widget _app({bool still = false}) => MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: still),
        child: child!,
      ),
      home: Scaffold(
        body: Center(
          child: Builder(
            builder: (button) => FilledButton(
              onPressed: () {
                OpenOrigin.mark(button);
                Navigator.of(button).push(
                  OpenFromRoute<void>(
                    origin: OpenOrigin.takeRect(),
                    builder: (_) => const Scaffold(body: Text('Opened')),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

final _reveal = find.byWidgetPredicate(
  (widget) => widget is ClipRRect && widget.clipper != null,
);

void main() {
  testWidgets('a screen grows out of what was tapped and shrinks back',
      (tester) async {
    await tester.pumpWidget(_app());
    final button = tester.getRect(find.byType(FilledButton));

    await tester.tap(find.text('Open'));
    await tester.pump();
    await tester.pump(Motion.pageOpen ~/ 2);
    final screen = tester.getRect(find.byType(MaterialApp));
    Rect visible() => tester
        .widget<ClipRRect>(_reveal)
        .clipper!
        .getClip(screen.size)
        .outerRect;
    final halfway = Rect.lerp(button, screen, 0.5)!;
    expect(visible(), rectMoreOrLessEquals(halfway, epsilon: 1));
    expect(tester.getRect(find.byType(FilledButton)), button);
    expect(find.text('Opened'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(find.text('Opened'), findsOneWidget);
    expect(
        button.width, lessThan(tester.getSize(find.byType(MaterialApp)).width));

    Navigator.of(tester.element(find.text('Opened'))).pop();
    await tester.pump();
    await tester.pump(Motion.pageClose ~/ 2);
    expect(visible(), rectMoreOrLessEquals(halfway, epsilon: 1));
    expect(find.text('Opened'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('Opened'), findsNothing);
  });

  testWidgets('with animations off it simply appears', (tester) async {
    await tester.pumpWidget(_app(still: true));
    await tester.tap(find.text('Open'));
    await tester.pump();
    expect(_reveal, findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Opened'), findsOneWidget);
  });

  testWidgets('a dialog opens from the touch and closes again', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showOpenFromDialog<void>(
              context: context,
              builder: (_) => const AlertDialog(title: Text('Sure?')),
            ),
            child: const Text('Ask'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ask'));
    await tester.pumpAndSettle();
    expect(find.text('Sure?'), findsOneWidget);
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(find.text('Sure?'), findsNothing);
  });
}

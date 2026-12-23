import 'dart:math' as math;

import 'package:carson_zyppy/firebase_notifications/incoming_order_swipe_pager.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('applies opposing 3D rotations during the drag', (tester) async {
    var selectedIndex = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: StatefulBuilder(
                builder: (context, setState) => IncomingOrderSwipePager(
                  itemCount: 2,
                  currentIndex: selectedIndex,
                  itemKeyBuilder: (index) => 'order-$index',
                  itemBuilder: (context, index) => SizedBox(
                    height: 140,
                    child: Center(child: Text('Order $index')),
                  ),
                  onIndexChanged: (index) =>
                      setState(() => selectedIndex = index),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(IncomingOrderSwipePager)),
    );
    await gesture.moveBy(const Offset(-160, 0));
    await tester.pump();

    var transforms = _perspectiveTransforms(tester);
    expect(transforms, hasLength(2));
    expect(_rotationY(transforms[0]), closeTo(25 * math.pi / 180, 0.01));
    expect(_rotationY(transforms[1]), closeTo(-25 * math.pi / 180, 0.01));

    await gesture.moveBy(const Offset(-400, 0));
    await tester.pump();
    transforms = _perspectiveTransforms(tester);
    expect(_rotationY(transforms[0]), closeTo(50 * math.pi / 180, 0.01));
    expect(_rotationY(transforms[1]), closeTo(0, 0.01));

    await gesture.up();
    await tester.pumpAndSettle();
    expect(selectedIndex, 1);
  });

  testWidgets('right-to-left swipe selects the next notification', (
    tester,
  ) async {
    var selectedIndex = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: StatefulBuilder(
                builder: (context, setState) => IncomingOrderSwipePager(
                  itemCount: 3,
                  currentIndex: selectedIndex,
                  itemKeyBuilder: (index) => 'order-$index',
                  itemBuilder: (context, index) => SizedBox(
                    height: 140,
                    child: Center(child: Text('Order $index')),
                  ),
                  onIndexChanged: (index) =>
                      setState(() => selectedIndex = index),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.drag(
      find.byType(IncomingOrderSwipePager),
      const Offset(-220, 0),
    );
    await tester.pumpAndSettle();

    expect(selectedIndex, 1);
    expect(find.text('Order 1'), findsOneWidget);
  });

  testWidgets('left-to-right swipe selects the previous notification', (
    tester,
  ) async {
    var selectedIndex = 1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: StatefulBuilder(
                builder: (context, setState) => IncomingOrderSwipePager(
                  itemCount: 3,
                  currentIndex: selectedIndex,
                  itemKeyBuilder: (index) => 'order-$index',
                  itemBuilder: (context, index) => SizedBox(
                    height: 140,
                    child: Center(child: Text('Order $index')),
                  ),
                  onIndexChanged: (index) =>
                      setState(() => selectedIndex = index),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(IncomingOrderSwipePager)),
    );
    await gesture.moveBy(const Offset(80, 0));
    await tester.pump();
    final transforms = _perspectiveTransforms(tester);
    expect(transforms, hasLength(2));
    expect(_rotationY(transforms[0]), lessThan(0));
    expect(_rotationY(transforms[1]), greaterThan(0));

    await gesture.moveBy(const Offset(140, 0));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(selectedIndex, 0);
    expect(find.text('Order 0'), findsOneWidget);
  });
}

List<Transform> _perspectiveTransforms(WidgetTester tester) {
  return tester
      .widgetList<Transform>(
        find.byWidgetPredicate(
          (widget) => widget is Transform && widget.transform.entry(3, 2) > 0,
        ),
      )
      .toList();
}

double _rotationY(Transform transform) {
  return math.atan2(
    transform.transform.entry(0, 2),
    transform.transform.entry(0, 0),
  );
}

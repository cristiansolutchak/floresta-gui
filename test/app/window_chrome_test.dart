import 'package:floresta_gui/app/shell/window_chrome.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late List<String> calls;
  late int pressed;

  setUp(() {
    calls = [];
    pressed = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WindowChrome.channel, (call) async {
          calls.add(call.method);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(WindowChrome.channel, null);
  });

  final mac = TargetPlatformVariant.only(TargetPlatform.macOS);

  Future<void> pumpBar(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: Align(
        alignment: Alignment.topCenter,
        child: TitleBarArea(
          child: Container(
            key: const Key('bar'),
            height: 80,
            color: Colors.white,
            alignment: Alignment.centerRight,
            child: TitleBarControl(
              child: TextButton(
                onPressed: () => pressed++,
                child: const Text('Logs'),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// A mouse click at [ms] milliseconds (events carry their own time).
  Future<void> click(WidgetTester tester, Offset at, int ms) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: at);
    await mouse.down(at, timeStamp: Duration(milliseconds: ms));
    await mouse.up(timeStamp: Duration(milliseconds: ms + 50));
    await mouse.removePointer();
    await tester.pump();
  }

  Offset empty(WidgetTester tester) =>
      tester.getTopLeft(find.byKey(const Key('bar'))) + const Offset(40, 40);

  testWidgets('a double-click on the bar acts like a title bar (macOS)', (
    tester,
  ) async {
    await pumpBar(tester);
    await click(tester, empty(tester), 1000);
    expect(calls, isEmpty, reason: 'one click is not a double-click');
    await click(tester, empty(tester), 1200);
    expect(calls, ['titleBarDoubleClick']);

    // A third click starts over instead of zooming back at once.
    await click(tester, empty(tester), 1400);
    expect(calls, hasLength(1));
  }, variant: mac);

  testWidgets('two slow clicks are not a double-click', (tester) async {
    await pumpBar(tester);
    await click(tester, empty(tester), 1000);
    await click(tester, empty(tester), 1700);
    expect(calls, isEmpty);
  }, variant: mac);

  testWidgets('double-clicking a button in the bar only presses it', (
    tester,
  ) async {
    await pumpBar(tester);
    final logs = tester.getCenter(find.text('Logs'));
    await click(tester, logs, 1000);
    expect(pressed, 1, reason: 'a click on a button is not delayed');
    await click(tester, logs, 1200);
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    expect(pressed, 2);
  }, variant: mac);

  testWidgets('overlapping areas (top strip over the header) zoom once', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => TitleBarStrip(child: child!),
        home: Align(
          alignment: Alignment.topCenter,
          child: TitleBarArea(
            child: Container(
              key: const Key('bar'),
              height: 80,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
    // Inside the 28 px strip and the header at once.
    final top =
        tester.getTopLeft(find.byKey(const Key('bar'))) + const Offset(40, 10);
    await click(tester, top, 5000);
    await click(tester, top, 5200);
    expect(calls, ['titleBarDoubleClick']);

    // Below the strip, the header alone still works.
    final below = top + const Offset(0, 40);
    await click(tester, below, 6000);
    await click(tester, below, 6200);
    expect(calls, hasLength(2));
  }, variant: mac);

  testWidgets(
    'other platforms keep their native title bar',
    (tester) async {
      await pumpBar(tester);
      await click(tester, empty(tester), 1000);
      await click(tester, empty(tester), 1200);
      expect(calls, isEmpty);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.linux,
    }),
  );
}

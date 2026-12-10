import "dart:async";

import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:ente_ui/ocr/text_detection.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:locker/ui/viewer/document_text_selection.dart";

void main() {
  Future<Offset> openDocument(
    WidgetTester tester,
    TransformationController transformation, {
    Size pageSize = const Size.square(400),
    bool scrollable = false,
  }) async {
    addTearDown(transformation.dispose);
    final result = TextDetectionResult(
      imageSize: pageSize,
      blocks: const [
        TextBlock(
          text: "alpha beta",
          confidence: 1,
          points: [
            Offset(100, 190),
            Offset(300, 190),
            Offset(300, 210),
            Offset(100, 210),
          ],
          characters: [],
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ComponentTheme.lightTheme(app: ComponentApp.locker),
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        supportedLocales: const [Locale("en")],
        home: Center(
          child: SizedBox.square(
            dimension: 400,
            child: InteractiveViewer(
              constrained: !scrollable,
              transformationController: transformation,
              child: SizedBox.fromSize(
                size: pageSize,
                child: DocumentTextSelection(
                  transformation: transformation,
                  viewport: const Size.square(400),
                  panFirst: scrollable,
                  recognize: () async => result,
                  child: const ColoredBox(color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return tester.getTopLeft(find.byType(InteractiveViewer));
  }

  testWidgets("long-press over zoomed text copies the selected word", (
    tester,
  ) async {
    final transformation = TransformationController(
      Matrix4.translationValues(-150, -100, 0)..scaleByDouble(2, 2, 1, 1),
    );
    Object? clipboard;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == "Clipboard.setData") clipboard = call.arguments;
      return null;
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    final origin = await openDocument(tester, transformation);
    await tester.longPressAt(origin + const Offset(110, 300));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Copy"));
    await tester.pumpAndSettle();
    expect(clipboard, {"text": "alpha"});
  });

  testWidgets("resizing during recognition waits for a new long press", (
    tester,
  ) async {
    final pending = Completer<TextDetectionResult>();
    final transformation = TransformationController();
    addTearDown(transformation.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(400, 400));
    await tester.pumpWidget(
      MaterialApp(
        theme: ComponentTheme.lightTheme(app: ComponentApp.locker),
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        supportedLocales: const [Locale("en")],
        home: LayoutBuilder(
          builder: (_, constraints) => DocumentTextSelection(
            transformation: transformation,
            viewport: constraints.biggest,
            recognize: () => pending.future,
            child: const ColoredBox(color: Colors.white),
          ),
        ),
      ),
    );
    await tester.longPressAt(const Offset(180, 200));
    await tester.binding.setSurfaceSize(const Size(440, 400));
    await tester.pump();
    pending.complete(
      const TextDetectionResult(
        imageSize: Size.square(400),
        blocks: [
          TextBlock(
            text: "maple",
            confidence: 1,
            points: [
              Offset(130, 180),
              Offset(250, 180),
              Offset(250, 220),
              Offset(130, 220),
            ],
            characters: [],
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text("Copy"), findsNothing);
    await tester.longPressAt(const Offset(200, 200));
    await tester.pumpAndSettle();
    expect(find.text("Copy"), findsOneWidget);
  });

  testWidgets("a swipe over recognized text scrolls the PDF page", (
    tester,
  ) async {
    final transformation = TransformationController();
    final origin = await openDocument(
      tester,
      transformation,
      pageSize: const Size(400, 800),
      scrollable: true,
    );
    final text = origin + const Offset(130, 200);
    await tester.longPressAt(text);
    await tester.pumpAndSettle();
    expect(find.text("Copy"), findsOneWidget);
    await tester.tapAt(origin + const Offset(40, 235));
    await tester.pumpAndSettle();
    expect(find.text("Copy"), findsNothing);

    await tester.dragFrom(text, const Offset(100, -65));
    await tester.pumpAndSettle();
    expect(transformation.value.getTranslation().y, lessThan(0));
    expect(find.text("Copy"), findsNothing);
  });

  testWidgets(
    "selecting near the top exposes Copy and a tap restores the bar",
    (tester) async {
      final transformation = TransformationController();
      addTearDown(transformation.dispose);
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      Object? clipboard;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == "Clipboard.setData") clipboard = call.arguments;
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(SystemChannels.platform, null);
      });
      var showToolbar = true;
      await tester.pumpWidget(
        MaterialApp(
          theme: ComponentTheme.lightTheme(app: ComponentApp.locker),
          localizationsDelegates: StringsLocalizations.localizationsDelegates,
          supportedLocales: const [Locale("en")],
          home: StatefulBuilder(
            builder: (context, setState) => Scaffold(
              extendBodyBehindAppBar: true,
              appBar: showToolbar ? AppBar(title: const Text("Viewer")) : null,
              body: InteractiveViewer(
                transformationController: transformation,
                child: DocumentTextSelection(
                  transformation: transformation,
                  viewport: const Size(800, 600),
                  onLongPressSelection: () =>
                      setState(() => showToolbar = false),
                  onTap: () => setState(() => showToolbar = true),
                  recognize: () async => const TextDetectionResult(
                    imageSize: Size(800, 600),
                    blocks: [
                      TextBlock(
                        text: "alpha beta",
                        confidence: 1,
                        points: [
                          Offset(260, 106),
                          Offset(560, 106),
                          Offset(560, 124),
                          Offset(260, 124),
                        ],
                        characters: [],
                      ),
                    ],
                  ),
                  child: const ColoredBox(color: Colors.white),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text("Viewer"), findsOneWidget);
      await tester.longPressAt(const Offset(300, 115));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Copy"));
      await tester.pumpAndSettle();
      expect(clipboard, {"text": "alpha"});
      expect(find.text("Viewer"), findsNothing);

      await tester.tapAt(const Offset(200, 200));
      await tester.pumpAndSettle();
      expect(find.text("Viewer"), findsOneWidget);
    },
  );
}

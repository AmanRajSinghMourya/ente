import "dart:async";

import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:ente_ui/ocr/text_detection.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:locker/ui/viewer/document_text_selection.dart";

void main() {
  const pageSize = Size(400, 800);
  const word = Offset(130, 200);
  const result = TextDetectionResult(
    imageSize: pageSize,
    blocks: [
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

  Future<TransformationController> openPage(
    WidgetTester tester,
    Future<TextDetectionResult> recognition,
  ) async {
    final transformation = TransformationController();
    addTearDown(transformation.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size.square(400));
    await tester.pumpWidget(
      MaterialApp(
        theme: ComponentTheme.lightTheme(app: ComponentApp.locker),
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        home: LayoutBuilder(
          builder: (_, constraints) => InteractiveViewer(
            transformationController: transformation,
            constrained: false,
            child: SizedBox.fromSize(
              size: pageSize,
              child: DocumentTextSelection(
                transformation: transformation,
                viewport: constraints.biggest,
                panFirst: true,
                recognize: () => recognition,
                child: const ColoredBox(color: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
    return transformation;
  }

  testWidgets("long-press copies one word and a swipe scrolls the PDF", (
    tester,
  ) async {
    Object? clipboard;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == "Clipboard.setData") clipboard = call.arguments;
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final view = await openPage(tester, Future.value(result));
    await tester.longPressAt(word);
    await tester.pumpAndSettle();
    await tester.tap(find.text("Copy"));
    await tester.pumpAndSettle();
    expect(clipboard, {"text": "alpha"});
    await tester.dragFrom(word, const Offset(0, -65));
    await tester.pumpAndSettle();
    expect(view.value.getTranslation().y, lessThan(0));
    expect(find.text("Copy"), findsNothing);

    view.value = Matrix4.translationValues(-160, -320, 0)
      ..scaleByDouble(2, 2, 1, 1);
    await tester.pumpAndSettle();
    await tester.longPressAt(const Offset(350, 80));
    await tester.pumpAndSettle();
    await tester.tap(find.text("Copy"));
    await tester.pumpAndSettle();
    expect(clipboard, {"text": "beta"});
  });

  testWidgets("resizing during recognition waits for a new long press", (
    tester,
  ) async {
    final pending = Completer<TextDetectionResult>();
    await openPage(tester, pending.future);
    await tester.longPressAt(word);
    await tester.binding.setSurfaceSize(const Size(440, 400));
    await tester.pump();
    pending.complete(result);
    await tester.pumpAndSettle();
    expect(find.text("Copy"), findsNothing);
    await tester.longPressAt(word);
    await tester.pumpAndSettle();
    expect(find.text("Copy"), findsOneWidget);
  });
}

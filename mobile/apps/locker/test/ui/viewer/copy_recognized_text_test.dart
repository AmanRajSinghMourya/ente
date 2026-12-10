import "dart:async";

import "package:ente_components/ente_components.dart";
import "package:ente_strings/ente_strings.dart";
import "package:ente_ui/ocr/text_detection.dart";
import "package:flutter/material.dart";
import "package:flutter/services.dart";
import "package:flutter_test/flutter_test.dart";
import "package:locker/ui/viewer/copy_recognized_text.dart";

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  MethodCall? clipboardWrite;
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() {
    clipboardWrite = null;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == "Clipboard.setData") clipboardWrite = call;
      return null;
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> openViewer(
    WidgetTester tester,
    Future<TextDetectionResult> Function() recognize,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ComponentTheme.lightTheme(app: ComponentApp.locker),
        localizationsDelegates: StringsLocalizations.localizationsDelegates,
        supportedLocales: const [Locale("en")],
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (context) => Scaffold(
                    body: TextButton(
                      onPressed: () => copyRecognizedText(context, recognize),
                      child: const Text("Copy page text"),
                    ),
                  ),
                ),
              ),
              child: const Text("Open document"),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text("Open document"));
    await tester.pumpAndSettle();
  }

  TextBlock block(String text, double left, double top) => TextBlock(
    text: text,
    confidence: 1,
    points: [Offset(left, top), Offset(left + 60, top + 10)],
    characters: const [],
  );

  final twoColumns = TextDetectionResult(
    imageSize: const Size(300, 300),
    blocks: [
      block("Left one", 20, 20),
      block("Right one", 180, 20),
      block("Left two", 20, 40),
      block("Right two", 180, 40),
    ],
  );

  testWidgets("copies both columns in reading order", (tester) async {
    await openViewer(tester, () async => twoColumns);
    await tester.tap(find.text("Copy page text"));
    await tester.pumpAndSettle();
    expect(clipboardWrite?.arguments, {
      "text": "Left one\nLeft two\nRight one\nRight two",
    });
  });

  testWidgets("Back dismisses recognition without copying later", (
    tester,
  ) async {
    final recognition = Completer<TextDetectionResult>();
    await openViewer(tester, () => recognition.future);
    await tester.tap(find.text("Copy page text"));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text("Recognizing text…"), findsOneWidget);

    await tester.binding.handlePopRoute();
    recognition.complete(twoColumns);
    await tester.pumpAndSettle();
    expect(find.text("Recognizing text…"), findsNothing);
    expect(clipboardWrite, isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text("Open document"), findsOneWidget);
  });
}

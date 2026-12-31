import 'package:flutter_test/flutter_test.dart';
import 'package:stylz_sense/src/material.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support.dart';

const layouts = [
  (Size(390, 844), 1.0),
  (Size(320, 568), 1.0),
  (Size(320, 568), 2.0),
  (Size(844, 390), 1.0),
  (Size(844, 390), 2.0),
  (Size(820, 1180), 1.0),
];

/// Gives the photos in [answers] one at a time. An exception is thrown, and null is the shopper backing out.
class ScriptedPicker implements StylzPhotoPicker {
  ScriptedPicker(this.answers);

  final List<Object?> answers;
  final List<StylzPhotoSource> asked = [];

  @override
  Future<StylzPhoto?> pick(StylzPhotoSource source, StylzPhotoUse use) async {
    asked.add(source);
    final answer = answers.isEmpty ? 'photo' : answers.removeAt(0);
    if (answer == null) return null;
    if (answer is Exception || answer is Error) throw answer;
    return StylzDemoPhotoPicker().pick(source, use);
  }
}

extension Screens on WidgetTester {
  Future<void> openFrom(
    StylzSense sense,
    void Function(BuildContext context) open, {
    double textScale = 1,
  }) async {
    await pumpHost(
      sense,
      Builder(
        builder: (context) =>
            TextButton(onPressed: () => open(context), child: const Text('Partner page')),
      ),
      textScale: textScale,
    );
    await tapText('Partner page');
  }

  Future<void> tapOnce(String text) async {
    await ensureVisible(find.text(text));
    await pump();
    await tap(find.text(text));
    await pump();
  }

  Future<void> tapTooltip(String tooltip) async {
    await ensureVisible(find.byTooltip(tooltip));
    await pump();
    await tap(find.byTooltip(tooltip));
    await pumpAndSettle();
  }

  Future<void> tapBack() async {
    await tap(find.byType(BackButton));
    await pumpAndSettle();
  }

  void useSize(Size size) {
    view.physicalSize = size;
    view.devicePixelRatio = 1;
    addTearDown(view.reset);
  }

  Future<void> expectAccessible() async {
    expect(takeException(), isNull);
    await expectLater(this, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(this, meetsGuideline(androidTapTargetGuideline));
  }
}

final Finder partnerPage = find.text('Partner page');

Finder button(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
    );

bool isEnabled(WidgetTester tester, String label) =>
    tester.widget<ButtonStyleButton>(button(label)).enabled;

void expectAnnounced(String text) => expect(
      find.ancestor(
        of: find.text(text),
        matching: find.byWidgetPredicate(
          (widget) => widget is Semantics && (widget.properties.liveRegion ?? false),
        ),
      ),
      findsOneWidget,
    );

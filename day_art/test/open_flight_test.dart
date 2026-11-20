// Gallery → viewer flight (lib/ui/open_flight.dart): the thumbnail's copy
// starts on the thumbnail, ends on the viewer's fit rect, and the viewer's
// own artwork is hidden only while the copy is in the air.

import 'package:day_art/data/models.dart';
import 'package:day_art/ui/intro.dart';
import 'package:day_art/ui/open_flight.dart';
import 'package:day_art/ui/viewer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/harness.dart';

final _art = Artwork(
  id: 'sample:01',
  sourceKind: SourceKind.bundledSample,
  title: '印象·日出',
  assets: const {
    AssetVariant.read: ArtAsset(
        variant: AssetVariant.read, path: 'bundle:assets/samples/monet.jpg', width: 600, height: 465),
  },
  createdAt: DateTime(2026),
);

void main() {
  testWidgets('thumbnail grows into the viewer fit rect', (tester) async {
    final s = await testState();
    var opened = false;
    const thumbRect = Rect.fromLTWH(100, 120, 120, 93);
    final thumbKey = GlobalKey();
    await pumpScoped(
      tester,
      s,
      StatefulBuilder(
        builder: (context, setState) => opened
            ? ViewerPage(artwork: _art)
            : Stack(children: [
                Positioned.fromRect(
                  rect: thumbRect,
                  child: GestureDetector(
                    onTap: () => OpenFlight.run(thumbKey.currentContext!, _art, () => setState(() => opened = true)),
                    child: ColoredBox(key: thumbKey, color: const Color(0xFF888888)),
                  ),
                ),
              ]),
      ),
    );

    await tester.tap(find.byKey(thumbKey));
    await tester.pump();
    expect(IntroStage.hideViewerArt.value, isTrue);

    Rect copy() => tester.getRect(find.byKey(OpenFlight.copyKey));
    void near(Rect a, Rect b, [double epsilon = 0.01]) {
      for (final (x, y) in [(a.left, b.left), (a.top, b.top), (a.right, b.right), (a.bottom, b.bottom)]) {
        expect(x, moreOrLessEquals(y, epsilon: epsilon));
      }
    }

    near(copy(), thumbRect);

    final target = ViewerCommands.fitRectGlobal()!;
    await tester.pump(OpenFlight.duration ~/ 2);
    final mid = copy();
    expect(mid.width, greaterThan(thumbRect.width));
    expect(mid.width, lessThan(target.width));

    await tester.pump(OpenFlight.duration ~/ 2 - const Duration(milliseconds: 20));
    near(copy(), target, 1); // the curve has all but landed
    await tester.pump(const Duration(milliseconds: 40));
    expect(IntroStage.hideViewerArt.value, isFalse);
    await tester.pumpAndSettle();
    expect(find.byKey(OpenFlight.copyKey), findsNothing);
  });
}

// Info pane: collapsed on first launch, remembers the last manual choice
// (intro plan §6, D7, D12).

import 'package:day_art/ui/pane_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<SharedPreferences> prefsWith(Map<String, Object> values) async {
    SharedPreferences.setMockInitialValues(values);
    return SharedPreferences.getInstance();
  }

  PaneLayoutController at(SharedPreferences prefs, double width) =>
      PaneLayoutController(prefs)..updateWidth(width);

  test('first launch on the wide band: info collapsed, sidebar expanded', () async {
    final prefs = await prefsWith({});
    final c = at(prefs, 1280);
    expect(c.band, PaneBand.wide);
    expect(c.infoExpanded, isFalse);
    expect(c.sidebarExpanded, isTrue);
    expect(prefs.containsKey(PaneLayoutController.infoKey), isFalse);
  });

  test('first launch is collapsed in every band', () async {
    for (final w in [1280.0, 1000.0, 760.0]) {
      final c = at(await prefsWith({}), w);
      expect(c.infoExpanded, isFalse, reason: 'width $w');
    }
  });

  test('manual toggle is written and restored by the next launch', () async {
    final prefs = await prefsWith({});
    final c = at(prefs, 1280)..toggleInfo();
    expect(c.infoExpanded, isTrue);
    expect(prefs.getBool(PaneLayoutController.infoKey), isTrue);

    final next = at(prefs, 1280);
    expect(next.infoExpanded, isTrue);

    next.toggleInfo();
    expect(prefs.getBool(PaneLayoutController.infoKey), isFalse);
    expect(at(prefs, 1280).infoExpanded, isFalse);
  });

  test('medium band launch with a stored true stays collapsed; widening expands', () async {
    final prefs = await prefsWith({PaneLayoutController.infoKey: true});
    final c = at(prefs, 1000);
    expect(c.band, PaneBand.medium);
    expect(c.infoOverlay, isTrue);
    expect(c.infoExpanded, isFalse);

    c.updateWidth(1280);
    expect(c.band, PaneBand.wide);
    expect(c.infoExpanded, isTrue);
  });

  test('narrow band launch with a stored true stays collapsed', () async {
    final c = at(await prefsWith({PaneLayoutController.infoKey: true}), 760);
    expect(c.band, PaneBand.narrow);
    expect(c.infoExpanded, isFalse);
  });

  test('narrowing collapses the pane without writing the choice', () async {
    final prefs = await prefsWith({PaneLayoutController.infoKey: true});
    final c = at(prefs, 1280);
    expect(c.infoExpanded, isTrue);
    c.updateWidth(1000);
    expect(c.infoExpanded, isFalse);
    expect(prefs.getBool(PaneLayoutController.infoKey), isTrue);
    c.updateWidth(1280);
    expect(c.infoExpanded, isTrue);
  });

  test('opening the overlay on the medium band writes the choice', () async {
    final prefs = await prefsWith({});
    final c = at(prefs, 1000)..toggleInfo();
    expect(c.infoExpanded, isTrue);
    expect(prefs.getBool(PaneLayoutController.infoKey), isTrue);
    // Narrowing further closes the overlay; widening to wide shows it inline.
    c.updateWidth(760);
    expect(c.infoExpanded, isFalse);
    c.updateWidth(1280);
    expect(c.infoExpanded, isTrue);
  });

  test('closing the overlay through the scrim writes false', () async {
    final prefs = await prefsWith({});
    final c = at(prefs, 1000)..toggleInfo();
    c.collapseOverlays();
    expect(c.infoExpanded, isFalse);
    expect(prefs.getBool(PaneLayoutController.infoKey), isFalse);
  });

  test('old per-band info keys are deleted; sidebar keys stay', () async {
    final prefs = await prefsWith({
      'pane_wide_info': true,
      'pane_medium_info': true,
      'pane_narrow_info': false,
      'pane_wide_sidebar': false,
      'pane_narrow_sidebar': true,
    });
    final c = at(prefs, 1280);
    for (final k in ['pane_wide_info', 'pane_medium_info', 'pane_narrow_info']) {
      expect(prefs.containsKey(k), isFalse, reason: k);
    }
    expect(c.infoExpanded, isFalse, reason: 'old pane_wide_info is not read');
    expect(prefs.getBool('pane_wide_sidebar'), isFalse);
    expect(prefs.getBool('pane_narrow_sidebar'), isTrue);
    expect(c.sidebarExpanded, isFalse);
  });

  test('fullscreen toggles are not written', () async {
    final prefs = await prefsWith({PaneLayoutController.infoKey: false});
    final c = at(prefs, 1280)..setFullScreen(true);
    expect(c.band, PaneBand.fullScreen);
    expect(c.infoExpanded, isFalse);
    c.toggleInfo();
    expect(c.infoExpanded, isTrue);
    expect(prefs.getBool(PaneLayoutController.infoKey), isFalse);

    c.setFullScreen(false);
    c.updateWidth(1280);
    expect(c.infoExpanded, isFalse);
  });

  test('sidebar keeps its per-band memory', () async {
    final prefs = await prefsWith({});
    final c = at(prefs, 1280)..toggleSidebar();
    expect(prefs.getBool('pane_wide_sidebar'), isFalse);
    expect(prefs.containsKey(PaneLayoutController.infoKey), isFalse);
    c.updateWidth(760);
    expect(c.sidebarExpanded, isFalse);
  });
}

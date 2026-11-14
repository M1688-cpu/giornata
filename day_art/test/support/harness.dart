// Widget-test harness for settings and sidebar tests: an AppState backed by
// mock SharedPreferences and no database (content tables stay empty).

import 'package:day_art/data/app_state.dart';
import 'package:day_art/data/database.dart';
import 'package:day_art/theme/tokens.dart';
import 'package:day_art/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

/// Any query fails loudly: these tests must not reach the database.
class _NoDatabase implements Database {
  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('database used in a widget test: ${invocation.memberName}');
}

Future<AppState> testState([Map<String, Object> prefs = const {}, DateTime? now]) async {
  SharedPreferences.setMockInitialValues(prefs);
  final p = await SharedPreferences.getInstance();
  return AppState.forTest(DayArtDatabase.wrap(_NoDatabase()), p,
      now: now == null ? null : () => now);
}

/// Pumps [child] inside the app theme and [AppScope] at a [size] surface.
Future<void> pumpScoped(WidgetTester tester, AppState state, Widget child,
    {Size size = const Size(1280, 800)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(AppScope(
    state: state,
    child: ListenableBuilder(
      listenable: state,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildTheme(state.palette),
        home: Material(type: MaterialType.transparency, child: child),
      ),
    ),
  ));
  await tester.pump();
}

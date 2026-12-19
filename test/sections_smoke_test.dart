// Renders every menu section against real API answers saved from a server.
//
// Optional: runs only when SHAPES_DIR points at a folder of saved answers,
// one file per page, named after the path (members.json, accounting__journal.json)
// and holding {"shape": <the JSON the server returned>}. Without it the test
// is skipped, so no church data has to live in the repository.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_sadaka_desktop/app_state.dart';
import 'package:smart_sadaka_desktop/sections/registry.dart';
import 'package:smart_sadaka_desktop/services/settings_store.dart';
import 'package:smart_sadaka_desktop/ui/widgets.dart';

const base = 'https://church.example';

void main() {
  final dir = Platform.environment['SHAPES_DIR'];
  final skip = dir == null || !Directory(dir).existsSync();

  http.Response answer(http.BaseRequest req) {
    final path = req.url.path.replaceFirst('/api/v1/', '').replaceAll('/', '__');
    final file = File('$dir/$path.json');
    if (!file.existsSync()) return http.Response(jsonEncode({'view': 'none', 'data': {}}), 200);
    final saved = jsonDecode(file.readAsStringSync()) as Map;
    return http.Response(jsonEncode(saved['shape']), 200, headers: {'content-type': 'application/json'});
  }

  final permissions = <String>{
    'can_rollback_receipt', 'accounting.manage', 'accounting.settings', 'admin.management',
    for (final g in menu) ...?g.permissions,
    for (final g in menu)
      for (final s in g.sections)
        if (s.permission != null) s.permission!,
  };

  for (final group in menu) {
    for (final section in group.sections) {
      testWidgets('${group.label} > ${section.label} renders', (tester) async {
        tester.view.physicalSize = const Size(1366, 820);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        // connectivity_plus has no platform side in tests.
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            const MethodChannel('dev.fluttercommunity.plus/connectivity'), (_) async => ['wifi']);
        tester.binding.defaultBinaryMessenger.setMockStreamHandler(
            const EventChannel('dev.fluttercommunity.plus/connectivity_status'), MockStreamHandler.inline(onListen: (_, _) {}));

        SharedPreferences.setMockInitialValues({});
        final store = await SettingsStore.open();
        await store.setBaseUrl(base);
        await store.setToken('t');
        await store.setProfileJson({
          'user': {'id': 1, 'name': 'Test'},
          'is_super_admin': true,
          'roles': ['ADMIN'],
          'permissions': permissions.toList(),
          'church': {'church_name': 'Test church'},
        });
        final state = AppState(store: store, baseUrl: base, client: MockClient((req) async => answer(req)));

        await tester.pumpWidget(MaterialApp(
          home: AppScope(state: state, child: Scaffold(body: Builder(builder: section.builder))),
        ));
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(tester.takeException(), isNull);
        expect(find.byType(ErrorView), findsNothing, reason: 'the page answer could not be shown');

        await tester.pumpWidget(const SizedBox());
        state.dispose();
        await tester.pump(const Duration(seconds: 1));
      }, skip: skip);
    }
  }
}

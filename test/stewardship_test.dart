// Stewardship section: member search, new member pre-fill, the Zaka & Sadaka
// split and the verified contributions totals. Made-up data only.
//
// Set SHOTS_DIR to also save PNG screenshots of the screens (for design checks).
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_sadaka_desktop/app_state.dart';
import 'package:smart_sadaka_desktop/screens/contribution_screen.dart';
import 'package:smart_sadaka_desktop/services/settings_store.dart';
import 'package:smart_sadaka_desktop/ui/theme.dart';

const base = 'https://church.example';

final bootstrap = {
  'user': {'id': 1, 'name': 'Test'},
  'church_name': 'Test church',
  'contribution_types': [
    {'id': 1, 'contribution_name': 'Zaka'},
    {'id': 2, 'contribution_name': 'Sadaka'},
    {'id': 3, 'contribution_name': 'Ujenzi'},
    {'id': 4, 'contribution_name': 'Shukrani'},
  ],
  'payment_accounts': [
    {'id': 7, 'type': 'mobile', 'provider': 'M-Pesa', 'holder_name': 'Test Church', 'account_number': '123456'},
  ],
  'currencies': [
    {'code': 'USD', 'name': 'US Dollar'},
  ],
  'members': [
    {'id': 10, 'full_name': 'Asha Juma', 'phone_number': '0712345678'},
    {'id': 11, 'full_name': 'Baraka Mwita', 'phone_number': '0754000111'},
  ],
  'fetched_at': '2026-12-19T08:00:00+03:00',
};

final stewardshipPage = {
  'view': 'stewardship.index',
  'data': {
    'from': '2026-11-19',
    'to': '2026-12-19',
    'contributionTypes': [
      {'id': 1, 'contribution_name': 'Zaka', 'church_percentage': 0, 'conference_percentage': 100},
      {'id': 2, 'contribution_name': 'Sadaka', 'church_percentage': 50, 'conference_percentage': 50},
    ],
    'stewardships': [
      {
        'id': 2100,
        'member': {'full_name': 'Asha Juma'},
        'transactions': [
          {'contribution_type_id': 1, 'amount': '10000.00'},
          {'contribution_type_id': 2, 'amount': '4000.00'},
        ],
      },
      {
        'id': 2101,
        'member': {'full_name': 'Baraka Mwita'},
        'transactions': [
          {'contribution_type_id': 2, 'amount': '6000.00'},
        ],
      },
    ],
  },
};

void main() {
  final shotsDir = Platform.environment['SHOTS_DIR'];
  final shotKey = GlobalKey();

  setUpAll(() async {
    if (shotsDir == null) return;
    // Real fonts, so screenshots look like the app.
    Future<void> load(String family, List<String> files) async {
      final loader = FontLoader(family);
      for (final f in files) {
        loader.addFont(File(f).readAsBytes().then((b) => ByteData.view(b.buffer)));
      }
      await loader.load();
    }

    await load('Inter', [for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) 'assets/fonts/Inter-$w.ttf']);
    await load('CormorantGaramond', ['assets/fonts/CormorantGaramond-SemiBold.ttf', 'assets/fonts/CormorantGaramond-Bold.ttf']);
    final root = Platform.environment['FLUTTER_ROOT'];
    if (root != null) await load('MaterialIcons', ['$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  });

  Future<void> shot(WidgetTester tester, String name) async {
    if (shotsDir == null) return;
    await tester.runAsync(() async {
      final boundary = shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$shotsDir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  Future<AppState> open(WidgetTester tester, {int tab = 0}) async {
    tester.view.physicalSize = const Size(1366, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'), (_) async => ['none']);
    tester.binding.defaultBinaryMessenger.setMockStreamHandler(
        const EventChannel('dev.fluttercommunity.plus/connectivity_status'), MockStreamHandler.inline(onListen: (_, _) {}));

    SharedPreferences.setMockInitialValues({});
    final store = await SettingsStore.open();
    await store.setBaseUrl(base);
    await store.setToken('t');
    await store.setProfileJson({
      'user': {'id': 1, 'name': 'Test'},
      'roles': ['ADMIN'],
      'permissions': ['finances.stewardship', 'can_export_contribution'],
      'church': {'church_name': 'Test church'},
    });
    await store.setBootstrap(bootstrap);
    final state = AppState(
      store: store,
      baseUrl: base,
      client: MockClient((req) async => req.url.path.endsWith('/stewardship')
          ? http.Response(jsonEncode(stewardshipPage), 200, headers: {'content-type': 'application/json'})
          : http.Response('{}', 200, headers: {'content-type': 'application/json'})),
    );

    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: RepaintBoundary(
        key: shotKey,
        child: AppScope(state: state, child: const Scaffold(backgroundColor: Brand.canvas, body: StewardshipSection())),
      ),
    ));
    await tester.pump();
    if (tab == 1) {
      await tester.tap(find.text('View contributions'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      state.dispose();
      await tester.pump(const Duration(seconds: 1));
    });
    return state;
  }

  Finder searchBox() => find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Search member by name or phone');

  testWidgets('an unknown name opens the new member card, pre-filled', (tester) async {
    await open(tester);
    await tester.enterText(searchBox(), 'Neema Paulo');
    await tester.pump();

    expect(find.textContaining('No member found for "Neema Paulo"'), findsOneWidget);
    final name = tester.widget<TextField>(find.descendant(
        of: find.ancestor(of: find.text('FULL NAME *'), matching: find.byType(Column)).first, matching: find.byType(TextField)));
    expect(name.controller!.text, 'Neema Paulo');
    await shot(tester, 'stewardship-new-member');

    await tester.tap(find.text('Confirm'));
    await tester.pump();
    expect(find.text('New member'), findsOneWidget);
    expect(find.textContaining('Neema Paulo  •  No phone'), findsOneWidget);
  });

  testWidgets('an unknown phone number goes in the phone box', (tester) async {
    await open(tester);
    await tester.enterText(searchBox(), '0799 000 222');
    await tester.pump();

    final phone = tester.widget<TextField>(find.descendant(
        of: find.ancestor(of: find.text('PHONE NUMBER'), matching: find.byType(Column)).first, matching: find.byType(TextField)));
    expect(phone.controller!.text, '0799000222');
  });

  testWidgets('a partial name lists members and offers to add it as new', (tester) async {
    await open(tester);
    await tester.enterText(searchBox(), 'Ash');
    await tester.pump();

    expect(find.text('Asha Juma'), findsOneWidget);
    expect(find.text('Add "Ash" as a new member'), findsOneWidget);
    expect(find.textContaining('No member found'), findsNothing);
    await shot(tester, 'stewardship-search');

    await tester.tap(find.text('Asha Juma'));
    await tester.pump();
    expect(find.textContaining('Asha Juma  •  0712345678'), findsOneWidget);
  });

  testWidgets('Zaka & Sadaka splits 50/50 and totals', (tester) async {
    await open(tester);
    final combined = find.byWidgetPredicate((w) => w is TextField && w.decoration?.hintText == 'Total for both');
    await tester.enterText(combined, '20000');
    await tester.pump();
    expect(find.text('TZS 20,000'), findsOneWidget); // running total
    expect(find.text('TZS 10,000'), findsNWidgets(2)); // under Zaka and Sadaka
    await shot(tester, 'stewardship-create');
  });

  testWidgets('verified contributions show church, conference and totals', (tester) async {
    await open(tester, tab: 1);
    expect(find.text('TSh 5,000'), findsOneWidget); // church: half of Sadaka 10,000
    expect(find.text('TSh 15,000'), findsOneWidget); // conference: Zaka 10,000 + 5,000
    expect(find.text('Total amount: TSh 20,000'), findsOneWidget);
    expect(find.text('SADAKA'), findsOneWidget); // one column per type
    await shot(tester, 'stewardship-view');
  });
}

import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'screens/login_screen.dart';
import 'screens/setup_screen.dart';
import 'screens/shell.dart';
import 'services/settings_store.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await SettingsStore.open();
  runApp(SmartSadakaApp(store: store));
}

class SmartSadakaApp extends StatefulWidget {
  const SmartSadakaApp({super.key, required this.store});
  final SettingsStore store;

  @override
  State<SmartSadakaApp> createState() => _SmartSadakaAppState();
}

class _SmartSadakaAppState extends State<SmartSadakaApp> {
  AppState? _state;
  bool _changingSite = false;

  @override
  void initState() {
    super.initState();
    _open(widget.store.baseUrl);
  }

  void _open(String? baseUrl) {
    _state?.dispose();
    _state = baseUrl == null ? null : AppState(store: widget.store, baseUrl: baseUrl);
    // Permissions may have changed on the website since last time.
    _state?.refreshProfile();
  }

  Future<void> _setBaseUrl(String url) async {
    await widget.store.setBaseUrl(url);
    setState(() {
      _changingSite = false;
      _open(url);
    });
  }

  @override
  void dispose() {
    _state?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;
    return MaterialApp(
      title: 'Smart Sadaka',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // Above the navigator, so dialogs and side panels can use it too.
      builder: (context, child) => state == null ? child! : AppScope(key: ObjectKey(state), state: state, child: child!),
      home: state == null || _changingSite
          ? SetupScreen(
              onSaved: _setBaseUrl,
              initial: widget.store.baseUrl,
              onCancel: state == null ? null : () => setState(() => _changingSite = false),
            )
          : ListenableBuilder(
              listenable: state,
              builder: (context, _) => state.isLoggedIn
                  ? Shell(onChangeSite: () => setState(() => _changingSite = true))
                  : LoginScreen(onChangeSite: () => setState(() => _changingSite = true)),
            ),
    );
  }
}

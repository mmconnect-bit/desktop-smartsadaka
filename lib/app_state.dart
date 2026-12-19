import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api/api_client.dart';
import 'services/connectivity_service.dart';
import 'services/offline_queue.dart';
import 'services/print_service.dart';
import 'services/settings_store.dart';

/// Who is logged in and what they may do (GET /api/v1/auth/me).
class Profile {
  Profile(this.json);
  final Map<String, dynamic> json;

  Map<String, dynamic> get user => Map<String, dynamic>.from(json['user'] as Map? ?? {});
  String get name => '${user['name'] ?? ''}';
  int? get userId => (user['id'] as num?)?.toInt();
  bool get isSuperAdmin => json['is_super_admin'] == true;
  Set<String> get permissions => {for (final p in (json['permissions'] as List? ?? const [])) '$p'};
  List<String> get roles => [for (final r in (json['roles'] as List? ?? const [])) '$r'];
  Map<String, dynamic> get church => Map<String, dynamic>.from(json['church'] as Map? ?? {});
  String get churchName => '${church['church_name'] ?? 'Smart Sadaka'}';

  /// Same check as the website (User::hasPermission).
  bool can(String permission) => permissions.contains(permission);
  bool canAny(Iterable<String> list) => list.any(can);

  /// Church feature switches (purchases_enabled, whatsapp_enabled...). On by default, like the website.
  bool feature(String key) {
    final v = church[key];
    return v == null || v == true || v == 1 || v == '1';
  }
}

/// Everything the screens share.
class AppState extends ChangeNotifier {
  AppState({required this.store, required this.baseUrl, http.Client? client}) : api = ApiClient(baseUrl, client: client) {
    api.token = store.token;
    api.onUnauthorized = _onUnauthorized;
    final cached = store.profileJson;
    if (cached != null && api.token != null) profile = Profile(cached);
    connectivity = ConnectivityService(baseUrl)..start();
    queue = OfflineQueue(store, baseUrl);
    printer = PrintService(api);
    sync = SyncCoordinator(queue: queue, api: api, online: connectivity.online, loggedIn: () => isLoggedIn);
    sync.start();
    connectivity.online.addListener(_onOnline);
  }

  final SettingsStore store;
  final String baseUrl;
  final ApiClient api;
  late final ConnectivityService connectivity;
  late final OfflineQueue queue;
  late final PrintService printer;
  late final SyncCoordinator sync;

  Profile? profile;
  bool get isLoggedIn => api.token != null && profile != null;
  ValueListenable<bool> get online => connectivity.online;

  /// Set when the server rejected the saved login.
  String? loginMessage;

  /// Called after a successful OTP check.
  Future<void> signedIn(String token, Map<String, dynamic> me) async {
    api.token = token;
    await store.setToken(token);
    await _setProfile(me);
    loginMessage = null;
    notifyListeners();
    unawaited(refreshOfflineData());
    unawaited(sync.trigger());
  }

  /// Refreshes the profile (permissions may have changed on the website).
  Future<void> refreshProfile() async {
    if (api.token == null) return;
    try {
      final me = await api.getJson('/api/v1/auth/me');
      await _setProfile(Map<String, dynamic>.from(me as Map));
      notifyListeners();
      unawaited(refreshOfflineData());
    } on ApiException catch (e) {
      if (!e.isOffline && !e.isUnauthorized) debugPrint('Profile refresh failed: $e');
    }
  }

  /// Members, contribution types, accounts and currencies, kept for offline use.
  Future<void> refreshOfflineData() async {
    if (!isLoggedIn) return;
    try {
      final data = await api.getJson('/desktop/bootstrap');
      if (data is Map) await store.setBootstrap(Map<String, dynamic>.from(data));
    } catch (_) {}
  }

  Future<void> _setProfile(Map<String, dynamic> me) async {
    profile = Profile(me);
    await store.setProfileJson(me);
  }

  Future<void> logout() async {
    try {
      if (api.token != null) await api.submit('/api/v1/auth/logout');
    } catch (_) {}
    await _clearLogin();
  }

  Future<void> _clearLogin() async {
    api.token = null;
    profile = null;
    await store.setToken(null);
    await store.setProfileJson(null);
    notifyListeners();
  }

  void _onUnauthorized() {
    if (api.token == null) return;
    loginMessage = 'Your login has expired. Please log in again.';
    unawaited(_clearLogin());
  }

  void _onOnline() {
    if (online.value) unawaited(refreshProfile());
  }

  @override
  void dispose() {
    connectivity.online.removeListener(_onOnline);
    sync.dispose();
    connectivity.dispose();
    queue.dispose();
    api.close();
    super.dispose();
  }
}

/// Gives every screen access to the [AppState].
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Without listening to changes (for callbacks).
  static AppState read(BuildContext context) =>
      (context.getElementForInheritedWidgetOfExactType<AppScope>()!.widget as AppScope).notifier!;
}

String prettyJson(Object? o) => const JsonEncoder.withIndent('  ').convert(o);

import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../printing/printer_config.dart';

/// Everything the app keeps on this PC, in SharedPreferences.
class SettingsStore {
  SettingsStore(this._prefs);

  final SharedPreferences _prefs;

  static Future<SettingsStore> open() async => SettingsStore(await SharedPreferences.getInstance());

  static const _baseUrlKey = 'base_url';
  static const _printerKey = 'printer_config';
  static const _bootstrapKey = 'bootstrap_cache';
  static const _queueKey = 'offline_queue';

  String? get baseUrl => _prefs.getString(_baseUrlKey);

  Future<void> setBaseUrl(String url) => _prefs.setString(_baseUrlKey, url);

  PrinterConfig get printer {
    final raw = _prefs.getString(_printerKey);
    if (raw == null) return const PrinterConfig();
    try {
      return PrinterConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const PrinterConfig();
    }
  }

  Future<void> setPrinter(PrinterConfig config) => _prefs.setString(_printerKey, jsonEncode(config.toJson()));

  /// Lists (members, contribution types, accounts, currencies) from the last
  /// time the app was online, for recording contributions offline.
  Map<String, dynamic>? get bootstrap {
    final raw = _prefs.getString(_bootstrapKey);
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      // Lists belong to one church site: ignore them after a URL change.
      return data['_base_url'] == baseUrl ? data : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> setBootstrap(Map<String, dynamic> data) =>
      _prefs.setString(_bootstrapKey, jsonEncode({...data, '_base_url': baseUrl}));

  String? get queueJson => _prefs.getString(_queueKey);

  Future<void> setQueueJson(String json) => _prefs.setString(_queueKey, json);

  // The login belongs to one church site, so it is kept per base URL.
  String get _tokenKey => 'api_token|$baseUrl';
  String get _profileKey => 'profile|$baseUrl';

  /// API token from the desktop login (Laravel Sanctum).
  String? get token => _prefs.getString(_tokenKey);

  Future<void> setToken(String? token) =>
      token == null ? _prefs.remove(_tokenKey) : _prefs.setString(_tokenKey, token);

  /// Last known user, permissions and church settings, so the app can open offline.
  Map<String, dynamic>? get profileJson {
    final raw = _prefs.getString(_profileKey);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> setProfileJson(Map<String, dynamic>? json) =>
      json == null ? _prefs.remove(_profileKey) : _prefs.setString(_profileKey, jsonEncode(json));
}

/// Cleans what the user typed into a base URL like `https://church.example.com`
/// (or with a sub-path). Returns null when it can't be a web address.
String? normalizeBaseUrl(String input) {
  var text = input.trim();
  if (text.isEmpty) return null;
  if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(text)) text = 'https://$text';
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty || !uri.host.contains('.') && uri.host != 'localhost') return null;
  var path = uri.path.replaceAll(RegExp(r'/+$'), '');
  for (final suffix in ['/login', '/dashboard/admin', '/index.php']) {
    if (path.toLowerCase().endsWith(suffix)) path = path.substring(0, path.length - suffix.length);
  }
  final port = uri.hasPort ? ':${uri.port}' : '';
  return '${uri.scheme.toLowerCase()}://${uri.host.toLowerCase()}$port$path';
}

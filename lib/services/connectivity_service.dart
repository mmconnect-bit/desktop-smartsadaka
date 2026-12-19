import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Whether the church server can be reached right now.
///
/// A network adapter being up is not enough (no data bundle, captive Wi-Fi,
/// server down), so the server's /api/test endpoint is checked as well.
class ConnectivityService {
  ConnectivityService(this.baseUrl);

  final String baseUrl;
  final online = ValueNotifier<bool>(true);

  StreamSubscription<List<ConnectivityResult>>? _sub;
  Timer? _timer;
  bool _checking = false;

  void start() {
    _sub = Connectivity().onConnectivityChanged.listen((_) => check());
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => check());
    check();
  }

  Future<bool> check() async {
    if (_checking) return online.value;
    _checking = true;
    try {
      final adapters = await Connectivity().checkConnectivity();
      if (adapters.every((a) => a == ConnectivityResult.none)) {
        online.value = false;
      } else {
        online.value = await isServerReachable(baseUrl);
      }
    } catch (_) {
      online.value = false;
    } finally {
      _checking = false;
    }
    return online.value;
  }

  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    online.dispose();
  }
}

/// True when [baseUrl] answers like a Smart Sadaka site.
Future<bool> isServerReachable(String baseUrl, {Duration timeout = const Duration(seconds: 8)}) async {
  try {
    final res = await http
        .get(Uri.parse('$baseUrl/api/test'), headers: {'Accept': 'application/json'})
        .timeout(timeout);
    return res.statusCode < 500;
  } catch (_) {
    return false;
  }
}

/// Like [isServerReachable] but tells the user what went wrong, for the
/// first-run setup screen.
Future<String?> checkSmartSadakaSite(String baseUrl) async {
  try {
    final res = await http
        .get(Uri.parse('$baseUrl/api/test'), headers: {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 12));
    if (res.statusCode == 200 && res.body.contains('API working')) return null;
    if (res.statusCode == 404) {
      return 'The server answered, but this does not look like a Smart Sadaka site. Check the address.';
    }
    return 'The server answered with error ${res.statusCode}.';
  } on TimeoutException {
    return 'The server did not answer. Check the address and the internet connection.';
  } catch (e) {
    return 'Cannot reach the server: ${e.toString().split('\n').first}';
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// An error answer from the server, or no answer at all ([status] 0).
class ApiException implements Exception {
  ApiException(this.status, this.message, [this.errors = const {}]);

  final int status;
  final String message;

  /// Field name → messages, from Laravel validation.
  final Map<String, List<String>> errors;

  bool get isOffline => status == 0;
  bool get isUnauthorized => status == 401;
  bool get isForbidden => status == 403;

  /// All messages in one text, for a snackbar.
  String get details {
    final all = errors.values.expand((e) => e).toSet();
    if (all.isEmpty) return message;
    return all.length == 1 && all.first == message ? message : all.join('\n');
  }

  @override
  String toString() => details;
}

/// A file to upload with a form.
class UploadFile {
  const UploadFile(this.field, this.path);
  final String field;
  final String path;
}

/// A file sent back by the server (Excel/PDF export).
class DownloadedFile {
  const DownloadedFile(this.bytes, this.filename, this.contentType);
  final Uint8List bytes;
  final String filename;
  final String contentType;
}

/// Talks to the Smart Sadaka staff API (`/api/v1`): the website's own pages and
/// actions, answered as JSON.
class ApiClient {
  ApiClient(this.baseUrl, {this.token, http.Client? client}) : _http = client ?? http.Client();

  final String baseUrl;
  String? token;
  final http.Client _http;

  /// Called when the server says the login is no longer valid.
  void Function()? onUnauthorized;

  static const timeout = Duration(seconds: 60);

  Uri uri(String path, [Map<String, dynamic>? query]) {
    final p = path.startsWith('/') ? path : '/$path';
    final full = p.startsWith('/api/') ? '$baseUrl$p' : '$baseUrl/api/v1$p';
    final qs = query == null ? '' : encodeQuery(query);
    return Uri.parse(qs.isEmpty ? full : '$full?$qs');
  }

  Map<String, String> get _headers => {
        'Accept': 'application/json',
        'X-Requested-With': 'XMLHttpRequest',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  /// GET a JSON answer as it is.
  Future<dynamic> getJson(String path, {Map<String, dynamic>? query}) async {
    final res = await _run(() => _http.get(uri(path, query), headers: _headers));
    return _decode(res);
  }

  /// GET a website page and return the data it shows.
  Future<Map<String, dynamic>> page(String path, {Map<String, dynamic>? query}) async {
    final body = await getJson(path, query: query);
    if (body is Map && body['data'] is Map) return Map<String, dynamic>.from(body['data'] as Map);
    if (body is Map) return Map<String, dynamic>.from(body);
    return {'items': body};
  }

  /// Submit a form the way the website does. [method] PUT/PATCH/DELETE is sent
  /// as POST with `_method`, like an HTML form. Returns the server's JSON.
  Future<Map<String, dynamic>> submit(
    String path, {
    String method = 'POST',
    Map<String, dynamic> fields = const {},
    List<UploadFile> files = const [],
  }) async {
    final pairs = encodeFields(fields);
    if (method != 'POST') pairs.insert(0, MapEntry('_method', method));
    final http.Response res;
    if (files.isEmpty) {
      res = await _run(() => _http.post(
            uri(path),
            headers: {..._headers, 'Content-Type': 'application/x-www-form-urlencoded; charset=utf-8'},
            body: pairs.map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}').join('&'),
          ));
    } else {
      final req = http.MultipartRequest('POST', uri(path))..headers.addAll(_headers);
      // MultipartRequest.fields is a map; repeated keys (a[]) need files-style parts.
      for (final e in pairs) {
        req.files.add(http.MultipartFile.fromString(e.key, e.value));
      }
      for (final f in files) {
        req.files.add(await http.MultipartFile.fromPath(f.field, f.path));
      }
      res = await _run(() async => http.Response.fromStream(await _http.send(req)));
    }
    final body = _decode(res);
    return body is Map ? Map<String, dynamic>.from(body) : {'ok': true, 'data': body};
  }

  Future<Map<String, dynamic>> delete(String path, {Map<String, dynamic> fields = const {}}) =>
      submit(path, method: 'DELETE', fields: fields);

  /// GET a file (export). Throws if the server answered with an error page.
  Future<DownloadedFile> download(String path, {Map<String, dynamic>? query}) async {
    final res = await _run(() => _http.get(uri(path, query), headers: _headers));
    final type = res.headers['content-type'] ?? '';
    if (res.statusCode >= 400 || type.contains('application/json')) {
      _decode(res); // throws the server's message
      throw ApiException(res.statusCode, 'The server did not send a file.');
    }
    final disposition = res.headers['content-disposition'] ?? '';
    final match = RegExp(r'''filename\*?=(?:UTF-8'')?"?([^";]+)"?''', caseSensitive: false).firstMatch(disposition);
    var name = match != null ? Uri.decodeComponent(match.group(1)!) : path.split('/').last;
    if (!name.contains('.')) {
      name += type.contains('pdf') ? '.pdf' : (type.contains('sheet') || type.contains('excel') ? '.xlsx' : '');
    }
    return DownloadedFile(res.bodyBytes, name, type);
  }

  Future<http.Response> _run(Future<http.Response> Function() call) async {
    try {
      return await call().timeout(timeout);
    } on TimeoutException {
      throw ApiException(0, 'The server took too long to answer.');
    } on SocketException {
      throw ApiException(0, 'No internet connection.');
    } on http.ClientException catch (e) {
      throw ApiException(0, 'No connection to the server (${e.message}).');
    } on HandshakeException {
      throw ApiException(0, 'Secure connection to the server failed.');
    }
  }

  dynamic _decode(http.Response res) {
    dynamic body;
    final text = utf8.decode(res.bodyBytes, allowMalformed: true);
    try {
      body = text.isEmpty ? null : jsonDecode(text);
    } catch (_) {
      body = null;
    }
    if (res.statusCode >= 200 && res.statusCode < 300) return body;

    if (res.statusCode == 401) onUnauthorized?.call();
    var message = body is Map && body['message'] is String && (body['message'] as String).isNotEmpty
        ? body['message'] as String
        : _statusText(res.statusCode);
    final errors = <String, List<String>>{};
    if (body is Map && body['errors'] is Map) {
      (body['errors'] as Map).forEach((k, v) {
        errors['$k'] = v is List ? v.map((e) => '$e').toList() : ['$v'];
      });
    }
    if (res.statusCode >= 500 && message.length > 200) message = _statusText(res.statusCode);
    throw ApiException(res.statusCode, message, errors);
  }

  static String _statusText(int status) => switch (status) {
        401 => 'Please log in again.',
        403 => 'You do not have permission to do this.',
        404 => 'Not found.',
        419 => 'Session expired. Try again.',
        422 => 'Please check the form.',
        429 => 'Too many attempts. Wait a minute and try again.',
        >= 500 => 'Server error ($status). Try again later.',
        _ => 'Request failed ($status).',
      };

  void close() => _http.close();
}

/// Turns nested values into form pairs the way PHP reads them:
/// `{'ids': [1, 2]}` → `ids[]=1&ids[]=2`, `{'amounts': {'3': 500}}` → `amounts[3]=500`,
/// `{'items': [{'a': 1}]}` → `items[0][a]=1`. Null values are left out; booleans become 1/0.
List<MapEntry<String, String>> encodeFields(Map<String, dynamic> fields) {
  final out = <MapEntry<String, String>>[];
  void add(String key, dynamic value) {
    if (value == null) return;
    if (value is bool) {
      out.add(MapEntry(key, value ? '1' : '0'));
    } else if (value is Map) {
      value.forEach((k, v) => add('$key[$k]', v));
    } else if (value is List) {
      final scalar = value.every((v) => v is! Map && v is! List);
      for (var i = 0; i < value.length; i++) {
        add(scalar ? '$key[]' : '$key[$i]', value[i]);
      }
    } else {
      out.add(MapEntry(key, value is double && value == value.roundToDouble() ? value.toInt().toString() : '$value'));
    }
  }

  fields.forEach(add);
  return out;
}

String encodeQuery(Map<String, dynamic> query) => encodeFields(query)
    .where((e) => e.value.isNotEmpty)
    .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
    .join('&');

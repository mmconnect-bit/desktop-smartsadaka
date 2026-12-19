import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_sadaka_desktop/api/api_client.dart';

void main() {
  group('encodeFields (PHP form arrays)', () {
    List<String> enc(Map<String, dynamic> f) => [for (final e in encodeFields(f)) '${e.key}=${e.value}'];

    test('lists of values become key[]', () {
      expect(enc({'ids': [1, 2]}), ['ids[]=1', 'ids[]=2']);
    });

    test('maps become key[k]', () {
      expect(enc({'amounts': {'3': 500, '7': 12.5}}), ['amounts[3]=500', 'amounts[7]=12.5']);
      expect(enc({'leaders[chairman]': '4'}), ['leaders[chairman]=4']);
    });

    test('lists of rows become key[i][field]', () {
      expect(enc({
        'items': [
          {'description': 'Chairs', 'amount': 1000},
          {'description': 'Paint', 'amount': 2500.0},
        ],
      }), ['items[0][description]=Chairs', 'items[0][amount]=1000', 'items[1][description]=Paint', 'items[1][amount]=2500']);
    });

    test('booleans and nulls', () {
      expect(enc({'a': true, 'b': false, 'c': null}), ['a=1', 'b=0']);
    });

    test('query leaves out empty values', () {
      expect(encodeQuery({'from_date': '2026-01-01', 'to_date': '', 'page': 2, 'x': null}), 'from_date=2026-01-01&page=2');
    });
  });

  group('ApiClient', () {
    test('website paths go to /api/v1 with the token', () async {
      late http.Request seen;
      final api = ApiClient('https://church.example', token: 'abc', client: MockClient((req) async {
        seen = req;
        return http.Response(jsonEncode({'view': 'members.index', 'data': {'members': []}}), 200,
            headers: {'content-type': 'application/json'});
      }));
      final data = await api.page('/members', query: {'search': 'asha'});
      expect(seen.url.toString(), 'https://church.example/api/v1/members?search=asha');
      expect(seen.headers['Authorization'], 'Bearer abc');
      expect(data, {'members': []});
      expect(api.uri('/api/v1/auth/me').toString(), 'https://church.example/api/v1/auth/me');
    });

    test('PUT is sent like an HTML form, with _method', () async {
      late http.Request seen;
      final api = ApiClient('https://church.example', client: MockClient((req) async {
        seen = req;
        return http.Response(jsonEncode({'ok': true, 'message': 'Saved.'}), 200);
      }));
      final res = await api.submit('/members/5', method: 'PUT', fields: {'full_name': 'Asha', 'roles': ['A', 'B']});
      expect(seen.method, 'POST');
      expect(seen.body, '_method=PUT&full_name=Asha&roles%5B%5D=A&roles%5B%5D=B');
      expect(res['message'], 'Saved.');
    });

    test('validation errors become an ApiException', () async {
      var unauthorized = false;
      final api = ApiClient('https://church.example', client: MockClient((req) async {
        if (req.url.path.endsWith('/me')) return http.Response('', 401);
        return http.Response(jsonEncode({'ok': false, 'message': 'validation error.', 'errors': {'phone_number': ['The phone number is taken.']}}), 422);
      }))
        ..onUnauthorized = () => unauthorized = true;
      await expectLater(
        api.submit('/members/store', fields: {'phone_number': '0712'}),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 422).having((e) => e.details, 'details', 'The phone number is taken.')),
      );
      expect(unauthorized, isFalse);
      await expectLater(api.getJson('/auth/me'), throwsA(isA<ApiException>().having((e) => e.isUnauthorized, 'unauthorized', true)));
      expect(unauthorized, isTrue);
    });

    test('downloads keep the server file name', () async {
      final api = ApiClient('https://church.example', client: MockClient((req) async {
        return http.Response.bytes([1, 2, 3], 200, headers: {
          'content-type': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          'content-disposition': 'attachment; filename="members.xlsx"',
        });
      }));
      final f = await api.download('/members/export');
      expect(f.filename, 'members.xlsx');
      expect(f.bytes, [1, 2, 3]);
    });
  });
}

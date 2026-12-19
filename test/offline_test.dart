import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_sadaka_desktop/services/offline_queue.dart';
import 'package:smart_sadaka_desktop/services/settings_store.dart';
import 'package:smart_sadaka_desktop/api/api_client.dart';

const base = 'https://ilalasda.smartsadaka.co.tz';

QueuedContribution item({String uuid = '1b4e28ba-2fa1-41d2-883f-0016d3cca427', int? memberId = 12}) =>
    QueuedContribution(
      uuid: uuid,
      baseUrl: base,
      recordedAt: DateTime(2026, 12, 19, 10, 30),
      contributionDate: DateTime(2026, 12, 19, 10, 30, 5),
      memberId: memberId,
      memberName: memberId == null ? null : 'Asha Juma',
      newMemberName: memberId == null ? 'Neema Paulo' : null,
      newMemberPhone: memberId == null ? '0712345678' : null,
      amounts: {3: 5000, 7: 1250.5},
      typeNames: {3: 'Zaka', 7: 'Sadaka'},
      paymentMethod: '4',
      paymentLabel: 'M-Pesa (0712...)',
      reference: 'ABC123',
    );

void main() {
  Map<String, List<String>> posted(QueuedContribution c) {
    final map = <String, List<String>>{};
    for (final e in encodeFields(c.formFields())) {
      map.putIfAbsent(e.key, () => []).add(e.value);
    }
    return map;
  }

  test('posts the same fields as the web form', () {
    final map = posted(item());
    expect(map['types[]'], ['3', '7']);
    expect(map['amounts[3]'], ['5000']);
    expect(map['amounts[7]'], ['1250.5']);
    expect(map['member_id'], ['12']);
    expect(map['is_new_member'], ['0']);
    expect(map['payment_method'], ['4']);
    expect(map['transaction_reference'], ['ABC123']);
    expect(map['currency_code'], ['TZS']);
    expect(map['contribution_date'], ['2026-12-19 10:30:05']);
    expect(map['client_uuid'], ['1b4e28ba-2fa1-41d2-883f-0016d3cca427']);
    expect(map.containsKey('notes'), isFalse);
  });

  test('new member fields', () {
    final map = posted(item(memberId: null));
    expect(map['is_new_member'], ['1']);
    expect(map['new_full_name'], ['Neema Paulo']);
    expect(map['new_phone_number'], ['0712345678']);
    expect(map.containsKey('member_id'), isFalse);
  });

  test('server answers decide what happens to a queued contribution', () {
    expect(classifyError(null), SyncOutcome.saved);
    expect(classifyError(ApiException(422, 'x')), SyncOutcome.rejected);
    expect(classifyError(ApiException(403, 'x')), SyncOutcome.rejected);
    expect(classifyError(ApiException(404, 'x')), SyncOutcome.rejected);
    expect(classifyError(ApiException(401, 'x')), SyncOutcome.needsLogin);
    expect(classifyError(ApiException(419, 'x')), SyncOutcome.needsLogin);
    expect(classifyError(ApiException(0, 'offline')), SyncOutcome.retryLater);
    expect(classifyError(ApiException(500, 'x')), SyncOutcome.retryLater);
  });

  test('validation messages are shown to the user', () {
    final e = ApiException(422, 'The types field is required.', {
      'types': ['The types field is required.'],
    });
    expect(e.details, 'The types field is required.');
    final two = ApiException(422, 'Please check the form.', {
      'a': ['A is required.'],
      'b': ['B is required.'],
    });
    expect(two.details, 'A is required.\nB is required.');
  });

  test('queue is kept in shared preferences, per church site', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await SettingsStore.open();
    await store.setBaseUrl(base);
    final q = OfflineQueue(store, base);
    await q.add(item());
    await q.add(item(uuid: '2b4e28ba-2fa1-41d2-883f-0016d3cca427', memberId: null));

    final reopened = OfflineQueue(await SettingsStore.open(), base);
    expect(reopened.pendingCount, 2);
    expect(reopened.items.first.amounts, {3: 5000.0, 7: 1250.5});
    expect(reopened.items.last.isNewMember, isTrue);
    expect(jsonDecode(store.queueJson!) as List, hasLength(2));

    final otherSite = OfflineQueue(await SettingsStore.open(), 'https://morogorosda.co.tz');
    expect(otherSite.pendingCount, 0);
    expect(otherSite.otherSiteCount, 2);
  });

  test('cached lists belong to one church site', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await SettingsStore.open();
    await store.setBaseUrl(base);
    await store.setBootstrap({'members': []});
    expect(store.bootstrap, isNotNull);
    await store.setBaseUrl('https://morogorosda.co.tz');
    expect(store.bootstrap, isNull);
  });

  test('base URL is cleaned up', () {
    expect(normalizeBaseUrl('ilalasda.smartsadaka.co.tz'), 'https://ilalasda.smartsadaka.co.tz');
    expect(normalizeBaseUrl(' https://IlalaSDA.smartsadaka.co.tz/login/ '), 'https://ilalasda.smartsadaka.co.tz');
    expect(normalizeBaseUrl('http://192.168.1.10:8000/dashboard/admin'), 'http://192.168.1.10:8000');
    expect(normalizeBaseUrl('https://example.com/sadaka/'), 'https://example.com/sadaka');
    expect(normalizeBaseUrl('not a url'), isNull);
    expect(normalizeBaseUrl(''), isNull);
  });
}

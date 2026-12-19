import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import 'settings_store.dart';
import '../api/api_client.dart';

enum QueueStatus { waiting, failed }

/// A contribution recorded in the desktop app, waiting to be saved on the
/// server. [uuid] is sent as client_uuid so a retry never saves it twice.
class QueuedContribution {
  QueuedContribution({
    required this.uuid,
    required this.baseUrl,
    required this.recordedAt,
    required this.contributionDate,
    this.memberId,
    this.memberName,
    this.newMemberName,
    this.newMemberPhone,
    required this.amounts,
    required this.typeNames,
    this.currency = 'TZS',
    this.paymentMethod = 'cash',
    this.paymentLabel = 'Cash',
    this.reference,
    this.notes,
    this.status = QueueStatus.waiting,
    this.lastError,
    this.attempts = 0,
  });

  final String uuid;

  /// The church site this belongs to; never sent to another site.
  final String baseUrl;
  final DateTime recordedAt;
  final DateTime contributionDate;
  final int? memberId;
  final String? memberName;
  final String? newMemberName;
  final String? newMemberPhone;

  /// Contribution type id → amount.
  final Map<int, double> amounts;
  final Map<int, String> typeNames;
  final String currency;

  /// 'cash' or a payment account id, as the web form sends it.
  final String paymentMethod;
  final String paymentLabel;
  final String? reference;
  final String? notes;
  QueueStatus status;
  String? lastError;
  int attempts;

  bool get isNewMember => memberId == null;
  String get displayName => (isNewMember ? newMemberName : memberName) ?? '-';
  double get total => amounts.values.fold(0, (a, b) => a + b);

  /// The same fields the web "Record contribution" form posts to /stewardship.
  /// The fields the website's contribution form posts (stewardship.store),
  /// in the shape [encodeFields] turns into types[]=..&amounts[id]=..
  Map<String, dynamic> formFields() => {
        'types': [for (final id in amounts.keys) '$id'],
        'amounts': {for (final e in amounts.entries) '${e.key}': _num(e.value)},
        if (isNewMember) ...{
          'is_new_member': '1',
          'new_full_name': newMemberName ?? '',
          if ((newMemberPhone ?? '').isNotEmpty) 'new_phone_number': newMemberPhone,
        } else ...{
          'is_new_member': '0',
          'member_id': '$memberId',
        },
        'payment_method': paymentMethod,
        if ((reference ?? '').isNotEmpty) 'transaction_reference': reference,
        if ((notes ?? '').isNotEmpty) 'notes': notes,
        'currency_code': currency,
        'contribution_date': DateFormat('yyyy-MM-dd HH:mm:ss').format(contributionDate),
        'client_uuid': uuid,
      };

  Map<String, dynamic> toJson() => {
    'uuid': uuid,
    'baseUrl': baseUrl,
    'recordedAt': recordedAt.toIso8601String(),
    'contributionDate': contributionDate.toIso8601String(),
    'memberId': memberId,
    'memberName': memberName,
    'newMemberName': newMemberName,
    'newMemberPhone': newMemberPhone,
    'amounts': {for (final e in amounts.entries) '${e.key}': e.value},
    'typeNames': {for (final e in typeNames.entries) '${e.key}': e.value},
    'currency': currency,
    'paymentMethod': paymentMethod,
    'paymentLabel': paymentLabel,
    'reference': reference,
    'notes': notes,
    'status': status.name,
    'lastError': lastError,
    'attempts': attempts,
  };

  factory QueuedContribution.fromJson(Map<String, dynamic> j) => QueuedContribution(
    uuid: j['uuid'] as String,
    baseUrl: j['baseUrl'] as String,
    recordedAt: DateTime.parse(j['recordedAt'] as String),
    contributionDate: DateTime.parse(j['contributionDate'] as String),
    memberId: (j['memberId'] as num?)?.toInt(),
    memberName: j['memberName'] as String?,
    newMemberName: j['newMemberName'] as String?,
    newMemberPhone: j['newMemberPhone'] as String?,
    amounts: {for (final e in (j['amounts'] as Map).entries) int.parse('${e.key}'): (e.value as num).toDouble()},
    typeNames: {for (final e in ((j['typeNames'] as Map?) ?? {}).entries) int.parse('${e.key}'): '${e.value}'},
    currency: j['currency'] as String? ?? 'TZS',
    paymentMethod: j['paymentMethod'] as String? ?? 'cash',
    paymentLabel: j['paymentLabel'] as String? ?? 'Cash',
    reference: j['reference'] as String?,
    notes: j['notes'] as String?,
    status: j['status'] == 'failed' ? QueueStatus.failed : QueueStatus.waiting,
    lastError: j['lastError'] as String?,
    attempts: (j['attempts'] as num?)?.toInt() ?? 0,
  );
}

String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';

/// What happened to one sync attempt.
enum SyncOutcome { saved, rejected, retryLater, needsLogin }

/// What a failed (or successful, [error] null) POST /stewardship means for
/// the queued contribution.
SyncOutcome classifyError(ApiException? error) {
  if (error == null) return SyncOutcome.saved; // 201 new, 200 already saved
  if (error.status == 401 || error.status == 419) return SyncOutcome.needsLogin;
  if (error.status == 422 || error.status == 403 || error.status == 404) return SyncOutcome.rejected;
  return SyncOutcome.retryLater; // offline, timeout, 5xx
}

/// The offline queue, kept in SharedPreferences, and its sync to the server.
class OfflineQueue extends ChangeNotifier {
  OfflineQueue(this._store, this.baseUrl) {
    final raw = _store.queueJson;
    if (raw != null) {
      try {
        _items.addAll([
          for (final j in jsonDecode(raw) as List) QueuedContribution.fromJson(Map<String, dynamic>.from(j as Map)),
        ]);
      } catch (e) {
        debugPrint('Offline queue could not be read: $e');
      }
    }
  }

  final SettingsStore _store;
  final String baseUrl;
  final _items = <QueuedContribution>[];

  bool _syncing = false;
  bool get syncing => _syncing;

  String? lastSyncMessage;

  /// Items for the current church site, oldest first.
  List<QueuedContribution> get items => _items.where((i) => i.baseUrl == baseUrl).toList();

  /// Items saved for another base URL (kept, never sent elsewhere).
  int get otherSiteCount => _items.where((i) => i.baseUrl != baseUrl).length;

  int get pendingCount => items.length;

  Future<void> add(QueuedContribution item) async {
    _items.add(item);
    await _save();
    notifyListeners();
  }

  Future<void> remove(String uuid) async {
    _items.removeWhere((i) => i.uuid == uuid);
    await _save();
    notifyListeners();
  }

  Future<void> retry(String uuid) async {
    for (final i in _items.where((i) => i.uuid == uuid)) {
      i.status = QueueStatus.waiting;
      i.lastError = null;
    }
    await _save();
    notifyListeners();
  }

  Future<void> _save() => _store.setQueueJson(jsonEncode([for (final i in _items) i.toJson()]));

  /// Sends waiting items one by one. Stops at the first connection or login
  /// problem so the rest stay queued in order. Returns how many were saved.
  Future<int> sync(ApiClient api) async {
    if (_syncing) return 0;
    final waiting = items.where((i) => i.status == QueueStatus.waiting).toList();
    if (waiting.isEmpty) return 0;
    _syncing = true;
    notifyListeners();
    var saved = 0;
    try {
      for (final item in waiting) {
        item.attempts++;
        ApiException? error;
        try {
          await api.submit('/stewardship', fields: item.formFields());
        } on ApiException catch (e) {
          error = e;
        }
        switch (classifyError(error)) {
          case SyncOutcome.saved:
            _items.remove(item);
            saved++;
          case SyncOutcome.rejected:
            item.status = QueueStatus.failed;
            item.lastError = error!.details;
          case SyncOutcome.needsLogin:
            item.lastError = 'Log in again to send this.';
            lastSyncMessage = 'Log in to send the saved contributions.';
            return saved;
          case SyncOutcome.retryLater:
            item.lastError = error!.details;
            lastSyncMessage = 'Will try again when the connection is back.';
            return saved;
        }
        await _save();
        notifyListeners();
      }
      lastSyncMessage = saved > 0 ? '$saved saved contribution(s) sent to the server.' : null;
      return saved;
    } finally {
      _syncing = false;
      await _save();
      notifyListeners();
    }
  }
}

/// Runs [OfflineQueue.sync] when the server is reachable and the user is
/// logged in, and every minute while anything is waiting.
class SyncCoordinator {
  SyncCoordinator({required this.queue, required this.api, required this.online, required this.loggedIn});

  final OfflineQueue queue;
  final ApiClient api;
  final ValueListenable<bool> online;
  final bool Function() loggedIn;
  Timer? _timer;
  final _savedController = StreamController<int>.broadcast();

  /// Emits the number of contributions saved after each successful sync.
  Stream<int> get saved => _savedController.stream;

  void start() {
    online.addListener(trigger);
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => trigger());
  }

  Future<void> trigger() async {
    if (!online.value || !loggedIn() || queue.syncing) return;
    final n = await queue.sync(api);
    if (n > 0) _savedController.add(n);
  }

  void dispose() {
    online.removeListener(trigger);
    _timer?.cancel();
    _savedController.close();
  }
}

import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../services/offline_queue.dart';
import '../app_state.dart';
import '../ui/data_grid.dart';
import '../ui/fmt.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'auth_frame.dart' show FieldLabel;

final _money = NumberFormat('#,##0.##', 'en_US');

double _parse(String text) => double.tryParse(text.replaceAll(',', '').trim()) ?? 0;

/// Records a contribution the same way as the web form (stewardship.index,
/// "Create contribution" tab), online or offline. It is kept on this PC first
/// and sent with a client_uuid, so it is never lost and never saved twice.
class ContributionScreen extends StatefulWidget {
  const ContributionScreen({super.key});

  @override
  State<ContributionScreen> createState() => _ContributionScreenState();
}

/// Marker option in the member suggestions: "add what I typed as a new member".
const _addNew = <String, dynamic>{'_new': true};

class _ContributionScreenState extends State<ContributionScreen> {
  late final _app = AppScope.read(context);
  final _amountControllers = <int, TextEditingController>{};
  final _amountFocus = <int, FocusNode>{};
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _newName = TextEditingController();
  final _newPhone = TextEditingController();
  final _newNameFocus = FocusNode();
  final _combined = TextEditingController();
  final _reference = TextEditingController();

  /// The member picked from the list, or null.
  Map<String, dynamic>? _member;

  /// No member matches what was typed: register a new one (web: is_new_member).
  bool _newMember = false;

  /// The new member card was confirmed and folded away.
  bool _newConfirmed = false;

  String _currency = 'TZS';
  String _payment = 'cash';
  DateTime _date = DateTime.now();
  bool _saving = false;

  Map<String, dynamic>? get _data => _app.store.bootstrap;

  List<Map<String, dynamic>> _list(String key) => [
    for (final e in (_data?[key] as List? ?? const [])) Map<String, dynamic>.from(e as Map),
  ];

  TextEditingController _amount(int typeId) =>
      _amountControllers.putIfAbsent(typeId, () => TextEditingController()..addListener(() => setState(() {})));

  FocusNode _focus(int typeId) => _amountFocus.putIfAbsent(typeId, () {
    final node = FocusNode();
    node.addListener(() {
      // Select the amount on focus, so typing replaces it (as on the web).
      final c = _amount(typeId);
      if (node.hasFocus) c.selection = TextSelection(baseOffset: 0, extentOffset: c.text.length);
      setState(() {});
    });
    return node;
  });

  double get _total => _amountControllers.values.fold(0, (s, c) => s + _parse(c.text));

  @override
  void dispose() {
    for (final c in [..._amountControllers.values, _search, _newName, _newPhone, _combined, _reference]) {
      c.dispose();
    }
    for (final f in [..._amountFocus.values, _searchFocus, _newNameFocus]) {
      f.dispose();
    }
    super.dispose();
  }

  // ── Member search ────────────────────────────────────────────────────────

  static final _phoneLike = RegExp(r'^\+?[\d\s]{3,}$');

  Iterable<Map<String, dynamic>> _matches(String text) {
    final q = text.trim().toLowerCase();
    if (q.isEmpty) return const [];
    final digits = q.replaceAll(' ', '');
    return _list('members').where(
      (m) => '${m['full_name']}'.toLowerCase().contains(q) || (digits.length > 2 && '${m['phone_number'] ?? ''}'.contains(digits)),
    );
  }

  Map<String, dynamic>? _exact(String text) {
    final q = text.trim().toLowerCase();
    if (q.isEmpty) return null;
    return _list('members').where((m) => '${m['full_name']}'.trim().toLowerCase() == q).firstOrNull;
  }

  /// Opens the new member card with what was typed: a name goes in the name
  /// box, a phone number in the phone box.
  void _startNewMember(String typed, {bool focus = false}) {
    final t = typed.trim();
    final isPhone = _phoneLike.hasMatch(t);
    setState(() {
      _member = null;
      _newMember = true;
      _newConfirmed = false;
      _newName.text = isPhone ? '' : t;
      _newPhone.text = isPhone ? t.replaceAll(' ', '') : '';
    });
    if (focus) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _newNameFocus.requestFocus());
    }
  }

  void _onSearchChanged(String text) {
    final exact = _exact(text);
    if (exact != null) {
      setState(() {
        _member = exact;
        _newMember = false;
        _newConfirmed = false;
      });
    } else if (text.trim().length > 1 && _matches(text).isEmpty) {
      // Nobody has this name or number: offer to register them, pre-filled.
      _startNewMember(text);
    } else {
      setState(() {
        _member = null;
        _newMember = false;
        _newConfirmed = false;
      });
    }
  }

  void _pick(Map<String, dynamic> m) {
    if (identical(m, _addNew)) {
      _startNewMember(_search.text, focus: true);
      return;
    }
    setState(() {
      _member = m;
      _newMember = false;
      _newConfirmed = false;
    });
    _firstAmountFocus();
  }

  void _confirmNewMember() {
    final name = _newName.text.trim();
    if (name.isEmpty) {
      _snack('Full name is required.', error: true);
      _newNameFocus.requestFocus();
      return;
    }
    _search.text = name;
    setState(() => _newConfirmed = true);
    _firstAmountFocus();
  }

  void _firstAmountFocus() {
    final types = _list('contribution_types');
    if (types.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus(intOf(types.first['id'])!).requestFocus());
  }

  // ── Amounts ──────────────────────────────────────────────────────────────

  /// Zaka & Sadaka shortcut: the total is split 50/50 between the two.
  void _splitCombined(String text) {
    final total = _parse(text);
    for (final t in _list('contribution_types')) {
      final name = '${t['contribution_name']}'.trim().toLowerCase();
      if (name == 'zaka' || name == 'sadaka') {
        _amount(intOf(t['id'])!).text = total > 0 ? _money.format(total / 2) : '';
      }
    }
  }

  bool get _hasZakaAndSadaka {
    final names = {for (final t in _list('contribution_types')) '${t['contribution_name']}'.trim().toLowerCase()};
    return names.contains('zaka') && names.contains('sadaka');
  }

  // ── Save ─────────────────────────────────────────────────────────────────

  void _reset() {
    for (final c in [..._amountControllers.values, _newName, _newPhone, _combined, _reference, _search]) {
      c.clear();
    }
    setState(() {
      _member = null;
      _newMember = false;
      _newConfirmed = false;
      _date = DateTime.now();
    });
    _searchFocus.requestFocus();
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_newMember && _newName.text.trim().isEmpty) {
      _snack('Enter the new member\'s full name.', error: true);
      _newNameFocus.requestFocus();
      return;
    }
    if (_newPhone.text.trim().length > 20) {
      _snack('The phone number is too long.', error: true);
      return;
    }
    if (!_newMember && _member == null) {
      _snack(
        _search.text.trim().isEmpty
            ? 'Search for the member first.'
            : 'Choose the member from the list, or add "${_search.text.trim()}" as a new member.',
        error: true,
      );
      _searchFocus.requestFocus();
      return;
    }
    final types = {for (final t in _list('contribution_types')) intOf(t['id'])!: '${t['contribution_name']}'};
    final amounts = <int, double>{};
    _amountControllers.forEach((id, c) {
      final v = _parse(c.text);
      if (v > 0 && types.containsKey(id)) amounts[id] = v;
    });
    if (amounts.isEmpty) {
      _snack('Enter at least one amount.', error: true);
      return;
    }

    final account = _list('payment_accounts').where((a) => '${a['id']}' == _payment).firstOrNull;
    final now = DateTime.now();
    final isNew = _newMember;
    final item = QueuedContribution(
      uuid: const Uuid().v4(),
      baseUrl: _app.queue.baseUrl,
      recordedAt: now,
      // The chosen day, at the time it was recorded.
      contributionDate: DateTime(_date.year, _date.month, _date.day, now.hour, now.minute, now.second),
      memberId: isNew ? null : intOf(_member!['id']),
      memberName: isNew ? null : '${_member!['full_name']}',
      newMemberName: isNew ? _newName.text.trim() : null,
      newMemberPhone: isNew ? _newPhone.text.trim() : null,
      amounts: amounts,
      typeNames: {for (final id in amounts.keys) id: types[id]!},
      currency: _currency,
      paymentMethod: _payment,
      paymentLabel: account == null ? 'Cash' : '${account['provider']} (${account['account_number']})',
      reference: _reference.text.trim(),
      notes: '',
    );

    setState(() => _saving = true);
    await _app.queue.add(item);
    _reset();
    if (_app.online.value && _app.isLoggedIn) {
      await _app.sync.trigger();
      final stillQueued = _app.queue.items.where((i) => i.uuid == item.uuid).firstOrNull;
      if (stillQueued == null) {
        _snack('Contribution saved on the server.');
        // The new member now exists on the server: fetch the list again so
        // the next search finds them instead of offering to add them twice.
        if (isNew) await _app.refreshOfflineData();
      } else if (stillQueued.status == QueueStatus.failed) {
        _snack('The server refused it: ${stillQueued.lastError}', error: true);
      } else {
        _snack('Kept on this PC. It will be sent when the connection is back.');
      }
    } else {
      _snack(
        _app.online.value
            ? 'Kept on this PC. Log in again to send it.'
            : 'Offline: kept on this PC. It will be sent when the internet is back.',
      );
    }
    if (mounted) setState(() => _saving = false);
  }

  void _snack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? Brand.bad : null));
  }

  // ── Layout ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (_data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const EmptyState(
              'Connect to the internet once, so this PC can download the members, contribution types\n'
              'and payment accounts. After that you can record contributions even without internet.',
              icon: Icons.cloud_download_outlined,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () async {
                await _app.refreshOfflineData();
                if (mounted) setState(() {});
              },
              icon: const Icon(Icons.refresh),
              label: const Text('Download lists now'),
            ),
          ]),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth > 1180;
        final queue = _QueuePanel(queue: _app.queue, online: _app.online, onSyncNow: _app.sync.trigger);
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(24, 8, 12, 24), child: _form(context))),
              Container(
                width: 380,
                margin: const EdgeInsets.fromLTRB(12, 8, 24, 24),
                decoration: Brand.card(),
                clipBehavior: Clip.antiAlias,
                child: queue,
              ),
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          children: [
            _form(context),
            const SizedBox(height: 16),
            Container(height: 420, decoration: Brand.card(), clipBehavior: Clip.antiAlias, child: queue),
          ],
        );
      },
    );
  }

  Widget _form(BuildContext context) {
    final types = _list('contribution_types');
    final accounts = _list('payment_accounts');
    final currencies = _list('currencies');
    final fetched = DateTime.tryParse('${_data?['fetched_at']}');

    return CallbackShortcuts(
      // Ctrl + Enter saves from anywhere in the form (as on the web).
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _save,
        const SingleActivator(LogicalKeyboardKey.numpadEnter, control: true): _save,
      },
      child: Container(
        decoration: Brand.card(),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Heading
            Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: Brand.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.add_circle_outline, color: Brand.primary, size: 20),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('New contribution', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: Brand.ink)),
                  SizedBox(height: 2),
                  Text('Find the member, type the amounts, then save.', style: TextStyle(fontSize: 12.5, color: Brand.muted)),
                ]),
              ),
              if (fetched != null)
                Tooltip(
                  message: 'Members and contribution types saved on this PC',
                  child: TextButton.icon(
                    onPressed: () async {
                      await _app.refreshOfflineData();
                      if (mounted) setState(() {});
                    },
                    icon: const Icon(Icons.sync, size: 16),
                    label: Text('Lists ${DateFormat('d MMM, HH:mm').format(fetched.toLocal())}', style: const TextStyle(fontSize: 12)),
                  ),
                ),
            ]),
            const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Divider(height: 1)),

            // Member
            const FieldLabel('Member *'),
            _memberField(),
            if (_member != null || (_newMember && _newConfirmed)) _selectedInfo(),
            if (_newMember && !_newConfirmed) _newMemberCard(),
            const SizedBox(height: 24),

            // Contribution items
            Row(children: [
              const Expanded(child: FieldLabel('Contribution items')),
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('Enter moves to the next amount', style: TextStyle(fontSize: 12, color: Brand.muted.withValues(alpha: 0.9))),
              ),
            ]),
            if (_hasZakaAndSadaka) _combinedRow(),
            _amountGrid(types),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              const Text('Total:', style: TextStyle(color: Brand.muted, fontSize: 13)),
              const SizedBox(width: 8),
              Text('$_currency ${_money.format(_total)}',
                  style: const TextStyle(color: Brand.primary, fontSize: 18, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
            ]),
            const SizedBox(height: 20),

            // Payment details
            LayoutBuilder(builder: (context, box) {
              final cols = box.maxWidth > 760 ? 4 : 2;
              final w = (box.maxWidth - 16 * (cols - 1)) / cols;
              return Wrap(spacing: 16, runSpacing: 16, children: [
                SizedBox(
                  width: w,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const FieldLabel('Currency *'),
                    FilterSelect<String>(
                      expanded: true,
                      value: _currency,
                      items: [
                        const DropdownMenuItem(value: 'TZS', child: Text('TZS (Default)')),
                        for (final c in currencies)
                          if ('${c['code']}'.toUpperCase() != 'TZS')
                            DropdownMenuItem(
                              value: '${c['code']}'.toUpperCase(),
                              child: Text('${c['code']}${c['name'] == null ? '' : ' - ${c['name']}'}', overflow: TextOverflow.ellipsis),
                            ),
                      ],
                      onChanged: (v) => setState(() => _currency = v ?? 'TZS'),
                    ),
                  ]),
                ),
                SizedBox(
                  width: w,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const FieldLabel('Payment method *'),
                    FilterSelect<String>(
                      expanded: true,
                      value: _payment,
                      items: [
                        const DropdownMenuItem(value: 'cash', child: Text('Cash')),
                        for (final a in accounts)
                          DropdownMenuItem(
                            value: '${a['id']}',
                            child: Text('${a['provider']} - ${a['holder_name']} (${a['account_number']})', overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (v) => setState(() => _payment = v ?? 'cash'),
                    ),
                  ]),
                ),
                SizedBox(
                  width: w,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const FieldLabel('Description'),
                    TextField(
                      controller: _reference,
                      maxLength: 100,
                      decoration: const InputDecoration(counterText: '', isDense: true),
                    ),
                  ]),
                ),
                SizedBox(
                  width: w,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const FieldLabel('Date received'),
                    InkWell(
                      borderRadius: BorderRadius.circular(Brand.radius),
                      onTap: () async {
                        final picked = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime.now());
                        if (picked != null) setState(() => _date = picked);
                      },
                      child: InputDecorator(
                        decoration: const InputDecoration(isDense: true, suffixIcon: Icon(Icons.calendar_today_outlined, size: 18)),
                        child: Text(DateFormat('dd/MM/yyyy').format(_date)),
                      ),
                    ),
                  ]),
                ),
              ]);
            }),
            const SizedBox(height: 24),

            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                const Row(mainAxisSize: MainAxisSize.min, children: [
                  _Kbd('Ctrl'),
                  Text(' + ', style: TextStyle(color: Brand.muted, fontSize: 12)),
                  _Kbd('Enter'),
                  Text('  to save', style: TextStyle(color: Brand.muted, fontSize: 12)),
                ]),
                TextButton(onPressed: _saving ? null : _reset, child: const Text('Clear')),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(220, 50)),
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.save_outlined),
                  label: const Text('Save contribution'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _memberField() {
    return RawAutocomplete<Map<String, dynamic>>(
      textEditingController: _search,
      focusNode: _searchFocus,
      displayStringForOption: (m) => identical(m, _addNew) ? _search.text : '${m['full_name']}',
      optionsBuilder: (value) {
        final text = value.text.trim();
        if (text.isEmpty) return const [];
        final found = _matches(text).take(30).toList();
        // Typed something nobody matches exactly: let them add it as new.
        if (text.length > 1 && _exact(text) == null) found.add(_addNew);
        return found;
      },
      onSelected: _pick,
      fieldViewBuilder: (context, controller, focus, onSubmit) => TextField(
        controller: controller,
        focusNode: focus,
        style: const TextStyle(fontSize: 16),
        decoration: InputDecoration(
          hintText: 'Search member by name or phone',
          prefixIcon: const Icon(Icons.search),
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () {
                    controller.clear();
                    _onSearchChanged('');
                    focus.requestFocus();
                  },
                ),
        ),
        onChanged: _onSearchChanged,
        onSubmitted: (_) => onSubmit(),
      ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          color: Colors.white,
          elevation: 6,
          shadowColor: const Color(0x331B1D30),
          borderRadius: BorderRadius.circular(Brand.radius),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340, maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 6),
              shrinkWrap: true,
              children: [
                for (final m in options)
                  if (identical(m, _addNew))
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.person_add_alt_1, color: Brand.primary),
                      title: Text('Add "${_search.text.trim()}" as a new member',
                          style: const TextStyle(color: Brand.primary, fontWeight: FontWeight.w600)),
                      onTap: () => onSelected(m),
                    )
                  else
                    ListTile(
                      dense: true,
                      leading: Avatar(name: '${m['full_name']}', size: 30),
                      title: Text('${m['full_name']}', style: const TextStyle(fontWeight: FontWeight.w600, color: Brand.ink)),
                      subtitle: Text(strOf(m['phone_number'], 'No phone')),
                      onTap: () => onSelected(m),
                    ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _selectedInfo() {
    final isNew = _member == null;
    final name = isNew ? _newName.text.trim() : '${_member!['full_name']}';
    final phone = isNew ? _newPhone.text.trim() : strOf(_member!['phone_number']);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        const Icon(Icons.check_circle, size: 16, color: Brand.ok),
        const SizedBox(width: 6),
        Flexible(
          child: Text('$name  •  ${phone.isEmpty ? 'No phone' : phone}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Brand.ok), overflow: TextOverflow.ellipsis),
        ),
        if (isNew) ...[
          const SizedBox(width: 8),
          const Pill('New member', color: Brand.gold),
          TextButton(onPressed: () => setState(() => _newConfirmed = false), child: const Text('Edit')),
        ],
      ]),
    );
  }

  Widget _newMemberCard() {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Brand.primary.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(Brand.radius),
        border: Border.all(color: Brand.primary.withValues(alpha: 0.35), width: 1.5),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.person_add_alt_1, size: 18, color: Brand.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _search.text.trim().isEmpty
                  ? 'Register a new member'
                  : 'No member found for "${_search.text.trim()}". Register a new member',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: Brand.primaryDeep),
            ),
          ),
        ]),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (context, box) {
          final w = box.maxWidth > 600 ? (box.maxWidth - 16) / 2 : box.maxWidth;
          return Wrap(spacing: 16, runSpacing: 12, children: [
            SizedBox(
              width: w,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const FieldLabel('Full name *'),
                TextField(
                  controller: _newName,
                  focusNode: _newNameFocus,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(isDense: true),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _confirmNewMember(),
                ),
              ]),
            ),
            SizedBox(
              width: w,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const FieldLabel('Phone number'),
                TextField(
                  controller: _newPhone,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9+ ]')), LengthLimitingTextInputFormatter(20)],
                  decoration: const InputDecoration(isDense: true, hintText: '07XXXXXXXX'),
                  onSubmitted: (_) => _confirmNewMember(),
                ),
              ]),
            ),
          ]);
        }),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _confirmNewMember,
          icon: const Icon(Icons.how_to_reg_outlined, size: 18),
          label: const Text('Confirm'),
        ),
      ]),
    );
  }

  Widget _combinedRow() {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Brand.gold.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(Brand.radius),
        border: Border.all(color: Brand.gold.withValues(alpha: 0.45)),
      ),
      child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 14, runSpacing: 8, children: [
        const Icon(Icons.bolt, color: Brand.gold, size: 20),
        const SizedBox(width: 150, child: Text('Zaka & Sadaka', style: TextStyle(fontWeight: FontWeight.w700, color: Brand.ink, fontSize: 13.5))),
        SizedBox(
          width: 240,
          child: TextField(
            controller: _combined,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            decoration: InputDecoration(isDense: true, hintText: 'Total for both', prefixIcon: _currencyTag(), prefixIconConstraints: const BoxConstraints(minWidth: 46, minHeight: 40)),
            onChanged: _splitCombined,
          ),
        ),
        const Text('Splits 50/50 between Zaka and Sadaka', style: TextStyle(color: Brand.muted, fontSize: 12)),
      ]),
    );
  }

  /// Grey "TZS" box at the start of an amount field (web: input-group-text).
  Widget _currencyTag() => Container(
        width: 46,
        alignment: Alignment.center,
        margin: const EdgeInsets.only(right: 8),
        decoration: const BoxDecoration(
          color: Brand.fill,
          borderRadius: BorderRadius.horizontal(left: Radius.circular(Brand.radius - 1)),
        ),
        child: Text(_currency, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Brand.muted)),
      );

  Widget _amountGrid(List<Map<String, dynamic>> types) {
    return LayoutBuilder(builder: (context, box) {
      final cols = box.maxWidth > 860 ? 4 : (box.maxWidth > 560 ? 3 : 2);
      final w = (box.maxWidth - 12 * (cols - 1)) / cols;
      return Wrap(spacing: 12, runSpacing: 12, children: [
        for (final (i, t) in types.indexed) SizedBox(width: w, child: _amountCard(types, i, t)),
      ]);
    });
  }

  Widget _amountCard(List<Map<String, dynamic>> types, int i, Map<String, dynamic> t) {
    final id = intOf(t['id'])!;
    final c = _amount(id);
    final f = _focus(id);
    final value = _parse(c.text);
    final active = value > 0 || f.hasFocus;
    return GestureDetector(
      onTap: f.requestFocus,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(Brand.radius),
          border: Border.all(color: active ? Brand.primary : Brand.line, width: 1.5),
          boxShadow: value > 0 ? [BoxShadow(color: Brand.primary.withValues(alpha: 0.12), spreadRadius: 3)] : null,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${t['contribution_name']}',
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Brand.body)),
          const SizedBox(height: 8),
          TextField(
            controller: c,
            focusNode: f,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            textInputAction: i == types.length - 1 ? TextInputAction.done : TextInputAction.next,
            style: const TextStyle(fontWeight: FontWeight.w600, color: Brand.ink, fontFeatures: [FontFeature.tabularFigures()]),
            decoration: InputDecoration(
              isDense: true,
              hintText: '0',
              prefixIcon: _currencyTag(),
              prefixIconConstraints: const BoxConstraints(minWidth: 46, minHeight: 40),
            ),
            // Enter moves to the next amount; on the last one it saves.
            onSubmitted: (_) {
              if (i < types.length - 1) {
                _focus(intOf(types[i + 1]['id'])!).requestFocus();
              } else {
                _save();
              }
            },
          ),
          SizedBox(
            height: 18,
            child: Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(value > 0 ? '$_currency ${_money.format(value)}' : '',
                  style: const TextStyle(fontSize: 11, color: Brand.primary, fontWeight: FontWeight.w600)),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Kbd extends StatelessWidget {
  const _Kbd(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: Brand.fill,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: Brand.line),
        ),
        child: Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Brand.body)),
      );
}

class _QueuePanel extends StatelessWidget {
  const _QueuePanel({required this.queue, required this.online, required this.onSyncNow});
  final OfflineQueue queue;
  final ValueListenable<bool> online;
  final Future<void> Function() onSyncNow;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([queue, online]),
      builder: (context, _) {
        final items = queue.items.reversed.toList();
        final theme = Theme.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
              child: Row(
                children: [
                  Expanded(child: Text('Waiting to be sent (${items.length})', style: theme.textTheme.titleMedium)),
                  FilledButton.tonalIcon(
                    onPressed: queue.syncing || items.isEmpty || !online.value ? null : onSyncNow,
                    icon: queue.syncing
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.sync),
                    label: const Text('Send now'),
                  ),
                ],
              ),
            ),
            if (queue.lastSyncMessage != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(queue.lastSyncMessage!, style: theme.textTheme.bodySmall),
              ),
            if (queue.otherSiteCount > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(
                  '${queue.otherSiteCount} saved for another church address (kept, not sent here).',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            Expanded(
              child: items.isEmpty
                  ? const Center(child: Text('Nothing waiting. Everything is on the server.'))
                  : ListView.separated(
                      padding: const EdgeInsets.all(8),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 4),
                      itemBuilder: (context, i) => _QueueTile(item: items[i], queue: queue),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _QueueTile extends StatelessWidget {
  const _QueueTile({required this.item, required this.queue});
  final QueuedContribution item;
  final OfflineQueue queue;

  @override
  Widget build(BuildContext context) {
    final failed = item.status == QueueStatus.failed;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: failed ? scheme.errorContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.displayName + (item.isNewMember ? ' (new)' : ''),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Text(
                  '${item.currency} ${_money.format(item.total)}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              item.amounts.entries
                  .map((e) => '${item.typeNames[e.key] ?? e.key}: ${_money.format(e.value)}')
                  .join(', '),
            ),
            Text(
              '${item.paymentLabel} - ${DateFormat('dd/MM/yyyy HH:mm').format(item.contributionDate)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (item.lastError != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(item.lastError!, style: TextStyle(color: failed ? scheme.onErrorContainer : scheme.error)),
              ),
            if (failed)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (c) => AlertDialog(
                          title: const Text('Delete this contribution?'),
                          content: Text(
                            '${item.displayName}: ${item.currency} ${_money.format(item.total)} '
                            'will not be sent to the server.',
                          ),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep')),
                            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
                          ],
                        ),
                      );
                      if (ok == true) await queue.remove(item.uuid);
                    },
                    child: const Text('Delete'),
                  ),
                  TextButton(onPressed: () => queue.retry(item.uuid), child: const Text('Try again')),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Website: Stewardship (stewardship.index): a "Create contribution" tab
/// (works offline) and a "View contributions" tab with the verified ones.
class StewardshipSection extends StatelessWidget {
  const StewardshipSection({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SectionHeader('Stewardship', subtitle: 'Record member contributions and view the verified ones.'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: const [
              Tab(child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.add_circle_outline, size: 18),
                SizedBox(width: 8),
                Text('Create contribution'),
              ])),
              Tab(child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.format_list_bulleted, size: 18),
                SizedBox(width: 8),
                Text('View contributions'),
              ])),
            ],
          ),
        ),
        const Divider(height: 1),
        const Expanded(
          child: TabBarView(children: [
            ContributionScreen(),
            _VerifiedContributions(),
          ]),
        ),
      ]),
    );
  }
}

/// The web page's "View contributions" tab: date filter, church / conference
/// / total cards and one column per contribution type with a totals row.
class _VerifiedContributions extends StatelessWidget {
  const _VerifiedContributions();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final today = DateTime.now();
    return ApiPage(
      path: '/stewardship',
      // Same default as the web page: the last month.
      query: {
        'from_date': ymd(DateTime(today.year, today.month - 1, today.day)),
        'to_date': ymd(today),
      },
      builder: (context, d, ctl) {
        final from = dateOf(ctl.query['from_date'] ?? d['from']), to = dateOf(ctl.query['to_date'] ?? d['to']);
        final range = {'from_date': from == null ? null : ymd(from), 'to_date': to == null ? null : ymd(to)};
        final types = listOf(d['contributionTypes']);
        final stewardships = listOf(d['stewardships']);

        // Amount per type for each receipt, and the totals the web page shows.
        double amountOf(Map<String, dynamic> s, Object? typeId) => listOf(s['transactions'])
            .where((tx) => '${tx['contribution_type_id']}' == '$typeId')
            .fold<double>(0, (a, tx) => a + numOf(tx['amount']));
        final typeTotals = <String, double>{};
        double church = 0, conference = 0, grand = 0;
        final rows = <Map<String, dynamic>>[];
        for (final (i, s) in stewardships.indexed) {
          double rowTotal = 0;
          final row = <String, dynamic>{...s, '_n': i + 1};
          for (final t in types) {
            final amt = amountOf(s, t['id']);
            row['_t${t['id']}'] = amt;
            rowTotal += amt;
            typeTotals['${t['id']}'] = (typeTotals['${t['id']}'] ?? 0) + amt;
            church += amt * numOf(t['church_percentage']) / 100;
            conference += amt * numOf(t['conference_percentage']) / 100;
            grand += amt;
          }
          row['_total'] = rowTotal;
          rows.add(row);
        }

        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
            child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              DateRangeButton(from: from, to: to, onChanged: (a, b) => ctl.merge({'from_date': ymd(a), 'to_date': ymd(b)})),
              if (app.profile?.can('can_export_contribution') ?? false)
                OutlinedButton.icon(
                  onPressed: () => saveDownload(context, '/stewardship/export', query: range),
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  label: const Text('Export'),
                ),
              IconButton(tooltip: 'Refresh', onPressed: ctl.reload, icon: const Icon(Icons.refresh)),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Wrap(children: [
              StatCard('Church share', tsh(church), icon: Icons.church_outlined, color: Brand.ok, width: 260),
              StatCard('Conference share', tsh(conference), icon: Icons.public, color: Brand.info, width: 260),
              StatCard('Total amount', tsh(grand), icon: Icons.payments_outlined, color: Brand.gold, width: 260),
            ]),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: DataGrid(
              rows: rows,
              emptyText: 'No contributions in this period.',
              columns: [
                Col.field('#', '_n', numeric: true),
                Col('Member', (r) => strOf(pick(r, 'member.full_name'), 'N/A')),
                for (final t in types)
                  Col('${t['contribution_name']}', (r) => numOf(r['_t${t['id']}']) == 0 ? const Text('—', style: TextStyle(color: Brand.placeholder)) : r['_t${t['id']}'], money: true),
                Col.field('Total', '_total', money: true),
              ],
              footer: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Wrap(alignment: WrapAlignment.end, spacing: 18, runSpacing: 6, children: [
                  for (final t in types)
                    if ((typeTotals['${t['id']}'] ?? 0) > 0)
                      Text('${t['contribution_name']}: ${money(typeTotals['${t['id']}'])}',
                          style: const TextStyle(color: Brand.muted, fontSize: 12.5)),
                  Text('Total amount: ${tsh(grand)}', style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.primary)),
                ]),
              ),
            ),
          ),
        ]);
      },
    );
  }
}

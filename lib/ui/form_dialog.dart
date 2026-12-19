import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import 'fmt.dart';
import 'widgets.dart';

enum FieldType { text, multiline, number, date, time, select, multiSelect, checkbox, file, password, amounts, heading }

class Opt {
  const Opt(this.value, this.label);
  final String value;
  final String label;
}

/// Options from rows: `opts(members, 'id', 'full_name')`.
List<Opt> opts(List<Map<String, dynamic>> rows, String valueKey, Object labelKey) => [
      for (final r in rows)
        Opt(strOf(r[valueKey]), labelKey is String ? strOf(pick(r, labelKey)) : (labelKey as String Function(Map<String, dynamic>))(r)),
    ];

List<Opt> optsOf(List<String> values) => [for (final v in values) Opt(v, v)];

/// One field of a form. [name] is the website's form field name.
class F {
  const F(
    this.name,
    this.label, {
    this.type = FieldType.text,
    this.options = const [],
    this.required = false,
    this.initial,
    this.hint,
    this.extensions = const [],
    this.width = 1,
  });

  const F.heading(this.label)
      : name = '',
        type = FieldType.heading,
        options = const [],
        required = false,
        initial = null,
        hint = null,
        extensions = const [],
        width = 2;

  final String name;
  final String label;
  final FieldType type;
  final List<Opt> options;
  final bool required;

  /// Starting value: String, bool, `List<String>` (multiSelect) or
  /// `Map<String, String>` (amounts: option value → amount).
  final Object? initial;
  final String? hint;

  /// For files: allowed extensions.
  final List<String> extensions;

  /// 1 = half the dialog width, 2 = full width.
  final int width;
}

/// Shows a form; [onSubmit] sends it and returns the server answer. The
/// dialog stays open with the server's validation messages if it fails.
/// Returns true when saved.
Future<bool> showFormDialog(
  BuildContext context, {
  required String title,
  required List<F> fields,
  required Future<Map<String, dynamic>> Function(Map<String, dynamic> values, List<UploadFile> files) onSubmit,
  String submitLabel = 'Save',
  double width = 640,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (c) => _FormDialog(title: title, fields: fields, onSubmit: onSubmit, submitLabel: submitLabel, width: width),
  );
  return ok == true;
}

class _FormDialog extends StatefulWidget {
  const _FormDialog({required this.title, required this.fields, required this.onSubmit, required this.submitLabel, required this.width});
  final String title;
  final List<F> fields;
  final Future<Map<String, dynamic>> Function(Map<String, dynamic>, List<UploadFile>) onSubmit;
  final String submitLabel;
  final double width;

  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  final _values = <String, Object?>{};
  final _controllers = <String, TextEditingController>{};
  Map<String, List<String>> _errors = {};
  String? _message;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    for (final f in widget.fields) {
      switch (f.type) {
        case FieldType.checkbox:
          _values[f.name] = f.initial == null ? false : boolOf(f.initial);
        case FieldType.multiSelect:
          _values[f.name] = <String>{for (final v in (f.initial as Iterable? ?? const [])) '$v'};
        case FieldType.amounts:
          final init = f.initial as Map? ?? const {};
          for (final o in f.options) {
            _controllers['${f.name}[${o.value}]'] = TextEditingController(text: strOf(init[o.value]));
          }
        case FieldType.select:
          final v = f.initial == null ? null : '${f.initial}';
          _values[f.name] = f.options.any((o) => o.value == v) ? v : null;
        case FieldType.file || FieldType.heading:
          break;
        default:
          _controllers[f.name] = TextEditingController(text: strOf(f.initial));
      }
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  String? _errorFor(String name) {
    final dotted = name.replaceAll('[', '.').replaceAll(']', '');
    final list = _errors[name] ?? _errors[dotted];
    return list?.join(' ');
  }

  Future<void> _submit() async {
    final values = <String, dynamic>{};
    final files = <UploadFile>[];
    final missing = <String, List<String>>{};
    for (final f in widget.fields) {
      switch (f.type) {
        case FieldType.heading:
          continue;
        case FieldType.checkbox:
          values[f.name] = _values[f.name] == true;
        case FieldType.multiSelect:
          values[f.name] = (_values[f.name] as Set<String>).toList();
          if (f.required && (values[f.name] as List).isEmpty) missing[f.name] = ['Choose at least one.'];
        case FieldType.select:
          values[f.name] = _values[f.name];
          if (f.required && values[f.name] == null) missing[f.name] = ['Required.'];
        case FieldType.file:
          final path = _values[f.name] as String?;
          if (path != null) files.add(UploadFile(f.name, path));
          if (f.required && path == null) missing[f.name] = ['Choose a file.'];
        case FieldType.amounts:
          values[f.name] = {
            for (final o in f.options) o.value: _controllers['${f.name}[${o.value}]']!.text.replaceAll(',', '').trim(),
          };
        default:
          final text = _controllers[f.name]!.text.trim();
          values[f.name] = f.type == FieldType.number ? text.replaceAll(',', '') : text;
          if (f.required && text.isEmpty) missing[f.name] = ['Required.'];
      }
    }
    if (missing.isNotEmpty) {
      setState(() {
        _errors = missing;
        _message = 'Please fill in the required fields.';
      });
      return;
    }
    setState(() {
      _saving = true;
      _errors = {};
      _message = null;
    });
    try {
      final res = await widget.onSubmit(values, files);
      if (!mounted) return;
      Navigator.pop(context, true);
      final msg = res['message'];
      showMessage(context, msg is String && msg.isNotEmpty ? msg : 'Saved.');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errors = e.errors;
        _message = e.errors.isEmpty ? e.details : e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final fieldWidth = (widget.width - 48 - 16) / 2;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: widget.width,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_message!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            Wrap(spacing: 16, runSpacing: 14, children: [
              for (final f in widget.fields)
                SizedBox(
                  width: f.width >= 2 || f.type == FieldType.amounts || f.type == FieldType.multiSelect || f.type == FieldType.multiline || f.type == FieldType.heading
                      ? widget.width - 48
                      : fieldWidth,
                  child: _field(f),
                ),
            ]),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(widget.submitLabel),
        ),
      ],
    );
  }

  InputDecoration _decoration(F f) => InputDecoration(
        labelText: f.required ? '${f.label} *' : f.label,
        hintText: f.hint,
        isDense: true,
        errorText: _errorFor(f.name),
        errorMaxLines: 3,
      );

  Widget _field(F f) {
    switch (f.type) {
      case FieldType.heading:
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(f.label, style: Theme.of(context).textTheme.titleSmall),
        );
      case FieldType.checkbox:
        return CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          dense: true,
          title: Text(f.label),
          subtitle: _errorFor(f.name) == null ? null : Text(_errorFor(f.name)!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          value: _values[f.name] == true,
          onChanged: (v) => setState(() => _values[f.name] = v ?? false),
        );
      case FieldType.select:
        return DropdownButtonFormField<String>(
          initialValue: _values[f.name] as String?,
          isExpanded: true,
          decoration: _decoration(f),
          items: [
            if (!f.required) const DropdownMenuItem<String>(value: null, child: Text('-')),
            for (final o in f.options) DropdownMenuItem(value: o.value, child: Text(o.label, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (v) => setState(() => _values[f.name] = v),
        );
      case FieldType.multiSelect:
        final set = _values[f.name] as Set<String>;
        return InputDecorator(
          decoration: _decoration(f),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final o in f.options)
              FilterChip(
                label: Text(o.label),
                selected: set.contains(o.value),
                onSelected: (v) => setState(() => v ? set.add(o.value) : set.remove(o.value)),
              ),
          ]),
        );
      case FieldType.amounts:
        return InputDecorator(
          decoration: _decoration(f),
          child: Wrap(spacing: 10, runSpacing: 10, children: [
            for (final o in f.options)
              SizedBox(
                width: 180,
                child: TextField(
                  controller: _controllers['${f.name}[${o.value}]'],
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                  decoration: InputDecoration(
                    labelText: o.label,
                    isDense: true,
                    errorText: _errorFor('${f.name}[${o.value}]'),
                  ),
                ),
              ),
          ]),
        );
      case FieldType.file:
        final path = _values[f.name] as String?;
        return InputDecorator(
          decoration: _decoration(f),
          child: Row(children: [
            Expanded(child: Text(path == null ? 'No file chosen' : path.split(RegExp(r'[\\/]')).last, overflow: TextOverflow.ellipsis)),
            if (path != null) IconButton(onPressed: () => setState(() => _values.remove(f.name)), icon: const Icon(Icons.clear, size: 18)),
            TextButton(
              onPressed: () async {
                final p = await pickFile(label: f.label, extensions: f.extensions);
                if (p != null) setState(() => _values[f.name] = p);
              },
              child: const Text('Choose...'),
            ),
          ]),
        );
      case FieldType.date:
        final c = _controllers[f.name]!;
        return TextField(
          controller: c,
          readOnly: true,
          decoration: _decoration(f).copyWith(suffixIcon: const Icon(Icons.calendar_month, size: 18)),
          onTap: () async {
            final initial = DateTime.tryParse(c.text) ?? DateTime.now();
            final picked = await showDatePicker(context: context, initialDate: initial, firstDate: DateTime(1900), lastDate: DateTime(2100));
            if (picked != null) setState(() => c.text = ymd(picked));
          },
        );
      case FieldType.time:
        final c = _controllers[f.name]!;
        return TextField(
          controller: c,
          readOnly: true,
          decoration: _decoration(f).copyWith(suffixIcon: const Icon(Icons.schedule, size: 18)),
          onTap: () async {
            final parts = c.text.split(':');
            final picked = await showTimePicker(
              context: context,
              initialTime: parts.length >= 2
                  ? TimeOfDay(hour: int.tryParse(parts[0]) ?? 9, minute: int.tryParse(parts[1]) ?? 0)
                  : const TimeOfDay(hour: 9, minute: 0),
            );
            if (picked != null) {
              setState(() => c.text = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}');
            }
          },
        );
      default:
        return TextField(
          controller: _controllers[f.name],
          obscureText: f.type == FieldType.password,
          maxLines: f.type == FieldType.multiline ? 4 : 1,
          keyboardType: f.type == FieldType.number ? const TextInputType.numberWithOptions(decimal: true) : null,
          inputFormatters: f.type == FieldType.number ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,\-]'))] : null,
          decoration: _decoration(f),
        );
    }
  }
}

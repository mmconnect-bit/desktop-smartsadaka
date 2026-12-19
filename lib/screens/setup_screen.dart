import 'package:material_ui/material_ui.dart';

import '../services/connectivity_service.dart';
import '../services/settings_store.dart';
import 'auth_frame.dart';

/// First launch: the address of this church's Smart Sadaka site.
class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key, required this.onSaved, this.initial, this.onCancel});
  final Future<void> Function(String baseUrl) onSaved;
  final String? initial;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return AuthFrame(
      width: 480,
      title: 'Connect your church',
      subtitle: "Enter the web address of your church's Smart Sadaka site. You will log in on the next screen.",
      footer: onCancel == null ? null : TextButton.icon(onPressed: onCancel, icon: const Icon(Icons.arrow_back, size: 18), label: const Text('Cancel')),
      child: BaseUrlForm(onSaved: onSaved, initial: initial, submitLabel: 'Continue'),
    );
  }
}

/// Address field that checks the site answers before saving it.
class BaseUrlForm extends StatefulWidget {
  const BaseUrlForm({super.key, required this.onSaved, this.initial, this.submitLabel = 'Save'});
  final Future<void> Function(String baseUrl) onSaved;
  final String? initial;
  final String submitLabel;

  @override
  State<BaseUrlForm> createState() => _BaseUrlFormState();
}

class _BaseUrlFormState extends State<BaseUrlForm> {
  late final _controller = TextEditingController(text: widget.initial ?? '');
  String? _error;
  bool _checking = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit({bool skipCheck = false}) async {
    final url = normalizeBaseUrl(_controller.text);
    if (url == null) {
      setState(() => _error = 'Enter an address like ilalasda.smartsadaka.co.tz');
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    final problem = skipCheck ? null : await checkSmartSadakaSite(url);
    if (!mounted) return;
    if (problem != null) {
      setState(() {
        _checking = false;
        _error = problem;
      });
      return;
    }
    _controller.text = url;
    await widget.onSaved(url);
    if (mounted) setState(() => _checking = false);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FieldLabel('Church site address'),
        TextField(
          controller: _controller,
          autofocus: true,
          enabled: !_checking,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            hintText: 'yourchurch.smartsadaka.co.tz',
            prefixIcon: const Icon(Icons.language, size: 20),
            errorText: _error,
            errorMaxLines: 3,
          ),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _checking ? null : _submit,
          icon: _checking
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.arrow_forward),
          label: Text(_checking ? 'Checking...' : widget.submitLabel),
        ),
        if (_error != null && !_checking)
          TextButton(
            onPressed: () => _submit(skipCheck: true),
            child: const Text('Use this address anyway (no internet now)'),
          ),
      ],
    );
  }
}

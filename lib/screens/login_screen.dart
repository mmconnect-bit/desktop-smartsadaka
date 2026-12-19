import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../app_state.dart';
import '../ui/theme.dart';
import 'auth_frame.dart';

/// Staff login: e-mail and password, then the 6-digit code sent by SMS/e-mail.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.onChangeSite});
  final VoidCallback onChangeSite;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _otp = TextEditingController();
  String? _challenge;
  String? _info;
  String? _error;
  bool _busy = false;
  bool _showPassword = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _otp.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your e-mail and password.');
      return;
    }
    await _run(() async {
      final res = await AppScope.read(context).api.submit('/api/v1/auth/login', fields: {
        'email': _email.text.trim(),
        'password': _password.text,
      });
      setState(() {
        _challenge = res['challenge'] as String?;
        _info = '${res['message'] ?? 'Enter the code sent to your phone/e-mail.'}';
        if (res['demo_otp'] != null) _otp.text = '${res['demo_otp']}';
      });
    });
  }

  Future<void> _verify() async {
    if (!RegExp(r'^\d{6}$').hasMatch(_otp.text.trim())) {
      setState(() => _error = 'Enter the 6-digit code.');
      return;
    }
    await _run(() async {
      final app = AppScope.read(context);
      final res = await app.api.submit('/api/v1/auth/verify-otp', fields: {
        'challenge': _challenge,
        'otp': _otp.text.trim(),
        'device_name': 'Smart Sadaka desktop (${Platform.localHostname})',
      });
      final token = res.remove('token') as String;
      await app.signedIn(token, res);
    });
  }

  Future<void> _run(Future<void> Function() call) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await call();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.details);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final otpStep = _challenge != null;
    final site = app.baseUrl.replaceFirst(RegExp(r'^https?://'), '');
    return AuthFrame(
      title: otpStep ? 'Enter your code' : 'Welcome back',
      subtitle: otpStep ? (_info ?? 'Enter the code sent to your phone/e-mail.') : 'Log in to $site with your Smart Sadaka account.',
      footer: otpStep
          ? TextButton.icon(
              onPressed: _busy ? null : () => setState(() {
                _challenge = null;
                _otp.clear();
                _error = null;
              }),
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Back'),
            )
          : TextButton.icon(onPressed: widget.onChangeSite, icon: const Icon(Icons.link, size: 18), label: const Text('Change church address')),
      child: AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (app.loginMessage != null && !otpStep) _Notice(app.loginMessage!),
          if (!otpStep) ...[
            const FieldLabel('E-mail'),
            TextField(
              controller: _email,
              autofocus: true,
              enabled: !_busy,
              autofillHints: const [AutofillHints.email],
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(hintText: 'you@church.org', prefixIcon: Icon(Icons.mail_outline, size: 20)),
            ),
            const SizedBox(height: 16),
            const FieldLabel('Password'),
            TextField(
              controller: _password,
              enabled: !_busy,
              obscureText: !_showPassword,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                hintText: 'Your password',
                prefixIcon: const Icon(Icons.lock_outline, size: 20),
                suffixIcon: IconButton(
                  tooltip: _showPassword ? 'Hide password' : 'Show password',
                  icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20),
                  onPressed: () => setState(() => _showPassword = !_showPassword),
                ),
              ),
              onSubmitted: (_) => _login(),
            ),
          ] else ...[
            const FieldLabel('Verification code'),
            TextField(
              controller: _otp,
              autofocus: true,
              enabled: !_busy,
              maxLength: 6,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 26, letterSpacing: 12, fontWeight: FontWeight.w700, color: Brand.ink),
              decoration: const InputDecoration(counterText: '', hintText: '••••••'),
              onSubmitted: (_) => _verify(),
            ),
          ],
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 14), child: _Notice(_error!)),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: _busy ? null : (otpStep ? _verify : _login),
            child: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(otpStep ? 'Verify and continue' : 'Log in'),
          ),
        ]),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Brand.bad.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(Brand.radius),
          border: Border.all(color: Brand.bad.withValues(alpha: 0.25)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.error_outline, size: 18, color: Brand.bad),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(color: Brand.bad, fontSize: 13))),
        ]),
      );
}

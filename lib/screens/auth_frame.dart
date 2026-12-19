import 'package:material_ui/material_ui.dart';

import '../ui/theme.dart';

/// Frame for the setup and login screens: ivory canvas with soft brand glows,
/// a centred card with a teal→gold line along the top (the web app's
/// .kz-edge), the logo tile and a serif title.
class AuthFrame extends StatelessWidget {
  const AuthFrame({super.key, required this.title, this.subtitle, required this.child, this.footer, this.width = 440});
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? footer;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(color: Brand.canvas),
        child: Stack(children: [
          const Positioned(right: -160, top: -200, child: _Glow(size: 620, color: Color(0x1F0F5C50))),
          const Positioned(left: -180, bottom: -220, child: _Glow(size: 560, color: Color(0x1AC9A23B))),
          Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 84,
                  height: 84,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: Brand.line),
                    boxShadow: [BoxShadow(color: Brand.primary.withValues(alpha: 0.16), blurRadius: 24, offset: const Offset(0, 10), spreadRadius: -6)],
                  ),
                  child: Image.asset('assets/sda_logo.jpg', fit: BoxFit.contain),
                ),
                const SizedBox(height: 16),
                Text.rich(
                  const TextSpan(children: [
                    TextSpan(text: 'smart', style: TextStyle(color: Brand.ink)),
                    TextSpan(text: 'sadaka', style: TextStyle(color: Brand.primary)),
                  ]),
                  style: const TextStyle(fontFamily: Brand.sans, fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -0.8, height: 1),
                ),
                const SizedBox(height: 6),
                const Text('CHURCH CONTRIBUTIONS',
                    style: TextStyle(fontFamily: Brand.sans, fontSize: 10.5, fontWeight: FontWeight.w600, letterSpacing: 2.4, color: Brand.muted)),
                const SizedBox(height: 26),
                Container(
                  width: width,
                  decoration: Brand.card().copyWith(
                    boxShadow: const [BoxShadow(color: Color(0x0F1B1D30), blurRadius: 32, offset: Offset(0, 12), spreadRadius: -4)],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Container(
                      height: 3,
                      decoration: const BoxDecoration(gradient: LinearGradient(colors: [Brand.primary, Color(0xFF2F7F6F), Brand.gold], stops: [0, 0.6, 1])),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(32, 28, 32, 28),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Text(title, style: Brand.title),
                        if (subtitle != null) ...[
                          const SizedBox(height: 6),
                          Text(subtitle!, style: const TextStyle(fontSize: 13.5, color: Brand.muted, height: 1.45)),
                        ],
                        const SizedBox(height: 22),
                        child,
                      ]),
                    ),
                  ]),
                ),
                if (footer != null) ...[const SizedBox(height: 14), footer!],
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.color});
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)])),
        ),
      );
}

/// Small uppercase label above a field (the web app's "label" utility).
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text.toUpperCase(), style: Brand.label),
      );
}

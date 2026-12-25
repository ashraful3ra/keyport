import 'package:flutter/material.dart';
import 'package:path_drawing/path_drawing.dart';

import '../data/os_logos.g.dart';
import '../theme.dart';

// Distributions without their own logo use the one they are based on.
const _family = {'rhel': 'rhel', 'fedora': 'fedora', 'debian': 'debian', 'ubuntu': 'ubuntu', 'suse': 'opensuse', 'arch': 'arch'};

OsLogoData? osLogo(String? os) {
  if (os == null || os.isEmpty) return null;
  final parts = os.split(':');
  final like = parts.length > 1 ? parts[1] : null;
  return osLogos[parts[0]] ?? (like != null ? osLogos[_family[like] ?? like] : null) ?? osLogos['linux'];
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.path, this.color);
  final String path;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = parseSvgPathData(path);
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.path != path || old.color != color;
}

class HostAvatar extends StatelessWidget {
  const HostAvatar({super.key, required this.color, this.os, this.size = 44, this.local = false});
  final Color color;
  final String? os;
  final double size;
  final bool local;

  @override
  Widget build(BuildContext context) {
    final logo = osLogo(os);
    final bg = logo != null ? Color(logo.color) : color;
    final light = bg.computeLuminance() > .45;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [bg, Color.lerp(bg, Colors.black, .3)!],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: .12)),
      ),
      alignment: Alignment.center,
      child: logo != null
          ? SizedBox.square(dimension: size * .52, child: CustomPaint(painter: _LogoPainter(logo.path, light ? Tone.c950 : Colors.white)))
          : Icon(local ? Icons.terminal_rounded : Icons.dns_rounded, color: Colors.white, size: size * .46),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.text, this.action});
  final IconData icon;
  final String title;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: Tone.c800,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Tone.c700),
                boxShadow: [BoxShadow(color: Brand.c500.withValues(alpha: .12), blurRadius: 40)],
              ),
              child: Icon(icon, color: Brand.c400, size: 34),
            ),
            const SizedBox(height: 20),
            Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Tone.c100)),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Tone.c300, height: 1.45)),
            if (action != null) ...[const SizedBox(height: 22), action!],
          ]),
        ),
      );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Text(text.toUpperCase(), style: const TextStyle(fontSize: 11.5, letterSpacing: .8, fontWeight: FontWeight.w700, color: Tone.c400)),
      );
}

class Card2 extends StatelessWidget {
  const Card2({super.key, required this.child, this.onTap, this.onLongPress, this.padding = const EdgeInsets.all(14)});
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Material(
        color: Tone.c800,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Tone.c700)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: onTap, onLongPress: onLongPress, child: Padding(padding: padding, child: child)),
      );
}

void toast(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<bool> confirm(BuildContext context, String title, String message, {String ok = 'Delete', bool danger = true}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message, style: const TextStyle(color: Tone.c300)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel', style: TextStyle(color: Tone.c300))),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: const Color(0xFFE5526F), foregroundColor: Colors.white, minimumSize: const Size(0, 40)) : null,
          onPressed: () => Navigator.pop(c, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r ?? false;
}

class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.controller, required this.label, this.autofocus = false, this.onSubmitted, this.validator});
  final TextEditingController controller;
  final String label;
  final bool autofocus;
  final ValueChanged<String>? onSubmitted;
  final FormFieldValidator<String>? validator;
  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _show = false;
  @override
  Widget build(BuildContext context) => TextFormField(
        controller: widget.controller,
        obscureText: !_show,
        autofocus: widget.autofocus,
        autocorrect: false,
        enableSuggestions: false,
        validator: widget.validator,
        onFieldSubmitted: widget.onSubmitted,
        decoration: InputDecoration(
          labelText: widget.label,
          suffixIcon: IconButton(
            icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 20, color: Tone.c300),
            onPressed: () => setState(() => _show = !_show),
          ),
        ),
      );
}

/// Fades and slides a child in, a little later for each [index], so lists
/// build up one row after another.
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({super.key, required this.child, this.index = 0, this.offset = 18});
  final Widget child;
  final int index;
  final double offset;
  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late final _a = CurvedAnimation(parent: _c, curve: Curves.easeOutCubic);

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 35 * widget.index.clamp(0, 12)), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _a,
        builder: (_, child) => Opacity(
          opacity: _a.value,
          child: Transform.translate(offset: Offset(0, widget.offset * (1 - _a.value)), child: child),
        ),
        child: widget.child,
      );
}

/// Soft rings spreading out from the child, shown while connecting.
class PulseRings extends StatefulWidget {
  const PulseRings({super.key, required this.child, required this.color});
  final Widget child;
  final Color color;
  @override
  State<PulseRings> createState() => _PulseRingsState();
}

class _PulseRingsState extends State<PulseRings> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
          for (final shift in [0.0, .5])
            Builder(builder: (_) {
              final t = (_c.value + shift) % 1;
              return Transform.scale(
                scale: 1 + t * 1.1,
                child: Opacity(
                  opacity: (1 - t) * .45,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: widget.color, width: 2)),
                  ),
                ),
              );
            }),
          child!,
        ]),
        child: widget.child,
      );
}

/// Pressing shrinks it a touch, like a physical button.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child});
  final Widget child;
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => setState(() => _down = true),
        onPointerUp: (_) => setState(() => _down = false),
        onPointerCancel: (_) => setState(() => _down = false),
        child: AnimatedScale(scale: _down ? .97 : 1, duration: const Duration(milliseconds: 120), child: widget.child),
      );
}

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

class BlitzStyle {
  static const mint = Color(0xFF10D4B0);
  static const mintDeep = Color(0xFF058975);
  static const amber = Color(0xFFDEA939);
  static const midnight = Color(0xFF091113);
  static const light = Color(0xFFF1F7F5);
  static const mutedDark = Color(0xFF8BAAB9);

  static bool dark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;
  static Color muted(BuildContext context) =>
      dark(context) ? mutedDark : const Color(0xFF566F77);
  static Color line(BuildContext context) =>
      dark(context) ? const Color(0xFF202C2E) : const Color(0xFFDBE7E4);
  static Color foreground(BuildContext context) =>
      dark(context) ? Colors.white : const Color(0xFF102522);
  static Color panel(BuildContext context) =>
      dark(context) ? const Color(0xFF10191C) : Colors.white;
  static Color panel2(BuildContext context) =>
      dark(context) ? const Color(0xFF141F22) : const Color(0xFFE9F3F0);
  static Color background(BuildContext context) =>
      dark(context) ? midnight : light;
  static LinearGradient cardGradient(BuildContext context, {bool glow = false}) {
    if (!dark(context)) {
      return const LinearGradient(
        begin: Alignment.topLeft, end: Alignment.bottomRight,
        colors: [Color(0xFFFFFFFF), Color(0xFFF0F8F5)],
      );
    }
    return glow ? const LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [Color(0xFF123B35), Color(0xFF0D2020), Color(0xFF11191B)],
      stops: [0, .52, 1],
    ) : const LinearGradient(
      begin: Alignment.topLeft, end: Alignment.bottomRight,
      colors: [Color(0xFF132321), Color(0xFF10191C), Color(0xFF10171A)],
      stops: [0, .37, 1],
    );
  }
}

class BlitzLogo extends StatelessWidget {
  const BlitzLogo({super.key, this.width = 83});
  final double width;
  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/branding/blitz_logo.svg',
    width: width, height: width * .36, fit: BoxFit.contain,
    alignment: Alignment.centerLeft, semanticsLabel: 'BLITZ',
    colorFilter: ColorFilter.mode(BlitzStyle.foreground(context), BlendMode.srcIn),
  );
}

class DemoPill extends StatelessWidget {
  const DemoPill({super.key, this.tiny = false});
  final bool tiny;
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(horizontal: tiny ? 7 : 12, vertical: 5),
    decoration: BoxDecoration(
      border: Border.all(color: BlitzStyle.amber.withAlpha(105)),
      borderRadius: BorderRadius.circular(50),
      color: BlitzStyle.amber.withAlpha(18),
    ),
    child: Text('● DEMO-MODUS', style: TextStyle(
      fontSize: tiny ? 8 : 9, fontWeight: FontWeight.w800,
      color: BlitzStyle.amber, letterSpacing: 1.2)),
  );
}

class BCard extends StatelessWidget {
  const BCard({super.key, required this.child, this.padding = const EdgeInsets.all(15),
    this.glow = false, this.onTap, this.borderColor});
  final Widget child;
  final EdgeInsets padding;
  final bool glow;
  final VoidCallback? onTap;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(21),
      gradient: BlitzStyle.cardGradient(context, glow: glow),
      border: Border.all(color: borderColor ?? BlitzStyle.line(context)),
      boxShadow: glow ? [
        BoxShadow(color: BlitzStyle.mint.withAlpha(8), blurRadius: 18, offset: const Offset(0, 8)),
      ] : null,
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(children: [
        // This soft radial glow is the defining teal gradient of the
        // customer's Base44 screenshots, not a flat colored material card.
        Positioned.fill(child: IgnorePointer(child: DecoratedBox(
          decoration: BoxDecoration(gradient: RadialGradient(
            center: const Alignment(-0.86, -0.93),
            radius: glow ? 1.32 : 1.82,
            colors: BlitzStyle.dark(context)
                ? [
                    BlitzStyle.mint.withAlpha(glow ? 29 : 9),
                    BlitzStyle.mint.withAlpha(glow ? 5 : 0),
                    Colors.transparent,
                  ]
                : [
                    BlitzStyle.mint.withAlpha(glow ? 18 : 8),
                    Colors.transparent,
                    Colors.transparent,
                  ],
          )),
        ))),
        Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(20),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ]),
    ),
  );
}

class BButton extends StatelessWidget {
  const BButton({super.key, required this.label, this.icon, this.onPressed,
    this.filled = true, this.compact = false});
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool filled;
  final bool compact;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: compact ? 38 : 48,
    child: Material(
      color: filled ? BlitzStyle.mint : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(compact ? 11 : 13),
        side: BorderSide(color: filled ? BlitzStyle.mint : BlitzStyle.line(context)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(compact ? 11 : 13),
        onTap: onPressed,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16),
          child: Row(
            mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: compact ? 15 : 18,
                  color: filled ? const Color(0xFF00231F) : BlitzStyle.foreground(context)),
                const SizedBox(width: 7),
              ],
              Flexible(child: Text(label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: compact ? 11 : 13, fontWeight: FontWeight.w800,
                  color: filled ? const Color(0xFF00231F) : BlitzStyle.foreground(context)))),
            ],
          ),
        ),
      ),
    ),
  );
}

class BSegment extends StatelessWidget {
  const BSegment({super.key, required this.labels, required this.selected, required this.onSelected});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;
  @override
  Widget build(BuildContext context) => Container(
    height: 40,
    decoration: BoxDecoration(
      color: BlitzStyle.panel(context),
      border: Border.all(color: BlitzStyle.line(context)),
      borderRadius: BorderRadius.circular(14),
    ),
    padding: const EdgeInsets.all(3),
    child: Row(children: [
      for (var i = 0; i < labels.length; i++)
        Expanded(child: GestureDetector(
          onTap: () => onSelected(i),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: i == selected ? BlitzStyle.panel2(context) : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Text(labels[i], maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, fontWeight: i == selected ? FontWeight.w800 : FontWeight.w500,
                color: i == selected ? BlitzStyle.foreground(context) : BlitzStyle.muted(context))),
          ),
        )),
    ]),
  );
}

class BHeading extends StatelessWidget {
  const BHeading(this.title, {super.key, this.subtitle});
  final String title;
  final String? subtitle;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(title, style: TextStyle(fontSize: 19, height: 1.24,
      fontWeight: FontWeight.w800, letterSpacing: -.65, color: BlitzStyle.foreground(context))),
    if (subtitle != null) ...[
      const SizedBox(height: 5),
      Text(subtitle!, style: TextStyle(fontSize: 11, color: BlitzStyle.muted(context))),
    ],
  ]);
}

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
    style: TextStyle(color: BlitzStyle.muted(context), fontSize: 9,
      letterSpacing: 1.45, fontWeight: FontWeight.w800));
}

class BNotice extends StatelessWidget {
  const BNotice(this.text, {super.key, this.warning = false, this.icon = Icons.info_outline});
  final String text;
  final bool warning;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
    decoration: BoxDecoration(
      color: warning ? BlitzStyle.amber.withAlpha(16) : BlitzStyle.panel(context),
      border: Border.all(color: warning ? BlitzStyle.amber.withAlpha(75) : BlitzStyle.line(context)),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(children: [
      Icon(icon, size: 15, color: warning ? BlitzStyle.amber : BlitzStyle.muted(context)),
      const SizedBox(width: 9),
      Expanded(child: Text(text, style: TextStyle(fontSize: 10.5, height: 1.45,
        color: warning ? BlitzStyle.amber : BlitzStyle.muted(context)))),
    ]),
  );
}

class BDot extends StatelessWidget {
  const BDot({super.key, this.color = BlitzStyle.mint, this.size = 7});
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size, height: size,
    decoration: BoxDecoration(color: color, shape: BoxShape.circle),
  );
}

class StatLabel extends StatelessWidget {
  const StatLabel(this.label, this.value, {super.key, this.big = false, this.unit = ''});
  final String label;
  final String value;
  final bool big;
  final String unit;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Eyebrow(label),
      const SizedBox(height: 7),
      Text.rich(TextSpan(children: [
        TextSpan(text: value, style: TextStyle(fontSize: big ? 22 : 15, fontWeight: FontWeight.w800,
          color: BlitzStyle.foreground(context))),
        TextSpan(text: unit, style: TextStyle(fontSize: 10, color: BlitzStyle.muted(context))),
      ])),
    ],
  );
}

void demoToast(BuildContext context, String action) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating,
    content: Text(action + ' – Demo ohne echte Hardware-Kommunikation'),
  ));
}

class GlowBackground extends StatelessWidget {
  const GlowBackground({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: BlitzStyle.dark(context)
        ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFF071C1A), Color(0xFF091113), Color(0xFF091113)],
            stops: [0, .32, 1])
        : const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
            colors: [Color(0xFFE4F5EE), Color(0xFFF3F8F6), Color(0xFFF3F8F6)],
            stops: [0, .32, 1]),
    ),
    child: child,
  );
}

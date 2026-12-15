import 'package:material_ui/material_ui.dart';

/// Small helpers for the slightly 3D, colourful look: soft coloured shadows,
/// a light top highlight and gentle gradients. Pure Flutter painting, so it
/// costs nothing extra to ship.
class Depth {
  const Depth._();

  static Color lighten(Color c, [double amount = 0.18]) =>
      Color.lerp(c, const Color(0xFFFFFFFF), amount)!;
  static Color darken(Color c, [double amount = 0.18]) =>
      Color.lerp(c, const Color(0xFF000000), amount)!;

  static List<BoxShadow> shadow(Color c, {double strength = 1}) => [
        BoxShadow(color: c.withValues(alpha: 0.28 * strength), blurRadius: 18 * strength, offset: Offset(0, 8 * strength)),
        BoxShadow(color: const Color(0xFF000000).withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 2)),
      ];

  static LinearGradient gradient(Color c) => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [lighten(c, 0.12), darken(c, 0.12)],
      );
}

/// A raised, gradient-filled panel with a glossy top edge.
class Raised3D extends StatelessWidget {
  const Raised3D({
    super.key,
    required this.child,
    this.color,
    this.colors,
    this.radius = 22,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
  });
  final Widget child;
  final Color? color;
  final List<Color>? colors;
  final double radius;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final base = color ?? Theme.of(context).colorScheme.primary;
    final gradient = colors == null
        ? Depth.gradient(base)
        : LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors!);
    final r = BorderRadius.circular(radius);
    return Container(
      decoration: BoxDecoration(borderRadius: r, gradient: gradient, boxShadow: Depth.shadow(colors?.last ?? base)),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: r,
          onTap: onTap,
          child: Stack(children: [
            // glossy highlight on the top half
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: r,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.center,
                      colors: [const Color(0xFFFFFFFF).withValues(alpha: 0.22), const Color(0x00FFFFFF)],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: padding,
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Color(0xFFFFFFFF)),
                child: IconTheme.merge(data: const IconThemeData(color: Color(0xFFFFFFFF)), child: child),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// A round icon "bubble" with a gradient, a soft shadow and a shine.
class Bubble3D extends StatelessWidget {
  const Bubble3D({super.key, required this.icon, required this.color, this.size = 44});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.35, -0.45),
          radius: 0.95,
          colors: [Depth.lighten(color, 0.35), color, Depth.darken(color, 0.25)],
          stops: const [0, 0.55, 1],
        ),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: size * 0.3, offset: Offset(0, size * 0.12)),
        ],
      ),
      child: Icon(icon, color: const Color(0xFFFFFFFF), size: size * 0.52),
    );
  }
}

/// A square module tile: coloured bubble icon on a white raised card.
class Tile3D extends StatelessWidget {
  const Tile3D({super.key, required this.icon, required this.label, required this.color, this.onTap, this.large = false});
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final r = BorderRadius.circular(20);
    return Container(
      decoration: BoxDecoration(
        borderRadius: r,
        color: t.colorScheme.surface,
        gradient: dark
            ? null
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [const Color(0xFFFFFFFF), Depth.lighten(color, 0.93)],
              ),
        border: Border.all(color: color.withValues(alpha: dark ? 0.45 : 0.18)),
        boxShadow: Depth.shadow(color, strength: 0.7),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: r,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Bubble3D(icon: icon, color: color, size: large ? 58 : 46),
              const SizedBox(height: 8),
              Text(label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }
}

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
            child: ShrinkToFit(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
              Bubble3D(icon: icon, color: color, size: large ? 58 : 46),
              const SizedBox(height: 8),
              Text(label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15),
                  overflow: TextOverflow.ellipsis,
                  style: t.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Centres [child] and makes it a little smaller when it is too tall for its
/// box (long Urdu labels, large text), instead of cutting it off.
class ShrinkToFit extends StatelessWidget {
  const ShrinkToFit({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (c, box) => Center(
          child: FittedBox(fit: BoxFit.scaleDown, child: SizedBox(width: box.maxWidth, child: child)),
        ),
      );
}

/// The app's top bar: a glossy gradient with rounded lower corners and a soft
/// coloured shadow. Used on every screen except the home screen (which has
/// its own header) and search (which puts a text box in the bar).
class ZAppBar extends StatelessWidget implements PreferredSizeWidget {
  const ZAppBar({super.key, this.title, this.actions, this.bottom, this.leading, this.titleSpacing, this.colors});
  final Widget? title;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final Widget? leading;
  final double? titleSpacing;

  /// Gradient colours; defaults to the brand header gradient.
  final List<Color>? colors;

  static const radius = Radius.circular(22);

  @override
  Size get preferredSize => Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final dark = t.brightness == Brightness.dark;
    final cs = colors ?? const [Color(0xFF1249A8), Color(0xFF4F46E5), Color(0xFF7C3AED)];
    final grad = dark ? [for (final c in cs) Depth.darken(c, 0.35)] : cs;
    const white = Color(0xFFFFFFFF);
    return Theme(
      data: t.copyWith(
        tabBarTheme: t.tabBarTheme.copyWith(
          labelColor: white,
          unselectedLabelColor: white.withValues(alpha: 0.72),
          indicatorColor: white,
          dividerColor: const Color(0x00000000),
          labelStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      child: AppBar(
        title: title,
        actions: actions,
        bottom: bottom,
        leading: leading,
        titleSpacing: titleSpacing,
        foregroundColor: white,
        backgroundColor: const Color(0x00000000),
        surfaceTintColor: const Color(0x00000000),
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: t.textTheme.titleLarge?.copyWith(color: white, fontWeight: FontWeight.w800),
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(bottom: radius)),
        flexibleSpace: Container(
          decoration: BoxDecoration(
            borderRadius: const BorderRadius.vertical(bottom: radius),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: grad),
            boxShadow: Depth.shadow(grad[1], strength: 0.8),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(bottom: radius),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.center,
                colors: [white.withValues(alpha: 0.16), white.withValues(alpha: 0)],
              ),
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

/// Fades and lifts its child into place once, for a smooth feel.
class Appear extends StatelessWidget {
  const Appear({super.key, required this.child, this.delay = 0});
  final Widget child;

  /// Extra delay as a share of the animation (0..1), to stagger cards.
  final double delay;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.of(context).disableAnimations) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + (delay * 300).round()),
      curve: Curves.easeOutCubic,
      builder: (c, v, ch) {
        final p = delay <= 0 ? v : ((v - delay) / (1 - delay)).clamp(0.0, 1.0);
        return Opacity(opacity: p, child: Transform.translate(offset: Offset(0, 14 * (1 - p)), child: ch));
      },
      child: child,
    );
  }
}

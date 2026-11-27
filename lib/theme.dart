import 'dart:ui' show FontFeature, ImageFilter;

import 'package:flutter/material.dart';

/// Colours used across the app. One bright accent on near-black, with frosted
/// glass controls floating over the camera.
abstract final class Palette {
  static const bg = Color(0xFF0A0A0C);
  static const surface = Color(0xFF16161A);
  static const surfaceHigh = Color(0xFF24242B);
  static const accent = Color(0xFFFFD60A);
  static const onAccent = Color(0xFF111111);
  static const level = Color(0xFF30D158);
  static const text = Colors.white;
  static const textDim = Color(0x99FFFFFF);
  static const stroke = Color(0x1FFFFFFF);
}

ThemeData buildTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: Palette.accent,
        brightness: Brightness.dark,
      ).copyWith(
        primary: Palette.accent,
        onPrimary: Palette.onAccent,
        surface: Palette.bg,
        onSurface: Palette.text,
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Palette.bg,
    splashFactory: InkSparkle.splashFactory,
    textTheme: Typography.whiteMountainView.apply(
      bodyColor: Palette.text,
      displayColor: Palette.text,
    ),
  );
}

/// Figures that keep their width, so changing numbers don't jiggle.
const tabular = [FontFeature.tabularFigures()];

/// Frosted-glass container.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.radius = 999,
    this.padding = EdgeInsets.zero,
    this.blur = true,
  });

  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;

  /// Blurring what's behind costs work on every frame. Turn it off over a
  /// plain background, where it looks the same anyway.
  final bool blur;

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    if (!blur) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: Palette.surface,
          borderRadius: r,
          border: Border.all(color: Palette.stroke),
        ),
        child: Padding(padding: padding, child: child),
      );
    }
    return ClipRRect(
      borderRadius: r,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0x66141418),
            borderRadius: r,
            border: Border.all(color: Palette.stroke),
          ),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// A short instruction or status shown in a glass chip.
class GlassPill extends StatelessWidget {
  const GlassPill(this.text, {super.key, this.icon, this.blur = true});
  final String text;
  final IconData? icon;
  final bool blur;

  @override
  Widget build(BuildContext context) => Glass(
    blur: blur,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: Palette.accent),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Palette.text,
              fontSize: 14,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.1,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Round glass button with an optional caption underneath.
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.label,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Glass(
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onPressed,
              child: SizedBox(
                width: 56,
                height: 56,
                child: Icon(
                  icon,
                  color: enabled
                      ? Palette.text
                      : Palette.textDim.withValues(alpha: 0.3),
                ),
              ),
            ),
          ),
        ),
        if (label != null) ...[
          const SizedBox(height: 6),
          Text(
            label!,
            style: TextStyle(
              fontSize: 12,
              color: enabled
                  ? Palette.textDim
                  : Palette.textDim.withValues(alpha: 0.3),
            ),
          ),
        ],
      ],
    );
  }
}

/// The main "add point" button: a white ring around an accent disc.
class ShutterButton extends StatelessWidget {
  const ShutterButton({super.key, required this.onPressed});
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return GestureDetector(
      onTap: onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 80,
        height: 80,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: enabled ? Colors.white : Colors.white30,
            width: 4,
          ),
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: enabled ? Palette.accent : Colors.white12,
          ),
          child: Icon(
            Icons.add_rounded,
            size: 36,
            color: enabled ? Palette.onAccent : Colors.white38,
          ),
        ),
      ),
    );
  }
}

/// Large, thin angle number with a smaller accent degree sign.
class AngleReadout extends StatelessWidget {
  const AngleReadout(
    this.degrees, {
    super.key,
    this.decimals = 1,
    this.size = 72,
    this.caption,
    this.dim = false,
    this.showDegree = true,
  });

  final double degrees;
  final int decimals;
  final double size;
  final String? caption;
  final bool dim;

  /// The ° sign. Off where the number has to fit inside something, like the
  /// level bubble.
  final bool showDegree;

  @override
  Widget build(BuildContext context) {
    final color = dim ? Palette.textDim : Palette.text;
    const shadow = [Shadow(blurRadius: 16, color: Colors.black54)];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: degrees.toStringAsFixed(decimals)),
              if (showDegree)
                TextSpan(
                  text: '°',
                  style: TextStyle(
                    color: Palette.accent,
                    fontWeight: FontWeight.w300,
                  ),
                ),
            ],
          ),
          style: TextStyle(
            fontSize: size,
            height: 1,
            fontWeight: FontWeight.w200,
            letterSpacing: -size * 0.03,
            color: color,
            fontFeatures: tabular,
            shadows: shadow,
          ),
        ),
        if (caption != null) ...[
          const SizedBox(height: 8),
          Text(
            caption!,
            style: const TextStyle(
              color: Palette.textDim,
              fontSize: 13,
              letterSpacing: 0.4,
              fontFeatures: tabular,
              shadows: shadow,
            ),
          ),
        ],
      ],
    );
  }
}

/// Floating glass tab bar.
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    required this.index,
    required this.onSelect,
    required this.items,
    this.blur = true,
  });

  final bool blur;
  final int index;
  final ValueChanged<int> onSelect;
  final List<(IconData, String)> items;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Center(
        heightFactor: 1,
        child: Glass(
          blur: blur,
          padding: const EdgeInsets.all(6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < items.length; i++)
                _NavItem(
                  icon: items[i].$1,
                  label: items[i].$2,
                  selected: i == index,
                  onTap: () => onSelect(i),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
        padding: EdgeInsets.symmetric(
          horizontal: selected ? 18 : 16,
          vertical: 12,
        ),
        decoration: BoxDecoration(
          color: selected ? Palette.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 22,
              color: selected ? Palette.onAccent : Palette.textDim,
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic,
              child: selected
                  ? Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        label,
                        style: const TextStyle(
                          color: Palette.onAccent,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'delfan_theme.dart';

/// Shared breakpoint separating the compact floating-bottom-pill shell from
/// the desktop floating-top-pill shell.
const double kCompactShellBreakpoint = 760.0;

/// Extra scroll clearance above the floating glass bottom nav pill
/// (60px pill + 10px bottom margin + 14px breathing room).
const double kFloatingBottomNavClearance = 84.0;

/// Total bottom scroll inset required to clear the floating glass pill dock
/// and any system navigation bar inset when the compact shell is active.
double floatingBottomNavPadding(BuildContext context) {
  if (MediaQuery.sizeOf(context).width >= kCompactShellBreakpoint) {
    return 0;
  }
  return kFloatingBottomNavClearance + MediaQuery.paddingOf(context).bottom;
}

/// Lightweight ambient obsidian canvas with subtle cyan & warm-amber halos.
/// Uses pure gradients (zero per-frame blur) so scrolling stays fast across
/// Linux, Windows, and low-end Android phones.
class ObsidianAmbientBackground extends StatelessWidget {
  const ObsidianAmbientBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: DelfanColors.canvas,
        gradient: RadialGradient(
          center: Alignment(-0.75, -0.85),
          radius: 1.25,
          colors: [
            Color(0x1438BDF8),
            Color(0x0007090E),
          ],
        ),
      ),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0.85, -0.55),
            radius: 1.15,
            colors: [
              Color(0x12F59E0B),
              Color(0x0007090E),
            ],
          ),
        ),
        child: child,
      ),
    );
  }
}

/// Smoked-glass pill/container used sparingly on persistent chrome (floating
/// nav pills, search pill, language switch, See All chips). When [onTap] is
/// provided, hover/ripple ink feedback paints above the tinted glass surface.
class ObsidianGlassPill extends StatelessWidget {
  const ObsidianGlassPill({
    super.key,
    required this.child,
    this.borderRadius = 999,
    this.padding,
    this.blurSigma = 16,
    this.color = DelfanColors.glassSurface,
    this.borderColor = DelfanColors.glassBorder,
    this.boxShadow,
    this.onTap,
  });

  final Widget child;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final double blurSigma;
  final Color color;
  final Color borderColor;
  final List<BoxShadow>? boxShadow;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final inner = padding != null
        ? Padding(padding: padding!, child: child)
        : child;
    final interactive = onTap != null
        ? Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: radius,
              onTap: onTap,
              child: inner,
            ),
          )
        : inner;

    final content = DecoratedBox(
      decoration: BoxDecoration(
        color: color,
        borderRadius: radius,
        border: Border.all(color: borderColor),
      ),
      child: interactive,
    );

    final clipped = blurSigma <= 0
        ? ClipRRect(borderRadius: radius, child: content)
        : ClipRRect(
            borderRadius: radius,
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
              child: content,
            ),
          );

    if (boxShadow == null || boxShadow!.isEmpty) {
      return clipped;
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: boxShadow,
      ),
      child: clipped,
    );
  }
}

/// Concept E thin cyan-to-amber playback progress indicator.
class ObsidianProgressBar extends StatelessWidget {
  const ObsidianProgressBar({
    super.key,
    required this.value,
    this.height = 3.5,
  });

  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final clamped = value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0x26FFFFFF)),
            if (clamped > 0)
              FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: clamped,
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        DelfanColors.accentCyan,
                        DelfanColors.accentAmber,
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

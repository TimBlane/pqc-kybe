import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:pqc_kybe/theme/cyber_theme.dart';

enum PrecisionCardVariant {
  normal,
  active,
  warning,
  success,
}

/// A Linear/Raycast-grade precision container featuring:
/// - 1px micro-glow linear gradient border (top-left highlight to bottom-right ambient)
/// - Inner subtle radial top-light highlight
/// - Optional backdrop filter blur
class PrecisionGlassCard extends StatelessWidget {
  final Widget child;
  final String? title;
  final Widget? trailing;
  final IconData? titleIcon;
  final PrecisionCardVariant variant;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final VoidCallback? onTap;

  const PrecisionGlassCard({
    super.key,
    required this.child,
    this.title,
    this.trailing,
    this.titleIcon,
    this.variant = PrecisionCardVariant.normal,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 12.0,
    this.onTap,
  });

  Gradient _buildBorderGradient() {
    switch (variant) {
      case PrecisionCardVariant.active:
        return LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            CyberTheme.neonCyan.withValues(alpha: 0.75),
            CyberTheme.quantumPurple.withValues(alpha: 0.35),
            Colors.white.withValues(alpha: 0.05),
          ],
          stops: const [0.0, 0.45, 1.0],
        );
      case PrecisionCardVariant.warning:
        return LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            CyberTheme.amberWarning.withValues(alpha: 0.85),
            CyberTheme.amberWarning.withValues(alpha: 0.3),
            Colors.white.withValues(alpha: 0.05),
          ],
          stops: const [0.0, 0.5, 1.0],
        );
      case PrecisionCardVariant.success:
        return LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            CyberTheme.emeraldGreen.withValues(alpha: 0.8),
            CyberTheme.neonCyan.withValues(alpha: 0.35),
            Colors.white.withValues(alpha: 0.05),
          ],
          stops: const [0.0, 0.45, 1.0],
        );
      case PrecisionCardVariant.normal:
        return LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.16),
            Colors.white.withValues(alpha: 0.03),
          ],
        );
    }
  }

  Color _getTitleAccentColor() {
    switch (variant) {
      case PrecisionCardVariant.active:
        return CyberTheme.neonCyan;
      case PrecisionCardVariant.warning:
        return CyberTheme.amberWarning;
      case PrecisionCardVariant.success:
        return CyberTheme.emeraldGreen;
      case PrecisionCardVariant.normal:
        return CyberTheme.neonCyan;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = trailing;

    final cardContent = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius - 1),
        gradient: const RadialGradient(
          center: Alignment(0.0, -0.9),
          radius: 1.4,
          colors: [
            Color(0xFF131B2A),
            Color(0xFF090E17),
          ],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 13, 16, 11),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      if (titleIcon != null) ...[
                        Icon(titleIcon, size: 15, color: _getTitleAccentColor()),
                        const SizedBox(width: 8),
                      ] else ...[
                        Container(
                          width: 3,
                          height: 13,
                          decoration: BoxDecoration(
                            color: _getTitleAccentColor(),
                            borderRadius: BorderRadius.circular(1.5),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Text(
                        title!,
                        style: CyberTheme.mono(
                          color: CyberTheme.textPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.9,
                        ),
                      ),
                    ],
                  ),
                  ?tr,
                ],
              ),
            ),
            Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    CyberTheme.borderSubtle.withValues(alpha: 0.9),
                    CyberTheme.borderSubtle.withValues(alpha: 0.2),
                  ],
                ),
              ),
            ),
          ],
          Padding(
            padding: padding,
            child: child,
          ),
        ],
      ),
    );

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(borderRadius),
          gradient: _buildBorderGradient(),
          boxShadow: variant == PrecisionCardVariant.active
              ? [
                  BoxShadow(
                    color: CyberTheme.neonCyan.withValues(alpha: 0.08),
                    blurRadius: 18,
                    spreadRadius: 1,
                  ),
                ]
              : null,
        ),
        padding: const EdgeInsets.all(1.0), // 1px precision border
        child: ClipRRect(
          borderRadius: BorderRadius.circular(borderRadius - 1),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: cardContent,
          ),
        ),
      ),
    );
  }
}

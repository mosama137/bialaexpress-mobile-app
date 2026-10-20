import 'package:flutter/material.dart';

/// Centralized color constants for the Tawseel app.
/// Per agents.md §9: no inline hex colors in feature widgets.
class AppColors {
  AppColors._();

  // ── Primary Palette ─────────────────────────────────────────────────────────
  static const Color primary = Color(0xFF8BC34A); // Main CTA, buttons, active
  static const Color primaryDark = Color(0xFF3E6A00); // Heading text, accents
  static const Color primaryDeep = Color(0xFF2D4E00); // Button label text
  static const Color primaryMuted = Color(0xFFC2C9B4); // Subtitle / light text
  static const Color primaryLightTint = Color(0xFFD7E8C3); // Light green background circle
  static const Color primaryGlow = Color(0x338BC34A); // 20% ambient glow
  static const Color primaryShadow = Color(0x1A8BC34A); // 10% depth glow
  static const Color brand = Color(0xFF90C14C); // Logo green — wordmark text only

  // ── Background & Surface ───────────────────────────────────────────────────
  static const Color white = Color(0xFFFFFFFF);
  static const Color white70 = Color(0xB3FFFFFF); // Colors.white70 equivalent
  static const Color black = Color(0xFF000000); // Shadow / scrim base
  static const Color transparent = Color(0x00000000);
  static const Color surface = Color(0xFFFBF9F9);
  static const Color background = Color(0xFFF5F3F3);
  static const Color primaryFaintTint = Color(0xFFF0F7E8); // Faint green pill background
  static const Color shopSurface = Color(0xFFF4F9ED); // Pale green shop-entry page

  // ── Text ──────────────────────────────────────────────────────────────────
  static const Color textPrimary = Color(0xFF1B1C1C);
  static const Color textSecondary = Color(0xFF424939);

  // ── UI Elements ───────────────────────────────────────────────────────────
  static const Color inactive = Color(0xFFE3E2E2); // Inactive dot indicators
  static const Color border = Color(0xFFEFEDED);
  static const Color error = Color(0xFFD32F2F);
  static const Color errorDark = Color(0xFFB71C1C); // Red labels on tinted error surfaces
  static const Color errorBorder = Color(0xFFEF9A9A); // Light red field border on validation error
  static const Color secondary = Color(0xFF757575);
  static const Color warning = Color(0xFFFFA000); // Pending status
  static const Color success = Color(0xFF4CAF50); // Positive / delivered status
  static const Color busy = Color(0xFFE65100); // Driver "busy" state (orange)
  static const Color neutralDark = Color(0xFF333333); // Neutral dark label text
  static const Color olive = Color(0xFF737A67); // Muted olive-grey text / borders (driver UI)
  static const Color shimmerBase = Color(0xFFE4E4E4); // Skeleton loader base
  static const Color shimmerHighlight = Color(0xFFF6F6F6); // Skeleton loader highlight sweep

  // ── Onboarding Floating Accents ───────────────────────────────────────────
  static const Color floatDark = Color(0xFF3E6A00); // Speed line dark
  static const Color floatLight = Color(0xFFB2F094); // Speed line light
  static const Color floatAccent = Color(0xFFB9F474); // Blurred dot
}

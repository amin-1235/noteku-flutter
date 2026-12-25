import 'package:flutter/material.dart';

/// Central palette for NoteKu. The app uses pastel purple as its identity.
class AppColors {
  AppColors._();

  static const Color primary = Color(0xFF7C3AED);
  static const Color primaryDark = Color(0xFF5B21B6);
  static const Color primaryLight = Color(0xFFA78BFA);
  static const Color pastel = Color(0xFFF5F3FF);
  static const Color lavender = Color(0xFFEDE9FE);

  static const Color accent = Color(0xFFFBBF24);
  static const Color green = Color(0xFF10B981);
  static const Color blue = Color(0xFF3B82F6);
  static const Color pink = Color(0xFFEC4899);
  static const Color orange = Color(0xFFF59E0B);
  static const Color teal = Color(0xFF14B8A6);
  static const Color red = Color(0xFFEF4444);

  static const Color textDark = Color(0xFF1F1235);
  static const Color textMuted = Color(0xFF7A7592);

  static const Color lightBackground = Color(0xFFFAF9FF);
  static const Color lightSurface = Colors.white;
  static const Color darkBackground = Color(0xFF100D1B);
  static const Color darkSurface = Color(0xFF191426);
  static const Color darkInput = Color(0xFF221C34);

  /// Colors offered when creating or editing a course.
  static const List<Color> coursePalette = <Color>[
    primary,
    blue,
    green,
    orange,
    pink,
    teal,
    Color(0xFF6366F1),
    Color(0xFFEF4444),
  ];

  /// Parses `#RRGGBB` or `#AARRGGBB` into a [Color].
  static Color fromHex(String hex, {Color fallback = primary}) {
    var value = hex.trim().replaceFirst('#', '');
    if (value.length == 6) value = 'FF$value';
    if (value.length != 8) return fallback;
    final parsed = int.tryParse(value, radix: 16);
    return parsed == null ? fallback : Color(parsed);
  }

  /// Converts a [Color] to `#RRGGBB`.
  static String toHex(Color color) {
    final rgb = color.toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  /// A translucent variant of [color] that adapts to both light and dark mode.
  static Color soft(Color color, {double alpha = 0.12}) {
    return color.withValues(alpha: alpha);
  }
}

import 'package:flutter/material.dart';

/// أشكال الودجت بالترتيب: كل ١٠٠ نقطة تفتح الشكل التالي.
/// نفس المعرّفات في index.html و SanadWidgetProvider.kt و SanadWidget.swift
enum WidgetTheme {
  classic('كريمي كلاسيكي', Color(0xFFFFFCF7), Color(0xFFC5A059), Color(0xFF1F2D27), Color(0xFF1B5E4A)),
  emerald('الزمرد الليلي', Color(0xFF164939), Color(0xFFC5A059), Color(0xFFFAF7F0), Color(0xFFF7E7C4)),
  gold('الذهب الأندلسي', Color(0xFFF6EBD0), Color(0xFF9C7B37), Color(0xFF1F2D27), Color(0xFF1B5E4A)),
  turquoise('الفيروز', Color(0xFF0D4F5D), Color(0xFF8FD3CF), Color(0xFFF2FBFA), Color(0xFFCDEFEA)),
  night('الليل الملكي', Color(0xFF151C42), Color(0xFFE3C27A), Color(0xFFFBF6E9), Color(0xFFF3DDA6));

  final String label;
  final Color background;
  final Color border;
  final Color text;
  final Color accent;
  const WidgetTheme(this.label, this.background, this.border, this.text, this.accent);

  static const int pointsPerTheme = 100;

  int get requiredPoints => index * pointsPerTheme;

  /// أعلى شكل مفتوح بهذا العدد من النقاط.
  static WidgetTheme forPoints(int points) =>
      values[(points ~/ pointsPerTheme).clamp(0, values.length - 1).toInt()];
}

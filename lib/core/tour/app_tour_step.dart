import 'package:flutter/material.dart';

/// The spotlight shape drawn around a step's target widget.
enum TourShape { circle, roundedRect }

/// One stop of a screen tour: the widget to spotlight (via [targetKey], a
/// [GlobalKey] already attached to that widget in the screen's build
/// method) plus the title/description shown in its tooltip card.
class AppTourStep {
  final GlobalKey targetKey;
  final String title;
  final String description;
  final TourShape shape;
  final double borderRadius;

  /// Prefers below (`true`) or above (`false`) when a readable card fits.
  /// Leave null to choose the roomier side. If neither side has enough room,
  /// the card uses the safe content area and may partly cover the target.
  final bool? preferBelow;

  const AppTourStep({
    required this.targetKey,
    required this.title,
    required this.description,
    this.shape = TourShape.roundedRect,
    this.borderRadius = 16,
    this.preferBelow,
  });
}

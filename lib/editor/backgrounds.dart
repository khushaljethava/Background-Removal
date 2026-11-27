import 'package:flutter/painting.dart';

/// Preset gradient backgrounds (`BackgroundLayer.gradientIndex`).
const kBackgroundGradients = <(String, Gradient)>[
  (
    'Studio',
    RadialGradient(colors: [Color(0xFFF7F7F7), Color(0xFFA0A0A0)], radius: 0.9)
  ),
  (
    'Peach',
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFFF9A9E), Color(0xFFFAD0C4)])
  ),
  (
    'Lavender',
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFA18CD1), Color(0xFFFBC2EB)])
  ),
  (
    'Mint',
    LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF84FAB0), Color(0xFF8FD3F4)])
  ),
  (
    'Sunset',
    LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFF6D365), Color(0xFFFDA085)])
  ),
  (
    'Ocean',
    LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF30CFD0), Color(0xFF330867)])
  ),
];

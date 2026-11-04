import 'package:flutter/material.dart';

/// A small "verified" checkmark badge shown next to a user's name once their
/// identity has been verified via a Philippine government ID.
class VerifiedBadge extends StatelessWidget {
  /// Badge size in logical pixels.
  final double size;

  /// Badge color (different screens use different accent colors).
  final Color color;

  const VerifiedBadge({
    super.key,
    this.size = 16,
    this.color = const Color(0xFF00B4D8),
  });

  @override
  Widget build(BuildContext context) {
    return Icon(
      Icons.verified_rounded,
      color: color,
      size: size,
      semanticLabel: 'ID Verified',
    );
  }
}

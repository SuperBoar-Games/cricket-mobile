/// The surface in the colours of a team, on which its franchise and its career are told.
library;

import 'package:material_ui/material_ui.dart';

import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';

/// A surface in a team's colours, with its shirt cut off by the right edge.
class TeamSurface extends StatelessWidget {
  const TeamSurface({super.key, required this.jersey, this.emblem, required this.onTap, required this.child, this.shirt = 150, this.label});
  final String jersey;
  final String? emblem, label;
  final VoidCallback? onTap;
  final double shirt;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final (:deep, :far) = teamColours(jersey);
    // Large text needs the room more than the shirt does.
    final shirt = this.shirt / MediaQuery.textScalerOf(context).scale(1).clamp(1, 2);
    return Press(
      onTap: onTap,
      label: label,
      color: deep,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [far, deep]),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -shirt * 0.2,
              top: 14,
              child: Shirt(jersey, emblem, size: shirt),
            ),
            Padding(padding: EdgeInsets.fromLTRB(16, 16, shirt * 0.72, 16), child: child),
          ],
        ),
      ),
    );
  }
}

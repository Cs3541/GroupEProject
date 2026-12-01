
import 'package:flutter/material.dart';
import 'package:stress_free/models/theme_manager.dart';

class NavCard extends StatelessWidget {
  final VoidCallback onPressed;
  final String title;

  const NavCard({
    required this.onPressed,
    required this.title,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final palette = ThemeManager.instance.currentPalette;

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      color: palette.secondary,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            vertical: 80,
            horizontal: 24,
          ),
          child: Text(
            title,
            style: TextStyle(
              fontSize: 36,
              fontWeight: FontWeight.bold,
              color: palette.textColor,
            ),
          ),
        ),
      ),
    );
  }
}

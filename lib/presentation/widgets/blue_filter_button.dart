import 'package:flutter/material.dart';

class BlueFilterButton extends StatelessWidget {
  const BlueFilterButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.height = 38,
    this.showChevron = true,
  });

  final String label;
  final VoidCallback onTap;
  final IconData? icon;
  final double height;
  final bool showChevron;

  @override
  Widget build(BuildContext context) {
    const color = Color(0xFF1E88E5);

    return SizedBox(
      width: double.infinity,
      height: height,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: const BorderSide(color: color, width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          padding: const EdgeInsets.symmetric(horizontal: 12),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (icon != null)
              Align(
                alignment: Alignment.centerLeft,
                child: Icon(icon, size: 17, color: color),
              ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: showChevron || icon != null ? 24 : 0,
              ),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w500,
                  height: 1,
                ),
              ),
            ),
            // if (showChevron)
            //   const Align(
            //     alignment: Alignment.centerRight,
            //     child: Icon(
            //       Icons.keyboard_arrow_down_rounded,
            //       size: 26,
            //       color: color,
            //     ),
            //   ),
          ],
        ),
      ),
    );
  }
}

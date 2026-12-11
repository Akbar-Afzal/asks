// ASKS — Shared large button (Step 3)
// Guide ke mutabiq dukaandaron ke liye bade buttons. Har screen yahi
// button istemal karti hai taake size ek jaisa rahe.
// UI pass: optional icon aur rang (paper Req. 18 "Icons", "Simple colors").

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class BigButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final IconData? icon;

  /// Background colour; the theme's green when null.
  final Color? color;

  const BigButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.icon,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final child = loading
        ? const SizedBox(
            height: 28,
            width: 28,
            child: CircularProgressIndicator(strokeWidth: 3),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 26),
                const SizedBox(width: 10),
              ],
              Flexible(
                child:
                    Text(label, overflow: TextOverflow.ellipsis, maxLines: 1),
              ),
            ],
          );
    return SizedBox(
      height: 64,
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          textStyle: Theme.of(context)
              .textTheme
              .titleLarge!
              .copyWith(fontSize: 22, fontWeight: FontWeight.w600),
        ),
        child: child,
      ),
    );
  }
}

/// Dashboard tile: a big icon over a short word, in its own colour.
class ActionTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback? onPressed;

  const ActionTile({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 92,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.isDark
              ? Color.lerp(color, const Color(0xFF101714), 0.78)
              : Color.lerp(color, Colors.white, 0.86),
          foregroundColor: AppColors.isDark
              ? Color.lerp(color, Colors.white, 0.45)
              : Color.lerp(color, Colors.black, 0.25),
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: color.withValues(alpha: 0.25)),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 26),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

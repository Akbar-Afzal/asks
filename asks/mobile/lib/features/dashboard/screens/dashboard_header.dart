// ASKS — Dashboard header: the ASKS logo, the shop's name and the person
// logged in, put together in one bar (user: "make the header more
// attractive, text, logo and owner indulge in with each other").
//
//   [logo]  ASKS · SMART KHATA
//           Ali Kiryana Store
//           (A) Good evening, Ali  [Owner]

import 'package:flutter/material.dart';

import 'package:asks/core/i18n/tr.dart';
import 'package:asks/core/theme/app_theme.dart';

/// The ASKS mark: a white rounded tile with a gradient open-book (Khata)
/// icon and a small amber rupee badge.
class AsksLogo extends StatelessWidget {
  const AsksLogo({super.key, this.size = 46});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size + 4,
      height: size + 4,
      child: Stack(children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(size * 0.3),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 8,
                  offset: Offset(0, 3)),
            ],
          ),
          child: ShaderMask(
            shaderCallback: (r) => AppColors.brandGradient.createShader(r),
            child: Icon(Icons.auto_stories_rounded,
                size: size * 0.62, color: Colors.white),
          ),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: size * 0.42,
            height: size * 0.42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.udhaar,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: Text('₨',
                style: TextStyle(
                    fontSize: size * 0.2,
                    height: 1,
                    fontWeight: FontWeight.w800,
                    color: Colors.white)),
          ),
        ),
      ]),
    );
  }
}

/// Title of the Dashboard app bar: logo, "ASKS · Smart Khata", shop name
/// and the person (initials, greeting, role).
class DashboardHeaderTitle extends StatelessWidget {
  const DashboardHeaderTitle({
    super.key,
    required this.shopName,
    required this.userName,
    required this.roleLabel,
    this.now,
  });

  final String? shopName;
  final String userName;
  final String roleLabel;
  final DateTime? now;

  static String greeting(DateTime t) => t.hour < 12
      ? 'Good morning'
      : t.hour < 17
          ? 'Good afternoon'
          : 'Good evening';

  static String initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    final first = parts.first.characters.first;
    final last = parts.length > 1 ? parts.last.characters.first : '';
    return (first + last).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final t = now ?? DateTime.now();
    return Row(children: [
      const AsksLogo(size: 40),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('ASKS · ${'Smart Khata'.tr}'.toUpperCase(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 1.4,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFFFD54F))),
            // A long shop name shrinks to fit instead of being cut.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(shopName ?? 'ASKS',
                  key: const Key('headerShopName'),
                  maxLines: 1,
                  style: const TextStyle(
                      fontSize: 17,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
            ),
            const SizedBox(height: 2),
            Row(children: [
              CircleAvatar(
                radius: 9,
                backgroundColor: Colors.white,
                child: Text(initials(userName),
                    style: const TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.seed)),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Tooltip(
                  message: '${greeting(t).tr}, $userName',
                  child: Text(userName,
                      key: const Key('headerUser'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white)),
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(roleLabel.tr,
                    key: const Key('headerRole'),
                    style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white)),
              ),
            ]),
          ],
        ),
      ),
    ]);
  }
}

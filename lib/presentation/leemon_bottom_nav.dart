import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/app_colors.dart';

class LeemonBottomNav extends StatelessWidget {
  const LeemonBottomNav({
    super.key,
    required this.currentIndex,
    required this.onChanged,
  });

  final int currentIndex;
  final ValueChanged<int> onChanged;

  static const _items = [
    _NavItem(
      iconInactive: 'assets/icons/chart-column-1.svg',
      iconActive: 'assets/icons/chart-column.svg',
      label: 'Продажи',
    ),

    _NavItem(
      iconInactive: 'assets/icons/wallet-1.svg',
      iconActive: 'assets/icons/wallet.svg',
      label: 'Касса',
    ),
    _NavItem(
      iconInactive: 'assets/icons/receipt-1.svg',
      iconActive: 'assets/icons/receipt.svg',
      label: 'Чеки',
    ),
    _NavItem(
      iconInactive: 'assets/icons/box-2-1.svg',
      iconActive: 'assets/icons/box-2.svg',
      label: 'Склад',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 18,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            for (int i = 0; i < _items.length; i++)
              Expanded(
                child: _BottomNavItemWidget(
                  item: _items[i],
                  isActive: i == currentIndex,
                  onTap: () => onChanged(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BottomNavItemWidget extends StatelessWidget {
  const _BottomNavItemWidget({
    required this.item,
    required this.isActive,
    required this.onTap,
  });

  final _NavItem item;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isActive
                  ? const Color(0xFFE8F0EA)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(14),
            ),
            child: SvgPicture.asset(
              isActive ? item.iconActive : item.iconInactive,
              width: 22,
              height: 22,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            item.label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: isActive
                  ? AppColors.primary
                  : const Color(0xFF74837A),
              fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem {
  const _NavItem({
    required this.iconInactive,
    required this.iconActive,
    required this.label,
  });

  final String iconInactive;
  final String iconActive;
  final String label;
}

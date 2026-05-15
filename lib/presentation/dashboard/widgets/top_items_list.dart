import 'package:flutter/material.dart';
import 'package:leemon_boss/core/theme/app_colors.dart';
import 'package:leemon_boss/presentation/dashboard/widgets/formaters.dart';
import '../../../domain/entities/top_category.dart';
import 'empty_stub.dart';


class TopItemsList extends StatelessWidget {
  const TopItemsList({super.key, required this.items});

  final List<TopCategory> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (items.isEmpty) {
      return const EmptyStub();
    }

    return Card(
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final item = items[index];

          return ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 4,
            ),
            leading: CircleAvatar(
              radius: 16,
              backgroundColor: Colors.grey.shade200,
              child: Text(
                '${index + 1}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: Colors.black87,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            title: Text(
              item.name,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
            subtitle: Text(
              '${item.percentage.toStringAsFixed(1)} % от общей выручки',
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFF69786F),
              ),
            ),
            trailing: Text(
              '${formatWithSpaces(item.revenue)} ₸',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          );
        },
      ),
    );
  }
}

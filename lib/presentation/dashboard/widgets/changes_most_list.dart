import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../domain/entities/recent_change.dart';

class ChangesMockList extends StatelessWidget {
  const ChangesMockList({super.key, required this.items});

  final List<RecentChange> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (items.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Text(
            'Нет последних изменений',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: const Color(0xFF66766D),
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }

    return Card(
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: items.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final item = items[index];
          final title = _mapEntity(item.entityType);
          final subtitle =
              '${_mapOperation(item.operation)} • ${_formatRecentDateTime(item.changedAt)}';

          IconData icon;
          switch (item.entityType) {
            case 'sale':
              icon = Icons.receipt_long_rounded;
              break;
            case 'store':
              icon = Icons.storefront_outlined;
              break;
            default:
              icon = Icons.sync_alt_rounded;
          }

          return ListTile(
            leading: CircleAvatar(
              radius: 18,
              backgroundColor: Colors.grey.shade200,
              child: Icon(icon, size: 20, color: Colors.black87),
            ),
            title: Text(
              title,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFF69786F),
              ),
            ),
          );
        },
      ),
    );
  }

  String _mapEntity(String value) {
    switch (value) {
      case 'sale':
        return 'Продажа';
      case 'refund':
        return 'Возврат';
      case 'product':
        return 'Товар';
      case 'account':
        return 'Счет';
      case 'customer':
        return 'Клиент';
      case 'expense_type':
        return 'Тип расхода';
      case 'pos':
        return 'Касса';
      default:
        return _formatTitleCase(value);
    }
  }

  String _mapOperation(String value) {
    switch (value) {
      case 'delete':
        return 'Удаление';
      case 'upsert':
        return 'Обновление';
      default:
        return _formatTitleCase(value);
    }
  }

  String _formatTitleCase(String value) {
    final words = value
        .replaceAll('_', ' ')
        .trim()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty);

    return words
        .map(
          (word) =>
              '${word[0].toUpperCase()}${word.substring(1).toLowerCase()}',
        )
        .join(' ');
  }

  String _formatRecentDateTime(DateTime value) {
    return DateFormat('d MMM. HH:mm', 'ru_RU').format(value.toLocal());
  }
}

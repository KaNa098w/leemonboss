// lib/features/dashboard/empty_stub.dart

import 'package:flutter/material.dart';

class EmptyStub extends StatelessWidget {
  const EmptyStub({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      height: 140,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE1E7E2)),
      ),
      child: Text(
        'Нет данных',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: const Color(0xFF66766D),
        ),
      ),
    );
  }
}

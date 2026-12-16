import 'package:flutter/material.dart';

enum SupplyEntryMode { manual, scanner, gallery }

Future<SupplyEntryMode?> chooseSupplyEntryMode(BuildContext context) =>
    showModalBottomSheet<SupplyEntryMode>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (_) => const SupplyEntrySheet(),
    );

class SupplyEntrySheet extends StatelessWidget {
  const SupplyEntrySheet({super.key});

  @override
  Widget build(BuildContext context) => Material(
    color: const Color(0xFFF5F7F5),
    borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
    clipBehavior: Clip.antiAlias,
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFBDC8C0),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Новая приёмка',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF173729),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Закрыть',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const Text(
              'Как вы хотите добавить товары?',
              style: TextStyle(fontSize: 14, color: Color(0xFF5D6A62)),
            ),
            const SizedBox(height: 20),
            _EntryCard(
              title: 'Фото из галереи',
              description: 'Выберите накладную и проверьте товары',
              icon: Icons.photo_library_outlined,
              primary: true,
              onTap: () => Navigator.pop(context, SupplyEntryMode.gallery),
            ),
            const SizedBox(height: 8),
            _EntryCard(
              title: 'Снять накладную',
              description: 'Сфотографируйте документ камерой',
              icon: Icons.document_scanner_outlined,
              onTap: () => Navigator.pop(context, SupplyEntryMode.scanner),
            ),
            const SizedBox(height: 8),
            _EntryCard(
              title: 'Добавить вручную',
              description: 'Выберите товары из каталога',
              icon: Icons.playlist_add_outlined,
              onTap: () => Navigator.pop(context, SupplyEntryMode.manual),
            ),
            const SizedBox(height: 16),
            const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.fact_check_outlined,
                  size: 20,
                  color: Color(0xFF5D6A62),
                ),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Данные можно изменить перед сохранением.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: Color(0xFF5D6A62),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.onTap,
    this.primary = false,
  });
  final String title, description;
  final IconData icon;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) => Material(
    color: primary ? const Color(0xFF173729) : Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(
        color: primary ? const Color(0xFF173729) : const Color(0xFFDEE5DF),
      ),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Icon(
                icon,
                size: 24,
                color:
                    primary ? const Color(0xFFF5E1B4) : const Color(0xFF173729),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: primary ? Colors.white : const Color(0xFF173729),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color:
                          primary
                              ? const Color(0xFFD6E2D9)
                              : const Color(0xFF5D6A62),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ExcludeSemantics(
              child: Icon(
                Icons.chevron_right_rounded,
                color: primary ? Colors.white : const Color(0xFF5D6A62),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

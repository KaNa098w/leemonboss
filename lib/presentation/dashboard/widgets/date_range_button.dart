import 'package:flutter/material.dart';

class DateRangeButton extends StatelessWidget {
  const DateRangeButton({
    super.key,
    required this.label,
    required this.onTap,
    this.isActive = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: const Color(0xFFF1F1F1),
            border: Border.all(
              color:
                  isActive ? const Color(0xFF153528) : const Color(0xFFF1F1F1),
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Positioned(
                left: 0,
                child: Icon(
                  Icons.calendar_today_outlined,
                  size: 15,
                  color: Color(0xFF163225),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 18),
                child: Text(
                  label,
                  softWrap: false,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Colors.black,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

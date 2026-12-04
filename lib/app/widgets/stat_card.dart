import 'package:flutter/material.dart';

import '../theme.dart';

class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.title,
    required this.value,
    this.unit,
    this.icon,
  });

  final String title;
  final String value;
  final String? unit;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final c = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Gap.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: c.primary),
                const SizedBox(width: Gap.xs),
              ],
              Flexible(child: Text(title, style: t.labelLarge, overflow: TextOverflow.ellipsis)),
            ]),
            const SizedBox(height: Gap.s),
            Text.rich(
              TextSpan(children: [
                TextSpan(text: value, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w600)),
                if (unit != null) TextSpan(text: ' $unit', style: t.bodyMedium),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

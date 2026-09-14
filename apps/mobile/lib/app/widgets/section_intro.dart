import 'package:flutter/material.dart';

import '../app_theme.dart';

/// The heading of a record screen in the «دفتر البيت» style: a small orange
/// icon square, a large title and one plain sentence. No inferred data.
class SectionIntro extends StatelessWidget {
  const SectionIntro({
    required this.title,
    required this.description,
    required this.icon,
    super.key,
  });
  final String title;
  final String description;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: BaytiColors.orangeSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: BaytiColors.orange, size: 22),
          ),
        ),
        const SizedBox(height: 12),
        Semantics(
          header: true,
          child: Text(
            title,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          description,
          style: const TextStyle(color: BaytiColors.muted, height: 1.6),
        ),
      ],
    ),
  );
}

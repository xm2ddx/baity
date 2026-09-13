import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../l10n/app_text.dart';
import '../domain/asset.dart';
import 'asset_labels.dart';

/// Shows only the loaded asset; identifiers remain in their dedicated section.
class AssetSummaryCard extends StatelessWidget {
  const AssetSummaryCard({
    required this.asset,
    this.category,
    this.onEdit,
    super.key,
  });
  final Asset asset;
  final AssetCategory? category;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: AppTheme.navy,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.devices_other_outlined,
          color: Color(0xFFAFDFD4),
          size: 30,
        ),
        const SizedBox(height: 12),
        Text(
          asset.name,
          style: Theme.of(context).textTheme.headlineSmall
              ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        Text(
          categoryLabel(category, asset.categoryCode),
          style: const TextStyle(color: Color(0xFFD9E5F0)),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final label in [
              conditionLabel(asset.condition),
              lifecycleLabel(asset.lifecycle),
            ])
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF294663),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(label, style: const TextStyle(color: Colors.white)),
              ),
          ],
        ),
        if (onEdit != null) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            key: const Key('asset-edit'),
            onPressed: onEdit,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFF8499AF)),
            ),
            icon: const Icon(Icons.edit_outlined),
            label: const Text(AppText.editAsset),
          ),
        ],
      ],
    ),
  );
}

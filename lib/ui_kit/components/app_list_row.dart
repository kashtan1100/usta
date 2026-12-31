import 'package:flutter/material.dart';

import '../foundation/app_sizes.dart';
import '../foundation/app_theme.dart';

/// Аватар, имя, подпись и что-нибудь справа.
///
/// Без фона: отдельной строкой класть в `AppCard`.
class AppListRow extends StatelessWidget {
  const AppListRow({
    super.key,
    required this.title,
    required this.subtitle,
    this.leading,
    this.trailing,
    this.subtitleMaxLines,
  });

  final String title;
  final String subtitle;
  final Widget? leading;
  final Widget? trailing;

  /// Если подпись может быть длинной. Лишнее заменит многоточие.
  final int? subtitleMaxLines;

  @override
  Widget build(BuildContext context) {
    return Row(
      spacing: AppSpacing.lg,
      children: [
        ?leading,
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: context.text.name),
              Text(
                subtitle,
                maxLines: subtitleMaxLines,
                overflow: subtitleMaxLines == null
                    ? null
                    : TextOverflow.ellipsis,
                style: context.text.caption,
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}

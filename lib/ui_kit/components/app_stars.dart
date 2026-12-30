import 'package:flutter/material.dart';

import '../foundation/app_colors.dart';
import '../foundation/app_sizes.dart';
import '../foundation/app_text.dart';
import 'app_icon.dart';

const _max = 5;

/// Звезда и число: «★ 4,9». Число передавать уже готовым: `t.rating(4.9)`.
class AppRating extends StatelessWidget {
  const AppRating(this.value, {super.key});

  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.xxs,
      children: [
        const AppIcon(AppIcons.star, size: 16),
        Text(value, style: AppText.label),
      ],
    );
  }
}

/// Оценка из отзыва, только показ.
class AppStars extends StatelessWidget {
  const AppStars(this.value, {super.key});

  final int value;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$value/$_max',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          for (var i = 1; i <= _max; i++)
            AppIcon(
              AppIcons.star,
              size: 16,
              color: i <= value ? null : AppColors.track,
            ),
        ],
      ),
    );
  }
}

/// Большие звёзды, на которые нажимают, чтобы поставить оценку.
class AppStarsInput extends StatelessWidget {
  const AppStarsInput({
    super.key,
    required this.value,
    required this.onChanged,
  });

  /// 0 значит «ещё не оценили».
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.sm,
      children: [
        for (var i = 1; i <= _max; i++)
          Semantics(
            button: true,
            selected: i == value,
            label: '$i/$_max',
            child: InkResponse(
              onTap: () => onChanged(i),
              radius: 28,
              child: SizedBox.square(
                dimension: 48,
                child: Center(
                  child: AppIcon(
                    AppIcons.star,
                    size: 42,
                    color: i <= value ? null : AppColors.track,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

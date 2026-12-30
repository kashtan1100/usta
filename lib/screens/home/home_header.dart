import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

class HomeHeader extends StatelessWidget {
  const HomeHeader({
    super.key,
    required this.city,
    required this.searchController,
  });

  final String city;
  final TextEditingController searchController;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.page,
          MediaQuery.paddingOf(context).top + AppSpacing.sm,
          AppSpacing.page,
          AppSpacing.xl,
        ),
        child: Column(
          spacing: 16,
          children: [
            Row(
              spacing: AppSpacing.sm,
              children: [
                const AppIcon(AppIcons.logo, size: 34),
                Expanded(
                  child: Text(
                    'usta', // логотип, не переводится
                    style: AppText.display.copyWith(color: AppColors.surface),
                  ),
                ),
                _CityButton(
                  city: city,
                  // TODO: выбор города, когда появится экран.
                  onPressed: () {},
                ),
              ],
            ),
            AppSearchField(
              controller: searchController,
              hint: context.t('home.searchPlaceholder'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CityButton extends StatelessWidget {
  const _CityButton({required this.city, required this.onPressed});

  final String city;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.headerButton,
        minimumSize: const Size(0, AppSizes.touch),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: const StadiumBorder(),
        textStyle: AppText.label.copyWith(fontWeight: FontWeight.w500),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.xs,
        children: [const AppIcon(AppIcons.pin, size: 18), Text(city)],
      ),
    );
  }
}

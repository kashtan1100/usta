import 'package:flutter/material.dart';

import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

/// Шапка главной. На телефоне поиск под логотипом, шире всё в одну строку.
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
    final isPhone = AppLayout.of(context).isPhone;
    final search = AppSearchField(
      controller: searchController,
      hint: context.t('home.searchPlaceholder'),
    );
    final cityButton = _CityButton(
      city: city,
      // TODO: выбор города, когда появится экран.
      onPressed: () {},
    );

    return Material(
      color: AppColors.primary,
      child: Padding(
        padding: EdgeInsets.only(
          top:
              MediaQuery.paddingOf(context).top +
              (isPhone ? AppSpacing.sm : AppSpacing.page),
          bottom: isPhone ? AppSpacing.xl : AppSpacing.page,
        ),
        child: AppContent(
          maxWidth: double.infinity,
          child: isPhone
              ? Column(
                  spacing: 16,
                  children: [
                    Row(
                      children: [
                        const Expanded(child: _Logo()),
                        cityButton,
                      ],
                    ),
                    search,
                  ],
                )
              : Row(
                  spacing: 24,
                  children: [
                    const _Logo(),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        heightFactor: 1,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: AppWidth.form,
                          ),
                          child: search,
                        ),
                      ),
                    ),
                    cityButton,
                  ],
                ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.sm,
      children: [
        const AppIcon(AppIcons.logo, size: 34),
        Text(
          'usta', // логотип, не переводится
          style: AppText.display.copyWith(color: AppColors.surface),
        ),
      ],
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

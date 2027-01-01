import 'package:flutter/material.dart';

import '../../data/places.dart';
import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';
import '../place/places_screen.dart';

/// Шапка главной. На телефоне поиск под логотипом, шире всё в одну строку.
class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key, required this.onSearch});

  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final isPhone = AppLayout.of(context).isPhone;
    final search = AppSearchButton(
      hint: context.t('home.searchPlaceholder'),
      onTap: onSearch,
    );
    const placeButton = _PlaceButton();

    return Material(
      color: context.colors.brand,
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
                    const Row(
                      spacing: AppSpacing.lg,
                      children: [
                        _Logo(),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: placeButton,
                          ),
                        ),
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
                    placeButton,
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
          style: context.text.display.copyWith(color: context.colors.onBrand),
        ),
      ],
    );
  }
}

/// Выбранное место, в макете здесь город. Нажатие открывает «Мои места».
class _PlaceButton extends StatelessWidget {
  const _PlaceButton();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: places,
      builder: (context, _) => FilledButton(
        onPressed: () => openPlaces(context),
        style: FilledButton.styleFrom(
          backgroundColor: context.colors.brandButton,
          foregroundColor: context.colors.onBrand,
          minimumSize: const Size(0, AppSizes.touch),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.card),
          shape: const StadiumBorder(),
          textStyle: context.text.label.copyWith(fontWeight: FontWeight.w500),
        ),
        // Адрес бывает длинным: место в шапке он не растягивает.
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.xs,
            children: [
              const AppIcon(AppIcons.pin, size: 18),
              Flexible(
                child: Text(
                  places.current?.label ?? context.t('place.choose'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

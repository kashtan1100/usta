import 'dart:async';

import 'package:flutter/material.dart';

import '../data/city.dart';
import '../l10n/translations.dart';
import '../ui_kit/ui_kit.dart';

/// Кнопка «Город» поверх карты: сразу перейти в свой город, а не тащить
/// карту через всю страну. Выбор запоминается, и следующая карта откроется
/// там же.
class CityButton extends StatelessWidget {
  const CityButton({super.key, required this.onPicked});

  /// Перевести карту сюда.
  final ValueChanged<City> onPicked;

  Future<void> _pick(BuildContext context) async {
    final city = await showAppSheet<City>(
      context,
      title: context.t('city.choose'),
      builder: (_) => const _Cities(),
    );
    if (city == null || !context.mounted) return;
    unawaited(homeCity.choose(city));
    onPicked(city);
  }

  @override
  Widget build(BuildContext context) => AppChip(
    label: context.t('city.title'),
    icon: AppIcons.pin,
    selected: false,
    onTap: () => _pick(context),
  );
}

/// Список городов.
class _Cities extends StatelessWidget {
  const _Cities();

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    // Столица первая, остальные по алфавиту выбранного языка.
    final cities = City.values.skip(1).toList()
      ..sort((a, b) => t(a.textKey).compareTo(t(b.textKey)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        Text(t('city.hint'), style: context.text.caption),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final city in [City.tashkent, ...cities])
              AppChip(
                label: t(city.textKey),
                selected: city == homeCity.current,
                onTap: () => Navigator.of(context).pop(city),
              ),
          ],
        ),
      ],
    );
  }
}

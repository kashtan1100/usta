import 'package:flutter/material.dart';

import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../l10n/travel_labels.dart';
import '../../models/travel.dart';
import '../../models/travel_zone.dart';
import '../../ui_kit/ui_kit.dart';

/// Выезжает ли мастер по адресу заявки и что будет с платой за проезд.
class OrderTravel extends StatelessWidget {
  const OrderTravel({
    super.key,
    required this.level,
    required this.quote,
    this.isStrict = false,
    this.onMark,
  });

  final TravelLevel level;

  /// null, пока сервер не ответил: уровень известен и без него.
  final TravelQuote? quote;

  /// Мастер работает только в своём районе: договориться не получится.
  final bool isStrict;

  /// Отметить на карте выбранное место, если точки у него нет.
  final VoidCallback? onMark;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final quote = this.quote;
    final price = quote?.suggestedPrice;
    final distance = quote == null
        ? null
        : t.travelDistance(quote.distanceKm, quote.beyondKm);
    final onMark = this.onMark;
    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.lg,
        children: [
          switch (level) {
            TravelLevel.inside => const AppZoneMark(AppZoneTone.inside),
            TravelLevel.near => const AppZoneMark(AppZoneTone.near),
            TravelLevel.outside => const AppZoneMark(AppZoneTone.outside),
            TravelLevel.unknown => AppIcon(
              AppIcons.pin,
              size: 20,
              color: context.colors.textSecondary,
            ),
          },
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.sm,
              children: [
                Text(
                  t(
                    isStrict && level == TravelLevel.outside
                        ? 'travel.refused'
                        : 'travel.${level.name}',
                  ),
                  style: context.text.label,
                ),
                if (level == TravelLevel.unknown)
                  Text(
                    t(isStrict ? 'travel.onlyZoneHint' : 'travel.unknownHint'),
                    style: context.text.body,
                  ),
                if (level == TravelLevel.unknown && onMark != null)
                  AppLinkButton(label: t('place.noPoint'), onTap: onMark),
                if (level == TravelLevel.outside && distance != null)
                  Text(distance, style: context.text.caption),
                if (isStrict && level == TravelLevel.outside)
                  Text(t('travel.refusedHint'), style: context.text.body),
                if (level.isNegotiable && !isStrict)
                  if (quote?.canPay ?? true) ...[
                    if (price != null)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t('travel.estimate'),
                            style: context.text.caption,
                          ),
                          Text('≈ ${t.sum(price)}', style: context.text.stat),
                        ],
                      ),
                    Text(t('travel.whoPrices'), style: context.text.body),
                    Text(t('travel.whenCharged'), style: context.text.body),
                  ] else
                    Text(t('travel.payOff'), style: context.text.body),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

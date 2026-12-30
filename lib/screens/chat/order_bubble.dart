import 'package:flutter/material.dart';

import '../../data/reviews.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/order.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/work_row.dart';
import '../review/review_screen.dart';
import '../work/work_screen.dart';

/// Заявка в переписке: всё, что в ней указали, и вход в отзыв.
///
/// Отзыв можно оставить сразу: без сервера приложение не знает,
/// когда мастер закончил.
class OrderBubble extends StatelessWidget {
  const OrderBubble(this.order, {super.key});

  final Order order;

  void _open(BuildContext context, Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final work = order.work;
    final date = order.day.date(order.created);
    final time = order.time;
    // Точная дата: «Завтра» на следующий день уже неправда.
    final when = [
      date == null ? t(order.day.labelKey) : t.date(date, now: order.created),
      if (time != null) time.label,
    ].join(', ');

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.lg,
        children: [
          Text(t('order.title'), style: AppText.name),
          if (work != null)
            Semantics(
              button: true,
              child: InkWell(
                onTap: () => _open(
                  context,
                  WorkScreen(master: order.master, work: work),
                ),
                borderRadius: BorderRadius.circular(AppRadius.image),
                child: WorkRow(work: work, caption: t('work.wantSame')),
              ),
            ),
          Text(order.task, style: AppText.body),
          if (order.photos.isNotEmpty)
            Semantics(
              image: true,
              label: t('order.current'),
              child: AppGrid(
                minItemWidth: 90,
                minColumns: 3,
                gap: AppSpacing.xs,
                rowGap: AppSpacing.xs,
                children: [
                  for (final photo in order.photos)
                    AppImage(photo, height: 80, radius: AppRadius.image),
                ],
              ),
            ),
          _line(t('order.when'), when),
          _line(t('field.address'), order.address),
          Text(t.time(order.created), style: AppText.small),
          ListenableBuilder(
            listenable: reviews,
            builder: (context, _) {
              final review = reviews.forOrder(order);
              if (review == null) {
                return AppButton(
                  label: t('review.leave'),
                  kind: AppButtonKind.secondary,
                  icon: AppIcons.star,
                  onPressed: () => _open(context, ReviewScreen(order: order)),
                );
              }
              return Row(
                spacing: AppSpacing.sm,
                children: [
                  Expanded(
                    child: Text(t('review.sent'), style: AppText.captionStrong),
                  ),
                  AppStars(review.stars),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _line(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: AppText.small),
      Text(value, style: AppText.body),
    ],
  );
}

import 'package:flutter/material.dart';

import '../../data/staff/staff_bookings.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/money_labels.dart';
import '../../l10n/staff_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/staff/staff_booking.dart';
import '../../ui_kit/ui_kit.dart';
import 'money_forms.dart';
import 'note_form.dart';
import 'pair_messages_screen.dart';
import 'person_view.dart';
import 'reason_form.dart';
import 'staff_layout.dart';
import 'staff_rows.dart';

/// Заказ отдельным экраном: из обращения, карточки человека или с телефона.
class StaffBookingScreen extends StatelessWidget {
  const StaffBookingScreen(this.id, {super.key});

  final int id;

  @override
  Widget build(BuildContext context) => StaffScreen(
    title: context.t('staff.bookingTitle', {'id': '$id'}),
    child: StaffBookingView(id),
  );
}

/// Заказ целиком: что случилось, деньги, сметы, история и что можно сделать.
/// Какие кнопки показать, говорит сервер: `booking.actions`.
class StaffBookingView extends StatefulWidget {
  const StaffBookingView(this.id, {super.key});

  final int id;

  @override
  State<StaffBookingView> createState() => _StaffBookingViewState();
}

class _StaffBookingViewState extends State<StaffBookingView> {
  /// Открыт с причиной, виден, пока экран не закрыли.
  StaffAddress? _address;

  @override
  Widget build(BuildContext context) => StaffLoader<StaffBooking>(
    load: () => loadStaffBooking(widget.id),
    builder: (context, booking) => StaffColumns(
      main: [
        _Head(booking),
        if (booking.dispute case final dispute?) _dispute(booking, dispute),
        if (booking.workProblem case final problem?) _problem(booking, problem),
        if (booking.payments.isNotEmpty) _Money(booking),
        ..._actions(booking),
        _private(booking),
      ],
      side: [
        if (booking.estimates.isNotEmpty || booking.workOffers.isNotEmpty)
          _Prices(booking),
        if (booking.travelPrice != null || booking.travelOffers.isNotEmpty)
          _TravelTalk(booking),
        if (booking.review case final review?) _review(booking, review),
        _rating(booking),
        _History(booking),
        AppTitledCard(
          title: context.t('staff.log.title'),
          children: [
            LogList(booking.log),
            AppButton(
              label: context.t('staff.addNote'),
              kind: AppButtonKind.secondary,
              onPressed: () =>
                  showNoteForm(context, isBooking: true, id: booking.id),
            ),
          ],
        ),
      ],
    ),
  );

  Widget _dispute(StaffBooking booking, StaffDispute dispute) {
    final t = context.t;
    final winner = dispute.winner;
    return AppTitledCard(
      title: t('staff.decision.noShow'),
      label: t(winner?.labelKey ?? 'staff.undecided'),
      tone: winner == null ? AppStatusTone.bad : AppStatusTone.neutral,
      children: [
        LabeledText(t('staff.masterSays'), dispute.reason),
        if (winner == null)
          AppAmountRow(
            label: t('staff.stakeTravel'),
            value: dispute.amount == 0
                ? t('staff.noMoney')
                : t.sum(dispute.amount),
          ),
        Text(t.staffTime(dispute.at), style: context.text.caption),
        if (booking.can(StaffAction.resolveNoShow))
          AppButton(
            label: t('staff.decide'),
            onPressed: () => showAppFormSheet(
              context,
              title: t('staff.decision.noShow'),
              builder: (_) => NoShowForm(booking),
            ),
          ),
      ],
    );
  }

  Widget _problem(StaffBooking booking, StaffWorkProblem problem) {
    final t = context.t;
    final winner = problem.winner;
    return AppTitledCard(
      title: t('staff.decision.work'),
      label: t(winner?.labelKey ?? 'staff.undecided'),
      tone: winner == null ? AppStatusTone.bad : AppStatusTone.neutral,
      children: [
        LabeledText(
          t('staff.openedBy.${problem.openedBy.name}'),
          switch (problem.reason) {
            // Причины нет: остановила блокировка или вышел срок работы.
            '' when problem.openedBy == Actor.staff => t('staff.noTextStaff'),
            '' => t('staff.noText'),
            final text => text,
          },
        ),
        if (winner == null) ...[
          AppAmountRow(
            label: t('money.labor'),
            value: t.sum(problem.stake.labor),
          ),
          if (problem.stake.materials > 0)
            AppAmountRow(
              label: t('money.materials'),
              value: t.sum(problem.stake.materials),
            ),
        ],
        Text(t.staffTime(problem.at), style: context.text.caption),
        if (booking.can(StaffAction.resolveWork))
          AppButton(
            label: t('staff.decide'),
            onPressed: () => showAppFormSheet(
              context,
              title: t('staff.decision.work'),
              builder: (_) => WorkProblemForm(booking),
            ),
          ),
      ],
    );
  }

  /// Остановить деньги и отменить заказ. Возврат и решения стоят у своих денег.
  List<Widget> _actions(StaffBooking booking) {
    final t = context.t;
    return [
      if (booking.can(StaffAction.hold))
        AppButton(
          label: t('staff.hold.button'),
          kind: AppButtonKind.secondary,
          onPressed: () => showAppFormSheet(
            context,
            title: t('staff.hold.button'),
            builder: (_) => ReasonForm(
              about: t('staff.hold.about'),
              button: t('staff.hold.button'),
              send: (reason) async {
                await holdMoney(booking.id, reason);
                return t('staff.hold.done');
              },
            ),
          ),
        ),
      if (booking.can(StaffAction.cancel))
        AppButton(
          label: t('staff.cancel.button'),
          kind: AppButtonKind.danger,
          onPressed: () => showAppFormSheet(
            context,
            title: t('staff.cancel.button'),
            builder: (_) => CancelForm(booking),
          ),
        ),
    ];
  }

  /// Адрес и переписка: только с причиной.
  Widget _private(StaffBooking booking) {
    final t = context.t;
    final address = _address;
    return AppTitledCard(
      title: t('staff.private.title'),
      children: [
        Text(t('staff.private.hint'), style: context.text.caption),
        if (address != null)
          LabeledText(t('field.address'), address.address)
        else
          AppButton(
            label: t('staff.private.address'),
            kind: AppButtonKind.secondary,
            icon: AppIcons.pin,
            onPressed: () => showAppFormSheet(
              context,
              title: t('staff.private.address'),
              builder: (_) => ReasonForm(
                about: t('staff.private.hint'),
                button: t('staff.private.open'),
                send: (reason) async {
                  final address = await openAddress(booking.id, reason);
                  if (mounted) setState(() => _address = address);
                  return t('staff.private.opened');
                },
              ),
            ),
          ),
        AppButton(
          label: t('staff.private.messages'),
          kind: AppButtonKind.secondary,
          icon: AppIcons.chat,
          onPressed: () => _openMessages(booking),
        ),
      ],
    );
  }

  Future<void> _openMessages(StaffBooking booking) async {
    final t = context.t;
    PairMessages? messages;
    await showAppFormSheet(
      context,
      title: t('staff.private.messages'),
      builder: (_) => ReasonForm(
        about: t('staff.private.hint'),
        button: t('staff.private.open'),
        send: (reason) async {
          messages = (
            reason: reason,
            first: await openPairMessages(booking.id, null, reason: reason),
          );
          return t('staff.private.opened');
        },
      ),
    );
    if (messages case final messages? when mounted) {
      await openScreen(context, PairMessagesScreen(booking, messages));
    }
  }

  Widget _review(StaffBooking booking, StaffReview review) {
    final t = context.t;
    final key = review.isHidden ? 'staff.review.show' : 'staff.review.hide';
    return AppTitledCard(
      title: t('review.title'),
      label: review.isHidden ? t('staff.hidden') : null,
      children: [
        AppStars(review.stars),
        if (review.text.isNotEmpty) Text(review.text, style: context.text.body),
        if (review.tags.isNotEmpty)
          Text(
            [for (final tag in review.tags) t(tag.labelKey)].join(', '),
            style: context.text.caption,
          ),
        if (review.photos.isNotEmpty) _Photos(review.photos),
        Text(t.staffTime(review.at), style: context.text.caption),
        AppButton(
          label: t(key),
          kind: AppButtonKind.secondary,
          onPressed: () => showAppFormSheet(
            context,
            title: t(key),
            builder: (_) => ReasonForm(
              about: t('${key}About'),
              button: t(key),
              send: (reason) async {
                await setReviewHidden(
                  booking.id,
                  isHidden: !review.isHidden,
                  reason: reason,
                );
                return t('staff.done');
              },
            ),
          ),
        ),
      ],
    );
  }

  /// События рейтинга и считать ли ответ мастера в надёжность.
  Widget _rating(StaffBooking booking) {
    final t = context.t;
    final counted = booking.isReliabilityCounted;
    final key = counted ? 'staff.reliability.skip' : 'staff.reliability.count';
    return AppTitledCard(
      title: t('staff.rating.title'),
      children: [
        for (final event in booking.ratingEvents)
          Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      t.ratingEventName(event.kind),
                      style: context.text.label,
                    ),
                    Text(
                      [
                        if (event.isVoided) t('rating.voided'),
                        t.staffTime(event.at),
                      ].join(', '),
                      style: context.text.caption,
                    ),
                  ],
                ),
              ),
              AppLinkButton(
                label: t(
                  event.isVoided ? 'staff.rating.restore' : 'staff.rating.void',
                ),
                onTap: () => _void(event),
              ),
            ],
          ),
        Row(
          spacing: AppSpacing.sm,
          children: [
            Expanded(
              child: Text(
                t(counted ? 'staff.reliability.on' : 'staff.reliability.off'),
                style: context.text.body,
              ),
            ),
            AppLinkButton(
              label: t(counted ? 'staff.rating.void' : 'staff.rating.restore'),
              onTap: () => showAppFormSheet(
                context,
                title: t(key),
                builder: (_) => ReasonForm(
                  about: t('staff.reliability.about'),
                  button: t(key),
                  send: (reason) async {
                    await setReliabilityCounted(
                      booking.id,
                      isCounted: !counted,
                      reason: reason,
                    );
                    return t('staff.done');
                  },
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  void _void(StaffRatingEvent event) {
    final t = context.t;
    final title = t(
      event.isVoided ? 'staff.rating.restoreTitle' : 'staff.rating.voidTitle',
    );
    showAppFormSheet(
      context,
      title: title,
      builder: (_) => ReasonForm(
        about: t(
          event.isVoided
              ? 'staff.rating.restoreAbout'
              : 'staff.rating.voidAbout',
          {'event': t.ratingEventName(event.kind)},
        ),
        button: title,
        send: (reason) async {
          await setRatingVoided(
            event.id,
            isVoided: !event.isVoided,
            reason: reason,
          );
          return t('staff.done');
        },
      ),
    );
  }
}

/// Номер, состояние, задача и оба участника.
class _Head extends StatelessWidget {
  const _Head(this.booking);

  final StaffBooking booking;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final accepted = booking.acceptedAt;
    return AppTitledCard(
      title: '№${booking.id}',
      label: t.bookingState(booking.status),
      tone: booking.status.tone,
      children: [
        Text(booking.task, style: context.text.body),
        if (booking.photos.isNotEmpty) _Photos(booking.photos),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            _fact(
              context,
              'visit',
              t.timeRange(booking.startsAt, booking.endsAt),
            ),
            if (booking.workTitle case final work?)
              _fact(context, 'work', work),
            if (booking.arrivedAt case final at?)
              _fact(context, 'arrived', t.staffTime(at)),
            if (booking.finishedAt case final at?)
              _fact(context, 'finished', t.staffTime(at)),
            if (accepted != null)
              _fact(
                context,
                'accepted',
                '${t.staffTime(accepted)}, ${t(booking.acceptedBy!.labelKey)}',
              )
            else if (booking.acceptBy case final at?)
              _fact(context, 'acceptBy', t.staffTime(at)),
            if (booking.closedReason case final reason?)
              _fact(
                context,
                'closed',
                t(switch (reason) {
                  ClosedReason.estimateDeclined => 'booking.estimateDeclined',
                  ClosedReason.estimateExpired => 'booking.estimateExpired',
                  ClosedReason.service => 'booking.cancelledByService',
                }),
              ),
            if (booking.wrongCodes > 0)
              _fact(context, 'wrongCodes', '${booking.wrongCodes}'),
          ],
        ),
        for (final (person, role) in [
          (booking.client, 'booking.client'),
          (booking.master, 'booking.master'),
        ])
          PersonRowCard(
            person: person,
            subtitle: t(role),
            onTap: () => openScreen(context, StaffPersonScreen(person.id)),
          ),
      ],
    );
  }

  Widget _fact(BuildContext context, String key, String value) =>
      AppAmountRow(label: context.t('staff.fact.$key'), value: value);
}

/// Рисунки заказа или отзыва в ряд.
class _Photos extends StatelessWidget {
  const _Photos(this.photos);

  final List<String> photos;

  @override
  Widget build(BuildContext context) => AppGrid(
    minItemWidth: 90,
    minColumns: 3,
    gap: AppSpacing.sm,
    rowGap: AppSpacing.sm,
    children: [for (final photo in photos) AppImage(photo, height: 90)],
  );
}

/// Все платежи, возвраты и решения. У каждого платежа своя кнопка возврата.
class _Money extends StatelessWidget {
  const _Money(this.booking);

  final StaffBooking booking;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppTitledCard(
      title: t('money.title'),
      label: booking.payments.any((payment) => payment.isTest)
          ? t('travel.test')
          : null,
      tone: AppStatusTone.waiting,
      children: [
        for (final payment in booking.payments) _payment(context, payment),
        if (booking.decisions.isNotEmpty) ...[
          Text(t('staff.decisions'), style: context.text.label),
          for (final decision in booking.decisions)
            LabeledText(
              [
                t('staff.decision.${decision.kind}'),
                if (decision.by case final by?) t.nameOr(by.name, by.id),
                t.staffTime(decision.at),
              ].join(', '),
              [
                if (decision.back.total > 0)
                  t('staff.backTo', {
                    'parts': t.moneyParts(
                      decision.back,
                      isTravel: booking.isAboutTravel(decision),
                    ),
                  })
                else
                  t('staff.backNothing'),
                '«${decision.reason}»',
              ].join('. '),
            ),
        ],
      ],
    );
  }

  Widget _payment(BuildContext context, StaffPayment payment) {
    final t = context.t;
    final canRefund =
        payment.canRefund != null && booking.can(StaffAction.refund);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        AppAmountRow(
          label: t(payment.isTravel ? 'travel.title' : 'money.labor'),
          hint:
              '${t.paymentState(payment.status)}, '
              '${t.staffTime(payment.createdAt)}',
          value: t.sum(payment.labor),
        ),
        if (payment.materials > 0)
          AppAmountRow(
            label: t('money.materials'),
            value: t.sum(payment.materials),
          ),
        if (payment.returned > 0)
          AppAmountRow(
            label: t('money.returned'),
            hint: [
              for (final refund in payment.refunds)
                '${t.sum(refund.amount)} '
                    '${t(refund.isDone ? 'travel.refundedShort' : 'travel.refundingShort')}',
            ].join(', '),
            value: '−${t.sum(payment.returned)}',
          ),
        if (payment.fee > 0)
          AppAmountRow(label: t('money.fee'), value: t.sum(payment.fee)),
        if (canRefund)
          AppButton(
            label: t('staff.refund.button'),
            kind: AppButtonKind.secondary,
            onPressed: () => showAppFormSheet(
              context,
              title: t(
                payment.isTravel
                    ? 'staff.refund.titleTravel'
                    : 'staff.refund.title',
              ),
              builder: (_) => RefundForm(booking, payment),
            ),
          ),
      ],
    );
  }
}

/// Сметы с версиями и суммы, которые называли без сметы.
class _Prices extends StatelessWidget {
  const _Prices(this.booking);

  final StaffBooking booking;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppTitledCard(
      title: t('staff.prices'),
      children: [
        for (final estimate in booking.estimates)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.xxs,
            children: [
              AppCardTitle(
                estimate.number == 0
                    ? t('staff.estimate', {'version': '${estimate.version}'})
                    : t('staff.extra', {
                        'number': '${estimate.number}',
                        'version': '${estimate.version}',
                      }),
                label: switch (estimate.status) {
                  final status? => t.estimateStatusName(status),
                  null => null,
                },
              ),
              AppAmountRow(
                label: t('money.labor'),
                hint: t.workHint(estimate.minutes, estimate.hourPrice),
                value: t.sum(estimate.labor),
              ),
              if (estimate.materials > 0)
                AppAmountRow(
                  label: t('money.materials'),
                  value: t.sum(estimate.materials),
                ),
              for (final work in estimate.works)
                Text('· $work', style: context.text.body),
              if (estimate.note.isNotEmpty)
                LabeledText(t('booking.master'), estimate.note),
              if (estimate.answer.isNotEmpty)
                LabeledText(t('booking.client'), estimate.answer),
              Text(t.staffTime(estimate.at), style: context.text.small),
            ],
          ),
        for (final offer in booking.workOffers)
          AppAmountRow(
            label: t(offer.byMaster ? 'booking.master' : 'booking.client'),
            hint: [
              t.staffTime(offer.at),
              if (offer.accepted) t('staff.offerAccepted'),
            ].join(', '),
            value: t.sum(offer.price),
          ),
      ],
    );
  }
}

/// Как договаривались о плате за проезд.
class _TravelTalk extends StatelessWidget {
  const _TravelTalk(this.booking);

  final StaffBooking booking;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppTitledCard(
      title: t('travel.title'),
      children: [
        if (booking.travelPrice case final price?)
          AppAmountRow(
            label: t('staff.travelPrice'),
            hint: switch (booking.distanceKm) {
              final km? => t.distance(km.toDouble()),
              null => null,
            },
            value: price == 0 ? t('travel.free') : t.sum(price),
          ),
        for (final offer in booking.travelOffers)
          AppAmountRow(
            label: t(offer.byMaster ? 'booking.master' : 'booking.client'),
            hint: t.staffTime(offer.at),
            value: t.sum(offer.price),
          ),
      ],
    );
  }
}

/// Всё, что случилось с заказом, по порядку.
class _History extends StatelessWidget {
  const _History(this.booking);

  final StaffBooking booking;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppTitledCard(
      title: t('staff.history'),
      children: [
        for (final event in booking.events)
          LabeledText(
            '${t.staffTime(event.at)}, ${t(event.actor.labelKey)}',
            t.bookingEvent(event.kind),
          ),
      ],
    );
  }
}

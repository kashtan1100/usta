import 'package:flutter/material.dart';

import '../../data/bookings.dart';
import '../../data/catalog.dart';
import '../../data/links.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/chat.dart';
import '../../models/master.dart';
import '../../models/schedule.dart';
import '../../models/travel.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/accept_form.dart';
import '../../widgets/booking_answer.dart';
import '../../widgets/live_bookings.dart';
import '../../widgets/master_avatar.dart';
import '../../widgets/review_card.dart';
import '../../widgets/spare_times.dart';
import '../../widgets/work_row.dart';
import '../call/call_screen.dart';
import '../chat/chat_screen.dart';
import '../dispute/dispute_screen.dart';
import '../master/master_screen.dart';
import '../move/move_choice.dart';
import '../move/move_offer.dart';
import '../move/pick_time_screen.dart';
import '../move/spare_times_screen.dart';
import '../order/order_screen.dart';
import '../review/review_screen.dart';
import '../search/search_screen.dart';
import '../work/work_screen.dart';
import 'arrival_form.dart';
import 'booking_money.dart';
import 'booking_place.dart';
import 'booking_travel.dart';
import 'estimate_card.dart';
import 'work_actions.dart';

/// Одна запись: что с ней сейчас, кто, когда, где и что сделать. Макета нет.
/// Обновляется сама, пока открыта. Какие кнопки показать, решает сервер:
/// `booking.can(...)`.
class BookingScreen extends StatefulWidget {
  const BookingScreen(this.booking, {super.key});

  /// Какой она была, когда открывали.
  final Booking booking;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  /// Самая свежая. Старой записи в общем списке может не быть,
  /// поэтому помним её сами.
  late Booking _booking = widget.booking;

  @override
  Widget build(BuildContext context) => LiveBookings(
    child: ListenableBuilder(
      listenable: Listenable.merge([bookings, catalog]),
      builder: (_, _) =>
          _BookingPage(_booking = bookings.byId(_booking.id) ?? _booking),
    ),
  );
}

class _BookingPage extends StatefulWidget {
  const _BookingPage(this.booking);

  final Booking booking;

  @override
  State<_BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends State<_BookingPage> {
  /// Уже спрашиваем или отправляем: второе нажатие ничего не начнёт.
  bool _isBusy = false;

  Booking get _booking => widget.booking;

  @override
  void initState() {
    super.initState();
    if (!_booking.toMe) catalog.ensure(_booking.masterId);
  }

  void _open(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  /// Спрашивает, меняет запись и говорит, что получилось.
  Future<void> _confirm({
    required String title,
    required String text,
    required String label,
    required String success,
    required Future<Booking> Function(Booking booking) change,

    /// Что станет с платой за проезд, если она списана.
    String? payment,
  }) async {
    if (_isBusy) return;
    final t = context.t;
    final isPaid = _booking.travel?.payment?.status == PaymentStatus.paid;
    final confirmed = await showAppConfirm(
      context,
      title: t(title),
      text: [t(text), if (isPaid && payment != null) t(payment)].join('. '),
      confirmLabel: t(label),
      cancelLabel: t('common.back'),
    );
    if (!confirmed || !mounted) return;
    await _change(change, (_) => success);
  }

  Future<void> _change(
    Future<Booking> Function(Booking booking) change,
    String Function(Booking changed) success,
  ) async {
    if (_isBusy) return;
    _isBusy = true;
    final message = await changeBooking(
      context.t,
      () => change(_booking),
      success: success,
    );
    _isBusy = false;
    if (!mounted) return;
    showAppMessage(context, message, buttonRows: _booking.bill == null ? 1 : 2);
  }

  Future<void> _cancel() async {
    if (_isBusy) return;
    if (!await confirmCancel(context, () => _booking) || !mounted) return;
    await _change(bookings.cancel, cancelledMessage);
  }

  /// Переносит уже принятую запись: один раз, на время клиента.
  Future<void> _shift() async {
    final spare = _booking.bestSpare;
    if (_isBusy || spare == null) return;
    final (day, hour) = spare.window;
    final visit = await showShiftForm(
      context,
      _booking,
      VisitTime(day: day, hours: [hour]),
    );
    if (visit == null || !mounted) return;
    await _change((booking) => bookings.shift(booking, visit), shiftedMessage);
  }

  Future<void> _dial(String phone) async {
    final text = context.t('call.noDialer');
    if (await openDialer(phone) || !mounted) return;
    showAppMessage(context, text);
  }

  void _noShow() => _confirm(
    title: 'booking.noShowTitle',
    text: 'booking.noShowText',
    label: 'booking.noShow',
    success: 'booking.noShowSent',
    payment: 'travel.noShowRefund',
    change: bookings.noShow,
  );

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    // Без мастера не открыть ни страницу, ни отзыв.
    final master = _booking.toMe ? null : catalog.byId(_booking.masterId);
    final work = _booking.work;
    final code = _booking.arrivalCode;
    final review = _booking.review;
    final phone = _booking.phone;
    final actions = workActions(
      context,
      _booking,
      (_, change, success) => _change(change, success),
    );

    return AppPage(
      title: t('booking.title'),
      gap: AppSpacing.lg,
      bottom: _bottom(master, actions),
      children: [
        _status(),
        ..._move(),
        if (!SparesCard.isEmpty(_booking))
          SparesCard(
            _booking,
            onEdit: () => _open(SpareTimesScreen.booking(_booking)),
          ),
        ..._money(),
        if (actions.length > _maxInBar) _more(actions.sublist(_maxInBar)),
        if (code != null) _code(code),
        if (_booking.can(BookingAction.arrive)) ArrivalForm(_booking),
        _person(master),
        Row(
          spacing: AppSpacing.md,
          children: [
            Expanded(
              child: AppButton(
                label: t('master.call'),
                kind: AppButtonKind.secondary,
                icon: AppIcons.phone,
                onPressed: () => openCall(context, ChatPeer.booking(_booking)),
              ),
            ),
            Expanded(
              child: AppButton(
                label: t('master.message'),
                kind: AppButtonKind.secondary,
                icon: AppIcons.chat,
                onPressed: () =>
                    _open(ChatScreen(ChatPeer.booking(_booking), work: work)),
              ),
            ),
          ],
        ),
        if (phone != null)
          AppCard(
            onTap: () => _dial(phone),
            child: AppListRow(
              leading: const AppIcon(AppIcons.phone),
              title: t('call.byPhone'),
              // На компьютере звонилки может не быть: номер видно и так.
              subtitle: t.phone(phone),
            ),
          ),
        if (review != null) ReviewCard(review: review),
        if (!BookingPlace.isEmpty(_booking)) BookingPlace(_booking),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.lg,
            children: [
              _line(t('order.what'), _booking.task),
              ..._times(),
              if (_booking.photos.isNotEmpty) _photos(),
            ],
          ),
        ),
        if (work != null)
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            onTap: master == null
                ? null
                : () => _open(WorkScreen(master: master, work: work)),
            child: WorkRow(
              work: work,
              caption: t('work.wantSame'),
              arrow: master != null,
            ),
          ),
      ],
    );
  }

  /// Кнопки внизу: главная справа. Приход подтверждают в [ArrivalForm].
  Widget? _bottom(Master? master, List<WorkAction> actions) {
    final t = context.t;
    AppButton button(
      BookingAction action,
      String label,
      VoidCallback onPressed, {
      bool main = false,
    }) => AppButton(
      label: label,
      kind: main ? AppButtonKind.primary : AppButtonKind.secondary,
      loading: bookings.sending(_booking.id) == action,
      onPressed: onPressed,
    );

    if (_booking.isMoving && !_booking.toMe) {
      return Row(
        spacing: AppSpacing.md,
        children: [
          Expanded(
            child: button(BookingAction.cancel, t('booking.cancel'), _cancel),
          ),
          Expanded(
            child: button(
              BookingAction.choose,
              t(
                _booking.can(BookingAction.take)
                    ? 'move.chooseTitle'
                    : 'move.choose',
              ),
              () => _open(PickTimeScreen(_booking)),
              // Есть варианты мастера: главное согласиться на один из них.
              main: !_booking.can(BookingAction.take),
            ),
          ),
        ],
      );
    }
    if (_booking.isWaiting || _booking.isMoving) {
      return BookingAnswer.isEmpty(_booking, canCancel: true)
          ? null
          : BookingAnswer(_booking, canCancel: true);
    }
    final buttons = [
      if (_booking.can(BookingAction.shift))
        button(BookingAction.shift, t('spare.shift'), _shift),
      if (_booking.can(BookingAction.cancel))
        button(BookingAction.cancel, t('booking.cancel'), _cancel),
      if (_booking.can(BookingAction.dispute))
        button(
          BookingAction.dispute,
          t('dispute.open'),
          () => _open(DisputeScreen(_booking)),
        ),
      if (_booking.can(BookingAction.noShow))
        button(BookingAction.noShow, t('booking.noShow'), _noShow),
      if (master != null && !_booking.status.isActive)
        AppButton(
          label: t('booking.again'),
          kind: _booking.can(BookingAction.review)
              ? AppButtonKind.secondary
              : AppButtonKind.primary,
          onPressed: () => _open(OrderScreen(master: master)),
        ),
      if (master != null && _booking.can(BookingAction.review))
        button(
          BookingAction.review,
          t('review.leave'),
          () => _open(ReviewScreen(master: master, booking: _booking)),
          main: true,
        ),
    ];
    // Мастер ещё не пришёл: о деньгах за работу речи нет.
    final isVisit = _booking.status == BookingStatus.accepted;
    if (isVisit) {
      buttons.addAll([
        for (final item in actions)
          button(item.action, item.label, item.onPressed, main: true),
      ]);
    }
    final rows = [
      if (!isVisit)
        ?_row([
          for (final (index, item) in actions.take(_maxInBar).indexed)
            AppButton(
              label: item.label,
              kind: index == 0 && item.isMain
                  ? AppButtonKind.primary
                  : AppButtonKind.secondary,
              loading: bookings.sending(_booking.id) == item.action,
              onPressed: item.onPressed,
            ),
        ], isFirstWide: true),
      // Пока за работу не рассчитались, звать мастера снова рано.
      if (isVisit || actions.isEmpty || _booking.can(BookingAction.review))
        ?_row(buttons),
    ];
    return rows.isEmpty
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: AppSpacing.md,
            children: rows,
          );
  }

  /// Сколько кнопок о работе помещается внизу. Остальные в [_more].
  static const _maxInBar = 3;

  /// Кнопки в ряд. [isFirstWide]: первая на всю ширину, в ней сумма.
  Widget? _row(List<Widget> buttons, {bool isFirstWide = false}) {
    if (buttons.isEmpty) return null;
    if (buttons.length == 1) return buttons.single;
    if (isFirstWide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [buttons.first, ?_row(buttons.sublist(1))],
      );
    }
    return Row(
      spacing: AppSpacing.md,
      children: [for (final button in buttons) Expanded(child: button)],
    );
  }

  /// Остальное, что можно сделать с работой: нужно реже.
  Widget _more(List<WorkAction> actions) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.md,
    children: [
      for (final item in actions)
        AppButton(
          label: item.label,
          kind: AppButtonKind.secondary,
          loading: bookings.sending(_booking.id) == item.action,
          onPressed: item.onPressed,
        ),
    ],
  );

  /// Смета, оплата и проезд. Проезд отдельно, только пока мастер не пришёл:
  /// дальше он строка в общем счёте.
  List<Widget> _money() {
    final booking = _booking;
    final estimates = booking.estimates;
    return [
      if (booking.isDeal && BookingMoney.isEmpty(booking))
        BookingTravel(booking),
      if (EstimateIntro.isNeeded(booking)) EstimateIntro(booking),
      if (estimates?.open case final open?) EstimateCard(booking, open),
      if (!BookingMoney.isEmpty(booking)) BookingMoney(booking),
      for (final estimate in [?estimates?.main, ...?estimates?.extras])
        if (estimate.id != estimates?.openId) EstimateCard(booking, estimate),
    ];
  }

  /// Другое время: мастер предлагает, клиент выбирает.
  List<Widget> _move() {
    final move = _booking.move;
    if (move == null || !_booking.isMoving) return const [];
    return [
      if (_booking.can(BookingAction.shift))
        AppCard(child: SpareShift(_booking)),
      if (_booking.can(BookingAction.propose))
        AppCard(child: MoveOffer(_booking))
      else if (!move.masterTurn && move.options.isNotEmpty)
        MoveChoice(_booking),
      if (!_booking.toMe && move.silent)
        AppButton(
          label: context.t('order.otherMasters'),
          kind: AppButtonKind.secondary,
          onPressed: () => _open(const SearchScreen()),
        ),
    ];
  }

  Widget _status() {
    final t = context.t;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          AppStatusLabel(t.bookingStatus(_booking), tone: _booking.tone),
          Text(
            _booking.isMoving
                // Этого времени уже не будет: говорим, что его хотели.
                ? t('move.wanted', {
                    'time': t.bookingWhen(_booking, inside: true),
                  })
                : '${t.fullDay(_booking.day)}, ${_booking.window}',
            style: context.text.section,
          ),
          for (final hint in t.bookingHints(_booking))
            Text(hint, style: context.text.body),
        ],
      ),
    );
  }

  /// Код крупно: его читают вслух или показывают с телефона.
  /// Под ним, чем рискует тот, кто скажет код заранее.
  Widget _code(String code) {
    final t = context.t;
    final payment = _booking.travel?.payment;
    final held = payment?.status == PaymentStatus.paid ? payment!.amount : null;
    return AppCard(
      selected: true,
      child: Column(
        spacing: AppSpacing.xxs,
        children: [
          Text(t('booking.code'), style: context.text.name),
          Text(
            code,
            // Читать по цифрам, а не как число.
            semanticsLabel: code.split('').join(' '),
            style: context.text.code,
          ),
          AppNotice(
            title: t('booking.codeWarn'),
            text: held == null
                ? t('booking.codeWarnFree')
                : t('booking.codeWarnPaid', {'price': t.sum(held)}),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            t('booking.codeWhy'),
            textAlign: TextAlign.center,
            style: context.text.body,
          ),
        ],
      ),
    );
  }

  Widget _person(Master? master) {
    final t = context.t;
    final toMe = _booking.toMe;
    final name = toMe ? t.clientName(_booking) : _booking.masterName;
    return AppCard(
      onTap: master == null ? null : () => _open(MasterScreen(master: master)),
      child: AppListRow(
        leading: MasterAvatar.person(
          id: toMe ? _booking.clientId : _booking.masterId,
          name: name,
        ),
        title: name,
        subtitle: t(toMe ? 'booking.client' : 'booking.master'),
        trailing: master == null
            ? null
            : AppIcon(
                AppIcons.next,
                size: 20,
                color: context.colors.textSecondary,
              ),
      ),
    );
  }

  /// Когда пришёл и когда закончил.
  List<Widget> _times() {
    final t = context.t;
    String at(DateTime value) {
      final local = toTashkent(value);
      return '${t.date(local, now: toTashkent(DateTime.now()))}, '
          '${t.time(local)}';
    }

    final arrived = _booking.arrivedAt;
    final finished = _booking.finishedAt;
    return [
      if (arrived != null)
        _line(
          t('booking.arrival'),
          _booking.isLate == null
              ? at(arrived)
              : t(_booking.isLate! ? 'booking.late' : 'booking.onTime', {
                  'time': at(arrived),
                }),
        ),
      if (finished != null) _line(t('booking.finishedAt'), at(finished)),
    ];
  }

  Widget _photos() => Semantics(
    image: true,
    label: context.t('order.current'),
    child: AppGrid(
      minItemWidth: 110,
      minColumns: 3,
      gap: AppSpacing.sm,
      rowGap: AppSpacing.sm,
      children: [
        for (final photo in _booking.photos)
          AppImage(photo, height: 108, radius: AppRadius.image),
      ],
    ),
  );

  Widget _line(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: context.text.small),
      Text(value, style: context.text.body),
    ],
  );
}

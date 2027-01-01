import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/conversation.dart';
import '../../data/staff/staff_bookings.dart';
import '../../l10n/formats.dart';
import '../../l10n/staff_labels.dart';
import '../../l10n/translations.dart';
import '../../models/payment.dart';
import '../../models/staff/staff_booking.dart';
import '../../ui_kit/ui_kit.dart';
import 'reason_form.dart';

/// Решения о деньгах. Каждая форма до отправки показывает итог: сколько
/// получит клиент и сколько останется мастеру. Пределы и суммы ещё раз
/// проверяет сервер.

/// Итог решения. Комиссию сервис берёт только с работы.
class MoneyOutcome extends StatelessWidget {
  const MoneyOutcome({
    super.key,
    required this.booking,
    required this.back,
    required this.kept,
    required this.feeBps,
  });

  final StaffBooking booking;

  /// Сколько вернётся клиенту.
  final MoneyParts back;

  /// Сколько останется мастеру вместе с комиссией.
  final MoneyParts kept;
  final int feeBps;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final payout = kept.payout(feeBps);
    final fee = kept.total - payout;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          AppAmountRow(
            label: t('staff.outcome.client'),
            hint: t.personName(booking.client),
            value: t.sum(back.total),
          ),
          AppAmountRow(
            label: t('staff.outcome.master'),
            hint: [
              t.personName(booking.master),
              if (fee > 0) t('staff.outcome.fee', {'fee': t.sum(fee)}),
            ].join(', '),
            value: t.sum(payout),
          ),
        ],
      ),
    );
  }
}

/// Вопрос перед отправкой: кому, сколько и сколько останется мастеру.
ReasonConfirm _confirmMoney(
  Translations t,
  StaffBooking booking, {
  required MoneyParts back,
  required MoneyParts kept,
  required int feeBps,
}) => (
  title: back.total == 0
      ? t('staff.outcome.confirmMaster')
      : t('staff.outcome.confirmBack', {'price': t.sum(back.total)}),
  text: [
    if (back.total > 0)
      t('staff.outcome.toClient', {
        'name': t.personName(booking.client),
        'price': t.sum(back.total),
      }),
    t('staff.outcome.toMaster', {
      'name': t.personName(booking.master),
      'price': t.sum(kept.payout(feeBps)),
    }),
    t('staff.outcome.final'),
  ].join(' '),
);

/// Сколько вернуть: за работу и за материалы отдельно.
class _PartFields extends StatelessWidget {
  const _PartFields({
    required this.left,
    required this.labor,
    required this.materials,
    required this.isTravel,
    required this.errorText,
    required this.onChanged,
  });

  /// Больше этого вернуть нельзя.
  final MoneyParts left;
  final int? labor;
  final int? materials;
  final bool isTravel;
  final String? errorText;
  final void Function(int? labor, int? materials) onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    String upTo(int value) =>
        t('staff.refund.upTo', {'price': t.number(value)});
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        if (left.labor > 0)
          AppAmountField(
            label: t(isTravel ? 'staff.refund.travel' : 'staff.refund.labor'),
            hint: upTo(left.labor),
            value: labor,
            onChanged: (value) => onChanged(value, materials),
          ),
        if (left.materials > 0)
          AppAmountField(
            label: t('staff.refund.materials'),
            hint: upTo(left.materials),
            value: materials,
            onChanged: (value) => onChanged(labor, value),
          ),
        if (errorText case final text?) AppErrorText(text),
        Align(
          alignment: Alignment.centerLeft,
          child: AppLinkButton(
            label: t('staff.refund.all', {'price': t.sum(left.total)}),
            onTap: () => onChanged(left.labor, left.materials),
          ),
        ),
      ],
    );
  }
}

/// Почему такую сумму вернуть нельзя. null: можно. [limit]: предел
/// сотрудника, null у админа.
String? _partsError(
  Translations t,
  MoneyParts back,
  MoneyParts left,
  int? limit,
) {
  if (back.total == 0) return t('staff.refund.zero');
  if (back.labor > left.labor || back.materials > left.materials) {
    return t('error.refundTooMuch', {
      'labor': t.sum(left.labor),
      'materials': t.sum(left.materials),
    });
  }
  return _limitError(t, back, limit);
}

String? _limitError(Translations t, MoneyParts back, int? limit) =>
    limit != null && back.total > limit
    ? t('error.refundLimit', {'max': t.sum(limit)})
    : null;

/// Возврат денег, которые уже у мастера.
class RefundForm extends StatefulWidget {
  const RefundForm(this.booking, this.payment, {super.key});

  final StaffBooking booking;
  final StaffPayment payment;

  @override
  State<RefundForm> createState() => _RefundFormState();
}

class _RefundFormState extends State<RefundForm> {
  /// Один на всю форму: повтор после обрыва второй раз не вернёт.
  final _key = Conversations.newKey();
  late StaffBooking _booking = widget.booking;
  late MoneyParts _left = widget.payment.canRefund!;
  int? _labor;
  int? _materials;
  String? _error;

  MoneyParts get _back =>
      MoneyParts(labor: _labor ?? 0, materials: _materials ?? 0);

  bool _check() {
    setState(
      () => _error = _partsError(context.t, _back, _left, _booking.refundLeft),
    );
    return _error == null;
  }

  /// Пока смотрели, сумма изменилась: показываем новую и ждём человека.
  Future<void> _refresh(ApiException error) async {
    try {
      final booking = await loadStaffBooking(_booking.id);
      final payment = booking.payments
          .where((payment) => payment.id == widget.payment.id)
          .firstOrNull;
      if (!mounted) return;
      setState(() {
        _booking = booking;
        _left = payment?.canRefund ?? const MoneyParts();
      });
    } on ApiException {
      // Причину отказа форма уже показала.
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final back = _back;
    final kept = _left - back;
    final isShown = back.total > 0 && kept.labor >= 0 && kept.materials >= 0;
    final limit = _booking.refundLeft;
    return ReasonForm(
      about: [
        t('staff.refund.about'),
        if (limit != null) t('staff.refund.limit', {'price': t.sum(limit)}),
      ].join(' '),
      button: t('staff.refund.button'),
      isDanger: true,
      check: _check,
      confirm: () => _confirmMoney(
        t,
        _booking,
        back: back,
        kept: kept,
        feeBps: widget.payment.feeBps,
      ),
      send: (reason) async {
        await refundPayment(
          widget.payment.id,
          key: _key,
          back: back,
          left: _left,
          reason: reason,
        );
        return t('staff.refund.done', {'price': t.sum(back.total)});
      },
      onRefused: _refresh,
      // Обычный текст этой ошибки говорит о новой оплате, а не о возврате.
      errorText: (error) => error.code == 'paymentUnavailable'
          ? t('staff.refund.otherProvider')
          : null,
      children: [
        _PartFields(
          left: _left,
          labor: _labor,
          materials: _materials,
          isTravel: widget.payment.isTravel,
          errorText: _error,
          onChanged: (labor, materials) => setState(() {
            _labor = labor;
            _materials = materials;
            _error = null;
          }),
        ),
        if (isShown)
          MoneyOutcome(
            booking: _booking,
            back: back,
            kept: kept,
            feeBps: widget.payment.feeBps,
          ),
      ],
    );
  }
}

/// Приходил ли мастер. Кто прав, тому и плата за проезд.
class NoShowForm extends StatefulWidget {
  const NoShowForm(this.booking, {super.key});

  final StaffBooking booking;

  @override
  State<NoShowForm> createState() => _NoShowFormState();
}

class _NoShowFormState extends State<NoShowForm> {
  bool? _isMasterRight;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final booking = widget.booking;
    final isMasterRight = _isMasterRight;
    final stake = MoneyParts(labor: booking.dispute!.amount);
    const nothing = MoneyParts();
    final back = isMasterRight ?? true ? nothing : stake;
    final kept = stake - back;
    final feeBps =
        booking.payments
            .where((payment) => payment.status == PaymentStatus.disputed)
            .firstOrNull
            ?.feeBps ??
        0;
    String effect() => t(
      isMasterRight!
          ? 'staff.noShow.masterEffect'
          : 'staff.noShow.clientEffect',
    );
    return ReasonForm(
      about: t('staff.noShow.about'),
      button: t('staff.decideButton'),
      isDanger: true,
      check: () {
        setState(() {
          _error = isMasterRight == null
              ? t('staff.chooseError')
              : _limitError(t, back, booking.refundLeft);
        });
        return _error == null;
      },
      confirm: () {
        final money = _confirmMoney(
          t,
          booking,
          back: back,
          kept: kept,
          feeBps: feeBps,
        );
        return (
          title: t(
            isMasterRight! ? 'staff.noShow.master' : 'staff.noShow.client',
          ),
          text: [
            effect(),
            if (stake.total > 0) money.text else t('staff.outcome.final'),
          ].join(' '),
        );
      },
      send: (reason) async {
        await resolveNoShow(
          booking.id,
          isMasterRight: isMasterRight!,
          reason: reason,
        );
        return t('staff.decided');
      },
      children: [
        for (final isMaster in const [false, true])
          AppOptionRow(
            title: t(isMaster ? 'staff.noShow.master' : 'staff.noShow.client'),
            subtitle: t(
              isMaster
                  ? 'staff.noShow.masterEffect'
                  : 'staff.noShow.clientEffect',
            ),
            selected: isMaster == isMasterRight,
            inCard: false,
            onTap: () => setState(() {
              _isMasterRight = isMaster;
              _error = null;
            }),
          ),
        if (_error case final error?) AppErrorText(error),
        if (isMasterRight != null && stake.total > 0)
          MoneyOutcome(
            booking: booking,
            back: back,
            kept: kept,
            feeBps: feeBps,
          ),
      ],
    );
  }
}

/// Как разделить остановленные деньги за работу.
enum _Split { client, master, part }

/// Проблема с работой: всё клиенту, всё мастеру или часть.
class WorkProblemForm extends StatefulWidget {
  const WorkProblemForm(this.booking, {super.key});

  final StaffBooking booking;

  @override
  State<WorkProblemForm> createState() => _WorkProblemFormState();
}

class _WorkProblemFormState extends State<WorkProblemForm> {
  late StaffBooking _booking = widget.booking;
  _Split? _split;
  int? _labor;
  int? _materials;
  String? _error;

  MoneyParts get _stake => _booking.workProblem!.stake;

  MoneyParts get _back => switch (_split) {
    _Split.client => _stake,
    _Split.part => MoneyParts(labor: _labor ?? 0, materials: _materials ?? 0),
    _ => const MoneyParts(),
  };

  int get _feeBps =>
      _booking.payments
          .where(
            (payment) =>
                !payment.isTravel && payment.status == PaymentStatus.disputed,
          )
          .firstOrNull
          ?.feeBps ??
      0;

  bool _check() {
    final t = context.t;
    setState(
      () => _error = switch (_split) {
        null => t('staff.chooseError'),
        _Split.part => _partsError(t, _back, _stake, _booking.refundLeft),
        _ => _limitError(t, _back, _booking.refundLeft),
      },
    );
    return _error == null;
  }

  Future<void> _refresh(ApiException error) async {
    try {
      final booking = await loadStaffBooking(_booking.id);
      if (mounted && booking.workProblem != null) {
        setState(() => _booking = booking);
      }
    } on ApiException {
      // Причину отказа форма уже показала.
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final back = _back;
    final kept = _stake - back;
    final isShown =
        _split != null &&
        kept.labor >= 0 &&
        kept.materials >= 0 &&
        (_split != _Split.part || back.total > 0);
    return ReasonForm(
      about: t('staff.work.about', {'price': t.sum(_stake.total)}),
      button: t('staff.decideButton'),
      isDanger: true,
      check: _check,
      confirm: () =>
          _confirmMoney(t, _booking, back: back, kept: kept, feeBps: _feeBps),
      send: (reason) async {
        await resolveWork(
          _booking.id,
          back: back,
          stake: _stake,
          reason: reason,
        );
        return t('staff.decided');
      },
      onRefused: _refresh,
      children: [
        for (final split in _Split.values)
          AppOptionRow(
            title: t('staff.work.${split.name}'),
            selected: split == _split,
            inCard: false,
            onTap: () => setState(() {
              _split = split;
              _error = null;
            }),
          ),
        if (_split == _Split.part)
          _PartFields(
            left: _stake,
            labor: _labor,
            materials: _materials,
            isTravel: false,
            errorText: _error,
            onChanged: (labor, materials) => setState(() {
              _labor = labor;
              _materials = materials;
              _error = null;
            }),
          )
        else if (_error case final error?)
          AppErrorText(error),
        if (isShown)
          MoneyOutcome(
            booking: _booking,
            back: back,
            kept: kept,
            feeBps: _feeBps,
          ),
      ],
    );
  }
}

/// Отмена заказа, по которому ещё не начали работать.
class CancelForm extends StatefulWidget {
  const CancelForm(this.booking, {super.key});

  final StaffBooking booking;

  @override
  State<CancelForm> createState() => _CancelFormState();
}

class _CancelFormState extends State<CancelForm> {
  bool _toMaster = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final booking = widget.booking;
    // Плата за проезд уже списана: решаем, кому она достанется.
    final payment = booking.payments
        .where(
          (payment) => payment.isTravel && payment.status == PaymentStatus.paid,
        )
        .firstOrNull;
    final stake = MoneyParts(labor: payment?.labor ?? 0);
    final back = _toMaster ? const MoneyParts() : stake;
    final kept = stake - back;
    final feeBps = payment?.feeBps ?? 0;
    return ReasonForm(
      about: t('staff.cancel.about'),
      button: t('staff.cancel.button'),
      isDanger: true,
      check: () {
        setState(() => _error = _limitError(t, back, booking.refundLeft));
        return _error == null;
      },
      confirm: () => (
        title: t('staff.cancel.confirm', {'id': '${booking.id}'}),
        text: payment == null
            ? t('staff.cancel.confirmText')
            : [
                t('staff.cancel.confirmText'),
                _confirmMoney(
                  t,
                  booking,
                  back: back,
                  kept: kept,
                  feeBps: feeBps,
                ).text,
              ].join(' '),
      ),
      send: (reason) async {
        await cancelBooking(
          booking.id,
          travelToMaster: _toMaster,
          reason: reason,
        );
        return t('staff.cancel.done');
      },
      children: [
        if (payment != null) ...[
          for (final toMaster in const [false, true])
            AppOptionRow(
              title: t(
                toMaster ? 'staff.cancel.toMaster' : 'staff.cancel.toClient',
              ),
              selected: toMaster == _toMaster,
              inCard: false,
              onTap: () => setState(() {
                _toMaster = toMaster;
                _error = null;
              }),
            ),
          if (_error case final error?) AppErrorText(error),
          MoneyOutcome(
            booking: booking,
            back: back,
            kept: kept,
            feeBps: feeBps,
          ),
        ],
      ],
    );
  }
}

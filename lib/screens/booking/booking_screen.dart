import 'package:flutter/material.dart';

import '../../data/bookings.dart';
import '../../data/catalog.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/master.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/booking_answer.dart';
import '../../widgets/live_bookings.dart';
import '../../widgets/master_avatar.dart';
import '../../widgets/work_row.dart';
import '../chat/chat_screen.dart';
import '../master/master_screen.dart';
import '../work/work_screen.dart';

/// Одна запись: что с ней сейчас, кто, когда, где и что сделать. Макета нет.
/// Обновляется сама, пока открыта.
class BookingScreen extends StatelessWidget {
  const BookingScreen(this.booking, {super.key});

  /// Какой она была, когда открывали.
  final Booking booking;

  @override
  Widget build(BuildContext context) => LiveBookings(
    child: ListenableBuilder(
      listenable: Listenable.merge([bookings, catalog]),
      builder: (_, _) => _BookingPage(bookings.byId(booking.id) ?? booking),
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
  bool _cancelling = false;

  Booking get _booking => widget.booking;

  void _open(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _cancel() async {
    final t = context.t;
    final confirmed = await showAppConfirm(
      context,
      title: t('booking.cancelTitle'),
      text: t('booking.cancelText'),
      confirmLabel: t('booking.cancel'),
      cancelLabel: t('common.back'),
    );
    if (!confirmed || !mounted) return;
    setState(() => _cancelling = true);
    final message = await changeBooking(
      t,
      () => bookings.cancel(_booking),
      success: 'booking.cancelled',
    );
    if (!mounted) return;
    setState(() => _cancelling = false);
    showAppMessage(context, message);
  }

  /// Мастер из каталога: без него не открыть ни страницу, ни чат.
  Master? get _master {
    for (final master in catalogMasters) {
      if (master.id == _booking.masterId) return master;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final master = _booking.toMe ? null : _master;
    final work = _booking.work;
    final code = _booking.arrivalCode;

    return AppPage(
      title: t('booking.title'),
      gap: AppSpacing.lg,
      bottom: _booking.toMe && _booking.isWaiting
          ? BookingAnswer(_booking)
          : _booking.canCancel(DateTime.now())
          ? AppButton(
              label: t('booking.cancel'),
              kind: AppButtonKind.secondary,
              loading: _cancelling,
              onPressed: _cancel,
            )
          : null,
      children: [
        _status(),
        if (code != null) _code(code),
        _person(master),
        if (master != null)
          AppButton(
            label: t('master.message'),
            kind: AppButtonKind.secondary,
            icon: AppIcons.chat,
            onPressed: () => _open(ChatScreen(master: master)),
          ),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.lg,
            children: [
              _line(t('order.what'), _booking.task),
              if (_booking.address.isNotEmpty)
                _line(t('field.address'), _booking.address),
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

  Widget _status() {
    final t = context.t;
    final note = t.bookingNote(_booking);
    final hint = switch (_booking.status) {
      BookingStatus.pending =>
        _booking.toMe ? 'booking.answerMeHint' : 'booking.answerByHint',
      BookingStatus.declined when !_booking.toMe => 'booking.declinedHint',
      _ => null,
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          AppStatusLabel(t.bookingStatus(_booking), tone: _booking.tone),
          Text(
            '${t.fullDay(_booking.day)}, '
            '${_booking.window}',
            style: AppText.section,
          ),
          if (note != null) Text(note, style: AppText.body),
          if (hint != null) Text(t(hint), style: AppText.caption),
        ],
      ),
    );
  }

  Widget _code(String code) {
    final t = context.t;
    return AppCard(
      selected: true,
      child: Row(
        spacing: AppSpacing.lg,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(t('booking.code'), style: AppText.name),
                Text(t('booking.codeHint'), style: AppText.caption),
              ],
            ),
          ),
          Text(
            code,
            // Читать по цифрам, а не как число.
            semanticsLabel: code.split('').join(' '),
            style: AppText.display.copyWith(color: AppColors.primaryDark),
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
            : const AppIcon(
                AppIcons.next,
                size: 20,
                color: AppColors.textSecondary,
              ),
      ),
    );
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
      Text(label, style: AppText.small),
      Text(value, style: AppText.body),
    ],
  );
}

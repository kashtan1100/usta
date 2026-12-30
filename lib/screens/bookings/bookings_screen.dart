import 'package:flutter/material.dart';

import '../../data/bookings.dart';
import '../../data/session.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/user_role.dart';
import '../../ui_kit/ui_kit.dart';
import '../booking/booking_screen.dart';
import '../login/phone_screen.dart';
import 'booking_card.dart';

/// Раздел «Записи». Показывается внутри главной, она же его и обновляет.
/// Макета нет.
///
/// У кого есть анкета мастера, видит две вкладки: заявки к нему и свои.
/// Это не зависит от роли: клиенты записываются к мастеру, даже когда он сам
/// ищет мастера, и пропустить такую заявку нельзя.
class BookingsScreen extends StatefulWidget {
  const BookingsScreen({super.key, required this.onFindMaster});

  final VoidCallback onFindMaster;

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  /// Выбранная вкладка. null: какая подходит роли.
  bool? _toMe;

  void _open(Booking booking) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => BookingScreen(booking)));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([bookings, session]),
    builder: (context, _) {
      final t = context.t;
      final isMaster = session.ownMaster != null;
      final toMe = isMaster && (_toMe ?? session.role == UserRole.master);
      return SingleChildScrollView(
        padding: EdgeInsets.only(
          top: MediaQuery.paddingOf(context).top + AppSpacing.page,
          bottom: 24,
        ),
        child: AppContent(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.xl,
            children: [
              Semantics(
                header: true,
                child: Text(t('nav.bookings'), style: AppText.display),
              ),
              if (isMaster)
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: AppWidth.form),
                    child: AppSegmented(
                      labels: [
                        [
                          t('booking.toMe'),
                          if (bookings.newCount > 0) '${bookings.newCount}',
                        ].join(', '),
                        t('booking.mine'),
                      ],
                      selected: toMe ? 0 : 1,
                      onChanged: (index) => setState(() => _toMe = index == 0),
                    ),
                  ),
                ),
              ..._content(toMe: toMe),
            ],
          ),
        ),
      );
    },
  );

  List<Widget> _content({required bool toMe}) {
    final t = context.t;
    if (!session.isSignedIn) {
      return [
        AppEmpty(
          icon: AppIcons.calendar,
          title: t('booking.guest'),
          hint: t('booking.guestHint'),
          action: AppButton(
            label: t('login.submit'),
            onPressed: () => requireSignIn(context),
          ),
        ),
      ];
    }
    final error = bookings.error;
    final list = bookings.list;
    if (list == null) {
      return [
        if (error == null)
          AppLoading(label: t('common.loading'))
        else
          AppEmpty(
            icon: AppIcons.offline,
            title: t.error(error),
            hint: t('error.retryHint'),
            action: AppButton(
              label: t('common.retry'),
              onPressed: bookings.load,
            ),
          ),
      ];
    }

    final own = list.where((booking) => booking.toMe == toMe).toList();
    if (own.isEmpty) {
      return [
        AppEmpty(
          icon: AppIcons.calendar,
          title: t(toMe ? 'booking.emptyToMe' : 'booking.emptyMine'),
          hint: t(toMe ? 'booking.emptyToMeHint' : 'booking.emptyMineHint'),
          action: toMe
              ? null
              : AppButton(
                  label: t('chats.findMaster'),
                  onPressed: widget.onFindMaster,
                ),
        ),
      ];
    }
    final now = DateTime.now();
    final waiting = own.where((booking) => booking.isWaiting).toList();
    // Первой та, на которую отвечать раньше.
    if (toMe) waiting.sort((a, b) => a.respondBy.compareTo(b.respondBy));
    final upcoming = own
        .where((booking) => !booking.isWaiting && booking.isCurrent(now))
        .toList();
    final recent =
        own
            .where((booking) => !booking.isWaiting && !booking.isCurrent(now))
            .toList()
          ..sort((a, b) => b.starts.compareTo(a.starts));
    return [
      // Показываем прежние записи, но честно говорим, что они не свежие.
      if (error != null) AppErrorText(t.error(error)),
      ..._section(toMe ? 'booking.new' : 'booking.waiting', waiting),
      ..._section('booking.upcoming', upcoming),
      ..._section('booking.recent', recent),
    ];
  }

  List<Widget> _section(String titleKey, List<Booking> list) => [
    if (list.isNotEmpty)
      AppSection(
        title: context.t(titleKey),
        count: list.length,
        child: AppGrid(
          minItemWidth: 330,
          gap: AppSpacing.lg,
          rowGap: AppSpacing.lg,
          children: [
            for (final booking in list)
              BookingCard(
                // Иначе ожидание ответа перешло бы на соседнюю карточку.
                key: ValueKey(booking.id),
                booking: booking,
                onTap: () => _open(booking),
              ),
          ],
        ),
      ),
  ];
}

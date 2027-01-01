import 'package:flutter/material.dart';

import '../../data/bookings.dart';
import '../../data/money.dart';
import '../../data/session.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/reliability.dart';
import '../../models/user_role.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/booking_card.dart';
import '../../widgets/live_data.dart';
import '../../widgets/reliability_card.dart';
import '../booking/booking_screen.dart';
import '../history/history_screen.dart';
import '../login/phone_screen.dart';
import '../move/moves_screen.dart';
import 'journal_calendar.dart';

/// Раздел «Записи». Показывается внутри главной, она же его и обновляет.
/// Макета нет.
///
/// Сначала то, на что нужно ответить, потом календарь: кто и когда приходит.
/// На компьютере календарь слева, записи справа.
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

  /// Остальные недавние есть в истории.
  static const _recentShown = 4;

  void _open(Booking booking) => openScreen(context, BookingScreen(booking));

  @override
  Widget build(BuildContext context) => LiveData(
    every: const Duration(seconds: 30),
    load: reliability.load,
    child: _list(),
  );

  Widget _list() => ListenableBuilder(
    listenable: Listenable.merge([bookings, session, reliability]),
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
                child: Text(t('nav.bookings'), style: context.text.display),
              ),
              if (isMaster)
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: AppWidth.form),
                    child: AppSegmented(
                      labels: [
                        [t('booking.toMe'), ..._count(toMe: true)].join(', '),
                        [t('booking.mine'), ..._count(toMe: false)].join(', '),
                      ],
                      selected: toMe ? 0 : 1,
                      onChanged: (index) => setState(() => _toMe = index == 0),
                    ),
                  ),
                ),
              // Пока всё хорошо, место не занимаем: уровень есть в кабинете.
              if (toMe &&
                  (reliability.value?.level ?? ReliabilityLevel.ok) !=
                      ReliabilityLevel.ok)
                const ReliabilityCard(),
              ..._content(toMe: toMe),
            ],
          ),
        ),
      );
    },
  );

  /// Сколько записей ждут ответа на этой вкладке. Ноль не пишем.
  List<String> _count({required bool toMe}) => [
    if (bookings.countNew(toMe: toMe) case final count when count > 0) '$count',
  ];

  List<Widget> _content({required bool toMe}) {
    if (!session.isSignedIn) return [_guest()];
    final list = bookings.list;
    if (list == null) return [_notLoaded()];

    final own = list.where((booking) => booking.toMe == toMe).toList();
    if (own.isEmpty) {
      // Здесь только последний месяц, раньше записи могли быть.
      return [_empty(toMe: toMe), _history(toMe: toMe)];
    }
    final groups = _Groups(own, DateTime.now(), toMe: toMe);
    final error = bookings.error;
    // Показываем прежние записи, но честно говорим, что они не свежие.
    final failed = [if (error != null) AppErrorText(context.t.error(error))];
    final urgent = [
      if (groups.moving > 0) _moves(groups.moving),
      ..._section('booking.attention', groups.attention),
      ..._section('booking.new', groups.fresh),
    ];
    final others = [
      ..._section('booking.waiting', groups.waiting),
      ..._section('booking.upcoming', groups.upcoming),
      ..._section(
        'booking.recent',
        groups.recent.take(_recentShown).toList(),
        // Видны не все, остальные в истории: число бы путало.
        hasCount: false,
      ),
      _history(toMe: toMe),
    ];
    final calendar = JournalCalendar(
      // У каждой вкладки свои записи и свой выбранный день.
      key: ValueKey((toMe, session.account?.id)),
      toMe: toMe,
      onOpen: _open,
    );
    if (!AppLayout.of(context).isDesktop) {
      return [...failed, ...urgent, calendar, ...others];
    }
    return [
      ...failed,
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.section,
        children: [
          SizedBox(width: 360, child: calendar),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSpacing.xl,
              children: [...urgent, ...others],
            ),
          ),
        ],
      ),
    ];
  }

  Widget _guest() {
    final t = context.t;
    return AppEmpty(
      icon: AppIcons.calendar,
      title: t('booking.guest'),
      hint: t('booking.guestHint'),
      action: AppButton(
        label: t('login.submit'),
        onPressed: () => requireSignIn(context),
      ),
    );
  }

  /// Записей ещё не видели: ждём ответа или связи нет.
  Widget _notLoaded() {
    final t = context.t;
    final error = bookings.error;
    if (error == null) return AppLoading(label: t('common.loading'));
    return AppEmpty(
      icon: AppIcons.offline,
      title: t.error(error),
      hint: t('error.retryHint'),
      action: AppButton(label: t('common.retry'), onPressed: bookings.load),
    );
  }

  Widget _empty({required bool toMe}) {
    final t = context.t;
    return AppEmpty(
      icon: AppIcons.calendar,
      title: t(toMe ? 'booking.emptyToMe' : 'booking.emptyMine'),
      hint: t(toMe ? 'booking.emptyToMeHint' : 'booking.emptyMineHint'),
      action: toMe
          ? null
          : AppButton(
              label: t('chats.findMaster'),
              onPressed: widget.onFindMaster,
            ),
    );
  }

  /// «Предложите другое время»: скольким клиентам.
  Widget _moves(int count) {
    final t = context.t;
    return AppLinkCard(
      icon: AppIcons.calendar,
      title: t('move.title'),
      hint: t('move.count', {'count': count}),
      selected: true,
      onTap: () => openScreen(context, const MovesScreen()),
    );
  }

  Widget _history({required bool toMe}) {
    final t = context.t;
    return AppLinkCard(
      icon: AppIcons.calendar,
      title: t('history.title'),
      hint: t(toMe ? 'history.toMeHint' : 'history.mineHint'),
      onTap: () => openScreen(context, HistoryScreen(toMe: toMe)),
    );
  }

  /// Раздел с карточками. Пустой не показываем.
  List<Widget> _section(
    String titleKey,
    List<Booking> list, {
    bool hasCount = true,
  }) => [
    if (list.isNotEmpty)
      AppSection(
        title: context.t(titleKey),
        count: hasCount ? list.length : null,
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

/// Записи одной вкладки, разложенные по разделам экрана.
class _Groups {
  _Groups(List<Booking> own, DateTime now, {required this.toMe}) {
    for (final booking in own) {
      final isAsked = booking.isWaiting || booking.isMoving;
      if (booking.needsMe(now)) attention.add(booking);
      if (isAsked && !booking.needsAnswer) waiting.add(booking);
      if (toMe && booking.needsAnswer) {
        if (booking.isWaiting) fresh.add(booking);
        if (booking.isMoving) moving++;
      }
      if (!isAsked && !booking.needsMe(now)) {
        (booking.status.isActive ? upcoming : recent).add(booking);
      }
    }
    fresh.sort((a, b) => a.respondBy.compareTo(b.respondBy));
    recent.sort((a, b) => b.starts.compareTo(a.starts));
  }

  final bool toMe;

  /// «Нужно ваше действие».
  final attention = <Booking>[];

  /// Новые заявки мастеру, первой та, на которую отвечать раньше. У клиента
  /// такие в [attention].
  final fresh = <Booking>[];

  /// Ждём ответа другой стороны.
  final waiting = <Booking>[];
  final upcoming = <Booking>[];

  /// Закрытые, сначала новые.
  final recent = <Booking>[];

  /// Скольким клиентам мастеру предложить другое время. Сами они на
  /// отдельном экране.
  int moving = 0;
}

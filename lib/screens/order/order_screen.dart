import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../data/places.dart';
import '../../data/schedule.dart';
import '../../data/session.dart';
import '../../data/zones.dart';
import '../../l10n/booking_labels.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/master.dart';
import '../../models/place.dart';
import '../../models/schedule.dart';
import '../../models/travel.dart';
import '../../models/travel_zone.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_row.dart';
import '../../widgets/photo_tiles.dart';
import '../../widgets/work_row.dart';
import '../booking/booking_screen.dart';
import '../login/phone_screen.dart';
import '../place/place_screen.dart';
import '../place/places_screen.dart';
import 'order_travel.dart';

/// Заявка мастеру на день и окно. «Отправить» создаёт запись на сервере
/// и открывает её. Кто не вошёл, входит и возвращается в эту же форму.
///
/// Свободное время обновляется, пока форма открыта: его могут занять.
///
/// Имя спрашивает один раз: пока его нет в аккаунте. Иначе мастер не знал бы,
/// к кому едет.
///
/// Куда приехать, берём из выбранного места, его можно сменить. Мест ещё нет:
/// адрес пишут словами или отмечают на карте. Под адресом сразу видно,
/// выезжает ли туда мастер.
///
/// Фото можно не добавлять. Ошибки появляются после первого нажатия
/// «Отправить» и пропадают, как только поле исправили.
class OrderScreen extends StatefulWidget {
  const OrderScreen({super.key, required this.master, this.work});

  final Master master;

  /// Работа, с которой нажали «Хочу так же».
  final Work? work;

  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  final _task = TextEditingController();
  final _address = TextEditingController();
  final _name = TextEditingController();

  // Чтобы прокрутить к первой ошибке.
  final _taskKey = GlobalKey();
  final _dayKey = GlobalKey();
  final _timeKey = GlobalKey();
  final _nameKey = GlobalKey();
  final _addressKey = GlobalKey();

  /// Выбранное место. null: адрес пишут в поле.
  Place? _place = places.current;

  List<String> _photos = const [];
  DateTime? _day;
  int? _pickedHour;
  bool _showErrors = false;
  bool _sending = false;

  /// null, пока не загрузили.
  FreeSlots? _slots;
  ApiException? _slotsError;
  late final Timer _refresh;

  /// Дорога до выбранного места. null, пока сервер не ответил.
  TravelQuote? _travel;
  bool _travelFailed = false;

  /// Ответ про прежнее место не нужен.
  int _travelRequest = 0;

  @override
  void initState() {
    super.initState();
    _loadSlots();
    _loadTravel();
    _refresh = Timer.periodic(const Duration(minutes: 1), (_) {
      _loadSlots();
      _loadTravel();
    });
  }

  @override
  void dispose() {
    _refresh.cancel();
    _task.dispose();
    _address.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _loadSlots() async {
    if (_slotsError != null) setState(() => _slotsError = null);
    try {
      final slots = await loadFreeSlots(widget.master.id);
      if (mounted) setState(() => _slots = slots);
    } on ApiException catch (error) {
      // Уже загруженное остаётся: занятое время не пропустит сервер.
      if (mounted) setState(() => _slotsError = error);
    }
  }

  Future<void> _loadTravel() async {
    final request = ++_travelRequest;
    TravelQuote? travel;
    try {
      travel = await loadTravel(widget.master.id, _place?.point);
    } on ApiException {
      // Уровень посчитаем сами, без цены: её всё равно назовёт мастер.
    }
    if (!mounted || request != _travelRequest) return;
    setState(() {
      _travel = travel ?? _travel;
      _travelFailed = travel == null;
    });
  }

  /// null: зоны у мастера нет. Сервер ещё не ответил: считаем по зоне
  /// из каталога теми же правилами.
  TravelLevel? get _level {
    final travel = _travel;
    return travel == null
        ? widget.master.zone.levelAt(_place?.point)
        : travel.level;
  }

  /// Мастер работает только в своём районе.
  bool get _isStrict => _travel?.onlyZone ?? widget.master.zone.isStrict;

  /// Сюда он точно не поедет: отправлять нечего.
  bool get _isRefused => _isStrict && _level == TravelLevel.outside;

  /// Выбранное окно. null, если его успели занять.
  int? get _hour =>
      _slots?.isFree(_day, _pickedHour) ?? false ? _pickedHour : null;

  // Ключи текстов ошибок, null если всё в порядке.
  String? get _taskError =>
      _task.text.trim().isEmpty ? 'order.whatError' : null;
  String? get _dayError =>
      _slots?.days[_day] == null ? 'order.whenError' : null;
  String? get _timeError => _hour == null ? 'order.timeError' : null;
  String? get _addressError => _place == null && _address.text.trim().isEmpty
      ? 'order.addressError'
      // Без точки не узнать, его ли это район, и сервер заявку не примет.
      : _isStrict && _level == TravelLevel.unknown
      ? 'error.zoneNeedsPoint'
      : null;

  bool get _asksName => session.account?.name.trim().isEmpty ?? true;
  String? get _nameError =>
      _asksName && _name.text.trim().isEmpty ? 'profile.nameError' : null;

  String? _shown(String? error) =>
      _showErrors && error != null ? context.t(error) : null;

  Future<void> _pickPlace() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final picked = await openPlaces(context, address: _address.text.trim());
    if (!mounted) return;
    final old = _place;
    // Ничего не выбрали, но прежнее место могли исправить или удалить.
    final place =
        picked ?? (old == null ? null : places.fresh(old) ?? places.current);
    _setPlace(place);
  }

  void _setPlace(Place? place) {
    setState(() {
      // Другая точка: прежний ответ про дорогу уже неверный.
      if (place?.point != _place?.point) _travel = null;
      _place = place;
    });
    _loadTravel();
  }

  /// Место выбрано, но точки на карте у него нет.
  Future<void> _markPlace() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final place = _place!;
    final saved = await Navigator.of(
      context,
    ).push(MaterialPageRoute<Place>(builder: (_) => PlaceScreen(place: place)));
    if (mounted) _setPlace(saved ?? places.fresh(place) ?? places.current);
  }

  Future<void> _send() async {
    if (_sending) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final firstError = [
      if (_taskError != null) _taskKey,
      if (_dayError != null) _dayKey,
      if (_timeError != null) _timeKey,
      if (_nameError != null) _nameKey,
      if (_addressError != null) _addressKey,
    ].firstOrNull;
    if (firstError != null) {
      setState(() => _showErrors = true);
      scrollToField(firstError);
      return;
    }

    final day = _day!;
    final hour = _hour!;
    final address = _place?.fullAddress ?? _address.text.trim();
    final point = _place?.point;
    if (!await requireSignIn(context) || !mounted) return;

    setState(() => _sending = true);
    final Booking booking;
    try {
      // Вошли в аккаунт, где имя уже есть: его и оставляем.
      if (_asksName) await session.setName(_name.text.trim());
      booking = await bookings.create(
        master: widget.master,
        work: widget.work,
        task: _task.text.trim(),
        photos: _photos,
        day: day,
        hour: hour,
        address: address,
        point: point,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      showAppMessage(context, context.t.error(error));
      // Время могли занять: покажем, что осталось. Остальное не трогаем.
      unawaited(_loadSlots());
      unawaited(_loadTravel());
      return;
    }
    if (!mounted) return;
    showAppMessage(context, context.t('order.sent'));
    // Не push: «Назад» из записи не должен вести к отправленной форме.
    unawaited(
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => BookingScreen(booking)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final work = widget.work;
    return AppPage(
      title: t('order.title'),
      gap: 24,
      bottom: AppButton(
        label: t('order.submit'),
        loading: _sending,
        onPressed: (_slots?.days.isEmpty ?? false) || _isRefused ? null : _send,
      ),
      children: [
        MasterRow(widget.master),
        // Сразу, а не после всей формы: заполнять её незачем.
        if (_isRefused)
          AppCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSpacing.lg,
              children: [
                const AppZoneMark(AppZoneTone.outside),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t('master.refusedZone', {'place': _place?.label ?? ''}),
                        style: context.text.body,
                      ),
                      AppLinkButton(
                        label: t('order.changePlace'),
                        onTap: _pickPlace,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (work != null)
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: WorkRow(
              work: work,
              caption: t('work.wantSame'),
              arrow: false,
            ),
          ),
        AppTextField(
          key: _taskKey,
          label: t('order.what'),
          controller: _task,
          errorText: _shown(_taskError),
          maxLines: 3,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(1000)],
          onChanged: (_) => setState(() {}),
        ),
        AppField(
          label: t('order.current'),
          child: PhotoTiles(
            photos: _photos,
            onChanged: (photos) => setState(() => _photos = photos),
          ),
        ),
        ..._when(),
        if (_asksName)
          Column(
            key: _nameKey,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSpacing.sm,
            children: [
              AppTextField(
                label: t('account.name'),
                controller: _name,
                errorText: _shown(_nameError),
                keyboardType: TextInputType.name,
                autofillHints: const [AutofillHints.name],
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                inputFormatters: [LengthLimitingTextInputFormatter(80)],
                onChanged: (_) => setState(() {}),
              ),
              Text(t('booking.nameHint'), style: context.text.caption),
            ],
          ),
        _where(),
      ],
    );
  }

  Widget _where() {
    final t = context.t;
    final place = _place;
    final level = _level;
    return Column(
      key: _addressKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        if (place == null)
          AppTextField(
            label: t('field.address'),
            controller: _address,
            errorText: _shown(_addressError),
            keyboardType: TextInputType.streetAddress,
            autofillHints: const [AutofillHints.fullStreetAddress],
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            inputFormatters: [LengthLimitingTextInputFormatter(150)],
            onChanged: (_) => setState(() {}),
          )
        else
          AppField(
            label: t('field.address'),
            errorText: _shown(_addressError),
            child: AppCard(
              child: AppListRow(
                leading: AppIcon(
                  AppIcons.pin,
                  color: context.colors.onPrimarySoft,
                ),
                title: place.label,
                subtitle: place.title.isEmpty
                    ? place.details
                    : place.fullAddress,
                subtitleMaxLines: 3,
              ),
            ),
          ),
        if (level != null)
          OrderTravel(
            level: level,
            quote: _travel,
            isStrict: _isStrict,
            onMark: place == null ? null : _markPlace,
          ),
        Text(t('order.addressHint'), style: context.text.caption),
        AppButton(
          label: t(place == null ? 'order.pickPlace' : 'order.changePlace'),
          icon: AppIcons.pin,
          kind: AppButtonKind.secondary,
          onPressed: _pickPlace,
        ),
      ],
    );
  }

  /// День и окна. Пока времени нет или его не узнать, одно сообщение.
  List<Widget> _when() {
    final t = context.t;
    final slots = _slots;
    final day = _day;
    final hour = _hour;
    if (slots == null || slots.days.isEmpty) {
      final error = _slotsError;
      return [
        AppField(
          key: _dayKey,
          label: t('order.when'),
          child: slots != null
              ? AppEmpty(
                  icon: AppIcons.calendar,
                  title: t('order.noSlots'),
                  hint: switch (slots.pausedUntil) {
                    null => t('order.noSlotsHint'),
                    final until => t('error.masterPausedUntil', {
                      'time': t.deadline(until),
                    }),
                  },
                )
              : error == null
              ? AppLoading(label: t('common.loading'))
              : AppEmpty(
                  icon: AppIcons.offline,
                  title: t('order.slotsError'),
                  hint: t.error(error),
                  action: AppButton(
                    label: t('common.retry'),
                    kind: AppButtonKind.secondary,
                    onPressed: _loadSlots,
                  ),
                ),
        ),
      ];
    }
    return [
      AppField(
        key: _dayKey,
        label: t('order.when'),
        errorText: _shown(_dayError),
        child: AppCalendar(
          first: slots.from,
          last: slots.to,
          isEnabled: slots.days.containsKey,
          isSelected: (value) => value == day,
          onTap: (value) => setState(() => _day = value),
        ),
      ),
      AppField(
        key: _timeKey,
        label: t('order.time'),
        errorText: _shown(_timeError),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.md,
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final value in windowHours)
                  AppChip(
                    label: windowLabel(value),
                    selected: value == (day == null ? _pickedHour : hour),
                    // Пока день не выбран, занятых окон не видно.
                    onTap: day == null || slots.isFree(day, value)
                        ? () => setState(() => _pickedHour = value)
                        : null,
                  ),
              ],
            ),
            if (day != null && hour != null)
              Text(
                [
                  t('booking.answerBy', {
                    'time': t.deadline(slots.answerBy(day, hour)),
                  }),
                  // Только его район: адрес подойдёт, или заявки не будет.
                  if (_isStrict && (_level?.isNegotiable ?? false))
                    null
                  else if (_level?.isNegotiable ?? false)
                    t('travel.noAuto')
                  // Не узнали, выезжает ли мастер: обещать не можем.
                  else if (_travel != null || !_travelFailed)
                    t('booking.answerByHint'),
                ].nonNulls.map((text) => '$text.').join(' '),
                style: context.text.caption,
              ),
          ],
        ),
      ),
    ];
  }
}

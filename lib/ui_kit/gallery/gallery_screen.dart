import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';

import '../ui_kit.dart';

/// Все стили и компоненты на одном экране. Виден только разработчику,
/// поэтому тексты здесь написаны прямо в коде.
///
/// Добавили компонент в кит: добавьте его и сюда.
class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key, this.isDark = false, this.onDarkChanged});

  final bool isDark;
  final ValueChanged<bool>? onDarkChanged;

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  String _day = 'Завтра';
  final _filters = ['Чиланзар', 'От 4,5'];
  int _tab = 0;
  int _stars = 4;
  int? _onlyStars;
  int _step = 1;
  int _km = 5;
  (int, int) _range = (1, 3);
  int _circle = 0;
  final _circles = [
    const AppMapCircle(LatLng(41.31, 69.24), 5000),
    const AppMapCircle(LatLng(41.33, 69.32), 4000),
  ];
  DateTime _date = DateTime.utc(2027, 1, 12);
  int? _amount = 500000;
  String _option = 'Завтра, 9–12';
  bool _switch = true;
  bool _isMaster = true;
  final _code = TextEditingController(text: '481');
  final _message = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'UI kit',
      bottom: AppButton(
        label: 'AppBottomBar + AppButton',
        onPressed: () => openScreen(context, const _ExamplePage()),
      ),
      children: [
        AppSwitchRow(
          label: 'Тёмная тема',
          value: widget.isDark,
          onChanged: (dark) => widget.onDarkChanged?.call(dark),
        ),
        _colors(),
        _texts(),
        _icons(),
        _buttons(),
        _chips(),
        _fields(),
        _choices(),
        _calendar(),
        _cards(),
        _map(),
        _actions(),
        _small(),
      ],
    );
  }

  /// Слева цвет светлой темы, справа тёмной.
  Widget _colors() {
    final colors = <String, Color Function(AppColors)>{
      'primary': (c) => c.primary,
      'onPrimary': (c) => c.onPrimary,
      'primarySoft': (c) => c.primarySoft,
      'onPrimarySoft': (c) => c.onPrimarySoft,
      'brand': (c) => c.brand,
      'brandDark': (c) => c.brandDark,
      'brandButton': (c) => c.brandButton,
      'onBrand': (c) => c.onBrand,
      'onBrandSoft': (c) => c.onBrandSoft,
      'accent': (c) => c.accent,
      'onAccent': (c) => c.onAccent,
      'ink': (c) => c.ink,
      'textSecondary': (c) => c.textSecondary,
      'background': (c) => c.background,
      'surface': (c) => c.surface,
      'segment': (c) => c.segment,
      'inverse': (c) => c.inverse,
      'onInverse': (c) => c.onInverse,
      'danger': (c) => c.danger,
      'dangerFill': (c) => c.dangerFill,
      'onDanger': (c) => c.onDanger,
      'favorite': (c) => c.favorite,
      'star': (c) => c.star,
      'starEmpty': (c) => c.starEmpty,
      'track': (c) => c.track,
      'switchOff': (c) => c.switchOff,
      'zone': (c) => c.zone,
      'onZone': (c) => c.onZone,
      'avatarBlue': (_) => AppColors.avatarBlue,
      'avatarPlum': (_) => AppColors.avatarPlum,
      'onAvatar': (_) => AppColors.onAvatar,
      'photoLabel': (_) => AppColors.photoLabel,
      'onPhotoLabel': (_) => AppColors.onPhotoLabel,
    };
    return AppSection(
      title: 'AppColors',
      child: AppGrid(
        minItemWidth: 200,
        minColumns: 1,
        children: [
          for (final MapEntry(key: name, value: color) in colors.entries)
            Row(
              spacing: AppSpacing.sm,
              children: [
                for (final palette in [AppColors.light, AppColors.dark])
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color(palette),
                      borderRadius: BorderRadius.circular(AppRadius.control),
                      border: Border.all(color: context.colors.track),
                    ),
                  ),
                Expanded(child: Text(name, style: context.text.captionStrong)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _texts() {
    final styles = {
      'display': context.text.display,
      'code': context.text.code,
      'title': context.text.title,
      'section': context.text.section,
      'stat': context.text.stat,
      'name': context.text.name,
      'button': AppText.button,
      'input': context.text.input,
      'lead': context.text.lead,
      'body': context.text.body,
      'label': context.text.label,
      'caption': context.text.caption,
      'captionStrong': context.text.captionStrong,
      'small': context.text.small,
      'tiny': context.text.tiny,
    };
    return AppSection(
      title: 'AppText',
      child: Column(
        spacing: AppSpacing.sm,
        children: [
          for (final MapEntry(key: name, value: style) in styles.entries)
            Row(
              spacing: AppSpacing.sm,
              children: [
                Expanded(child: Text(name, style: style)),
                Text(
                  '${style.fontSize!.round()}/'
                  '${(style.fontSize! * style.height!).round()}, '
                  '${style.fontWeight!.value}',
                  style: context.text.small,
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _icons() => AppSection(
    title: 'AppIcons',
    child: Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.lg,
      children: [
        for (final icon in AppIcons.values)
          SizedBox(
            width: 76,
            child: Column(
              spacing: AppSpacing.xxs,
              children: [
                AppIcon(
                  icon,
                  color: icon == AppIcons.logo ? null : context.colors.primary,
                ),
                Text(
                  icon.name,
                  style: context.text.tiny,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _buttons() => AppSection(
    title: 'AppButton, AppIconButton',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        AppButton(label: 'primary', onPressed: () {}),
        AppButton(
          label: 'secondary',
          kind: AppButtonKind.secondary,
          icon: AppIcons.phone,
          onPressed: () {},
        ),
        AppButton(
          label: 'danger',
          kind: AppButtonKind.danger,
          onPressed: () {},
        ),
        ColoredBox(
          color: context.colors.brand,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: AppButton(
              label: 'onBrand',
              kind: AppButtonKind.onBrand,
              onPressed: () {},
            ),
          ),
        ),
        Row(
          spacing: AppSpacing.md,
          children: [
            const Expanded(
              child: AppButton(label: 'onPressed: null', onPressed: null),
            ),
            Expanded(
              child: AppButton(
                label: 'loading: true',
                loading: true,
                onPressed: () {},
              ),
            ),
          ],
        ),
        Row(
          spacing: AppSpacing.sm,
          children: [
            for (final kind in AppIconButtonKind.values)
              AppIconButton(
                icon: AppIcons.heart,
                label: kind.name,
                kind: kind,
                onPressed: () {},
              ),
          ],
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Row(
            spacing: AppSpacing.xl,
            children: [
              AppLinkButton(label: 'AppLinkButton', onTap: () {}),
              AppLinkButton(label: 'loading', loading: true, onTap: () {}),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _chips() => AppSection(
    title: 'AppChip, AppChoiceChips, AppFilterChip, AppSegmented',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        AppChipRow(
          children: [
            const AppChip(label: 'onTap: null', selected: false, onTap: null),
            const AppChip(
              label: '9–12',
              selected: false,
              busy: true,
              onTap: null,
            ),
            AppChip(
              label: 'icon',
              icon: AppIcons.pin,
              selected: false,
              onTap: () {},
            ),
            for (final day in ['Сегодня', 'Завтра', 'На неделе', 'Не срочно'])
              AppChip(
                label: day,
                selected: day == _day,
                onTap: () => setState(() => _day = day),
              ),
          ],
        ),
        if (_filters.isNotEmpty)
          AppChipRow(
            children: [
              for (final filter in _filters)
                AppFilterChip(
                  label: filter,
                  onRemove: () => setState(() => _filters.remove(filter)),
                ),
            ],
          ),
        AppSegmented(
          labels: const ['Мастера, 24', 'Работы, 310'],
          selected: _tab,
          onChanged: (index) => setState(() => _tab = index),
        ),
      ],
    ),
  );

  Widget _fields() => AppSection(
    title:
        'AppTextField, AppField, AppAmountField, AppSelectField, AppPhoneField, '
        'AppCodeField, AppSearchField, AppSearchButton, AppMessageField',
    child: Column(
      spacing: AppSpacing.lg,
      children: [
        AppSearchButton(hint: 'AppSearchButton', onTap: () {}),
        const AppSearchField(hint: 'Что нужно сделать?'),
        const AppSearchField(hint: 'compact: true', compact: true),
        AppCard(
          child: AppMessageField(
            hint: 'AppMessageField',
            controller: _message,
            onSubmitted: _message.clear,
          ),
        ),
        AppAmountField(
          label: 'Стоимость, сум',
          value: _amount,
          onChanged: (value) => setState(() => _amount = value),
        ),
        AppSelectField(
          label: 'Профессия',
          value: 'Сантехник',
          child: AppChoiceChips(
            values: const ['Сантехник', 'Электрик', 'Плитка'],
            labelOf: (trade) => trade,
            isSelected: (trade) => trade == 'Сантехник',
            onTap: (_) {},
          ),
        ),
        AppField(
          label: 'AppField',
          errorText: 'errorText',
          child: AppPhotoButton(label: 'Фото', onTap: () {}),
        ),
        AppPhoneField(label: 'Номер телефона', onChanged: (_) {}),
        AppCodeField(label: 'Код из СМС', controller: _code),
        const AppTextField(label: 'Имя и фамилия', hint: 'hint'),
        const AppTextField(label: 'С ошибкой', errorText: 'errorText'),
        const AppTextField(
          label: 'Неактивное',
          hint: 'enabled: false',
          enabled: false,
        ),
        const AppTextField(
          label: 'Комментарий',
          hint: 'maxLines: 3',
          maxLines: 3,
        ),
      ],
    ),
  );

  Widget _choices() => AppSection(
    title:
        'AppSwitchRow, AppSliderRow, AppRangeSlider, AppOptionCard, '
        'AppStarsInput',
    child: Column(
      spacing: AppSpacing.md,
      children: [
        AppSwitchRow(
          label: 'Есть фото до и после',
          value: _switch,
          onChanged: (value) => setState(() => _switch = value),
        ),
        AppCard(
          child: AppRangeSlider(
            label: 'AppRangeSlider',
            start: _range.$1,
            end: _range.$2,
            max: 4,
            text: (value) => '$value',
            onChanged: (start, end) => setState(() => _range = (start, end)),
          ),
        ),
        AppCard(
          child: AppSliderRow(
            label: 'Езжу на',
            value: _km,
            max: 50,
            text: (value) => '$value км',
            onChanged: (value) => setState(() => _km = value),
          ),
        ),
        AppOptionCard(
          icon: AppIcons.home,
          title: 'Я клиент',
          subtitle: 'Ищу мастера для дома',
          selected: !_isMaster,
          onTap: () => setState(() => _isMaster = false),
        ),
        AppOptionCard(
          icon: AppIcons.repair,
          title: 'Я мастер',
          subtitle: 'Показываю свои работы',
          accent: true,
          selected: _isMaster,
          onTap: () => setState(() => _isMaster = true),
        ),
        AppOptionCard(
          mark: 'Ру',
          title: 'Русский',
          selected: true,
          onTap: () {},
        ),
        AppStarsInput(
          value: _stars,
          onChanged: (value) => setState(() => _stars = value),
        ),
      ],
    ),
  );

  Widget _calendar() {
    final first = DateTime.utc(2027, 1, 5);
    return AppSection(
      title:
          'AppCalendar, AppStatusLabel, AppRatingBars, AppAmountRow, AppNotice',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.lg,
        children: [
          AppCalendar(
            first: first,
            last: DateTime.utc(2027, 2, 20),
            isEnabled: (day) =>
                day.weekday != DateTime.sunday && day.day % 9 != 0,
            isSelected: (day) => day == _date,
            isMarked: (day) => day.day == 14,
            isBusy: (day) => day.day % 9 == 0,
            onTap: (day) => setState(() => _date = day),
          ),
          const AppTitledCard(
            title: 'AppTitledCard',
            label: 'label',
            tone: AppStatusTone.waiting,
            children: [
              AppAmountRow(
                label: 'Работа',
                hint: '5 ч по 80 000 сум',
                value: '400 000 сум',
              ),
              AppAmountRow(label: 'Материалы', value: '150 000 сум'),
              AppAmountRow(label: 'Итого', value: '550 000 сум', isTotal: true),
            ],
          ),
          const AppNotice(
            title: 'Не сообщайте код заранее',
            text: 'Назовите его, когда мастер будет у вас',
          ),
          const Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              AppStatusLabel('Ждёт ответа', tone: AppStatusTone.waiting),
              AppStatusLabel('Подтверждена', tone: AppStatusTone.good),
              AppStatusLabel('Мастер отказал', tone: AppStatusTone.bad),
              AppStatusLabel('Вы отменили', tone: AppStatusTone.neutral),
            ],
          ),
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: AppRatingBars(
              counts: const {5: 95, 4: 26, 3: 4, 1: 1},
              selected: _onlyStars,
              onChanged: (stars) => setState(() => _onlyStars = stars),
              label: (stars) => 'Только с оценкой $stars',
            ),
          ),
        ],
      ),
    );
  }

  Widget _cards() => const AppSection(
    title: 'AppCard, AppListRow, AppAvatar, AppEmpty, AppLoading',
    child: Column(
      spacing: AppSpacing.md,
      children: [
        AppCard(
          child: AppListRow(
            leading: AppAvatar(name: 'Шерзод Каримов'),
            title: 'Шерзод Каримов',
            subtitle: 'Сантехник, Чиланзар',
            trailing: AppRating('4,9'),
          ),
        ),
        AppCard(
          selected: true,
          child: AppListRow(
            leading: AppAvatar(name: 'Бахтиёр Тошев', tone: AppAvatarTone.blue),
            title: 'Бахтиёр Тошев',
            subtitle: 'Завтра в 10:00 подойдёт?',
            trailing: AppCountBadge(2),
          ),
        ),
        AppCard(
          child: AppListRow(
            leading: AppAvatar(name: 'Дильшод', tone: AppAvatarTone.plum),
            title: 'Дильшод',
            subtitle: 'Плитка, Сергели',
            trailing: AppStars(4),
          ),
        ),
        AppCard(
          child: AppListRow(
            leading: AppAvatar(name: 'Нигора', picture: 'cat'),
            title: 'Нигора',
            subtitle: 'Готовая картинка вместо фото',
          ),
        ),
        AppEmpty(
          icon: AppIcons.chat,
          title: 'AppEmpty',
          hint: 'Что делать дальше',
        ),
        AppLoading(label: 'AppLoading'),
      ],
    ),
  );

  Widget _map() => AppSection(
    title: 'AppMap, AppZoneMap, AppZoneMark',
    child: Column(
      spacing: AppSpacing.md,
      children: [
        SizedBox(
          height: 260,
          child: AppMap(
            label: 'Карта',
            center: AppMap.start,
            centerPin: true,
            onAttribution: () {},
          ),
        ),
        const SizedBox(
          height: 140,
          child: AppMap(
            label: 'Картинка с кругом',
            center: AppMap.start,
            zoom: 13,
            area: AppMap.start,
            interactive: false,
          ),
        ),
        SizedBox(height: 320, child: _zoneMap()),
        Row(
          spacing: AppSpacing.sm,
          children: [for (final tone in AppZoneTone.values) AppZoneMark(tone)],
        ),
      ],
    ),
  );

  Widget _zoneMap() {
    final circle = _circles[_circle];
    final zone = AppMapZone([..._circles], near: 3000);
    void change(LatLng center, double radius) =>
        setState(() => _circles[_circle] = AppMapCircle(center, radius));
    return AppZoneMap(
      label: 'Зона',
      center: AppMap.start,
      fit: zone.bounds,
      zone: zone,
      selected: _circle,
      radiusText: (step) => '${circle.radius / 1000 + step * 0.5} км',
      onSelect: (index) => setState(() => _circle = index),
      onMove: (center) => change(center, circle.radius),
      onResize: (radius) => change(circle.center, radius.clamp(1000, 30000)),
      onStep: (by) => change(circle.center, circle.radius + by * 500),
      onNudge: (east, north) => change(
        LatLng(
          circle.center.latitude + north / 100,
          circle.center.longitude + east / 100,
        ),
        circle.radius,
      ),
    );
  }

  /// Плитки, пункты меню, ссылки и варианты на выбор.
  Widget _actions() => AppSection(
    title: 'AppIconTile, AppMenuItem, AppLinkCard, AppOptionRow, AppCallButton',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        SizedBox(
          height: 84,
          child: Row(
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: AppIconTile(
                  icon: AppIcons.calendar,
                  label: 'Плитка',
                  onTap: () {},
                ),
              ),
              Expanded(
                child: AppIconTile(
                  icon: AppIcons.more,
                  label: 'Все',
                  highlighted: true,
                  onTap: () {},
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            for (final (index, icon) in const [
              AppIcons.home,
              AppIcons.chat,
            ].indexed)
              Expanded(
                child: AppMenuItem(
                  icon: icon,
                  label: index == 0 ? 'Главная' : 'Чаты',
                  selected: index == 0,
                  count: index * 3,
                  onTap: () {},
                ),
              ),
          ],
        ),
        AppLinkCard(
          icon: AppIcons.calendar,
          title: 'История',
          hint: 'Ведёт на другой экран',
          onTap: () {},
        ),
        AppLinkCard(
          icon: AppIcons.warning,
          title: 'Споры',
          hint: 'С числом: столько там ждёт',
          count: 3,
          onTap: () {},
        ),
        for (final time in const ['Завтра, 9–12', 'Завтра, 15–18'])
          AppOptionRow(
            title: time,
            selected: time == _option,
            inCard: false,
            onTap: () => setState(() => _option = time),
          ),
        const AppOptionRow(
          title: 'Завтра, 12–15',
          subtitle: 'Занято',
          busy: true,
          inCard: false,
        ),
        Material(
          color: context.colors.brand,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.page),
            child: Row(
              children: [
                Expanded(
                  child: AppCallButton(
                    icon: AppIcons.microphone,
                    label: 'Микрофон',
                    onTap: () {},
                  ),
                ),
                Expanded(
                  child: AppCallButton(
                    icon: AppIcons.speaker,
                    label: 'Громкая связь',
                    highlighted: true,
                    onTap: () {},
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _small() => AppSection(
    title: 'Мелочи',
    actionLabel: 'actionLabel',
    onAction: () {},
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        AppSteps(current: _step, total: 3),
        AppButton(
          label: 'AppSteps: дальше',
          kind: AppButtonKind.secondary,
          onPressed: () => setState(() => _step = _step % 3 + 1),
        ),
        Builder(
          builder: (context) => AppButton(
            label: 'showAppMessage',
            kind: AppButtonKind.secondary,
            onPressed: () => showAppMessage(context, 'Изменения сохранены'),
          ),
        ),
        Builder(
          builder: (context) => AppButton(
            label: 'showAppConfirm',
            kind: AppButtonKind.secondary,
            onPressed: () => showAppConfirm(
              context,
              title: 'Удалить работу?',
              text: 'Вернуть её не получится',
              confirmLabel: 'Удалить',
              cancelLabel: 'Отмена',
            ),
          ),
        ),
        Builder(
          builder: (context) => AppButton(
            label: 'showAppSheet',
            kind: AppButtonKind.secondary,
            onPressed: () => showAppSheet<void>(
              context,
              title: 'Своя цена',
              builder: (context) => AppButton(
                label: 'Готово',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ),
        const Row(
          children: [
            Expanded(
              child: AppStat(value: '4,9', label: '126 отзывов'),
            ),
            Expanded(
              child: AppStat(value: '48', label: 'работ'),
            ),
            Expanded(
              child: AppStat(value: '9 лет', label: 'опыта'),
            ),
          ],
        ),
        AppGrid(
          minItemWidth: 160,
          minColumns: 2,
          children: [
            const Stack(
              children: [
                AppImage('before', height: 108),
                Positioned(left: 12, bottom: 12, child: AppPhotoLabel('До')),
              ],
            ),
            const Stack(
              children: [
                AppImage('bathroom', height: 108),
                Positioned(
                  left: 12,
                  bottom: 12,
                  child: AppPhotoLabel('После', accent: true),
                ),
              ],
            ),
            AppPhotoButton(label: 'Фото', onTap: () {}),
            AppPhotoButton(label: 'accent', accent: true, onTap: () {}),
            // Настоящего фото в витрине нет: так выглядит то, что не открылось.
            const AppPhoto(AssetImage('нет'), label: 'Фото', height: 108),
          ],
        ),
        AppGallery(
          height: 200,
          index: 0,
          onChanged: (_) {},
          children: const [
            AppImage('bathroom', height: 200, radius: 0),
            AppImage('sink', height: 200, radius: 0),
            AppImage('shower', height: 200, radius: 0),
          ],
        ),
      ],
    ),
  );
}

/// Как выглядит обычный экран, собранный из кита.
class _ExamplePage extends StatelessWidget {
  const _ExamplePage();

  @override
  Widget build(BuildContext context) {
    return AppPage(
      title: 'AppPage',
      bottom: AppButton(
        label: 'Готово',
        onPressed: () => Navigator.of(context).pop(),
      ),
      children: const [
        AppSteps(current: 2, total: 3),
        AppSection(
          title: 'Раздел',
          child: AppTextField(label: 'Район', hint: 'Чиланзар'),
        ),
      ],
    );
  }
}

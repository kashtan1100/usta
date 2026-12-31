import 'package:flutter/material.dart';

import '../ui_kit.dart';

/// Все стили и компоненты на одном экране. Виден только разработчику,
/// поэтому тексты здесь написаны прямо в коде.
///
/// Добавили компонент в кит: добавьте его и сюда.
class GalleryScreen extends StatefulWidget {
  const GalleryScreen({super.key});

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
  DateTime _date = DateTime.utc(2027, 1, 12);
  int? _amount = 500000;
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
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => const _ExamplePage())),
      ),
      children: [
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
        _small(),
      ],
    );
  }

  Widget _colors() {
    const colors = {
      'primary': AppColors.primary,
      'primaryDark': AppColors.primaryDark,
      'primaryLight': AppColors.primaryLight,
      'accent': AppColors.accent,
      'onAccent': AppColors.onAccent,
      'ink': AppColors.ink,
      'textSecondary': AppColors.textSecondary,
      'background': AppColors.background,
      'surface': AppColors.surface,
      'danger': AppColors.danger,
      'track': AppColors.track,
      'switchOff': AppColors.switchOff,
      'headerButton': AppColors.headerButton,
      'favorite': AppColors.favorite,
      'avatarBlue': AppColors.avatarBlue,
      'avatarPlum': AppColors.avatarPlum,
    };
    return AppSection(
      title: 'AppColors',
      child: AppGrid(
        minItemWidth: 160,
        minColumns: 2,
        children: [
          for (final MapEntry(key: name, value: color) in colors.entries)
            Row(
              spacing: AppSpacing.sm,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(AppRadius.control),
                    border: Border.all(color: AppColors.track),
                  ),
                ),
                Expanded(child: Text(name, style: AppText.captionStrong)),
              ],
            ),
        ],
      ),
    );
  }

  Widget _texts() {
    const styles = {
      'display': AppText.display,
      'code': AppText.code,
      'title': AppText.title,
      'section': AppText.section,
      'stat': AppText.stat,
      'name': AppText.name,
      'button': AppText.button,
      'input': AppText.input,
      'lead': AppText.lead,
      'body': AppText.body,
      'label': AppText.label,
      'caption': AppText.caption,
      'captionStrong': AppText.captionStrong,
      'small': AppText.small,
      'tiny': AppText.tiny,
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
                  style: AppText.small,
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
                  color: icon == AppIcons.logo ? null : AppColors.primary,
                ),
                Text(
                  icon.name,
                  style: AppText.tiny,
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
      ],
    ),
  );

  Widget _chips() => AppSection(
    title: 'AppChip, AppFilterChip, AppSegmented',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        AppChipRow(
          children: [
            const AppChip(label: 'onTap: null', selected: false, onTap: null),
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
          child: Wrap(
            children: [
              AppChip(label: 'Сантехник', selected: true, onTap: () {}),
            ],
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
    title: 'AppSwitchRow, AppOptionCard, AppStarsInput',
    child: Column(
      spacing: AppSpacing.md,
      children: [
        AppSwitchRow(
          label: 'Есть фото до и после',
          value: _switch,
          onChanged: (value) => setState(() => _switch = value),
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
      title: 'AppCalendar, AppStatusLabel, AppRatingBars',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.lg,
        children: [
          AppCalendar(
            first: first,
            last: DateTime.utc(2027, 2, 20),
            isEnabled: (day) => day.weekday != DateTime.sunday,
            isSelected: (day) => day == _date,
            isMarked: (day) => day.day == 14,
            onTap: (day) => setState(() => _date = day),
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
    title: 'AppMap',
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

import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../l10n/zone_labels.dart';
import '../../models/master.dart';
import '../../models/master_form.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/account_actions.dart';
import '../../widgets/avatar_field.dart';
import '../../widgets/login_methods.dart';
import '../../widgets/master_card.dart';
import '../../widgets/point_field.dart';
import '../../widgets/reliability_card.dart';
import '../../widgets/language_chooser.dart';
import '../../widgets/staff_entry_card.dart';
import '../../widgets/support_card.dart';
import '../../widgets/theme_chooser.dart';
import '../../widgets/trade_chips.dart';
import '../account/account_screen.dart';
import '../income/income_screen.dart';
import '../master/master_screen.dart';
import '../new_work/new_work_screen.dart';
import '../rating/rating_screen.dart';
import '../schedule/schedule_screen.dart';
import '../work/work_screen.dart';
import '../zone/zone_screen.dart';

/// Кабинет мастера. Открывать, только если `session.isMasterReady`.
///
/// На телефоне и планшете всё одной колонкой, «Сохранить» внизу.
/// На компьютере слева карточка и данные, справа работы.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  /// Правки, клиенты увидят их после «Сохранить».
  late MasterForm _form = session.masterForm;
  late final _name = TextEditingController(text: _form.fullName);
  late final _districts = TextEditingController(text: _form.districts);

  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _districts.dispose();
    super.dispose();
  }

  void _set(MasterForm form) => setState(() => _form = form);

  void _open(Widget screen) {
    FocusManager.instance.primaryFocus?.unfocus();
    openScreen(context, screen);
  }

  Future<void> _save() async {
    // Ошибки уже видны под полями.
    if (!_form.isComplete || _saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _saving = true);
    String message;
    try {
      await session.saveMasterForm(_form);
      if (!mounted) return;
      message = context.t('profile.saved');
    } on ApiException catch (error) {
      if (!mounted) return;
      message = context.t.error(error);
    }
    setState(() => _saving = false);
    showAppMessage(context, message);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final master = session.ownMaster;
      // Вышли из аккаунта, пока экран ещё закрывается.
      if (session.role == null) return const Scaffold();
      // Ключ входа перестал действовать: там предложат войти снова.
      if (master == null) return const AccountScreen();
      return _page(context, master);
    },
  );

  Widget _page(BuildContext context, Master master) {
    final t = context.t;
    final isDesktop = AppLayout.of(context).isDesktop;
    final saveButton = AppButton(
      label: t('common.save'),
      loading: _saving,
      onPressed: _save,
    );

    if (!isDesktop) {
      return AppPage(
        title: t('profile.title'),
        bottom: saveButton,
        children: [
          _preview(master),
          _links(master),
          _about(),
          _works(master),
          ..._account,
        ],
      );
    }
    return AppPage(
      title: t('profile.title'),
      maxWidth: AppWidth.page,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.section,
          children: [
            SizedBox(
              width: 400,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.section,
                children: [
                  _preview(master),
                  _links(master),
                  _about(saveButton),
                  ..._account,
                ],
              ),
            ),
            Expanded(child: _works(master)),
          ],
        ),
      ],
    );
  }

  Widget _preview(Master master) {
    final isNew = master.works.isEmpty;
    return AppSection(
      title: context.t('profile.preview'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          MasterCard(
            master: master,
            // Без работ на странице мастера смотреть нечего.
            onTap: isNew ? null : () => _open(MasterScreen(master: master)),
          ),
          if (isNew)
            Text(
              context.t('profile.previewEmpty'),
              style: context.text.caption,
            ),
        ],
      ),
    );
  }

  Widget _links(Master master) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.md,
    children: [
      const ReliabilityCard(),
      _link(
        AppIcons.wallet,
        'income.title',
        context.t('income.hint'),
        const IncomeScreen(),
      ),
      _link(
        AppIcons.star,
        'rating.mine',
        context.t('rating.mineHint'),
        const RatingScreen(),
      ),
      _link(
        AppIcons.calendar,
        'schedule.title',
        context.t('schedule.hint'),
        const ScheduleScreen(),
      ),
      _link(
        AppIcons.route,
        'zone.title',
        context.t.zoneSummary(master.zone),
        const ZoneScreen(),
      ),
      const SupportCard(),
      if (session.account?.staff != null) const StaffEntryCard(),
    ],
  );

  /// Ссылка на другой экран.
  Widget _link(AppIcons icon, String title, String hint, Widget screen) =>
      AppLinkCard(
        icon: icon,
        title: context.t(title),
        hint: hint,
        onTap: () => _open(screen),
      );

  Widget _about([Widget? saveButton]) {
    final t = context.t;
    String? error(bool wrong, String key) => wrong ? t(key) : null;

    return AppSection(
      title: t('profile.about'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          const AvatarField(forMaster: true),
          AppTextField(
            label: t('field.fullName'),
            controller: _name,
            errorText: error(
              _form.fullName.trim().isEmpty,
              'profile.nameError',
            ),
            keyboardType: TextInputType.name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            onChanged: (text) => _set(_form.copyWith(fullName: text)),
          ),
          AppSelectField(
            label: t('field.trade'),
            value: [
              for (final trade in _form.trades) t(trade.labelKey),
              if (_form.otherTrade) t('common.other'),
            ].join(', '),
            errorText: error(
              _form.trades.isEmpty && !_form.otherTrade,
              'profile.tradeError',
            ),
            child: TradeChips(form: _form, onChanged: _set),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AppSpacing.md,
            children: [
              Expanded(
                child: AppTextField(
                  label: t('field.district'),
                  controller: _districts,
                  errorText: error(
                    _form.districts.trim().isEmpty,
                    'profile.districtError',
                  ),
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  onChanged: (text) => _set(_form.copyWith(districts: text)),
                ),
              ),
              Expanded(
                child: AppAmountField(
                  label: t('field.priceFrom'),
                  value: _form.priceFrom,
                  errorText: error(
                    (_form.priceFrom ?? 0) == 0,
                    'profile.priceError',
                  ),
                  onChanged: (value) =>
                      _set(_form.copyWith(priceFrom: () => value)),
                ),
              ),
            ],
          ),
          AppAmountField(
            label: t('field.hourPrice'),
            value: _form.hourPrice,
            onChanged: (value) => _set(_form.copyWith(hourPrice: () => value)),
          ),
          Text(t('masterForm.hourPriceHint'), style: context.text.caption),
          PointField(
            label: t('masterForm.point'),
            hint: t('masterForm.pointHint'),
            point: _form.point,
            onChanged: (point) => _set(_form.copyWith(point: () => point)),
          ),
          ?saveButton,
        ],
      ),
    );
  }

  /// В макете этого нет, но роль обещана на экране её выбора.
  static const _account = [
    LoginMethods(),
    LanguageChooser(),
    ThemeChooser(),
    AccountActions(),
  ];

  Widget _works(Master master) {
    // Плитка почти квадратная, как в макете: 114×112.
    Widget tile(Widget Function(double height) builder) => LayoutBuilder(
      builder: (_, constraints) => builder(constraints.maxWidth * 112 / 114),
    );

    return AppSection(
      title: context.t('profile.myWorks'),
      count: master.works.isEmpty ? null : master.worksCount,
      child: AppGrid(
        minItemWidth: 130,
        minColumns: 3,
        gap: AppSpacing.sm,
        rowGap: AppSpacing.sm,
        children: [
          tile(
            (height) => AppPhotoButton(
              label: context.t('common.add'),
              accent: true,
              height: height,
              onTap: () => _open(const NewWorkScreen()),
            ),
          ),
          for (final work in master.works)
            tile(
              (height) => Stack(
                children: [
                  AppImageButton(
                    work.image,
                    label: work.title,
                    height: height,
                    onTap: () => _open(WorkScreen(master: master, work: work)),
                  ),
                  // Скрыл сотрудник: клиенты эту работу не видят.
                  if (work.hidden)
                    Positioned(
                      left: AppSpacing.xs,
                      bottom: AppSpacing.xs,
                      child: IgnorePointer(
                        child: AppPhotoLabel(context.t('staff.hidden')),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/formats.dart';
import '../../l10n/money_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/estimate.dart';
import '../../ui_kit/ui_kit.dart';
import '../booking/estimate_card.dart';
import 'estimate_times_screen.dart';

/// Мастер составляет смету, исправляет её или дополняет. Макета нет.
/// Сумму, комиссию и время считает сервер, пока мастер заполняет.
class EstimateScreen extends StatefulWidget {
  const EstimateScreen(this.booking, {super.key});

  /// Какой запись была, когда открыли. Отправляем именно к ней: клиент мог
  /// уже согласиться, и исправленная смета стала бы вторым счётом.
  final Booking booking;

  @override
  State<EstimateScreen> createState() => _EstimateScreenState();
}

/// Положения ползунка: чем дольше работа, тем крупнее шаг.
/// До 8 часов по [step], до суток по часу, дальше по 8 часов.
List<int> estimateSteps(int step, int longest, {required bool withZero}) => [
  if (withZero) 0,
  for (
    var minutes = step;
    minutes <= longest;
    minutes += minutes < 8 * 60
        ? step
        : minutes < 24 * 60
        ? 60
        : 8 * 60
  )
    minutes,
];

class _EstimateScreenState extends State<EstimateScreen> {
  late final bool _isExtra = widget.booking.can(BookingAction.extra);
  late final EstimateLimits? _limits = widget.booking.estimates?.limits;

  /// То, что исправляем. null: начинаем с пустого.
  late final Estimate? _old = widget.booking.estimates?.open;
  late final List<int> _steps = estimateSteps(
    _limits?.stepMinutes ?? 30,
    _limits?.maxMinutes ?? 200 * 60,
    withZero: _isExtra,
  );

  late final List<TextEditingController> _works = [
    for (final work in _old?.works ?? const [''])
      TextEditingController(text: work),
  ];
  late final _note = TextEditingController(text: _old?.note);
  final _worksKey = GlobalKey();
  final _quoteKey = GlobalKey();

  late bool _isHourly =
      _old?.isHourly ?? widget.booking.estimates?.main?.isHourly ?? true;
  late int _minutes = _old?.minutes ?? (_isExtra ? 0 : 60);
  late int? _hourPrice =
      _old?.hourPrice ??
      widget.booking.estimates?.main?.hourPrice ??
      _limits?.hourPrice;
  late int? _labor = (_old?.isHourly ?? true) ? null : _old!.labor;
  late int? _materials = switch (_old?.materials) {
    null || 0 => null,
    final value => value,
  };

  /// Окна, которые мастер отметил сам. null: подбирает сервер.
  Map<DateTime, List<int>>? _times;

  EstimateQuote? _quote;
  ApiException? _quoteError;
  Timer? _timer;

  /// Номер последнего запроса: ответы могут прийти не по порядку.
  int _request = 0;
  bool _isCounting = false;
  bool _showErrors = false;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _count();
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final work in _works) {
      work.dispose();
    }
    _note.dispose();
    super.dispose();
  }

  List<String> get _filledWorks => [
    for (final work in _works)
      if (work.text.trim().isNotEmpty) work.text.trim(),
  ];

  /// Что заполнено сейчас.
  EstimateForm get _form => EstimateForm(
    isHourly: _isHourly,
    minutes: _minutes,
    hourPrice: _hourPrice,
    labor: _labor,
    materials: _materials ?? 0,
    works: _filledWorks,
    note: _note.text.trim(),
    times: _times,
  );

  /// Хватает ли заполненного, чтобы спросить сервер о сумме.
  bool get _canCount => _isExtra
      ? (_isHourly
            ? _minutes > 0 && _hourPrice != null || _materials != null
            : _labor != null || _materials != null)
      : (_isHourly ? _hourPrice : _labor) != null;

  /// Меняет форму и пересчитывает, когда человек остановится.
  void _change(VoidCallback change) {
    setState(change);
    _timer?.cancel();
    _request++;
    // Прежний расчёт уже не про эту форму: отправить по нему нельзя.
    _isCounting = _canCount;
    _timer = Timer(const Duration(milliseconds: 350), _count);
  }

  /// Просит сервер посчитать сумму и проверить время.
  Future<void> _count() async {
    final request = ++_request;
    if (!_canCount) {
      setState(() {
        _quote = null;
        _quoteError = null;
        _isCounting = false;
      });
      return;
    }
    setState(() => _isCounting = true);
    EstimateQuote? quote;
    ApiException? failure;
    try {
      quote = await bookings.quoteEstimate(widget.booking, _form);
    } on ApiException catch (error) {
      failure = error;
    }
    if (!mounted || request != _request) return;
    setState(() {
      _quote = quote;
      _quoteError = failure;
      _isCounting = false;
    });
  }

  Future<void> _pickTimes() async {
    final picked = await openScreen<WorkTimes>(
      context,
      EstimateTimesScreen(
        widget.booking,
        initial: _times ?? const {},
        minutes: _minutes,
        maxMinutes: _steps.last,
      ),
    );
    if (picked == null || !mounted) return;
    _change(() {
      _minutes = picked.minutes;
      _times = picked.days.isEmpty ? null : picked.days;
    });
  }

  Future<void> _send() async {
    if (_sending || _isCounting) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final hasWorks = _filledWorks.isNotEmpty;
    if (!hasWorks || _quote == null || !_quote!.isTimeOk) {
      setState(() => _showErrors = true);
      scrollToField(hasWorks ? _quoteKey : _worksKey);
      return;
    }
    final t = context.t;
    final navigator = Navigator.of(context);
    setState(() => _sending = true);
    String message;
    try {
      await bookings.sendEstimate(widget.booking, _form);
      message = t('estimate.sent');
    } on ApiException catch (error) {
      final canRetry = const {
        'hourPrice',
        'workPrice',
        'estimateTime',
        'timeShort',
        'timeBusy',
        'badRequest',
        ApiException.offline,
        ApiException.server,
      }.contains(error.code);
      if (!canRetry) await bookings.load();
      if (!mounted) return;
      if (canRetry) {
        setState(() => _sending = false);
        showAppMessage(context, t.error(error));
        if (error.code != ApiException.offline) unawaited(_count());
        return;
      }
      message = t.error(error);
    }
    if (!mounted) return;
    navigator.pop();
    showAppMessage(navigator.context, message);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppPage(
      title: t(
        _isExtra
            ? (_old == null ? 'estimate.addExtra' : 'estimate.editExtra')
            : (_old == null ? 'estimate.create' : 'estimate.edit'),
      ),
      gap: 24,
      bottom: AppButton(
        label: t('estimate.send'),
        loading: _sending,
        onPressed: _isCounting ? null : _send,
      ),
      children: [
        Text(
          t(_isExtra ? 'estimate.extraHint' : 'estimate.createHint'),
          style: context.text.body,
        ),
        if (_old?.answer case final answer? when answer.isNotEmpty)
          AppNotice(title: t('estimate.changeToMe'), text: answer),
        KeyedSubtree(key: _worksKey, child: _worksFields(context)),
        _price(context),
        AppTextField(
          label: t('field.comment'),
          controller: _note,
          maxLines: 3,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(500)],
        ),
        KeyedSubtree(key: _quoteKey, child: _receipt(context)),
      ],
    );
  }

  Widget _worksFields(BuildContext context) {
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        for (final (index, work) in _works.indexed)
          Row(
            key: ObjectKey(work),
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: AppSpacing.sm,
            children: [
              Expanded(
                child: AppTextField(
                  label: t('estimate.item', {'number': index + 1}),
                  controller: work,
                  errorText: _showErrors && index == 0 && _filledWorks.isEmpty
                      ? t('estimate.itemsError')
                      : null,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: [LengthLimitingTextInputFormatter(200)],
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (_works.length > 1)
                AppIconButton(
                  icon: AppIcons.close,
                  label: t('estimate.removeItem', {'number': index + 1}),
                  onPressed: () {
                    setState(() => _works.removeAt(index));
                    // Поле ещё на экране до конца кадра.
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => work.dispose(),
                    );
                  },
                ),
            ],
          ),
        if (_works.length < (_limits?.maxWorks ?? 20))
          Align(
            alignment: Alignment.centerLeft,
            child: AppLinkButton(
              label: t('estimate.addItem'),
              onTap: () => setState(() => _works.add(TextEditingController())),
            ),
          ),
      ],
    );
  }

  Widget _price(BuildContext context) {
    final t = context.t;
    // Прежнее время могло прийти с другим шагом: берём ближайшее не меньше.
    final found = _steps.indexWhere((minutes) => minutes >= _minutes);
    final position = found < 0 ? _steps.length - 1 : found;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.lg,
      children: [
        AppSegmented(
          labels: [t('estimate.byHours'), t('estimate.fixed')],
          selected: _isHourly ? 0 : 1,
          onChanged: (index) => _change(() => _isHourly = index == 0),
        ),
        AppSliderRow(
          label: t('estimate.duration'),
          value: position,
          max: _steps.length - 1,
          text: (value) => t.workMinutes(_steps[value]),
          valueText: t.workMinutes(_minutes),
          onChanged: (value) {
            if (_steps[value] == _minutes) return;
            _change(() {
              _minutes = _steps[value];
              // Окна отмечали под прежнее время.
              _times = null;
            });
          },
        ),
        if (_isHourly)
          AppAmountField(
            key: const ValueKey('hourPrice'),
            label: t('field.hourPrice'),
            value: _hourPrice,
            errorText: _quoteError?.code == 'hourPrice'
                ? t.error(_quoteError!)
                : null,
            onChanged: (value) => _change(() => _hourPrice = value),
          )
        else
          AppAmountField(
            key: const ValueKey('labor'),
            label: t('estimate.laborLabel'),
            value: _labor,
            onChanged: (value) => _change(() => _labor = value),
          ),
        AppAmountField(
          key: const ValueKey('materials'),
          label: t('estimate.materialsLabel'),
          value: _materials,
          onChanged: (value) => _change(() => _materials = value),
        ),
        Text(t('money.materialsHint'), style: context.text.caption),
      ],
    );
  }

  /// Что посчитал сервер: деньги и время.
  Widget _receipt(BuildContext context) {
    final t = context.t;
    final quote = _quote;
    final error = _quoteError;
    if (quote == null) {
      return AppCard(
        child: error == null
            ? _isCounting
                  ? AppLoading(label: t('common.loading'))
                  : Text(t('estimate.quoteHint'), style: context.text.body)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.error(error),
                    style: context.text.body.copyWith(
                      color: context.colors.danger,
                    ),
                  ),
                  if (error.code == ApiException.offline ||
                      error.code == ApiException.server)
                    AppLinkButton(label: t('common.retry'), onTap: _count),
                ],
              ),
      );
    }
    return AppCard(
      // Пока пересчитываем, прежние числа видно, но отправить их нельзя.
      child: Opacity(
        opacity: _isCounting ? 0.5 : 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.lg,
          children: [
            AppAmountRow(
              label: t('money.labor'),
              hint: t.workHint(_minutes, _isHourly ? quote.hourPrice : null),
              value: t.sum(quote.labor),
            ),
            if (quote.materials > 0)
              AppAmountRow(
                label: t('money.materials'),
                hint: t('money.noFee'),
                value: t.sum(quote.materials),
              ),
            AppAmountRow(
              label: t('estimate.clientPays'),
              value: t.sum(quote.total),
              isTotal: true,
            ),
            AppAmountRow(label: t('money.fee'), value: '−${t.sum(quote.fee)}'),
            AppAmountRow(label: t('money.payout'), value: t.sum(quote.payout)),
            if (_minutes > 0) ..._when(context, quote),
          ],
        ),
      ),
    );
  }

  List<Widget> _when(BuildContext context, EstimateQuote quote) {
    final t = context.t;
    final isBusy = !quote.isTimeOk && quote.suggested.isNotEmpty;
    return [
      if (quote.times.isNotEmpty)
        EstimateTimes([
          for (final time in quote.times) (time.starts, time.ends),
        ]),
      if (isBusy) ...[
        AppNotice(title: t('estimate.timeTaken')),
        AppButton(
          label: t('estimate.takeSuggested'),
          kind: AppButtonKind.secondary,
          onPressed: () => _change(() => _times = quote.suggested),
        ),
      ] else if (quote.missingMinutes > 0)
        AppNotice(
          title: t('estimate.missing', {
            'time': t.workMinutes(quote.missingMinutes),
          }),
        )
      else if (!quote.isTimeOk)
        AppNotice(title: t('estimate.timeTaken')),
      Wrap(
        spacing: AppSpacing.xl,
        children: [
          AppLinkButton(label: t('estimate.pickTimes'), onTap: _pickTimes),
          if (_times != null)
            AppLinkButton(
              label: t('estimate.autoTimes'),
              onTap: () => _change(() => _times = null),
            ),
        ],
      ),
    ];
  }
}

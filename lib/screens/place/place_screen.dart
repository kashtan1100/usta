import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

import '../../data/api.dart';
import '../../data/places.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/place.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/point_field.dart';
import 'point_screen.dart';

/// Новое место или правка старого. Закрывается с сохранённым местом,
/// новое сразу выбрано. Макета нет.
///
/// Новое начинается с карты. Закрыли её или она не загрузилась: адреса
/// словами достаточно.
class PlaceScreen extends StatefulWidget {
  const PlaceScreen({super.key, this.place, this.address = ''});

  /// null: новое место.
  final Place? place;

  /// С чего начать адрес нового места.
  final String address;

  @override
  State<PlaceScreen> createState() => _PlaceScreenState();
}

class _PlaceScreenState extends State<PlaceScreen> {
  late final Place? _old = widget.place;
  late final _address = TextEditingController(
    text: _old?.address ?? widget.address,
  );
  late final _details = TextEditingController(text: _old?.details);
  late final _title = TextEditingController(text: _old?.title);
  late LatLng? _point = _old?.point;

  final _addressKey = GlobalKey();

  /// Название своё, а не из готовых. null, пока не знаем переводов.
  bool? _custom;
  bool _showError = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (_old == null) {
      // После первого кадра: экран под картой должен быть готов.
      WidgetsBinding.instance.addPostFrameCallback((_) => _pickPoint());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_custom != null) return;
    // Новое место, скорее всего, дом. Если дом уже есть, то работа.
    if (_old == null) {
      _title.text = _presets.firstWhere(
        (title) => places.list.every((place) => place.title != title),
        orElse: () => '',
      );
    }
    _custom = !_presets.contains(_title.text);
  }

  List<String> get _presets => [
    context.t('place.home'),
    context.t('place.work'),
  ];

  @override
  void dispose() {
    _address.dispose();
    _details.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickPoint() async {
    if (!mounted) return;
    final point = await Navigator.of(context)
        .push(MaterialPageRoute<LatLng>(builder: (_) => const PointScreen()));
    if (point != null && mounted) setState(() => _point = point);
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_address.text.trim().isEmpty) {
      setState(() => _showError = true);
      scrollToField(_addressKey);
      return;
    }
    final place = Place(
      id: _old?.id,
      title: _title.text.trim(),
      address: _address.text.trim(),
      details: _details.text.trim(),
      point: _point,
    );
    setState(() => _saving = true);
    try {
      final saved = await (_old == null
          ? places.add(place)
          : places.update(place));
      if (!mounted) return;
      showAppMessage(context, context.t('place.saved'));
      Navigator.of(context).pop(saved);
    } on ApiException catch (error) {
      _failed(error);
    }
  }

  Future<void> _remove() async {
    final t = context.t;
    final confirmed = await showAppConfirm(
      context,
      title: t('place.removeTitle'),
      text: t('place.removeText'),
      confirmLabel: t('place.remove'),
      cancelLabel: t('common.cancel'),
    );
    if (!confirmed || !mounted || _saving) return;
    setState(() => _saving = true);
    try {
      await places.remove(_old!);
      if (!mounted) return;
      showAppMessage(context, t('place.removed'));
      Navigator.of(context).pop();
    } on ApiException catch (error) {
      _failed(error);
    }
  }

  void _failed(ApiException error) {
    if (!mounted) return;
    setState(() => _saving = false);
    showAppMessage(context, context.t.error(error));
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final custom = _custom!;
    return AppPage(
      title: t(_old == null ? 'place.new' : 'place.edit'),
      gap: 24,
      bottom: AppButton(
        label: t('common.save'),
        loading: _saving,
        onPressed: _save,
      ),
      children: [
        PointField(
          label: t('place.onMap'),
          hint: t(_point == null ? 'place.noPointHint' : 'place.pointHint'),
          point: _point,
          onChanged: (point) => setState(() => _point = point),
        ),
        AppTextField(
          key: _addressKey,
          label: t('place.address'),
          controller: _address,
          errorText: _showError && _address.text.trim().isEmpty
              ? t('order.addressError')
              : null,
          keyboardType: TextInputType.streetAddress,
          autofillHints: const [AutofillHints.fullStreetAddress],
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          inputFormatters: [LengthLimitingTextInputFormatter(150)],
          onChanged: (_) => setState(() {}),
        ),
        AppTextField(
          label: t('place.details'),
          controller: _details,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          inputFormatters: [LengthLimitingTextInputFormatter(100)],
        ),
        AppField(
          label: t('place.name'),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final title in _presets)
                AppChip(
                  label: title,
                  selected: !custom && _title.text == title,
                  onTap: () => setState(() {
                    _custom = false;
                    _title.text = title;
                  }),
                ),
              AppChip(
                label: t('common.other'),
                selected: custom,
                onTap: () => setState(() {
                  if (!custom) _title.clear();
                  _custom = true;
                }),
              ),
            ],
          ),
        ),
        if (custom)
          AppTextField(
            label: t('place.customName'),
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            inputFormatters: [LengthLimitingTextInputFormatter(40)],
          ),
        if (_old != null)
          AppButton(
            label: t('place.remove'),
            kind: AppButtonKind.secondary,
            onPressed: _saving ? null : _remove,
          ),
      ],
    );
  }
}

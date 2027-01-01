import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';
import 'photos_field.dart';
import 'term_field.dart';

/// Новая работа мастера. «Выложить» отправляет её на сервер и закрывает экран.
///
/// Фото «До», описание и остальные фото можно не заполнять. Ошибки появляются
/// после первого нажатия «Выложить» и пропадают, как только поле исправили.
class NewWorkScreen extends StatefulWidget {
  const NewWorkScreen({super.key});

  @override
  State<NewWorkScreen> createState() => _NewWorkScreenState();
}

class _NewWorkScreenState extends State<NewWorkScreen> {
  final _title = TextEditingController();
  final _newCollection = TextEditingController();
  final _done = TextEditingController();

  // Чтобы прокрутить к первой ошибке.
  final _photosKey = GlobalKey();
  final _titleKey = GlobalKey();
  final _collectionKey = GlobalKey();
  final _numbersKey = GlobalKey();

  /// Уже существующие коллекции, последняя использованная первой.
  final _collections = {for (final work in session.works) work.category};

  /// null значит «Новая».
  late String? _collection = _collections.firstOrNull;

  String? _before;
  String? _after;
  List<String> _more = const [];
  int? _price;
  int? _term;
  bool _termInHours = false;
  bool _showErrors = false;
  bool _publishing = false;

  @override
  void dispose() {
    _title.dispose();
    _newCollection.dispose();
    _done.dispose();
    super.dispose();
  }

  // Ключи текстов ошибок, null если всё в порядке.
  String? get _photoError => _after == null ? 'newWork.photoError' : null;
  String? get _titleError =>
      _title.text.trim().isEmpty ? 'newWork.titleError' : null;
  String? get _collectionError =>
      _collection == null && _newCollection.text.trim().isEmpty
      ? 'newWork.collectionError'
      : null;
  String? get _priceError => (_price ?? 0) == 0 ? 'newWork.costError' : null;
  String? get _termError => switch (_term ?? 0) {
    0 => 'newWork.termError',
    > 24 when _termInHours => 'newWork.termHoursError',
    _ => null,
  };

  /// Ошибку показываем только после попытки отправить.
  String? _shown(String? error) =>
      _showErrors && error != null ? context.t(error) : null;

  /// Название коллекции. Если «новая» уже есть, берём существующую.
  String get _category {
    final name = _newCollection.text.trim();
    return _collection ??
        _collections.firstWhere(
          (existing) => existing.toLowerCase() == name.toLowerCase(),
          orElse: () => name,
        );
  }

  Future<void> _publish() async {
    if (_publishing) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final firstError = [
      if (_photoError != null) _photosKey,
      if (_titleError != null) _titleKey,
      if (_collectionError != null) _collectionKey,
      if (_priceError != null || _termError != null) _numbersKey,
    ].firstOrNull;
    if (firstError != null) {
      setState(() => _showErrors = true);
      scrollToField(firstError);
      return;
    }

    setState(() => _publishing = true);
    try {
      await session.publishWork(_work);
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _publishing = false);
      showAppMessage(context, context.t.error(error));
      return;
    }
    if (!mounted) return;
    showAppMessage(context, context.t('newWork.published'));
    Navigator.of(context).pop();
  }

  /// Звать, только когда ошибок нет.
  Work get _work => Work(
    title: _title.text.trim(),
    category: _category,
    image: _after!,
    before: _before,
    morePhotos: _more,
    term: _termInHours ? Duration(hours: _term!) : Duration(days: _term!),
    price: _price!,
    done: [
      for (final line in _done.text.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppPage(
      title: t('newWork.title'),
      gap: 24,
      bottom: AppButton(
        label: t('newWork.publish'),
        loading: _publishing,
        onPressed: _publish,
      ),
      children: [
        PhotosField(
          key: _photosKey,
          before: _before,
          after: _after,
          more: _more,
          errorText: _shown(_photoError),
          onBefore: (photo) => setState(() => _before = photo),
          onAfter: (photo) => setState(() => _after = photo),
          onMore: (photos) => setState(() => _more = photos),
        ),
        AppTextField(
          key: _titleKey,
          label: t('field.title'),
          controller: _title,
          errorText: _shown(_titleError),
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          inputFormatters: [LengthLimitingTextInputFormatter(60)],
          onChanged: (_) => setState(() {}),
        ),
        Column(
          key: _collectionKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.sm,
          children: [
            Text(
              t('field.collection'),
              style: context.text.caption.copyWith(fontWeight: FontWeight.w500),
            ),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final collection in _collections)
                  _collectionChip(collection, collection),
                _collectionChip(t('newWork.newCollection'), null),
              ],
            ),
            if (_collection == null)
              AppTextField(
                label: t('newWork.collectionName'),
                controller: _newCollection,
                errorText: _shown(_collectionError),
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                inputFormatters: [LengthLimitingTextInputFormatter(30)],
                onChanged: (_) => setState(() {}),
              ),
          ],
        ),
        Row(
          key: _numbersKey,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.md,
          children: [
            Expanded(
              child: AppAmountField(
                label: t('field.cost'),
                value: _price,
                errorText: _shown(_priceError),
                onChanged: (value) => setState(() => _price = value),
              ),
            ),
            Expanded(
              child: TermField(
                inHours: _termInHours,
                errorText: _shown(_termError),
                onChanged: (value, inHours) => setState(() {
                  _term = value;
                  _termInHours = inHours;
                }),
              ),
            ),
          ],
        ),
        AppTextField(
          label: t('work.done'),
          controller: _done,
          hint: t('newWork.doneHint'),
          maxLines: 3,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
        ),
      ],
    );
  }

  Widget _collectionChip(String label, String? collection) => AppChip(
    label: label,
    selected: collection == _collection,
    onTap: () => setState(() => _collection = collection),
  );
}

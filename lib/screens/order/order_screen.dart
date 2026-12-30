import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/chats.dart';
import '../../l10n/translations.dart';
import '../../models/master.dart';
import '../../models/order.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_row.dart';
import '../../widgets/photo_tiles.dart';
import '../../widgets/work_row.dart';
import '../chat/chat_screen.dart';

/// Заявка мастеру. «Отправить» кладёт её в переписку с мастером и открывает
/// эту переписку. Сервера нет: мастер заявку не получает.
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

  // Чтобы прокрутить к первой ошибке.
  final _taskKey = GlobalKey();
  final _dayKey = GlobalKey();
  final _timeKey = GlobalKey();
  final _addressKey = GlobalKey();

  List<String> _photos = const [];
  OrderDay? _day;
  OrderTime? _pickedTime;
  bool _showErrors = false;

  @override
  void dispose() {
    _task.dispose();
    _address.dispose();
    super.dispose();
  }

  /// Выбранное время. null, если оно сегодня уже прошло.
  OrderTime? get _time {
    final time = _pickedTime;
    return time != null && time.isFree(_day, DateTime.now()) ? time : null;
  }

  // Ключи текстов ошибок, null если всё в порядке.
  String? get _taskError =>
      _task.text.trim().isEmpty ? 'order.whatError' : null;
  String? get _dayError => _day == null ? 'order.whenError' : null;
  String? get _timeError =>
      _time == null && (_day?.needsTime ?? true) ? 'order.timeError' : null;
  String? get _addressError =>
      _address.text.trim().isEmpty ? 'order.addressError' : null;

  String? _shown(String? error) =>
      _showErrors && error != null ? context.t(error) : null;

  void _send() {
    FocusManager.instance.primaryFocus?.unfocus();
    final firstError = [
      if (_taskError != null) _taskKey,
      if (_dayError != null) _dayKey,
      if (_timeError != null) _timeKey,
      if (_addressError != null) _addressKey,
    ].firstOrNull;
    if (firstError != null) {
      setState(() => _showErrors = true);
      scrollToField(firstError);
      return;
    }

    chats.sendOrder(
      Order(
        master: widget.master,
        work: widget.work,
        task: _task.text.trim(),
        photos: _photos,
        day: _day!,
        time: _time,
        address: _address.text.trim(),
        created: DateTime.now(),
      ),
    );
    // Не push: «Назад» из переписки не должен вести к отправленной форме.
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => ChatScreen(master: widget.master),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final now = DateTime.now();
    final work = widget.work;
    return AppPage(
      title: t('order.title'),
      gap: 24,
      bottom: AppButton(label: t('order.submit'), onPressed: _send),
      children: [
        MasterRow(widget.master),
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
        AppField(
          key: _dayKey,
          label: t('order.when'),
          errorText: _shown(_dayError),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final day in OrderDay.values)
                AppChip(
                  label: t(day.labelKey),
                  selected: day == _day,
                  // Поздно вечером на сегодня времени уже нет.
                  onTap: OrderTime.values.any((time) => time.isFree(day, now))
                      ? () => setState(() => _day = day)
                      : null,
                ),
            ],
          ),
        ),
        AppField(
          key: _timeKey,
          label: t('order.time'),
          errorText: _shown(_timeError),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final time in OrderTime.values)
                AppChip(
                  label: time.label,
                  selected: time == _time,
                  onTap: time.isFree(_day, now)
                      ? () => setState(() => _pickedTime = time)
                      : null,
                ),
            ],
          ),
        ),
        AppTextField(
          key: _addressKey,
          label: t('field.address'),
          controller: _address,
          errorText: _shown(_addressError),
          keyboardType: TextInputType.streetAddress,
          autofillHints: const [AutofillHints.fullStreetAddress],
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          inputFormatters: [LengthLimitingTextInputFormatter(150)],
          onChanged: (_) => setState(() {}),
        ),
      ],
    );
  }
}

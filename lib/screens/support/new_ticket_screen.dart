import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/api.dart';
import '../../data/conversation.dart';
import '../../data/session.dart';
import '../../data/support.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/support_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/support.dart';
import '../../models/user_role.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/device_photo.dart';
import '../../widgets/live_data.dart';
import 'support_screen.dart';
import 'ticket_screen.dart';

/// Новое обращение: тема, что случилось и фото. Макета нет.
class NewTicketScreen extends StatefulWidget {
  const NewTicketScreen({super.key, this.topic, this.toMe, this.booking});

  /// Уже выбранная тема, если пишут с экрана записи или дохода.
  final SupportTopic? topic;

  /// Пишет мастер. null: по роли.
  final bool? toMe;
  final Booking? booking;

  @override
  State<NewTicketScreen> createState() => _NewTicketScreenState();
}

class _NewTicketScreenState extends State<NewTicketScreen> {
  /// Столько же пускает сервер.
  static const _maxPhotos = 5;
  static const _maxText = 4000;

  final _text = TextEditingController();
  final _textField = GlobalKey();
  final _photos = <TicketPhoto>[];
  late SupportTopic _topic = widget.topic ?? SupportTopic.other;

  /// Повтор после обрыва идёт с тем же номером, и второго обращения не будет.
  /// Поправили текст: это уже другое.
  String _key = Conversations.newKey();
  bool _sending = false;
  bool _showError = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _edit(VoidCallback change) => setState(() {
    change();
    _key = Conversations.newKey();
  });

  Future<void> _addPhoto() async {
    final bytes = await chooseDevicePhoto(context);
    if (bytes == null || !mounted) return;
    _edit(() => _photos.add(TicketPhoto(bytes)));
  }

  Future<void> _send() async {
    if (_sending) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final text = _text.text.trim();
    if (text.isEmpty) {
      setState(() => _showError = true);
      scrollToField(_textField);
      return;
    }
    setState(() => _sending = true);
    final Ticket ticket;
    try {
      ticket = await support.create(
        key: _key,
        toMe: widget.toMe ?? session.role == UserRole.master,
        topic: _topic,
        bookingId: widget.booking?.id,
        text: text,
        photos: _photos,
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() => _sending = false);
      showAppMessage(context, context.t.error(error));
      return;
    }
    if (!mounted) return;
    showAppMessage(context, context.t('support.sent'));
    _replace(ticket);
  }

  /// Вместо формы: «Назад» ведёт туда, откуда писали.
  void _replace(Ticket ticket) => Navigator.of(context).pushReplacement(
    MaterialPageRoute<void>(builder: (_) => TicketScreen(ticket)),
  );

  @override
  Widget build(BuildContext context) => LiveData(
    every: const Duration(seconds: 10),
    load: support.load,
    child: ListenableBuilder(
      listenable: Listenable.merge([support, session]),
      builder: (context, _) {
        final t = context.t;
        final isSignedIn = session.isSignedIn;
        return AppPage(
          title: t('support.new'),
          gap: AppSpacing.xl,
          bottom: isSignedIn
              ? AppButton(
                  label: t('chat.send'),
                  loading: _sending,
                  onPressed: _send,
                )
              : null,
          children: isSignedIn ? _form(t) : const [SupportGuest()],
        );
      },
    ),
  );

  List<Widget> _form(Translations t) {
    final booking = widget.booking;
    final existing = booking == null ? null : support.about(booking.id);
    return [
      if (existing != null)
        AppSection(
          title: t('support.exists'),
          child: TicketCard(existing, onTap: () => _replace(existing)),
        ),
      if (booking != null)
        AppCard(
          child: AppListRow(
            leading: AppIcon(
              AppIcons.calendar,
              color: context.colors.textSecondary,
            ),
            title: t('booking.title'),
            subtitle: t.bookingLine(booking.task, booking.starts),
          ),
        ),
      AppField(
        label: t('support.topicTitle'),
        child: Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final topic in SupportTopic.values)
              AppChip(
                label: t(topic.labelKey),
                selected: topic == _topic,
                onTap: () => _edit(() => _topic = topic),
              ),
          ],
        ),
      ),
      AppTextField(
        key: _textField,
        label: t('support.text'),
        controller: _text,
        errorText: _showError ? t('support.textError') : null,
        maxLines: 6,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        inputFormatters: [LengthLimitingTextInputFormatter(_maxText)],
        onChanged: (_) => _edit(() => _showError = false),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          AppGrid(
            minItemWidth: 110,
            minColumns: 3,
            gap: AppSpacing.sm,
            rowGap: AppSpacing.sm,
            children: [
              for (final photo in _photos) _photo(t, photo),
              if (_photos.length < _maxPhotos)
                AppPhotoButton(label: t('common.photo'), onTap: _addPhoto),
            ],
          ),
          Text(t('support.photosHint'), style: context.text.caption),
        ],
      ),
    ];
  }

  Widget _photo(Translations t, TicketPhoto photo) => Stack(
    children: [
      AppPhoto(smallPhoto(photo.bytes), label: t('common.photo'), height: 108),
      Positioned(
        right: AppSpacing.sm,
        top: AppSpacing.sm,
        child: AppIconButton(
          icon: AppIcons.close,
          label: t('newWork.removePhoto'),
          onPressed: () => _edit(() => _photos.remove(photo)),
        ),
      ),
    ],
  );
}

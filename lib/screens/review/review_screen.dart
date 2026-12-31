import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/api.dart';
import '../../data/bookings.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/booking.dart';
import '../../models/master.dart';
import '../../models/review.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_row.dart';
import '../../widgets/photo_tiles.dart';
import '../../widgets/work_row.dart';
import '../master/master_screen.dart';

/// Отзыв о работе по записи. Открывать, если запись разрешает
/// `BookingAction.review`: остальное сервер всё равно не примет.
/// После отправки открывает страницу мастера, рейтинг там уже новый.
///
/// Обязательна только оценка.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key, required this.master, required this.booking});

  final Master master;
  final Booking booking;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final _comment = TextEditingController();
  final _starsKey = GlobalKey();

  int _stars = 0;
  final _tags = <ReviewTag>{};
  List<String> _photos = const [];
  bool _showErrors = false;
  bool _sending = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  void _toggle(ReviewTag tag) => setState(() {
    if (!_tags.remove(tag)) _tags.add(tag);
  });

  Future<void> _send() async {
    if (_sending) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_stars == 0) {
      setState(() => _showErrors = true);
      scrollToField(_starsKey);
      return;
    }

    setState(() => _sending = true);
    try {
      await bookings.review(
        widget.booking,
        Review(
          author: null,
          stars: _stars,
          text: _comment.text.trim(),
          tags: [
            for (final tag in ReviewTag.values)
              if (_tags.contains(tag)) tag,
          ],
          photos: _photos,
        ),
      );
    } on ApiException catch (error) {
      if (!mounted) return;
      // Всё, что написали, остаётся: можно отправить ещё раз.
      setState(() => _sending = false);
      showAppMessage(context, context.t.error(error));
      return;
    }
    if (!mounted) return;
    showAppMessage(context, context.t('review.sent'));
    unawaited(
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => MasterScreen(master: widget.master),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final work = widget.booking.work;
    return AppPage(
      title: t('review.title'),
      bottom: AppButton(
        label: t('review.submit'),
        loading: _sending,
        onPressed: _send,
      ),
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
        Column(
          key: _starsKey,
          spacing: AppSpacing.lg,
          children: [
            Semantics(
              header: true,
              child: Text(
                t('review.question'),
                textAlign: TextAlign.center,
                style: context.text.section,
              ),
            ),
            AppStarsInput(
              value: _stars,
              onChanged: (stars) => setState(() => _stars = stars),
            ),
            if (_showErrors && _stars == 0)
              AppErrorText(t('review.starsError'), textAlign: TextAlign.center),
          ],
        ),
        AppField(
          label: t('review.liked'),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              for (final tag in ReviewTag.values)
                AppChip(
                  label: t(tag.labelKey),
                  selected: _tags.contains(tag),
                  onTap: () => _toggle(tag),
                ),
            ],
          ),
        ),
        AppTextField(
          label: t('field.comment'),
          controller: _comment,
          maxLines: 3,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          inputFormatters: [LengthLimitingTextInputFormatter(1000)],
        ),
        AppField(
          label: t('review.resultPhoto'),
          child: PhotoTiles(
            photos: _photos,
            onChanged: (photos) => setState(() => _photos = photos),
          ),
        ),
      ],
    );
  }
}

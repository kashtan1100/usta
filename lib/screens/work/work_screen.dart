import 'dart:math';

import 'package:flutter/material.dart';

import '../../data/session.dart';
import '../../l10n/formats.dart';
import '../../l10n/master_labels.dart';
import '../../l10n/translations.dart';
import '../../models/master.dart';
import '../../models/work.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_avatar.dart';
import '../../widgets/cover_scroll_view.dart';
import '../../widgets/photo_cover.dart';
import '../../widgets/work_card.dart';
import '../master/master_screen.dart';
import '../order/order_screen.dart';
import 'work_photos.dart';

/// Страница одной работы.
///
/// На телефоне и планшете всё одной колонкой, кнопка внизу. На компьютере
/// слева фото и что сделано, справа цена, кнопка и мастер.
class WorkScreen extends StatefulWidget {
  const WorkScreen({super.key, required this.master, required this.work});

  final Master master;
  final Work work;

  @override
  State<WorkScreen> createState() => _WorkScreenState();
}

class _WorkScreenState extends State<WorkScreen> {
  Master get master => widget.master;
  Work get work => widget.work;

  /// С ключом фото остаётся тем же, даже если окно стало шире и раскладка
  /// сменилась.
  final _gallery = GlobalKey();
  int _photo = 0;

  Widget _photos(double height) => WorkPhotos(
    key: _gallery,
    work: work,
    height: height,
    index: _photo,
    onChanged: (index) => setState(() => _photo = index),
  );

  /// Нажали на маленькое фото: показываем его вверху крупно.
  void _show(int index) {
    setState(() => _photo = index);
    Scrollable.ensureVisible(
      _gallery.currentContext!,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = AppLayout.of(context).isDesktop;
    final wantButton = AppButton(
      label: context.t('work.wantSame'),
      onPressed: session.isOwn(master)
          ? null
          : () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => OrderScreen(master: master, work: work),
              ),
            ),
    );

    return AnnotatedRegion(
      value: AppSystemBars.of(context),
      child: Scaffold(
        body: isDesktop
            ? SingleChildScrollView(child: _desktop(context, wantButton))
            : _phone(context),
        bottomNavigationBar: isDesktop ? null : AppBottomBar(child: wantButton),
      ),
    );
  }

  Widget _phone(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    // Пропорции фото из макета, но не больше 45% высоты экрана.
    final photoHeight = min(
      screen.width * 360 / 390,
      max(200.0, screen.height * 0.45),
    );
    return CoverScrollView(
      coverHeight: photoHeight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PhotoCover(
            master: master,
            buttonsTop: MediaQuery.paddingOf(context).top + AppSpacing.sm,
            child: _photos(photoHeight),
          ),
          ColoredBox(
            color: context.colors.surface,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: AppContent(child: _WorkSummary(work: work)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: AppContent(
              child: Column(
                spacing: AppSpacing.section,
                children: [
                  if (work.done.isNotEmpty) _DoneSection(work: work),
                  if (work.morePhotos.isNotEmpty)
                    _PhotosSection(work: work, onTap: _show),
                  _AuthorSection(master: master),
                  _MoreSection(master: master, work: work),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _desktop(BuildContext context, Widget wantButton) {
    final photoHeight = (MediaQuery.sizeOf(context).height * 0.6).clamp(
      260.0,
      520.0,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: AppContent(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 24,
          children: [
            Expanded(
              child: Column(
                spacing: AppSpacing.section,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.card),
                    child: PhotoCover(
                      master: master,
                      buttonsTop: AppSpacing.page,
                      child: _photos(photoHeight),
                    ),
                  ),
                  if (work.done.isNotEmpty) _DoneSection(work: work),
                  if (work.morePhotos.isNotEmpty)
                    _PhotosSection(work: work, onTap: _show),
                  _MoreSection(master: master, work: work),
                ],
              ),
            ),
            SizedBox(
              width: 360,
              child: Column(
                spacing: AppSpacing.section,
                children: [
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.xl),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: AppSpacing.xl,
                      children: [
                        _WorkSummary(work: work),
                        wantButton,
                      ],
                    ),
                  ),
                  _AuthorSection(master: master),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Название, место, цена и срок.
class _WorkSummary extends StatelessWidget {
  const _WorkSummary({required this.work});

  final Work work;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final place = work.place;
    final stats = [
      AppStat(
        value: t('common.price', {'price': t.amount(work.price)}),
        label: t('work.withMaterials'),
      ),
      AppStat(value: t.term(work.term), label: t('work.duration')),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(work.title, style: context.text.title),
        ),
        if (place != null) ...[
          const SizedBox(height: AppSpacing.xxs),
          Text(
            place,
            style: context.text.body.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.page),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.sm,
          children: [for (final stat in stats) Expanded(child: stat)],
        ),
      ],
    );
  }
}

class _DoneSection extends StatelessWidget {
  const _DoneSection({required this.work});

  final Work work;

  @override
  Widget build(BuildContext context) {
    return AppSection(
      title: context.t('work.done'),
      child: Column(
        spacing: AppSpacing.lg,
        children: [
          for (final item in work.done)
            Row(
              spacing: AppSpacing.md,
              children: [
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: context.colors.primarySoft,
                    borderRadius: BorderRadius.circular(AppRadius.small),
                  ),
                  child: AppIcon(
                    AppIcons.check,
                    size: 16,
                    color: context.colors.onPrimarySoft,
                  ),
                ),
                Expanded(child: Text(item, style: context.text.body)),
              ],
            ),
        ],
      ),
    );
  }
}

/// Фото, которые не попали в пару «До» и «После». Нажатие открывает фото вверху.
class _PhotosSection extends StatelessWidget {
  const _PhotosSection({required this.work, required this.onTap});

  final Work work;

  /// Номер для [WorkPhotos].
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return AppSection(
      title: context.t('common.photo'),
      child: AppGrid(
        minItemWidth: 160,
        minColumns: 2,
        children: [
          for (final (index, photo) in work.morePhotos.indexed)
            AppImageButton(
              photo,
              label: context.t('common.photoOf', {
                'number': index + 2,
                'count': work.morePhotos.length + 1,
              }),
              height: 172,
              onTap: () => onTap(index + 1),
            ),
        ],
      ),
    );
  }
}

class _AuthorSection extends StatelessWidget {
  const _AuthorSection({required this.master});

  final Master master;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final works = t('common.works', {'count': master.worksCount});
    return AppSection(
      title: t('work.author'),
      child: AppCard(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => MasterScreen(master: master)),
        ),
        child: AppListRow(
          leading: MasterAvatar(master),
          title: master.name,
          subtitle: [...t.masterTrades(master), works].join(', '),
          trailing: AppIcon(
            AppIcons.next,
            size: 20,
            color: context.colors.textSecondary,
          ),
        ),
      ),
    );
  }
}

/// Другие работы из той же коллекции. Если их нет, раздел не показывается.
class _MoreSection extends StatelessWidget {
  const _MoreSection({required this.master, required this.work});

  final Master master;
  final Work work;

  @override
  Widget build(BuildContext context) {
    final others = master.works.where(
      (other) =>
          // Из чата и записи та же работа приходит отдельным объектом.
          other != work &&
          (other.id == null || other.id != work.id) &&
          other.category == work.category,
    );
    if (others.isEmpty) return const SizedBox.shrink();

    return AppSection(
      title: context.t('work.moreFrom', {'collection': work.category}),
      child: AppGrid(
        minItemWidth: 160,
        minColumns: 2,
        rowGap: AppSpacing.xl,
        children: [
          for (final other in others)
            WorkCard(
              work: other,
              photoHeight: 130,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => WorkScreen(master: master, work: other),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

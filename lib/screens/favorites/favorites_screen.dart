import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/catalog.dart';
import '../../data/favorites.dart';
import '../../data/session.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/master_card.dart';
import '../login/phone_screen.dart';
import '../master/master_screen.dart';

/// Раздел «Избранное». Показывается внутри главной. Макета нет.
class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key, required this.onFindMaster});

  final VoidCallback onFindMaster;

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  @override
  void initState() {
    super.initState();
    favorites.addListener(_loadMissing);
    // Не сразу: пока экран строится, сообщать об изменениях нельзя.
    scheduleMicrotask(_loadMissing);
  }

  @override
  void dispose() {
    favorites.removeListener(_loadMissing);
    super.dispose();
  }

  /// Мастер убрал все работы: в каталоге его нет, а в избранном он остался.
  void _loadMissing() {
    if (catalog.masters == null) return;
    for (final id in favorites.ids ?? const <int>[]) {
      catalog.ensure(id);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([favorites, catalog, session]),
    builder: (context, _) => SingleChildScrollView(
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top + AppSpacing.page,
        bottom: 24,
      ),
      child: AppContent(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.xl,
          children: [
            Semantics(
              header: true,
              child: Text(
                context.t('nav.favorites'),
                style: context.text.display,
              ),
            ),
            _content(),
          ],
        ),
      ),
    ),
  );

  Widget _content() {
    final t = context.t;
    if (!session.isSignedIn) {
      return AppEmpty(
        icon: AppIcons.heart,
        title: t('favorites.guest'),
        hint: t('favorites.guestHint'),
        action: AppButton(
          label: t('login.submit'),
          onPressed: () => requireSignIn(context),
        ),
      );
    }
    final ids = favorites.ids;
    final error = favorites.error ?? catalog.error;
    if (ids == null || catalog.masters == null) {
      if (error == null) return AppLoading(label: t('common.loading'));
      return AppEmpty(
        icon: AppIcons.offline,
        title: t.error(error),
        hint: t('error.retryHint'),
        action: AppButton(
          label: t('common.retry'),
          onPressed: () {
            favorites.load();
            catalog.load();
          },
        ),
      );
    }
    if (ids.isEmpty) {
      return AppEmpty(
        icon: AppIcons.heart,
        title: t('favorites.empty'),
        hint: t('favorites.emptyHint'),
        action: AppButton(
          label: t('chats.findMaster'),
          onPressed: widget.onFindMaster,
        ),
      );
    }
    return AppGrid(
      minItemWidth: 330,
      gap: AppSpacing.lg,
      rowGap: AppSpacing.lg,
      children: [
        for (final master in ids.map(catalog.byId).nonNulls)
          MasterCard(
            key: ValueKey(master.id),
            master: master,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => MasterScreen(master: master),
              ),
            ),
          ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/favorites.dart';
import '../data/session.dart';
import '../l10n/error_labels.dart';
import '../l10n/translations.dart';
import '../models/master.dart';
import '../screens/login/phone_screen.dart';
import '../ui_kit/ui_kit.dart';

/// Сердечко: мастер в избранном или нет. Кто не вошёл, входит, и мастер
/// сразу добавляется. На своей карточке его нет.
class FavoriteButton extends StatelessWidget {
  const FavoriteButton(this.master, {super.key});

  final Master master;

  Future<void> _toggle(BuildContext context) async {
    final t = context.t;
    final add = !favorites.contains(master.id);
    // Карточка может исчезнуть из списка раньше, чем ответит сервер.
    final screen = Navigator.of(context).context;
    if (!session.isSignedIn) {
      if (!await requireSignIn(context) || session.isOwn(master)) return;
    }
    try {
      await favorites.set(master.id, add: add);
    } on ApiException catch (error) {
      if (screen.mounted) showAppMessage(screen, t.error(error));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([favorites, session]),
    builder: (context, _) {
      if (session.isOwn(master)) return const SizedBox.shrink();
      final added = favorites.contains(master.id);
      return AppIconButton(
        icon: added ? AppIcons.heartFilled : AppIcons.heart,
        color: added ? context.colors.favorite : null,
        label: context.t(
          added ? 'master.removeFavorite' : 'master.addFavorite',
        ),
        onPressed: () => _toggle(context),
      );
    },
  );
}

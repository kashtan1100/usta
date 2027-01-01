import 'package:flutter/material.dart';

import '../data/session.dart';
import '../l10n/translations.dart';
import '../screens/role/role_screen.dart';
import '../ui_kit/ui_kit.dart';

/// «Сменить роль» и «Выйти», одинаковые у клиента и у мастера.
class AccountActions extends StatelessWidget {
  const AccountActions({super.key, this.canChangeRole = true});

  /// false: доступ закрыт, и роль менять незачем.
  final bool canChangeRole;

  Future<void> _signOut(BuildContext context) async {
    final t = context.t;
    final confirmed = await showAppConfirm(
      context,
      title: t('profile.signOutTitle'),
      text: t('profile.signOutText'),
      confirmLabel: t('profile.signOut'),
      cancelLabel: t('common.cancel'),
    );
    if (!confirmed || !context.mounted) return;
    showAppMessage(context, t('profile.signedOut'));
    Navigator.of(context).popUntil((route) => route.isFirst);
    await session.signOut();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    // Экран с этими кнопками открыт и тогда, когда на нём входят.
    listenable: session,
    builder: (context, _) => _buttons(context),
  );

  Widget _buttons(BuildContext context) => Row(
    spacing: AppSpacing.md,
    children: [
      if (canChangeRole)
        Expanded(
          child: AppButton(
            label: context.t('profile.changeRole'),
            kind: AppButtonKind.secondary,
            onPressed: () {
              FocusManager.instance.primaryFocus?.unfocus();
              openScreen(context, const RoleScreen());
            },
          ),
        ),
      if (session.isSignedIn)
        Expanded(
          child: AppButton(
            label: context.t('profile.signOut'),
            kind: AppButtonKind.secondary,
            onPressed: () => _signOut(context),
          ),
        ),
    ],
  );
}

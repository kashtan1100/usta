import 'package:flutter/material.dart';

import '../l10n/translations.dart';
import '../screens/staff/staff_screen.dart';
import '../ui_kit/ui_kit.dart';

/// Вход в панель админа из профиля. Показывать, только если
/// `session.account.staff` не null. Права всё равно проверяет сервер.
class StaffEntryCard extends StatelessWidget {
  const StaffEntryCard({super.key});

  @override
  Widget build(BuildContext context) => AppLinkCard(
    icon: AppIcons.shield,
    title: context.t('staff.title'),
    hint: context.t('staff.entryHint'),
    onTap: () => openScreen(context, const StaffHomeScreen()),
  );
}

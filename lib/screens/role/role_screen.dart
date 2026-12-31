import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/language.dart';
import '../../data/session.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/user_role.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/welcome_page.dart';
import '../login/phone_screen.dart';
import '../master_form/master_form_screen.dart';
import '../profile/profile_screen.dart';

/// Выбор роли: с него начинается приложение, сюда же приходят её сменить.
/// Клиент попадает на главную без входа, мастер идёт на вход и анкету.
class RoleScreen extends StatefulWidget {
  const RoleScreen({super.key});

  @override
  State<RoleScreen> createState() => _RoleScreenState();
}

class _RoleScreenState extends State<RoleScreen> {
  // «Я мастер» выбран сразу, как в макете.
  UserRole _role = session.role ?? UserRole.master;

  bool _saving = false;

  Future<void> _continue() async {
    if (_saving) return;
    // Экран может закрыться раньше, чем закончится вход: главная встаёт
    // на его место, как только роль известна.
    final navigator = Navigator.of(context);
    // Передумали менять роль: возвращаемся в тот же профиль.
    if (_role == session.role && navigator.canPop()) {
      navigator.pop();
      return;
    }

    if (_role == UserRole.master && !session.isSignedIn) {
      if (!await requireSignIn(context, role: UserRole.master)) return;
    } else {
      setState(() => _saving = true);
      try {
        await session.setRole(_role);
      } on ApiException catch (error) {
        if (!mounted) return;
        setState(() => _saving = false);
        showAppMessage(context, context.t.error(error));
        return;
      }
    }

    if (_role == UserRole.client) {
      navigator.popUntil((route) => route.isFirst);
      return;
    }
    await navigator.pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => session.isMasterReady
            ? const ProfileScreen()
            : const MasterFormScreen(),
      ),
      (route) => route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final navigator = Navigator.of(context);
    // Пришли из профиля: возвращаемся туда. Иначе это начало приложения,
    // и перед ролью был язык.
    final fromProfile = navigator.canPop();
    return PopScope(
      canPop: fromProfile,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_saving) language.ask();
      },
      child: WelcomePage(
        title: t('role.title'),
        hint: t('role.hint'),
        onBack: navigator.maybePop,
        button: AppButton(
          label: t('common.continue'),
          loading: _saving,
          onPressed: _continue,
        ),
        options: [
          AppOptionCard(
            icon: AppIcons.profile,
            title: t('role.client'),
            subtitle: t('role.clientHint'),
            selected: _role == UserRole.client,
            onTap: () => setState(() => _role = UserRole.client),
          ),
          AppOptionCard(
            icon: AppIcons.repair,
            accent: true,
            title: t('role.master'),
            subtitle: t('role.masterHint'),
            selected: _role == UserRole.master,
            onTap: () => setState(() => _role = UserRole.master),
          ),
        ],
      ),
    );
  }
}

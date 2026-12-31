import 'dart:math';

import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/user_role.dart';
import '../../ui_kit/ui_kit.dart';
import '../login/phone_screen.dart';
import '../master_form/master_form_screen.dart';
import '../profile/profile_screen.dart';

/// Выбор роли: с него начинается приложение, сюда же приходят её сменить.
/// Клиент попадает на главную без входа, мастер идёт на вход и анкету.
///
/// На телефоне и планшете обложка сверху, на компьютере слева.
class RoleScreen extends StatefulWidget {
  const RoleScreen({super.key});

  @override
  State<RoleScreen> createState() => _RoleScreenState();
}

class _RoleScreenState extends State<RoleScreen> {
  static const _cover = 'bathroom_cover';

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
    final isDesktop = AppLayout.of(context).isDesktop;
    final button = AppButton(
      label: context.t('common.continue'),
      loading: _saving,
      onPressed: _continue,
    );

    return AnnotatedRegion(
      value: AppSystemBars.of(context),
      child: Scaffold(
        body: isDesktop ? _desktop(button) : _phone(),
        bottomNavigationBar: isDesktop ? null : AppBottomBar(child: button),
      ),
    );
  }

  Widget _phone() {
    // 300 как в макете, на низком экране меньше.
    final coverHeight = min(300.0, MediaQuery.sizeOf(context).height * 0.36);
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              AnnotatedRegion(
                value: AppSystemBars.photo(context),
                child: AppImage(_cover, height: coverHeight, radius: 0),
              ),
              if (Navigator.of(context).canPop()) _backButton(),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.section, bottom: 24),
            child: AppContent(maxWidth: AppWidth.form, child: _choice()),
          ),
        ],
      ),
    );
  }

  Widget _desktop(Widget button) => Stack(
    children: [
      Center(
        child: SingleChildScrollView(
          // Сверху и снизу место под кнопку «Назад».
          padding: const EdgeInsets.symmetric(vertical: 72),
          child: AppContent(
            child: Row(
              spacing: AppSpacing.section,
              children: [
                const Expanded(
                  child: AppImage(_cover, height: 400, radius: AppRadius.card),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppSpacing.section,
                    children: [_choice(), button],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      if (Navigator.of(context).canPop()) _backButton(),
    ],
  );

  /// В макете её нет, но на iPhone и на компьютере иначе не вернуться.
  Widget _backButton() => Positioned(
    left: 0,
    right: 0,
    top: MediaQuery.paddingOf(context).top + AppSpacing.sm,
    child: const AppContent(
      child: Align(alignment: Alignment.centerLeft, child: AppBackButton()),
    ),
  );

  Widget _choice() {
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(t('role.title'), style: context.text.display),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(t('role.hint'), style: context.text.lead),
        const SizedBox(height: AppSpacing.xl),
        AppOptionCard(
          icon: AppIcons.profile,
          title: t('role.client'),
          subtitle: t('role.clientHint'),
          selected: _role == UserRole.client,
          onTap: () => setState(() => _role = UserRole.client),
        ),
        const SizedBox(height: AppSpacing.md),
        AppOptionCard(
          icon: AppIcons.repair,
          accent: true,
          title: t('role.master'),
          subtitle: t('role.masterHint'),
          selected: _role == UserRole.master,
          onTap: () => setState(() => _role = UserRole.master),
        ),
      ],
    );
  }
}

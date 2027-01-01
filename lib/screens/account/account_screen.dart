import 'package:flutter/material.dart';

import '../../data/api.dart';
import '../../data/session.dart';
import '../../l10n/error_labels.dart';
import '../../l10n/translations.dart';
import '../../models/account.dart';
import '../../models/user_role.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/account_actions.dart';
import '../../widgets/avatar_field.dart';
import '../../widgets/login_methods.dart';
import '../../widgets/language_chooser.dart';
import '../../widgets/staff_entry_card.dart';
import '../../widgets/support_card.dart';
import '../../widgets/theme_chooser.dart';
import '../login/phone_screen.dart';
import '../master_form/master_form_screen.dart';
import '../profile/profile_screen.dart';

/// Профиль клиента: имя, способы входа, смена роли, выход. Макета нет.
///
/// Здесь же мастер, который ещё не вошёл или не заполнил анкету.
/// У мастера с анкетой свой кабинет, [ProfileScreen].
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _name = TextEditingController(text: session.account?.name);
  bool _saving = false;
  bool _showError = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    if (!await requireSignIn(context) || !mounted) return;
    if (session.isMasterReady) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const ProfileScreen()),
      );
      return;
    }
    setState(() => _name.text = session.account?.name ?? '');
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      setState(() => _showError = true);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _saving = true);
    String message;
    try {
      await session.setName(_name.text.trim());
      if (!mounted) return;
      message = context.t('profile.saved');
    } on ApiException catch (error) {
      if (!mounted) return;
      message = context.t.error(error);
    }
    setState(() => _saving = false);
    showAppMessage(context, message);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final account = session.account;
      // Вышли из аккаунта, пока экран ещё закрывается.
      if (session.role == null) return const Scaffold();
      return account == null ? _guest(context.t) : _page(context.t, account);
    },
  );

  Widget _guest(Translations t) => AppPage(
    title: t('profile.title'),
    bottom: AppButton(
      label: t(session.isWaiting ? 'common.retry' : 'login.submit'),
      onPressed: _signIn,
    ),
    children: [
      AppEmpty(
        icon: AppIcons.profile,
        title: t(session.isWaiting ? 'account.waiting' : 'account.guest'),
        hint: t(
          session.isWaiting ? 'account.waitingHint' : 'account.guestHint',
        ),
      ),
      const LanguageChooser(),
      const ThemeChooser(),
      const AccountActions(),
    ],
  );

  Widget _page(Translations t, Account account) {
    // Имя мастера спросит анкета.
    final isMaster = account.role == UserRole.master;
    return AppPage(
      title: t('profile.title'),
      bottom: isMaster
          ? AppButton(
              label: t('masterForm.title'),
              onPressed: () => openScreen(context, const MasterFormScreen()),
            )
          : AppButton(
              label: t('common.save'),
              loading: _saving,
              onPressed: _save,
            ),
      children: [
        if (isMaster)
          Text(t('account.masterHint'), style: context.text.lead)
        else ...[
          const AvatarField(forMaster: false),
          AppTextField(
            label: t('account.name'),
            controller: _name,
            errorText: _showError ? t('profile.nameError') : null,
            keyboardType: TextInputType.name,
            autofillHints: const [AutofillHints.name],
            textCapitalization: TextCapitalization.words,
            onChanged: (_) => setState(() => _showError = false),
          ),
        ],
        const SupportCard(),
        if (session.account?.staff != null) const StaffEntryCard(),
        const LoginMethods(),
        const LanguageChooser(),
        const ThemeChooser(),
        const AccountActions(),
      ],
    );
  }
}

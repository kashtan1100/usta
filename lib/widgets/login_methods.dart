import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/auth.dart';
import '../data/session.dart';
import '../l10n/error_labels.dart';
import '../l10n/formats.dart';
import '../l10n/translations.dart';
import '../models/account.dart';
import '../screens/login/code_screen.dart';
import '../screens/login/phone_screen.dart';
import '../ui_kit/ui_kit.dart';

/// Раздел «Способы входа»: что подключено и что можно добавить
/// к этому же аккаунту. Показывать, только если вошли.
class LoginMethods extends StatefulWidget {
  const LoginMethods({super.key});

  @override
  State<LoginMethods> createState() => _LoginMethodsState();
}

class _LoginMethodsState extends State<LoginMethods> {
  /// null, пока сервер не ответил. Тогда нажать можно, откажет он сам.
  ReadyLogins? _methods;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final methods = await Auth.methods();
      if (mounted) setState(() => _methods = methods);
    } on ApiException {
      return;
    }
  }

  Future<void> _connect(LoginProvider provider) async {
    if (_busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final navigator = Navigator.of(context);
    final bool? linked;
    if (provider == LoginProvider.phone) {
      linked = await navigator.push(
        MaterialPageRoute<bool>(builder: (_) => const PhoneScreen(link: true)),
      );
    } else {
      _busy = true;
      try {
        final login = await Auth.start(provider);
        if (!mounted) return;
        linked = await openCode(navigator, login, link: true);
      } on ApiException catch (error) {
        if (mounted) showAppMessage(context, context.t.error(error));
        return;
      } finally {
        _busy = false;
      }
    }
    if (linked == true && mounted) {
      showAppMessage(context, context.t('account.connected'));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final logins = session.account?.logins ?? const {};
      return AppSection(
        title: context.t('account.logins'),
        child: Column(
          spacing: AppSpacing.sm,
          children: [
            for (final provider in LoginProvider.values)
              _row(provider, logins[provider]),
          ],
        ),
      );
    },
  );

  Widget _row(LoginProvider provider, String? value) {
    final t = context.t;
    final isOff = value == null && _methods?.ready.contains(provider) == false;
    final onComputer = _methods?.onComputer.contains(provider) ?? false;
    return AppCard(
      onTap: value != null || isOff ? null : () => _connect(provider),
      child: AppListRow(
        leading: AppIcon(provider.icon, color: context.colors.textSecondary),
        title: t(provider.labelKey),
        subtitle: switch (value) {
          _? when provider == LoginProvider.phone => t.phone(value),
          _? => value,
          null when onComputer => t('account.onComputer'),
          null => t(isOff ? 'account.off' : 'account.connect'),
        },
        trailing: isOff
            ? null
            : AppIcon(
                value == null ? AppIcons.plus : AppIcons.check,
                size: 20,
                color: context.colors.primary,
              ),
      ),
    );
  }
}

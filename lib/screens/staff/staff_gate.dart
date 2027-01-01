import 'package:flutter/material.dart';

import '../../data/session.dart';
import '../../data/staff/staff.dart';
import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';
import '../../widgets/live_data.dart';

/// Стоит вокруг каждого экрана панели и следит, что она ещё открыта этому
/// человеку. Роль забрали посреди работы: вместо экрана объяснение.
/// Заблокировали: об этом скажет `BlockedScreen`.
class StaffGate extends StatelessWidget {
  const StaffGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => LiveData(
    every: const Duration(seconds: 20),
    load: staff.load,
    child: ListenableBuilder(
      listenable: Listenable.merge([session, staff]),
      builder: (context, _) => staff.isOpen ? child : const _Closed(),
    ),
  );
}

class _Closed extends StatelessWidget {
  const _Closed();

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AppPage(
      title: t('staff.title'),
      children: [
        AppEmpty(
          icon: AppIcons.shield,
          title: t('staff.closed'),
          hint: t('staff.closedHint'),
          action: AppButton(
            label: t('staff.leave'),
            onPressed: () =>
                Navigator.of(context).popUntil((route) => route.isFirst),
          ),
        ),
      ],
    );
  }
}

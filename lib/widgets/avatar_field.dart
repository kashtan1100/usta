import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/api.dart';
import '../data/photos.dart';
import '../data/session.dart';
import '../l10n/error_labels.dart';
import '../l10n/translations.dart';
import '../models/avatar.dart';
import '../screens/photo/camera_screen.dart';
import '../screens/photo/crop_screen.dart';
import '../ui_kit/ui_kit.dart';
import 'master_avatar.dart';

/// Аватар вошедшего человека: поставить, сменить, убрать. Сохраняется сразу,
/// кнопка «Сохранить» на экране к нему не относится. Без входа не показывать.
class AvatarField extends StatefulWidget {
  const AvatarField({super.key, this.name, required this.forMaster});

  /// Имя из формы, если оно ещё не сохранено.
  final String? name;

  /// Мастеру подсказываем, зачем лицо, клиенту, кто его фото увидит.
  final bool forMaster;

  @override
  State<AvatarField> createState() => _AvatarFieldState();
}

enum _Choice { shoot, pick, remove }

class _AvatarFieldState extends State<AvatarField> {
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  /// Android закрыл приложение, пока человек снимал: продолжаем с обрезки.
  Future<void> _restore() async {
    final bytes = await photoSource.lost();
    if (bytes != null && mounted) await _crop(bytes);
  }

  Future<void> _choose() async {
    if (_saving) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final choice = await showAppSheet<Object>(
      context,
      title: context.t('avatar.title'),
      builder: (_) => _Choices(current: session.account?.avatar),
    );
    if (!mounted) return;
    switch (choice) {
      case _Choice.shoot:
        await _take(
          photoSource.usesOwnCamera
              ? () => Navigator.of(context).push(
                  MaterialPageRoute<Uint8List>(
                    builder: (_) => const CameraScreen(),
                  ),
                )
              : photoSource.shoot,
        );
      case _Choice.pick:
        await _take(photoSource.pick);
      case _Choice.remove:
        await _send(session.removeAvatar, 'avatar.removed');
      case final AvatarPreset preset:
        await _send(() => session.setAvatarPreset(preset), 'avatar.saved');
    }
  }

  Future<void> _take(Future<Uint8List?> Function() take) async {
    try {
      final bytes = await take();
      if (bytes != null && mounted) await _crop(bytes);
    } on PhotoException catch (error) {
      if (mounted) _explain(error.problem);
    }
  }

  void _explain(PhotoProblem problem) {
    final t = context.t;
    showAppMessage(
      context,
      '${t('photo.${problem.name}')}. ${t('photo.${problem.name}Hint')}',
    );
  }

  Future<void> _crop(Uint8List bytes) async {
    setState(() => _saving = true);
    try {
      final photo = await decodePhoto(bytes);
      if (!mounted) return photo.dispose();
      final saved = await Navigator.of(context).push(
        MaterialPageRoute<bool>(
          builder: (_) => CropScreen(photo: photo, onSave: session.setPhoto),
        ),
      );
      if (saved == true && mounted) {
        showAppMessage(context, context.t('avatar.saved'));
      }
    } on PhotoException catch (error) {
      if (mounted) _explain(error.problem);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _send(Future<void> Function() send, String done) async {
    setState(() => _saving = true);
    String message;
    try {
      await send();
      if (!mounted) return;
      message = context.t(done);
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
      final t = context.t;
      final account = session.account;
      if (account == null) return const SizedBox.shrink();
      final name = widget.name ?? account.name;
      final hint = widget.forMaster
          ? 'avatar.masterHint'
          // Фото одно на обе роли, а мастера видят все.
          : session.ownMaster != null
          ? 'avatar.bothHint'
          : 'avatar.clientHint';
      return Semantics(
        button: true,
        child: AppCard(
          onTap: _saving ? null : _choose,
          child: AppListRow(
            leading: MasterAvatar.person(
              id: account.id,
              // Имени ещё нет: плюс вместо буквы.
              name: name.trim().isEmpty ? '+' : name,
              avatar: account.avatar,
              size: 68,
            ),
            title: t(account.avatar == null ? 'avatar.add' : 'avatar.change'),
            subtitle: t(hint),
            trailing: AppIcon(AppIcons.camera, color: context.colors.primary),
          ),
        ),
      );
    },
  );
}

class _Choices extends StatelessWidget {
  const _Choices({required this.current});

  final Avatar? current;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    void choose(Object choice) => Navigator.of(context).pop(choice);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.md,
      children: [
        AppButton(
          kind: AppButtonKind.secondary,
          icon: AppIcons.camera,
          label: t('photo.shoot'),
          onPressed: () => choose(_Choice.shoot),
        ),
        AppButton(
          kind: AppButtonKind.secondary,
          icon: AppIcons.picture,
          label: t('photo.pick'),
          onPressed: () => choose(_Choice.pick),
        ),
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Text(t('avatar.ready'), style: context.text.label),
        ),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final (index, preset) in AvatarPreset.values.indexed)
              _PresetButton(
                preset,
                label: t('avatar.readyNumber', {'number': index + 1}),
                selected: current?.preset == preset,
                onTap: () => choose(preset),
              ),
          ],
        ),
        if (current != null)
          Center(
            child: AppLinkButton(
              label: t('avatar.remove'),
              onTap: () => choose(_Choice.remove),
            ),
          ),
      ],
    );
  }
}

class _PresetButton extends StatelessWidget {
  const _PresetButton(
    this.preset, {
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final AvatarPreset preset;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(
              width: 2,
              color: selected ? context.colors.primary : Colors.transparent,
            ),
          ),
          child: AppAvatar(name: '', picture: preset.name, size: 52),
        ),
      ),
    ),
  );
}

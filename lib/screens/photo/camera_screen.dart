import 'dart:math';

import 'package:flutter/material.dart';

import '../../data/camera.dart';
import '../../data/photos.dart';
import '../../l10n/translations.dart';
import '../../ui_kit/ui_kit.dart';

/// Снимок камерой компьютера. Возвращает файл, null: передумали.
/// На телефоне вместо этого экрана системная камера.
class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  final _camera = createCamera();
  bool _isReady = false;
  bool _isShooting = false;
  PhotoProblem? _problem;

  @override
  void initState() {
    super.initState();
    _start(_camera.open);
  }

  @override
  void dispose() {
    _camera.close();
    super.dispose();
  }

  Future<void> _start(Future<void> Function() open) async {
    try {
      await open();
      if (mounted) setState(() => _isReady = true);
    } on PhotoException catch (error) {
      if (mounted) setState(() => _problem = error.problem);
    }
  }

  void _restart(Future<void> Function() open) {
    setState(() {
      _isReady = false;
      _problem = null;
    });
    _start(open);
  }

  Future<void> _shoot() async {
    if (_isShooting) return;
    setState(() => _isShooting = true);
    try {
      final bytes = await _camera.shoot();
      if (mounted) Navigator.of(context).pop(bytes);
    } on PhotoException catch (error) {
      if (!mounted) return;
      setState(() {
        _isShooting = false;
        _isReady = false;
        _problem = error.problem;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final problem = _problem;
    return AppPage(
      title: t('photo.shoot'),
      bottom: problem != null
          ? AppButton(
              label: t('common.retry'),
              onPressed: () => _restart(_camera.open),
            )
          : AppButton(
              label: t('photo.snap'),
              icon: AppIcons.camera,
              loading: _isShooting,
              onPressed: _isReady ? _shoot : null,
            ),
      children: [
        if (problem != null)
          AppEmpty(
            icon: AppIcons.camera,
            title: t('photo.${problem.name}'),
            hint: t('photo.${problem.name}Hint'),
          )
        else if (!_isReady)
          AppLoading(label: t('photo.opening'))
        else ...[
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: max(200, MediaQuery.sizeOf(context).height * 0.6),
            ),
            child: Center(
              child: AspectRatio(
                aspectRatio: _camera.size.aspectRatio,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  child: _camera.preview(),
                ),
              ),
            ),
          ),
          if (_camera.hasOther)
            Center(
              child: AppLinkButton(
                label: t('photo.otherCamera'),
                onTap: () => _restart(_camera.next),
              ),
            ),
        ],
      ],
    );
  }
}

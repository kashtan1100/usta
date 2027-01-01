/// Готовые картинки вместо фото: `assets/avatars/<имя>.svg`. Те же имена
/// знает сервер: `server/lib/avatars.dart`.
enum AvatarPreset {
  helmet,
  wrench,
  roller,
  bulb,
  toolbox,
  house,
  cat,
  bird,
  plant,
  cup,
  sun,
  mountains,
}

/// Аватар человека, один на обе роли: готовая картинка или своё фото.
/// Если его нет, везде null, и на экране буква имени.
class Avatar {
  const Avatar.preset(AvatarPreset this.preset) : file = null;
  const Avatar.file(String this.file) : preset = null;

  /// Как называет его сервер: `preset/<имя>` или имя файла. Незнакомая
  /// картинка (сервер новее приложения) останется буквой.
  static Avatar? parse(String? value) {
    if (value == null) return null;
    const prefix = 'preset/';
    if (!value.startsWith(prefix)) return Avatar.file(value);
    final preset = AvatarPreset.values
        .asNameMap()[value.substring(prefix.length)];
    return preset == null ? null : Avatar.preset(preset);
  }

  final AvatarPreset? preset;

  /// Имя файла для `photoImage`.
  final String? file;
}

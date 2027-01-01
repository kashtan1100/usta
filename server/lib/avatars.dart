import 'package:postgres/postgres.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';

import 'account.dart';
import 'db.dart';
import 'files.dart';
import 'http.dart';
import 'photo.dart';
import 'schedule.dart';

/// Готовые картинки, сами рисунки лежат в приложении: `assets/avatars`.
const avatarPresets = {
  'helmet', 'wrench', 'roller', 'bulb', 'toolbox', 'house', //
  'cat', 'bird', 'plant', 'cup', 'sun', 'mountains',
};

/// Аватар человека, один на обе роли. В ответах он называется `avatar`,
/// `masterAvatar`, `clientAvatar`, `authorAvatar`, `peerAvatar`: это имя файла
/// для `/files/<имя>/s`, готовая картинка `preset/<имя>` или null.
///
/// Фото клиента отдаём мастеру, с которым есть запись, переписка или звонок,
/// и всем рядом с отзывом, который он оставил. Больше нигде.
void addAvatarRoutes(Router router, Pool<void> db, Files files, Clock clock) {
  /// `file` из ответа `/files` или `preset`.
  router.put('/me/avatar', (Request request) async {
    final user = await requireUser(request, db);
    final body = await readJson(request);
    final file = body.text('file', max: 32, required: false);
    await _set(
      db,
      files,
      user,
      file: file.isEmpty ? null : file,
      preset: file.isEmpty ? body.oneOf('preset', avatarPresets) : null,
    );
    return json(await loadMe(db, user, clock()));
  });

  router.delete('/me/avatar', (Request request) async {
    final user = await requireUser(request, db);
    await _set(db, files, user);
    return json(await loadMe(db, user, clock()));
  });
}

/// Без [file] и [preset] аватара не будет.
Future<void> _set(
  Pool<void> db,
  Files files,
  int user, {
  String? file,
  String? preset,
}) async {
  await db.runTx((tx) async {
    final row = await tx.row(
      'SELECT avatar FROM users WHERE id = @id FOR UPDATE',
      {'id': user},
    );
    final old = row!['avatar'] as String?;
    final avatar = preset == null ? file : 'preset/$preset';
    // Ответ потерялся, и приложение повторило.
    if (avatar == old) return;
    if (file != null) {
      await files.take(tx, file, owner: user, kind: PhotoKind.avatar);
    }
    await tx.rows('UPDATE users SET avatar = @avatar WHERE id = @id', {
      'avatar': avatar,
      'id': user,
    });
    if (old != null && !old.startsWith('preset/')) {
      await files.release(tx, old);
    }
  });
  await files.clean();
}

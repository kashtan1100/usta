import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:usta/data/api.dart';
import 'package:usta/data/auth.dart';
import 'package:usta/data/catalog.dart';
import 'package:usta/data/session.dart';
import 'package:usta/data/test_data.dart';
import 'package:usta/models/master.dart';
import 'package:usta/models/master_form.dart';
import 'package:usta/models/user_role.dart';

/// Сервер в памяти: отвечает как настоящий, но без сети и базы.
/// В каталоге мастера из `testMasters`.
class FakeServer {
  /// Подходит только этот код.
  static const code = '4817';

  final masters = [for (final master in testMasters) _masterJson(master)];

  /// Единственный аккаунт. null, пока никто не входил.
  Map<String, dynamic>? me;

  /// Какие способы входа подключены.
  Set<String> methods = {'phone', 'telegram', 'google'};

  /// Нет связи.
  bool offline = false;

  /// Код отказа на следующий запрос, кроме каталога.
  String? failWith;

  /// Ссылки, которые приложение открыло.
  final opened = <Uri>[];

  /// Что запрашивали: «POST /auth/start».
  final requests = <String>[];

  String? _provider;
  String? _phone;

  /// Чистое приложение, подключённое к этому серверу. По умолчанию это клиент,
  /// который не входил. С [role] null: самый первый запуск.
  static Future<FakeServer> install({UserRole? role = UserRole.client}) async {
    final server = FakeServer();
    SharedPreferences.setMockInitialValues({'role': ?role?.name});
    api = Api(client: MockClient(server._answer), url: 'http://test');
    Auth.openLink = (url) async {
      server.opened.add(url);
      return true;
    };
    catalog.reset();
    await restart();
    return server;
  }

  /// Приложение закрыли и открыли: в памяти ничего, на устройстве всё.
  static Future<void> restart() async {
    session.reset();
    await session.restore();
  }

  /// Уже вошёл этот человек, с [form] он мастер.
  Future<void> signIn({MasterForm? form, UserRole? role}) async {
    me = {
      'id': 999,
      'role': (role ?? (form == null ? UserRole.client : UserRole.master)).name,
      'name': form?.fullName ?? '',
      'identities': [
        {'provider': 'phone', 'display': '901234567'},
      ],
      'master': form == null
          ? null
          : _newMaster({
              'fullName': form.fullName,
              'trades': [for (final trade in form.trades) trade.name],
              'otherTrade': form.otherTrade,
              'experience': form.experience!.name,
              'districts': form.districts,
              'priceFrom': form.priceFrom,
            }),
    };
    SharedPreferences.setMockInitialValues({
      'role': me!['role'] as String,
      'token': 'token',
      'account': jsonEncode(me),
    });
    await restart();
  }

  Future<http.Response> _answer(http.Request request) async {
    requests.add('${request.method} ${request.url.path}');
    if (offline) throw http.ClientException('нет связи');
    final body = request.body.isEmpty
        ? const <String, dynamic>{}
        : jsonDecode(request.body) as Map<String, dynamic>;
    final isCatalog = request.url.path == '/masters';
    final signedIn = request.headers['authorization'] == 'Bearer token';
    var error = isCatalog ? null : failWith;
    if (error != null) failWith = null;

    Object? result;
    switch (requests.last) {
      case _ when error != null:
        break;
      case 'GET /masters':
        final own = me?['master'] as Map<String, dynamic>?;
        result = [
          ...masters,
          if (own != null && (own['works'] as List).isNotEmpty) own,
        ];
      case 'GET /auth/methods':
        result = {
          for (final name in ['phone', 'telegram', 'google'])
            name: methods.contains(name),
        };
      case 'POST /auth/start':
        _provider = body['provider'] as String;
        _phone = body['phone'] as String?;
        result = {
          'loginId': 'login',
          if (_provider == 'phone') ...{'wait': 60, 'devCode': code},
          if (_provider == 'telegram') 'url': 'https://t.me/usta?start=1',
          if (_provider == 'google') 'url': 'https://accounts.google.com/',
        };
      case 'POST /auth/verify' || 'POST /auth/link' when body['code'] != code:
        error = 'wrongCode';
      case 'POST /auth/verify':
        me ??= {
          'id': 999,
          'role': 'client',
          'name': _provider == 'phone' ? '' : 'Лола',
          'identities': [_identity()],
          'master': null,
        };
        me!['role'] = body['role'] ?? me!['role'];
        result = {'token': 'token', 'me': me};
      case 'POST /auth/signout':
        result = {'ok': true};
      case _ when !signedIn:
        error = 'unauthorized';
      case 'POST /auth/link':
        (me!['identities'] as List).add(_identity());
        result = me;
      case 'GET /me':
        result = me;
      case 'PATCH /me':
        result = me!..addAll(body);
      case 'PUT /me/master':
        result = me!
          ..['master'] = {
            ..._newMaster(body),
            'works': me!['master']?['works'] ?? <Object>[],
          };
      case 'POST /me/works':
        final works = me!['master']['works'] as List;
        works.insert(0, {...body, 'id': works.length + 1, 'place': null});
        result = me;
      default:
        error = 'notFound';
    }
    return http.Response.bytes(
      utf8.encode(jsonEncode(error == null ? result : {'error': error})),
      switch (error) {
        null => 200,
        'unauthorized' => 401,
        _ => 400,
      },
    );
  }

  Map<String, dynamic> _identity() => {
    'provider': _provider,
    'display': _phone ?? '$_provider@example.com',
  };

  static Map<String, dynamic> _newMaster(Map<String, dynamic> form) => {
    'id': 999,
    'name': form['fullName'],
    'trades': form['trades'],
    'otherTrade': form['otherTrade'],
    'experience': form['experience'],
    'districts': form['districts'],
    'priceFrom': form['priceFrom'],
    'about': '',
    'searchWords': <String>[],
    'cover': '',
    'rating': null,
    'reviewsCount': 0,
    'works': <Object>[],
    'reviews': <Object>[],
  };

  static Map<String, dynamic> _masterJson(Master master) => {
    'id': master.id,
    'name': master.name,
    'trades': [for (final trade in master.trades) trade.name],
    'otherTrade': false,
    'experience': switch (master.experienceYears!) {
      >= 9 => 'over9',
      >= 4 => 'from4to8',
      _ => 'from1to3',
    },
    'districts': master.district,
    'priceFrom': master.priceFrom,
    'about': master.about,
    'searchWords': master.searchWords,
    'cover': master.cover,
    'rating': master.rating,
    'reviewsCount': master.reviewsCount,
    'works': [
      for (final (index, work) in master.works.indexed)
        {
          'id': master.id * 100 + index,
          'title': work.title,
          'category': work.category,
          'image': work.image,
          'before': work.before,
          'morePhotos': work.morePhotos,
          'termHours': work.term.inHours,
          'price': work.price,
          'place': work.place,
          'done': work.done,
        },
    ],
    'reviews': [
      for (final review in master.reviews)
        {
          'author': review.author,
          'stars': review.stars,
          'text': review.text,
          'tags': <String>[],
          'photos': <String>[],
        },
    ],
  };
}

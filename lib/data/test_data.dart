import 'package:latlong2/latlong.dart';

import '../models/master.dart';
import '../models/review.dart';
import '../models/trade.dart';
import '../models/work.dart';

/// Тестовые данные вместо сервера. Имена, профессии и рейтинги прежние,
/// остальное условное.

/// Районы для выбора в фильтрах.
const testDistricts = [
  'Чиланзар',
  'Юнусабад',
  'Мирабад',
  'Сергели',
  'Яккасарай',
];

/// Мастера для тестов: приложение берёт своих с сервера.
const testMasters = [
  Master(
    id: 0,
    name: 'Алишер',
    point: LatLng(41.28, 69.2),
    trades: [Trade.plumber],
    rating: 4.8,
    district: 'Чиланзар',
    priceFrom: 150000,
    freeThisWeek: true,
    online: true,
    experienceYears: 9,
    reviewsCount: 126,
    about:
        'Ванные под ключ, отопление, замена труб. '
        'Приезжаю на замер в день звонка.',
    cover: 'bathroom_cover',
    collections: [
      WorkCollection(
        title: 'Ванные',
        worksCount: 18,
        images: ['bathroom', 'shower', 'sink'],
      ),
      WorkCollection(
        title: 'Отопление и трубы',
        worksCount: 30,
        images: ['boiler', 'faucet', 'before'],
      ),
    ],
    works: [
      Work(
        title: 'Ванная под ключ',
        category: 'Ванные',
        image: 'bathroom',
        before: 'before',
        term: Duration(days: 9),
        price: 18000000,
        place: 'Квартира на Чиланзаре, 4 м²',
        done: [
          'Снял старую плитку, выровнял стены',
          'Заменил трубы и сделал гидроизоляцию',
          'Положил плитку 20×20, бирюза',
          'Поставил ванну, душ и смеситель',
        ],
      ),
      Work(
        title: 'Мойка и смеситель',
        category: 'Кухни',
        image: 'faucet',
        term: Duration(hours: 3),
        price: 350000,
        place: 'Кухня на Чиланзаре',
        done: [
          'Снял старую мойку',
          'Врезал новую в столешницу',
          'Поставил смеситель и сифон',
        ],
      ),
      Work(
        title: 'Душ без поддона',
        category: 'Ванные',
        image: 'shower',
        before: 'before',
        term: Duration(days: 5),
        price: 9000000,
        place: 'Дом в Сергели, 3 м²',
        done: [
          'Сделал уклон пола и трап',
          'Положил гидроизоляцию и плитку',
          'Поставил стекло и душевую стойку',
        ],
      ),
      Work(
        title: 'Котёл и разводка',
        category: 'Трубы',
        image: 'boiler',
        term: Duration(days: 2),
        price: 4200000,
        place: 'Частный дом, 90 м²',
        done: [
          'Повесил котёл',
          'Развёл медные трубы',
          'Подключил радиаторы и проверил давление',
        ],
      ),
      Work(
        title: 'Раковина и тумба',
        category: 'Ванные',
        image: 'sink',
        term: Duration(days: 1),
        price: 1100000,
        place: 'Квартира на Чиланзаре',
        done: [
          'Повесил тумбу с раковиной',
          'Подключил воду и слив',
          'Повесил зеркало',
        ],
      ),
    ],
    reviews: [
      Review(
        author: 'Нигора',
        stars: 5,
        text: 'Сделал ванную за девять дней, как договорились. Убрал за собой.',
      ),
    ],
  ),
  Master(
    id: 1,
    name: 'Бахтиёр',
    point: LatLng(41.37, 69.29),
    trades: [Trade.electrician],
    rating: 4.6,
    district: 'Юнусабад',
    priceFrom: 120000,
    experienceYears: 6,
    reviewsCount: 84,
    about: 'Щитки, проводка, свет и розетки.',
    cover: 'panel',
    collections: [
      WorkCollection(
        title: 'Щитки и розетки',
        worksCount: 20,
        images: ['panel', 'sockets', 'before'],
      ),
      WorkCollection(
        title: 'Свет',
        worksCount: 11,
        images: ['lamps', 'sockets', 'panel'],
      ),
    ],
    works: [
      Work(
        title: 'Щиток в квартире',
        category: 'Щитки',
        image: 'panel',
        before: 'before',
        term: Duration(days: 1),
        price: 1200000,
        place: 'Квартира на Юнусабаде',
        done: [
          'Снял старый щиток',
          'Поставил автоматы и УЗО',
          'Подписал каждую линию',
        ],
      ),
      Work(
        title: 'Светильники на кухне',
        category: 'Свет',
        image: 'lamps',
        term: Duration(hours: 4),
        price: 400000,
        place: 'Кухня на Юнусабаде, 12 м²',
        done: [
          'Проложил кабель',
          'Повесил три светильника',
          'Поставил выключатель с диммером',
        ],
      ),
      Work(
        title: 'Блок розеток',
        category: 'Розетки',
        image: 'sockets',
        term: Duration(hours: 2),
        price: 120000,
        place: 'Квартира на Мирабаде',
        done: [
          'Сделал отверстия под подрозетники',
          'Подключил блок на четыре розетки',
        ],
      ),
    ],
    reviews: [
      Review(
        author: 'Тимур',
        stars: 5,
        text: 'Поменял щиток за день, всё подписал.',
      ),
    ],
  ),
  Master(
    id: 2,
    name: 'Дильшод',
    point: LatLng(41.22, 69.22),
    trades: [Trade.tiling],
    searchWords: ['Плиточник'],
    rating: 4.9,
    district: 'Сергели',
    priceFrom: 200000,
    freeThisWeek: true,
    experienceYears: 12,
    reviewsCount: 61,
    about: 'Плитка в ванных и душевых, ровные швы.',
    cover: 'shower',
    collections: [
      WorkCollection(
        title: 'Ванные',
        worksCount: 14,
        images: ['bathroom', 'sink', 'before'],
      ),
      WorkCollection(
        title: 'Душевые',
        worksCount: 8,
        images: ['shower', 'bathroom', 'before'],
      ),
    ],
    works: [
      Work(
        title: 'Белая плитка в душевой',
        category: 'Душевые',
        image: 'shower',
        before: 'before',
        term: Duration(days: 4),
        price: 5500000,
        place: 'Квартира в Сергели, 3 м²',
        done: [
          'Выровнял стены',
          'Сделал гидроизоляцию',
          'Положил белую плитку и затёр швы',
        ],
      ),
      Work(
        title: 'Бирюзовая ванная',
        category: 'Ванные',
        image: 'bathroom',
        before: 'before',
        term: Duration(days: 7),
        price: 8000000,
        place: 'Квартира на Мирабаде, 5 м²',
        done: [
          'Снял старую плитку',
          'Выровнял стены и пол',
          'Положил бирюзовую плитку',
        ],
      ),
      Work(
        title: 'Стена у раковины',
        category: 'Ванные',
        image: 'sink',
        term: Duration(days: 1),
        price: 900000,
        place: 'Квартира в Сергели',
        done: ['Подготовил стену', 'Положил плитку над раковиной', 'Затёр швы'],
      ),
    ],
    reviews: [
      Review(author: 'Лола', stars: 5, text: 'Швы ровные, сдал вовремя.'),
    ],
  ),
  Master(
    id: 3,
    name: 'Жасур',
    point: LatLng(41.29, 69.25),
    trades: [Trade.plumber],
    rating: 4.3,
    district: 'Яккасарай',
    priceFrom: 100000,
    experienceYears: 3,
    reviewsCount: 22,
    about: 'Смесители, раковины, мелкий ремонт.',
    cover: 'faucet',
    collections: [
      WorkCollection(
        title: 'Кухни',
        worksCount: 12,
        images: ['faucet', 'boiler', 'before'],
      ),
      WorkCollection(
        title: 'Раковины',
        worksCount: 9,
        images: ['sink', 'faucet', 'shower'],
      ),
    ],
    works: [
      Work(
        title: 'Смеситель на кухне',
        category: 'Кухни',
        image: 'faucet',
        term: Duration(hours: 2),
        price: 150000,
        place: 'Кухня на Яккасарае',
        done: ['Снял старый смеситель', 'Поставил новый и заменил шланги'],
      ),
      Work(
        title: 'Раковина с тумбой',
        category: 'Ванные',
        image: 'sink',
        term: Duration(hours: 5),
        price: 450000,
        place: 'Квартира на Яккасарае',
        done: [
          'Собрал и повесил тумбу',
          'Поставил раковину и смеситель',
          'Подключил слив',
        ],
      ),
      Work(
        title: 'Замена труб',
        category: 'Трубы',
        image: 'boiler',
        before: 'before',
        term: Duration(days: 2),
        price: 2500000,
        place: 'Квартира на Чиланзаре',
        done: [
          'Срезал старые трубы',
          'Поставил новые медные',
          'Проверил под давлением',
        ],
      ),
    ],
    reviews: [
      Review(author: 'Азиз', stars: 4, text: 'Приехал быстро, кран не течёт.'),
    ],
  ),
];

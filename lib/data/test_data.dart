import '../models/master.dart';
import '../models/review.dart';
import '../models/trade.dart';
import '../models/work.dart';

/// Тестовые данные вместо сервера. Имена, профессии и рейтинги прежние,
/// остальное условное.
const testCity = 'Ташкент';

const testMasters = [
  Master(
    id: 0,
    name: 'Алишер',
    trade: Trade.plumber,
    rating: 4.8,
    district: 'Чиланзар',
    priceFrom: 150000,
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
        term: Duration(days: 9),
        price: 18000000,
      ),
      Work(
        title: 'Мойка и смеситель',
        category: 'Кухни',
        image: 'faucet',
        term: Duration(hours: 3),
        price: 350000,
      ),
      Work(
        title: 'Душ без поддона',
        category: 'Ванные',
        image: 'shower',
        term: Duration(days: 5),
        price: 9000000,
      ),
      Work(
        title: 'Котёл и разводка',
        category: 'Трубы',
        image: 'boiler',
        term: Duration(days: 2),
        price: 4200000,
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
    trade: Trade.electrician,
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
        term: Duration(days: 1),
        price: 1200000,
      ),
      Work(
        title: 'Светильники на кухне',
        category: 'Свет',
        image: 'lamps',
        term: Duration(hours: 4),
        price: 400000,
      ),
      Work(
        title: 'Блок розеток',
        category: 'Розетки',
        image: 'sockets',
        term: Duration(hours: 2),
        price: 120000,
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
    trade: Trade.tiling,
    searchWords: ['Плиточник'],
    rating: 4.9,
    district: 'Сергели',
    priceFrom: 200000,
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
        term: Duration(days: 4),
        price: 5500000,
      ),
      Work(
        title: 'Бирюзовая ванная',
        category: 'Ванные',
        image: 'bathroom',
        term: Duration(days: 7),
        price: 8000000,
      ),
      Work(
        title: 'Стена у раковины',
        category: 'Ванные',
        image: 'sink',
        term: Duration(days: 1),
        price: 900000,
      ),
    ],
    reviews: [
      Review(author: 'Лола', stars: 5, text: 'Швы ровные, сдал вовремя.'),
    ],
  ),
  Master(
    id: 3,
    name: 'Жасур',
    trade: Trade.plumber,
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
      ),
      Work(
        title: 'Раковина с тумбой',
        category: 'Ванные',
        image: 'sink',
        term: Duration(hours: 5),
        price: 450000,
      ),
      Work(
        title: 'Замена труб',
        category: 'Трубы',
        image: 'boiler',
        term: Duration(days: 2),
        price: 2500000,
      ),
    ],
    reviews: [
      Review(author: 'Азиз', stars: 4, text: 'Приехал быстро, кран не течёт.'),
    ],
  ),
];

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://dkfzqmdoqppzrbsulnkl.supabase.co',
    anonKey: 'sb_publishable_kgdgpuj6TGfDICai7Fr6AA_B1DuWJmR',
  );

  runApp(const AnimeZoneApp());
}

// ============================================================
// المظهر
// ============================================================

class AppTheme {
  static final ValueNotifier<ThemeMode> mode =
      ValueNotifier(ThemeMode.system);
}

class AnimeZoneApp extends StatelessWidget {
  const AnimeZoneApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: AppTheme.mode,
      builder: (context, mode, child) {
        return MaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Anime Zone',
          themeMode: mode,
          theme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.light,
            scaffoldBackgroundColor: const Color(0xFFF7F8FA),
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF3478F6),
              brightness: Brightness.light,
            ),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            scaffoldBackgroundColor: const Color(0xFF101318),
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF3478F6),
              brightness: Brightness.dark,
            ),
          ),
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: MainScreen(),
          ),
        );
      },
    );
  }
}

// ============================================================
// نموذج الأنمي
// ============================================================

class Anime {
  final String title;
  final String image;
  final String type;
  final List<String> genres;
  final String status;

  const Anime({
    required this.title,
    required this.image,
    required this.type,
    this.genres = const [],
    this.status = 'مستمر',
  });
}

const List<Anime> featuredAnime = [];
const List<Anime> latestEpisodes = [];
const List<Anime> seasonalAnime = [];
const List<Anime> completedAnime = [];
const List<Anime> upcomingAnime = [];

// ============================================================
// نموذج الحساب
// ============================================================

class AccountUser {
  final int id;
  final String name;
  final String username;
  final String email;
  final String? avatar;
  final String? nameChangedAt;

  const AccountUser({
    required this.id,
    required this.name,
    required this.username,
    required this.email,
    this.avatar,
    this.nameChangedAt,
  });

  factory AccountUser.fromMap(Map<String, Object?> map) {
    return AccountUser(
      id: map['id'] as int,
      name: map['name'] as String,
      username: map['username'] as String,
      email: map['email'] as String,
      avatar: map['avatar'] as String?,
      nameChangedAt: map['name_changed_at'] as String?,
    );
  }

  AccountUser copyWith({
    String? name,
    String? avatar,
    String? nameChangedAt,
  }) {
    return AccountUser(
      id: id,
      name: name ?? this.name,
      username: username,
      email: email,
      avatar: avatar ?? this.avatar,
      nameChangedAt: nameChangedAt ?? this.nameChangedAt,
    );
  }
}

// ============================================================
// قاعدة بيانات الحسابات
// ============================================================

class LocalAccountService {
  LocalAccountService._();

  static final LocalAccountService instance = LocalAccountService._();

  static const String _sessionKey = 'anime_zone_user_id';

  Database? _database;

  final Pbkdf2 _passwordAlgorithm = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 120000,
    bits: 256,
  );

  Future<Database> get database async {
    if (_database != null) return _database!;

    final directory = await getDatabasesPath();
    final path = p.join(directory, 'anime_zone.db');

    _database = await openDatabase(
      path,
      version: 2,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE users (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            username TEXT NOT NULL COLLATE NOCASE UNIQUE,
            email TEXT NOT NULL COLLATE NOCASE UNIQUE,
            salt TEXT NOT NULL,
            password_hash TEXT NOT NULL,
            created_at TEXT NOT NULL,
            avatar TEXT,
            name_changed_at TEXT
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE users ADD COLUMN avatar TEXT');
          await db.execute(
            'ALTER TABLE users ADD COLUMN name_changed_at TEXT',
          );
        }
      },
    );

    return _database!;
  }

  Future<List<int>> _createSalt() async {
    final random = Random.secure();
    return List<int>.generate(16, (_) => random.nextInt(256));
  }

  Future<String> _hashPassword(
    String password,
    List<int> salt,
  ) async {
    final key = await _passwordAlgorithm.deriveKey(
      secretKey: SecretKey(utf8.encode(password)),
      nonce: salt,
    );

    return base64Encode(await key.extractBytes());
  }

  Future<AccountUser> register({
    required String name,
    required String username,
    required String email,
    required String password,
  }) async {
    final db = await database;

    final cleanName = name.trim();
    final cleanUsername = username.trim().toLowerCase();
    final cleanEmail = email.trim().toLowerCase();

    final existing = await db.query(
      'users',
      where: 'lower(username) = ? OR lower(email) = ?',
      whereArgs: [cleanUsername, cleanEmail],
      limit: 1,
    );

    if (existing.isNotEmpty) {
      final existingUser = existing.first;

      if ((existingUser['username'] as String).toLowerCase() ==
          cleanUsername) {
        throw Exception('اسم المستخدم مستخدم بالفعل');
      }

      throw Exception('البريد الإلكتروني مستخدم بالفعل');
    }

    final salt = await _createSalt();
    final passwordHash = await _hashPassword(password, salt);

    final id = await db.insert('users', {
      'name': cleanName,
      'username': cleanUsername,
      'email': cleanEmail,
      'salt': base64Encode(salt),
      'password_hash': passwordHash,
      'created_at': DateTime.now().toIso8601String(),
      'avatar': null,
      'name_changed_at': null,
    });

    await _saveSession(id);

    return AccountUser(
      id: id,
      name: cleanName,
      username: cleanUsername,
      email: cleanEmail,
    );
  }

  Future<AccountUser> login({
    required String identifier,
    required String password,
  }) async {
    final db = await database;
    final value = identifier.trim().toLowerCase();

    final results = await db.query(
      'users',
      where: 'lower(email) = ? OR lower(username) = ?',
      whereArgs: [value, value],
      limit: 1,
    );

    if (results.isEmpty) {
      throw Exception('بيانات تسجيل الدخول غير صحيحة');
    }

    final user = results.first;
    final salt = base64Decode(user['salt'] as String);
    final enteredHash = await _hashPassword(password, salt);
    final savedHash = user['password_hash'] as String;

    if (!_constantTimeEquals(enteredHash, savedHash)) {
      throw Exception('بيانات تسجيل الدخول غير صحيحة');
    }

    final id = user['id'] as int;
    await _saveSession(id);

    return AccountUser.fromMap(user);
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;

    var difference = 0;

    for (var i = 0; i < a.length; i++) {
      difference |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }

    return difference == 0;
  }

  Future<void> _saveSession(int id) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setInt(_sessionKey, id);
  }

  Future<AccountUser?> restoreSession() async {
    final preferences = await SharedPreferences.getInstance();
    final id = preferences.getInt(_sessionKey);

    if (id == null) return null;

    final db = await database;

    final results = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (results.isEmpty) {
      await preferences.remove(_sessionKey);
      return null;
    }

    return AccountUser.fromMap(results.first);
  }

  Future<AccountUser> updateAvatar(
    int userId,
    Uint8List imageBytes,
  ) async {
    if (imageBytes.length > 5 * 1024 * 1024) {
      throw Exception('حجم الصورة يجب ألا يتجاوز 5 ميجابايت');
    }

    final db = await database;
    final encodedImage = base64Encode(imageBytes);

    await db.update(
      'users',
      {'avatar': encodedImage},
      where: 'id = ?',
      whereArgs: [userId],
    );

    final results = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );

    return AccountUser.fromMap(results.first);
  }

  Future<AccountUser> updateName(
    int userId,
    String newName,
  ) async {
    final cleanName = newName.trim();

    if (cleanName.length < 2) {
      throw Exception('الاسم يجب أن يتكون من حرفين على الأقل');
    }

    if (cleanName.length > 30) {
      throw Exception('الاسم طويل جداً، الحد الأقصى 30 حرفاً');
    }

    final db = await database;

    final results = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );

    if (results.isEmpty) {
      throw Exception('الحساب غير موجود');
    }

    final user = AccountUser.fromMap(results.first);

    if (user.name == cleanName) {
      throw Exception('لم يتم تغيير الاسم');
    }

    final now = DateTime.now();
    final lastChanged = user.nameChangedAt == null
        ? null
        : DateTime.tryParse(user.nameChangedAt!);

    if (lastChanged != null) {
      final nextAllowed = lastChanged.add(const Duration(days: 7));

      if (now.isBefore(nextAllowed)) {
        final remaining = nextAllowed.difference(now);
        final days = remaining.inDays;
        final hours = remaining.inHours % 24;

        throw Exception(
          days > 0
              ? 'يمكنك تغيير اسمك بعد $days يوم و$hours ساعة'
              : 'يمكنك تغيير اسمك بعد $hours ساعة',
        );
      }
    }

    await db.update(
      'users',
      {
        'name': cleanName,
        'name_changed_at': now.toIso8601String(),
      },
      where: 'id = ?',
      whereArgs: [userId],
    );

    final updated = await db.query(
      'users',
      where: 'id = ?',
      whereArgs: [userId],
      limit: 1,
    );

    return AccountUser.fromMap(updated.first);
  }

  Future<void> logout() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_sessionKey);
  }

  Future<String?> exportBackup() async {
    final db = await database;

    final users = await db.query(
      'users',
      orderBy: 'id ASC',
    );

    final preferences = await SharedPreferences.getInstance();
    final currentUserId = preferences.getInt(_sessionKey);

    final backup = {
      'app': 'Anime Zone',
      'backup_version': 1,
      'created_at': DateTime.now().toIso8601String(),
      'current_user_id': currentUserId,
      'users': users,
    };

    final bytes = Uint8List.fromList(
      utf8.encode(const JsonEncoder.withIndent('  ').convert(backup)),
    );

    return FilePicker.platform.saveFile(
      dialogTitle: 'حفظ النسخة الاحتياطية',
      fileName: 'anime_zone_backup.json',
      type: FileType.custom,
      allowedExtensions: ['json'],
      bytes: bytes,
    );
  }

  Future<void> importBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['json'],
      withData: true,
    );

    if (result == null || result.files.isEmpty) {
      throw Exception('لم يتم اختيار ملف');
    }

    final bytes = result.files.first.bytes;

    if (bytes == null) {
      throw Exception('تعذر قراءة الملف');
    }

    final decoded = jsonDecode(utf8.decode(bytes));

    if (decoded is! Map<String, dynamic> ||
        decoded['app'] != 'Anime Zone' ||
        decoded['backup_version'] != 1 ||
        decoded['users'] is! List) {
      throw Exception('ملف النسخة الاحتياطية غير صالح');
    }

    final users = decoded['users'] as List;

    for (final item in users) {
      if (item is! Map ||
          item['name'] is! String ||
          item['username'] is! String ||
          item['email'] is! String ||
          item['salt'] is! String ||
          item['password_hash'] is! String ||
          item['created_at'] is! String ||
          item['id'] is! int) {
        throw Exception('بيانات النسخة الاحتياطية غير مكتملة');
      }
    }

    final db = await database;

    await db.transaction((transaction) async {
      await transaction.delete('users');

      for (final item in users) {
        final map = Map<String, Object?>.from(item as Map);

        map.putIfAbsent('avatar', () => null);
        map.putIfAbsent('name_changed_at', () => null);

        await transaction.insert(
          'users',
          map,
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });

    final preferences = await SharedPreferences.getInstance();
    final restoredId = decoded['current_user_id'];

    if (restoredId is int &&
        users.any((item) => item['id'] == restoredId)) {
      await preferences.setInt(_sessionKey, restoredId);
    } else {
      await preferences.remove(_sessionKey);
    }
  }
}

// ============================================================
// التنقل الرئيسي
// ============================================================

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int selectedIndex = 0;

  final List<Widget> pages = const [
    HomePage(),
    BrowsePage(),
    AccountPage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: selectedIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: selectedIndex,
        onDestinationSelected: (index) {
          setState(() => selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore_rounded),
            label: 'التصفح',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'حسابي',
          ),
        ],
      ),
    );
  }
}

// ============================================================
// الصفحة الرئيسية
// ============================================================

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            centerTitle: true,
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            title: const Text(
              'Anime Zone',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.3,
              ),
            ),
            leading: IconButton(
              icon: const Icon(Icons.search_rounded),
              onPressed: () {},
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.notifications_none_rounded),
                onPressed: () {},
              ),
              const SizedBox(width: 5),
            ],
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 30),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                const FeaturedSection(),
                const SizedBox(height: 30),
                AnimeSection(
                  title: 'أحدث الحلقات',
                  animeList: latestEpisodes,
                ),
                const SizedBox(height: 27),
                AnimeSection(
                  title: 'أنميات الموسم',
                  animeList: seasonalAnime,
                ),
                const SizedBox(height: 27),
                AnimeSection(
                  title: 'الأنميات المكتملة',
                  animeList: completedAnime,
                ),
                const SizedBox(height: 27),
                AnimeSection(
                  title: 'الأنميات القادمة',
                  animeList: upcomingAnime,
                ),
                const SizedBox(height: 20),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class FeaturedSection extends StatefulWidget {
  const FeaturedSection({super.key});

  @override
  State<FeaturedSection> createState() => _FeaturedSectionState();
}

class _FeaturedSectionState extends State<FeaturedSection> {
  final PageController controller = PageController();
  Timer? timer;
  int currentPage = 0;

  @override
  void initState() {
    super.initState();

    if (featuredAnime.length > 1) {
      timer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (!controller.hasClients) return;

        currentPage = (currentPage + 1) % featuredAnime.length;

        controller.animateToPage(
          currentPage,
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeInOut,
        );
      });
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'أحدث الأنميات',
          style: TextStyle(fontSize: 21, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 14),
        if (featuredAnime.isEmpty) const EmptyFeatured(),
        if (featuredAnime.isNotEmpty) ...[
          AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: PageView.builder(
                controller: controller,
                itemCount: featuredAnime.length,
                onPageChanged: (index) {
                  setState(() => currentPage = index);
                },
                itemBuilder: (context, index) {
                  return FeaturedCard(anime: featuredAnime[index]);
                },
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(
              featuredAnime.length,
              (index) => AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: currentPage == index ? 20 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: currentPage == index
                      ? Theme.of(context).colorScheme.primary
                      : Colors.grey.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class EmptyFeatured extends StatelessWidget {
  const EmptyFeatured({super.key});

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.movie_creation_outlined, size: 42, color: Colors.grey),
            SizedBox(height: 10),
            Text(
              'سيتم عرض أحدث الأنميات هنا',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            SizedBox(height: 5),
            Text(
              'تابعنا لاكتشاف الإضافات الجديدة',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class FeaturedCard extends StatelessWidget {
  final Anime anime;

  const FeaturedCard({super.key, required this.anime});

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.network(
          anime.image,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => Container(
            color: Colors.black12,
            child: const Icon(Icons.broken_image_outlined),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.transparent,
                Colors.black.withValues(alpha: 0.85),
              ],
            ),
          ),
        ),
        Positioned(
          right: 16,
          left: 16,
          bottom: 16,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                anime.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: () {},
                child: const Text('اضغط للمشاهدة'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class AnimeSection extends StatelessWidget {
  final String title;
  final List<Anime> animeList;

  const AnimeSection({
    super.key,
    required this.title,
    required this.animeList,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            TextButton(
              onPressed: () {},
              child: const Text('عرض الكل'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (animeList.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 25),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Column(
              children: [
                Icon(Icons.video_library_outlined, size: 30, color: Colors.grey),
                SizedBox(height: 8),
                Text(
                  'لا توجد أعمال مضافة حالياً',
                  style: TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
          ),
        if (animeList.isNotEmpty)
          SizedBox(
            height: 185,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: animeList.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                return AnimePosterCard(anime: animeList[index]);
              },
            ),
          ),
      ],
    );
  }
}

class AnimePosterCard extends StatelessWidget {
  final Anime anime;

  const AnimePosterCard({super.key, required this.anime});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 115,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                anime.image,
                width: 115,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: Theme.of(context).colorScheme.surfaceContainer,
                  child: const Icon(Icons.movie_outlined),
                ),
              ),
            ),
          ),
          const SizedBox(height: 7),
          Text(
            anime.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// صفحة التصفح
// ============================================================

class BrowsePage extends StatefulWidget {
  const BrowsePage({super.key});

  @override
  State<BrowsePage> createState() => _BrowsePageState();
}

class _BrowsePageState extends State<BrowsePage> {
  final TextEditingController searchController = TextEditingController();

  String selectedGenre = 'الكل';
  String selectedStatus = 'الكل';
  String selectedSort = 'الافتراضي';

  final List<String> genres = const [
    'الكل', 'أكشن', 'مغامرات', 'كوميديا', 'دراما', 'خيال',
    'رومانسي', 'رياضة', 'رعب', 'غموض', 'إثارة',
  ];

  final List<String> statuses = const [
    'الكل', 'مستمر', 'مكتمل', 'قادم',
  ];

  final List<String> sortOptions = const [
    'الافتراضي', 'الاسم أ-ي', 'الاسم ي-أ',
  ];

  List<Anime> get filteredAnime {
    final library = [
      ...featuredAnime,
      ...latestEpisodes,
      ...seasonalAnime,
      ...completedAnime,
      ...upcomingAnime,
    ];

    final uniqueAnime = <String, Anime>{};

    for (final anime in library) {
      uniqueAnime[anime.title] = anime;
    }

    var result = uniqueAnime.values.toList();
    final query = searchController.text.trim().toLowerCase();

    if (query.isNotEmpty) {
      result = result.where((anime) {
        return anime.title.toLowerCase().contains(query);
      }).toList();
    }

    if (selectedGenre != 'الكل') {
      result = result.where((anime) {
        return anime.genres.contains(selectedGenre);
      }).toList();
    }

    if (selectedStatus != 'الكل') {
      result = result.where((anime) {
        return anime.status == selectedStatus;
      }).toList();
    }

    if (selectedSort == 'الاسم أ-ي') {
      result.sort((a, b) => a.title.compareTo(b.title));
    } else if (selectedSort == 'الاسم ي-أ') {
      result.sort((a, b) => b.title.compareTo(a.title));
    }

    return result;
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final animeList = filteredAnime;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 18),
            const Text(
              'تصفح الأنمي',
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 5),
            Text(
              'اكتشف عالمك المفضل من الأنمي',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'ابحث عن أنمي...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    searchController.clear();
                    setState(() {});
                  },
                ),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surfaceContainer,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'التصنيفات',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: genres.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final genre = genres[index];
                  return ChoiceChip(
                    label: Text(genre),
                    selected: selectedGenre == genre,
                    onSelected: (_) {
                      setState(() => selectedGenre = genre);
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Text(
                  'الحالة',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: selectedStatus,
                      items: statuses.map((status) {
                        return DropdownMenuItem(
                          value: status,
                          child: Text(status),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => selectedStatus = value);
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'الترتيب',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      isExpanded: true,
                      value: selectedSort,
                      items: sortOptions.map((sort) {
                        return DropdownMenuItem(
                          value: sort,
                          child: Text(sort, overflow: TextOverflow.ellipsis),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value == null) return;
                        setState(() => selectedSort = value);
                      },
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'الأنميات',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                ),
                Text(
                  '${animeList.length} أنمي',
                  style: const TextStyle(color: Colors.grey, fontSize: 13),
                ),
              ],
            ),
            const SizedBox(height: 15),
            Expanded(
              child: animeList.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.movie_filter_outlined,
                            size: 55,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'لا توجد أنميات لعرضها حالياً',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'ستظهر الأنميات هنا عند إضافتها',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.only(bottom: 20),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 18,
                        childAspectRatio: 0.62,
                      ),
                      itemCount: animeList.length,
                      itemBuilder: (context, index) {
                        return BrowseAnimeCard(anime: animeList[index]);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class BrowseAnimeCard extends StatelessWidget {
  final Anime anime;

  const BrowseAnimeCard({super.key, required this.anime});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: SizedBox(
              width: double.infinity,
              child: Image.network(
                anime.image,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) {
                  return Container(
                    color: Theme.of(context).colorScheme.surfaceContainer,
                    child: const Icon(Icons.broken_image_outlined, size: 35),
                  );
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          anime.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 3),
        Text(
          anime.type,
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

// ============================================================
// صفحة الحسابات
// ============================================================

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  AccountUser? user;
  bool loading = true;
  bool working = false;

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  Future<void> _loadUser() async {
    try {
      final restored = await LocalAccountService.instance.restoreSession();

      if (!mounted) return;

      setState(() {
        user = restored;
        loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => loading = false);
    }
  }

  Future<void> _openAuthentication({required bool register}) async {
    final result = await Navigator.push<AccountUser>(
      context,
      MaterialPageRoute(
        builder: (_) => AuthPage(register: register),
      ),
    );

    if (!mounted || result == null) return;

    setState(() => user = result);
  }

  Future<void> _pickAvatar() async {
    if (user == null || working) return;

    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        withData: true,
      );

      if (result == null || result.files.isEmpty) return;

      final bytes = result.files.first.bytes;

      if (bytes == null) {
        _message('تعذر قراءة الصورة');
        return;
      }

      if (bytes.length > 5 * 1024 * 1024) {
        _message('حجم الصورة يجب ألا يتجاوز 5 ميجابايت');
        return;
      }

      setState(() => working = true);

      final updated = await LocalAccountService.instance.updateAvatar(
        user!.id,
        bytes,
      );

      if (!mounted) return;

      setState(() => user = updated);
      _message('تم تحديث الصورة الشخصية بنجاح');
    } catch (error) {
      if (mounted) _message(_cleanError(error));
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> _editName() async {
    if (user == null || working) return;

    final controller = TextEditingController(text: user!.name);

    final lastChanged = user!.nameChangedAt == null
        ? null
        : DateTime.tryParse(user!.nameChangedAt!);

    final canChange = lastChanged == null ||
        !DateTime.now().isBefore(
          lastChanged.add(const Duration(days: 7)),
        );

    if (!canChange) {
      final nextAllowed = lastChanged!.add(const Duration(days: 7));
      final remaining = nextAllowed.difference(DateTime.now());

      _message(
        remaining.inDays > 0
            ? 'يمكنك تغيير الاسم بعد ${remaining.inDays} يوم و${remaining.inHours % 24} ساعة'
            : 'يمكنك تغيير الاسم بعد ${remaining.inHours} ساعة',
      );

      controller.dispose();
      return;
    }

    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('تغيير الاسم'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'يمكنك تغيير اسمك مرة واحدة كل 7 أيام.',
                style: TextStyle(fontSize: 12, color: Colors.grey),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                autofocus: true,
                maxLength: 30,
                decoration: const InputDecoration(
                  labelText: 'الاسم الجديد',
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.person_outline),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext, controller.text.trim());
              },
              child: const Text('حفظ'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (newName == null || newName.isEmpty) return;

    setState(() => working = true);

    try {
      final updated = await LocalAccountService.instance.updateName(
        user!.id,
        newName,
      );

      if (!mounted) return;

      setState(() => user = updated);
      _message('تم تغيير اسمك بنجاح');
    } catch (error) {
      if (mounted) _message(_cleanError(error));
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل الخروج'),
        content: const Text('هل تريد تسجيل الخروج من حسابك على هذا الجهاز؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تسجيل الخروج'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    await LocalAccountService.instance.logout();

    if (!mounted) return;
    setState(() => user = null);
  }

  Future<void> _exportBackup() async {
    setState(() => working = true);

    try {
      final path = await LocalAccountService.instance.exportBackup();

      if (!mounted) return;

      if (path != null) {
        _message('تم حفظ النسخة الاحتياطية');
      }
    } catch (error) {
      if (mounted) _message(_cleanError(error));
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  Future<void> _importBackup() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('استعادة نسخة احتياطية'),
        content: const Text(
          'تنبيه: ستُستبدل الحسابات الموجودة حالياً في هذا الجهاز '
          'بالحسابات الموجودة داخل ملف النسخة الاحتياطية.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('متابعة'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => working = true);

    try {
      await LocalAccountService.instance.importBackup();
      final restored = await LocalAccountService.instance.restoreSession();

      if (!mounted) return;

      setState(() => user = restored);
      _message('تمت استعادة النسخة الاحتياطية بنجاح');
    } catch (error) {
      if (mounted) _message(_cleanError(error));
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  String _cleanError(Object error) {
    return error.toString().replaceFirst('Exception: ', '');
  }

  void _message(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 24, 18, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'حسابي',
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'إدارة حسابك وإعدادات التطبيق',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 28),
            _accountCard(),
            const SizedBox(height: 30),
            const Text(
              'الإعدادات',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 13),
            _themeCard(),
            const SizedBox(height: 25),
            const Text(
              'النسخ الاحتياطي',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 13),
            _backupCard(),
            const SizedBox(height: 25),
            const Text(
              'معلومات التطبيق',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 13),
            _informationCard(),
            const SizedBox(height: 25),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.orange.withValues(alpha: 0.35),
                ),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.warning_amber_rounded, color: Colors.orange),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'تنبيه مهم: الحسابات محفوظة على هذا الجهاز فقط. '
                      'حذف التطبيق أو مسح بياناته قد يؤدي إلى فقدان '
                      'الحسابات. أنشئ نسخة احتياطية واحتفظ بها في مكان آمن.',
                      style: TextStyle(fontSize: 12, height: 1.6),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 25),
            Center(
              child: Text(
                'Anime Zone',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: 5),
            const Center(
              child: Text(
                'Your Anime World',
                style: TextStyle(color: Colors.grey, fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _accountCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(18),
      ),
      child: loading
          ? const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            )
          : user == null
              ? Column(
                  children: [
                    _avatar(),
                    const SizedBox(height: 13),
                    const Text(
                      'مرحباً بك في Anime Zone',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'أنشئ حساباً أو سجّل الدخول للمتابعة',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        onPressed: () => _openAuthentication(register: true),
                        child: const Text('إنشاء حساب'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton(
                        onPressed: () => _openAuthentication(register: false),
                        child: const Text('تسجيل الدخول'),
                      ),
                    ),
                  ],
                )
              : Column(
                  children: [
                    _avatar(),
                    const SizedBox(height: 13),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            user!.name,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        IconButton(
                          onPressed: working ? null : _editName,
                          tooltip: 'تغيير الاسم',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.edit_rounded,
                            size: 19,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '@${user!.username}',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      user!.email,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 20),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: OutlinedButton.icon(
                        onPressed: _logout,
                        icon: const Icon(Icons.logout_rounded),
                        label: const Text('تسجيل الخروج'),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _avatar() {
    final hasImage = user?.avatar != null && user!.avatar!.isNotEmpty;

    return Center(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primary.withValues(
                    alpha: 0.12,
                  ),
              shape: BoxShape.circle,
              border: Border.all(
                color: Theme.of(context).colorScheme.primary.withValues(
                      alpha: 0.45,
                    ),
                width: 2,
              ),
            ),
            child: ClipOval(
              child: hasImage
                  ? Image.memory(
                      base64Decode(user!.avatar!),
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => _defaultAvatar(),
                    )
                  : _defaultAvatar(),
            ),
          ),
          if (user != null)
            Positioned(
              bottom: -2,
              left: -3,
              child: Material(
                color: Theme.of(context).colorScheme.primary,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: working ? null : _pickAvatar,
                  customBorder: const CircleBorder(),
                  child: const SizedBox(
                    width: 32,
                    height: 32,
                    child: Icon(
                      Icons.camera_alt_rounded,
                      size: 17,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _defaultAvatar() {
    return Icon(
      Icons.person_outline_rounded,
      size: 43,
      color: Theme.of(context).colorScheme.primary,
    );
  }

  Widget _themeCard() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.palette_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                const Text(
                  'المظهر',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ],
            ),
            const SizedBox(height: 15),
            Row(
              children: [
                Expanded(
                  child: _ThemeOption(
                    title: 'فاتح',
                    icon: Icons.light_mode_outlined,
                    selected: AppTheme.mode.value == ThemeMode.light,
                    onTap: () => AppTheme.mode.value = ThemeMode.light,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _ThemeOption(
                    title: 'داكن',
                    icon: Icons.dark_mode_outlined,
                    selected: AppTheme.mode.value == ThemeMode.dark,
                    onTap: () => AppTheme.mode.value = ThemeMode.dark,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => AppTheme.mode.value = ThemeMode.system,
                icon: const Icon(Icons.settings_suggest_outlined, size: 18),
                label: const Text('حسب إعدادات الجهاز'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _backupCard() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        children: [
          ListTile(
            leading: Icon(
              Icons.upload_file_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: const Text('تصدير نسخة احتياطية'),
            subtitle: const Text('حفظ بيانات الحسابات في ملف'),
            trailing: const Icon(Icons.arrow_back_ios_new_rounded, size: 15),
            onTap: working ? null : _exportBackup,
          ),
          Divider(
            height: 1,
            indent: 16,
            endIndent: 16,
            color: Theme.of(context).dividerColor,
          ),
          ListTile(
            leading: Icon(
              Icons.restore_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: const Text('استعادة نسخة احتياطية'),
            subtitle: const Text('استرجاع الحسابات من ملف سابق'),
            trailing: const Icon(Icons.arrow_back_ios_new_rounded, size: 15),
            onTap: working ? null : _importBackup,
          ),
          if (working)
            const Padding(
              padding: EdgeInsets.all(12),
              child: LinearProgressIndicator(),
            ),
        ],
      ),
    );
  }

  Widget _informationCard() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        children: [
          ListTile(
            leading: Icon(
              Icons.mail_outline_rounded,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: const Text('اتصل بنا', style: TextStyle(fontSize: 14)),
            trailing: const Icon(Icons.arrow_back_ios_new_rounded, size: 15),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('سيتم إعداد صفحة التواصل لاحقاً'),
                ),
              );
            },
          ),
          Divider(
            height: 1,
            indent: 16,
            endIndent: 16,
            color: Theme.of(context).dividerColor,
          ),
          const ListTile(
            leading: Icon(Icons.info_outline_rounded),
            title: Text('إصدار التطبيق', style: TextStyle(fontSize: 14)),
            trailing: Text(
              '1.0',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// شاشة إنشاء الحساب وتسجيل الدخول
// ============================================================

class AuthPage extends StatefulWidget {
  final bool register;

  const AuthPage({super.key, required this.register});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final formKey = GlobalKey<FormState>();

  final nameController = TextEditingController();
  final usernameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  late bool isRegister;
  bool obscurePassword = true;
  bool working = false;

  @override
  void initState() {
    super.initState();
    isRegister = widget.register;
  }

  @override
  void dispose() {
    nameController.dispose();
    usernameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  String? _validateName(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'يرجى إدخال الاسم';
    }

    if (value.trim().length < 2) {
      return 'الاسم قصير جداً';
    }

    return null;
  }

  String? _validateUsername(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'يرجى إدخال اسم المستخدم';
    }

    final username = value.trim();

    if (username.length < 3 || username.length > 20) {
      return 'اسم المستخدم يجب أن يكون بين 3 و20 حرفاً';
    }

    if (!RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(username)) {
      return 'استخدم الأحرف الإنجليزية والأرقام والشرطة السفلية فقط';
    }

    return null;
  }

  String? _validateEmail(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'يرجى إدخال البريد الإلكتروني';
    }

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
        .hasMatch(value.trim())) {
      return 'البريد الإلكتروني غير صالح';
    }

    return null;
  }

  String? _validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'يرجى إدخال كلمة المرور';
    }

    if (value.length < 8) {
      return 'كلمة المرور يجب أن تكون 8 أحرف على الأقل';
    }

    return null;
  }

  Future<void> _submit() async {
    if (!formKey.currentState!.validate()) return;

    setState(() => working = true);

    try {
      final AccountUser result;

      if (isRegister) {
        result = await LocalAccountService.instance.register(
          name: nameController.text,
          username: usernameController.text,
          email: emailController.text,
          password: passwordController.text,
        );
      } else {
        result = await LocalAccountService.instance.login(
          identifier: emailController.text,
          password: passwordController.text,
        );
      }

      if (!mounted) return;

      Navigator.pop(context, result);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error.toString().replaceFirst('Exception: ', ''),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(isRegister ? 'إنشاء حساب' : 'تسجيل الدخول'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Form(
              key: formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 75,
                    height: 75,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.person_outline_rounded,
                      size: 40,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    isRegister ? 'أنشئ حسابك الجديد' : 'مرحباً بعودتك',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isRegister
                        ? 'أدخل بياناتك لإنشاء حساب على هذا الجهاز'
                        : 'أدخل بريدك الإلكتروني أو اسم المستخدم',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 30),
                  if (isRegister) ...[
                    TextFormField(
                      controller: nameController,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'الاسم',
                        prefixIcon: Icon(Icons.person_outline),
                        border: OutlineInputBorder(),
                      ),
                      validator: _validateName,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: usernameController,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'اسم المستخدم',
                        hintText: 'مثال: anime_user',
                        prefixIcon: Icon(Icons.alternate_email_rounded),
                        border: OutlineInputBorder(),
                      ),
                      validator: _validateUsername,
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextFormField(
                    controller: emailController,
                    keyboardType: isRegister
                        ? TextInputType.emailAddress
                        : TextInputType.text,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: isRegister
                          ? 'البريد الإلكتروني'
                          : 'البريد الإلكتروني أو اسم المستخدم',
                      prefixIcon: const Icon(Icons.email_outlined),
                      border: const OutlineInputBorder(),
                    ),
                    validator: isRegister
                        ? _validateEmail
                        : (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'يرجى إدخال البريد أو اسم المستخدم';
                            }
                            return null;
                          },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: passwordController,
                    obscureText: obscurePassword,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'كلمة المرور',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        onPressed: () {
                          setState(() => obscurePassword = !obscurePassword);
                        },
                        icon: Icon(
                          obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                      border: const OutlineInputBorder(),
                    ),
                    validator: _validatePassword,
                  ),
                  if (isRegister) ...[
                    const SizedBox(height: 10),
                    Text(
                      'يجب أن تتكون كلمة المرور من 8 أحرف على الأقل.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  const SizedBox(height: 25),
                  SizedBox(
                    height: 50,
                    child: FilledButton(
                      onPressed: working ? null : _submit,
                      child: working
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              isRegister ? 'إنشاء الحساب' : 'تسجيل الدخول',
                            ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  TextButton(
                    onPressed: working
                        ? null
                        : () {
                            setState(() {
                              isRegister = !isRegister;
                              formKey.currentState?.reset();
                            });
                          },
                    child: Text(
                      isRegister
                          ? 'لديك حساب بالفعل؟ سجّل الدخول'
                          : 'ليس لديك حساب؟ أنشئ حساباً',
                    ),
                  ),
                  const SizedBox(height: 18),
                  if (isRegister)
                    Text(
                      'الحساب محلي ومحفوظ على هذا الجهاز فقط.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ============================================================
// خيارات المظهر
// ============================================================

class _ThemeOption extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeOption({
    required this.title,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: selected
              ? primary.withValues(alpha: 0.10)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? primary : Theme.of(context).dividerColor,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(icon, color: selected ? primary : null, size: 24),
            const SizedBox(height: 7),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                color: selected ? primary : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AdminDashboardPage extends StatelessWidget {
  const AdminDashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'لوحة الإدارة',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'مرحباً بك في لوحة الإدارة',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'إدارة محتوى Anime Zone ومستخدمي التطبيق',
                style: TextStyle(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 24),

              const Text(
                'الإحصائيات',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 13),

              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.45,
                children: const [
                  _AdminStatCard(
                    title: 'إجمالي المستخدمين',
                    value: '—',
                    icon: Icons.people_alt_outlined,
                  ),
                  _AdminStatCard(
                    title: 'المستخدمون النشطون',
                    value: '—',
                    icon: Icons.person_outline,
                  ),
                  _AdminStatCard(
                    title: 'إجمالي الأنميات',
                    value: '—',
                    icon: Icons.movie_outlined,
                  ),
                  _AdminStatCard(
                    title: 'المواسم والحلقات',
                    value: '—',
                    icon: Icons.video_library_outlined,
                  ),
                  _AdminStatCard(
                    title: 'إجمالي المشاهدات',
                    value: '—',
                    icon: Icons.visibility_outlined,
                  ),
                  _AdminStatCard(
                    title: 'الأكثر مشاهدة',
                    value: '—',
                    icon: Icons.trending_up_rounded,
                  ),
                ],
              ),

              const SizedBox(height: 28),

              const Text(
                'إدارة التطبيق',
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 13),

              const _AdminMenuItem(
                icon: Icons.movie_creation_outlined,
                title: 'إدارة الأنميات',
                subtitle: 'إضافة وتعديل وحذف الأنميات',
              ),
              const _AdminMenuItem(
                icon: Icons.video_library_outlined,
                title: 'المواسم والحلقات',
                subtitle: 'إدارة المواسم وإضافة الحلقات',
              ),
              const _AdminMenuItem(
                icon: Icons.cloud_upload_outlined,
                title: 'رفع الفيديوهات',
                subtitle: 'رفع ملفات الحلقات وإدارتها',
              ),
              const _AdminMenuItem(
                icon: Icons.schedule_outlined,
                title: 'جدولة الحلقات',
                subtitle: 'تحديد مواعيد نشر الحلقات',
              ),
              const _AdminMenuItem(
                icon: Icons.people_outline_rounded,
                title: 'إدارة المستخدمين',
                subtitle: 'عرض الحسابات وإدارة الحظر',
              ),
              const _AdminMenuItem(
                icon: Icons.notifications_outlined,
                title: 'الإشعارات',
                subtitle: 'إرسال إشعارات لجميع المستخدمين',
              ),
              const _AdminMenuItem(
                icon: Icons.comment_outlined,
                title: 'التعليقات والتقييمات',
                subtitle: 'مراجعة التعليقات والتقييمات',
              ),
              const _AdminMenuItem(
                icon: Icons.category_outlined,
                title: 'التصنيفات والحالات',
                subtitle: 'إدارة أنواع الأنمي وحالاته',
              ),
              const _AdminMenuItem(
                icon: Icons.lightbulb_outline_rounded,
                title: 'طلبات الأنمي',
                subtitle: 'مراجعة اقتراحات المستخدمين',
              ),
              const _AdminMenuItem(
                icon: Icons.report_gmailerrorred_outlined,
                title: 'البلاغات والمشكلات',
                subtitle: 'متابعة البلاغات والمشكلات',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AdminStatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;

  const _AdminStatCard({
    required this.title,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Icon(icon, color: scheme.primary, size: 25),
          Text(
            value,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminMenuItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _AdminMenuItem({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 15,
          vertical: 5,
        ),
        leading: Container(
          width: 43,
          height: 43,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: scheme.primary),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(fontSize: 11),
        ),
        trailing: const Icon(
          Icons.arrow_back_ios_new_rounded,
          size: 15,
        ),
        onTap: () {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$title — سيتم تنفيذ القسم')),
          );
        },
      ),
    );
  }
}

class AdminAccessService {
  static Future<bool> verifyAdmin({
    required String email,
    required String password,
  }) async {
    try {
      final supabase = Supabase.instance.client;

      final response = await supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );

      final userId = response.user?.id;
      if (userId == null) return false;

      final profile = await supabase
          .from('profiles')
          .select('role')
          .eq('id', userId)
          .maybeSingle();

      return profile?['role'] == 'admin';
    } catch (e) {
      return false;
    }
  }
}

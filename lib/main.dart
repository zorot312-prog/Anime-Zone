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
// ============================================================
// قسم الأنمي المميز
// ============================================================

class FeaturedSection extends StatelessWidget {
  const FeaturedSection({super.key});

  @override
  Widget build(BuildContext context) {
    if (featuredAnime.isEmpty) {
      return const EmptyFeatured();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'أنمي مميز',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 210,
          child: PageView.builder(
            itemCount: featuredAnime.length,
            controller: PageController(viewportFraction: 0.92),
            itemBuilder: (context, index) {
              return FeaturedCard(anime: featuredAnime[index]);
            },
          ),
        ),
      ],
    );
  }
}

class EmptyFeatured extends StatelessWidget {
  const EmptyFeatured({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 190,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.movie_creation_outlined,
            size: 42,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 12),
          const Text(
            'لا توجد أنميات مميزة حالياً',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class FeaturedCard extends StatelessWidget {
  final Anime anime;

  const FeaturedCard({
    super.key,
    required this.anime,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        image: anime.image.isNotEmpty
            ? DecorationImage(
                image: NetworkImage(anime.image),
                fit: BoxFit.cover,
              )
            : null,
      ),
      child: Container(
        alignment: Alignment.bottomRight,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Color(0xE6000000),
            ],
          ),
        ),
        child: Text(
          anime.title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

// ============================================================
// أقسام الأنمي
// ============================================================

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
                  fontSize: 18,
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
        const SizedBox(height: 12),
        if (animeList.isEmpty)
          Container(
            height: 110,
            width: double.infinity,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              'لا توجد أنميات حالياً',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          )
        else
          SizedBox(
            height: 205,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: animeList.length,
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

  const AnimePosterCard({
    super.key,
    required this.anime,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 125,
      margin: const EdgeInsets.only(left: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: double.infinity,
                child: anime.image.isNotEmpty
                    ? Image.network(
                        anime.image,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) {
                          return _placeholder(context);
                        },
                      )
                    : _placeholder(context),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            anime.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _placeholder(BuildContext context) {
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: const Icon(
        Icons.image_not_supported_outlined,
        size: 30,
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

  String searchQuery = '';

  List<Anime> get allAnime => [
        ...featuredAnime,
        ...latestEpisodes,
        ...seasonalAnime,
        ...completedAnime,
        ...upcomingAnime,
      ];

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filteredAnime = allAnime.where((anime) {
      return anime.title.toLowerCase().contains(
            searchQuery.toLowerCase(),
          );
    }).toList();

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
            child: TextField(
              controller: searchController,
              onChanged: (value) {
                setState(() => searchQuery = value);
              },
              decoration: InputDecoration(
                hintText: 'ابحث عن أنمي...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: searchQuery.isNotEmpty
                    ? IconButton(
                        onPressed: () {
                          searchController.clear();
                          setState(() => searchQuery = '');
                        },
                        icon: const Icon(Icons.close),
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
          Expanded(
            child: filteredAnime.isEmpty
                ? Center(
                    child: Text(
                      searchQuery.isEmpty
                          ? 'لا توجد أنميات حالياً'
                          : 'لا توجد نتائج للبحث',
                      style: TextStyle(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant,
                      ),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      childAspectRatio: 0.58,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 16,
                    ),
                    itemCount: filteredAnime.length,
                    itemBuilder: (context, index) {
                      return BrowseAnimeCard(
                        anime: filteredAnime[index],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class BrowseAnimeCard extends StatelessWidget {
  final Anime anime;

  const BrowseAnimeCard({
    super.key,
    required this.anime,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: double.infinity,
              child: anime.image.isNotEmpty
                  ? Image.network(
                      anime.image,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) {
                        return Container(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                          child: const Icon(
                            Icons.image_not_supported_outlined,
                          ),
                        );
                      },
                    )
                  : Container(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      child: const Icon(
                        Icons.image_not_supported_outlined,
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          anime.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}
// ============================================================
// صفحة الحساب
// ============================================================

class AccountPage extends StatefulWidget {
  const AccountPage({super.key});

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> {
  AccountUser? currentUser;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _loadAccount();
  }

  Future<void> _loadAccount() async {
    final user = await LocalAccountService.instance.restoreSession();

    if (!mounted) return;

    setState(() {
      currentUser = user;
      loading = false;
    });
  }

  Future<void> _openAuthPage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const AuthPage(),
      ),
    );

    _loadAccount();
  }

  Future<void> _logout() async {
    await LocalAccountService.instance.logout();

    if (!mounted) return;

    setState(() {
      currentUser = null;
    });
  }

  Future<void> _changeAvatar() async {
    if (currentUser == null) return;

    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );

    if (result == null || result.files.isEmpty) return;

    final bytes = result.files.first.bytes;

    if (bytes == null) return;

    try {
      final updated = await LocalAccountService.instance.updateAvatar(
        currentUser!.id,
        bytes,
      );

      if (!mounted) return;

      setState(() => currentUser = updated);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تحديث الصورة الشخصية')),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  Future<void> _changeName() async {
    if (currentUser == null) return;

    final controller = TextEditingController(
      text: currentUser!.name,
    );

    final newName = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('تغيير الاسم'),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 30,
            decoration: const InputDecoration(
              labelText: 'الاسم الجديد',
              border: OutlineInputBorder(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(context, controller.text.trim());
              },
              child: const Text('حفظ'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (newName == null || newName.isEmpty) return;

    try {
      final updated = await LocalAccountService.instance.updateName(
        currentUser!.id,
        newName,
      );

      if (!mounted) return;

      setState(() => currentUser = updated);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم تغيير الاسم بنجاح')),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  Future<void> _exportBackup() async {
    try {
      await LocalAccountService.instance.exportBackup();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إنشاء النسخة الاحتياطية')),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  Future<void> _importBackup() async {
    try {
      await LocalAccountService.instance.importBackup();

      await _loadAccount();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم استيراد النسخة الاحتياطية')),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Center(
        child: CircularProgressIndicator(),
      );
    }

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text(
            'حسابي',
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 22),
          if (currentUser == null)
            _guestCard()
          else
            _accountCard(),
          const SizedBox(height: 12),
          _adminLoginButton(),
          const SizedBox(height: 30),
          const Text(
            'الإعدادات',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          _settingsCard(),
          const SizedBox(height: 25),
          const Text(
            'النسخ الاحتياطي',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          _backupCard(),
          const SizedBox(height: 25),
          if (currentUser != null)
            SizedBox(
              height: 48,
              child: OutlinedButton.icon(
                onPressed: _logout,
                icon: const Icon(Icons.logout_rounded),
                label: const Text('تسجيل الخروج'),
              ),
            ),
          const SizedBox(height: 30),
          Center(
            child: Text(
              'Anime Zone',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _adminLoginButton() {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const AdminLoginPage(),
            ),
          );
        },
        icon: const Icon(Icons.admin_panel_settings_outlined),
        label: const Text('دخول الإدارة'),
      ),
    );
  }

  Widget _guestCard() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          const CircleAvatar(
            radius: 34,
            child: Icon(Icons.person_outline_rounded, size: 35),
          ),
          const SizedBox(height: 14),
          const Text(
            'مرحباً بك في Anime Zone',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'سجّل الدخول للاستفادة من مزايا حسابك',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 18),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton(
              onPressed: _openAuthPage,
              child: const Text('تسجيل الدخول'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _accountCard() {
    final user = currentUser!;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: _changeAvatar,
                child: CircleAvatar(
                  radius: 32,
                  backgroundImage: user.avatar != null
                      ? MemoryImage(base64Decode(user.avatar!))
                      : null,
                  child: user.avatar == null
                      ? const Icon(Icons.person, size: 34)
                      : null,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '@${user.username}',
                      style: TextStyle(
                        color: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user.email,
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context)
                            .colorScheme
                            .onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: _changeName,
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('تغيير الصورة الشخصية'),
            trailing: const Icon(Icons.chevron_left),
            onTap: _changeAvatar,
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.edit_outlined),
            title: const Text('تغيير الاسم'),
            trailing: const Icon(Icons.chevron_left),
            onTap: _changeName,
          ),
        ],
      ),
    );
  }

  Widget _settingsCard() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('المظهر'),
            subtitle: const Text('تغيير الوضع الفاتح أو الداكن'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () {
              showModalBottomSheet(
                context: context,
                builder: (context) {
                  return SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Padding(
                          padding: EdgeInsets.all(18),
                          child: Text(
                            'اختيار المظهر',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        _ThemeOption(
                          title: 'فاتح',
                          icon: Icons.light_mode_outlined,
                          mode: ThemeMode.light,
                        ),
                        _ThemeOption(
                          title: 'داكن',
                          icon: Icons.dark_mode_outlined,
                          mode: ThemeMode.dark,
                        ),
                        _ThemeOption(
                          title: 'حسب النظام',
                          icon: Icons.settings_brightness_outlined,
                          mode: ThemeMode.system,
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _backupCard() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.upload_file_outlined),
            title: const Text('تصدير نسخة احتياطية'),
            trailing: const Icon(Icons.chevron_left),
            onTap: _exportBackup,
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: const Text('استيراد نسخة احتياطية'),
            trailing: const Icon(Icons.chevron_left),
            onTap: _importBackup,
          ),
        ],
      ),
    );
  }
}

// ============================================================
// صفحة تسجيل الدخول وإنشاء الحساب المحلي
// ============================================================

class AuthPage extends StatefulWidget {
  const AuthPage({super.key});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final formKey = GlobalKey<FormState>();

  final nameController = TextEditingController();
  final usernameController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool isLogin = true;
  bool obscurePassword = true;
  bool working = false;

  @override
  void dispose() {
    nameController.dispose();
    usernameController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!formKey.currentState!.validate() || working) return;

    setState(() => working = true);

    try {
      if (isLogin) {
        await LocalAccountService.instance.login(
          identifier: emailController.text.trim(),
          password: passwordController.text,
        );
      } else {
        await LocalAccountService.instance.register(
          name: nameController.text.trim(),
          username: usernameController.text.trim(),
          email: emailController.text.trim(),
          password: passwordController.text,
        );
      }

      if (!mounted) return;

      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error.toString())),
      );
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(isLogin ? 'تسجيل الدخول' : 'إنشاء حساب'),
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
                  const Icon(
                    Icons.person_outline_rounded,
                    size: 65,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    isLogin ? 'مرحباً بعودتك' : 'إنشاء حساب جديد',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 25),
                  if (!isLogin) ...[
                    TextFormField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'الاسم',
                        prefixIcon: Icon(Icons.person_outline),
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'يرجى إدخال الاسم';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 15),
                    TextFormField(
                      controller: usernameController,
                      decoration: const InputDecoration(
                        labelText: 'اسم المستخدم',
                        prefixIcon: Icon(Icons.alternate_email),
                        border: OutlineInputBorder(),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'يرجى إدخال اسم المستخدم';
                        }
                        if (value.trim().length < 3) {
                          return 'اسم المستخدم قصير جداً';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 15),
                  ],
                  TextFormField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'البريد الإلكتروني أو اسم المستخدم',
                      prefixIcon: Icon(Icons.email_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'يرجى إدخال البريد الإلكتروني أو اسم المستخدم';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 15),
                  TextFormField(
                    controller: passwordController,
                    obscureText: obscurePassword,
                    decoration: InputDecoration(
                      labelText: 'كلمة المرور',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        onPressed: () {
                          setState(() {
                            obscurePassword = !obscurePassword;
                          });
                        },
                        icon: Icon(
                          obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                      border: const OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'يرجى إدخال كلمة المرور';
                      }
                      if (!isLogin && value.length < 6) {
                        return 'كلمة المرور يجب أن تكون 6 أحرف على الأقل';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 24),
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
                              isLogin ? 'تسجيل الدخول' : 'إنشاء الحساب',
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () {
                      setState(() => isLogin = !isLogin);
                    },
                    child: Text(
                      isLogin
                          ? 'ليس لديك حساب؟ إنشاء حساب جديد'
                          : 'لديك حساب بالفعل؟ تسجيل الدخول',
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
  final ThemeMode mode;

  const _ThemeOption({
    required this.title,
    required this.icon,
    required this.mode,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: AppTheme.mode.value == mode
          ? const Icon(Icons.check_circle, color: Colors.blue)
          : null,
      onTap: () {
        AppTheme.mode.value = mode;
        Navigator.pop(context);
      },
    );
  }
}
// ============================================================
// تسجيل دخول الإدارة
// ============================================================

class AdminLoginPage extends StatefulWidget {
  const AdminLoginPage({super.key});

  @override
  State<AdminLoginPage> createState() => _AdminLoginPageState();
}

class _AdminLoginPageState extends State<AdminLoginPage> {
  final formKey = GlobalKey<FormState>();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  bool obscurePassword = true;
  bool working = false;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!formKey.currentState!.validate() || working) return;

    setState(() => working = true);

    try {
      final success = await AdminAccessService.verifyAdmin(
        email: emailController.text.trim(),
        password: passwordController.text,
      );

      if (!mounted) return;

      if (success) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => const AdminDashboardPage(),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'بيانات الدخول غير صحيحة أو لا تملك صلاحية الإدارة',
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('حدث خطأ أثناء تسجيل الدخول'),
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
        title: const Text('دخول الإدارة'),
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
                    width: 85,
                    height: 85,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.admin_panel_settings_outlined,
                      size: 43,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'تسجيل دخول الإدارة',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'سجّل الدخول باستخدام حساب المدير',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 30),
                  TextFormField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'البريد الإلكتروني',
                      prefixIcon: Icon(Icons.email_outlined),
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'يرجى إدخال البريد الإلكتروني';
                      }
                      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                          .hasMatch(value.trim())) {
                        return 'البريد الإلكتروني غير صالح';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: passwordController,
                    obscureText: obscurePassword,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) => _login(),
                    decoration: InputDecoration(
                      labelText: 'كلمة المرور',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        onPressed: () {
                          setState(() {
                            obscurePassword = !obscurePassword;
                          });
                        },
                        icon: Icon(
                          obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                      border: const OutlineInputBorder(),
                    ),
                    validator: (value) {
                      if (value == null || value.isEmpty) {
                        return 'يرجى إدخال كلمة المرور';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 25),
                  SizedBox(
                    height: 50,
                    child: FilledButton(
                      onPressed: working ? null : _login,
                      child: working
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('تسجيل دخول الإدارة'),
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
// لوحة تحكم الإدارة
// ============================================================

class AdminDashboardPage extends StatelessWidget {
  const AdminDashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة تحكم الإدارة'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            const Text(
              'مرحباً بك في لوحة الإدارة',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'إدارة محتوى Anime Zone',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 22),
            const GridView(
              shrinkWrap: true,
              physics: NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 1.45,
              ),
              children: [
                _AdminStatCard(
                  title: 'الأنميات',
                  value: '0',
                  icon: Icons.movie_outlined,
                ),
                _AdminStatCard(
                  title: 'الحلقات',
                  value: '0',
                  icon: Icons.video_library_outlined,
                ),
                _AdminStatCard(
                  title: 'المستخدمون',
                  value: '0',
                  icon: Icons.people_outline,
                ),
                _AdminStatCard(
                  title: 'التعليقات',
                  value: '0',
                  icon: Icons.comment_outlined,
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
            const SizedBox(height: 12),
            _AdminMenuItem(
              title: 'إدارة الأنميات',
              subtitle: 'إضافة وتعديل وحذف الأنميات',
              icon: Icons.movie_creation_outlined,
              onTap: () {},
            ),
            _AdminMenuItem(
              title: 'إدارة الحلقات',
              subtitle: 'إضافة الحلقات وإدارة الفيديوهات',
              icon: Icons.video_library_outlined,
              onTap: () {},
            ),
            _AdminMenuItem(
              title: 'إدارة المستخدمين',
              subtitle: 'عرض وإدارة حسابات المستخدمين',
              icon: Icons.people_outline,
              onTap: () {},
            ),
            _AdminMenuItem(
              title: 'إدارة التعليقات',
              subtitle: 'مراجعة تعليقات المستخدمين',
              icon: Icons.comment_outlined,
              onTap: () {},
            ),
            _AdminMenuItem(
              title: 'الإعدادات',
              subtitle: 'إعدادات التطبيق والإدارة',
              icon: Icons.settings_outlined,
              onTap: () {},
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================
// بطاقات إحصائيات الإدارة
// ============================================================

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
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            size: 25,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: const TextStyle(
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================
// عناصر قائمة الإدارة
// ============================================================

class _AdminMenuItem extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const _AdminMenuItem({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: Icon(
          icon,
          color: Theme.of(context).colorScheme.primary,
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_left),
        onTap: onTap,
      ),
    );
  }
}

// ============================================================
// التحقق من صلاحية المدير عبر Supabase
// ============================================================

class AdminAccessService {
  AdminAccessService._();

  static final SupabaseClient _supabase = Supabase.instance.client;

  static Future<bool> verifyAdmin({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _supabase.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );

      final user = response.user;

      if (user == null) return false;

      final profile = await _supabase
          .from('profiles')
          .select('role')
          .eq('id', user.id)
          .maybeSingle();

      if (profile == null || profile['role'] != 'admin') {
        await _supabase.auth.signOut();
        return false;
      }

      return true;
    } catch (_) {
      return false;
    }
  }
}

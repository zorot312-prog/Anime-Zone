
import 'dart:async';
import 'package:flutter/material.dart';

void main() {
  runApp(const AnimeZoneApp());
}

// إعداد المظهر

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

// التنقل الرئيسي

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

// الصفحة الرئيسية - دون تغيير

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
            backgroundColor:
                Theme.of(context).scaffoldBackgroundColor,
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
                icon: const Icon(
                  Icons.notifications_none_rounded,
                ),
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
      timer = Timer.periodic(
        const Duration(seconds: 4),
        (_) {
          if (!controller.hasClients) return;

          currentPage = (currentPage + 1) % featuredAnime.length;

          controller.animateToPage(
            currentPage,
            duration: const Duration(milliseconds: 650),
            curve: Curves.easeInOut,
          );
        },
      );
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
          style: TextStyle(
            fontSize: 21,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 14),
        if (featuredAnime.isEmpty)
          const EmptyFeatured(),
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
                  return FeaturedCard(
                    anime: featuredAnime[index],
                  );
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
            Icon(
              Icons.movie_creation_outlined,
              size: 42,
              color: Colors.grey,
            ),
            SizedBox(height: 10),
            Text(
              'سيتم عرض أحدث الأنميات هنا',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
            SizedBox(height: 5),
            Text(
              'تابعنا لاكتشاف الإضافات الجديدة',
              style: TextStyle(
                color: Colors.grey,
                fontSize: 12,
              ),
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
                Icon(
                  Icons.video_library_outlined,
                  size: 30,
                  color: Colors.grey,
                ),
                SizedBox(height: 8),
                Text(
                  'لا توجد أعمال مضافة حالياً',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey,
                  ),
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
              separatorBuilder: (_, __) =>
                  const SizedBox(width: 12),
              itemBuilder: (context, index) {
                return AnimePosterCard(
                  anime: animeList[index],
                );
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
                  color: Theme.of(context)
                      .colorScheme.surfaceContainer,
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
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// صفحة التصفح - دون تغيير

class BrowsePage extends StatefulWidget {
  const BrowsePage({super.key});

  @override
  State<BrowsePage> createState() => _BrowsePageState();
}

class _BrowsePageState extends State<BrowsePage> {
  final TextEditingController searchController =
      TextEditingController();

  String selectedGenre = 'الكل';
  String selectedStatus = 'الكل';
  String selectedSort = 'الافتراضي';

  final List<String> genres = const [
    'الكل',
    'أكشن',
    'مغامرات',
    'كوميديا',
    'دراما',
    'خيال',
    'رومانسي',
    'رياضة',
    'رعب',
    'غموض',
    'إثارة',
  ];

  final List<String> statuses = const [
    'الكل',
    'مستمر',
    'مكتمل',
    'قادم',
  ];

  final List<String> sortOptions = const [
    'الافتراضي',
    'الاسم أ-ي',
    'الاسم ي-أ',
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
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              'اكتشف عالمك المفضل من الأنمي',
              style: TextStyle(
                color: Theme.of(context)
                    .colorScheme.onSurfaceVariant,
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
                fillColor: Theme.of(context)
                    .colorScheme.surfaceContainer,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 22),
            const Text(
              'التصنيفات',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: genres.length,
                separatorBuilder: (_, __) =>
                    const SizedBox(width: 8),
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
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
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
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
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
                          child: Text(
                            sort,
                            overflow: TextOverflow.ellipsis,
                          ),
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
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '${animeList.length} أنمي',
                  style: const TextStyle(
                    color: Colors.grey,
                    fontSize: 13,
                  ),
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
                            color: Theme.of(context)
                                .colorScheme.onSurfaceVariant,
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
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                            ),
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
                        return BrowseAnimeCard(
                          anime: animeList[index],
                        );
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
            borderRadius: BorderRadius.circular(13),
            child: SizedBox(
              width: double.infinity,
              child: Image.network(
                anime.image,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) {
                  return Container(
                    color: Theme.of(context)
                        .colorScheme.surfaceContainer,
                    child: const Icon(
                      Icons.broken_image_outlined,
                      size: 35,
                    ),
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
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          anime.type,
          style: TextStyle(
            fontSize: 11,
            color: Theme.of(context)
                .colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

// صفحة حسابي - التصميم الجديد

class AccountPage extends StatelessWidget {
  const AccountPage({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 24, 18, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'حسابي',
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 6),

            Text(
              'إدارة حسابك وإعدادات التطبيق',
              style: TextStyle(
                color: Theme.of(context)
                    .colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),

            const SizedBox(height: 28),

            // بطاقة الحساب

            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme.primary
                          .withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.person_outline_rounded,
                      size: 39,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),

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
                    'سجّل الدخول للاستمتاع بتجربة متكاملة',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context)
                          .colorScheme.onSurfaceVariant,
                    ),
                  ),

                  const SizedBox(height: 20),

                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton(
                      onPressed: () {
                        _showMessage(
                          context,
                          'سيتم تجهيز إنشاء الحساب لاحقاً',
                        );
                      },
                      child: const Text('إنشاء حساب'),
                    ),
                  ),

                  const SizedBox(height: 10),

                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton(
                      onPressed: () {
                        _showMessage(
                          context,
                          'سيتم تجهيز تسجيل الدخول لاحقاً',
                        );
                      },
                      child: const Text('تسجيل الدخول'),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 30),

            const Text(
              'الإعدادات',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 13),

            // إعدادات المظهر

            Container(
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme.surfaceContainer,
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
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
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
                            selected: AppTheme.mode.value ==
                                ThemeMode.light,
                            onTap: () {
                              AppTheme.mode.value = ThemeMode.light;
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _ThemeOption(
                            title: 'داكن',
                            icon: Icons.dark_mode_outlined,
                            selected: AppTheme.mode.value ==
                                ThemeMode.dark,
                            onTap: () {
                              AppTheme.mode.value = ThemeMode.dark;
                            },
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 10),

                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          AppTheme.mode.value = ThemeMode.system;
                        },
                        icon: const Icon(
                          Icons.settings_suggest_outlined,
                          size: 18,
                        ),
                        label: const Text('حسب إعدادات الجهاز'),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 25),

            const Text(
              'معلومات التطبيق',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 13),

            Container(
              decoration: BoxDecoration(
                color: Theme.of(context)
                    .colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(15),
              ),
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.mail_outline_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    title: const Text(
                      'اتصل بنا',
                      style: TextStyle(fontSize: 14),
                    ),
                    trailing: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 15,
                    ),
                    onTap: () {
                      _showMessage(
                        context,
                        'سيتم إعداد صفحة التواصل لاحقاً',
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
                    title: Text(
                      'إصدار التطبيق',
                      style: TextStyle(fontSize: 14),
                    ),
                    trailing: Text(
                      '1.0',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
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
                  color: Theme.of(context)
                      .colorScheme.onSurfaceVariant,
                ),
              ),
            ),

            const SizedBox(height: 5),

            const Center(
              child: Text(
                'Your Anime World',
                style: TextStyle(
                  color: Colors.grey,
                  fontSize: 11,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}

// خيارات المظهر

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
            color: selected
                ? primary
                : Theme.of(context).dividerColor,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          children: [
            Icon(
              icon,
              color: selected ? primary : null,
              size: 24,
            ),
            const SizedBox(height: 7),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight:
                    selected ? FontWeight.bold : FontWeight.normal,
                color: selected ? primary : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

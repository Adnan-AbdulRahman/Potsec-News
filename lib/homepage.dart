// ─────────────────────────────────────────────────────────────────────────────
//  HOMEPAGE — NewsFlash  (Firebase Firestore edition)
//
//  Required packages (pubspec.yaml):
//    cloud_firestore: ^5.4.4
//    firebase_core: ^3.6.0   ← already initialised in main.dart
//
//  Firestore collection: "articles"
//  Fields written by Adminpage:
//    id          : String
//    title       : String
//    description : String
//    source      : String
//    author      : String
//    category    : String   (World | Tech | Sports | Business | Health | Science | Politics)
//    imageUrl    : String
//    isBreaking  : bool
//    publishedAt : Timestamp
//    timeAgo     : String
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:potsecnews/explore/explore.dart';

// ─────────────────────────────────────────────
//  DATA MODEL  (matches Adminpage → Firestore)
// ─────────────────────────────────────────────

class NewsArticle {
  final String id;
  final String title;
  final String description;
  final String source;
  final String author;
  final String category;
  final String imageUrl;
  final bool isBreaking;
  final DateTime publishedAt;
  bool isSaved;

  NewsArticle({
    required this.id,
    required this.title,
    required this.description,
    required this.source,
    required this.author,
    required this.category,
    required this.imageUrl,
    required this.isBreaking,
    required this.publishedAt,
    this.isSaved = false,
  });

  /// Live relative time string computed from publishedAt.
  String get timeAgo {
    final diff = DateTime.now().difference(publishedAt);
    if (diff.inSeconds < 60)  return 'Just now';
    if (diff.inMinutes < 60)  return '${diff.inMinutes}m ago';
    if (diff.inHours   < 24)  return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  factory NewsArticle.fromFirestore(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    return NewsArticle(
      id:          d['id']          as String?  ?? doc.id,
      title:       d['title']       as String?  ?? '',
      description: d['description'] as String?  ?? '',
      source:      d['source']      as String?  ?? '',
      author:      d['author']      as String?  ?? '',
      category:    d['category']    as String?  ?? 'World',
      imageUrl:    d['imageUrl']    as String?  ?? '',
      isBreaking:  d['isBreaking']  as bool?    ?? false,
      publishedAt: (d['publishedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}

// ─────────────────────────────────────────────
//  CATEGORIES
// ─────────────────────────────────────────────

class NewsCategory {
  final String name;
  final IconData icon;
  const NewsCategory({required this.name, required this.icon});
}

const List<NewsCategory> kCategories = [
  NewsCategory(name: 'All',      icon: Icons.grid_view_rounded),
  NewsCategory(name: 'World',    icon: Icons.public_rounded),
  NewsCategory(name: 'Tech',     icon: Icons.memory_rounded),
  NewsCategory(name: 'Sports',   icon: Icons.sports_soccer_rounded),
  NewsCategory(name: 'Business', icon: Icons.business_center_rounded),
  NewsCategory(name: 'Health',   icon: Icons.favorite_rounded),
  NewsCategory(name: 'Science',  icon: Icons.biotech_rounded),
  NewsCategory(name: 'Politics', icon: Icons.account_balance_rounded),
];

// ─────────────────────────────────────────────
//  THEME  (unchanged from original)
// ─────────────────────────────────────────────

class AppTheme {
  static const Color navy          = Color(0xFF0D1B2A);
  static const Color ink           = Color(0xFF1B2836);
  static const Color crimson       = Color(0xFFE63946);
  static const Color amber         = Color(0xFFFFA500);
  static const Color surface       = Color(0xFFF2F4F7);
  static const Color cardWhite     = Color(0xFFFFFFFF);
  static const Color textPrimary   = Color(0xFF1A202C);
  static const Color textSecondary = Color(0xFF718096);

  static const Map<String, Color> categoryColors = {
    'All'     : Color(0xFFE63946),
    'World'   : Color(0xFF2196F3),
    'Tech'    : Color(0xFF9C27B0),
    'Sports'  : Color(0xFF4CAF50),
    'Business': Color(0xFFFF9800),
    'Health'  : Color(0xFFE91E63),
    'Science' : Color(0xFF00BCD4),
    'Politics': Color(0xFF607D8B),
  };

  static Color categoryColor(String cat) =>
      categoryColors[cat] ?? const Color(0xFFE63946);
}

// ─────────────────────────────────────────────
//  FIRESTORE SERVICE LAYER
// ─────────────────────────────────────────────

class NewsService {
  static final _col =
  FirebaseFirestore.instance.collection('articles');

  /// Real-time stream: articles where isBreaking == true, newest first.
  static Stream<List<NewsArticle>> breakingStream() =>
      _col
          .where('isBreaking', isEqualTo: true)
          .limit(10)
          .snapshots()
          .map((s) => s.docs.map(NewsArticle.fromFirestore).toList());

  /// Real-time stream: all articles (or filtered by category), newest first.
  static Stream<List<NewsArticle>> trendingStream({String? category}) {
    Query q = _col.orderBy('publishedAt', descending: true).limit(20);
    if (category != null && category != 'All') {
      q = q.where('category', isEqualTo: category);
    }
    return q
        .snapshots()
        .map((s) => s.docs.map(NewsArticle.fromFirestore).toList());
  }

  /// Client-side search across title, description, source (last 50 docs).
  static Stream<List<NewsArticle>> searchStream(String query) {
    final q = query.trim().toLowerCase();
    return _col
        .orderBy('publishedAt', descending: true)
        .limit(50)
        .snapshots()
        .map((s) => s.docs
        .map(NewsArticle.fromFirestore)
        .where((a) =>
    a.title.toLowerCase().contains(q) ||
        a.description.toLowerCase().contains(q) ||
        a.source.toLowerCase().contains(q))
        .toList());
  }
}

// ─────────────────────────────────────────────
//  HOMEPAGE
// ─────────────────────────────────────────────

class Homepage extends StatefulWidget {
  const Homepage({super.key});

  @override
  State<Homepage> createState() => _HomepageState();
}

class _HomepageState extends State<Homepage> with TickerProviderStateMixin {

  // ── Animation controllers ─────────────────
  late final AnimationController _entryController;
  late final AnimationController _pulseController;
  late final PageController      _heroPageController;
  final ScrollController  _scrollController = ScrollController();
  final TextEditingController _searchCtrl   = TextEditingController();

  // ── Animations ────────────────────────────
  late final Animation<double> _heroFade;
  late final Animation<Offset>  _heroSlide;
  late final Animation<double> _contentFade;
  late final Animation<double> _pulse;

  // ── UI state ──────────────────────────────
  int  _selectedCategory = 0;
  int  _heroIndex   = 0;
  int  _navIndex    = 0;
  bool _searchOpen  = false;
  bool _appBarShrunk = false;
  Timer? _heroTimer;
  final Map<String, bool> _savedState = {};

  // ── Firebase stream subscriptions ─────────
  StreamSubscription<List<NewsArticle>>? _breakingSub;
  StreamSubscription<List<NewsArticle>>? _trendingSub;
  StreamSubscription<List<NewsArticle>>? _searchSub;

  List<NewsArticle> _breakingArticles = [];
  List<NewsArticle> _trendingArticles = [];
  List<NewsArticle> _searchResults    = [];

  bool _breakingLoading = true;
  bool _trendingLoading = true;
  bool _searchLoading   = false;

  String? _breakingError;
  String? _trendingError;

  // ── Init ──────────────────────────────────

  @override
  void initState() {
    super.initState();

    _entryController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900));
    _pulseController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900))
      ..repeat(reverse: true);

    _heroPageController = PageController(viewportFraction: 0.92);

    _heroFade = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.0, 0.6, curve: Curves.easeOut),
    );
    _heroSlide = Tween<Offset>(
      begin: const Offset(0, 0.08), end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.0, 0.7, curve: Curves.easeOut),
    ));
    _contentFade = CurvedAnimation(
      parent: _entryController,
      curve: const Interval(0.3, 1.0, curve: Curves.easeOut),
    );
    _pulse = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _scrollController.addListener(_onScroll);
    _entryController.forward();

    _subscribeBreaking();
    _subscribeTrending();
  }

  // ── Stream helpers ────────────────────────

  void _subscribeBreaking() {
    _breakingSub?.cancel();
    setState(() { _breakingLoading = true; _breakingError = null; });

    _breakingSub = NewsService.breakingStream().listen(
          (articles) {
        if (!mounted) return;
        setState(() {
          _breakingArticles = articles;
          _breakingLoading  = false;
          _breakingError    = null;
        });
        if (_heroIndex >= articles.length && articles.isNotEmpty) {
          setState(() => _heroIndex = 0);
        }
        _startHeroTimer();
      },
      onError: (_) {
        if (!mounted) return;
        setState(() {
          _breakingLoading = false;
          _breakingError   = 'Could not load breaking news.';
        });
      },
    );
  }

  void _subscribeTrending({String? category}) {
    _trendingSub?.cancel();
    setState(() { _trendingLoading = true; _trendingError = null; });

    _trendingSub = NewsService.trendingStream(category: category).listen(
          (articles) {
        if (!mounted) return;
        setState(() {
          _trendingArticles = articles;
          _trendingLoading  = false;
          _trendingError    = null;
        });
      },
      onError: (_) {
        if (!mounted) return;
        setState(() {
          _trendingLoading = false;
          _trendingError   = 'Could not load articles.';
        });
      },
    );
  }

  void _subscribeSearch(String query) {
    _searchSub?.cancel();
    if (query.trim().isEmpty) {
      setState(() { _searchResults = []; _searchLoading = false; });
      return;
    }
    setState(() => _searchLoading = true);
    _searchSub = NewsService.searchStream(query).listen(
          (articles) {
        if (!mounted) return;
        setState(() { _searchResults = articles; _searchLoading = false; });
      },
      onError: (_) {
        if (!mounted) return;
        setState(() => _searchLoading = false);
      },
    );
  }

  void _onScroll() {
    final shrunk = _scrollController.offset > 60;
    if (shrunk != _appBarShrunk) setState(() => _appBarShrunk = shrunk);
  }

  void _startHeroTimer() {
    _heroTimer?.cancel();
    if (_breakingArticles.length <= 1) return;
    _heroTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || _breakingArticles.isEmpty) return;
      final next = (_heroIndex + 1) % _breakingArticles.length;
      _heroPageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeInOut,
      );
      setState(() => _heroIndex = next);
    });
  }

  void _onCategoryTap(int i) {
    setState(() => _selectedCategory = i);
    final name = kCategories[i].name;
    _subscribeTrending(category: name == 'All' ? null : name);
  }

  Future<void> _onRefresh() async {
    _subscribeBreaking();
    _subscribeTrending(
      category: _selectedCategory == 0
          ? null
          : kCategories[_selectedCategory].name,
    );
    await Future.delayed(const Duration(milliseconds: 900));
  }

  @override
  void dispose() {
    _entryController.dispose();
    _pulseController.dispose();
    _heroPageController.dispose();
    _scrollController.dispose();
    _searchCtrl.dispose();
    _heroTimer?.cancel();
    _breakingSub?.cancel();
    _trendingSub?.cancel();
    _searchSub?.cancel();
    super.dispose();
  }

  // ─────────────────────────────────────────
  //  BUILD
  // ─────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.surface,
      body: IndexedStack(
        index: _navIndex,
        children: [
          // Index 0 — Home (your existing NestedScrollView)
          NestedScrollView(
            controller: _scrollController,
            headerSliverBuilder: (ctx, _) => [_buildSliverHeader()],
            body: RefreshIndicator(
              color: AppTheme.crimson,
              backgroundColor: Colors.white,
              strokeWidth: 2.5,
              onRefresh: _onRefresh,
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                child: FadeTransition(
                  opacity: _contentFade,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildCategoryRow(),
                      if (_searchOpen && _searchCtrl.text.trim().isNotEmpty)
                        _buildSearchResults()
                      else ...[
                        _buildHeroCarousel(),
                        _buildSectionLabel('Trending Now', Icons.local_fire_department_rounded),
                        _buildTrendingList(),
                      ],
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Index 1 — Explore
           Explore(),   // 👈 your explore page widget here

          // Index 2 — Saved
          Container(),     // 👈 your saved page widget here

          // Index 3 — Profile
          Container(),   // 👈 your profile page widget here
        ],
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  // ─────────────────── APP BAR ─────────────

  Widget _buildSliverHeader() {
    return SliverAppBar(
      pinned: true,
      floating: true,
      snap: false,
      expandedHeight: 110,
      elevation: _appBarShrunk ? 6 : 0,
      shadowColor: Colors.black26,
      backgroundColor: AppTheme.navy,
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        background: _buildExpandedHeader(),
      ),
      bottom: PreferredSize(
        preferredSize: Size.fromHeight(_searchOpen ? 56 : 0),
        child: _buildSearchBar(),
      ),
    );
  }

  Widget _buildExpandedHeader() {
    return Container(
      color: AppTheme.navy,
      padding: const EdgeInsets.fromLTRB(20, 52, 12, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Logo + tagline
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 8, height: 32,
                    decoration: BoxDecoration(
                      color: AppTheme.crimson,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Potsec News',
                    style: TextStyle(
                      color: Colors.white, fontSize: 22,
                      fontWeight: FontWeight.w900, letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),

              Text(
                'Stay informed, stay ahead',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.45),
                  fontSize: 10, letterSpacing: 0.3,
                ),
              ),
            ],
          ),
          const Spacer(),
          _iconBtn(
            icon: _searchOpen ? Icons.close_rounded : Icons.search_rounded,
            onTap: () => setState(() {
              _searchOpen = !_searchOpen;
              if (!_searchOpen) {
                _searchCtrl.clear();
                _searchResults = [];
              }
            }),
          ),
          Stack(
            children: [
              _iconBtn(icon: Icons.notifications_none_rounded, onTap: () {}),
              Positioned(
                top: 6, right: 6,
                child: ScaleTransition(
                  scale: _pulse,
                  child: Container(
                    width: 8, height: 8,
                    decoration: const BoxDecoration(
                      color: AppTheme.crimson, shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: () {},
            child: Container(
              width: 34, height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [AppTheme.crimson, Color(0xFFFF6B6B)],
                  begin: Alignment.topLeft, end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.crimson.withOpacity(0.4),
                    blurRadius: 8, offset: const Offset(0, 3),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: const Text('U',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold, fontSize: 13,
                  )),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _iconBtn({required IconData icon, required VoidCallback onTap}) =>
      IconButton(
        onPressed: onTap,
        icon: Icon(icon, color: Colors.white, size: 22),
        splashRadius: 20,
        padding: const EdgeInsets.all(8),
      );

  Widget _buildSearchBar() {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
      height: _searchOpen ? 56 : 0,
      color: AppTheme.navy,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: _searchOpen
          ? TextField(
        controller: _searchCtrl,
        autofocus: true,
        style: const TextStyle(color: Colors.white, fontSize: 14),
        cursorColor: AppTheme.crimson,
        onChanged: _subscribeSearch,
        decoration: InputDecoration(
          hintText: 'Search articles, topics…',
          hintStyle: TextStyle(
              color: Colors.white.withOpacity(0.4), fontSize: 14),
          prefixIcon: Icon(Icons.search,
              color: Colors.white.withOpacity(0.5), size: 20),
          suffixIcon: _searchLoading
              ? const Padding(
            padding: EdgeInsets.all(14),
            child: SizedBox(
              width: 16, height: 16,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white54),
            ),
          )
              : null,
          filled: true,
          fillColor: Colors.white.withOpacity(0.08),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
        ),
      )
          : const SizedBox.shrink(),
    );
  }

  // ─────────────────── SEARCH RESULTS ──────

  Widget _buildSearchResults() {
    if (_searchLoading) return _loadingShimmer(count: 3);
    if (_searchResults.isEmpty) {
      return _emptyState(
        icon: Icons.search_off_rounded,
        title: 'No results found',
        subtitle: 'Try a different keyword',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
          child: Text(
            '${_searchResults.length} result${_searchResults.length == 1 ? '' : 's'}',
            style: TextStyle(
              fontSize: 13, fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
            ),
          ),
        ),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: _searchResults.length,
          itemBuilder: (_, i) => _buildTrendingCard(_searchResults[i], i),
        ),
      ],
    );
  }

  // ─────────────────── CATEGORIES ──────────

  Widget _buildCategoryRow() {
    return SizedBox(
      height: 52,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        itemCount: kCategories.length,
        itemBuilder: (ctx, i) {
          final selected = i == _selectedCategory;
          final cat   = kCategories[i];
          final color = AppTheme.categoryColor(cat.name);
          return GestureDetector(
            onTap: () => _onCategoryTap(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOut,
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: selected ? color : Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: selected
                    ? [BoxShadow(color: color.withOpacity(0.35),
                    blurRadius: 10, offset: const Offset(0, 4))]
                    : [BoxShadow(color: Colors.black.withOpacity(0.06),
                    blurRadius: 4, offset: const Offset(0, 2))],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(cat.icon, size: 13,
                      color: selected ? Colors.white : color),
                  const SizedBox(width: 5),
                  Text(cat.name,
                      style: TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700,
                        color: selected ? Colors.white : AppTheme.textSecondary,
                        letterSpacing: 0.2,
                      )),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ─────────────────── HERO CAROUSEL ───────

  Widget _buildHeroCarousel() {
    if (_breakingLoading) {
      return Column(children: [
        _carouselHeader(),
        _shimmerBox(
            height: 230,
            margin: const EdgeInsets.symmetric(horizontal: 16),
            radius: 20),
        const SizedBox(height: 14),
      ]);
    }
    if (_breakingError != null) {
      return _errorBanner(_breakingError!, _subscribeBreaking);
    }
    if (_breakingArticles.isEmpty) {
      return Column(children: [
        _carouselHeader(),
        _emptyState(
          icon: Icons.newspaper_rounded,
          title: 'No breaking news',
          subtitle: 'Check back soon',
        ),
      ]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _carouselHeader(),
        SlideTransition(
          position: _heroSlide,
          child: FadeTransition(
            opacity: _heroFade,
            child: SizedBox(
              height: 230,
              child: PageView.builder(
                controller: _heroPageController,
                onPageChanged: (i) => setState(() => _heroIndex = i),
                itemCount: _breakingArticles.length,
                itemBuilder: (ctx, i) =>
                    _buildHeroCard(_breakingArticles[i]),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(_breakingArticles.length, (i) {
            final active = i == _heroIndex;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOut,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: active ? 22 : 6, height: 6,
              decoration: BoxDecoration(
                color: active ? AppTheme.crimson : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(3),
              ),
            );
          }),
        ),
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _carouselHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
      child: Row(
        children: [
          ScaleTransition(
            scale: _pulse,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.crimson,
                borderRadius: BorderRadius.circular(5),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, color: Colors.white, size: 6),
                  SizedBox(width: 5),
                  Text('BREAKING',
                      style: TextStyle(
                        color: Colors.white, fontSize: 10,
                        fontWeight: FontWeight.w900, letterSpacing: 1.2,
                      )),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text('Live Updates',
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 12, fontWeight: FontWeight.w500,
              )),
          const Spacer(),
          GestureDetector(
            onTap: () {},
            child: Text('See all →',
                style: TextStyle(
                  color: AppTheme.crimson,
                  fontSize: 12.5, fontWeight: FontWeight.w700,
                )),
          ),
        ],
      ),
    );
  }

  Widget _buildHeroCard(NewsArticle article) {
    return GestureDetector(
      onTap: () {},
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.18),
              blurRadius: 18, offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Background image from Firebase Storage URL
              article.imageUrl.isNotEmpty
                  ? Image.network(
                article.imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: AppTheme.ink,
                  child: const Icon(Icons.image_not_supported,
                      color: Colors.white30, size: 48),
                ),
              )
                  : Container(color: AppTheme.ink),
              // Gradient overlay
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0.2, 1.0],
                    colors: [
                      Colors.transparent,
                      Colors.black.withOpacity(0.85),
                    ],
                  ),
                ),
              ),
              // Content
              Positioned(
                left: 16, right: 16, bottom: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _categoryBadge(article.category),
                        const SizedBox(width: 8),
                        const Icon(Icons.schedule_rounded,
                            color: Colors.white60, size: 12),
                        const SizedBox(width: 3),
                        Text(article.timeAgo,
                            style: const TextStyle(
                                color: Colors.white60, fontSize: 11)),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(article.title,
                        style: const TextStyle(
                          color: Colors.white, fontSize: 15,
                          fontWeight: FontWeight.w800, height: 1.35,
                          letterSpacing: 0.1,
                        ),
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(Icons.rss_feed_rounded,
                            color: Colors.white54, size: 12),
                        const SizedBox(width: 4),
                        Text(article.source,
                            style: const TextStyle(
                                color: Colors.white54, fontSize: 11,
                                fontWeight: FontWeight.w500)),
                        const Spacer(),
                        _miniActionBtn(Icons.bookmark_border_rounded, () {
                          setState(() => _savedState[article.id] =
                          !(_savedState[article.id] ?? false));
                        }),
                        const SizedBox(width: 6),
                        _miniActionBtn(Icons.ios_share_rounded, () {}),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _miniActionBtn(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.15),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, color: Colors.white, size: 14),
      ),
    );
  }

  // ─────────────────── TRENDING LIST ───────

  Widget _buildSectionLabel(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.crimson, size: 20),
          const SizedBox(width: 8),
          Text(title,
              style: const TextStyle(
                fontSize: 17, fontWeight: FontWeight.w900,
                color: AppTheme.textPrimary, letterSpacing: 0.2,
              )),
          const Spacer(),
          GestureDetector(
            onTap: () {},
            child: Text('View all →',
                style: TextStyle(
                  color: AppTheme.crimson,
                  fontSize: 12.5, fontWeight: FontWeight.w700,
                )),
          ),
        ],
      ),
    );
  }

  Widget _buildTrendingList() {
    if (_trendingLoading) return _loadingShimmer(count: 4);

    if (_trendingError != null) {
      return _errorBanner(
        _trendingError!,
            () => _subscribeTrending(
          category: _selectedCategory == 0
              ? null
              : kCategories[_selectedCategory].name,
        ),
      );
    }

    if (_trendingArticles.isEmpty) {
      return _emptyState(
        icon: Icons.inbox_rounded,
        title: 'No articles yet',
        subtitle: _selectedCategory == 0
            ? 'Publish your first article from the Admin page!'
            : 'No articles in this category yet.',
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: _trendingArticles.length,
      itemBuilder: (ctx, i) {
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Duration(milliseconds: 400 + i * 70),
          curve: Curves.easeOut,
          builder: (ctx, v, child) => Opacity(
            opacity: v,
            child: Transform.translate(
              offset: Offset(0, 18 * (1 - v)), child: child,
            ),
          ),
          child: _buildTrendingCard(_trendingArticles[i], i),
        );
      },
    );
  }

  Widget _buildTrendingCard(NewsArticle article, int rank) {
    final saved = _savedState[article.id] ?? false;
    final color = AppTheme.categoryColor(article.category);

    return GestureDetector(
      onTap: () {},
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: AppTheme.cardWhite,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.055),
              blurRadius: 10, offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Rank
            SizedBox(
              width: 40,
              child: Center(
                child: Text(
                  '${rank + 1}'.padLeft(2, '0'),
                  style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w900, height: 1,
                    color: rank == 0
                        ? AppTheme.crimson
                        : Colors.grey.shade200,
                  ),
                ),
              ),
            ),
            // Content
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _categoryBadge(article.category, size: 10),
                        const SizedBox(width: 8),
                        Icon(Icons.schedule, size: 11,
                            color: Colors.grey.shade400),
                        const SizedBox(width: 3),
                        Text(article.timeAgo,
                            style: TextStyle(
                                color: Colors.grey.shade400, fontSize: 10.5)),
                        // Live badge for breaking articles in trending list
                        if (article.isBreaking) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppTheme.crimson,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text('LIVE',
                                style: TextStyle(
                                  color: Colors.white, fontSize: 8,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.8,
                                )),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(article.title,
                        style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary, height: 1.35,
                        ),
                        maxLines: 2, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.rss_feed_rounded,
                            size: 12, color: Colors.grey.shade400),
                        const SizedBox(width: 3),
                        Text(article.source,
                            style: TextStyle(
                                fontSize: 11, color: Colors.grey.shade500)),
                        const Spacer(),
                        // Save toggle
                        GestureDetector(
                          onTap: () => setState(
                                  () => _savedState[article.id] = !saved),
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 250),
                            transitionBuilder: (child, anim) =>
                                ScaleTransition(scale: anim, child: child),
                            child: Icon(
                              saved
                                  ? Icons.bookmark_rounded
                                  : Icons.bookmark_border_rounded,
                              key: ValueKey(saved), size: 18,
                              color: saved ? color : Colors.grey.shade400,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: () {},
                          child: Icon(Icons.ios_share_rounded,
                              size: 16, color: Colors.grey.shade400),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            // Thumbnail — loaded from Firebase Storage download URL
            Padding(
              padding: const EdgeInsets.all(10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: article.imageUrl.isNotEmpty
                    ? Image.network(
                  article.imageUrl,
                  width: 82, height: 82, fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => _thumbPlaceholder(),
                )
                    : _thumbPlaceholder(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _thumbPlaceholder() => Container(
    width: 82, height: 82,
    decoration: BoxDecoration(
      color: Colors.grey.shade100,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Icon(Icons.image_rounded,
        color: Colors.grey.shade300, size: 28),
  );

  // ─────────────────── BOTTOM NAV ──────────

  Widget _buildBottomNav() {
    final items = <Map<String, dynamic>>[
      {'icon': Icons.home_rounded,          'label': 'Home'},
      {'icon': Icons.explore_outlined,      'label': 'Explore'},
      {'icon': Icons.bookmark_outline,      'label': 'Saved'},
      {'icon': Icons.person_outline_rounded,'label': 'Profile'},
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade100, width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.07),
            blurRadius: 20, offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: List.generate(items.length, (i) {
              final active = i == _navIndex;
              return GestureDetector(
                onTap: () => setState(() => _navIndex = i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOut,
                  padding: EdgeInsets.symmetric(
                      horizontal: active ? 16 : 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: active
                        ? AppTheme.crimson.withOpacity(0.1)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(items[i]['icon'] as IconData, size: 22,
                          color: active
                              ? AppTheme.crimson
                              : Colors.grey.shade400),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeOut,
                        child: active
                            ? Padding(
                          padding: const EdgeInsets.only(left: 6),
                          child: Text(items[i]['label'] as String,
                              style: const TextStyle(
                                color: AppTheme.crimson,
                                fontSize: 13, fontWeight: FontWeight.w800,
                              )),
                        )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }

  // ─────────────────── HELPERS ─────────────

  Widget _categoryBadge(String category, {double size = 10.5}) {
    final color = AppTheme.categoryColor(category);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.15),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(category.toUpperCase(),
          style: TextStyle(
            color: color, fontSize: size,
            fontWeight: FontWeight.w800, letterSpacing: 0.5,
          )),
    );
  }

  // ─────────────────── SKELETON SHIMMER ────

  Widget _loadingShimmer({required int count}) {
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      itemCount: count,
      itemBuilder: (_, __) => _shimmerCard(),
    );
  }

  Widget _shimmerCard() {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.3, end: 0.9),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeInOut,
      builder: (_, v, __) => Opacity(
        opacity: v,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          height: 90,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const SizedBox(width: 40),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                          height: 10, width: 70,
                          decoration: BoxDecoration(
                              color: Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(4))),
                      const SizedBox(height: 8),
                      Container(
                          height: 10,
                          decoration: BoxDecoration(
                              color: Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(4))),
                      const SizedBox(height: 6),
                      Container(
                          height: 10, width: 130,
                          decoration: BoxDecoration(
                              color: Colors.grey.shade200,
                              borderRadius: BorderRadius.circular(4))),
                    ],
                  ),
                ),
              ),
              Container(
                margin: const EdgeInsets.all(10),
                width: 82, height: 82,
                decoration: BoxDecoration(
                  color: Colors.grey.shade200,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _shimmerBox({
    required double height,
    EdgeInsets margin = EdgeInsets.zero,
    double radius = 12,
  }) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.3, end: 0.9),
      duration: const Duration(milliseconds: 800),
      curve: Curves.easeInOut,
      builder: (_, v, __) => Opacity(
        opacity: v,
        child: Container(
          height: height, margin: margin,
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
      ),
    );
  }

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 40),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.crimson.withOpacity(0.07),
              shape: BoxShape.circle,
            ),
            child: Icon(icon,
                color: AppTheme.crimson.withOpacity(0.45), size: 36),
          ),
          const SizedBox(height: 16),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15, fontWeight: FontWeight.w800,
                color: AppTheme.textPrimary,
              )),
          const SizedBox(height: 6),
          Text(subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: AppTheme.textSecondary)),
        ],
      ),
    );
  }

  Widget _errorBanner(String message, VoidCallback onRetry) {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off_rounded, color: Colors.redAccent, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message,
                style: TextStyle(
                  fontSize: 13, color: Colors.red.shade700,
                  fontWeight: FontWeight.w600,
                )),
          ),
          GestureDetector(
            onTap: onRetry,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.red.shade100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text('Retry',
                  style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w800,
                    color: Colors.red.shade700,
                  )),
            ),
          ),
        ],
      ),
    );
  }
}
// ─────────────────────────────────────────────────────────────────────────────
//  EXPLORE PAGE — NewsFlash
//
//  Required packages (pubspec.yaml):
//    cloud_firestore: ^5.4.4
//    firebase_core: ^3.6.0
// ─────────────────────────────────────────────────────────────────────────────

import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

// ─────────────────────────────────────────────
//  THEME  (shared with Homepage)
// ─────────────────────────────────────────────

class _T {
  static const navy          = Color(0xFF0D1B2A);
  static const ink           = Color(0xFF1B2836);
  static const crimson       = Color(0xFFE63946);
  static const surface       = Color(0xFFF2F4F7);
  static const cardWhite     = Color(0xFFFFFFFF);
  static const textPrimary   = Color(0xFF1A202C);
  static const textSecondary = Color(0xFF718096);

  static const Map<String, Color> catColors = {
    'World'   : Color(0xFF2196F3),
    'Tech'    : Color(0xFF9C27B0),
    'Sports'  : Color(0xFF4CAF50),
    'Business': Color(0xFFFF9800),
    'Health'  : Color(0xFFE91E63),
    'Science' : Color(0xFF00BCD4),
    'Politics': Color(0xFF607D8B),
  };

  static const Map<String, IconData> catIcons = {
    'World'   : Icons.public_rounded,
    'Tech'    : Icons.memory_rounded,
    'Sports'  : Icons.sports_soccer_rounded,
    'Business': Icons.business_center_rounded,
    'Health'  : Icons.favorite_rounded,
    'Science' : Icons.biotech_rounded,
    'Politics': Icons.account_balance_rounded,
  };

  static Color cat(String c) => catColors[c] ?? crimson;
  static IconData catIcon(String c) => catIcons[c] ?? Icons.article_rounded;
}

// ─────────────────────────────────────────────
//  ARTICLE MODEL  (same as Homepage)
// ─────────────────────────────────────────────

class ExploreArticle {
  final String id;
  final String title;
  final String description;
  final String source;
  final String category;
  final String imageUrl;
  final bool   isBreaking;
  final DateTime publishedAt;

  ExploreArticle({
    required this.id,
    required this.title,
    required this.description,
    required this.source,
    required this.category,
    required this.imageUrl,
    required this.isBreaking,
    required this.publishedAt,
  });

  String get timeAgo {
    final d = DateTime.now().difference(publishedAt);
    if (d.inMinutes < 60)  return '${d.inMinutes}m ago';
    if (d.inHours   < 24)  return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }

  factory ExploreArticle.fromDoc(DocumentSnapshot doc) {
    final d = doc.data() as Map<String, dynamic>;
    return ExploreArticle(
      id:          d['id']          as String? ?? doc.id,
      title:       d['title']       as String? ?? '',
      description: d['description'] as String? ?? '',
      source:      d['source']      as String? ?? '',
      category:    d['category']    as String? ?? 'World',
      imageUrl:    d['imageUrl']    as String? ?? '',
      isBreaking:  d['isBreaking']  as bool?   ?? false,
      publishedAt: (d['publishedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}

// ─────────────────────────────────────────────
//  EXPLORE PAGE
// ─────────────────────────────────────────────

class Explore extends StatefulWidget {
  const Explore({super.key});

  @override
  State<Explore> createState() => _ExploreState();
}

class _ExploreState extends State<Explore> with TickerProviderStateMixin {

  // ── Animation controllers ─────────────────
  late final AnimationController _entryCtrl;
  late final AnimationController _pulseCtrl;
  late final AnimationController _shimmerCtrl;

  late final Animation<double> _fadeAnim;
  late final Animation<Offset>  _slideAnim;
  late final Animation<double> _pulseAnim;
  late final Animation<double> _shimmerAnim;

  // ── Search ───────────────────────────────
  final TextEditingController _searchCtrl = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  bool _searchFocused = false;
  bool _searchLoading = false;
  List<ExploreArticle> _searchResults = [];
  StreamSubscription<QuerySnapshot>? _searchSub;
  Timer? _debounce;

  // ── Firebase data ─────────────────────────
  List<ExploreArticle> _latestArticles = [];
  Map<String, int>     _categoryCounts = {};
  List<String>         _topSources     = [];
  bool _dataLoading = true;
  StreamSubscription<QuerySnapshot>? _articlesSub;

  // ── Trending tags (derived from titles) ───
  List<String> _trendingTags = [];

  static const _categories = [
    'World','Tech','Sports','Business','Health','Science','Politics',
  ];

  // ─────────────────────────────────────────

  @override
  void initState() {
    super.initState();

    _entryCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1000));
    _pulseCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1200))
      ..repeat(reverse: true);
    _shimmerCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1500))
      ..repeat();

    _fadeAnim = CurvedAnimation(
        parent: _entryCtrl, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(
        begin: const Offset(0, 0.06), end: Offset.zero)
        .animate(CurvedAnimation(
        parent: _entryCtrl, curve: Curves.easeOut));
    _pulseAnim = Tween<double>(begin: 0.92, end: 1.0)
        .animate(CurvedAnimation(
        parent: _pulseCtrl, curve: Curves.easeInOut));
    _shimmerAnim = Tween<double>(begin: -2, end: 2)
        .animate(CurvedAnimation(
        parent: _shimmerCtrl, curve: Curves.easeInOut));

    _searchFocus.addListener(
            () => setState(() => _searchFocused = _searchFocus.hasFocus));

    _entryCtrl.forward();
    _subscribeArticles();
  }

  // ── Firebase ──────────────────────────────

  void _subscribeArticles() {
    _articlesSub = FirebaseFirestore.instance
        .collection('articles')
        .orderBy('publishedAt', descending: true)
        .limit(60)
        .snapshots()
        .listen((snap) {
      if (!mounted) return;
      final articles =
      snap.docs.map(ExploreArticle.fromDoc).toList();

      // Category counts
      final Map<String, int> counts = {};
      for (final a in articles) {
        counts[a.category] = (counts[a.category] ?? 0) + 1;
      }

      // Top sources
      final Map<String, int> sourceCounts = {};
      for (final a in articles) {
        sourceCounts[a.source] = (sourceCounts[a.source] ?? 0) + 1;
      }
      final sortedSources = sourceCounts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));

      // Trending tags: extract meaningful words from titles
      final wordFreq = <String, int>{};
      final stopWords = {
        'the','a','an','in','on','at','to','for','of','and','or',
        'is','are','was','were','with','that','this','as','by','it',
        'its','be','has','have','had','will','from','not','but','new',
        'says','say','after','over','about','how','into','than',
      };
      for (final a in articles) {
        final words = a.title.toLowerCase()
            .replaceAll(RegExp(r'[^a-z\s]'), '')
            .split(' ')
            .where((w) => w.length > 4 && !stopWords.contains(w));
        for (final w in words) {
          wordFreq[w] = (wordFreq[w] ?? 0) + 1;
        }
      }
      final sortedWords = wordFreq.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final tags = sortedWords
          .take(12)
          .map((e) => '#${e.key[0].toUpperCase()}${e.key.substring(1)}')
          .toList();

      setState(() {
        _latestArticles = articles;
        _categoryCounts = counts;
        _topSources     = sortedSources.take(5).map((e) => e.key).toList();
        _trendingTags   = tags;
        _dataLoading    = false;
      });
    }, onError: (_) {
      if (!mounted) return;
      setState(() => _dataLoading = false);
    });
  }

  void _onSearchChanged(String q) {
    _debounce?.cancel();
    if (q.trim().isEmpty) {
      setState(() { _searchResults = []; _searchLoading = false; });
      return;
    }
    setState(() => _searchLoading = true);
    _debounce = Timer(const Duration(milliseconds: 400), () {
      final query = q.trim().toLowerCase();
      _searchSub?.cancel();
      _searchSub = FirebaseFirestore.instance
          .collection('articles')
          .orderBy('publishedAt', descending: true)
          .limit(50)
          .snapshots()
          .listen((snap) {
        if (!mounted) return;
        final results = snap.docs
            .map(ExploreArticle.fromDoc)
            .where((a) =>
        a.title.toLowerCase().contains(query) ||
            a.description.toLowerCase().contains(query) ||
            a.source.toLowerCase().contains(query) ||
            a.category.toLowerCase().contains(query))
            .toList();
        setState(() {
          _searchResults = results;
          _searchLoading = false;
        });
      });
    });
  }

  List<ExploreArticle> _articlesByCategory(String cat) =>
      _latestArticles.where((a) => a.category == cat).take(5).toList();

  @override
  void dispose() {
    _entryCtrl.dispose();
    _pulseCtrl.dispose();
    _shimmerCtrl.dispose();
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _debounce?.cancel();
    _articlesSub?.cancel();
    _searchSub?.cancel();
    super.dispose();
  }

  // ─────────────────────────────────────────
  //  BUILD
  // ─────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _T.surface,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: SlideTransition(
          position: _slideAnim,
          child: NestedScrollView(
            headerSliverBuilder: (_, __) => [_buildAppBar()],
            body: _searchCtrl.text.trim().isNotEmpty
                ? _buildSearchResults()
                : _buildExploreBody(),
          ),
        ),
      ),
    );
  }

  // ─────────────────── APP BAR ─────────────

  SliverAppBar _buildAppBar() {
    return SliverAppBar(
      pinned: true,
      floating: false,
      expandedHeight: 160,
      backgroundColor: _T.navy,
      elevation: 0,
      flexibleSpace: FlexibleSpaceBar(
        collapseMode: CollapseMode.pin,
        background: Container(
          color: _T.navy,
          padding: const EdgeInsets.fromLTRB(20, 52, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 6, height: 22,
                            decoration: BoxDecoration(
                              color: _T.crimson,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Text('Explore',
                              style: TextStyle(
                                color: Colors.white, fontSize: 22,
                                fontWeight: FontWeight.w900, letterSpacing: 0.4,
                              )),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 14),
                        child: Text('Discover what\'s happening',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.45),
                              fontSize: 11,
                            )),
                      ),
                    ],
                  ),

                  ScaleTransition(
                    scale: _pulseAnim,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: _T.crimson.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: _T.crimson.withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 6, height: 6,
                            decoration: const BoxDecoration(
                              color: _T.crimson, shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '${_latestArticles.length} articles',
                            style: const TextStyle(
                              color: _T.crimson, fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // Search bar
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                height: 42,
                decoration: BoxDecoration(
                  color: _searchFocused
                      ? Colors.white.withOpacity(0.15)
                      : Colors.white.withOpacity(0.09),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _searchFocused
                        ? _T.crimson.withOpacity(0.6)
                        : Colors.transparent,
                    width: 1.2,
                  ),
                ),
                child: TextField(
                  controller: _searchCtrl,
                  focusNode: _searchFocus,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  cursorColor: _T.crimson,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: 'Search topics, sources, articles…',
                    hintStyle: TextStyle(
                        color: Colors.white.withOpacity(0.38), fontSize: 13),
                    prefixIcon: Icon(Icons.search_rounded,
                        color: Colors.white.withOpacity(0.5), size: 18),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? GestureDetector(
                      onTap: () {
                        _searchCtrl.clear();
                        setState(() { _searchResults = []; });
                        _searchFocus.unfocus();
                      },
                      child: Icon(Icons.close_rounded,
                          color: Colors.white.withOpacity(0.5), size: 16),
                    )
                        : _searchLoading
                        ? const Padding(
                      padding: EdgeInsets.all(13),
                      child: SizedBox(
                        width: 14, height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 1.8,
                            color: Colors.white54),
                      ),
                    )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────── EXPLORE BODY ────────

  Widget _buildExploreBody() {
    return RefreshIndicator(
      color: _T.crimson,
      backgroundColor: Colors.white,
      strokeWidth: 2.5,
      onRefresh: () async {
        _subscribeArticles();
        await Future.delayed(const Duration(milliseconds: 800));
      },
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics()),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            _buildTrendingTags(),
            const SizedBox(height: 20),
            _buildCategoryGrid(),
            const SizedBox(height: 20),
            _buildTopSources(),
            const SizedBox(height: 20),
            _buildLatestByCategory(),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }

  // ─────────────────── TRENDING TAGS ───────

  Widget _buildTrendingTags() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          icon: Icons.trending_up_rounded,
          title: 'Trending Topics',
        ),
        const SizedBox(height: 10),
        if (_dataLoading)
          _shimmerRow(count: 6, height: 34, width: 90)
        else if (_trendingTags.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text('No trending topics yet',
                style: TextStyle(color: _T.textSecondary, fontSize: 13)),
          )
        else
          SizedBox(
            height: 36,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _trendingTags.length,
              itemBuilder: (_, i) {
                return TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: Duration(milliseconds: 350 + i * 60),
                  curve: Curves.easeOut,
                  builder: (_, v, child) => Opacity(
                    opacity: v,
                    child: Transform.translate(
                        offset: Offset(20 * (1 - v), 0), child: child),
                  ),
                  child: _tagChip(_trendingTags[i], i),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _tagChip(String tag, int i) {
    final colors = [
      _T.crimson, _T.catColors['Tech']!, _T.catColors['Sports']!,
      _T.catColors['Business']!, _T.catColors['Health']!,
      _T.catColors['Science']!, _T.catColors['Politics']!,
    ];
    final color = colors[i % colors.length];
    return GestureDetector(
      onTap: () {
        _searchCtrl.text = tag.replaceAll('#', '');
        _onSearchChanged(_searchCtrl.text);
        setState(() {});
      },
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withOpacity(0.25)),
        ),
        child: Text(tag,
            style: TextStyle(
              color: color, fontSize: 12.5,
              fontWeight: FontWeight.w700, letterSpacing: 0.2,
            )),
      ),
    );
  }

  // ─────────────────── CATEGORY GRID ───────

  Widget _buildCategoryGrid() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          icon: Icons.grid_view_rounded,
          title: 'Browse Categories',
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: _dataLoading
              ? _shimmerGrid()
              : GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate:
            const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 2.3,
            ),
            itemCount: _categories.length,
            itemBuilder: (_, i) {
              return TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: Duration(milliseconds: 400 + i * 80),
                curve: Curves.easeOut,
                builder: (_, v, child) => Opacity(
                  opacity: v,
                  child: Transform.scale(scale: 0.85 + 0.15 * v,
                      child: child),
                ),
                child: _categoryCard(_categories[i], i),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _categoryCard(String cat, int i) {
    final color  = _T.cat(cat);
    final icon   = _T.catIcon(cat);
    final count  = _categoryCounts[cat] ?? 0;

    return GestureDetector(
      onTap: () {
        _searchCtrl.text = cat;
        _onSearchChanged(cat);
        setState(() {});
      },
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [color.withOpacity(0.85), color.withOpacity(0.55)],
            begin: Alignment.topLeft, end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.25),
              blurRadius: 10, offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Background pattern
            Positioned(
              right: -10, bottom: -10,
              child: Icon(icon, size: 60,
                  color: Colors.white.withOpacity(0.1)),
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(icon, size: 14, color: Colors.white),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(cat,
                          style: const TextStyle(
                            color: Colors.white, fontSize: 13,
                            fontWeight: FontWeight.w800, letterSpacing: 0.2,
                          )),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$count article${count == 1 ? '' : 's'}',
                          style: const TextStyle(
                            color: Colors.white, fontSize: 9,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────── TOP SOURCES ─────────

  Widget _buildTopSources() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          icon: Icons.rss_feed_rounded,
          title: 'Top Sources',
        ),
        const SizedBox(height: 10),
        if (_dataLoading)
          _shimmerRow(count: 4, height: 72, width: 72, circular: true)
        else if (_topSources.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text('No sources yet',
                style: TextStyle(color: _T.textSecondary, fontSize: 13)),
          )
        else
          SizedBox(
            height: 90,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _topSources.length,
              itemBuilder: (_, i) {
                return TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: Duration(milliseconds: 400 + i * 80),
                  curve: Curves.easeOut,
                  builder: (_, v, child) => Opacity(
                    opacity: v,
                    child: Transform.translate(
                        offset: Offset(0, 20 * (1 - v)), child: child),
                  ),
                  child: _sourceCard(_topSources[i], i),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _sourceCard(String source, int i) {
    final colors = [
      _T.crimson, _T.catColors['Tech']!, _T.catColors['Business']!,
      _T.catColors['Sports']!, _T.catColors['Science']!,
    ];
    final color = colors[i % colors.length];
    final initials = source.length >= 2
        ? source.substring(0, 2).toUpperCase()
        : source.toUpperCase();

    return GestureDetector(
      onTap: () {
        _searchCtrl.text = source;
        _onSearchChanged(source);
        setState(() {});
      },
      child: Container(
        margin: const EdgeInsets.only(right: 12),
        child: Column(
          children: [
            Container(
              width: 56, height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [color, color.withOpacity(0.6)],
                  begin: Alignment.topLeft, end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: color.withOpacity(0.3),
                    blurRadius: 10, offset: const Offset(0, 4),
                  ),
                ],
              ),
              alignment: Alignment.center,
              child: Text(initials,
                  style: const TextStyle(
                    color: Colors.white, fontSize: 16,
                    fontWeight: FontWeight.w900, letterSpacing: 0.5,
                  )),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: 64,
              child: Text(source,
                  textAlign: TextAlign.center,
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5, fontWeight: FontWeight.w600,
                    color: _T.textSecondary,
                  )),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────── LATEST BY CATEGORY ──

  Widget _buildLatestByCategory() {
    if (_dataLoading) {
      return Column(
        children: List.generate(2, (_) => _shimmerFeaturedCard()),
      );
    }

    final populated = _categories
        .where((c) => _articlesByCategory(c).isNotEmpty)
        .toList();

    if (populated.isEmpty) {
      return _emptyState(
        icon: Icons.inbox_rounded,
        title: 'No articles yet',
        subtitle: 'Publish articles from the Admin panel to see them here.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: populated.asMap().entries.map((entry) {
        final i   = entry.key;
        final cat = entry.value;
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: Duration(milliseconds: 500 + i * 100),
          curve: Curves.easeOut,
          builder: (_, v, child) => Opacity(
            opacity: v,
            child: Transform.translate(
                offset: Offset(0, 20 * (1 - v)), child: child),
          ),
          child: _buildCategorySection(cat),
        );
      }).toList(),
    );
  }

  Widget _buildCategorySection(String category) {
    final articles = _articlesByCategory(category);
    final color    = _T.cat(category);
    final icon     = _T.catIcon(category);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section header
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 14, color: color),
              ),
              const SizedBox(width: 8),
              Text(category,
                  style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w900,
                    color: _T.textPrimary, letterSpacing: 0.2,
                  )),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${_categoryCounts[category] ?? 0}',
                  style: TextStyle(
                    color: color, fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () {
                  _searchCtrl.text = category;
                  _onSearchChanged(category);
                  setState(() {});
                },
                child: Text('See all →',
                    style: TextStyle(
                      color: color, fontSize: 12,
                      fontWeight: FontWeight.w700,
                    )),
              ),
            ],
          ),
        ),
        // Horizontal cards
        SizedBox(
          height: 190,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: articles.length,
            itemBuilder: (_, i) => _buildHorizontalCard(articles[i], color),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildHorizontalCard(ExploreArticle article, Color accentColor) {
    return GestureDetector(
      onTap: () {},
      child: Container(
        width: 220,
        margin: const EdgeInsets.only(right: 12),
        decoration: BoxDecoration(
          color: _T.cardWhite,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.07),
              blurRadius: 10, offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image
            ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
              ),
              child: Stack(
                children: [
                  article.imageUrl.isNotEmpty
                      ? Image.network(
                    article.imageUrl,
                    width: 220, height: 110, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _imgPlaceholder(
                        220, 110, accentColor),
                  )
                      : _imgPlaceholder(220, 110, accentColor),
                  // Breaking badge on card
                  if (article.isBreaking)
                    Positioned(
                      top: 8, left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: _T.crimson,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.circle, color: Colors.white, size: 5),
                            SizedBox(width: 4),
                            Text('LIVE',
                                style: TextStyle(
                                  color: Colors.white, fontSize: 9,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.8,
                                )),
                          ],
                        ),
                      ),
                    ),
                  // Gradient at bottom of image
                  Positioned(
                    bottom: 0, left: 0, right: 0,
                    child: Container(
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            Colors.black.withOpacity(0.35),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Text content
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(article.title,
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700,
                          color: _T.textPrimary, height: 1.3,
                        )),
                    const Spacer(),
                    Row(
                      children: [
                        Icon(Icons.rss_feed_rounded, size: 10,
                            color: Colors.grey.shade400),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(article.source,
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10, color: Colors.grey.shade400,
                                fontWeight: FontWeight.w500,
                              )),
                        ),
                        Text(article.timeAgo,
                            style: TextStyle(
                              fontSize: 10, color: Colors.grey.shade400,
                            )),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _imgPlaceholder(double w, double h, Color color) {
    return Container(
      width: w, height: h,
      color: color.withOpacity(0.1),
      child: Icon(_T.catIcon('World'),
          color: color.withOpacity(0.3), size: 32),
    );
  }

  // ─────────────────── SEARCH RESULTS ──────

  Widget _buildSearchResults() {
    if (_searchLoading) {
      return ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: 4,
        itemBuilder: (_, __) => _shimmerListItem(),
      );
    }

    if (_searchResults.isEmpty) {
      return _emptyState(
        icon: Icons.search_off_rounded,
        title: 'No results found',
        subtitle: 'Try a different keyword or browse categories below',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Row(
            children: [
              Text(
                '${_searchResults.length} result${_searchResults.length == 1 ? '' : 's'}',
                style: const TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w800,
                  color: _T.textPrimary,
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () {
                  _searchCtrl.clear();
                  setState(() { _searchResults = []; });
                  _searchFocus.unfocus();
                },
                child: Text('Clear',
                    style: TextStyle(
                      color: _T.crimson, fontSize: 13,
                      fontWeight: FontWeight.w700,
                    )),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _searchResults.length,
            itemBuilder: (_, i) {
              return TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: Duration(milliseconds: 300 + i * 60),
                curve: Curves.easeOut,
                builder: (_, v, child) => Opacity(
                  opacity: v,
                  child: Transform.translate(
                      offset: Offset(0, 14 * (1 - v)), child: child),
                ),
                child: _buildSearchCard(_searchResults[i]),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSearchCard(ExploreArticle article) {
    final color = _T.cat(article.category);
    return GestureDetector(
      onTap: () {},
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: _T.cardWhite,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.055),
              blurRadius: 8, offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            // Thumbnail
            ClipRRect(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(14),
                bottomLeft: Radius.circular(14),
              ),
              child: article.imageUrl.isNotEmpty
                  ? Image.network(
                article.imageUrl,
                width: 90, height: 90, fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    _imgPlaceholder(90, 90, color),
              )
                  : _imgPlaceholder(90, 90, color),
            ),
            // Content
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _catBadge(article.category),
                        if (article.isBreaking) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: _T.crimson,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text('LIVE',
                                style: TextStyle(
                                  color: Colors.white, fontSize: 8,
                                  fontWeight: FontWeight.w900,
                                )),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(article.title,
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w700,
                          color: _T.textPrimary, height: 1.3,
                        )),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(Icons.rss_feed_rounded, size: 10,
                            color: Colors.grey.shade400),
                        const SizedBox(width: 3),
                        Text(article.source,
                            style: TextStyle(
                              fontSize: 10.5, color: Colors.grey.shade400,
                              fontWeight: FontWeight.w500,
                            )),
                        const Spacer(),
                        Text(article.timeAgo,
                            style: TextStyle(
                              fontSize: 10, color: Colors.grey.shade400,
                            )),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────── HELPERS ─────────────

  Widget _sectionHeader({required IconData icon, required String title}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: _T.crimson.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: _T.crimson),
          ),
          const SizedBox(width: 10),
          Text(title,
              style: const TextStyle(
                fontSize: 16, fontWeight: FontWeight.w900,
                color: _T.textPrimary, letterSpacing: 0.2,
              )),
        ],
      ),
    );
  }

  Widget _catBadge(String category) {
    final color = _T.cat(category);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(category.toUpperCase(),
          style: TextStyle(
            color: color, fontSize: 9,
            fontWeight: FontWeight.w800, letterSpacing: 0.5,
          )),
    );
  }

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _T.crimson.withOpacity(0.07),
                shape: BoxShape.circle,
              ),
              child: Icon(icon,
                  color: _T.crimson.withOpacity(0.45), size: 36),
            ),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w800,
                  color: _T.textPrimary,
                )),
            const SizedBox(height: 6),
            Text(subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 12.5, color: _T.textSecondary)),
          ],
        ),
      ),
    );
  }

  // ─────────────────── SHIMMER SKELETONS ───

  Widget _shimmerRow({
    required int count,
    required double height,
    required double width,
    bool circular = false,
  }) {
    return SizedBox(
      height: height + 20,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: count,
        itemBuilder: (_, __) => _shimmerPulse(
          child: Container(
            width: width, height: height,
            margin: const EdgeInsets.only(right: 10),
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(circular ? width / 2 : 10),
            ),
          ),
        ),
      ),
    );
  }

  Widget _shimmerGrid() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2, crossAxisSpacing: 12,
        mainAxisSpacing: 12, childAspectRatio: 2.3,
      ),
      itemCount: 6,
      itemBuilder: (_, __) => _shimmerPulse(
        child: Container(
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }

  Widget _shimmerFeaturedCard() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      height: 130,
      decoration: BoxDecoration(
        color: Colors.grey.shade200,
        borderRadius: BorderRadius.circular(16),
      ),
      child: _shimmerPulse(child: const SizedBox.expand()),
    );
  }

  Widget _shimmerListItem() {
    return _shimmerPulse(
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        height: 90,
        decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }

  Widget _shimmerPulse({required Widget child}) {
    return AnimatedBuilder(
      animation: _shimmerAnim,
      builder: (_, __) {
        return ShaderMask(
          shaderCallback: (bounds) => LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Colors.grey.shade200,
              Colors.grey.shade100,
              Colors.grey.shade200,
            ],
            stops: [
              max(0, _shimmerAnim.value - 0.3),
              _shimmerAnim.value.clamp(0.0, 1.0),
              min(1, _shimmerAnim.value + 0.3),
            ],
          ).createShader(bounds),
          child: child,
        );
      },
    );
  }
}
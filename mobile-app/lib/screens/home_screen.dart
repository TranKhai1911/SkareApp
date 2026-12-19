import 'dart:async';
import 'package:flutter/material.dart';
import '../constants/colors.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/app_state.dart';
import 'category_products_screen.dart';
import 'daily_checkin_screen.dart';
import 'order_history_screen.dart';
import 'product_detail_screen.dart';

class HomeScreen extends StatefulWidget {
  final Function(int) onNavigateTab;
  final Function(String category)? onSelectCategory;

  const HomeScreen({
    super.key,
    required this.onNavigateTab,
    this.onSelectCategory,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final AppState _state = AppState.instance;
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final PageController _bannerController = PageController();

  String _searchQuery = '';
  String _selectedFilter = 'ALL';
  int _currentBannerPage = 0;
  bool _showBackToTop = false;
  Timer? _carouselTimer;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _state.init();
    _carouselTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_bannerController.hasClients) return;
      final next = (_currentBannerPage + 1) % 2;
      _bannerController.animateToPage(
        next,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeInOut,
      );
    });
  }

  void _onScroll() {
    final shouldShow = _scrollController.hasClients && _scrollController.offset > 320;
    if (shouldShow != _showBackToTop) {
      setState(() => _showBackToTop = shouldShow);
    }
  }

  @override
  void dispose() {
    _carouselTimer?.cancel();
    _scrollController.dispose();
    _bannerController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _openOrderHistory() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OrderHistoryScreen(
          onGoToCart: () => widget.onNavigateTab(3),
          onContinueShopping: () => widget.onNavigateTab(1),
        ),
      ),
    );
  }

  void _openCategoryFilter(String categoryName) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryProductsScreen(
          categoryTitle: categoryName,
          onGoToCart: () => widget.onNavigateTab(3),
        ),
      ),
    );
  }

  void _openProductDetail(Product product) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductDetailScreen(
          product: product,
          onGoToCart: () => widget.onNavigateTab(3),
        ),
      ),
    );
  }

  void _searchBrand(String brand) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CategoryProductsScreen(
          categoryTitle: 'Tất cả sản phẩm',
          initialBrand: brand,
          onGoToCart: () => widget.onNavigateTab(3),
        ),
      ),
    );
  }

  void _quickAddToCart(Product product) {
    if (product.stock <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sản phẩm hiện đang tạm hết hàng!'),
          backgroundColor: AppColors.dangerRed,
        ),
      );
      return;
    }
    _state.addToCart(product);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã thêm "${product.name}" vào giỏ hàng'),
        backgroundColor: AppColors.primaryTeal,
        duration: const Duration(seconds: 2),
        action: SnackBarAction(
          label: 'Xem giỏ',
          textColor: Colors.white,
          onPressed: () => widget.onNavigateTab(3),
        ),
      ),
    );
  }

  Widget _buildProductImage(
    String rawUrl, {
    BoxFit fit = BoxFit.contain,
    double fallbackSize = 36,
  }) {
    final resolved = ApiService.resolveImageUrl(rawUrl);
    if (resolved.isEmpty) {
      debugPrint('IMG_EMPTY: raw="$rawUrl"');
      return Icon(Icons.sanitizer_outlined, size: fallbackSize, color: AppColors.primaryTeal);
    }
    if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
      return Image.network(
        resolved,
        fit: fit,
        headers: const {'User-Agent': 'Mozilla/5.0'},
        errorBuilder: (context, error, stackTrace) {
          debugPrint('IMG_ERR [$resolved]: $error');
          return Icon(Icons.sanitizer_outlined, size: fallbackSize, color: AppColors.primaryTeal);
        },
      );
    }
    return Image.asset(
      resolved,
      fit: fit,
      errorBuilder: (context, error, stackTrace) {
        debugPrint('ASSET_ERR [$resolved]: $error');
        return Icon(Icons.sanitizer_outlined, size: fallbackSize, color: AppColors.primaryTeal);
      },
    );
  }
  
  List<_HomeCategory> _extractDynamicCategories() {
    final Map<String, _HomeCategory> catMap = {};
    for (final p in _state.products) {
      final catName = p.category.trim();
      if (catName.isEmpty) continue;
      catMap.putIfAbsent(
        catName,
        () => _HomeCategory(name: catName, imageUrl: p.imageUrl),
      );
    }
    return catMap.values.toList();
  }

  List<_HomeBrand> _extractDynamicBrands() {
    final Map<String, _HomeBrand> brandMap = {};
    for (final p in _state.products) {
      final bName = p.brand.trim();
      if (bName.isEmpty || bName.toLowerCase() == 'đang cập nhật') continue;
      final key = bName.toUpperCase();
      final existing = brandMap[key];
      if (existing == null) {
        brandMap[key] = _HomeBrand(
          name: bName,
          logoUrl: p.brandLogoUrl,
          fallbackImage: p.imageUrl,
          count: 1,
        );
      } else {
        existing.count += 1;
        if (existing.logoUrl.isEmpty && p.brandLogoUrl.isNotEmpty) {
          existing.logoUrl = p.brandLogoUrl;
        }
      }
    }
    return brandMap.values.toList();
  }

  List<Product> _getBestSellers() {
    final sorted = List<Product>.from(_state.products)
      ..sort((a, b) => b.soldCount.compareTo(a.soldCount));
    return sorted.take(6).toList();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _state,
      builder: (context, _) {
        final cartCount = _state.totalCartQuantity;

        return Scaffold(
          backgroundColor: const Color(0xFFF1F5F9),
          appBar: PreferredSize(
            preferredSize: const Size.fromHeight(62),
            child: Container(
              color: AppColors.primaryTeal,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 38,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: TextField(
                            controller: _searchController,
                            textAlignVertical: TextAlignVertical.center,
                            style: const TextStyle(fontSize: 13, color: AppColors.textDark),
                            onChanged: (val) => setState(() => _searchQuery = val.trim()),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: 'Tìm mỹ phẩm, thương hiệu, loại da...',
                              hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade500),
                              prefixIcon: const Icon(Icons.search, size: 19, color: Colors.grey),
                              prefixIconConstraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.close, size: 17, color: Colors.grey),
                                      padding: EdgeInsets.zero,
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                    )
                                  : null,
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      IconButton(
                        icon: const Icon(Icons.receipt_long_outlined, color: Colors.white, size: 22),
                        tooltip: 'Đơn hàng của tôi',
                        onPressed: _openOrderHistory,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                      const SizedBox(width: 12),
                      GestureDetector(
                        onTap: () => widget.onNavigateTab(3),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            const Padding(
                              padding: EdgeInsets.all(2),
                              child: Icon(Icons.shopping_bag_outlined, color: Colors.white, size: 23),
                            ),
                            if (cartCount > 0)
                              Positioned(
                                right: -5,
                                top: -4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF97316),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: AppColors.primaryTeal, width: 1.5),
                                  ),
                                  child: Text(
                                    cartCount > 99 ? '99+' : '$cartCount',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ),
                ),
              ),
            ),
          ),
          body: _buildBody(),
          floatingActionButton: _showBackToTop && _searchQuery.isEmpty
              ? FloatingActionButton.small(
                  onPressed: () {
                    _scrollController.animateTo(
                      0,
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutCubic,
                    );
                  },
                  backgroundColor: AppColors.primaryTeal,
                  foregroundColor: Colors.white,
                  tooltip: 'Lên đầu trang',
                  child: const Icon(Icons.keyboard_arrow_up_rounded, size: 24),
                )
              : null,
        );
      },
    );
  }

  Widget _buildBody() {
    if (_state.isLoadingCatalog && _state.products.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.primaryTeal),
      );
    }

    if (_state.products.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.inventory_2_outlined, size: 48, color: AppColors.textMuted),
              const SizedBox(height: 10),
              const Text(
                'Chưa tải được danh sách sản phẩm từ máy chủ.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, color: AppColors.textMuted),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _state.fetchCatalogFromApi,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryTeal,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Tải lại dữ liệu'),
              ),
            ],
          ),
        ),
      );
    }

    if (_searchQuery.isNotEmpty) {
      return _buildSearchResults();
    }

    return RefreshIndicator(
      color: AppColors.primaryTeal,
      onRefresh: _state.fetchCatalogFromApi,
      child: SingleChildScrollView(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeroBanner(),
            _build30DayCheckinQuickBanner(),
            _buildCategorySection(),
            _buildBrandsSection(),
            _buildBestSellersSection(),
            _buildSuggestedProductsSection(),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroBanner() {
    final slides = [
      _HeroSlide(
        badge: 'SKAREAPP • AI SOI BỀ MẶT DA',
        title: 'Phân Tích Da Chuẩn Y Khoa',
        subtitle: 'Nhận diện loại da, cấp độ mụn & gợi ý mỹ phẩm phù hợp trong 30s',
        cta: 'Soi Da Ngay',
        icon: Icons.face_retouching_natural_rounded,
        colors: const [AppColors.primaryTeal, AppColors.primaryDark],
        onTap: () => widget.onNavigateTab(2),
      ),
      _HeroSlide(
        badge: 'DƯỢC MỸ PHẨM CHÍNH HÃNG',
        title: 'Chăm Sóc Theo Phác Đồ Da Liễu',
        subtitle: 'Lựa chọn hoạt chất an toàn cho từng tình trạng da dầu, khô, mụn',
        cta: 'Xem Cửa Hàng',
        icon: Icons.medical_services_outlined,
        colors: const [Color(0xFF0E7490), Color(0xFF0369A1)],
        onTap: () => widget.onNavigateTab(1),
      ),
    ];

    return Column(
      children: [
        SizedBox(
          height: 176,
          child: PageView.builder(
            controller: _bannerController,
            itemCount: slides.length,
            onPageChanged: (idx) => setState(() => _currentBannerPage = idx),
            itemBuilder: (context, index) {
              final s = slides[index];
              return Container(
                margin: const EdgeInsets.fromLTRB(12, 12, 12, 6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: s.colors,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primaryTeal.withValues(alpha: 0.22),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -22,
                        top: -26,
                        child: Container(
                          width: 112,
                          height: 112,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.white.withValues(alpha: 0.08),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppColors.accentCyan,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      s.badge,
                                      style: const TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: Color(0xFF082F49),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    s.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    s.subtitle,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: Colors.white70,
                                      height: 1.25,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  SizedBox(
                                    height: 30,
                                    child: ElevatedButton.icon(
                                      onPressed: s.onTap,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.white,
                                        foregroundColor: AppColors.primaryDark,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(18),
                                        ),
                                        padding: const EdgeInsets.symmetric(horizontal: 12),
                                      ),
                                      icon: Icon(
                                        s.icon,
                                        size: 14,
                                        color: const Color(0xFF082F49),
                                      ),
                                      label: Text(
                                        s.cta,
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF082F49),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Icon(
                                s.icon,
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(slides.length, (i) {
              final active = i == _currentBannerPage;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 18 : 6,
                height: 6,
                decoration: BoxDecoration(
                  color: active ? AppColors.primaryTeal : Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(4),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  void _openDailyCheckin() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => const DailyCheckinScreen(),
      ),
    );
  }

  Widget _build30DayCheckinQuickBanner() {
    return GestureDetector(
      onTap: _openDailyCheckin,
      child: Container(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.primaryTeal.withValues(alpha: 0.35)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primarySubtle,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.calendar_month_rounded,
                color: AppColors.primaryTeal,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Điểm Danh Chăm Sóc Da 30 Ngày',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Soi da trước 19:00 • Hoàn thành checklist AI & theo dõi tiến triển',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.primaryTeal,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'Điểm danh',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategorySection() {
    final cats = _extractDynamicCategories();
    if (cats.isEmpty) return const SizedBox.shrink();

    const tints = [
      Color(0xFFF0FDFA),
      Color(0xFFEFF6FF),
      Color(0xFFF5F3FF),
      Color(0xFFFFF1F2),
      Color(0xFFFFFBEB),
      Color(0xFFECFDF5),
    ];

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 12),
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          _sectionHeader('Danh mục sản phẩm', onSeeAll: () => widget.onNavigateTab(1)),
          const SizedBox(height: 10),
          SizedBox(
            height: 108,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: cats.length,
              itemBuilder: (context, index) {
                final item = cats[index];
                final tint = tints[index % tints.length];
                return GestureDetector(
                  onTap: () => _openCategoryFilter(item.name),
                  child: Container(
                    width: 88,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      children: [
                        Container(
                          width: 68,
                          height: 68,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: tint,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: AppColors.borderSubtle.withValues(alpha: 0.7),
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: _buildProductImage(
                              item.imageUrl,
                              fallbackSize: 28,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          item.name,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textDark,
                            height: 1.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBrandsSection() {
    final brands = _extractDynamicBrands();
    if (brands.isEmpty) return const SizedBox.shrink();

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 12),
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          _sectionHeader(
            'Thương hiệu chính hãng',
            onSeeAll: () => _openCategoryFilter('Tất cả sản phẩm'),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 112,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: brands.length,
              itemBuilder: (context, index) {
                final b = brands[index];
                final imgUrl = b.logoUrl.isNotEmpty ? b.logoUrl : b.fallbackImage;

                return GestureDetector(
                  onTap: () => _searchBrand(b.name),
                  child: Container(
                    width: 126,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.borderSubtle),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.borderSubtle),
                          ),
                          child: _buildProductImage(
                            imgUrl,
                            fallbackSize: 24,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          b.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDark,
                          ),
                        ),
                        Text(
                          '${b.count} sản phẩm',
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBestSellersSection() {
    final bestSellers = _getBestSellers();
    if (bestSellers.isEmpty) return const SizedBox.shrink();

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 12),
      margin: const EdgeInsets.only(bottom: 8),
      child: Column(
        children: [
          _sectionHeader(
            'Top bán chạy',
            onSeeAll: () => _openCategoryFilter('Tất cả sản phẩm'),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 186,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: bestSellers.length,
              itemBuilder: (context, index) {
                final p = bestSellers[index];
                return GestureDetector(
                  onTap: () => _openProductDetail(p),
                  child: Container(
                    width: 140,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: _buildProductImage(p.imageUrl, fallbackSize: 32),
                              ),
                              Positioned(
                                top: 4,
                                left: 4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: index < 3
                                        ? const Color(0xFFF97316)
                                        : AppColors.primaryTeal,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '#${index + 1}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          p.formattedPrice,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFF97316),
                          ),
                        ),
                        Text(
                          'Đã bán ${p.soldCountLabel}',
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestedProductsSection() {
    final dynamicCats = _extractDynamicCategories();
    final filterChips = <_FilterChipData>[
      const _FilterChipData(key: 'ALL', label: 'Tất cả'),
      const _FilterChipData(key: 'SKIN:Da Dầu', label: 'Da Dầu'),
      const _FilterChipData(key: 'SKIN:Da Khô', label: 'Da Khô'),
      const _FilterChipData(key: 'SKIN:Da Thường', label: 'Da Thường'),
      ...dynamicCats.map((c) => _FilterChipData(key: 'CAT:${c.name}', label: c.name)),
    ];

    final filtered = _state.products.where((p) {
      if (_selectedFilter == 'ALL') return true;
      if (_selectedFilter.startsWith('SKIN:')) {
        final targetSkin = _selectedFilter.substring(5);
        return p.suitableSkinTypes.any(
          (t) => t == targetSkin || t == 'Mọi Loại Da',
        );
      }
      if (_selectedFilter.startsWith('CAT:')) {
        final targetCat = _selectedFilter.substring(4);
        return p.category == targetCat;
      }
      return true;
    }).toList();

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.only(top: 12, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            'Gợi ý theo tình trạng da',
            onSeeAll: () => widget.onNavigateTab(1),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: filterChips.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final chip = filterChips[index];
                final isSelected = chip.key == _selectedFilter;
                return ChoiceChip(
                  label: Text(chip.label),
                  selected: isSelected,
                  onSelected: (_) => setState(() => _selectedFilter = chip.key),
                  selectedColor: AppColors.primaryTeal,
                  backgroundColor: const Color(0xFFF1F5F9),
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  labelStyle: TextStyle(
                    fontSize: 11.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                    color: isSelected ? Colors.white : AppColors.textDark,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              child: Center(
                child: Text(
                  'Chưa có sản phẩm phù hợp với bộ lọc này.',
                  style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: filtered.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 0.68,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                ),
                itemBuilder: (context, index) => _buildGridProductCard(filtered[index]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildGridProductCard(Product p) {
    final isOutOfStock = p.stock <= 0;

    return GestureDetector(
      onTap: () => _openProductDetail(p),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(11)),
                    ),
                    child: _buildProductImage(p.imageUrl, fallbackSize: 44),
                  ),
                  if (p.discountPercentage > 0)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF97316),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '-${p.discountPercentage}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  if (isOutOfStock)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.dangerRed,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'Hết hàng',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.brand,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.primaryTeal,
                      fontWeight: FontWeight.w800,
                      fontSize: 10.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textDark,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.primarySubtle,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      p.skinSummary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.formattedPrice,
                              style: const TextStyle(
                                color: Color(0xFFF97316),
                                fontWeight: FontWeight.w800,
                                fontSize: 13.5,
                              ),
                            ),
                            if (p.discountPercentage > 0)
                              Text(
                                p.formattedOriginalPrice,
                                style: TextStyle(
                                  color: Colors.grey.shade400,
                                  fontSize: 10,
                                  decoration: TextDecoration.lineThrough,
                                ),
                              ),
                          ],
                        ),
                      ),
                      InkWell(
                        onTap: isOutOfStock ? null : () => _quickAddToCart(p),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            color: isOutOfStock
                                ? Colors.grey.shade300
                                : AppColors.primaryTeal,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.add_shopping_cart_rounded,
                            color: Colors.white,
                            size: 15,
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

  Widget _sectionHeader(String title, {VoidCallback? onSeeAll}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: AppColors.primaryDark,
            ),
          ),
          if (onSeeAll != null)
            GestureDetector(
              onTap: onSeeAll,
              child: const Row(
                children: [
                  Text(
                    'Xem tất cả',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryTeal,
                    ),
                  ),
                  SizedBox(width: 2),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: AppColors.primaryTeal,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSearchResults() {
    final q = _searchQuery.toLowerCase();
    final matches = _state.products.where((p) {
      return p.name.toLowerCase().contains(q) ||
          p.brand.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q) ||
          p.skinSummary.toLowerCase().contains(q);
    }).toList();

    if (matches.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Không tìm thấy sản phẩm phù hợp với "$_searchQuery".',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13.5),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: matches.length,
      separatorBuilder: (context, index) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final p = matches[index];
        return InkWell(
          onTap: () => _openProductDetail(p),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    width: 60,
                    height: 60,
                    padding: const EdgeInsets.all(6),
                    color: const Color(0xFFF8FAFC),
                    child: _buildProductImage(p.imageUrl, fallbackSize: 28),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.brand,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryTeal,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        p.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        p.formattedPrice,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFF97316),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add_shopping_cart_rounded, color: AppColors.primaryTeal),
                  onPressed: () => _quickAddToCart(p),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HomeCategory {
  final String name;
  final String imageUrl;

  const _HomeCategory({
    required this.name,
    required this.imageUrl,
  });
}

class _HomeBrand {
  final String name;
  String logoUrl;
  final String fallbackImage;
  int count;

  _HomeBrand({
    required this.name,
    required this.logoUrl,
    required this.fallbackImage,
    required this.count,
  });
}

class _HeroSlide {
  final String badge;
  final String title;
  final String subtitle;
  final String cta;
  final IconData icon;
  final List<Color> colors;
  final VoidCallback onTap;

  const _HeroSlide({
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.cta,
    required this.icon,
    required this.colors,
    required this.onTap,
  });
}

class _FilterChipData {
  final String key;
  final String label;

  const _FilterChipData({
    required this.key,
    required this.label,
  });
}
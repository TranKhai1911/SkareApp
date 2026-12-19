import 'package:flutter/material.dart';
import '../constants/colors.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/app_state.dart';
import 'category_products_screen.dart';
import 'product_detail_screen.dart';

class CategoryScreen extends StatefulWidget {
  final Function(Product) onAddToCart;
  final VoidCallback? onGoToCart;
  final String? initialCategory;

  const CategoryScreen({
    super.key,
    required this.onAddToCart,
    this.onGoToCart,
    this.initialCategory,
  });

  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  final AppState _state = AppState.instance;
  final TextEditingController _searchController = TextEditingController();

  String _selectedLeftCategory = 'Tất cả sản phẩm';
  String _selectedSkinFilter = 'Tất cả';
  String _searchQuery = '';

  final List<String> _skinFilters = const [
    'Tất cả',
    'Da dầu',
    'Da khô',
    'Da thường',
    'Mọi loại da',
    'Mụn cấp 1',
    'Mụn cấp 2',
  ];

  List<String> get _dynamicLeftCategories {
    final dbCats = _state.categories
        .map((c) => (c['name'] ?? '').toString().trim())
        .where((name) => name.isNotEmpty)
        .toList();
    return ['Tất cả sản phẩm', ...dbCats];
  }

  @override
  void initState() {
    super.initState();
    if (widget.initialCategory != null && widget.initialCategory!.isNotEmpty) {
      _selectedLeftCategory = widget.initialCategory!;
    }
  }

  @override
  void didUpdateWidget(covariant CategoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialCategory != null &&
        widget.initialCategory != oldWidget.initialCategory) {
      setState(() {
        _selectedLeftCategory = widget.initialCategory!;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Product> _getFilteredProducts() {
    final validCats = _dynamicLeftCategories;
    final activeCat = validCats.contains(_selectedLeftCategory)
        ? _selectedLeftCategory
        : 'Tất cả sản phẩm';

    return _state.products.where((p) {
      final matchLeft =
          activeCat == 'Tất cả sản phẩm' || p.category == activeCat;

      final matchSkin = _selectedSkinFilter == 'Tất cả' ||
          p.suitableSkinTypes.any(
            (s) => s.toLowerCase().contains(_selectedSkinFilter.toLowerCase()),
          );

      final q = _searchQuery.toLowerCase();
      final matchQuery = q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.brand.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q);

      return matchLeft && matchSkin && matchQuery;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _state,
      builder: (context, _) {
        final leftCategories = _dynamicLeftCategories;
        final activeCat = leftCategories.contains(_selectedLeftCategory)
            ? _selectedLeftCategory
            : 'Tất cả sản phẩm';
        final filteredProducts = _getFilteredProducts();

        return Scaffold(
          backgroundColor: Colors.white,
          appBar: PreferredSize(
            preferredSize: const Size.fromHeight(60),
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
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: TextField(
                            controller: _searchController,
                            textAlignVertical: TextAlignVertical.center,
                            style: const TextStyle(fontSize: 13, color: AppColors.textDark),
                            onChanged: (val) => setState(() => _searchQuery = val.trim()),
                            decoration: InputDecoration(
                              isDense: true,
                              hintText: 'Tìm sản phẩm skincare, thương hiệu...?',
                              hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade500),
                              suffixIcon: _searchQuery.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.close, size: 18, color: Colors.grey),
                                      padding: EdgeInsets.zero,
                                      onPressed: () {
                                        _searchController.clear();
                                        setState(() => _searchQuery = '');
                                      },
                                    )
                                  : const Icon(Icons.search, size: 20, color: Colors.grey),
                              suffixIconConstraints: const BoxConstraints(minWidth: 38, minHeight: 38),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      GestureDetector(
                        onTap: widget.onGoToCart,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            const Icon(Icons.shopping_cart_outlined, color: Colors.white, size: 23),
                            if (_state.totalCartQuantity > 0)
                              Positioned(
                                right: -5,
                                top: -5,
                                child: Container(
                                  padding: const EdgeInsets.all(3),
                                  decoration: const BoxDecoration(
                                    color: AppColors.accentRose,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    '${_state.totalCartQuantity}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // CỘT DANH MỤC ĐỘNG TỪ NEON DB
              Container(
                width: 108,
                color: const Color(0xFFF3F4F6),
                child: ListView.builder(
                  itemCount: leftCategories.length,
                  itemBuilder: (context, index) {
                    final cat = leftCategories[index];
                    final isSelected = cat == activeCat;
                    return InkWell(
                      onTap: () => setState(() => _selectedLeftCategory = cat),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 15),
                        decoration: BoxDecoration(
                          color: isSelected ? Colors.white : const Color(0xFFF3F4F6),
                          border: Border(
                            left: BorderSide(
                              color: isSelected ? const Color(0xFFF97316) : Colors.transparent,
                              width: 3,
                            ),
                            bottom: const BorderSide(color: Color(0xFFE5E7EB), width: 0.8),
                          ),
                        ),
                        child: Text(
                          cat,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.25,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                            color: isSelected ? const Color(0xFFF97316) : AppColors.textDark,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              // LƯỚI SẢN PHẨM THẬT BÊN PHẢI
              Expanded(
                child: Container(
                  color: Colors.white,
                  child: RefreshIndicator(
                    onRefresh: _state.fetchCatalogFromApi,
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  _searchQuery.isNotEmpty ? 'Kết quả tìm kiếm' : activeCat,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primaryTeal,
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => CategoryProductsScreen(
                                        categoryTitle: activeCat,
                                        onGoToCart: widget.onGoToCart,
                                      ),
                                    ),
                                  );
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AppColors.primarySubtle,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: AppColors.primaryTeal.withValues(alpha: 0.3)),
                                  ),
                                  child: const Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.filter_alt_outlined, size: 13, color: AppColors.primaryTeal),
                                      SizedBox(width: 3),
                                      Text(
                                        'Lọc Giá & Hãng',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: AppColors.primaryTeal,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 32,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _skinFilters.length,
                              separatorBuilder: (_, _) => const SizedBox(width: 6),
                              itemBuilder: (context, index) {
                                final f = _skinFilters[index];
                                final isSelected = f == _selectedSkinFilter;
                                return ChoiceChip(
                                  label: Text(f),
                                  selected: isSelected,
                                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  visualDensity: VisualDensity.compact,
                                  selectedColor: AppColors.primaryTeal,
                                  backgroundColor: const Color(0xFFF1F5F9),
                                  labelStyle: TextStyle(
                                    color: isSelected ? Colors.white : AppColors.textDark,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  onSelected: (_) => setState(() => _selectedSkinFilter = f),
                                );
                              },
                            ),
                          ),
                          const SizedBox(height: 12),
                          if (_state.isLoadingCatalog && _state.products.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 40),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else if (filteredProducts.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 32),
                              child: Center(
                                child: Text(
                                  'Chưa có sản phẩm phù hợp bộ lọc này.',
                                  style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                                ),
                              ),
                            )
                          else
                            GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: filteredProducts.length,
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                childAspectRatio: 0.62,
                                crossAxisSpacing: 8,
                                mainAxisSpacing: 8,
                              ),
                              itemBuilder: (context, index) {
                                return _buildProductGridCard(filteredProducts[index]);
                              },
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildProductImage(String rawUrl) {
    final resolved = ApiService.resolveImageUrl(rawUrl);
    if (resolved.isEmpty) {
      return const Icon(Icons.sanitizer, size: 42, color: AppColors.primaryTeal);
    }
    if (resolved.startsWith('http://') || resolved.startsWith('https://')) {
      return Image.network(
        resolved,
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) =>
            const Icon(Icons.sanitizer, size: 42, color: AppColors.primaryTeal),
      );
    }
    return Image.asset(
      resolved,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) =>
          const Icon(Icons.sanitizer, size: 42, color: AppColors.primaryTeal),
    );
  }

  Widget _buildProductGridCard(Product p) {
    final isOutOfStock = p.stock <= 0;

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProductDetailScreen(
              product: p,
              onGoToCart: widget.onGoToCart,
            ),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Center(child: _buildProductImage(p.imageUrl)),
                  if (p.discountPercentage > 0)
                    Positioned(
                      top: 0,
                      right: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.dangerRed,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          '-${p.discountPercentage}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  if (isOutOfStock)
                    Positioned(
                      top: 0,
                      left: 0,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.dangerRed,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'Hết hàng',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 5),
            Text(
              p.formattedPrice,
              style: const TextStyle(
                color: Color(0xFFDC2626),
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
              ),
            ),
            if (p.discountPercentage > 0)
              Text(
                p.formattedOriginalPrice,
                style: TextStyle(
                  color: Colors.grey.shade400,
                  fontSize: 9.5,
                  decoration: TextDecoration.lineThrough,
                ),
              ),
            const SizedBox(height: 3),
            Text(
              p.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                height: 1.2,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                p.suitableSkinTypes.first,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 9,
                  color: Color(0xFF475569),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              height: 26,
              child: ElevatedButton(
                onPressed: isOutOfStock ? null : () => widget.onAddToCart(p),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryTeal,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey.shade300,
                  disabledForegroundColor: Colors.grey.shade600,
                  padding: EdgeInsets.zero,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
                child: Text(
                  isOutOfStock ? 'Hết hàng' : 'Thêm vào giỏ',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
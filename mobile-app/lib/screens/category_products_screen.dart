import 'package:flutter/material.dart';
import '../constants/colors.dart';
import '../models/models.dart';
import '../services/app_state.dart';
import 'product_detail_screen.dart';

enum _PriceSort { none, asc, desc }

class CategoryProductsScreen extends StatefulWidget {
  final String categoryTitle;
  final String? initialBrand;
  final VoidCallback? onGoToCart;

  const CategoryProductsScreen({
    super.key,
    required this.categoryTitle,
    this.initialBrand,
    this.onGoToCart,
  });

  @override
  State<CategoryProductsScreen> createState() => _CategoryProductsScreenState();
}

class _CategoryProductsScreenState extends State<CategoryProductsScreen> {
  final AppState _state = AppState.instance;
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _minPriceController = TextEditingController();
  final TextEditingController _maxPriceController = TextEditingController();

  String _searchQuery = '';
  bool _sortBestSeller = false;
  _PriceSort _priceSort = _PriceSort.none;
  final Set<String> _selectedBrands = {};
  String _selectedPriceRange = 'Tất cả';
  String _selectedSkinType = 'Tất cả';
  String _selectedAcneLevel = 'Tất cả';

  final List<String> _priceRanges = const [
    'Tất cả',
    'Dưới 200k',
    '200k - 400k',
    '400k - 600k',
    'Trên 600k',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialBrand != null && widget.initialBrand!.trim().isNotEmpty) {
      _selectedBrands.add(widget.initialBrand!.trim().toUpperCase());
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _minPriceController.dispose();
    _maxPriceController.dispose();
    super.dispose();
  }

  List<Product> _baseCategoryProducts() {
    final title = widget.categoryTitle.trim();
    return _state.products.where((p) {
      if (title == 'Tất cả sản phẩm' || title == 'Chăm Sóc Da Mặt') {
        return true;
      }
      if (title == 'Dược Mỹ Phẩm Nhạy Cảm') {
        return p.suitableSkinTypes.any((s) => s.toLowerCase().contains('nhạy cảm'));
      }
      return p.category.trim().toLowerCase() == title.toLowerCase();
    }).toList();
  }

  List<String> _availableBrands(List<Product> base) {
    final brands = base
        .map((p) => p.brand.trim().toUpperCase())
        .where((b) => b.isNotEmpty && b != 'ĐANG CẬP NHẬT')
        .toSet()
        .toList();
    brands.sort();
    return brands;
  }

  bool _isAcneTag(String value) {
    return value.toLowerCase().contains('level');
  }

  List<String> _availableSkinTypes(List<Product> base) {
    final skins = <String>{};
    for (final p in base) {
      for (final s in p.suitableSkinTypes) {
        final clean = s.trim();
        if (clean.isNotEmpty && !_isAcneTag(clean)) {
          skins.add(clean);
        }
      }
    }
    final sorted = skins.toList()..sort();
    return ['Tất cả', ...sorted];
  }

  List<String> _availableAcneLevels(List<Product> base) {
    final levels = <String>{};
    for (final p in base) {
      for (final s in p.suitableSkinTypes) {
        final clean = s.trim();
        if (clean.isNotEmpty && _isAcneTag(clean)) {
          levels.add(clean);
        }
      }
    }
    final sorted = levels.toList()..sort();
    return ['Tất cả', ...sorted];
  }

  String _formatAcneLabel(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('0')) return '$raw (Không mụn)';
    if (lower.contains('1')) return '$raw (Mụn nhẹ)';
    if (lower.contains('2')) return '$raw (Mụn viêm)';
    return raw;
  }

  List<Product> _filteredProducts() {
    final base = _baseCategoryProducts();
    final minCustom = double.tryParse(_minPriceController.text.replaceAll('.', '').trim());
    final maxCustom = double.tryParse(_maxPriceController.text.replaceAll('.', '').trim());

    final list = base.where((p) {
      final q = _searchQuery.toLowerCase();
      final matchQuery = q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.brand.toLowerCase().contains(q) ||
          p.subCategory.toLowerCase().contains(q);

      final matchBrand = _selectedBrands.isEmpty ||
          _selectedBrands.contains(p.brand.trim().toUpperCase());

      final productSkins = p.suitableSkinTypes.where((s) => !_isAcneTag(s)).toList();
      final matchSkin = _selectedSkinType == 'Tất cả' ||
          productSkins.any((s) =>
              s.toLowerCase().contains(_selectedSkinType.toLowerCase()) ||
              s.toLowerCase().contains('mọi loại da'));

      final productAcne = p.suitableSkinTypes.where(_isAcneTag).toList();
      final matchAcne = _selectedAcneLevel == 'Tất cả' ||
          productAcne.any((a) => a.toLowerCase() == _selectedAcneLevel.toLowerCase());

      bool matchPrice = true;
      if (minCustom != null && p.price < minCustom) matchPrice = false;
      if (maxCustom != null && p.price > maxCustom) matchPrice = false;

      if (minCustom == null && maxCustom == null) {
        switch (_selectedPriceRange) {
          case 'Dưới 200k':
            matchPrice = p.price < 200000;
            break;
          case '200k - 400k':
            matchPrice = p.price >= 200000 && p.price <= 400000;
            break;
          case '400k - 600k':
            matchPrice = p.price > 400000 && p.price <= 600000;
            break;
          case 'Trên 600k':
            matchPrice = p.price > 600000;
            break;
        }
      }

      return matchQuery && matchBrand && matchSkin && matchAcne && matchPrice;
    }).toList();

    if (_priceSort == _PriceSort.asc) {
      list.sort((a, b) => a.price.compareTo(b.price));
    } else if (_priceSort == _PriceSort.desc) {
      list.sort((a, b) => b.price.compareTo(a.price));
    } else if (_sortBestSeller) {
      list.sort((a, b) => b.soldCount.compareTo(a.soldCount));
    }

    return list;
  }

  Widget _buildProductImage(String rawUrl) {
    final url = rawUrl.trim();
    if (url.isEmpty) {
      return const Icon(Icons.sanitizer, size: 46, color: AppColors.primaryTeal);
    }

    if (url.startsWith('http://') || url.startsWith('https://')) {
      return Image.network(
        url,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.sanitizer, size: 46, color: AppColors.primaryTeal),
      );
    }

    if (url.startsWith('/uploads/') || url.startsWith('uploads/')) {
      final normalized = url.startsWith('/') ? url : '/$url';
      return Image.network(
        'http://127.0.0.1:1911$normalized',
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.sanitizer, size: 46, color: AppColors.primaryTeal),
      );
    }

    return Image.asset(
      url,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) =>
          const Icon(Icons.sanitizer, size: 46, color: AppColors.primaryTeal),
    );
  }

  void _openFilterSheet({
    required List<String> brands,
    required List<String> skinTypes,
    required List<String> acneLevels,
  }) {
    final tempBrands = Set<String>.from(_selectedBrands);
    String tempPriceRange = _selectedPriceRange;
    String tempSkin = skinTypes.contains(_selectedSkinType) ? _selectedSkinType : 'Tất cả';
    String tempAcne = acneLevels.contains(_selectedAcneLevel) ? _selectedAcneLevel : 'Tất cả';
    final tempMin = TextEditingController(text: _minPriceController.text);
    final tempMax = TextEditingController(text: _maxPriceController.text);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  14,
                  16,
                  MediaQuery.of(ctx).viewInsets.bottom + 14,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Bộ lọc tìm kiếm',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close, size: 20),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                      const Divider(height: 12),

                      // 1. KHOẢNG GIÁ
                      const Text(
                        'Khoảng giá (VNĐ)',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: tempMin,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setModalState(() => tempPriceRange = 'Tất cả'),
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: 'Tối thiểu (VD: 150000)',
                                hintStyle: const TextStyle(fontSize: 11.5),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8),
                            child: Text('—', style: TextStyle(color: Colors.grey)),
                          ),
                          Expanded(
                            child: TextField(
                              controller: tempMax,
                              keyboardType: TextInputType.number,
                              onChanged: (_) => setModalState(() => tempPriceRange = 'Tất cả'),
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: 'Tối đa (VD: 500000)',
                                hintStyle: const TextStyle(fontSize: 11.5),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: _priceRanges.map((range) {
                          final selected = tempPriceRange == range &&
                              tempMin.text.isEmpty &&
                              tempMax.text.isEmpty;
                          return ChoiceChip(
                            label: Text(range),
                            selected: selected,
                            selectedColor: AppColors.primarySubtle,
                            side: BorderSide(
                              color: selected ? AppColors.primaryTeal : AppColors.borderSubtle,
                            ),
                            labelStyle: TextStyle(
                              fontSize: 11.5,
                              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                              color: selected ? AppColors.primaryTeal : AppColors.textDark,
                            ),
                            onSelected: (_) {
                              setModalState(() {
                                tempPriceRange = range;
                                tempMin.clear();
                                tempMax.clear();
                              });
                            },
                          );
                        }).toList(),
                      ),

                      // 2. THƯƠNG HIỆU
                      if (brands.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        const Text(
                          'Thương hiệu',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: brands.map((b) {
                            final selected = tempBrands.contains(b);
                            return FilterChip(
                              label: Text(b),
                              selected: selected,
                              selectedColor: AppColors.primarySubtle,
                              checkmarkColor: AppColors.primaryTeal,
                              side: BorderSide(
                                color: selected ? AppColors.primaryTeal : AppColors.borderSubtle,
                              ),
                              labelStyle: TextStyle(
                                fontSize: 11.5,
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                color: selected ? AppColors.primaryTeal : AppColors.textDark,
                              ),
                              onSelected: (val) {
                                setModalState(() {
                                  if (val) {
                                    tempBrands.add(b);
                                  } else {
                                    tempBrands.remove(b);
                                  }
                                });
                              },
                            );
                          }).toList(),
                        ),
                      ],

                      // 3. LOẠI DA PHÙ HỢP
                      if (skinTypes.length > 1) ...[
                        const SizedBox(height: 16),
                        const Text(
                          'Loại da phù hợp',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: skinTypes.map((skin) {
                            final selected = tempSkin == skin;
                            return ChoiceChip(
                              label: Text(skin),
                              selected: selected,
                              selectedColor: AppColors.primarySubtle,
                              side: BorderSide(
                                color: selected ? AppColors.primaryTeal : AppColors.borderSubtle,
                              ),
                              labelStyle: TextStyle(
                                fontSize: 11.5,
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                color: selected ? AppColors.primaryTeal : AppColors.textDark,
                              ),
                              onSelected: (_) => setModalState(() => tempSkin = skin),
                            );
                          }).toList(),
                        ),
                      ],

                      // 4. MỨC ĐỘ MỤN
                      if (acneLevels.length > 1) ...[
                        const SizedBox(height: 16),
                        const Text(
                          'Tình trạng / Mức độ mụn',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: acneLevels.map((lvl) {
                            final selected = tempAcne == lvl;
                            return ChoiceChip(
                              label: Text(lvl == 'Tất cả' ? lvl : _formatAcneLabel(lvl)),
                              selected: selected,
                              selectedColor: AppColors.primarySubtle,
                              side: BorderSide(
                                color: selected ? AppColors.primaryTeal : AppColors.borderSubtle,
                              ),
                              labelStyle: TextStyle(
                                fontSize: 11.5,
                                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                color: selected ? AppColors.primaryTeal : AppColors.textDark,
                              ),
                              onSelected: (_) => setModalState(() => tempAcne = lvl),
                            );
                          }).toList(),
                        ),
                      ],

                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 44,
                              child: OutlinedButton(
                                onPressed: () {
                                  setModalState(() {
                                    tempBrands.clear();
                                    tempPriceRange = 'Tất cả';
                                    tempSkin = 'Tất cả';
                                    tempAcne = 'Tất cả';
                                    tempMin.clear();
                                    tempMax.clear();
                                  });
                                },
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.textDark,
                                  side: const BorderSide(color: AppColors.borderSubtle),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                child: const Text(
                                  'Thiết lập lại',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: SizedBox(
                              height: 44,
                              child: ElevatedButton(
                                onPressed: () {
                                  setState(() {
                                    _selectedBrands
                                      ..clear()
                                      ..addAll(tempBrands);
                                    _selectedPriceRange = tempPriceRange;
                                    _selectedSkinType = tempSkin;
                                    _selectedAcneLevel = tempAcne;
                                    _minPriceController.text = tempMin.text;
                                    _maxPriceController.text = tempMax.text;
                                  });
                                  Navigator.pop(ctx);
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primaryTeal,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                                child: const Text(
                                  'Áp dụng',
                                  style: TextStyle(fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openBrandQuickPicker(List<String> brands) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Chọn thương hiệu',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark,
                      ),
                    ),
                    if (_selectedBrands.isNotEmpty)
                      TextButton(
                        onPressed: () {
                          setState(() => _selectedBrands.clear());
                          Navigator.pop(ctx);
                        },
                        child: const Text('Bỏ lọc', style: TextStyle(color: AppColors.dangerRed)),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: brands.map((b) {
                    final selected = _selectedBrands.contains(b);
                    return FilterChip(
                      label: Text(b),
                      selected: selected,
                      selectedColor: AppColors.primarySubtle,
                      checkmarkColor: AppColors.primaryTeal,
                      side: BorderSide(
                        color: selected ? AppColors.primaryTeal : AppColors.borderSubtle,
                      ),
                      onSelected: (val) {
                        setState(() {
                          if (val) {
                            _selectedBrands.add(b);
                          } else {
                            _selectedBrands.remove(b);
                          }
                        });
                        Navigator.pop(ctx);
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _state,
      builder: (context, _) {
        final base = _baseCategoryProducts();
        final brands = _availableBrands(base);
        final skinTypes = _availableSkinTypes(base);
        final acneLevels = _availableAcneLevels(base);
        final filtered = _filteredProducts();

        final activeFilterCount = _selectedBrands.length +
            (_selectedPriceRange != 'Tất cả' ||
                    _minPriceController.text.isNotEmpty ||
                    _maxPriceController.text.isNotEmpty
                ? 1
                : 0) +
            (_selectedSkinType != 'Tất cả' ? 1 : 0) +
            (_selectedAcneLevel != 'Tất cả' ? 1 : 0);

        return Scaffold(
          backgroundColor: const Color(0xFFF1F5F9),
          appBar: AppBar(
            backgroundColor: AppColors.primaryTeal,
            elevation: 0,
            titleSpacing: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
            title: Container(
              height: 36,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: TextField(
                controller: _searchController,
                textAlignVertical: TextAlignVertical.center,
                style: const TextStyle(fontSize: 12.5, color: AppColors.textDark),
                onChanged: (val) => setState(() => _searchQuery = val.trim()),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: 'Tìm trong ${widget.categoryTitle}...',
                  hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                  prefixIcon: const Icon(Icons.search, size: 18, color: Colors.grey),
                  prefixIconConstraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.close, size: 16, color: Colors.grey),
                          padding: EdgeInsets.zero,
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                ),
              ),
            ),
            actions: [
              IconButton(
                onPressed: () {
                  Navigator.pop(context);
                  widget.onGoToCart?.call();
                },
                icon: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Icon(Icons.shopping_cart_outlined, color: Colors.white, size: 22),
                    if (_state.totalCartQuantity > 0)
                      Positioned(
                        right: -5,
                        top: -4,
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
          body: Column(
            children: [
              // THANH SẮP XẾP & BỘ LỌC
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                ),
                child: Row(
                  children: [
                    _buildSortTab(
                      label: 'Liên quan',
                      active: !_sortBestSeller && _priceSort == _PriceSort.none,
                      onTap: () => setState(() {
                        _sortBestSeller = false;
                        _priceSort = _PriceSort.none;
                      }),
                    ),
                    _verticalDivider(),
                    _buildSortTab(
                      label: 'Bán chạy',
                      active: _sortBestSeller && _priceSort == _PriceSort.none,
                      onTap: () => setState(() {
                        _sortBestSeller = true;
                        _priceSort = _PriceSort.none;
                      }),
                    ),
                    _verticalDivider(),
                    _buildSortTab(
                      label: _priceSort == _PriceSort.asc
                          ? 'Giá ↑'
                          : _priceSort == _PriceSort.desc
                              ? 'Giá ↓'
                              : 'Giá ↕',
                      active: _priceSort != _PriceSort.none,
                      onTap: () {
                        setState(() {
                          if (_priceSort == _PriceSort.none) {
                            _priceSort = _PriceSort.asc;
                          } else if (_priceSort == _PriceSort.asc) {
                            _priceSort = _PriceSort.desc;
                          } else {
                            _priceSort = _PriceSort.none;
                          }
                        });
                      },
                    ),
                    if (brands.isNotEmpty) ...[
                      _verticalDivider(),
                      _buildSortTab(
                        label: _selectedBrands.isEmpty
                            ? 'Thương hiệu ▾'
                            : 'Hãng (${_selectedBrands.length})',
                        active: _selectedBrands.isNotEmpty,
                        onTap: () => _openBrandQuickPicker(brands),
                      ),
                    ],
                    _verticalDivider(),
                    InkWell(
                      onTap: () => _openFilterSheet(
                        brands: brands,
                        skinTypes: skinTypes,
                        acneLevels: acneLevels,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        child: Row(
                          children: [
                            Icon(
                              Icons.filter_alt_outlined,
                              size: 16,
                              color: activeFilterCount > 0
                                  ? const Color(0xFFF97316)
                                  : AppColors.textDark,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              activeFilterCount > 0 ? 'Lọc ($activeFilterCount)' : 'Lọc',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight:
                                    activeFilterCount > 0 ? FontWeight.w800 : FontWeight.w600,
                                color: activeFilterCount > 0
                                    ? const Color(0xFFF97316)
                                    : AppColors.textDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // THANH TRẠNG THÁI DANH MỤC & XÓA BỘ LỌC
              Container(
                width: double.infinity,
                color: const Color(0xFFF8FAFC),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        '${widget.categoryTitle} • ${filtered.length} sản phẩm',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryTeal,
                        ),
                      ),
                    ),
                    if (activeFilterCount > 0)
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedBrands.clear();
                            _selectedPriceRange = 'Tất cả';
                            _selectedSkinType = 'Tất cả';
                            _selectedAcneLevel = 'Tất cả';
                            _minPriceController.clear();
                            _maxPriceController.clear();
                          });
                        },
                        child: const Text(
                          'Xóa bộ lọc',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.dangerRed,
                          ),
                        ),
                      ),
                  ],
                ),
              ),

              // LƯỚI SẢN PHẨM 2 CỘT
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.search_off_rounded, size: 48, color: Colors.grey),
                              const SizedBox(height: 8),
                              const Text(
                                'Không có sản phẩm nào khớp bộ lọc hiện tại.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppColors.textMuted, fontSize: 13.5),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                onPressed: () {
                                  setState(() {
                                    _searchController.clear();
                                    _searchQuery = '';
                                    _selectedBrands.clear();
                                    _selectedPriceRange = 'Tất cả';
                                    _selectedSkinType = 'Tất cả';
                                    _selectedAcneLevel = 'Tất cả';
                                    _minPriceController.clear();
                                    _maxPriceController.clear();
                                  });
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primaryTeal,
                                  foregroundColor: Colors.white,
                                ),
                                child: const Text('Đặt lại bộ lọc'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.all(10),
                        itemCount: filtered.length,
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          childAspectRatio: 0.64,
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                        ),
                        itemBuilder: (context, index) => _buildProductCard(filtered[index]),
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSortTab({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w800 : FontWeight.w600,
              color: active ? const Color(0xFFF97316) : AppColors.textDark,
            ),
          ),
        ),
      ),
    );
  }

  Widget _verticalDivider() {
    return Container(width: 1, height: 16, color: const Color(0xFFE2E8F0));
  }

  Widget _buildProductCard(Product p) {
    final skinTag = p.suitableSkinTypes.isNotEmpty
        ? p.suitableSkinTypes.join(' • ')
        : p.category;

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
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 118,
              width: double.infinity,
              child: Stack(
                children: [
                  Container(
                    width: double.infinity,
                    height: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
                    ),
                    child: _buildProductImage(p.imageUrl),
                  ),
                  if (p.discountPercentage > 0)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF97316),
                          borderRadius: BorderRadius.circular(4),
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
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          p.formattedPrice,
                          style: const TextStyle(
                            color: Color(0xFFF97316),
                            fontWeight: FontWeight.w800,
                            fontSize: 13.5,
                          ),
                        ),
                        if (p.discountPercentage > 0) ...[
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              p.formattedOriginalPrice,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.grey.shade400,
                                fontSize: 10,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      p.brand.toUpperCase(),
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
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textDark,
                        height: 1.25,
                      ),
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            skinTag,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primaryTeal,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Đã bán ${p.soldCountLabel}',
                          style: const TextStyle(fontSize: 9.5, color: AppColors.textMuted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: double.infinity,
                      height: 28,
                      child: ElevatedButton(
                        onPressed: p.stock > 0
                            ? () {
                                _state.addToCart(p);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('Đã thêm "${p.name}" vào giỏ hàng!'),
                                    backgroundColor: AppColors.primaryTeal,
                                    duration: const Duration(seconds: 1),
                                  ),
                                );
                              }
                            : null,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primaryTeal,
                          foregroundColor: Colors.white,
                          padding: EdgeInsets.zero,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: Text(
                          p.stock > 0 ? 'Thêm vào giỏ' : 'Hết hàng',
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold),
                        ),
                      ),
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
}
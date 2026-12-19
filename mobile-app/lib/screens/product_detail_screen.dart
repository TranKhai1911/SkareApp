import 'package:flutter/material.dart';
import '../constants/colors.dart';
import '../models/models.dart';
import '../services/app_state.dart';
import 'checkout_screen.dart';

class ProductDetailScreen extends StatefulWidget {
  final Product product;
  final VoidCallback? onGoToCart;

  const ProductDetailScreen({
    super.key,
    required this.product,
    this.onGoToCart,
  });

  @override
  State<ProductDetailScreen> createState() => _ProductDetailScreenState();
}

class _ProductDetailScreenState extends State<ProductDetailScreen> {
  final AppState _state = AppState.instance;

  bool get _isFavorite => _state.isFavorite(widget.product.id);

  Widget _buildProductImage(String rawUrl) {
    final url = rawUrl.trim();
    if (url.isEmpty) {
      return const Icon(Icons.sanitizer, size: 90, color: AppColors.primaryTeal);
    }

    if (url.startsWith('http://') || url.startsWith('https://')) {
      return Image.network(
        url,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.sanitizer, size: 90, color: AppColors.primaryTeal),
      );
    }

    if (url.startsWith('/uploads/') || url.startsWith('uploads/')) {
      final normalized = url.startsWith('/') ? url : '/$url';
      return Image.network(
        'http://127.0.0.1:1911$normalized',
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) =>
            const Icon(Icons.sanitizer, size: 90, color: AppColors.primaryTeal),
      );
    }

    return Image.asset(
      url,
      fit: BoxFit.contain,
      errorBuilder: (_, __, ___) =>
          const Icon(Icons.sanitizer, size: 90, color: AppColors.primaryTeal),
    );
  }

  void _addToCart({bool openCart = false}) {
    _state.addToCart(widget.product);
    if (openCart && widget.onGoToCart != null) {
      Navigator.pop(context);
      widget.onGoToCart!();
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã thêm "${widget.product.name}" vào giỏ hàng!'),
        backgroundColor: AppColors.primaryTeal,
        action: widget.onGoToCart != null
            ? SnackBarAction(
                label: 'Xem giỏ',
                textColor: Colors.white,
                onPressed: () {
                  Navigator.pop(context);
                  widget.onGoToCart!();
                },
              )
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.product;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 92),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // KHUNG ẢNH SẢN PHẨM
                Container(
                  color: Colors.white,
                  padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 48),
                  child: SizedBox(
                    height: 260,
                    width: double.infinity,
                    child: Stack(
                      children: [
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: _buildProductImage(p.imageUrl),
                          ),
                        ),
                        if (p.discountPercentage > 0)
                          Positioned(
                            left: 14,
                            top: 10,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF97316),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'GIẢM ${p.discountPercentage}%',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        Positioned(
                          right: 12,
                          bottom: 10,
                          child: Row(
                            children: [
                              _circleIconButton(
                                Icons.ios_share,
                                onTap: () {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Đã sao chép liên kết sản phẩm ${p.name}'),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(width: 8),
                              _circleIconButton(
                                _isFavorite ? Icons.favorite : Icons.favorite_border,
                                iconColor: _isFavorite ? AppColors.accentRose : AppColors.textMuted,
                                onTap: () async {
                                  await _state.toggleFavorite(p.id);
                                  if (!context.mounted) return;
                                  setState(() {});
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        _isFavorite
                                            ? 'Đã thêm vào danh sách Yêu thích!'
                                            : 'Đã bỏ khỏi danh sách Yêu thích.',
                                      ),
                                      backgroundColor: AppColors.primaryTeal,
                                      duration: const Duration(seconds: 1),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const Divider(height: 1, color: Color(0xFFE2E8F0)),

                // GIÁ BÁN + THƯƠNG HIỆU + TÊN SẢN PHẨM
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            p.formattedPrice,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: Color(0xFFF97316),
                            ),
                          ),
                          if (p.discountPercentage > 0) ...[
                            const SizedBox(width: 10),
                            Text(
                              p.formattedOriginalPrice,
                              style: TextStyle(
                                fontSize: 14,
                                color: Colors.grey.shade500,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          ],
                        ],
                      ),

                      const SizedBox(height: 10),

                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.primarySubtle,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: AppColors.primaryTeal.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Text(
                              p.brand.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primaryTeal,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            p.category,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 8),
                      Text(
                        p.name,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textDark,
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Mã SP: ${p.sku}  •  Đã bán: ${p.soldCount}  •  Tồn kho: ${p.stock}',
                        style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                      ),

                      const SizedBox(height: 12),

                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: p.suitableSkinTypes.map((tag) {
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFECFDF5),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: const Color(0xFFA7F3D0)),
                            ),
                            child: Text(
                              'Phù hợp: $tag',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF047857),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 8),

                // THÔNG TIN CHI TIẾT SẢN PHẨM
                Container(
                  color: Colors.white,
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Thông tin chi tiết sản phẩm',
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textDark,
                        ),
                      ),
                      const Divider(height: 20),
                      _detailSection('Thương hiệu', p.brand),
                      const SizedBox(height: 12),
                      _detailSection('Danh mục', p.category),
                      const SizedBox(height: 12),
                      _detailSection('Đối tượng sử dụng', p.skinSummary),
                      const SizedBox(height: 12),
                      _detailSection('Mô tả & Công dụng nổi bật', p.description),
                      const SizedBox(height: 12),
                      _detailSection('Hướng dẫn sử dụng', p.usage),
                    ],
                  ),
                ),

                const SizedBox(height: 8),

                // GIỮ LẠI PHẦN ĐÁNH GIÁ TỪ KHÁCH HÀNG
                Container(
                  color: Colors.white,
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Đánh giá từ khách hàng đã soi da',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textDark,
                            ),
                          ),
                          Text(
                            '${p.rating} ★ (${p.ratingCount})',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFF97316),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _buildReviewItem(
                        name: 'Ngọc Anh',
                        skinTag: p.suitableSkinTypes.isNotEmpty
                            ? p.suitableSkinTypes.first
                            : 'Mọi Loại Da',
                        comment:
                            'Mình quét AI ra đúng loại da này và đặt dùng thử 2 tuần, bề mặt da dịu hơn hẳn và ít đổ dầu vùng chữ T.',
                        date: '2 ngày trước',
                      ),
                      const Divider(height: 20),
                      _buildReviewItem(
                        name: 'Minh Khoa',
                        skinTag: 'Đã xác nhận Soi Da AI',
                        comment:
                            'Hàng chính hãng đúng mô tả, đóng gói rất cẩn thận và giao nhanh.',
                        date: '5 ngày trước',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // NÚT ĐIỀU HƯỚNG TRÊN CÙNG
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            right: 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _floatingTopBtn(Icons.arrow_back, () => Navigator.pop(context)),
                ListenableBuilder(
                  listenable: _state,
                  builder: (context, _) {
                    final count = _state.totalCartQuantity;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        _floatingTopBtn(Icons.shopping_cart_outlined, () {
                          Navigator.pop(context);
                          widget.onGoToCart?.call();
                        }),
                        if (count > 0)
                          Positioned(
                            right: -2,
                            top: -2,
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: AppColors.accentRose,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '$count',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),

          // THANH HÀNH ĐỘNG DƯỚI CÙNG
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: p.stock > 0 ? () => _addToCart() : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryTeal,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          icon: const Icon(Icons.add_shopping_cart_rounded, size: 18),
                          label: const Text(
                            'THÊM VÀO\nGIỎ HÀNG',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 5,
                      child: SizedBox(
                        height: 46,
                        child: ElevatedButton.icon(
                          onPressed: p.stock > 0
                              ? () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => CheckoutScreen(
                                        items: [CartItem(product: widget.product, qty: 1)],
                                        clearCartOnSuccess: false,
                                        onGoToCart: widget.onGoToCart,
                                      ),
                                    ),
                                  );
                                }
                              : null,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFF97316),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                          icon: const Icon(Icons.payments_outlined, size: 19),
                          label: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                p.stock > 0 ? 'MUA HÀNG' : 'HẾT HÀNG',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              if (p.stock > 0)
                                const Text(
                                  'Thanh toán ngay',
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w500),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _floatingTopBtn(IconData icon, VoidCallback onTap) {
    return Material(
      color: Colors.black.withValues(alpha: 0.35),
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      ),
    );
  }

  Widget _circleIconButton(IconData icon, {Color? iconColor, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Icon(icon, size: 18, color: iconColor ?? AppColors.textMuted),
      ),
    );
  }

  Widget _detailSection(String title, String content) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: AppColors.primaryTeal,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          content,
          style: const TextStyle(fontSize: 13, color: AppColors.textDark, height: 1.45),
        ),
      ],
    );
  }

  Widget _buildReviewItem({
    required String name,
    required String skinTag,
    required String comment,
    required String date,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 13,
              backgroundColor: AppColors.primarySubtle,
              child: Text(
                name.substring(0, 1),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryTeal,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              name,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.primarySubtle,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                skinTag,
                style: const TextStyle(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryTeal,
                ),
              ),
            ),
            const Spacer(),
            Text(date, style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
          ],
        ),
        const SizedBox(height: 5),
        Row(
          children: List.generate(
            5,
            (_) => const Icon(Icons.star, size: 13, color: Color(0xFFF59E0B)),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          comment,
          style: const TextStyle(fontSize: 12.5, color: AppColors.textDark, height: 1.4),
        ),
      ],
    );
  }
}
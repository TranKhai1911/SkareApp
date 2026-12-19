import 'package:flutter/material.dart';
import '../constants/colors.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/app_state.dart';
import 'checkout_screen.dart';
import 'product_detail_screen.dart';
import 'shipping_address_screen.dart';

class CartScreen extends StatefulWidget {
  final VoidCallback onCheckoutSuccess;

  const CartScreen({super.key, required this.onCheckoutSuccess});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final AppState _state = AppState.instance;
  String _paymentMethod = 'COD (Thanh toán khi nhận hàng)';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _state.fetchCartFromApi();
    });
  }

  Future<void> _refreshCart() async {
    await Future.wait([
      _state.fetchCatalogFromApi(),
      _state.fetchCartFromApi(),
    ]);
  }

  void _showErrorSnack(String? message) {
    if (!mounted || message == null || message.trim().isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.dangerRed,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _confirmClearCart() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text(
          'Xóa toàn bộ giỏ hàng',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Bạn có chắc muốn xóa tất cả sản phẩm đang có trong giỏ hàng?',
          style: TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.dangerRed,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            child: const Text('Xóa hết'),
          ),
        ],
      ),
    );

    if (ok == true) {
      await _state.clearCart();
    }
  }

  Widget _buildProductImage(String rawUrl) {
    final url = rawUrl.trim();
    if (url.isEmpty) {
      return const Icon(Icons.sanitizer, color: AppColors.primaryTeal);
    }
    if (url.startsWith('http://') ||
        url.startsWith('https://') ||
        url.startsWith('/uploads/') ||
        url.startsWith('uploads/')) {
      return Image.network(
        ApiService.resolveImageUrl(url),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) =>
            const Icon(Icons.sanitizer, color: AppColors.primaryTeal),
      );
    }
    return Image.asset(
      url,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) =>
          const Icon(Icons.sanitizer, color: AppColors.primaryTeal),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _state,
      builder: (context, _) {
        final items = _state.cartItems;
        final hasStockIssue = items.any((it) {
          final stock = _state.getStockForCartItem(it);
          return stock <= 0 || it.qty > stock;
        });

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            backgroundColor: AppColors.primaryTeal,
            title: const Text(
              'Giỏ Hàng Của Bạn',
              style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
            ),
            elevation: 0,
            actions: [
              if (items.isNotEmpty)
                IconButton(
                  tooltip: 'Xóa toàn bộ giỏ hàng',
                  icon: const Icon(Icons.delete_sweep_outlined, color: Colors.white),
                  onPressed: _confirmClearCart,
                ),
            ],
          ),
          body: Column(
            children: [
              // ĐỊA CHỈ GIAO HÀNG
              InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ShippingAddressScreen(isFromCheckoutOrProfile: true),
                    ),
                  );
                },
                child: Container(
                  width: double.infinity,
                  color: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on, size: 18, color: AppColors.primaryTeal),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Địa chỉ giao hàng',
                              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                            ),
                            Text(
                              _state.fullAddressText.isNotEmpty
                                  ? _state.fullAddressText
                                  : 'Nhấn để nhập địa chỉ giao hàng',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Text(
                        'Thay đổi',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryTeal,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1),

              Expanded(
                child: RefreshIndicator(
                  color: AppColors.primaryTeal,
                  onRefresh: _refreshCart,
                  child: _state.isLoadingCart && items.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: const [
                            SizedBox(height: 160),
                            Center(
                              child: CircularProgressIndicator(color: AppColors.primaryTeal),
                            ),
                          ],
                        )
                      : items.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: const [
                                SizedBox(height: 150),
                                Icon(
                                  Icons.shopping_cart_outlined,
                                  size: 48,
                                  color: Colors.grey,
                                ),
                                SizedBox(height: 10),
                                Center(
                                  child: Text(
                                    'Giỏ hàng của quý khách hiện đang trống !!!',
                                    style: TextStyle(color: AppColors.textMuted, fontSize: 14),
                                  ),
                                ),
                              ],
                            )
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.all(12),
                              itemCount: items.length,
                              separatorBuilder: (context, index) => const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                return _buildCartItem(items[index], index);
                              },
                            ),
                ),
              ),

              // TỔNG KẾT & ĐẶT HÀNG
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 10,
                      offset: const Offset(0, -3),
                    ),
                  ],
                ),
                child: SafeArea(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (hasStockIssue)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: AppColors.dangerRed.withValues(alpha: 0.35),
                            ),
                          ),
                          child: const Text(
                            'Có sản phẩm vượt tồn kho hoặc đã hết hàng. Vui lòng điều chỉnh trước khi đặt hàng.',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.dangerRed,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      Row(
                        children: [
                          const Text(
                            'Thanh toán:',
                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: DropdownButton<String>(
                              value: _paymentMethod,
                              isExpanded: true,
                              isDense: true,
                              underline: const SizedBox.shrink(),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textDark,
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'COD (Thanh toán khi nhận hàng)',
                                  child: Text('COD (Thanh toán khi nhận hàng)'),
                                ),
                                DropdownMenuItem(
                                  value: 'Chuyển khoản ngân hàng (VietQR)',
                                  child: Text('Chuyển khoản ngân hàng (VietQR)'),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) setState(() => _paymentMethod = val);
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Tạm tính (${_state.totalCartQuantity} món):',
                            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                          Text(
                            formatVnd(_state.totalCartAmount),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      const Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Vận chuyển tiêu chuẩn:',
                            style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                          ),
                          Text(
                            'MIỄN PHÍ',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.successGreen,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Divider(height: 1),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Tổng thanh toán:',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textDark,
                            ),
                          ),
                          Text(
                            formatVnd(_state.totalCartAmount),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.dangerRed,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: ElevatedButton(
                          onPressed: items.isEmpty || hasStockIssue
                              ? null
                              : () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => CheckoutScreen(
                                        items: items,
                                        initialPaymentMethod: _paymentMethod,
                                        clearCartOnSuccess: true,
                                        onOrderSuccess: widget.onCheckoutSuccess,
                                      ),
                                    ),
                                  );
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primaryTeal,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          child: const Text(
                            'Tiến Hành Đặt Hàng',
                            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCartItem(CartItem item, int index) {
    final stock = _state.getStockForCartItem(item);
    final isOutOfStock = stock <= 0;
    final exceedsStock = stock > 0 && item.qty > stock;
    final atMaxStock = stock > 0 && item.qty >= stock;

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ProductDetailScreen(product: item.product)),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: (isOutOfStock || exceedsStock)
                ? AppColors.dangerRed.withValues(alpha: 0.5)
                : AppColors.borderSubtle,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(6),
              ),
              child: _buildProductImage(item.image),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.skinSuit,
                    style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatVnd(item.price),
                    style: const TextStyle(
                      color: Color(0xFFDC2626),
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                  if (isOutOfStock) ...[
                    const SizedBox(height: 3),
                    const Text(
                      'Tạm hết hàng — vui lòng xóa khỏi giỏ',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: AppColors.dangerRed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ] else if (exceedsStock) ...[
                    const SizedBox(height: 3),
                    Text(
                      'Kho chỉ còn $stock sản phẩm',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.dangerRed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                InkWell(
                  onTap: () async {
                    final res = await _state.removeCartItem(index);
                    if (res['success'] == false) {
                      _showErrorSnack(res['message']?.toString());
                    }
                  },
                  child: const Padding(
                    padding: EdgeInsets.only(bottom: 6),
                    child: Icon(Icons.delete_outline, size: 18, color: Colors.grey),
                  ),
                ),
                Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.borderSubtle),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: () async {
                          final res = await _state.decreaseQty(index);
                          if (res['success'] == false) {
                            _showErrorSnack(res['message']?.toString());
                          }
                        },
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          child: Icon(Icons.remove, size: 14, color: AppColors.textDark),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Text(
                          '${item.qty}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                      InkWell(
                        onTap: () async {
                          final res = await _state.increaseQty(index);
                          if (res['success'] == false) {
                            _showErrorSnack(res['message']?.toString());
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                          child: Icon(
                            Icons.add,
                            size: 14,
                            color: (isOutOfStock || atMaxStock)
                                ? Colors.grey.shade300
                                : AppColors.primaryTeal,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
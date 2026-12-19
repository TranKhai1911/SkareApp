import 'package:flutter/material.dart';
import '../constants/colors.dart';
import '../models/models.dart';
import '../services/app_state.dart';
import 'order_detail_screen.dart';
import 'product_detail_screen.dart';
import '../services/api_service.dart';

class OrderHistoryScreen extends StatefulWidget {
  final VoidCallback? onGoToCart;
  final VoidCallback? onContinueShopping;

  const OrderHistoryScreen({
    super.key,
    this.onGoToCart,
    this.onContinueShopping,
  });

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  final AppState _state = AppState.instance;
  int _selectedStatusIndex = 0;

  final List<String> _statusTabs = const [
    'Tất cả',
    'Mới đặt',
    'Đang xử lý',
    'Đang vận chuyển',
    'Thành công',
    'Đã hủy',
  ];

  @override
  void initState() {
    super.initState();
    _state.fetchOrdersFromApi();
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'Mới đặt':
        return AppColors.accentGold;
      case 'Đang xử lý':
        return AppColors.secondaryBlue;
      case 'Đang vận chuyển':
        return AppColors.infoBlue;
      case 'Thành công':
        return AppColors.successGreen;
      case 'Đã hủy':
        return AppColors.dangerRed;
      default:
        return AppColors.primaryTeal;
    }
  }

  Widget _buildProductImage(String rawUrl, {double fallbackSize = 32}) {
    final url = rawUrl.trim();
    if (url.isEmpty) {
      return Icon(Icons.sanitizer, size: fallbackSize, color: AppColors.primaryTeal);
    }
    if (url.startsWith('http://') ||
        url.startsWith('https://') ||
        url.startsWith('/uploads/') ||
        url.startsWith('uploads/')) {
      return Image.network(
        ApiService.resolveImageUrl(url),
        fit: BoxFit.contain,
        errorBuilder: (_, _, _) =>
            Icon(Icons.sanitizer, size: fallbackSize, color: AppColors.primaryTeal),
      );
    }
    return Image.asset(
      url,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) =>
          Icon(Icons.sanitizer, size: fallbackSize, color: AppColors.primaryTeal),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: AppColors.primaryTeal,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Đơn hàng của tôi',
          style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
        ),
        actions: [
          ListenableBuilder(
            listenable: _state,
            builder: (context, _) {
              final count = _state.totalCartQuantity;
              return IconButton(
                onPressed: () {
                  Navigator.pop(context);
                  widget.onGoToCart?.call();
                },
                icon: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    const Icon(Icons.shopping_cart_outlined, color: Colors.white, size: 23),
                    if (count > 0)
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
                            '$count',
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
              );
            },
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _state,
        builder: (context, _) {
          final currentStatus = _statusTabs[_selectedStatusIndex];
          final filteredOrders = _state.orders.where((o) {
            return currentStatus == 'Tất cả' || o.status == currentStatus;
          }).toList();

          final recommended = _state.products.take(6).toList();

          return RefreshIndicator(
            color: AppColors.primaryTeal,
            onRefresh: () => _state.fetchOrdersFromApi(),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: Column(
                children: [
                  // THANH TRẠNG THÁI ĐƠN HÀNG (Đã gỡ bỏ tab Mua online / Mua tại cửa hàng)
                  Container(
                    height: 44,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                    ),
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      itemCount: _statusTabs.length,
                      itemBuilder: (context, index) {
                        final isSelected = index == _selectedStatusIndex;
                        return GestureDetector(
                          onTap: () => setState(() => _selectedStatusIndex = index),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: isSelected
                                      ? const Color(0xFFF97316)
                                      : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                            ),
                            child: Text(
                              _statusTabs[index],
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                color: isSelected
                                    ? const Color(0xFFF97316)
                                    : AppColors.textDark,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),

                  // DANH SÁCH ĐƠN HÀNG HOẶC TRẠNG THÁI TRỐNG
                  if (_state.isLoadingOrders && filteredOrders.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(
                        child: CircularProgressIndicator(color: AppColors.primaryTeal),
                      ),
                    )
                  else if (filteredOrders.isEmpty)
                    Container(
                      width: double.infinity,
                      color: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
                      child: Column(
                        children: [
                          Container(
                            width: 96,
                            height: 96,
                            decoration: BoxDecoration(
                              color: AppColors.primarySubtle,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.primaryTeal.withValues(alpha: 0.2),
                              ),
                            ),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                const Icon(
                                  Icons.shopping_cart_outlined,
                                  size: 46,
                                  color: Color(0xFFF59E0B),
                                ),
                                Positioned(
                                  top: 14,
                                  right: 20,
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: AppColors.primaryTeal,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.checklist_rounded,
                                      size: 18,
                                      color: AppColors.primaryTeal,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Bạn chưa có đơn hàng nào',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                            ),
                          ),
                          const SizedBox(height: 18),
                          SizedBox(
                            width: double.infinity,
                            height: 44,
                            child: ElevatedButton(
                              onPressed: () {
                                Navigator.pop(context);
                                widget.onContinueShopping?.call();
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryTeal,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24),
                                ),
                              ),
                              child: const Text(
                                'Tiếp tục mua sắm',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
                      child: Column(
                        children: filteredOrders.map(_buildOrderCard).toList(),
                      ),
                    ),

                  // GỢI Ý SẢN PHẨM "CÓ THỂ BẠN THÍCH"
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 16, 12, 24),
                    child: Column(
                      children: [
                        const Text(
                          'Có thể bạn thích',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryTeal,
                          ),
                        ),
                        const SizedBox(height: 12),
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: recommended.length,
                          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            childAspectRatio: 0.62,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                          ),
                          itemBuilder: (context, index) {
                            return _buildRecommendedCard(recommended[index]);
                          },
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
    );
  }

  Widget _buildOrderCard(OrderRecord o) {
    final sColor = _statusColor(o.status);
    final canCancel = o.status == 'Mới đặt' || o.status == 'Đang xử lý';
    final firstImg = o.safeItems.isNotEmpty ? o.safeItems.first.image : '';

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => OrderDetailScreen(
              order: o,
              onGoToCart: widget.onGoToCart,
            ),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  o.id,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                    color: AppColors.primaryTeal,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: sColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    o.status,
                    style: TextStyle(
                      color: sColor,
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 54,
                  height: 54,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: _buildProductImage(firstImg, fallbackSize: 28),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Ngày đặt: ${o.date}',
                        style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        o.itemsSummary,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textDark,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Hình thức: ${o.paymentMethod}',
                        style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Tổng thanh toán:',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                ),
                Text(
                  formatVnd(o.totalAmount),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFDC2626),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  canCancel
                      ? 'Nhấn để xem chi tiết hoặc hủy đơn'
                      : 'Nhấn để xem chi tiết đơn hàng',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.primaryTeal,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Icon(Icons.chevron_right, size: 18, color: AppColors.primaryTeal),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecommendedCard(Product p) {
    final soldPercentText = '${(p.soldPercent * 100).round()}%';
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
            Expanded(
              child: Stack(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.vertical(top: Radius.circular(10)),
                    ),
                    child: _buildProductImage(p.imageUrl, fallbackSize: 46),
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
            Padding(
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
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          p.formattedOriginalPrice,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.grey.shade400,
                            fontSize: 10.5,
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    p.brand,
                    style: const TextStyle(
                      color: AppColors.primaryTeal,
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    p.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textDark,
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      if (p.ratingCount > 0) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF97316),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                p.rating.toStringAsFixed(1),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const Icon(Icons.star, color: Colors.white, size: 9.5),
                            ],
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '(${p.ratingCount})',
                          style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                        ),
                      ] else
                        const Text(
                          'Chưa có đánh giá',
                          style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                        ),
                      const Spacer(),
                      const Icon(
                        Icons.shopping_cart_outlined,
                        size: 11,
                        color: AppColors.textMuted,
                      ),
                      const SizedBox(width: 2),
                      Text(
                        p.soldCountLabel,
                        style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Stack(
                    alignment: Alignment.centerLeft,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: LinearProgressIndicator(
                          value: p.soldPercent.clamp(0.08, 1.0),
                          minHeight: 11,
                          backgroundColor: const Color(0xFFFFEDD5),
                          valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFFF97316)),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 6),
                        child: Text(
                          soldPercentText,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 8.5,
                            fontWeight: FontWeight.bold,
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
}
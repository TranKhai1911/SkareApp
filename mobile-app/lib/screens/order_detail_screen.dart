import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/colors.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/app_state.dart';
import 'checkout_screen.dart';
import 'product_detail_screen.dart';
import '../widgets/product_review_section.dart';

class OrderDetailScreen extends StatefulWidget {
  final OrderRecord order;
  final VoidCallback? onGoToCart;

  const OrderDetailScreen({
    super.key,
    required this.order,
    this.onGoToCart,
  });

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  // Cập nhật thông tin hỗ trợ chính thức của cửa hàng tại đây nếu cần
  static const String _supportHotline = '1900 6868';
  static const String _supportEmail = 'support@skareapp.vn';
  static const String _supportHours = '08:00 - 21:00 (Thứ 2 - Chủ nhật)';

  final AppState _state = AppState.instance;
  bool _isCancelling = false;
  bool _isConfirmingReceived = false;

  final Set<int> _reviewedProductIds = {};
  int? _checkingReviewProductId;

  @override
  void initState() {
    super.initState();
    _loadReviewedStatuses(widget.order);
  }

  Future<void> _loadReviewedStatuses(OrderRecord order) async {
    if (order.status != 'Thành công' || !order.isOnlineOrder) return;
    final orderId = order.numericId;
    if (orderId == null) return;

    final productIds = order.safeItems
        .map((e) => int.tryParse(e.product.id))
        .whereType<int>()
        .toSet();
    if (productIds.isEmpty) return;

    final nextReviewed = <int>{};
    await Future.wait(
      productIds.map((pid) async {
        final res = await ApiService.getReviewEligibility(pid);
        if (res['success'] == true) {
          final elig = ReviewEligibility.fromJson(res);
          if (elig.existingReviews.any((r) => r.orderId == orderId)) {
            nextReviewed.add(pid);
          }
        }
      }),
    );

    if (!mounted) return;
    setState(() {
      _reviewedProductIds
        ..clear()
        ..addAll(nextReviewed);
    });
  }

  Future<void> _openReviewSheetForItem(OrderRecord order, CartItem item) async {
    final orderId = order.numericId;
    final productId = int.tryParse(item.product.id);
    if (orderId == null || productId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không xác định được mã đơn hàng hoặc sản phẩm.'),
          backgroundColor: AppColors.dangerRed,
        ),
      );
      return;
    }

    setState(() => _checkingReviewProductId = productId);
    final res = await ApiService.getReviewEligibility(productId);
    if (!mounted) return;
    setState(() => _checkingReviewProductId = null);

    if (res['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['message']?.toString() ?? 'Không thể kiểm tra quyền đánh giá.',
          ),
          backgroundColor: AppColors.dangerRed,
        ),
      );
      return;
    }

    final eligibility = ReviewEligibility.fromJson(res);
    final existing = eligibility.existingReviews
        .cast<ExistingUserReview?>()
        .firstWhere((r) => r?.orderId == orderId, orElse: () => null);
    final canCreateForOrder =
        eligibility.eligibleOrders.any((o) => o.orderId == orderId);

    if (existing == null && !canCreateForOrder) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Chỉ đơn hàng đặt trực tuyến đã nhận hàng thành công mới có thể đánh giá.',
          ),
          backgroundColor: AppColors.dangerRed,
        ),
      );
      return;
    }

    final message = await showProductReviewFormSheet(
      context,
      productId: productId,
      productName: item.product.name,
      fixedOrderId: orderId,
      existingReview: existing,
    );
    if (!mounted || message == null) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.successGreen,
      ),
    );
    await _loadReviewedStatuses(order);
  }

  final List<String> _cancelReasons = const [
    'Muốn thay đổi địa chỉ giao hàng',
    'Muốn thay đổi sản phẩm / số lượng',
    'Tìm thấy ưu đãi khác tốt hơn',
    'Đổi ý, không muốn mua nữa',
    'Thời gian giao hàng dự kiến quá lâu',
  ];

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

  void _copyToClipboard(String value, String label) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã sao chép $label!'),
        backgroundColor: AppColors.primaryTeal,
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _showContactShopDialog(OrderRecord order) {
    final supportTemplate =
        'Xin chào SkareApp, mình cần hỗ trợ đơn hàng ${order.id} (SĐT: ${order.safeRecipientPhone}).';

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Row(
          children: [
            Icon(Icons.support_agent_rounded, color: AppColors.primaryTeal, size: 24),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Liên hệ Dược sĩ Skare',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Mã đơn cần hỗ trợ: ${order.id}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppColors.primaryTeal,
              ),
            ),
            const SizedBox(height: 10),
            _supportInfoRow(
              icon: Icons.phone_outlined,
              label: 'Hotline',
              value: _supportHotline,
              onCopy: () => _copyToClipboard(_supportHotline, 'số hotline'),
            ),
            const SizedBox(height: 8),
            _supportInfoRow(
              icon: Icons.email_outlined,
              label: 'Email',
              value: _supportEmail,
              onCopy: () => _copyToClipboard(_supportEmail, 'email hỗ trợ'),
            ),
            const SizedBox(height: 8),
            _supportInfoRow(
              icon: Icons.access_time_outlined,
              label: 'Giờ hỗ trợ',
              value: _supportHours,
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () =>
                    _copyToClipboard(supportTemplate, 'nội dung yêu cầu hỗ trợ'),
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text(
                  'Sao chép mã đơn & lời nhắn',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primaryTeal,
                  side: const BorderSide(color: AppColors.primaryTeal),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  Widget _supportInfoRow({
    required IconData icon,
    required String label,
    required String value,
    VoidCallback? onCopy,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.primaryTeal),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
            ],
          ),
        ),
        if (onCopy != null)
          IconButton(
            icon: const Icon(Icons.copy_rounded, size: 16, color: AppColors.primaryTeal),
            onPressed: onCopy,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          ),
      ],
    );
  }

  Future<void> _confirmOrderReceived(OrderRecord order) async {
    if (_isConfirmingReceived) return;

    final accepted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text(
          'Xác nhận đã nhận hàng',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Bạn xác nhận đã nhận đủ sản phẩm nguyên vẹn cho đơn ${order.id}? Trạng thái đơn sẽ được chuyển sang Thành công.',
          style: const TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Chưa nhận'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.successGreen,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            child: const Text('Đã nhận hàng'),
          ),
        ],
      ),
    );

    if (accepted != true || !mounted) return;

    setState(() => _isConfirmingReceived = true);
    try {
      final res = await _state.markOrderReceived(order.id);
      if (!mounted) return;
      final ok = res['success'] == true;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['message']?.toString() ??
                (ok
                    ? 'Đã xác nhận nhận hàng cho đơn ${order.id}.'
                    : 'Không thể xác nhận nhận hàng.'),
          ),
          backgroundColor: ok ? AppColors.successGreen : AppColors.dangerRed,
        ),
      );
      if (ok) {
        final refreshed = _state.orders.firstWhere(
          (o) => o.id == order.id,
          orElse: () => order,
        );
        await _loadReviewedStatuses(refreshed);
      }
    } finally {
      if (mounted) {
        setState(() => _isConfirmingReceived = false);
      }
    }
  }

  void _showCancelOrderSheet(OrderRecord order) {
    String selectedReason = _cancelReasons.first;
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
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Chọn Lý Do Hủy Đơn',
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
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFFBEB),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFFDE68A)),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline, size: 17, color: Color(0xFFB45309)),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Vui lòng chọn lý do hủy đơn. Đơn hàng sẽ được hủy, hoàn tồn kho và hoàn lượt mã giảm giá (nếu có).',
                              style: TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    ..._cancelReasons.map((reason) {
                      final isSelected = selectedReason == reason;
                      return InkWell(
                        onTap: () => setModalState(() => selectedReason = reason),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              Icon(
                                isSelected
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_off,
                                color: isSelected ? const Color(0xFFF97316) : Colors.grey,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  reason,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight:
                                        isSelected ? FontWeight.w600 : FontWeight.normal,
                                    color: AppColors.textDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton(
                        onPressed: _isCancelling
                            ? null
                            : () async {
                                setModalState(() => _isCancelling = true);
                                bool ok = false;
                                try {
                                  ok = await _state.cancelOrder(order.id, selectedReason);
                                } finally {
                                  _isCancelling = false;
                                }
                                if (!ctx.mounted) return;
                                Navigator.pop(ctx);
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      ok
                                          ? 'Đã hủy đơn hàng ${order.id} thành công.'
                                          : 'Không thể hủy đơn hàng này.',
                                    ),
                                    backgroundColor:
                                        ok ? AppColors.dangerRed : Colors.grey.shade800,
                                  ),
                                );
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFDC2626),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: _isCancelling
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'XÁC NHẬN HỦY ĐƠN',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Color _headerColor(String status) {
    switch (status) {
      case 'Mới đặt':
      case 'Đang xử lý':
        return AppColors.primaryTeal;
      case 'Đang vận chuyển':
        return AppColors.secondaryBlue;
      case 'Thành công':
        return AppColors.successGreen;
      case 'Đã hủy':
        return const Color(0xFF475569);
      default:
        return AppColors.primaryTeal;
    }
  }

  String _statusHeadline(String status) {
    switch (status) {
      case 'Mới đặt':
        return 'Đơn hàng đang chờ xác nhận';
      case 'Đang xử lý':
        return 'Dược sĩ đang đóng gói đơn hàng';
      case 'Đang vận chuyển':
        return 'Đơn hàng đang trên đường giao đến bạn';
      case 'Thành công':
        return 'Giao hàng thành công';
      case 'Đã hủy':
        return 'Đơn hàng đã bị hủy';
      default:
        return status;
    }
  }

  String _statusSubtitle(OrderRecord order) {
    switch (order.status) {
      case 'Mới đặt':
        return 'Bạn có thể hủy đơn miễn phí trước khi shop xác nhận và đóng gói.';
      case 'Đang xử lý':
        return 'Sản phẩm đang được kiểm tra và đóng gói. Cần hỗ trợ vui lòng bấm "Liên hệ Shop".';
      case 'Đang vận chuyển':
        return 'Shipper NowFree 2H sẽ liên hệ bạn qua số ${order.safeRecipientPhone}.';
      case 'Thành công':
        return 'Cảm ơn bạn đã tin tưởng Skare Medical Skincare!';
      case 'Đã hủy':
        return order.cancelReason != null
            ? 'Lý do: ${order.cancelReason}'
            : 'Đơn hàng đã được hủy theo yêu cầu.';
      default:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _state,
      builder: (context, _) {
        final order = _state.orders.firstWhere(
          (o) => o.id == widget.order.id,
          orElse: () => widget.order,
        );
        // Khớp đúng rule backend: chỉ hủy trực tiếp khi đơn còn ở PENDING ('Mới đặt')
        final canCancel = order.status == 'Mới đặt';
        final isProcessing = order.status == 'Đang xử lý';
        final isCancelledOrDone =
            order.status == 'Đã hủy' || order.status == 'Thành công';
        final orderItems = order.safeItems;

        return Scaffold(
          backgroundColor: const Color(0xFFF1F5F9),
          appBar: AppBar(
            backgroundColor: AppColors.primaryTeal,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: Colors.white),
              onPressed: () => Navigator.pop(context),
            ),
            title: const Text(
              'Thông tin đơn hàng',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          body: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      // 1. BANNER TRẠNG THÁI
                      Container(
                        width: double.infinity,
                        color: _headerColor(order.status),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _statusHeadline(order.status),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    _statusSubtitle(order),
                                    style: TextStyle(
                                      color: Colors.white.withValues(alpha: 0.9),
                                      fontSize: 12,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Icon(
                              order.status == 'Đã hủy'
                                  ? Icons.cancel_outlined
                                  : order.status == 'Thành công'
                                      ? Icons.verified_outlined
                                      : Icons.local_shipping_outlined,
                              color: Colors.white,
                              size: 38,
                            ),
                          ],
                        ),
                      ),

                      // 2. TIMELINE VẬN CHUYỂN
                      Container(
                        width: double.infinity,
                        color: Colors.white,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.local_shipping_outlined,
                                  size: 18,
                                  color: AppColors.primaryTeal,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Thông tin vận chuyển',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textDark,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            _buildTimelineStep(
                              title: order.status == 'Đã hủy'
                                  ? 'Đơn hàng đã hủy'
                                  : order.status == 'Thành công'
                                      ? 'Giao hàng thành công'
                                      : order.status == 'Đang vận chuyển'
                                          ? 'Đơn hàng đang được giao bởi NowFree 2H'
                                          : order.status == 'Đang xử lý'
                                              ? 'Đã xác nhận đơn hàng — Đang chuẩn bị hàng'
                                              : 'Đơn hàng đang chờ xác nhận từ Skare',
                              time: order.date,
                              isActive: true,
                              isCancelled: order.status == 'Đã hủy',
                            ),
                            const SizedBox(height: 6),
                            _buildTimelineStep(
                              title: 'Đặt hàng thành công (${order.id})',
                              time: order.date,
                              isActive: false,
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 8),

                      // 3. ĐỊA CHỈ NHẬN HÀNG
                      Container(
                        width: double.infinity,
                        color: Colors.white,
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 20,
                              color: AppColors.primaryTeal,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Địa chỉ nhận hàng',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Text(
                                    '${order.safeRecipientName}  |  ${order.safeRecipientPhone}',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textDark,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    order.shippingAddress,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: AppColors.textMuted,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 8),

                      // 4. DANH SÁCH SẢN PHẨM TRONG ĐƠN
                      Container(
                        width: double.infinity,
                        color: Colors.white,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryTeal,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: const Text(
                                    'Skare Mall',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  'Skare Dược Mỹ Phẩm Chính Hãng',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textDark,
                                  ),
                                ),
                              ],
                            ),
                            const Divider(height: 20),
                            if (orderItems.isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 10),
                                child: Text(
                                  'Không có dữ liệu chi tiết sản phẩm cho đơn hàng này.',
                                  style: TextStyle(fontSize: 12.5, color: AppColors.textMuted),
                                ),
                              )
                            else
                              ...orderItems.map((item) {
                                return InkWell(
                                  onTap: () {
                                    Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ProductDetailScreen(
                                          product: item.product,
                                          onGoToCart: widget.onGoToCart,
                                        ),
                                      ),
                                    );
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          width: 68,
                                          height: 68,
                                          padding: const EdgeInsets.all(4),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFF8FAFC),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(
                                              color: AppColors.borderSubtle,
                                            ),
                                          ),
                                          child: _buildProductImage(item.image),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                item.name,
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
                                                item.skinSuit,
                                                style: const TextStyle(
                                                  fontSize: 11,
                                                  color: AppColors.textMuted,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.spaceBetween,
                                                children: [
                                                  Text(
                                                    'x${item.qty}',
                                                    style: const TextStyle(
                                                      fontSize: 12,
                                                      color: AppColors.textMuted,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                                  ),
                                                  Text(
                                                    formatVnd(item.price),
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      fontWeight: FontWeight.w700,
                                                      color: AppColors.textDark,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              if (order.status == 'Thành công' &&
                                                  order.isOnlineOrder) ...[
                                                const SizedBox(height: 6),
                                                Align(
                                                  alignment: Alignment.centerRight,
                                                  child: Builder(
                                                    builder: (_) {
                                                      final pid =
                                                          int.tryParse(item.product.id);
                                                      final isReviewed = pid != null &&
                                                          _reviewedProductIds
                                                              .contains(pid);
                                                      final isChecking = pid != null &&
                                                          _checkingReviewProductId == pid;
                                                      return OutlinedButton.icon(
                                                        onPressed: isChecking
                                                            ? null
                                                            : () =>
                                                                _openReviewSheetForItem(
                                                                  order,
                                                                  item,
                                                                ),
                                                        icon: isChecking
                                                            ? const SizedBox(
                                                                width: 12,
                                                                height: 12,
                                                                child:
                                                                    CircularProgressIndicator(
                                                                  strokeWidth: 1.8,
                                                                  color: AppColors
                                                                      .primaryTeal,
                                                                ),
                                                              )
                                                            : Icon(
                                                                isReviewed
                                                                    ? Icons
                                                                        .edit_outlined
                                                                    : Icons
                                                                        .star_outline_rounded,
                                                                size: 14,
                                                              ),
                                                        label: Text(
                                                          isReviewed
                                                              ? 'Sửa đánh giá'
                                                              : 'Đánh giá',
                                                          style: const TextStyle(
                                                            fontSize: 11.5,
                                                            fontWeight: FontWeight.w700,
                                                          ),
                                                        ),
                                                        style: OutlinedButton.styleFrom(
                                                          foregroundColor:
                                                              AppColors.primaryTeal,
                                                          side: const BorderSide(
                                                            color: AppColors.primaryTeal,
                                                          ),
                                                          padding:
                                                              const EdgeInsets.symmetric(
                                                            horizontal: 10,
                                                            vertical: 4,
                                                          ),
                                                          minimumSize: Size.zero,
                                                          tapTargetSize:
                                                              MaterialTapTargetSize
                                                                  .shrinkWrap,
                                                          shape: RoundedRectangleBorder(
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                    6),
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            const Divider(height: 12),
                            _priceRow(
                              'Phí vận chuyển',
                              'Miễn phí',
                              valueColor: AppColors.successGreen,
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Thành tiền',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  formatVnd(order.totalAmount),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFFF97316),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 8),

                      // 5. THÔNG TIN THANH TOÁN & MÃ ĐƠN
                      Container(
                        width: double.infinity,
                        color: Colors.white,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Mã đơn hàng',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                                Row(
                                  children: [
                                    Text(
                                      order.id,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    GestureDetector(
                                      onTap: () =>
                                          _copyToClipboard(order.id, 'mã đơn ${order.id}'),
                                      child: const Text(
                                        'Sao chép',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primaryTeal,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            _priceRow('Phương thức thanh toán', order.paymentMethod),
                            const SizedBox(height: 8),
                            _priceRow('Thời gian đặt hàng', order.date),
                            if (order.cancelReason != null) ...[
                              const SizedBox(height: 8),
                              _priceRow(
                                'Lý do hủy đơn',
                                order.cancelReason!,
                                valueColor: AppColors.dangerRed,
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),

              // THANH HÀNH ĐỘNG DƯỚI CÙNG
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 8,
                      offset: const Offset(0, -2),
                    ),
                  ],
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      if (canCancel) ...[
                        Expanded(
                          child: SizedBox(
                            height: 44,
                            child: OutlinedButton(
                              onPressed: () => _showCancelOrderSheet(order),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.dangerRed,
                                side: const BorderSide(color: AppColors.dangerRed),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: const Text(
                                'Hủy đơn hàng',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: SizedBox(
                            height: 44,
                            child: ElevatedButton(
                              onPressed: () => _showContactShopDialog(order),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryTeal,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: const Text(
                                'Liên hệ Shop',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ] else if (isProcessing) ...[
                        Expanded(
                          child: SizedBox(
                            height: 44,
                            child: ElevatedButton.icon(
                              onPressed: () => _showContactShopDialog(order),
                              icon: const Icon(Icons.support_agent_rounded, size: 18),
                              label: const Text(
                                'Liên hệ Shop',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryTeal,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ] else if (order.status == 'Đang vận chuyển') ...[
                        Expanded(
                          child: SizedBox(
                            height: 44,
                            child: ElevatedButton(
                              onPressed: _isConfirmingReceived
                                  ? null
                                  : () => _confirmOrderReceived(order),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryTeal,
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: _isConfirmingReceived
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text(
                                      'Đã nhận được hàng',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                      ] else if (isCancelledOrDone && orderItems.isNotEmpty) ...[
                        Expanded(
                          child: SizedBox(
                            height: 44,
                            child: ElevatedButton(
                              onPressed: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => CheckoutScreen(
                                      items: orderItems,
                                      clearCartOnSuccess: false,
                                      onGoToCart: widget.onGoToCart,
                                    ),
                                  ),
                                );
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFFF97316),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              child: const Text(
                                'Mua lại đơn này',
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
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

  Widget _buildTimelineStep({
    required String title,
    required String time,
    required bool isActive,
    bool isCancelled = false,
  }) {
    final dotColor = isCancelled
        ? AppColors.dangerRed
        : isActive
            ? AppColors.successGreen
            : Colors.grey.shade400;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.normal,
                  color: isCancelled
                      ? AppColors.dangerRed
                      : isActive
                          ? AppColors.primaryTeal
                          : AppColors.textMuted,
                ),
              ),
              Text(
                time,
                style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _priceRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: valueColor ?? AppColors.textDark,
            ),
          ),
        ),
      ],
    );
  }
}
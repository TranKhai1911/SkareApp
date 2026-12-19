import 'package:flutter/material.dart';
import '../constants/colors.dart';
import '../models/models.dart';
import '../services/api_service.dart';

String _formatReviewDate(DateTime? raw) {
  if (raw == null) return '';
  final dt = raw.toLocal();
  final d = dt.day.toString().padLeft(2, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final h = dt.hour.toString().padLeft(2, '0');
  final min = dt.minute.toString().padLeft(2, '0');
  return '$d/$m/${dt.year} $h:$min';
}

String _formatSkinSnapshot(String? raw) {
  final t = (raw ?? '').trim();
  if (t.isEmpty) return '';
  switch (t.toLowerCase()) {
    case 'oily':
    case 'da dau':
    case 'da dầu':
      return 'Da Dầu';
    case 'dry':
    case 'da kho':
    case 'da khô':
      return 'Da Khô';
    case 'normal':
    case 'da thuong':
    case 'da thường':
      return 'Da Thường';
    default:
      return t;
  }
}

/// Mở bottom sheet viết mới hoặc chỉnh sửa đánh giá.
/// Trả về thông báo thành công từ server (String) nếu lưu thành công, ngược lại trả null.
Future<String?> showProductReviewFormSheet(
  BuildContext context, {
  required int productId,
  required String productName,
  List<EligibleReviewOrder> eligibleOrders = const [],
  int? fixedOrderId,
  ExistingUserReview? existingReview,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (ctx) => _ReviewFormSheet(
      productId: productId,
      productName: productName,
      eligibleOrders: eligibleOrders,
      fixedOrderId: fixedOrderId,
      existingReview: existingReview,
    ),
  );
}

class _ReviewFormSheet extends StatefulWidget {
  final int productId;
  final String productName;
  final List<EligibleReviewOrder> eligibleOrders;
  final int? fixedOrderId;
  final ExistingUserReview? existingReview;

  const _ReviewFormSheet({
    required this.productId,
    required this.productName,
    required this.eligibleOrders,
    this.fixedOrderId,
    this.existingReview,
  });

  @override
  State<_ReviewFormSheet> createState() => _ReviewFormSheetState();
}

class _ReviewFormSheetState extends State<_ReviewFormSheet> {
  late final TextEditingController _commentController;
  late int _rating;
  int? _selectedOrderId;
  bool _submitting = false;
  String? _errorText;

  bool get _isEdit => widget.existingReview != null;

  @override
  void initState() {
    super.initState();
    _rating = widget.existingReview?.rating ?? 5;
    _commentController = TextEditingController(
      text: widget.existingReview?.comment ?? '',
    );
    _selectedOrderId = widget.fixedOrderId ??
        (widget.eligibleOrders.isNotEmpty
            ? widget.eligibleOrders.first.orderId
            : null);
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  String _ratingLabel(int star) {
    switch (star) {
      case 5:
        return 'Rất hài lòng';
      case 4:
        return 'Hài lòng';
      case 3:
        return 'Bình thường';
      case 2:
        return 'Chưa hài lòng';
      case 1:
        return 'Không hài lòng';
      default:
        return '';
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final comment = _commentController.text.trim();
    if (comment.length < 5) {
      setState(() {
        _errorText = 'Nội dung đánh giá vui lòng nhập ít nhất 5 ký tự !!!';
      });
      return;
    }
    if (comment.length > 1000) {
      setState(() {
        _errorText = 'Nội dung đánh giá tối đa 1000 ký tự !!!';
      });
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    final res = _isEdit
        ? await ApiService.updateReview(
            reviewId: widget.existingReview!.reviewId,
            rating: _rating,
            comment: comment,
          )
        : await ApiService.createReview(
            productId: widget.productId,
            orderId: _selectedOrderId,
            rating: _rating,
            comment: comment,
          );

    if (!mounted) return;

    if (res['success'] == true) {
      Navigator.pop(
        context,
        res['message']?.toString() ??
            (_isEdit
                ? 'Cập nhật đánh giá thành công !!!'
                : 'Cảm ơn quý khách đã gửi đánh giá sản phẩm !!!'),
      );
      return;
    }

    setState(() {
      _submitting = false;
      _errorText = res['message']?.toString() ?? 'Không thể lưu đánh giá !!!';
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final displayOrderId = widget.existingReview?.orderId ?? widget.fixedOrderId;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _isEdit ? 'Chỉnh sửa đánh giá' : 'Viết đánh giá sản phẩm',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: _submitting ? null : () => Navigator.pop(context),
                  ),
                ],
              ),
              Text(
                widget.productName,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryTeal,
                ),
              ),
              const SizedBox(height: 10),
              if (displayOrderId != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.primarySubtle,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Đơn hàng đã nhận: #SKR-$displayOrderId',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryTeal,
                    ),
                  ),
                )
              else if (!_isEdit && widget.eligibleOrders.length > 1)
                DropdownButtonFormField<int>(
                  value: _selectedOrderId,
                  decoration: InputDecoration(
                    labelText: 'Chọn đơn hàng đã nhận',
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  items: widget.eligibleOrders.map((o) {
                    final dateText = _formatReviewDate(o.createdAt);
                    return DropdownMenuItem<int>(
                      value: o.orderId,
                      child: Text(
                        dateText.isNotEmpty
                            ? '#SKR-${o.orderId} ($dateText)'
                            : '#SKR-${o.orderId}',
                        style: const TextStyle(fontSize: 13),
                      ),
                    );
                  }).toList(),
                  onChanged: _submitting
                      ? null
                      : (v) => setState(() => _selectedOrderId = v),
                ),
              const SizedBox(height: 14),
              Center(
                child: Column(
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(5, (idx) {
                        final star = idx + 1;
                        return IconButton(
                          onPressed: _submitting
                              ? null
                              : () => setState(() => _rating = star),
                          icon: Icon(
                            star <= _rating
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            color: star <= _rating
                                ? const Color(0xFFF59E0B)
                                : Colors.grey.shade400,
                            size: 36,
                          ),
                        );
                      }),
                    ),
                    Text(
                      _ratingLabel(_rating),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _commentController,
                enabled: !_submitting,
                maxLines: 4,
                maxLength: 1000,
                decoration: InputDecoration(
                  hintText:
                      'Chia sẻ trải nghiệm thực tế về sản phẩm (tối thiểu 5 ký tự)...',
                  hintStyle: const TextStyle(fontSize: 13),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(
                      color: AppColors.primaryTeal,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
              if (_errorText != null) ...[
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.dangerRed.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: AppColors.dangerRed.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Text(
                    _errorText!,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.dangerRed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primaryTeal,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          _isEdit ? 'CẬP NHẬT ĐÁNH GIÁ' : 'GỬI ĐÁNH GIÁ',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ProductReviewSection extends StatefulWidget {
  final String productId;
  final String productName;
  final ValueChanged<ProductReviewSummary>? onSummaryChanged;

  const ProductReviewSection({
    super.key,
    required this.productId,
    required this.productName,
    this.onSummaryChanged,
  });

  @override
  State<ProductReviewSection> createState() => _ProductReviewSectionState();
}

class _ProductReviewSectionState extends State<ProductReviewSection> {
  ProductReviewSummary? _summary;
  ReviewEligibility? _eligibility;
  int? _currentUserId;
  bool _isLoggedIn = false;
  bool _isLoading = true;
  String? _errorMessage;

  int? get _numericProductId => int.tryParse(widget.productId);

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void didUpdateWidget(covariant ProductReviewSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.productId != widget.productId) {
      _loadAll();
    }
  }

  Future<void> _loadAll() async {
    final pid = _numericProductId;
    if (pid == null || pid <= 0) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'Mã sản phẩm không hợp lệ !!!';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final token = await ApiService.getToken();
    final loggedIn = token != null && token.isNotEmpty;
    int? userId;
    if (loggedIn) {
      final user = await ApiService.getCurrentUser();
      userId = int.tryParse((user?['user_id'] ?? user?['id'] ?? '').toString());
    }

    final results = await Future.wait([
      ApiService.getProductReviews(pid),
      if (loggedIn) ApiService.getReviewEligibility(pid),
    ]);

    if (!mounted) return;

    final reviewsRes = results[0];
    ProductReviewSummary? nextSummary;
    String? nextError;
    if (reviewsRes['success'] == true) {
      nextSummary = ProductReviewSummary.fromJson(reviewsRes);
      widget.onSummaryChanged?.call(nextSummary);
    } else {
      nextError = reviewsRes['message']?.toString() ?? 'Không tải được đánh giá !!!';
    }

    ReviewEligibility? nextEligibility;
    if (loggedIn && results.length > 1 && results[1]['success'] == true) {
      nextEligibility = ReviewEligibility.fromJson(results[1]);
    }

    setState(() {
      _isLoggedIn = loggedIn;
      _currentUserId = userId;
      _summary = nextSummary;
      _eligibility = nextEligibility;
      _errorMessage = nextError;
      _isLoading = false;
    });
  }

  bool _isOwnedByCurrentUser(ProductReview r) {
    if (!_isLoggedIn) return false;
    if (_eligibility != null &&
        _eligibility!.existingReviews.any((e) => e.reviewId == r.reviewId)) {
      return true;
    }
    if (_currentUserId != null && r.userId == _currentUserId) return true;
    return false;
  }

  Future<void> _openCreateReview() async {
    final pid = _numericProductId;
    if (pid == null || _eligibility == null || !_eligibility!.canReview) return;

    final message = await showProductReviewFormSheet(
      context,
      productId: pid,
      productName: widget.productName,
      eligibleOrders: _eligibility!.eligibleOrders,
    );
    if (!mounted || message == null) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.successGreen,
      ),
    );
    await _loadAll();
  }

  Future<void> _openEditReview(ProductReview review) async {
    final pid = _numericProductId;
    if (pid == null) return;

    final message = await showProductReviewFormSheet(
      context,
      productId: pid,
      productName: widget.productName,
      existingReview: ExistingUserReview(
        reviewId: review.reviewId,
        orderId: review.orderId,
        rating: review.rating,
        comment: review.comment,
        createdAt: review.createdAt,
        updatedAt: review.updatedAt,
      ),
    );
    if (!mounted || message == null) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.successGreen,
      ),
    );
    await _loadAll();
  }

  Future<void> _confirmDeleteReview(ProductReview review) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text(
          'Xóa đánh giá',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
        ),
        content: const Text(
          'Bạn có chắc muốn xóa đánh giá này? Sau khi xóa, bạn có thể viết đánh giá mới cho đơn hàng đó !!!',
          style: TextStyle(fontSize: 13, height: 1.4),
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
            child: const Text('Xóa'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final res = await ApiService.deleteReview(review.reviewId);
    if (!mounted) return;

    final ok = res['success'] == true;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          res['message']?.toString() ??
              (ok ? 'Xóa đánh giá thành công !!!' : 'Xóa đánh giá thất bại !!!'),
        ),
        backgroundColor: ok ? AppColors.successGreen : AppColors.dangerRed,
      ),
    );
    if (ok) {
      await _loadAll();
    }
  }

  Widget _buildStarsRow(num rating, {double size = 14}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        final star = index + 1;
        IconData icon;
        if (rating >= star) {
          icon = Icons.star_rounded;
        } else if (rating >= star - 0.5) {
          icon = Icons.star_half_rounded;
        } else {
          icon = Icons.star_outline_rounded;
        }
        return Icon(
          icon,
          size: size,
          color: const Color(0xFFF59E0B),
        );
      }),
    );
  }

  Widget _buildAvatar(ProductReview r) {
    final raw = (r.customerAvatar ?? '').trim();
    final initials = r.customerName.trim().isNotEmpty
        ? r.customerName.trim().substring(0, 1).toUpperCase()
        : 'K';

    final fallback = CircleAvatar(
      radius: 17,
      backgroundColor: AppColors.primarySubtle,
      child: Text(
        initials,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: AppColors.primaryTeal,
        ),
      ),
    );

    if (raw.isEmpty) return fallback;
    return ClipOval(
      child: Image.network(
        ApiService.resolveImageUrl(raw),
        width: 34,
        height: 34,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }

  Widget _buildEligibilityBanner() {
    if (!_isLoggedIn) {
      return _infoBanner(
        icon: Icons.lock_outline_rounded,
        bg: const Color(0xFFF8FAFC),
        border: AppColors.borderSubtle,
        color: AppColors.textMuted,
        text:
            'Đăng nhập và hoàn tất đơn mua trực tuyến để gửi đánh giá sản phẩm !!!',
      );
    }

    final eligibility = _eligibility;
    if (eligibility == null) {
      return const SizedBox.shrink();
    }

    if (eligibility.canReview) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _openCreateReview,
          icon: const Icon(Icons.rate_review_outlined, size: 18),
          label: Text(
            eligibility.eligibleOrders.length > 1
                ? 'Viết đánh giá (${eligibility.eligibleOrders.length} đơn chưa đánh giá)'
                : 'Viết đánh giá',
            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryTeal,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(vertical: 11),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      );
    }

    if (eligibility.hasDeliveredOnlineOrder) {
      return _infoBanner(
        icon: Icons.check_circle_outline_rounded,
        bg: AppColors.successGreen.withValues(alpha: 0.08),
        border: AppColors.successGreen.withValues(alpha: 0.28),
        color: AppColors.successGreen,
        text:
            'Quý khách đã đánh giá tất cả đơn hàng đã nhận cho sản phẩm này (có thể sửa/xóa bên dưới) !!!',
      );
    }

    return _infoBanner(
      icon: Icons.verified_user_outlined,
      bg: const Color(0xFFF8FAFC),
      border: AppColors.borderSubtle,
      color: AppColors.textMuted,
      text:
          'Chỉ khách hàng đã đặt hàng trực tuyến và nhận hàng thành công mới có thể đánh giá sản phẩm này !!!',
    );
  }

  Widget _infoBanner({
    required IconData icon,
    required Color bg,
    required Color border,
    required Color color,
    required String text,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, color: color, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: Colors.white,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _summary != null
                    ? 'Đánh giá sản phẩm (${_summary!.reviewCount})'
                    : 'Đánh giá sản phẩm',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
              if (!_isLoading)
                IconButton(
                  onPressed: _loadAll,
                  icon: const Icon(Icons.refresh_rounded, size: 19),
                  color: AppColors.primaryTeal,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  tooltip: 'Tải lại đánh giá',
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: CircularProgressIndicator(color: AppColors.primaryTeal),
              ),
            )
          else if (_errorMessage != null)
            _infoBanner(
              icon: Icons.error_outline_rounded,
              bg: AppColors.dangerRed.withValues(alpha: 0.08),
              border: AppColors.dangerRed.withValues(alpha: 0.25),
              color: AppColors.dangerRed,
              text: _errorMessage!,
            )
          else if (_summary != null) ...[
            // Tổng quan điểm sao
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 84,
                    child: Column(
                      children: [
                        Text(
                          _summary!.reviewCount > 0
                              ? _summary!.avgRating.toStringAsFixed(1)
                              : '0.0',
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFF59E0B),
                            height: 1.0,
                          ),
                        ),
                        const SizedBox(height: 4),
                        _buildStarsRow(_summary!.avgRating, size: 13),
                        const SizedBox(height: 3),
                        Text(
                          '${_summary!.reviewCount} đánh giá',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      children: List.generate(5, (i) {
                        final star = 5 - i;
                        final count = _summary!.ratingBreakdown[star] ?? 0;
                        final ratio = _summary!.reviewCount > 0
                            ? count / _summary!.reviewCount
                            : 0.0;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Row(
                            children: [
                              Text(
                                '$star',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textDark,
                                ),
                              ),
                              const Icon(
                                Icons.star_rounded,
                                size: 12,
                                color: Color(0xFFF59E0B),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: ratio,
                                    minHeight: 6,
                                    backgroundColor: const Color(0xFFE2E8F0),
                                    valueColor:
                                        const AlwaysStoppedAnimation<Color>(
                                      Color(0xFFF59E0B),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              SizedBox(
                                width: 20,
                                child: Text(
                                  '$count',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _buildEligibilityBanner(),
            const SizedBox(height: 12),
            if (_summary!.reviews.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Center(
                  child: Text(
                    'Chưa có lượt đánh giá nào cho sản phẩm này !!!',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              )
            else
              ..._summary!.reviews.map((review) {
                final isOwner = _isOwnedByCurrentUser(review);
                final skinLabel = _formatSkinSnapshot(review.skinTypeSnapshot);
                final dateLabel = _formatReviewDate(review.createdAt);
                final edited = review.updatedAt != null &&
                    review.createdAt != null &&
                    review.updatedAt!.difference(review.createdAt!).inSeconds >
                        5;

                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.borderSubtle),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildAvatar(review),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  review.customerName,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textDark,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    _buildStarsRow(review.rating, size: 13),
                                    if (review.isVerifiedPurchase)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 1.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.successGreen
                                              .withValues(alpha: 0.1),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          skinLabel.isNotEmpty
                                              ? 'Đã mua online · $skinLabel'
                                              : 'Đã mua online',
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.successGreen,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          if (isOwner)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  onPressed: () => _openEditReview(review),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 17,
                                    color: AppColors.primaryTeal,
                                  ),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 28,
                                    minHeight: 28,
                                  ),
                                  tooltip: 'Sửa đánh giá',
                                ),
                                IconButton(
                                  onPressed: () => _confirmDeleteReview(review),
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 17,
                                    color: AppColors.dangerRed,
                                  ),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 28,
                                    minHeight: 28,
                                  ),
                                  tooltip: 'Xóa đánh giá',
                                ),
                              ],
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        review.comment,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textDark,
                          height: 1.4,
                        ),
                      ),
                      if (dateLabel.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          edited ? '$dateLabel (đã chỉnh sửa)' : dateLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              }),
          ],
        ],
      ),
    );
  }
}
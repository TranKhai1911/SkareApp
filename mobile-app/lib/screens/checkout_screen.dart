import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../constants/colors.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/app_state.dart';
import 'order_history_screen.dart';
import 'shipping_address_screen.dart';

class CheckoutScreen extends StatefulWidget {
  final List<CartItem> items;
  final String? initialPaymentMethod;
  final bool clearCartOnSuccess;
  final VoidCallback? onGoToCart;
  final VoidCallback? onOrderSuccess;

  const CheckoutScreen({
    super.key,
    required this.items,
    this.initialPaymentMethod,
    this.clearCartOnSuccess = false,
    this.onGoToCart,
    this.onOrderSuccess,
  });

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final AppState _state = AppState.instance;
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _voucherController = TextEditingController();

  // Cấu hình tài khoản nhận chuyển khoản SePay (đồng bộ từ backend /api/orders/sepay-config)
  String _bankCode = 'ACB';
  String _bankName = 'ACB Bank';
  String _accountNumber = '19166691';
  String _accountHolder = 'TRAN KHAI';
  String _transferPrefix = 'SKR';

  late final List<CartItem> _checkoutItems;
  late String _selectedPaymentMethod;

  JsonMap? _appliedVoucher;
  int _serverDiscount = 0;
  bool _isApplyingVoucher = false;
  String? _voucherError;
  int _voucherReqVersion = 0;

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _checkoutItems = widget.items
        .map((e) => CartItem(product: e.product, qty: e.qty))
        .toList();
    _selectedPaymentMethod =
        widget.initialPaymentMethod ?? 'COD (Thanh toán khi nhận hàng)';
    _loadSepayConfig();
  }

  Future<void> _loadSepayConfig() async {
    final cfg = await ApiService.getSepayConfig();
    if (!mounted || cfg == null) return;
    setState(() {
      _bankCode = (cfg['bank_code'] ?? _bankCode).toString();
      _bankName = (cfg['bank_name'] ?? _bankName).toString();
      _accountNumber = (cfg['account_number'] ?? _accountNumber).toString();
      _accountHolder = (cfg['account_name'] ?? _accountHolder).toString();
      _transferPrefix = (cfg['transfer_prefix'] ?? _transferPrefix).toString();
    });
  }

  @override
  void dispose() {
    _noteController.dispose();
    _voucherController.dispose();
    super.dispose();
  }

  int get _subtotal => _checkoutItems.fold(0, (sum, e) => sum + (e.price * e.qty));

  int get _discount => _serverDiscount.clamp(0, _subtotal);

  int get _finalTotal => (_subtotal - _discount).clamp(0, _subtotal);

  bool get _isBankTransfer =>
      _selectedPaymentMethod == 'Chuyển khoản ngân hàng (VietQR)';

  List<JsonMap> get _itemsPayload => _checkoutItems
      .map((e) => {
            'product_id': int.tryParse(e.product.id) ?? 0,
            'quantity': e.qty,
          })
      .toList();

  String _buildTransferContent(int orderId) => '$_transferPrefix$orderId';

  String _buildSepayQrUrl(int orderId, int amount) {
    return Uri.https('qr.sepay.vn', '/img', {
      'acc': _accountNumber,
      'bank': _bankCode,
      'amount': amount.toString(),
      'des': _buildTransferContent(orderId),
    }).toString();
  }

  Future<void> _applyVoucherCode(String rawCode, {bool silent = false}) async {
    final code = rawCode.trim().toUpperCase();
    if (code.isEmpty) {
      if (!silent) {
        setState(() => _voucherError = 'Vui lòng nhập mã giảm giá.');
      }
      return;
    }

    final reqVersion = ++_voucherReqVersion;
    setState(() {
      _isApplyingVoucher = true;
      if (!silent) _voucherError = null;
    });

    final res = await ApiService.validateVoucher(
      code: code,
      items: _itemsPayload,
    );

    if (!mounted || reqVersion != _voucherReqVersion) return;

    if (res['success'] == true) {
      final serverDiscount =
          (double.tryParse(res['discount_amount']?.toString() ?? '0') ?? 0).round();
      final voucherData = res['voucher'] is Map
          ? Map<String, dynamic>.from(res['voucher'] as Map)
          : <String, dynamic>{'code': code};

      setState(() {
        _appliedVoucher = voucherData;
        _serverDiscount = serverDiscount;
        _voucherController.text = voucherData['code']?.toString() ?? code;
        _voucherError = null;
        _isApplyingVoucher = false;
      });

      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res['message']?.toString() ?? 'Đã áp dụng mã $code!',
            ),
            backgroundColor: AppColors.successGreen,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } else {
      final message = res['message']?.toString() ?? 'Mã giảm giá không hợp lệ.';
      setState(() {
        _isApplyingVoucher = false;
        _voucherError = message;
        if (silent) {
          _appliedVoucher = null;
          _serverDiscount = 0;
        }
      });

      if (silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã gỡ mã $code: $message'),
            backgroundColor: const Color(0xFFD97706),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  void _removeVoucher() {
    _voucherReqVersion++;
    setState(() {
      _appliedVoucher = null;
      _serverDiscount = 0;
      _voucherError = null;
      _isApplyingVoucher = false;
      _voucherController.clear();
    });
  }

  void _changeItemQty(int index, int delta) {
    final item = _checkoutItems[index];
    final nextQty = item.qty + delta;
    if (nextQty < 1 || nextQty > item.product.stock) return;

    setState(() {
      item.qty = nextQty;
    });

    if (_appliedVoucher != null) {
      final code = _appliedVoucher!['code']?.toString() ?? '';
      if (code.isNotEmpty) {
        _applyVoucherCode(code, silent: true);
      }
    }
  }

  Future<void> _openVoucherPicker() async {
    FocusScope.of(context).unfocus();
    final selectedCode = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _VoucherPickerSheet(
        subtotal: _subtotal,
        currentCode: _appliedVoucher?['code']?.toString(),
      ),
    );

    if (!mounted || selectedCode == null) return;
    if (selectedCode.isEmpty) {
      _removeVoucher();
    } else {
      await _applyVoucherCode(selectedCode);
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

  void _copyText(String value, String label) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Đã sao chép $label: $value'),
        backgroundColor: AppColors.primaryTeal,
        duration: const Duration(seconds: 1),
      ),
    );
  }

  Future<void> _confirmPayment() async {
    if (_isSubmitting) return;

    if (_state.fullAddressText.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng chọn hoặc nhập địa chỉ giao hàng trước khi thanh toán.'),
          backgroundColor: AppColors.dangerRed,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    try {
      // Chỉ gửi voucher_code lên backend; server tự kiểm tra và tính lại total_amount
      final order = await _state.placeCustomOrder(
        items: _checkoutItems,
        totalAmount: _finalTotal,
        paymentMethod: _isBankTransfer ? 'VIETQR' : 'COD',
        paymentStatus: 'UNPAID',
        voucherCode: _appliedVoucher?['code']?.toString(),
        note: _noteController.text.trim(),
        clearCart: _isBankTransfer ? false : widget.clearCartOnSuccess,
      );

      if (!mounted) return;
      setState(() => _isSubmitting = false);

      final serverTotal = order.totalAmount;

      if (_isBankTransfer && serverTotal > 0) {
        final numericOrderId =
            int.tryParse(order.id.replaceAll(RegExp(r'[^0-9]'), ''));
        if (numericOrderId == null) {
          throw Exception('Không xác định được mã đơn hàng để tạo mã QR SePay.');
        }

        final paid = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _SepayAutoPaymentDialog(
            orderId: numericOrderId,
            displayOrderId: order.id,
            amount: serverTotal,
            bankName: _bankName,
            accountHolder: _accountHolder,
            accountNumber: _accountNumber,
            transferContent: _buildTransferContent(numericOrderId),
            qrImageUrl: _buildSepayQrUrl(numericOrderId, serverTotal),
            onCopy: _copyText,
          ),
        );

        if (!mounted) return;

        if (paid == true) {
          if (widget.clearCartOnSuccess) {
            _state.clearCart();
          }
          await _state.refreshAfterPayment();
          if (!mounted) return;
          _showOrderSuccessDialog(order, isSepayPaid: true);
        } else {
          // Khách hủy hoặc quá hạn -> tự động hủy đơn tạm, hoàn tồn kho & hoàn lượt voucher
          await _state.cancelOrder(order.id, 'Khách hủy thanh toán SePay');
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Đã hủy phiên thanh toán SePay và hoàn lại tồn kho.'),
              backgroundColor: Color(0xFFD97706),
            ),
          );
        }
        return;
      }

      if (_isBankTransfer && serverTotal <= 0 && widget.clearCartOnSuccess) {
        _state.clearCart();
      }
      _showOrderSuccessDialog(order, isSepayPaid: false);
    } catch (e) {
      if (!mounted) return;
      final errorMsg = e.toString().replaceFirst('Exception: ', '');
      setState(() => _isSubmitting = false);

      if (_appliedVoucher != null &&
          (errorMsg.toLowerCase().contains('mã') ||
              errorMsg.toLowerCase().contains('voucher') ||
              errorMsg.toLowerCase().contains('lượt'))) {
        final code = _appliedVoucher!['code']?.toString() ?? '';
        if (code.isNotEmpty) {
          _applyVoucherCode(code, silent: true);
        }
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMsg),
          backgroundColor: AppColors.dangerRed,
        ),
      );
    }
  }

  void _showOrderSuccessDialog(OrderRecord order, {required bool isSepayPaid}) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Row(
          children: [
            const Icon(Icons.check_circle, color: AppColors.successGreen, size: 26),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                isSepayPaid ? 'Thanh Toán & Đặt Hàng Thành Công' : 'Đặt Hàng Thành Công',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textDark,
                ),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Mã đơn hàng: ${order.id}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.primaryTeal,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Hình thức: $_selectedPaymentMethod',
              style: const TextStyle(fontSize: 13),
            ),
            if (isSepayPaid) ...[
              const SizedBox(height: 4),
              const Text(
                'Trạng thái: SePay đã nhận tiền & tự động xác nhận đơn hàng',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.successGreen,
                ),
              ),
            ],
            const SizedBox(height: 4),
            Text(
              'Tổng thanh toán: ${formatVnd(order.totalAmount)}',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: AppColors.dangerRed,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Giao đến: ${order.shippingAddress}',
              style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pop(context, true);
              widget.onOrderSuccess?.call();
            },
            child: const Text('Đóng'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(
                  builder: (_) => OrderHistoryScreen(onGoToCart: widget.onGoToCart),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryTeal,
              foregroundColor: Colors.white,
            ),
            child: const Text('Xem đơn hàng'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appliedCode = _appliedVoucher?['code']?.toString();

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.primaryTeal,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Thanh Toán Đơn Hàng',
          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
      body: ListenableBuilder(
        listenable: _state,
        builder: (context, _) {
          return Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. ĐỊA CHỈ NHẬN HÀNG
                      InkWell(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  const ShippingAddressScreen(isFromCheckoutOrProfile: true),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.borderSubtle),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.location_on, color: AppColors.primaryTeal, size: 22),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Địa chỉ nhận hàng',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.primaryTeal,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${_state.fullName} • ${_state.phone}',
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.textDark,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _state.fullAddressText.isNotEmpty
                                          ? _state.fullAddressText
                                          : 'Nhấn để chọn địa chỉ giao hàng',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.textMuted,
                                        height: 1.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right, color: Colors.grey),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 2. DANH SÁCH SẢN PHẨM THANH TOÁN
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Sản phẩm thanh toán',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textDark,
                              ),
                            ),
                            const SizedBox(height: 10),
                            ..._checkoutItems.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final item = entry.value;
                              return Padding(
                                padding: EdgeInsets.only(
                                  bottom: idx == _checkoutItems.length - 1 ? 0 : 10,
                                ),
                                child: Row(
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
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.textDark,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            formatVnd(item.price),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFFF97316),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      decoration: BoxDecoration(
                                        border: Border.all(color: AppColors.borderSubtle),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          InkWell(
                                            onTap: item.qty > 1
                                                ? () => _changeItemQty(idx, -1)
                                                : null,
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 5,
                                              ),
                                              child: Icon(
                                                Icons.remove,
                                                size: 14,
                                                color: item.qty > 1
                                                    ? AppColors.textDark
                                                    : Colors.grey.shade300,
                                              ),
                                            ),
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.symmetric(horizontal: 6),
                                            child: Text(
                                              '${item.qty}',
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                          InkWell(
                                            onTap: item.qty < item.product.stock
                                                ? () => _changeItemQty(idx, 1)
                                                : null,
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 5,
                                              ),
                                              child: Icon(
                                                Icons.add,
                                                size: 14,
                                                color: item.qty < item.product.stock
                                                    ? AppColors.primaryTeal
                                                    : Colors.grey.shade300,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 3. MÃ GIẢM GIÁ (TỪ DATABASE) & GHI CHÚ
                      Container(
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
                                const Row(
                                  children: [
                                    Icon(
                                      Icons.local_offer_outlined,
                                      color: Color(0xFFF97316),
                                      size: 19,
                                    ),
                                    SizedBox(width: 6),
                                    Text(
                                      'Mã giảm giá',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.textDark,
                                      ),
                                    ),
                                  ],
                                ),
                                InkWell(
                                  onTap: _openVoucherPicker,
                                  borderRadius: BorderRadius.circular(6),
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Chọn mã',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primaryTeal,
                                          ),
                                        ),
                                        Icon(
                                          Icons.chevron_right,
                                          size: 18,
                                          color: AppColors.primaryTeal,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _voucherController,
                                    textCapitalization: TextCapitalization.characters,
                                    onSubmitted: (val) => _applyVoucherCode(val),
                                    decoration: InputDecoration(
                                      isDense: true,
                                      hintText: 'Nhập mã (vd: SKAREAPP)',
                                      hintStyle: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.textMuted,
                                      ),
                                      contentPadding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 11,
                                      ),
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                SizedBox(
                                  height: 40,
                                  child: ElevatedButton(
                                    onPressed: _isApplyingVoucher
                                        ? null
                                        : () => _applyVoucherCode(_voucherController.text),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.primaryTeal,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                    child: _isApplyingVoucher
                                        ? const SizedBox(
                                            width: 16,
                                            height: 16,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Text(
                                            'Áp dụng',
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                  ),
                                ),
                              ],
                            ),
                            if (_voucherError != null) ...[
                              const SizedBox(height: 6),
                              Text(
                                _voucherError!,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.dangerRed,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            if (appliedCode != null && _discount > 0) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0FDFA),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: AppColors.primaryTeal.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.check_circle,
                                      size: 16,
                                      color: AppColors.successGreen,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Đã áp dụng $appliedCode • Giảm ${formatVnd(_discount)}',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.primaryDark,
                                        ),
                                      ),
                                    ),
                                    InkWell(
                                      onTap: _removeVoucher,
                                      child: const Icon(
                                        Icons.close,
                                        size: 16,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const Divider(height: 20),
                            TextField(
                              controller: _noteController,
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: 'Ghi chú cho shop (nếu có)',
                                labelStyle: const TextStyle(
                                  fontSize: 12.5,
                                  color: AppColors.textMuted,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 4. PHƯƠNG THỨC THANH TOÁN (COD + CHUYỂN KHOẢN VIETQR)
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Phương thức thanh toán',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textDark,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _buildPaymentOption(
                              title: 'COD (Thanh toán khi nhận hàng)',
                              subtitle: 'Kiểm tra tem niêm phong trước khi trả tiền mặt',
                              icon: Icons.payments_outlined,
                            ),
                            _buildPaymentOption(
                              title: 'Chuyển khoản ngân hàng (VietQR)',
                              subtitle: 'Quét mã QR động tự điền đúng số tiền & nội dung',
                              icon: Icons.qr_code_2_rounded,
                            ),

                            if (_isBankTransfer)
                              Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(top: 4),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF0FDFA),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: AppColors.primaryTeal.withValues(alpha: 0.4),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Row(
                                      children: [
                                        Icon(Icons.verified_user_outlined,
                                            size: 18, color: AppColors.primaryTeal),
                                        SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            'Thanh toán tự động qua SePay',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w800,
                                              color: AppColors.primaryDark,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    const Text(
                                      'Bấm "THANH TOÁN BẰNG SEPAY QR" bên dưới để tạo mã QR chính xác cho đơn hàng. Sau khi chuyển khoản thành công, đơn hàng sẽ tự động được xác nhận mà không cần bấm nút xác nhận thủ công.',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textMuted,
                                        height: 1.35,
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    _bankInfoRow('Ngân hàng:', _bankName),
                                    const SizedBox(height: 5),
                                    _bankInfoRow('Chủ tài khoản:', _accountHolder),
                                    const SizedBox(height: 5),
                                    _bankInfoRow('Số tài khoản:', _accountNumber),
                                    const SizedBox(height: 5),
                                    _bankInfoRow(
                                      'Số tiền:',
                                      formatVnd(_finalTotal),
                                      valueColor: AppColors.dangerRed,
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 5. CHI TIẾT THANH TOÁN
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.borderSubtle),
                        ),
                        child: Column(
                          children: [
                            _summaryRow('Tạm tính', formatVnd(_subtotal)),
                            const SizedBox(height: 6),
                            _summaryRow(
                              'Phí vận chuyển (NowFree 2H)',
                              'MIỄN PHÍ',
                              valueColor: AppColors.successGreen,
                            ),
                            if (_discount > 0 && appliedCode != null) ...[
                              const SizedBox(height: 6),
                              _summaryRow(
                                'Mã giảm giá ($appliedCode)',
                                '-${formatVnd(_discount)}',
                                valueColor: const Color(0xFFF97316),
                              ),
                            ],
                            const Divider(height: 18),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Tổng thanh toán',
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                                ),
                                Text(
                                  formatVnd(_finalTotal),
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                    color: AppColors.dangerRed,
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
              ),

              // THANH XÁC NHẬN DƯỚI CÙNG
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'Tổng thanh toán',
                              style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                            ),
                            Text(
                              formatVnd(_finalTotal),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: AppColors.dangerRed,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SizedBox(
                          height: 46,
                          child: ElevatedButton(
                            onPressed: _isSubmitting ? null : _confirmPayment,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: _isBankTransfer
                                  ? AppColors.primaryTeal
                                  : const Color(0xFFF97316),
                              foregroundColor: Colors.white,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                            child: _isSubmitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    _isBankTransfer
                                        ? 'THANH TOÁN BẰNG SEPAY QR'
                                        : 'XÁC NHẬN ĐẶT HÀNG',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _bankInfoRow(
    String label,
    String value, {
    Color? valueColor,
    VoidCallback? onCopy,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: valueColor ?? AppColors.textDark,
              ),
            ),
            if (onCopy != null) ...[
              const SizedBox(width: 6),
              InkWell(
                onTap: onCopy,
                child: const Icon(Icons.copy_rounded, size: 15, color: AppColors.primaryTeal),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildPaymentOption({
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final isSelected = _selectedPaymentMethod == title;
    return InkWell(
      onTap: () => setState(() => _selectedPaymentMethod = title),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primarySubtle : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? AppColors.primaryTeal : AppColors.borderSubtle,
            width: isSelected ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(icon, color: isSelected ? AppColors.primaryTeal : AppColors.textMuted, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? AppColors.primaryDark : AppColors.textDark,
                    ),
                  ),
                  Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                ],
              ),
            ),
            Icon(
              isSelected ? Icons.radio_button_checked : Icons.radio_button_off,
              color: isSelected ? AppColors.primaryTeal : Colors.grey,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryRow(String label, String value, {Color? valueColor}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
        Text(
          value,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: valueColor ?? AppColors.textDark,
          ),
        ),
      ],
    );
  }
}

class _VoucherPickerSheet extends StatefulWidget {
  final int subtotal;
  final String? currentCode;

  const _VoucherPickerSheet({
    required this.subtotal,
    this.currentCode,
  });

  @override
  State<_VoucherPickerSheet> createState() => _VoucherPickerSheetState();
}

class _VoucherPickerSheetState extends State<_VoucherPickerSheet> {
  bool _isLoading = true;
  List<JsonMap> _vouchers = [];

  @override
  void initState() {
    super.initState();
    _loadVouchers();
  }

  Future<void> _loadVouchers() async {
    setState(() => _isLoading = true);
    final list = await ApiService.getAvailableVouchers(subtotal: widget.subtotal);
    if (!mounted) return;
    setState(() {
      _vouchers = list;
      _isLoading = false;
    });
  }

  String _formatBadge(JsonMap v) {
    final type = v['discount_type']?.toString().toUpperCase() ?? '';
    final val = double.tryParse(v['discount_value']?.toString() ?? '0') ?? 0;
    if (type == 'PERCENT') {
      final text = val == val.roundToDouble() ? val.round().toString() : val.toString();
      return '-$text%';
    }
    if (val >= 1000 && val % 1000 == 0) {
      return '-${(val / 1000).round()}K';
    }
    return '-${formatVnd(val.round())}';
  }

  String _formatExpiry(String? rawIso) {
    if (rawIso == null || rawIso.isEmpty) return 'Không giới hạn';
    final dt = DateTime.tryParse(rawIso)?.toLocal();
    if (dt == null) return '';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.72,
      ),
      decoration: const BoxDecoration(
        color: Color(0xFFF8FAFC),
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
              border: Border(bottom: BorderSide(color: AppColors.borderSubtle)),
            ),
            child: Row(
              children: [
                const Icon(Icons.local_offer_outlined, color: Color(0xFFF97316), size: 20),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Chọn mã giảm giá SkareApp',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark,
                    ),
                  ),
                ),
                if (widget.currentCode != null)
                  TextButton(
                    onPressed: () => Navigator.pop(context, ''),
                    child: const Text(
                      'Bỏ chọn',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.dangerRed,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                IconButton(
                  icon: const Icon(Icons.close, color: AppColors.textMuted),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: AppColors.primaryTeal),
                  )
                : _vouchers.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.confirmation_number_outlined,
                              size: 40,
                              color: Colors.grey,
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Hiện chưa có mã giảm giá nào khả dụng.',
                              style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: _loadVouchers,
                              child: const Text('Tải lại'),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: _vouchers.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final v = _vouchers[index];
                          final code = v['code']?.toString() ?? '';
                          final eligible = v['eligible'] == true;
                          final isSelected = widget.currentCode == code;
                          final minOrder =
                              (double.tryParse(v['min_order_amount']?.toString() ?? '0') ?? 0)
                                  .round();
                          final maxDiscount = v['max_discount_amount'] != null
                              ? (double.tryParse(v['max_discount_amount'].toString()) ?? 0).round()
                              : null;
                          final estimatedDiscount =
                              (double.tryParse(v['estimated_discount']?.toString() ?? '0') ?? 0)
                                  .round();
                          final remainingUser = v['remaining_user'];
                          final reason = v['reason']?.toString();

                          return Opacity(
                            opacity: eligible ? 1.0 : 0.62,
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: isSelected
                                      ? AppColors.primaryTeal
                                      : AppColors.borderSubtle,
                                  width: isSelected ? 1.6 : 1,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 68,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 14,
                                      horizontal: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: eligible
                                          ? const Color(0xFFFFF7ED)
                                          : const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: eligible
                                            ? const Color(0xFFFDBA74)
                                            : const Color(0xFFCBD5E1),
                                      ),
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          _formatBadge(v),
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w900,
                                            color: eligible
                                                ? const Color(0xFFEA580C)
                                                : AppColors.textMuted,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          code,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w700,
                                            color: eligible
                                                ? AppColors.primaryDark
                                                : AppColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          v['title']?.toString() ?? code,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.textDark,
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          [
                                            minOrder > 0
                                                ? 'Đơn từ ${formatVnd(minOrder)}'
                                                : 'Mọi đơn hàng',
                                            if (maxDiscount != null)
                                              'Tối đa ${formatVnd(maxDiscount)}',
                                          ].join(' • '),
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          [
                                            if (v['ends_at'] != null)
                                              'HSD: ${_formatExpiry(v['ends_at']?.toString())}',
                                            if (remainingUser != null)
                                              'Còn $remainingUser lượt bạn',
                                          ].join(' • '),
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                        if (eligible && estimatedDiscount > 0) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            'Tiết kiệm ngay ${formatVnd(estimatedDiscount)}',
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w700,
                                              color: AppColors.successGreen,
                                            ),
                                          ),
                                        ] else if (reason != null && reason.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            reason,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFFB45309),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  if (eligible)
                                    ElevatedButton(
                                      onPressed: () => Navigator.pop(context, code),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: isSelected
                                            ? AppColors.successGreen
                                            : AppColors.primaryTeal,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        minimumSize: const Size(66, 32),
                                        padding: const EdgeInsets.symmetric(horizontal: 10),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                      ),
                                      child: Text(
                                        isSelected ? 'Đang dùng' : 'Áp dụng',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                        ),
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
}

class _SepayAutoPaymentDialog extends StatefulWidget {
  final int orderId;
  final String displayOrderId;
  final int amount;
  final String bankName;
  final String accountHolder;
  final String accountNumber;
  final String transferContent;
  final String qrImageUrl;
  final void Function(String value, String label) onCopy;

  const _SepayAutoPaymentDialog({
    required this.orderId,
    required this.displayOrderId,
    required this.amount,
    required this.bankName,
    required this.accountHolder,
    required this.accountNumber,
    required this.transferContent,
    required this.qrImageUrl,
    required this.onCopy,
  });

  @override
  State<_SepayAutoPaymentDialog> createState() => _SepayAutoPaymentDialogState();
}

class _SepayAutoPaymentDialogState extends State<_SepayAutoPaymentDialog> {
  Timer? _pollTimer;
  Timer? _countdownTimer;
  bool _isChecking = false;
  bool _isCompleted = false;
  int _remainingSeconds = 15 * 60;

  @override
  void initState() {
    super.initState();
    _pollTimer = Timer.periodic(
      const Duration(seconds: 2),
      (_) => _checkPaymentStatus(),
    );
    _countdownTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        if (!mounted || _isCompleted) return;
        if (_remainingSeconds <= 1) {
          _stopTimers();
          Navigator.of(context).pop(false);
          return;
        }
        setState(() => _remainingSeconds--);
      },
    );
  }

  void _stopTimers() {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    _pollTimer = null;
    _countdownTimer = null;
  }

  Future<void> _checkPaymentStatus() async {
    if (_isChecking || _isCompleted || !mounted) return;
    _isChecking = true;
    try {
      final detail = await ApiService.getOrderPaymentDetail(widget.orderId);
      final payStatus = detail?['payment_status']?.toString().toUpperCase();
      if (payStatus == 'PAID' && mounted && !_isCompleted) {
        _isCompleted = true;
        _stopTimers();
        Navigator.of(context).pop(true);
      }
    } finally {
      _isChecking = false;
    }
  }

  @override
  void dispose() {
    _stopTimers();
    super.dispose();
  }

  String get _countdownLabel {
    final m = (_remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (_remainingSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Widget _infoRow(String label, String value, {Color? valueColor, VoidCallback? onCopy}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
        const SizedBox(width: 8),
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: valueColor ?? AppColors.textDark,
                  ),
                ),
              ),
              if (onCopy != null) ...[
                const SizedBox(width: 6),
                InkWell(
                  onTap: onCopy,
                  child: const Icon(Icons.copy_rounded, size: 15, color: AppColors.primaryTeal),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      contentPadding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      title: Row(
        children: [
          const Icon(Icons.qr_code_scanner_rounded, color: AppColors.primaryTeal, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Thanh toán ${widget.displayOrderId}',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: AppColors.textDark,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              _countdownLabel,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: Color(0xFFB45309),
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Image.network(
                widget.qrImageUrl,
                width: 196,
                height: 196,
                fit: BoxFit.contain,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return const SizedBox(
                    width: 196,
                    height: 196,
                    child: Center(
                      child: CircularProgressIndicator(color: AppColors.primaryTeal),
                    ),
                  );
                },
                errorBuilder: (_, _, _) => const SizedBox(
                  width: 196,
                  height: 140,
                  child: Center(
                    child: Text(
                      'Không tải được ảnh QR.\nVui lòng chuyển khoản theo thông tin bên dưới.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            _infoRow('Ngân hàng:', widget.bankName),
            const SizedBox(height: 5),
            _infoRow('Chủ tài khoản:', widget.accountHolder),
            const SizedBox(height: 5),
            _infoRow(
              'Số tài khoản:',
              widget.accountNumber,
              onCopy: () => widget.onCopy(widget.accountNumber, 'số tài khoản'),
            ),
            const SizedBox(height: 5),
            _infoRow(
              'Số tiền:',
              formatVnd(widget.amount),
              valueColor: AppColors.dangerRed,
            ),
            const SizedBox(height: 5),
            _infoRow(
              'Nội dung CK:',
              widget.transferContent,
              valueColor: AppColors.primaryDark,
              onCopy: () => widget.onCopy(widget.transferContent, 'nội dung chuyển khoản'),
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDFA),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.primaryTeal.withValues(alpha: 0.3)),
              ),
              child: const Row(
                children: [
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.primaryTeal,
                    ),
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Đang tự động kiểm tra giao dịch từ SePay. Đơn hàng sẽ tự xác nhận ngay khi nhận được tiền.',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            _stopTimers();
            Navigator.of(context).pop(false);
          },
          child: const Text(
            'Hủy thanh toán',
            style: TextStyle(color: AppColors.dangerRed, fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}
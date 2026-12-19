import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';
import 'api_service.dart';

class AppState extends ChangeNotifier {
  AppState._();
  static final AppState instance = AppState._();

  bool _initialized = false;

  // --- USER PROFILE ---
  String fullName = 'Huỳnh Đặng Đại Hiếu';
  String email = 'hieu.huynh@gmail.com';
  String phone = '0912 345 678';
  String skinProfile = 'Chưa phân tích';
  String? avatarPath;

  String get initials {
    final parts = fullName.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.isEmpty) return 'SK';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  // --- SHIPPING ADDRESS / SELECTED AREA ---
  String province = 'Thành phố Hồ Chí Minh';
  String district = 'Quận 1';
  String ward = 'Phường Sài Gòn';
  String streetAddress = '81 Hồ Tùng Mậu';
  String addressType = 'Nhà riêng';
  String selectedBranchName = 'CN 351 T. ĐỒNG THÁP';
  List savedAddresses = [];

  String get fullAddressText {
    final parts = [
      if (streetAddress.trim().isNotEmpty) streetAddress.trim(),
      if (ward.trim().isNotEmpty) ward.trim(),
      if (district.trim().isNotEmpty) district.trim(),
      if (province.trim().isNotEmpty) province.trim(),
    ];
    return parts.join(', ');
  }

  List categories = [];
  List<Product> products = [];
  bool isLoadingCatalog = false;

  // --- CART (ĐỒNG BỘ DATABASE sales_management.cart_items) ---
  late final List<CartItem> cartItems = [];
  final Map<String, int> _cartStockByProductId = {};
  final Map<String, int> _itemReqVersion = {};
  bool isLoadingCart = false;
  int _cartFetchVersion = 0;
  int _cartMutationEpoch = 0;

  int get totalCartQuantity => cartItems.fold(0, (sum, item) => sum + item.qty);
  int get totalCartAmount => cartItems.fold(0, (sum, item) => sum + (item.price * item.qty));

  int getStockForCartItem(CartItem item) {
    return _cartStockByProductId[item.product.id] ?? item.product.stock;
  }

  int _bumpItemVersion(String prodKey) {
    final next = (_itemReqVersion[prodKey] ?? 0) + 1;
    _itemReqVersion[prodKey] = next;
    return next;
  }

  void _syncItemFromServerList(String prodKey, dynamic rawItems) {
    if (rawItems is! List) return;
    for (final raw in rawItems) {
      if (raw is! Map) continue;
      final m = Map<String, dynamic>.from(raw);
      if (m['product_id']?.toString() != prodKey) continue;

      final serverStock = int.tryParse(m['stock']?.toString() ?? '');
      if (serverStock != null) {
        _cartStockByProductId[prodKey] = serverStock;
      }

      final serverQty = int.tryParse(m['quantity']?.toString() ?? '');
      final idx = cartItems.indexWhere((c) => c.product.id == prodKey);
      if (idx >= 0 && serverQty != null && serverQty > 0) {
        cartItems[idx].qty = serverQty;
      }
      break;
    }
  }

  Product _mapCartRowToProduct(JsonMap m) {
    final prodId = m['product_id']?.toString() ?? '0';
    final existingProd = products.cast<Product?>().firstWhere(
          (p) => p?.id == prodId,
          orElse: () => null,
        );
    if (existingProd != null) return existingProd;

    return Product.fromJson({
      'product_id': m['product_id'],
      'name': m['product_name'] ?? 'Sản phẩm Skare',
      'brand_name': m['brand_name'] ?? 'Skare Medical',
      'price': m['price'] ?? 0,
      'original_price': m['original_price'] ?? m['price'] ?? 0,
      'image_url': m['image_url'] ?? '',
      'target_skin_type': m['target_skin_type'] ?? 'All',
      'target_acne_level': m['target_acne_level'] ?? 'Level_0',
      'stock': m['stock'] ?? 0,
    });
  }

  Future<void> fetchCartFromApi() async {
    final token = await ApiService.getToken();
    if (token == null || token.isEmpty) return;

    final reqVer = ++_cartFetchVersion;
    final mutEpoch = _cartMutationEpoch;
    isLoadingCart = true;
    notifyListeners();

    try {
      final res = await ApiService.getCart();
      if (reqVer != _cartFetchVersion || mutEpoch != _cartMutationEpoch) {
        return;
      }

      if (res['success'] == true) {
        final rawItems = (res['items'] as List<JsonMap>?) ?? [];
        final nextItems = <CartItem>[];
        final nextStocks = <String, int>{};

        for (final row in rawItems) {
          final prodId = row['product_id']?.toString() ?? '';
          final qty = int.tryParse(row['quantity']?.toString() ?? '0') ?? 0;
          if (prodId.isEmpty || qty <= 0) continue;

          final stock = int.tryParse(row['stock']?.toString() ?? '');
          if (stock != null) {
            nextStocks[prodId] = stock;
          }
          nextItems.add(CartItem(product: _mapCartRowToProduct(row), qty: qty));
        }

        cartItems
          ..clear()
          ..addAll(nextItems);
        _cartStockByProductId
          ..clear()
          ..addAll(nextStocks);
      }
    } catch (_) {
      // Giữ nguyên dữ liệu hiện có nếu rớt mạng tạm thời
    } finally {
      if (reqVer == _cartFetchVersion) {
        isLoadingCart = false;
        notifyListeners();
      }
    }
  }

  Future<JsonMap> addToCart(Product product, {int qty = 1}) async {
    final safeQty = qty > 0 ? qty : 1;
    final prodKey = product.id;
    final maxStock = _cartStockByProductId[prodKey] ?? product.stock;

    if (maxStock <= 0) {
      return {'success': false, 'message': 'Sản phẩm "${product.name}" hiện đã hết hàng.'};
    }

    final idx = cartItems.indexWhere((c) => c.product.id == prodKey);
    final prevQty = idx >= 0 ? cartItems[idx].qty : 0;
    if (prevQty + safeQty > maxStock) {
      return {
        'success': false,
        'message': prevQty > 0
            ? 'Sản phẩm chỉ còn $maxStock trong kho (giỏ hàng đã có $prevQty).'
            : 'Sản phẩm chỉ còn $maxStock trong kho.',
      };
    }

    final myVer = _bumpItemVersion(prodKey);
    _cartMutationEpoch++;

    if (idx >= 0) {
      cartItems[idx].qty += safeQty;
    } else {
      cartItems.add(CartItem(product: product, qty: safeQty));
    }
    notifyListeners();

    final token = await ApiService.getToken();
    final numericId = int.tryParse(prodKey);
    if (token == null || token.isEmpty || numericId == null || numericId <= 0) {
      return {'success': true, 'message': 'Đã thêm vào giỏ hàng.'};
    }

    final res = await ApiService.addCartItem(productId: numericId, quantity: safeQty);
    if (_itemReqVersion[prodKey] != myVer) {
      return {'success': res['success'] == true, 'message': res['message']};
    }

    if (res['success'] == true) {
      _syncItemFromServerList(prodKey, res['items']);
      notifyListeners();
      return {'success': true, 'message': res['message'] ?? 'Đã thêm sản phẩm vào giỏ hàng !!!'};
    }

    // Rollback khi server từ chối (vd: hết hàng hoặc lỗi mạng)
    final curIdx = cartItems.indexWhere((c) => c.product.id == prodKey);
    if (prevQty == 0) {
      if (curIdx >= 0) cartItems.removeAt(curIdx);
    } else if (curIdx >= 0) {
      cartItems[curIdx].qty = prevQty;
    }
    notifyListeners();

    if (res['statusCode'] == 400 || res['statusCode'] == 404) {
      fetchCartFromApi();
    }

    return {
      'success': false,
      'message': res['message']?.toString() ?? 'Không thể thêm sản phẩm vào giỏ hàng !!!',
    };
  }

  void addToCartByName(String name) {
    if (products.isEmpty) return;
    final match = products.firstWhere(
      (p) =>
          p.name.toLowerCase().contains(name.toLowerCase()) ||
          name.toLowerCase().contains(p.brand.toLowerCase()),
      orElse: () => products.first,
    );
    addToCart(match);
  }

  Future<JsonMap> _setCartItemQuantity(String prodKey, int prevQty, int nextQty) async {
    final idx = cartItems.indexWhere((c) => c.product.id == prodKey);
    if (idx < 0) return {'success': false, 'message': 'Sản phẩm không còn trong giỏ hàng !!!'};

    final myVer = _bumpItemVersion(prodKey);
    _cartMutationEpoch++;

    cartItems[idx].qty = nextQty;
    notifyListeners();

    final token = await ApiService.getToken();
    final numericId = int.tryParse(prodKey);
    if (token == null || token.isEmpty || numericId == null || numericId <= 0) {
      return {'success': true};
    }

    final res = await ApiService.updateCartItem(productId: numericId, quantity: nextQty);
    if (_itemReqVersion[prodKey] != myVer) {
      return {'success': res['success'] == true, 'message': res['message']};
    }

    if (res['success'] == true) {
      _syncItemFromServerList(prodKey, res['items']);
      notifyListeners();
      return {'success': true};
    }

    final curIdx = cartItems.indexWhere((c) => c.product.id == prodKey);
    if (curIdx >= 0) {
      cartItems[curIdx].qty = prevQty;
      notifyListeners();
    }
    if (res['statusCode'] == 400 || res['statusCode'] == 404) {
      fetchCartFromApi();
    }
    return {
      'success': false,
      'message': res['message']?.toString() ?? 'Không thể cập nhật số lượng !!!',
    };
  }

  Future<JsonMap> increaseQty(int index) async {
    if (index < 0 || index >= cartItems.length) {
      return {'success': false, 'message': 'Sản phẩm không hợp lệ !!!'};
    }
    final item = cartItems[index];
    final maxStock = getStockForCartItem(item);
    if (maxStock <= 0) {
      return {'success': false, 'message': 'Sản phẩm hiện đã hết hàng !!!'};
    }
    if (item.qty >= maxStock) {
      return {'success': false, 'message': 'Sản phẩm chỉ còn $maxStock trong kho !!!'};
    }
    return _setCartItemQuantity(item.product.id, item.qty, item.qty + 1);
  }

  Future<JsonMap> decreaseQty(int index) async {
    if (index < 0 || index >= cartItems.length) {
      return {'success': false, 'message': 'Sản phẩm không hợp lệ !!!'};
    }
    final item = cartItems[index];
    if (item.qty > 1) {
      return _setCartItemQuantity(item.product.id, item.qty, item.qty - 1);
    }
    return removeCartItem(index);
  }

  Future<JsonMap> removeCartItem(int index) async {
    if (index < 0 || index >= cartItems.length) {
      return {'success': false, 'message': 'Sản phẩm không hợp lệ !!!'};
    }

    final removedItem = cartItems[index];
    final prodKey = removedItem.product.id;
    final myVer = _bumpItemVersion(prodKey);
    _cartMutationEpoch++;

    cartItems.removeAt(index);
    _cartStockByProductId.remove(prodKey);
    notifyListeners();

    final token = await ApiService.getToken();
    final numericId = int.tryParse(prodKey);
    if (token == null || token.isEmpty || numericId == null || numericId <= 0) {
      return {'success': true};
    }

    final res = await ApiService.removeCartItem(productId: numericId);
    if (_itemReqVersion[prodKey] != myVer) {
      return {'success': res['success'] == true, 'message': res['message']};
    }

    if (res['success'] == true) {
      return {'success': true};
    }

    // Rollback nếu xóa lỗi
    if (!cartItems.any((c) => c.product.id == prodKey)) {
      final insertPos = index.clamp(0, cartItems.length);
      cartItems.insert(insertPos, removedItem);
      notifyListeners();
    }
    return {
      'success': false,
      'message': res['message']?.toString() ?? 'Không thể xóa sản phẩm khỏi giỏ hàng !!!',
    };
  }

  Future<void> clearCart() async {
    final activeKeys = cartItems.map((e) => e.product.id).toList();
    for (final k in activeKeys) {
      _bumpItemVersion(k);
    }
    _cartMutationEpoch++;

    cartItems.clear();
    _cartStockByProductId.clear();
    notifyListeners();

    final token = await ApiService.getToken();
    if (token != null && token.isNotEmpty) {
      await ApiService.clearCart();
    }
  }

  Future<void> refreshAfterPayment() async {
    await Future.wait([
      fetchOrdersFromApi(),
      fetchCatalogFromApi(),
      fetchCartFromApi(),
    ]);
  }

  // --- ORDERS ---
  late final List<OrderRecord> orders = [];
  bool isLoadingOrders = false;

  String _mapDbStatusToUi(String rawStatus) {
    switch (rawStatus.toUpperCase()) {
      case 'PENDING':
        return 'Mới đặt';
      case 'PROCESSING':
        return 'Đang xử lý';
      case 'SHIPPING':
        return 'Đang vận chuyển';
      case 'DELIVERED':
        return 'Thành công';
      case 'CANCELLED':
        return 'Đã hủy';
      default:
        return 'Mới đặt';
    }
  }

  String _mapPaymentMethodToUi(String rawMethod, String rawPayStatus) {
    final m = rawMethod.toUpperCase();
    final ps = rawPayStatus.toUpperCase();
    if (m == 'CASH') {
      return ps == 'PAID'
          ? 'Tiền mặt tại quầy (Đã thanh toán)'
          : 'Tiền mặt tại quầy (POS)';
    }
    if (m == 'VIETQR' || m.contains('VIETQR')) {
      if (ps == 'PAID') return 'Chuyển khoản VietQR (Đã thanh toán)';
      if (ps == 'WAITING_CONFIRM') return 'Chuyển khoản VietQR (Chờ xác nhận)';
      return 'Chuyển khoản ngân hàng (VietQR)';
    }
    return 'COD (Thanh toán khi nhận hàng)';
  }

  String _formatIsoDate(String? rawIso) {
    if (rawIso == null || rawIso.isEmpty) return '';
    final dt = DateTime.tryParse(rawIso)?.toLocal();
    if (dt == null) return rawIso;
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Future<void> fetchOrdersFromApi() async {
    isLoadingOrders = true;
    notifyListeners();
    try {
      final rawList = await ApiService.getOrders();
      final mapped = rawList.map((row) {
        final orderId = row['order_id']?.toString() ?? '0';
        final rawItems = row['items'] as List<dynamic>? ?? [];
        final parsedItems = rawItems.map((it) {
          final m = Map<String, dynamic>.from(it as Map);
          final prodId = m['product_id']?.toString() ?? '0';
          final existingProd = products.cast<Product?>().firstWhere(
                (p) => p?.id == prodId,
                orElse: () => null,
              );
          final Product productObj = existingProd ??
              Product.fromJson({
                'product_id': m['product_id'],
                'name': m['product_name'] ?? 'Sản phẩm Skare',
                'brand_name': m['brand_name'] ?? 'Skare Medical',
                'price': m['unit_price'] ?? 0,
                'original_price': m['unit_price'] ?? 0,
                'image_url': m['image_url'] ?? '',
                'target_skin_type': m['target_skin_type'] ?? 'All',
                'target_acne_level': 'Level_0',
                'stock': 10,
              });
          final qty = int.tryParse(m['quantity']?.toString() ?? '1') ?? 1;
          return CartItem(product: productObj, qty: qty);
        }).toList();

        final summary = parsedItems.isNotEmpty
            ? parsedItems.map((e) => '${e.qty}x ${e.product.name}').join(', ')
            : 'Đơn hàng #$orderId';

        final totalAmt =
            (double.tryParse(row['total_amount']?.toString() ?? '0') ?? 0).round();

        final rawMethod = row['payment_method']?.toString() ?? 'COD';
        final rawAddr = row['address']?.toString() ?? 'Chưa cập nhật địa chỉ';
        final isPos = rawMethod.toUpperCase() == 'CASH' ||
            RegExp(r'\bpos\b', caseSensitive: false).hasMatch(rawAddr) ||
            rawAddr.toLowerCase().contains('tại quầy');

        return OrderRecord(
          id: '#SKR-$orderId',
          date: _formatIsoDate(row['created_at']?.toString()),
          itemsSummary: summary,
          items: parsedItems,
          totalAmount: totalAmt,
          status: _mapDbStatusToUi(row['status']?.toString() ?? 'PENDING'),
          channel: isPos ? 'Mua tại quầy (POS)' : 'Mua online',
          paymentMethod: _mapPaymentMethodToUi(
            rawMethod,
            row['payment_status']?.toString() ?? 'UNPAID',
          ),
          paymentMethodRaw: rawMethod,
          shippingAddress: rawAddr,
          recipientName: row['customer_name']?.toString() ?? fullName,
          recipientPhone: row['customer_phone']?.toString() ?? phone,
          cancelReason: row['cancel_reason']?.toString(),
        );
      }).toList();

      orders
        ..clear()
        ..addAll(mapped);
    } catch (_) {}
    isLoadingOrders = false;
    notifyListeners();
  }

  Future<OrderRecord> placeOrder({String paymentMethod = 'COD'}) {
    return placeCustomOrder(
      items: List<CartItem>.from(cartItems),
      totalAmount: totalCartAmount,
      paymentMethod: paymentMethod,
      clearCart: true,
    );
  }

  Future<OrderRecord> placeCustomOrder({
    required List<CartItem> items,
    required int totalAmount,
    required String paymentMethod,
    String paymentStatus = 'UNPAID',
    String? voucherCode,
    String? note,
    bool clearCart = false,
  }) async {
    final shippingAddr =
        fullAddressText.isNotEmpty ? fullAddressText : 'Chưa cập nhật địa chỉ';

    final apiItems = items
        .map((e) => {
              'product_id': int.tryParse(e.product.id) ?? 0,
              'quantity': e.qty,
            })
        .toList();

    final res = await ApiService.createOrder(
      items: apiItems,
      address: shippingAddr,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus,
      voucherCode: voucherCode,
      note: note,
    );

    final createdOrder = res['order'] as Map<String, dynamic>? ?? {};
    final realOrderId = createdOrder['order_id']?.toString() ?? '${8822 + orders.length}';
    final serverTotal = (double.tryParse(createdOrder['total_amount']?.toString() ?? '') ??
            totalAmount.toDouble())
        .round();

    if (clearCart) {
      await this.clearCart();
    }

    await Future.wait([
      fetchOrdersFromApi(),
      fetchCatalogFromApi(),
    ]);

    return orders.firstWhere(
      (o) => o.id == '#SKR-$realOrderId',
      orElse: () => OrderRecord(
        id: '#SKR-$realOrderId',
        date: _formatIsoDate(DateTime.now().toIso8601String()),
        itemsSummary: items.map((e) => '${e.qty}x ${e.product.name}').join(', '),
        items: items.map((e) => CartItem(product: e.product, qty: e.qty)).toList(),
        totalAmount: serverTotal,
        status: 'Mới đặt',
        channel: 'Mua online',
        paymentMethod: _mapPaymentMethodToUi(paymentMethod, paymentStatus),
        paymentMethodRaw: paymentMethod,
        shippingAddress: shippingAddr,
        recipientName: fullName,
        recipientPhone: phone,
      ),
    );
  }

  Future<bool> cancelOrder(String orderId, String reason) async {
    final numericId = int.tryParse(orderId.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId != null) {
      final res = await ApiService.cancelOrder(numericId, reason);
      if (res['success'] == true) {
        await Future.wait([
          fetchOrdersFromApi(),
          fetchCatalogFromApi(),
        ]);
        return true;
      }
      return false;
    }

    final idx = orders.indexWhere((o) => o.id == orderId);
    if (idx < 0) return false;
    orders[idx].status = 'Đã hủy';
    orders[idx].cancelReason = reason;
    notifyListeners();
    return true;
  }

  Future<JsonMap> markOrderReceived(String orderId) async {
    final numericId = int.tryParse(orderId.replaceAll(RegExp(r'[^0-9]'), ''));
    if (numericId == null) {
      return {'success': false, 'message': 'Mã đơn hàng không hợp lệ !!!'};
    }

    final res = await ApiService.confirmOrderReceived(numericId);
    if (res['success'] == true) {
      await fetchOrdersFromApi();
    }
    return res;
  }

  // --- STORE BRANCHES ---
  final List<StoreBranch> storeBranches = const [
    StoreBranch(
      province: 'Thành phố Hồ Chí Minh',
      ward: 'Phường Sài Gòn',
      address: '81 Hồ Tùng Mậu, Phường Sài Gòn',
      name: 'CN Hồ Tùng Mậu - Q.1',
    ),
    StoreBranch(
      province: 'Thành phố Hồ Chí Minh',
      ward: 'Xã Bà Điểm',
      address: '76A Phan Văn Hớn, Xã Bà Điểm',
      name: 'CN Phan Văn Hớn 1',
    ),
    StoreBranch(
      province: 'Thành phố Hồ Chí Minh',
      ward: 'Xã Bà Điểm',
      address: '34 Phan Văn Hớn, Xã Bà Điểm',
      name: 'CN Phan Văn Hớn 2',
    ),
    StoreBranch(
      province: 'Thành phố Hồ Chí Minh',
      ward: 'Phường Hiệp Bình',
      address: '447 Kha Vạn Cân, Phường Hiệp Bình',
      name: 'CN Kha Vạn Cân',
    ),
    StoreBranch(
      province: 'Thành phố Hồ Chí Minh',
      ward: 'Phường Hiệp Bình',
      address: '363-365A Tô Ngọc Vân, Phường Hiệp Bình',
      name: 'CN Tô Ngọc Vân',
    ),
    StoreBranch(
      province: 'Thành phố Hồ Chí Minh',
      ward: 'Phường Hiệp Bình',
      address: '133 Hiệp Bình, KP 7, Phường Hiệp Bình',
      name: 'CN Hiệp Bình',
    ),
    StoreBranch(
      province: 'Thành phố Hồ Chí Minh',
      ward: 'Phường Tân Sơn Nhì',
      address: '350 Tân Sơn Nhì, Phường Tân Sơn Nhì',
      name: 'CN Tân Sơn Nhì',
    ),
    StoreBranch(
      province: 'Đồng Tháp',
      ward: 'Phường Mỹ Ngãi',
      address: 'CN 351 Quốc Lộ 30, Phường Mỹ Ngãi, TP. Cao Lãnh',
      name: 'CN 351 T. ĐỒNG THÁP',
    ),
  ];

  // --- FAVORITES ---
  final Set<String> favoriteIds = {};

  bool isFavorite(String productId) => favoriteIds.contains(productId);

  Future<void> toggleFavorite(String productId) async {
    if (favoriteIds.contains(productId)) {
      favoriteIds.remove(productId);
    } else {
      favoriteIds.add(productId);
    }
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('favorite_product_ids', favoriteIds.toList());
  }

  String? _extractAvatar(Map<String, dynamic>? user) {
    final raw = (user?['avatar'] ?? user?['avatar_url'])?.toString().trim();
    if (raw == null || raw.isEmpty) return null;
    return raw;
  }

  String _formatSkinType(String raw) {
    final t = raw.trim();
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

  String _formatAcneLevel(String raw) {
    final a = raw.trim();
    switch (a.toLowerCase()) {
      case 'level_0':
      case 'level 0':
      case '0':
      case 'none':
      case 'no_acne':
      case 'khong mun':
      case 'không mụn':
        return 'Không mụn';
      case 'level_1':
      case 'level 1':
      case '1':
      case 'mild':
      case 'mun nhe':
      case 'mụn nhẹ':
        return 'Mụn nhẹ';
      case 'level_2':
      case 'level 2':
      case '2':
      case 'severe':
      case 'mun nang':
      case 'mụn nặng':
        return 'Mụn nặng';
      default:
        return a;
    }
  }

  String _resolveSkinProfile(Map<String, dynamic>? user) {
    if (user == null) return 'Chưa phân tích';
    final rawSkin = (user['latest_skin_type'] ?? user['skin_type'])?.toString().trim() ?? '';
    if (rawSkin.isEmpty) return 'Chưa phân tích';

    final skinLabel = _formatSkinType(rawSkin);
    final rawAcne = (user['latest_acne_level'] ?? user['acne_level'])?.toString().trim() ?? '';
    if (rawAcne.isEmpty) return skinLabel;

    final acneLabel = _formatAcneLevel(rawAcne);
    return '$skinLabel ($acneLabel)';
  }

  // --- PERSISTENCE ---
  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    final prefs = await SharedPreferences.getInstance();

    final savedFavs = prefs.getStringList('favorite_product_ids');
    if (savedFavs != null) {
      favoriteIds
        ..clear()
        ..addAll(savedFavs);
    }

    final cachedUser = await ApiService.getCurrentUser();
    final freshUser = await ApiService.fetchMe();
    final apiUser = freshUser ?? cachedUser;

    fullName = apiUser?['full_name']?.toString() ??
        apiUser?['fullName']?.toString() ??
        prefs.getString('profile_full_name') ??
        'Khách hàng SkareApp';
    email = apiUser?['email']?.toString() ??
        prefs.getString('profile_email') ??
        '';
    phone = apiUser?['phone']?.toString() ??
        prefs.getString('profile_phone') ??
        '';
    skinProfile = prefs.getString('profile_skin') ?? 'Chưa phân tích';
    if (freshUser != null) {
      skinProfile = _resolveSkinProfile(freshUser);
      if (skinProfile != 'Chưa phân tích') {
        await prefs.setString('profile_skin', skinProfile);
      } else {
        await prefs.remove('profile_skin');
      }
    } else {
      final cachedSkin = _resolveSkinProfile(cachedUser);
      skinProfile = cachedSkin != 'Chưa phân tích'
          ? cachedSkin
          : (prefs.getString('profile_skin') ?? 'Chưa phân tích');
    }

    province = prefs.getString('shipping_province') ?? province;
    ward = prefs.getString('shipping_ward') ?? ward;
    streetAddress = prefs.getString('shipping_street') ?? streetAddress;
    selectedBranchName = prefs.getString('shipping_branch') ?? selectedBranchName;
    district = prefs.getString('shipping_district') ?? district;
    addressType = prefs.getString('shipping_address_type') ?? addressType;
    await fetchAddressesFromApi();
    await fetchCatalogFromApi();
    await fetchCartFromApi();

    notifyListeners();
  }

  // Gọi ngay sau khi đăng nhập thành công để nạp thông tin người dùng mới
  Future<void> syncUserOnLogin() async {
    final previousEmail = email.trim().toLowerCase();
    final guestItems = List<CartItem>.from(cartItems);

    final prefs = await SharedPreferences.getInstance();
    final freshUser = await ApiService.fetchMe();
    final apiUser = freshUser ?? await ApiService.getCurrentUser();
    if (apiUser != null) {
      fullName = apiUser['full_name']?.toString() ??
          apiUser['fullName']?.toString() ??
          'Khách hàng SkareApp';
      email = apiUser['email']?.toString() ?? '';
      phone = apiUser['phone']?.toString() ?? '';
      avatarPath = _extractAvatar(apiUser);

      if (freshUser != null) {
        skinProfile = _resolveSkinProfile(freshUser);
      } else {
        final cachedSkin = _resolveSkinProfile(apiUser);
        skinProfile = cachedSkin != 'Chưa phân tích'
            ? cachedSkin
            : (prefs.getString('profile_skin') ?? 'Chưa phân tích');
      }

      await prefs.setString('profile_full_name', fullName);
      await prefs.setString('profile_email', email);
      await prefs.setString('profile_phone', phone);
      if (skinProfile != 'Chưa phân tích') {
        await prefs.setString('profile_skin', skinProfile);
      } else {
        await prefs.remove('profile_skin');
      }
      if (avatarPath != null) {
        await prefs.setString('profile_avatar_path', avatarPath!);
      } else {
        await prefs.remove('profile_avatar_path');
      }
    }

    await fetchAddressesFromApi();
    if (products.isEmpty) {
      await fetchCatalogFromApi();
    }

    final newEmail = email.trim().toLowerCase();
    if (previousEmail.isEmpty && guestItems.isNotEmpty) {
      // Đẩy các món thêm lúc chưa đăng nhập lên giỏ DB của tài khoản này
      for (final item in guestItems) {
        final pid = int.tryParse(item.product.id);
        if (pid != null && pid > 0) {
          await ApiService.addCartItem(productId: pid, quantity: item.qty);
        }
      }
    } else if (previousEmail.isNotEmpty && previousEmail != newEmail) {
      cartItems.clear();
      _cartStockByProductId.clear();
    }

    await fetchCartFromApi();
    notifyListeners();
  }

  Future<void> refreshUserProfile() async {
    final freshUser = await ApiService.fetchMe();
    if (freshUser == null) return;
    final prefs = await SharedPreferences.getInstance();
    fullName = freshUser['full_name']?.toString() ?? fullName;
    email = freshUser['email']?.toString() ?? email;
    phone = freshUser['phone']?.toString() ?? phone;
    avatarPath = _extractAvatar(freshUser);
    skinProfile = _resolveSkinProfile(freshUser);

    await prefs.setString('profile_full_name', fullName);
    await prefs.setString('profile_email', email);
    await prefs.setString('profile_phone', phone);
    if (skinProfile != 'Chưa phân tích') {
      await prefs.setString('profile_skin', skinProfile);
    } else {
      await prefs.remove('profile_skin');
    }
    if (avatarPath != null) {
      await prefs.setString('profile_avatar_path', avatarPath!);
    } else {
      await prefs.remove('profile_avatar_path');
    }
    notifyListeners();
  }

  // Gọi khi bấm Đăng xuất để xóa sạch dữ liệu phiên đăng nhập cũ
  Future<void> resetOnLogout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('profile_full_name');
    await prefs.remove('profile_email');
    await prefs.remove('profile_phone');
    await prefs.remove('profile_skin');
    await prefs.remove('profile_avatar_path');
    await prefs.remove('shipping_province');
    await prefs.remove('shipping_district');
    await prefs.remove('shipping_ward');
    await prefs.remove('shipping_street');
    await prefs.remove('shipping_address_type');
    await prefs.remove('shipping_branch');

    fullName = 'Khách hàng SkareApp';
    email = '';
    phone = '';
    skinProfile = 'Chưa phân tích';
    avatarPath = null;
    savedAddresses = [];
    cartItems.clear();
    _cartStockByProductId.clear();
    _itemReqVersion.clear();
    _cartMutationEpoch++;
    orders.clear();
    notifyListeners();
  }

  Future<void> updateProfile({
    required String fullName,
    required String email,
    required String phone,
    required String skinProfile,
    String? avatarPath,
    bool clearAvatar = false,
  }) async {
    this.fullName = fullName.trim();
    this.email = email.trim();
    this.phone = phone.trim();
    this.skinProfile = skinProfile.trim();
    if (clearAvatar) {
      this.avatarPath = null;
    } else if (avatarPath != null) {
      this.avatarPath = avatarPath;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('profile_full_name', this.fullName);
    await prefs.setString('profile_email', this.email);
    await prefs.setString('profile_phone', this.phone);
    await prefs.setString('profile_skin', this.skinProfile);
    if (this.avatarPath != null) {
      await prefs.setString('profile_avatar_path', this.avatarPath!);
    } else {
      await prefs.remove('profile_avatar_path');
    }
    notifyListeners();
  }

  Future<void> fetchAddressesFromApi() async {
    try {
      final list = await ApiService.getAddresses();
      savedAddresses = list;
      if (list.isNotEmpty) {
        final active = list.firstWhere(
          (a) => a['is_default'] == true,
          orElse: () => list.first,
        );
        await updateShippingAddress(
          province: active['province']?.toString() ?? province,
          district: active['district']?.toString() ?? district,
          ward: active['ward']?.toString() ?? ward,
          streetAddress: active['street_address']?.toString() ?? streetAddress,
          addressType: active['address_type']?.toString() ?? 'Nhà riêng',
        );
      } else {
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> fetchCatalogFromApi() async {
    isLoadingCatalog = true;
    notifyListeners();
    try {
      final results = await Future.wait([
        ApiService.getCategories(),
        ApiService.getProducts(),
      ]);
      categories = results[0] as List;
      products = results[1] as List<Product>;
    } catch (_) {}
    isLoadingCatalog = false;
    notifyListeners();
  }

  Future<void> updateShippingAddress({
    required String province,
    String? district,
    required String ward,
    String streetAddress = '',
    String? addressType,
    String? branchName,
  }) async {
    this.province = province.trim();
    if (district != null) this.district = district.trim();
    this.ward = ward.trim();
    this.streetAddress = streetAddress.trim();
    if (addressType != null && addressType.trim().isNotEmpty) {
      this.addressType = addressType.trim();
    }
    if (branchName != null && branchName.trim().isNotEmpty) {
      selectedBranchName = branchName.trim();
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('shipping_province', this.province);
    await prefs.setString('shipping_district', this.district);
    await prefs.setString('shipping_ward', this.ward);
    await prefs.setString('shipping_street', this.streetAddress);
    await prefs.setString('shipping_address_type', this.addressType);
    await prefs.setString('shipping_branch', selectedBranchName);
    notifyListeners();
  }
}
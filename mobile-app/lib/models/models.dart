String formatVnd(num amount) {
  final str = amount.round().toString();
  final buffer = StringBuffer();
  for (int i = 0; i < str.length; i++) {
    if (i > 0 && (str.length - i) % 3 == 0) {
      buffer.write('.');
    }
    buffer.write(str[i]);
  }
  return '${buffer.toString()} đ';
}

class Brand {
  final String id;
  final String name;
  final String logoUrl;

  const Brand({
    required this.id,
    required this.name,
    this.logoUrl = '',
  });

  factory Brand.fromJson(Map<String, dynamic> json) {
    return Brand(
      id: (json['brand_id'] ?? '').toString(),
      name: (json['name'] ?? '').toString().trim(),
      logoUrl: (json['logo_url'] ?? '').toString().trim(),
    );
  }
}

class Product {
  final String id;
  final String sku;
  final String name;
  final String? brandId;
  final String brand;
  final String brandLogoUrl;
  final double price;
  final double originalPrice;
  final int stock;
  final int soldCount;
  final String imageUrl;
  final String category;
  final String subCategory;
  final List<String> suitableSkinTypes;
  final String description;
  final String usage;
  final String ingredients;
  final double rating;
  final int ratingCount;
  final int qaCount;
  final double soldPercent;
  final bool isFlashDeal;

  Product({
    required this.id,
    this.sku = 'SP0001',
    required this.name,
    this.brandId,
    required this.brand,
    this.brandLogoUrl = '',
    required this.price,
    required this.originalPrice,
    this.stock = 0,
    this.soldCount = 0,
    required this.imageUrl,
    this.category = 'Chăm Sóc Da Mặt',
    this.subCategory = 'Chăm Sóc Da Mặt',
    required this.suitableSkinTypes,
    required this.description,
    this.usage = 'Sử dụng sáng và tối sau bước làm sạch. Thoa lượng vừa đủ lên da và massage nhẹ nhàng.',
    this.ingredients = 'Xem chi tiết thành phần hoạt chất trên bao bì sản phẩm chính hãng.',
    this.rating = 0.0,
    this.ratingCount = 0,
    this.qaCount = 12,
    this.soldPercent = 0.25,
    this.isFlashDeal = false,
  });

  factory Product.fromJson(Map<String, dynamic> json) {
    final parsedPrice = double.tryParse(json['price']?.toString() ?? '0') ?? 0;
    final parsedOriginal =
        double.tryParse(json['original_price']?.toString() ?? '') ?? parsedPrice;
    final parsedStock = int.tryParse(json['stock']?.toString() ?? '0') ?? 0;
    final parsedSold = int.tryParse(json['sold_count']?.toString() ?? '0') ?? 0;

    final skinTarget = (json['target_skin_type'] ?? 'All').toString();
    final acneTarget = (json['target_acne_level'] ?? '').toString();

    final List<String> tags = [];
    if (skinTarget.toLowerCase() == 'all' || skinTarget.isEmpty) {
      tags.add('Mọi Loại Da');
    } else if (skinTarget.toLowerCase() == 'oily') {
      tags.add('Da Dầu');
    } else if (skinTarget.toLowerCase() == 'dry') {
      tags.add('Da Khô');
    } else if (skinTarget.toLowerCase() == 'normal') {
      tags.add('Da Thường');
    } else {
      tags.add(skinTarget);
    }

    if (acneTarget.isNotEmpty) {
      tags.add(acneTarget.replaceAll('_', ' '));
    }

    final rawBrand = (json['brand_name'] ?? json['brand'] ?? '').toString().trim();
    final rawDesc = (json['description'] ?? '').toString().trim();
    final totalPool = parsedStock + parsedSold;
    final computedSoldPercent = totalPool > 0 ? (parsedSold / totalPool) : 0.0;

    final parsedRating =
        double.tryParse((json['avg_rating'] ?? json['rating'])?.toString() ?? '') ?? 0.0;
    final parsedRatingCount =
        int.tryParse((json['review_count'] ?? json['rating_count'])?.toString() ?? '') ?? 0;
    
    return Product(
      id: json['product_id'].toString(),
      sku: 'SP${json['product_id'].toString().padLeft(4, '0')}',
      name: (json['name'] ?? 'Sản phẩm SkareApp').toString(),
      brandId: json['brand_id']?.toString(),
      brand: rawBrand.isNotEmpty ? rawBrand : 'Đang cập nhật',
      brandLogoUrl: (json['brand_logo_url'] ?? '').toString().trim(),
      price: parsedPrice,
      originalPrice: parsedOriginal >= parsedPrice ? parsedOriginal : parsedPrice,
      stock: parsedStock,
      soldCount: parsedSold,
      imageUrl: (json['image_url'] ?? '').toString(),
      category: (json['category_name'] ?? 'Chăm Sóc Da Mặt').toString(),
      subCategory: (json['category_name'] ?? 'Chăm Sóc Da Mặt').toString(),
      suitableSkinTypes: tags,
      description: rawDesc.isNotEmpty
          ? rawDesc
          : 'Sản phẩm dược mỹ phẩm chính hãng được phân phối tại hệ thống SkareApp !!!',
      soldPercent: computedSoldPercent,
      rating: parsedRating,
      ratingCount: parsedRatingCount,
    );
  }

  int get discountPercentage {
    if (originalPrice <= price || originalPrice <= 0) return 0;
    return (((originalPrice - price) / originalPrice) * 100).round();
  }

  String get soldCountLabel {
    if (soldCount >= 1000) {
      return '${(soldCount / 1000).toStringAsFixed(1)}k';
    }
    return '$soldCount';
  }

  String get formattedPrice => formatVnd(price);
  String get formattedOriginalPrice => formatVnd(originalPrice);
  String get skinSummary => suitableSkinTypes.join(' / ');
}

class CartItem {
  final Product product;
  int qty;

  CartItem({
    required this.product,
    this.qty = 1,
  });

  String get name => product.name;
  int get price => product.price.round();
  String get skinSuit => 'Loại da: ${product.skinSummary}';
  String get image => product.imageUrl;
}

class OrderRecord {
  final String id;
  final String date;
  final String itemsSummary;
  final List<CartItem>? items;
  final int totalAmount;
  String status;
  final String channel;
  final String paymentMethod;
  final String paymentMethodRaw;
  final String shippingAddress;
  final String? recipientName;
  final String? recipientPhone;
  String? cancelReason;

  List<CartItem> get safeItems => items ?? const [];
  String get safeRecipientName => recipientName ?? 'Khách hàng SkareApp';
  String get safeRecipientPhone => recipientPhone ?? '';
  int? get numericId => int.tryParse(id.replaceAll(RegExp(r'[^0-9]'), ''));

  bool get isPosOrder {
    final method = paymentMethodRaw.toUpperCase();
    final addr = shippingAddress.toLowerCase();
    return method == 'CASH' ||
        channel.toLowerCase().contains('quầy') ||
        RegExp(r'\bpos\b', caseSensitive: false).hasMatch(shippingAddress) ||
        addr.contains('tại quầy');
  }

  bool get isOnlineOrder => !isPosOrder;

  OrderRecord({
    required this.id,
    required this.date,
    required this.itemsSummary,
    this.items = const [],
    required this.totalAmount,
    required this.status,
    this.channel = 'Mua online',
    required this.paymentMethod,
    this.paymentMethodRaw = 'COD',
    required this.shippingAddress,
    this.recipientName,
    this.recipientPhone,
    this.cancelReason,
  });
}

class SkinAnalysisResult {
  final String skinType;
  final String acneLevel;
  final String sensitiveArea;
  final double confidenceScore;
  final List<String> protocols;
  final Product recommendedProduct;
  final DateTime scannedAt;

  SkinAnalysisResult({
    required this.skinType,
    required this.acneLevel,
    required this.sensitiveArea,
    required this.confidenceScore,
    required this.protocols,
    required this.recommendedProduct,
    required this.scannedAt,
  });
}

class StoreBranch {
  final String province;
  final String ward;
  final String address;
  final String name;

  const StoreBranch({
    required this.province,
    required this.ward,
    required this.address,
    required this.name,
  });
}


class ProductReview {
  final int reviewId;
  final int productId;
  final int userId;
  final int orderId;
  final int rating;
  final String comment;
  final String? skinTypeSnapshot;
  final String customerName;
  final String? customerAvatar;
  final bool isVerifiedPurchase;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const ProductReview({
    required this.reviewId,
    required this.productId,
    required this.userId,
    required this.orderId,
    required this.rating,
    required this.comment,
    this.skinTypeSnapshot,
    required this.customerName,
    this.customerAvatar,
    this.isVerifiedPurchase = true,
    this.createdAt,
    this.updatedAt,
  });

  factory ProductReview.fromJson(Map<String, dynamic> json) {
    return ProductReview(
      reviewId: int.tryParse(json['review_id']?.toString() ?? '0') ?? 0,
      productId: int.tryParse(json['product_id']?.toString() ?? '0') ?? 0,
      userId: int.tryParse(json['user_id']?.toString() ?? '0') ?? 0,
      orderId: int.tryParse(json['order_id']?.toString() ?? '0') ?? 0,
      rating: int.tryParse(json['rating']?.toString() ?? '0') ?? 0,
      comment: (json['comment'] ?? '').toString(),
      skinTypeSnapshot: json['skin_type_snapshot']?.toString(),
      customerName: (json['customer_name'] ?? 'Khách hàng Skare').toString(),
      customerAvatar: json['customer_avatar']?.toString(),
      isVerifiedPurchase: json['is_verified_purchase'] != false,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? ''),
    );
  }
}

class ProductReviewSummary {
  final int productId;
  final double avgRating;
  final int reviewCount;
  final Map<int, int> ratingBreakdown;
  final List<ProductReview> reviews;

  const ProductReviewSummary({
    required this.productId,
    required this.avgRating,
    required this.reviewCount,
    required this.ratingBreakdown,
    required this.reviews,
  });

  factory ProductReviewSummary.fromJson(Map<String, dynamic> json) {
    final breakdown = <int, int>{5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
    final rawBreakdown = json['rating_breakdown'];
    if (rawBreakdown is Map) {
      for (int star = 1; star <= 5; star++) {
        breakdown[star] =
            int.tryParse(rawBreakdown['$star']?.toString() ?? '0') ?? 0;
      }
    }

    final rawList = json['reviews'] as List<dynamic>? ?? [];
    return ProductReviewSummary(
      productId: int.tryParse(json['product_id']?.toString() ?? '0') ?? 0,
      avgRating: double.tryParse(json['avg_rating']?.toString() ?? '0') ?? 0.0,
      reviewCount: int.tryParse(json['review_count']?.toString() ?? '0') ?? 0,
      ratingBreakdown: breakdown,
      reviews: rawList
          .whereType()
          .map((e) => ProductReview.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class EligibleReviewOrder {
  final int orderId;
  final DateTime? createdAt;

  const EligibleReviewOrder({
    required this.orderId,
    this.createdAt,
  });

  factory EligibleReviewOrder.fromJson(Map<String, dynamic> json) {
    return EligibleReviewOrder(
      orderId: int.tryParse(json['order_id']?.toString() ?? '0') ?? 0,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    );
  }
}

class ExistingUserReview {
  final int reviewId;
  final int orderId;
  final int rating;
  final String comment;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const ExistingUserReview({
    required this.reviewId,
    required this.orderId,
    required this.rating,
    required this.comment,
    this.createdAt,
    this.updatedAt,
  });

  factory ExistingUserReview.fromJson(Map<String, dynamic> json) {
    return ExistingUserReview(
      reviewId: int.tryParse(json['review_id']?.toString() ?? '0') ?? 0,
      orderId: int.tryParse(json['order_id']?.toString() ?? '0') ?? 0,
      rating: int.tryParse(json['rating']?.toString() ?? '0') ?? 0,
      comment: (json['comment'] ?? '').toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? ''),
    );
  }
}

class ReviewEligibility {
  final int productId;
  final bool canReview;
  final bool hasDeliveredOnlineOrder;
  final List<EligibleReviewOrder> eligibleOrders;
  final List<ExistingUserReview> existingReviews;

  const ReviewEligibility({
    required this.productId,
    required this.canReview,
    required this.hasDeliveredOnlineOrder,
    required this.eligibleOrders,
    required this.existingReviews,
  });

  factory ReviewEligibility.fromJson(Map<String, dynamic> json) {
    final rawEligible = json['eligible_orders'] as List<dynamic>? ?? [];
    final rawExisting = json['existing_reviews'] as List<dynamic>? ?? [];
    return ReviewEligibility(
      productId: int.tryParse(json['product_id']?.toString() ?? '0') ?? 0,
      canReview: json['can_review'] == true,
      hasDeliveredOnlineOrder: json['has_delivered_online_order'] == true,
      eligibleOrders: rawEligible
          .whereType()
          .map((e) => EligibleReviewOrder.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      existingReviews: rawExisting
          .whereType()
          .map((e) => ExistingUserReview.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}
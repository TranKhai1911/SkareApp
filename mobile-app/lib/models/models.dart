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
    this.rating = 4.8,
    this.ratingCount = 24,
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
  final String shippingAddress;
  final String? recipientName;
  final String? recipientPhone;
  String? cancelReason;

  List<CartItem> get safeItems => items ?? const [];
  String get safeRecipientName => recipientName ?? 'Khách hàng SkareApp';
  String get safeRecipientPhone => recipientPhone ?? '';

  OrderRecord({
    required this.id,
    required this.date,
    required this.itemsSummary,
    this.items = const [],
    required this.totalAmount,
    required this.status,
    this.channel = 'Mua online',
    required this.paymentMethod,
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
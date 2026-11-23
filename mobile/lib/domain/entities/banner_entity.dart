import 'package:equatable/equatable.dart';

enum BannerType {
  shop,
  discount,
  image;

  static BannerType fromString(String? val) {
    switch (val?.toUpperCase()) {
      case 'SHOP':
        return BannerType.shop;
      case 'DISCOUNT':
        return BannerType.discount;
      default:
        return BannerType.image;
    }
  }

  String toApi() {
    switch (this) {
      case BannerType.shop:
        return 'SHOP';
      case BannerType.discount:
        return 'DISCOUNT';
      case BannerType.image:
        return 'IMAGE';
    }
  }

  String get label {
    switch (this) {
      case BannerType.shop:
        return 'Banner cho quán';
      case BannerType.discount:
        return 'Banner mã giảm giá';
      case BannerType.image:
        return 'Banner ảnh';
    }
  }
}

class BannerEntity extends Equatable {
  final String id;
  final String title;
  final BannerType type;
  final String imageUrl;
  final String? shopId;
  final String? shopName;
  final String? shopAddress;
  final String? discountCodeId;
  final String discountCode;
  final int discountPercent;
  final String discountName;
  final DateTime? discountStartAt;
  final DateTime? discountEndAt;
  final bool isActive;
  final int displayOrder;
  final DateTime createdAt;

  const BannerEntity({
    required this.id,
    required this.title,
    required this.type,
    required this.imageUrl,
    this.shopId,
    this.shopName,
    this.shopAddress,
    this.discountCodeId,
    this.discountCode = '',
    this.discountPercent = 0,
    this.discountName = '',
    this.discountStartAt,
    this.discountEndAt,
    this.isActive = true,
    this.displayOrder = 0,
    required this.createdAt,
  });

  factory BannerEntity.fromJson(Map<String, dynamic> json) {
    final typeStr = (json['type'] ?? 'IMAGE').toString();
    final type = BannerType.fromString(typeStr);

    final shopMap = json['shop'] is Map
        ? Map<String, dynamic>.from(json['shop'] as Map)
        : null;
    final discountMap = json['discountCode'] is Map
        ? Map<String, dynamic>.from(json['discountCode'] as Map)
        : null;

    final rawCreatedAt = json['createdAt'] ?? json['created_at'];

    return BannerEntity(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      type: type,
      imageUrl: (json['imageUrl'] ?? json['image_url'] ?? '').toString(),
      shopId: (json['shopId'] ?? json['shop_id'] ?? shopMap?['id'])?.toString(),
      shopName: (shopMap?['name'] ?? '').toString(),
      shopAddress: (shopMap?['address'] ?? '').toString(),
      discountCodeId: (json['discountCodeId'] ??
              json['discount_code_id'] ??
              discountMap?['id'])
          ?.toString(),
      discountCode: (discountMap?['code'] ?? '').toString(),
      discountPercent: (discountMap?['discountPercent'] ??
                  discountMap?['discount_percent'] as num?)
              ?.toInt() ??
          0,
      discountName: (discountMap?['name'] ?? '').toString(),
      discountStartAt: DateTime.tryParse(
        (discountMap?['startAt'] ?? discountMap?['start_at'] ?? '').toString(),
      ),
      discountEndAt: DateTime.tryParse(
        (discountMap?['endAt'] ?? discountMap?['end_at'] ?? '').toString(),
      ),
      isActive: json['isActive'] as bool? ?? json['is_active'] as bool? ?? true,
      displayOrder:
          (json['displayOrder'] ?? json['display_order'] as num?)?.toInt() ?? 0,
      createdAt: rawCreatedAt != null
          ? DateTime.tryParse(rawCreatedAt.toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  @override
  List<Object?> get props => [
        id,
        title,
        type,
        imageUrl,
        shopId,
        shopName,
        discountCodeId,
        discountCode,
        discountPercent,
        discountName,
        discountStartAt,
        discountEndAt,
        isActive,
        displayOrder,
      ];
}

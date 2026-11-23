import 'package:equatable/equatable.dart';

class ReviewReportEntity extends Equatable {
  final String id;
  final String reviewId;
  final String reporterId;
  final String reporterName;
  final String reason;
  final String reviewComment;
  final int reviewRating;
  final String reviewCustomerName;
  final String shopId;
  final String shopName;
  final bool isSeenByAdmin;
  final DateTime createdAt;

  const ReviewReportEntity({
    required this.id,
    required this.reviewId,
    required this.reporterId,
    this.reporterName = '',
    required this.reason,
    this.reviewComment = '',
    this.reviewRating = 5,
    this.reviewCustomerName = '',
    this.shopId = '',
    this.shopName = '',
    this.isSeenByAdmin = false,
    required this.createdAt,
  });

  factory ReviewReportEntity.fromJson(Map<String, dynamic> json) {
    final reviewMap = json['review'] is Map
        ? Map<String, dynamic>.from(json['review'] as Map)
        : null;
    final reporterMap = json['reporter'] is Map
        ? Map<String, dynamic>.from(json['reporter'] as Map)
        : null;
    final customerMap = reviewMap?['customer'] is Map
        ? Map<String, dynamic>.from(reviewMap!['customer'] as Map)
        : null;
    final shopMap = reviewMap?['shop'] is Map
        ? Map<String, dynamic>.from(reviewMap!['shop'] as Map)
        : null;

    final rawCreatedAt = json['createdAt'] ?? json['created_at'];

    return ReviewReportEntity(
      id: (json['id'] ?? '').toString(),
      reviewId: (json['reviewId'] ?? json['review_id'] ?? reviewMap?['id'] ?? '').toString(),
      reporterId: (json['reporterId'] ?? json['reporter_id'] ?? reporterMap?['id'] ?? '').toString(),
      reporterName: (reporterMap?['fullName'] ?? '').toString(),
      reason: (json['reason'] ?? '').toString(),
      reviewComment: (reviewMap?['comment'] ?? '').toString(),
      reviewRating: (reviewMap?['rating'] as num?)?.toInt() ?? 5,
      reviewCustomerName: (customerMap?['fullName'] ?? '').toString(),
      shopId: (reviewMap?['shopId'] ?? reviewMap?['shop_id'] ?? shopMap?['id'] ?? '').toString(),
      shopName: (shopMap?['name'] ?? '').toString(),
      isSeenByAdmin: json['isSeenByAdmin'] as bool? ?? json['is_seen_by_admin'] as bool? ?? false,
      createdAt: rawCreatedAt != null
          ? DateTime.tryParse(rawCreatedAt.toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  ReviewReportEntity copyWith({
    String? id,
    String? reviewId,
    String? reporterId,
    String? reporterName,
    String? reason,
    String? reviewComment,
    int? reviewRating,
    String? reviewCustomerName,
    String? shopId,
    String? shopName,
    bool? isSeenByAdmin,
    DateTime? createdAt,
  }) {
    return ReviewReportEntity(
      id: id ?? this.id,
      reviewId: reviewId ?? this.reviewId,
      reporterId: reporterId ?? this.reporterId,
      reporterName: reporterName ?? this.reporterName,
      reason: reason ?? this.reason,
      reviewComment: reviewComment ?? this.reviewComment,
      reviewRating: reviewRating ?? this.reviewRating,
      reviewCustomerName: reviewCustomerName ?? this.reviewCustomerName,
      shopId: shopId ?? this.shopId,
      shopName: shopName ?? this.shopName,
      isSeenByAdmin: isSeenByAdmin ?? this.isSeenByAdmin,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props => [
        id,
        reviewId,
        reporterId,
        reason,
        isSeenByAdmin,
        createdAt,
      ];
}

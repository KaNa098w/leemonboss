import '../../domain/entities/top_category.dart';

class TopCategoryModel extends TopCategory {
  const TopCategoryModel({
    required super.name,
    required super.revenue,
    required super.percentage,
  });

  factory TopCategoryModel.fromJson(Map<String, dynamic> json) {
    return TopCategoryModel(
      name: (json['name'] ?? '') as String,
      revenue: (json['revenue'] as num?)?.toDouble() ?? 0,
      percentage: (json['percentage'] as num?)?.toDouble() ?? 0,
    );
  }
}

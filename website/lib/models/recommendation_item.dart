import '../data/mock_dashboard_data.dart' show DataSourceType;

enum RecommendationSeverity { critical, warning, info, success }

extension RecommendationSeverityX on RecommendationSeverity {
  String get label {
    switch (this) {
      case RecommendationSeverity.critical:
        return 'Critical';
      case RecommendationSeverity.warning:
        return 'Warning';
      case RecommendationSeverity.info:
        return 'Info';
      case RecommendationSeverity.success:
        return 'Success';
    }
  }
}

/// One batch-specific alert/recommendation. A real recommendation engine
/// will produce items of this same shape later.
class RecommendationItem {
  final String id;
  final RecommendationSeverity severity;
  final String title;
  final String batchName;
  final DateTime createdAt;
  final String message;
  final DataSourceType source;

  const RecommendationItem({
    required this.id,
    required this.severity,
    required this.title,
    required this.batchName,
    required this.createdAt,
    required this.message,
    required this.source,
  });
}

/// General (not batch-specific) guidance card.
class GuidanceItem {
  final String title;
  final String body;
  final RecommendationSeverity severity; // only controls color/icon

  const GuidanceItem({
    required this.title,
    required this.body,
    required this.severity,
  });
}

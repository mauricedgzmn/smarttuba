import '../data/mock_dashboard_data.dart' show DataSourceType;

enum FermentationStage { fresh, bahal, bahalina }

extension FermentationStageX on FermentationStage {
  String get label {
    switch (this) {
      case FermentationStage.fresh:
        return 'Fresh';
      case FermentationStage.bahal:
        return 'Bahal';
      case FermentationStage.bahalina:
        return 'Bahalina';
    }
  }

  /// Quality grade per Table 1 of the manuscript (Fresh = Good,
  /// Bahal = Good, Bahalina = Excellent).
  String get qualityLabel =>
      this == FermentationStage.bahalina ? 'Excellent' : 'Good';

  String get description {
    switch (this) {
      case FermentationStage.fresh:
        return 'Sweet, unfermented or lightly fermented';
      case FermentationStage.bahal:
        return 'Actively fermenting, mildly acidic';
      case FermentationStage.bahalina:
        return 'Aged, dry, wine-like';
    }
  }
}

class PredictionFeature {
  final String label;
  final String value;
  const PredictionFeature(this.label, this.value);
}

class FeatureImportance {
  final String label;
  final double percent; // 0–100
  final int colorValue;
  const FeatureImportance(this.label, this.percent, this.colorValue);
}

class PredictionHistoryEntry {
  final DateTime date;
  final FermentationStage stage;
  final double confidence; // 0–1
  const PredictionHistoryEntry(this.date, this.stage, this.confidence);
}

class PredictionResult {
  final String batchId;
  final String batchName;
  final DateTime predictedAt;
  final FermentationStage stage;
  final double confidence; // 0–1
  final List<PredictionFeature> inputs;
  final String reasoning;
  final List<FeatureImportance> importances;
  final List<PredictionHistoryEntry> history;
  final DataSourceType source;

  const PredictionResult({
    required this.batchId,
    required this.batchName,
    required this.predictedAt,
    required this.stage,
    required this.confidence,
    required this.inputs,
    required this.reasoning,
    required this.importances,
    required this.history,
    required this.source,
  });
}

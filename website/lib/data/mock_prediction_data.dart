import 'mock_dashboard_data.dart' show DataSourceType;
import '../models/prediction_result.dart';

/// DEMO ONLY. No Random Forest model has been trained.
/// Flip to DataSourceType.live only when real predictions exist.
const DataSourceType predictionDataSource = DataSourceType.demo;

DateTime _daysAgo(int d) => DateTime.now().subtract(Duration(days: d));

final List<PredictionResult> _mockPredictions = [
  PredictionResult(
    batchId: 'demo-a',
    batchName: 'Demo Batch A',
    predictedAt: DateTime.now(),
    stage: FermentationStage.bahal,
    confidence: 0.84,
    source: predictionDataSource,
    inputs: const [
      PredictionFeature('Temperature', '29.4 °C'),
      PredictionFeature('pH Level', '4.10'),
      PredictionFeature('Sugar (Brix)', '16.2 °Bx'),
      PredictionFeature('Fermentation Time', '1 day'),
    ],
    reasoning: 'DEMO — Placeholder explanation. A real explanation will appear '
        'here once a trained model produces predictions.',
    importances: const [
      FeatureImportance('pH Level', 32, 0xFF0D9488),
      FeatureImportance('Temperature', 28, 0xFFF97316),
      FeatureImportance('Sugar (Brix)', 24, 0xFFEAB308),
      FeatureImportance('Fermentation Time', 16, 0xFF8B5CF6),
    ],
    history: [
      PredictionHistoryEntry(_daysAgo(3), FermentationStage.fresh, 0.71),
      PredictionHistoryEntry(_daysAgo(2), FermentationStage.fresh, 0.78),
      PredictionHistoryEntry(_daysAgo(1), FermentationStage.bahal, 0.82),
      PredictionHistoryEntry(_daysAgo(0), FermentationStage.bahal, 0.84),
    ],
  ),
  PredictionResult(
    batchId: 'demo-b',
    batchName: 'Demo Batch B',
    predictedAt: DateTime.now(),
    stage: FermentationStage.fresh,
    confidence: 0.77,
    source: predictionDataSource,
    inputs: const [
      PredictionFeature('Temperature', '27.8 °C'),
      PredictionFeature('pH Level', '4.45'),
      PredictionFeature('Sugar (Brix)', '18.0 °Bx'),
      PredictionFeature('Fermentation Time', '0 days'),
    ],
    reasoning: 'DEMO — Placeholder explanation for Demo Batch B.',
    importances: const [
      FeatureImportance('Sugar (Brix)', 34, 0xFFEAB308),
      FeatureImportance('pH Level', 30, 0xFF0D9488),
      FeatureImportance('Fermentation Time', 20, 0xFF8B5CF6),
      FeatureImportance('Temperature', 16, 0xFFF97316),
    ],
    history: [
      PredictionHistoryEntry(_daysAgo(1), FermentationStage.fresh, 0.74),
      PredictionHistoryEntry(_daysAgo(0), FermentationStage.fresh, 0.77),
    ],
  ),
  PredictionResult(
    batchId: 'demo-c',
    batchName: 'Demo Batch C',
    predictedAt: DateTime.now(),
    stage: FermentationStage.bahalina,
    confidence: 0.69,
    source: predictionDataSource,
    inputs: const [
      PredictionFeature('Temperature', '26.5 °C'),
      PredictionFeature('pH Level', '3.60'),
      PredictionFeature('Sugar (Brix)', '6.5 °Bx'),
      PredictionFeature('Fermentation Time', '120 days'),
    ],
    reasoning: 'DEMO — Placeholder explanation for Demo Batch C.',
    importances: const [
      FeatureImportance('Fermentation Time', 38, 0xFF8B5CF6),
      FeatureImportance('Sugar (Brix)', 26, 0xFFEAB308),
      FeatureImportance('pH Level', 22, 0xFF0D9488),
      FeatureImportance('Temperature', 14, 0xFFF97316),
    ],
    history: [
      PredictionHistoryEntry(_daysAgo(1), FermentationStage.bahal, 0.61),
      PredictionHistoryEntry(_daysAgo(0), FermentationStage.bahalina, 0.69),
    ],
  ),
];

/// FUTURE: replace this body with a call to the real prediction source
/// (e.g. Random Forest service → Firestore). The page only calls this.
List<PredictionResult> getPredictions() => _mockPredictions;

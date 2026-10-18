import 'mock_dashboard_data.dart' show DataSourceType;
import '../models/recommendation_item.dart';

/// ============================================================
/// MOCK / DEMO DATA ONLY.
/// No recommendation engine exists yet. Nothing here comes from
/// sensors, Firebase, or a trained model. Ranges mentioned are
/// PROVISIONAL (from the input form hints), not literature-sourced.
/// ============================================================
/// Flip to DataSourceType.live only once real recommendations exist;
/// the page then hides its demo banner and badges automatically.
const DataSourceType recommendationDataSource = DataSourceType.demo;

DateTime _minutesAgo(int m) => DateTime.now().subtract(Duration(minutes: m));

final List<RecommendationItem> _mockRecommendations = [
  RecommendationItem(
    id: 'demo-rec-1',
    severity: RecommendationSeverity.critical,
    title: 'High Temperature Alert',
    batchName: 'Demo Batch A',
    createdAt: _minutesAgo(25),
    message: 'DEMO — Temperature reading of 31.2 °C is above the provisional '
        '24–30 °C range. Consider moving the container to a cooler spot and '
        'checking the reading again.',
    source: recommendationDataSource,
  ),
  RecommendationItem(
    id: 'demo-rec-2',
    severity: RecommendationSeverity.warning,
    title: 'Low pH Detected',
    batchName: 'Demo Batch B',
    createdAt: _minutesAgo(70),
    message: 'DEMO — pH reading of 3.8 is below the provisional 4.0–4.5 range. '
        'Check readings more often and note the change in your batch records. '
        'Corrective steps will be added once validated.',
    source: recommendationDataSource,
  ),
  RecommendationItem(
    id: 'demo-rec-3',
    severity: RecommendationSeverity.info,
    title: 'Brix Reading Due',
    batchName: 'Demo Batch A',
    createdAt: _minutesAgo(130),
    message:
        'DEMO — No Brix reading has been recorded recently. Measure with the '
        'handheld refractometer and enter it using Record Brix.',
    source: recommendationDataSource,
  ),
  RecommendationItem(
    id: 'demo-rec-4',
    severity: RecommendationSeverity.success,
    title: 'Stage Update',
    batchName: 'Demo Batch C',
    createdAt: _minutesAgo(200),
    message:
        'DEMO — This batch is shown as Bahalina in the demo AI Prediction. '
        'Review it and confirm with your own assessment before processing.',
    source: recommendationDataSource,
  ),
];

final List<GuidanceItem> _mockGuidance = [
  const GuidanceItem(
    severity: RecommendationSeverity.info,
    title: 'Fermentation Temperature',
    body:
        'Provisional target: 24–30 °C (pending a literature source). Keep the '
        'container away from direct heat and review temperature readings '
        'regularly.',
  ),
  const GuidanceItem(
    severity: RecommendationSeverity.info,
    title: 'pH Management',
    body:
        'Provisional target: pH 4.0–4.5 (pending a literature source). Review '
        'pH readings regularly during active fermentation. Corrective steps '
        'will be added once validated with literature or an expert.',
  ),
  const GuidanceItem(
    severity: RecommendationSeverity.success,
    title: 'Stage Review Checklist',
    body: '(1) Record Brix with the refractometer at regular intervals. '
        '(2) Compare it with the predicted stage. (3) Note appearance and '
        'taste. (4) Add observations to the batch notes.',
  ),
  const GuidanceItem(
    severity: RecommendationSeverity.warning,
    title: 'If Brix Readings Look Unexpected',
    body: 'Re-measure with the refractometer: clean the prism, calibrate it '
        'with distilled water, and let temperature compensation settle. '
        'Then record the new reading.',
  ),
];

/// FUTURE: replace these bodies with the real recommendation source
/// (readings + AI prediction → recommendation engine). The page only
/// calls these two functions.
List<RecommendationItem> getRecommendations() => _mockRecommendations;
List<GuidanceItem> getGuidance() => _mockGuidance;

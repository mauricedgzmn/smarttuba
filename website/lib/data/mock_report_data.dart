import '../models/report_data.dart';

/// ============================================================
/// MOCK / DEMO DATA ONLY. Not real measurements or batches.
/// Batch names match mock_prediction_data.dart and
/// mock_recommendation_data.dart so all demo pages agree.
/// ============================================================

DateTime _daysAgo(int d) => DateTime.now().subtract(Duration(days: d));

final List<ReportData> _mockReports = [
  ReportData(
    reportId: 'DEMO-A',
    batchName: 'Demo Batch A',
    startDate: _daysAgo(1),
    sensorId: 'ESP32-001',
    container: 'Clay Jar',
    variety: 'Tall Green',
    location: 'Catalunan Grande, Davao City (demo)',
    fermentationDays: 1,
    temperature: 29.4,
    pH: 4.10,
    brix: 16.2,
    brixLastRecorded: '10:30 AM',
  ),
  ReportData(
    reportId: 'DEMO-B',
    batchName: 'Demo Batch B',
    startDate: _daysAgo(0),
    sensorId: 'ESP32-001',
    container: 'Clay Jar',
    variety: 'Tall Green',
    location: 'Catalunan Grande, Davao City (demo)',
    fermentationDays: 0,
    temperature: 27.8,
    pH: 4.45,
    brix: 18.0,
    brixLastRecorded: '8:15 AM',
  ),
  ReportData(
    reportId: 'DEMO-C',
    batchName: 'Demo Batch C',
    startDate: _daysAgo(120),
    sensorId: 'ESP32-001',
    container: 'Glass Bottle',
    variety: 'Tall Green',
    location: 'Catalunan Grande, Davao City (demo)',
    fermentationDays: 120,
    temperature: 26.5,
    pH: 3.60,
    brix: 6.5,
    brixLastRecorded: '9:00 AM',
  ),
];

/// FUTURE: replace with real batches + latest readings.
/// The page only calls this function.
List<ReportData> getReports() => _mockReports;

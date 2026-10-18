import 'package:fl_chart/fl_chart.dart';

/// Where a piece of data on the dashboard currently comes from.
/// This is what controls whether a badge says "DEMO DATA" or "LIVE" —
/// swapping a card/chart from mock to real data later is just a matter
/// of changing which DataSourceType and which data function it's given.
enum DataSourceType { demo, live, manual }

class DataSourceBadge {
  final String label;
  final int backgroundColorValue;
  final int textColorValue;

  const DataSourceBadge({
    required this.label,
    required this.backgroundColorValue,
    required this.textColorValue,
  });

  static DataSourceBadge forType(DataSourceType type) {
    switch (type) {
      case DataSourceType.live:
        return const DataSourceBadge(
          label: 'LIVE',
          backgroundColorValue: 0xFFDCFCE7,
          textColorValue: 0xFF16A34A,
        );
      case DataSourceType.demo:
        return const DataSourceBadge(
          label: 'DEMO DATA',
          backgroundColorValue: 0xFFE5E7EB,
          textColorValue: 0xFF6B7280,
        );
      case DataSourceType.manual:
        return const DataSourceBadge(
          label: 'MANUAL',
          backgroundColorValue: 0xFFFEF3C7,
          textColorValue: 0xFFB45309,
        );
    }
  }
}

/// ============================================================
/// MOCK DATA — replace the *source* of these, not the UI, once
/// ESP32 → Firebase wiring exists. See functions at the bottom.
/// ============================================================

// Current data source for temperature & pH. Flip to
// DataSourceType.live once the ESP32 is actually streaming
// readings into Firestore — nothing else needs to change.
const DataSourceType temperatureDataSource = DataSourceType.demo;
const DataSourceType pHDataSource = DataSourceType.demo;
// Brix is always manual by hardware design (handheld refractometer),
// this is not expected to change.
const DataSourceType brixDataSource = DataSourceType.manual;

const double mockCurrentTemperature = 28.6;
const double mockCurrentPH = 4.35;
const double mockCurrentBrix = 14.1;
const String mockBrixLastUpdatedLabel = '10:30 AM';

final List<FlSpot> mockTemperatureData = [
  const FlSpot(0, 27.8),
  const FlSpot(1, 28.3),
  const FlSpot(2, 29.1),
  const FlSpot(3, 31.5),
  const FlSpot(4, 32.0),
  const FlSpot(5, 30.8),
  const FlSpot(6, 28.9),
  const FlSpot(7, 27.2),
  const FlSpot(8, 26.5),
  const FlSpot(9, 27.3),
];

final List<FlSpot> mockPhData = [
  const FlSpot(0, 4.2),
  const FlSpot(1, 4.25),
  const FlSpot(2, 4.3),
  const FlSpot(3, 4.4),
  const FlSpot(4, 4.6),
  const FlSpot(5, 4.65),
  const FlSpot(6, 4.5),
  const FlSpot(7, 4.3),
  const FlSpot(8, 4.1),
  const FlSpot(9, 3.95),
];

// Brix readings are discrete manual measurements, not a continuous
// stream — fewer points, spaced out, intentionally not curved.
final List<FlSpot> mockBrixData = [
  const FlSpot(0, 18.0),
  const FlSpot(1, 17.2),
  const FlSpot(2, 15.8),
  const FlSpot(3, 14.9),
  const FlSpot(4, 14.1),
];

class MockBatch {
  final String id;
  final String name;
  final String sensorId;
  final String location;
  final double temperature;
  final double pH;
  final double brix;
  final DateTime started;
  final int durationDays;

  const MockBatch({
    required this.id,
    required this.name,
    required this.sensorId,
    required this.location,
    required this.temperature,
    required this.pH,
    required this.brix,
    required this.started,
    required this.durationDays,
  });
}

final List<MockBatch> mockBatchData = [
  MockBatch(
    id: 'mock-1',
    name: 'Tuba Batch #001',
    sensorId: 'ESP32-001',
    location: 'San Pablo, Laguna',
    temperature: 29.4,
    pH: 4.10,
    brix: 16.2,
    started: DateTime.now().subtract(const Duration(hours: 24)),
    durationDays: 1,
  ),
];

/// ============================================================
/// FUTURE: swap these functions' bodies for real Firestore/ESP32
/// reads. The dashboard calls these functions, not the constants
/// above, directly — so this is the only place that changes.
/// ============================================================

List<FlSpot> getTemperatureData() => mockTemperatureData;
List<FlSpot> getPhData() => mockPhData;
List<FlSpot> getBrixData() => mockBrixData;
double getCurrentTemperature() => mockCurrentTemperature;
double getCurrentPH() => mockCurrentPH;
double getCurrentBrix() => mockCurrentBrix;
String getBrixLastUpdatedLabel() => mockBrixLastUpdatedLabel;

/// Batch details + latest readings shown on a report.
/// A real source (Firestore batch + latest readings) will fill this later.
class ReportData {
  final String reportId;
  final String batchName;
  final DateTime startDate;
  final String sensorId;
  final String container;
  final String variety;
  final String location;
  final int fermentationDays;
  final double temperature; // °C
  final double pH;
  final double brix; // °Bx, manual
  final String brixLastRecorded;

  const ReportData({
    required this.reportId,
    required this.batchName,
    required this.startDate,
    required this.sensorId,
    required this.container,
    required this.variety,
    required this.location,
    required this.fermentationDays,
    required this.temperature,
    required this.pH,
    required this.brix,
    required this.brixLastRecorded,
  });
}

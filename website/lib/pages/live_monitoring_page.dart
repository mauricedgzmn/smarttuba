import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/mock_dashboard_data.dart';
import '../widgets/app_shell.dart';
import '../widgets/charts/trend_chart.dart';

enum _SensorKey { temperature, ph, brix }

/// Static description of each measurement. Instrument ranges come from the
/// hardware specs. The "reference" ranges are PROVISIONAL (taken from the
/// Fermentation Input form hints) and still need a citable source.
class _SensorInfo {
  final _SensorKey key;
  final String name;
  final String shortName;
  final String unit;
  final Color color;
  final IconData icon;
  final DataSourceType source;
  final String hardware;
  final String instrumentRange;
  final double? refMin;
  final double? refMax;
  final int decimals;

  const _SensorInfo({
    required this.key,
    required this.name,
    required this.shortName,
    required this.unit,
    required this.color,
    required this.icon,
    required this.source,
    required this.hardware,
    required this.instrumentRange,
    required this.decimals,
    this.refMin,
    this.refMax,
  });

  String get refLabel => (refMin == null || refMax == null)
      ? 'No reference range set'
      : 'Provisional range: $refMin–$refMax $unit';
}

const _sensors = <_SensorInfo>[
  _SensorInfo(
    key: _SensorKey.temperature,
    name: 'Temperature',
    shortName: 'Temp',
    unit: '°C',
    color: Color(0xFFF97316),
    icon: Icons.thermostat,
    source: temperatureDataSource,
    hardware: 'DS18B20',
    instrumentRange: '-55 to 125 °C',
    refMin: 24,
    refMax: 30,
    decimals: 1,
  ),
  _SensorInfo(
    key: _SensorKey.ph,
    name: 'pH',
    shortName: 'pH',
    unit: 'pH',
    color: Color(0xFF0D9488),
    icon: Icons.water_drop_outlined,
    source: pHDataSource,
    hardware: 'PH-4502C + E201-BNC',
    instrumentRange: '0–14 pH',
    refMin: 4.0,
    refMax: 4.5,
    decimals: 2,
  ),
  _SensorInfo(
    key: _SensorKey.brix,
    name: 'Brix (Sugar)',
    shortName: 'Brix',
    unit: '°Bx',
    color: Color(0xFFEAB308),
    icon: Icons.science_outlined,
    source: brixDataSource,
    hardware: 'Handheld refractometer',
    instrumentRange: '0–32 °Bx',
    decimals: 1,
  ),
];

double _currentValue(_SensorKey k) {
  switch (k) {
    case _SensorKey.temperature:
      return getCurrentTemperature();
    case _SensorKey.ph:
      return getCurrentPH();
    case _SensorKey.brix:
      return getCurrentBrix();
  }
}

class LiveMonitoringPage extends StatefulWidget {
  const LiveMonitoringPage({super.key});

  @override
  State<LiveMonitoringPage> createState() => _LiveMonitoringPageState();
}

class _LiveMonitoringPageState extends State<LiveMonitoringPage> {
  _SensorKey _selected = _SensorKey.temperature;

  _SensorInfo get _selectedInfo =>
      _sensors.firstWhere((s) => s.key == _selected);

  bool get _isDemoMode =>
      temperatureDataSource != DataSourceType.live ||
      pHDataSource != DataSourceType.live;

  // ---------- Record Brix (UI preview only) ----------
  Future<void> _showRecordBrixDialog() async {
    final controller = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Record Brix'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Brix (°Bx)',
                  style:
                      TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              TextField(
                controller: controller,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  hintText: 'Reading from refractometer (0–32)',
                  border: OutlineInputBorder(),
                  isDense: true,
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Time: ${DateFormat('h:mm a, MMM d').format(DateTime.now())}',
                style: TextStyle(color: Colors.grey.shade700, fontSize: 12.5),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF16A34A)),
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                    content: Text('Brix reading recorded (UI preview only)')),
              );
            },
            child: const Text('Save Reading'),
          ),
        ],
      ),
    );
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      currentRoute: '/live-monitoring',
      child: LayoutBuilder(
        builder: (context, constraints) {
          const maxContentWidth = 1200.0;
          final hPad = constraints.maxWidth > maxContentWidth + 56
              ? (constraints.maxWidth - maxContentWidth) / 2
              : 28.0;

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 40),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _header(),
                const SizedBox(height: 20),
                _sensorCards(),
                const SizedBox(height: 20),
                _trendCard(),
                const SizedBox(height: 20),
                _summaryCard(),
              ],
            ),
          );
        },
      ),
    );
  }

  // ---------- Header ----------
  Widget _header() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Live Monitoring',
                  style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF111827))),
              const SizedBox(height: 4),
              Text(
                _isDemoMode
                    ? 'Demo mode · No device connected · Showing sample values'
                    : 'Live · Receiving readings from device',
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color:
                _isDemoMode ? const Color(0xFFE5E7EB) : const Color(0xFFDCFCE7),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(_isDemoMode ? Icons.science_outlined : Icons.wifi,
                size: 14,
                color: _isDemoMode
                    ? const Color(0xFF6B7280)
                    : const Color(0xFF16A34A)),
            const SizedBox(width: 6),
            Text(_isDemoMode ? 'Demo mode' : 'Live',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _isDemoMode
                        ? const Color(0xFF6B7280)
                        : const Color(0xFF16A34A))),
          ]),
        ),
      ],
    );
  }

  // ---------- Sensor cards ----------
  Widget _sensorCards() {
    return LayoutBuilder(builder: (context, c) {
      final isWide = c.maxWidth > 800;
      final cards = _sensors.map(_sensorCard).toList();
      if (isWide) {
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < cards.length; i++) ...[
                Expanded(child: cards[i]),
                if (i < cards.length - 1) const SizedBox(width: 16),
              ],
            ],
          ),
        );
      }
      return Column(children: [
        for (var i = 0; i < cards.length; i++) ...[
          cards[i],
          if (i < cards.length - 1) const SizedBox(height: 12),
        ],
      ]);
    });
  }

  Widget _sensorCard(_SensorInfo s) {
    final selected = s.key == _selected;
    final isBrix = s.key == _SensorKey.brix;
    final value = _currentValue(s.key).toStringAsFixed(s.decimals);

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _selected = s.key),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: selected ? s.color : Colors.transparent, width: 1.6),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: s.color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(s.icon, color: s.color, size: 20),
              ),
              const Spacer(),
              _badge(DataSourceBadge.forType(s.source)),
            ]),
            const SizedBox(height: 14),
            Text.rich(TextSpan(children: [
              TextSpan(
                  text: value,
                  style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: s.color)),
              TextSpan(
                  text: '  ${s.unit}',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600)),
            ])),
            const SizedBox(height: 2),
            Text(s.name,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF111827))),
            const SizedBox(height: 2),
            Text(s.hardware,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
            const SizedBox(height: 10),
            Text(s.refLabel,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
            const SizedBox(height: 8),
            if (isBrix) ...[
              Text('Last recorded: ${getBrixLastUpdatedLabel()}',
                  style:
                      TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _showRecordBrixDialog,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF16A34A),
                    side: const BorderSide(color: Color(0xFF16A34A)),
                  ),
                  icon: const Icon(Icons.science_outlined, size: 16),
                  label: const Text('Record Brix'),
                ),
              ),
            ] else
              Text(
                s.source == DataSourceType.live
                    ? 'Streaming from device'
                    : 'Sample value (no device connected)',
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
              ),
          ],
        ),
      ),
    );
  }

  // ---------- Trend chart ----------
  Widget _trendCard() {
    final s = _selectedInfo;
    final isBrix = s.key == _SensorKey.brix;

    final data = switch (s.key) {
      _SensorKey.temperature => getTemperatureData(),
      _SensorKey.ph => getPhData(),
      _SensorKey.brix => getBrixData(),
    };

    final caption = isBrix
        ? 'Manually recorded refractometer readings'
        : (s.source == DataSourceType.live
            ? 'Readings from device'
            : 'Sample readings (demo)');

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 10,
            spacing: 12,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('${s.name} Trend',
                        style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF111827))),
                    const SizedBox(width: 8),
                    _badge(DataSourceBadge.forType(s.source)),
                  ]),
                  const SizedBox(height: 2),
                  Text(caption,
                      style: TextStyle(
                          fontSize: 11.5, color: Colors.grey.shade500)),
                ],
              ),
              Wrap(
                spacing: 8,
                children: _sensors.map((x) {
                  final on = x.key == _selected;
                  return ChoiceChip(
                    label: Text(x.shortName),
                    selected: on,
                    showCheckmark: false,
                    selectedColor: x.color.withOpacity(0.18),
                    labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: on ? x.color : Colors.grey.shade600),
                    onSelected: (_) => setState(() => _selected = x.key),
                  );
                }).toList(),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 280,
            child: TrendChart(
              key: ValueKey(s.key),
              data: data,
              lineColor: s.color,
              curved: !isBrix,
              showDots: isBrix,
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Summary table ----------
  Widget _summaryCard() {
    TextStyle head() => TextStyle(
        fontSize: 12, fontWeight: FontWeight.w600, color: Colors.grey.shade600);

    Widget cell(Widget child) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: child);

    TableRow headerRow() => TableRow(
          decoration: const BoxDecoration(color: Color(0xFFF3F4F6)),
          children: [
            for (final h in [
              'Measurement',
              'Current',
              'Unit',
              'Source',
              'Status',
              'Sensor range'
            ])
              cell(Text(h, style: head())),
          ],
        );

    TableRow rowFor(_SensorInfo s) {
      final v = _currentValue(s.key);
      String status;
      Color statusColor;
      if (s.refMin == null || s.refMax == null) {
        status = '—';
        statusColor = Colors.grey.shade500;
      } else if (v >= s.refMin! && v <= s.refMax!) {
        status = 'In range';
        statusColor = const Color(0xFF16A34A);
      } else {
        status = 'Out of range';
        statusColor = const Color(0xFFDC2626);
      }
      final badge = DataSourceBadge.forType(s.source);
      return TableRow(children: [
        cell(Text(s.name,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
        cell(Text(v.toStringAsFixed(s.decimals),
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700, color: s.color))),
        cell(Text(s.unit, style: const TextStyle(fontSize: 13))),
        cell(Align(alignment: Alignment.centerLeft, child: _badge(badge))),
        cell(Text(status,
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: statusColor))),
        cell(Text(s.instrumentRange, style: const TextStyle(fontSize: 13))),
      ]);
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 16, 18, 12),
            child: Text('Measurement Summary',
                style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF111827))),
          ),
          LayoutBuilder(builder: (context, c) {
            final width = c.maxWidth < 680 ? 680.0 : c.maxWidth;
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: width,
                child: Table(
                  columnWidths: const {
                    0: FlexColumnWidth(2.2),
                    1: FlexColumnWidth(1.2),
                    2: FlexColumnWidth(1),
                    3: FlexColumnWidth(1.4),
                    4: FlexColumnWidth(1.4),
                    5: FlexColumnWidth(1.8),
                  },
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  children: [headerRow(), ..._sensors.map(rowFor)],
                ),
              ),
            );
          }),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
            child: Text(
              'Status uses provisional reference ranges (not yet sourced from '
              'literature). "Sensor range" is the measuring range of the '
              'hardware, not a fermentation target.',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Small helpers ----------
  Widget _badge(DataSourceBadge b) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Color(b.backgroundColorValue),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(b.label,
          style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: Color(b.textColorValue))),
    );
  }
}

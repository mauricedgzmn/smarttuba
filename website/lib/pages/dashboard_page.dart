import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../models/batch.dart';
import '../models/app_user.dart';
import '../services/batch_service.dart';
import '../services/auth_service.dart';
import '../widgets/app_shell.dart';
import '../widgets/charts/trend_chart.dart';
import '../data/mock_dashboard_data.dart';

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  Future<void> _showRecordBrixDialog(
      BuildContext context, List<Batch> batches) async {
    Batch? selectedBatch = batches.isNotEmpty ? batches.first : null;
    final brixController = TextEditingController();

    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Record Brix'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Batch',
                    style:
                        TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                DropdownButtonFormField<Batch>(
                  initialValue: selectedBatch,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  items: batches
                      .map((b) => DropdownMenuItem(
                            value: b,
                            child: Text(b.batchName,
                                overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (value) =>
                      setDialogState(() => selectedBatch = value),
                ),
                const SizedBox(height: 16),
                const Text('Brix (°Bx)',
                    style:
                        TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                TextField(
                  controller: brixController,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    hintText: 'e.g. 16.2',
                    border: OutlineInputBorder(),
                    isDense: true,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Time',
                    style:
                        TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade400),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    DateFormat('h:mm a, MMM d').format(DateTime.now()),
                    style: TextStyle(color: Colors.grey.shade700),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A)),
              onPressed: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('Brix reading recorded (UI preview only)')),
                );
              },
              child: const Text('Save Reading'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final batchService = BatchService();
    final authService = AuthService();

    return AppShell(
      currentRoute: '/dashboard',
      child: LayoutBuilder(
        builder: (context, constraints) {
          const maxContentWidth = 1200.0;
          final horizontalPadding = constraints.maxWidth > maxContentWidth + 56
              ? (constraints.maxWidth - maxContentWidth) / 2
              : 28.0;

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
                horizontalPadding, 20, horizontalPadding, 40),
            child: StreamBuilder<List<Batch>>(
              stream: batchService.watchBatches(),
              builder: (context, snapshot) {
                final batches = snapshot.data ?? [];

                final tempBadge =
                    DataSourceBadge.forType(temperatureDataSource);
                final phBadge = DataSourceBadge.forType(pHDataSource);
                final brixBadge = DataSourceBadge.forType(brixDataSource);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                              color: Color(0xFF16A34A), shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 6),
                        const Text('System Online',
                            style: TextStyle(
                                color: Color(0xFF16A34A),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                        DateFormat('M/d/yyyy, h:mm:ss a')
                            .format(DateTime.now()),
                        style: TextStyle(
                            color: Colors.grey.shade500, fontSize: 12)),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        FutureBuilder<AppUser?>(
                          future: authService.getCurrentAppUser(),
                          builder: (context, userSnap) {
                            // CHANGED: falls back to Auth name / email prefix
                            // when the Firestore profile has no name.
                            final stored = userSnap.data?.fullName.trim() ?? '';
                            final name = stored.isNotEmpty
                                ? stored
                                : authService.fallbackName;
                            final first = (name == null || name.trim().isEmpty)
                                ? ''
                                : name.trim().split(RegExp(r'\s+')).first;
                            return Text(
                              first.isEmpty ? 'Hello 👋' : 'Hello, $first 👋',
                              style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF111827)),
                            );
                          },
                        ),
                        const Spacer(),
                        OutlinedButton.icon(
                          onPressed: () =>
                              _showRecordBrixDialog(context, batches),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF16A34A),
                            side: const BorderSide(color: Color(0xFF16A34A)),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                          ),
                          icon: const Icon(Icons.science_outlined, size: 17),
                          label: const Text('Record Brix'),
                        ),
                        const SizedBox(width: 10),
                        FilledButton.icon(
                          onPressed: () => context.go('/fermentation-input'),
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF16A34A),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 18, vertical: 12),
                          ),
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('New Batch'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    LayoutBuilder(builder: (context, c) {
                      final isWide = c.maxWidth > 800;
                      final cards = [
                        _StatCard(
                          icon: Icons.science_outlined,
                          iconColor: const Color(0xFF16A34A),
                          value: '${batches.length}',
                          label: 'Active Batches',
                          sub: 'Currently fermenting',
                        ),
                        _StatCard(
                          icon: Icons.thermostat,
                          iconColor: const Color(0xFFF97316),
                          value:
                              '${getCurrentTemperature().toStringAsFixed(1)}°C',
                          label: 'Current Temperature',
                          badge: tempBadge,
                        ),
                        _StatCard(
                          icon: Icons.water_drop_outlined,
                          iconColor: const Color(0xFF0EA5E9),
                          value: getCurrentPH().toStringAsFixed(2),
                          label: 'Current pH',
                          badge: phBadge,
                        ),
                        _StatCard(
                          icon: Icons.star_border,
                          iconColor: const Color(0xFFEAB308),
                          value: '${getCurrentBrix().toStringAsFixed(1)}°Bx',
                          label: 'Latest Brix',
                          sub: 'Last updated: ${getBrixLastUpdatedLabel()}',
                          badge: brixBadge,
                        ),
                      ];
                      return isWide
                          ? Row(
                              children: cards
                                  .map((c) => Expanded(
                                      child: Padding(
                                          padding:
                                              const EdgeInsets.only(right: 12),
                                          child: c)))
                                  .toList())
                          : Wrap(spacing: 12, runSpacing: 12, children: cards);
                    }),
                    const SizedBox(height: 20),
                    LayoutBuilder(builder: (context, c) {
                      final isWide = c.maxWidth > 800;
                      final tempChart = _ChartCard(
                        title: 'Temperature Over Time',
                        badge: tempBadge,
                        child: TrendChart(
                          data: getTemperatureData(),
                          lineColor: const Color(0xFFF97316),
                        ),
                      );
                      final pHChart = _ChartCard(
                        title: 'pH Level Over Time',
                        badge: phBadge,
                        child: TrendChart(
                          data: getPhData(),
                          lineColor: const Color(0xFF0D9488),
                        ),
                      );
                      return isWide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                  Expanded(child: tempChart),
                                  const SizedBox(width: 16),
                                  Expanded(child: pHChart),
                                ])
                          : Column(children: [
                              tempChart,
                              const SizedBox(height: 16),
                              pHChart,
                            ]);
                    }),
                    const SizedBox(height: 16),
                    _ChartCard(
                      title: 'Brix Progression',
                      badge: brixBadge,
                      child: TrendChart(
                        data: getBrixData(),
                        lineColor: const Color(0xFFEAB308),
                        curved: false,
                        showDots: true,
                      ),
                    ),
                    const SizedBox(height: 28),
                    Row(
                      children: [
                        const Text('My Fermentation Batches',
                            style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF111827))),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: () => context.go('/fermentation-input'),
                          icon: const Icon(Icons.add,
                              size: 16, color: Color(0xFF16A34A)),
                          label: const Text('Add New',
                              style: TextStyle(color: Color(0xFF16A34A))),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (batches.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(32),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(Icons.science_outlined,
                                  size: 36, color: Colors.grey.shade400),
                              const SizedBox(height: 10),
                              const Text('No batches yet',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w600)),
                              const SizedBox(height: 4),
                              Text(
                                  'Create your first batch to start monitoring',
                                  style: TextStyle(
                                      color: Colors.grey.shade500,
                                      fontSize: 13)),
                            ],
                          ),
                        ),
                      )
                    else
                      LayoutBuilder(builder: (context, c) {
                        final isWide = c.maxWidth > 800;
                        final cards = batches
                            .map((b) => GestureDetector(
                                  onTap: () => context.go('/batch/${b.id}'),
                                  child: _BatchCard(batch: b),
                                ))
                            .toList();
                        return isWide
                            ? Wrap(
                                spacing: 16,
                                runSpacing: 16,
                                children: cards
                                    .map((c) => SizedBox(
                                        width: (constraints.maxWidth -
                                                horizontalPadding * 2 -
                                                16) /
                                            2,
                                        child: c))
                                    .toList(),
                              )
                            : Column(
                                children: cards
                                    .map((c) => Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 16),
                                        child: c))
                                    .toList(),
                              );
                      }),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;
  final String? sub;
  final DataSourceBadge? badge;

  const _StatCard({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
    this.sub,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(value,
                        style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF111827))),
                    if (badge != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Color(badge!.backgroundColorValue),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(badge!.label,
                            style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: Color(badge!.textColorValue))),
                      ),
                    ],
                  ],
                ),
                Text(label,
                    style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.grey.shade600,
                        fontWeight: FontWeight.w500)),
                if (sub != null)
                  Text(sub!,
                      style: TextStyle(
                          fontSize: 10.5, color: Colors.grey.shade400)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  final String title;
  final DataSourceBadge badge;
  final Widget child;

  const _ChartCard(
      {required this.title, required this.badge, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 260,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title,
                  style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF111827))),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Color(badge.backgroundColorValue),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(badge.label,
                    style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Color(badge.textColorValue))),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _BatchCard extends StatelessWidget {
  final Batch batch;

  const _BatchCard({required this.batch});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(batch.batchName,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF111827))),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text('Active',
                    style: TextStyle(
                        color: Color(0xFF16A34A),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${batch.sensorId.isEmpty ? "—" : batch.sensorId} · ${batch.location.isEmpty ? "—" : batch.location}',
            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                  child: _miniStat('${batch.temperature.toStringAsFixed(1)}°C',
                      'Temp', const Color(0xFFF97316))),
              Expanded(
                  child: _miniStat(batch.pH.toStringAsFixed(1), 'pH',
                      const Color(0xFF0D9488))),
              Expanded(
                  child: _miniStat('${batch.sugarBrix.toStringAsFixed(1)}°Bx',
                      'Brix (Manual)', const Color(0xFFEAB308))),
            ],
          ),
          const SizedBox(height: 14),
          Text(
              'Started: ${DateFormat('MMM d, h:mm a').format(batch.startDate)}',
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500)),
          const SizedBox(height: 4),
          Text('Duration: ${batch.fermentationTimeDays} day(s)',
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500)),
        ],
      ),
    );
  }

  Widget _miniStat(String value, String label, Color color) {
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(value,
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w700, color: color)),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 9.5, color: Colors.grey.shade600)),
        ],
      ),
    );
  }
}

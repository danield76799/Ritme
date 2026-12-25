import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import '../service_locator.dart';
import '../widgets/datum_navigator.dart';
import '../utils/logger.dart';
import '../widgets/empty_state.dart';
import '../widgets/owned_controllers.dart';
import '../generated/l10n/app_localizations.dart';

class WeightScreen extends StatefulWidget {
  const WeightScreen({super.key});

  @override
  State<WeightScreen> createState() => _WeightScreenState();
}

class _WeightScreenState extends State<WeightScreen> {
  List<Map<String, dynamic>> _weightLogs = [];
  bool _isLoading = true;
  DateTime _selectedDate = DateTime.now();
  




  @override
  void initState() {
    super.initState();
    _loadWeightLogs();
  }

  Future<void> _loadWeightLogs() async {
    try {
      final logs = await db.getWeightLogs();
      // Sort by date ascending (oldest first) so most recent is on the right
      logs.sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
      if (mounted) {
        setState(() {
          _weightLogs = logs;
          _isLoading = false;
        });
      }
    } catch (e) {
      AppLogger.error('ERROR loading weight logs', error: e);
      if (mounted) {
        setState(() {
          _weightLogs = [];
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _addWeightLog() async {
    try {
    // Check if weight already logged on selected date
    final selectedDateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
    final existingLog = _weightLogs.firstWhere(
      (log) => log['date'] == selectedDateStr,
      orElse: () => {},
    );
    
    final alreadyLoggedToday = existingLog.isNotEmpty;
    
    if (alreadyLoggedToday) {
      // Show edit dialog instead of error
      final weightController = TextEditingController(
        text: existingLog['weight']?.toString() ?? '',
      );
      final notesController = TextEditingController(
        text: existingLog['notes']?.toString() ?? '',
      );

      final result = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => OwnedControllers(
          controllers: [weightController, notesController],
          child: AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text(AppLocalizations.of(context).gewichtBewerkenVoor(DateFormat('d MMM yyyy').format(_selectedDate))),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: weightController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).gewichtKgGebruikPunt,
                  hintText: AppLocalizations.of(context).bijv1015,
                  prefixIcon: const Icon(Icons.monitor_weight),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).notitiesOptioneel,
                  prefixIcon: const Icon(Icons.notes),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(AppLocalizations.of(context).annuleren),
            ),
            ElevatedButton(
              onPressed: () {
                if (weightController.text.isNotEmpty) {
                  final normalizedWeight = weightController.text.replaceAll(',', '.');
                  final weight = double.tryParse(normalizedWeight);
                  
                  if (weight == null || weight < 20 || weight > 300) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(
                        content: Text(AppLocalizations.of(context).gewichtMoetTussen20),
                        backgroundColor: AppTheme.error,
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                      ),
                    );
                    return;
                  }
                  
                  Navigator.pop(dialogContext, {
                    'weight': weight,
                    'notes': notesController.text,
                  });
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
              ),
              child: Text(AppLocalizations.of(context).opslaan, style: TextStyle(color: Theme.of(context).colorScheme.onPrimary)),
            ),
          ],
        ),
        ),
      );

      if (result != null) {
        // Upsert — date is the key, so this overwrites any existing entry
        await db.insertWeightLog(
          selectedDateStr,
          (result['weight'] as num).toDouble(),
          (result['notes']?.toString() ?? '').isEmpty ? null : result['notes']?.toString(),
        );
        await _loadWeightLogs();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppLocalizations.of(context).gewichtOpgeslagenVoor(DateFormat('d MMM yyyy').format(_selectedDate))),
              backgroundColor: AppTheme.success,
            ),
          );
        }
      }
      return;
    }
    
    // New weight log
    final weightController = TextEditingController();
    final notesController = TextEditingController();

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => OwnedControllers(
        controllers: [weightController, notesController],
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(AppLocalizations.of(context).gewichtToevoegenVoor(DateFormat('d MMM yyyy').format(_selectedDate))),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: weightController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).gewichtKgGebruikPunt,
                hintText: AppLocalizations.of(context).bijv1015,
                prefixIcon: const Icon(Icons.monitor_weight),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: notesController,
              maxLines: 2,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).notitiesOptioneel,
                prefixIcon: const Icon(Icons.notes),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(AppLocalizations.of(context).annuleren),
          ),
          ElevatedButton(
            onPressed: () {
              if (weightController.text.isNotEmpty) {
                // Accept both comma and dot as decimal separator
                final normalizedWeight = weightController.text.replaceAll(',', '.');
                final weight = double.tryParse(normalizedWeight);
                
                // Validatie: gewicht moet realistisch zijn (20-300 kg)
                if (weight == null || weight < 20 || weight > 300) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    SnackBar(
                      content: Text(AppLocalizations.of(context).gewichtMoetTussen20),
                      backgroundColor: AppTheme.error,
                      behavior: SnackBarBehavior.floating,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                    ),
                  );
                  return;
                }
                
                Navigator.pop(dialogContext, {
                  'weight': weight,
                  'notes': notesController.text,
                });
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
            ),
            child: Text(AppLocalizations.of(context).opslaan, style: TextStyle(color: Theme.of(context).colorScheme.onPrimary)),
          ),
        ],
      ),
      ),
    );

    if (result != null) {
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
      await db.insertWeightLog(
        dateStr,
        (result['weight'] as num).toDouble(),
        (result['notes']?.toString() ?? '').isEmpty ? null : result['notes']?.toString(),
      );
      await _loadWeightLogs();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).gewichtOpgeslagenVoor(DateFormat('d MMM yyyy').format(_selectedDate))),
            backgroundColor: AppTheme.success,
          ),
        );
      }
    }
    } catch (e) {
      AppLogger.error('Error adding weight log', error: e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).foutOpslaan2(e)),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
  }

  Future<void> _deleteWeightLog(int id) async {
    await db.deleteWeightLog(id);
    _loadWeightLogs();
  }

  /// As-stap voor de gewichtsgrafiek: niet te fijn (anders overlappen de
  /// labels), wel altijd een round getal in kg.
  double _gewichtAsStap(double bereik) {
    if (bereik <= 6) return 1;
    if (bereik <= 12) return 2;
    if (bereik <= 30) return 5;
    return 10;
  }

  List<FlSpot> _getChartData() {
    final spots = <FlSpot>[];
    for (int i = 0; i < _weightLogs.length; i++) {
      final log = _weightLogs[i];
      final weightValue = log['weight'];
      double weight;
      if (weightValue is String) {
        weight = double.tryParse(weightValue) ?? 0.0;
      } else if (weightValue is num) {
        weight = weightValue.toDouble();
      } else {
        weight = 0.0;
      }
      spots.add(FlSpot(i.toDouble(), weight));
    }
    return spots;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        title: Text(
          AppLocalizations.of(context).gewicht,
          style: TextStyle(color: Theme.of(context).colorScheme.onSurface),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _isLoading
          ? Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary))
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Datum navigator
                    DatumNavigator(
                      geselecteerdeDatum: _selectedDate,
                      onDatumVeranderd: (date) {
                        setState(() => _selectedDate = date);
                      },
                    ),
                    const SizedBox(height: 24),

                    // Grafiek
                    if (_weightLogs.length >= 2)
                      Builder(builder: (context) {
                        final spots = _getChartData();
                        final waarden = spots.map((s) => s.y).toList();
                        final laagste = waarden.reduce((a, b) => a < b ? a : b);
                        final hoogste = waarden.reduce((a, b) => a > b ? a : b);
                        // Marge boven/onder zodat de buitenste labels niet
                        // tegen de rand of op elkaar staan.
                        final minY = (laagste - 1).floorToDouble();
                        final maxY = (hoogste + 1).ceilToDouble();
                        final stap = _gewichtAsStap(maxY - minY);
                        return Container(
                        height: 250,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: AppTheme.cardBorder(context),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.05),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: LineChart(
                          LineChartData(
                            minY: minY,
                            maxY: maxY,
                            gridData: FlGridData(
                              show: true,
                              drawVerticalLine: false,
                              horizontalInterval: stap,
                            ),
                            titlesData: FlTitlesData(
                              leftTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 46,
                                  interval: stap,
                                  getTitlesWidget: (value, meta) => Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: Text(
                                      value.toStringAsFixed(0),
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Theme.of(context).colorScheme.outline,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              bottomTitles: const AxisTitles(
                                sideTitles: SideTitles(showTitles: false),
                              ),
                              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                            ),
                            borderData: FlBorderData(show: false),
                            lineBarsData: [
                              LineChartBarData(
                                spots: spots,
                                isCurved: true,
                                color: Theme.of(context).colorScheme.primary,
                                barWidth: 3,
                                dotData: const FlDotData(show: true),
                                belowBarData: BarAreaData(
                                  show: true,
                                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                      }),

                    if (_weightLogs.length >= 2) const SizedBox(height: 24),

                    // Statistieken
                    if (_weightLogs.isNotEmpty)
                      _buildStatsCard(),

                    if (_weightLogs.isNotEmpty) const SizedBox(height: 24),

                    // Geschiedenis
                    Row(
                      children: [
                        Container(
                          width: 4,
                          height: 24,
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.primary,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          AppLocalizations.of(context).geschiedenis,
                          style: TextStyle(
                            color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    if (_weightLogs.isEmpty)
                      EmptyState(
                        icon: Icons.monitor_weight_outlined,
                        title: AppLocalizations.of(context).nogGeenGewichtGelogd,
                        subtitle: AppLocalizations.of(context).eersteGewichtsmeting,
                      )
                    else
                      ListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _weightLogs.length,
                        itemBuilder: (context, index) {
                          // Show in reverse order (newest first)
                          final log = _weightLogs[_weightLogs.length - 1 - index];
                          final date = DateTime.parse(log['date']);
                          return Dismissible(
                            key: Key(log['id'].toString()),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 20),
                              // AppTheme.error (#D32F2F) geeft wit 4.98:1;
                              // Colors.red (#F44336) maar 3.36:1.
                              color: AppTheme.error,
                              child: const Icon(Icons.delete, color: Colors.white),
                            ),
                            onDismissed: (_) => _deleteWeightLog(log['id']),
                            child: Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: AppTheme.cardBorder(context),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.04),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                                    ),
                                    child: Icon(Icons.monitor_weight, color: Theme.of(context).colorScheme.primary),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${log['weight']} kg',
                                          style: TextStyle(
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                            color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal,
                                          ),
                                        ),
                                        if (log['notes'] != null && log['notes'].toString().isNotEmpty)
                                          Text(
                                            log['notes'],
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: Theme.of(context).textTheme.bodyMedium?.color,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    DateFormat('d MMM yyyy').format(date),
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: Theme.of(context).colorScheme.outline,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addWeightLog,
        backgroundColor: Theme.of(context).colorScheme.primary,
        icon: Icon(Icons.add, color: Theme.of(context).colorScheme.onPrimary),
        label: Text(
          _weightLogs.any((log) => log['date'] == DateFormat('yyyy-MM-dd').format(_selectedDate))
            ? AppLocalizations.of(context).gewichtBewerken
            : AppLocalizations.of(context).gewichtLoggen,
          style: TextStyle(color: Theme.of(context).colorScheme.surface, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }

  Widget _buildStatsCard() {
    final weights = _weightLogs.map((log) {
      final w = log['weight'];
      if (w is String) return double.tryParse(w) ?? 0.0;
      if (w is num) return w.toDouble();
      return 0.0;
    }).toList();
    final minWeight = weights.reduce((a, b) => a < b ? a : b);
    final maxWeight = weights.reduce((a, b) => a > b ? a : b);
    final avgWeight = weights.reduce((a, b) => a + b) / weights.length;
    
    double? weightChange;
    if (_weightLogs.length >= 2) {
      final firstValue = _weightLogs.first['weight'];
      final lastValue = _weightLogs.last['weight'];
      final first = (firstValue is String) ? double.tryParse(firstValue) ?? 0.0 : (firstValue as num).toDouble();
      final last = (lastValue is String) ? double.tryParse(lastValue) ?? 0.0 : (lastValue as num).toDouble();
      weightChange = last - first;
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Theme.of(context).colorScheme.primary, Theme.of(context).colorScheme.primary.withValues(alpha: 0.8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            AppLocalizations.of(context).statistieken,
            style: TextStyle(color: Theme.of(context).colorScheme.onPrimary,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildStatItem(AppLocalizations.of(context).gemiddeld, '${avgWeight.toStringAsFixed(1)} kg'),
              ),
              Expanded(
                child: _buildStatItem(AppLocalizations.of(context).minimum, '${minWeight.toStringAsFixed(1)} kg'),
              ),
              Expanded(
                child: _buildStatItem(AppLocalizations.of(context).maximum, '${maxWeight.toStringAsFixed(1)} kg'),
              ),
            ],
          ),
          if (weightChange != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(AppTheme.smallRadius),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    weightChange <= 0 ? Icons.trending_down : Icons.trending_up,
                    color: Theme.of(context).colorScheme.surface,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    AppLocalizations.of(context).veranderingMetKg(
                        '${weightChange > 0 ? '+' : ''}${weightChange.toStringAsFixed(1)}'),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.surface,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStatItem(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            color: Theme.of(context).colorScheme.surface,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(color: Theme.of(context).colorScheme.onPrimary.withValues(alpha: 0.7),
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}




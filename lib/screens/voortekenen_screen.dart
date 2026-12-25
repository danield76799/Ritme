import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../service_locator.dart';
import '../widgets/empty_state.dart';
import '../widgets/owned_controllers.dart';
import '../generated/l10n/app_localizations.dart';

class VoortekenenScreen extends StatefulWidget {
  const VoortekenenScreen({super.key});

  @override
  State<VoortekenenScreen> createState() => _VoortekenenScreenState();
}

class _VoortekenenScreenState extends State<VoortekenenScreen> {
  List<Map<String, dynamic>> _checklist = [];
  Map<int, Map<String, int>> _todaysLogs = {}; // checklist_id -> {present, severity}
  Map<int, String> _todaysNotes = {}; // checklist_id -> notes
  bool _isLoading = true;
  bool _isSaving = false;
  String? _lastDate;
  bool _showCopyButton = false;

  String get _todayDate {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final checklist = await db.getEnabledProdromalChecklist();
      final todaysLogs = await db.getProdromalLogs(_todayDate);
      final lastDate = await db.getLastProdromalDate();

      final logsMap = <int, Map<String, int>>{};
      final notesMap = <int, String>{};
      for (var log in todaysLogs) {
        final cid = log['checklist_id'];
        if (cid != null) {
          logsMap[cid] = {
            'present': log['present'] is int ? log['present'] : int.tryParse('${log['present']}') ?? 0,
            'severity': log['severity'] is int ? log['severity'] : int.tryParse('${log['severity']}') ?? 1,
          };
          notesMap[cid] = log['notes']?.toString() ?? '';
        }
      }

      // Show copy button if no logs today but there are previous logs
      final hasLogsToday = todaysLogs.isNotEmpty;
      final hasPreviousLogs = lastDate != null && lastDate != _todayDate;

      if (mounted) {
        setState(() {
          _checklist = checklist;
          _todaysLogs = logsMap;
          _todaysNotes = notesMap;
          _lastDate = lastDate;
          _showCopyButton = !hasLogsToday && hasPreviousLogs;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _copyFromLastDate() async {
    if (_lastDate == null) return;
    
    setState(() => _isLoading = true);
    try {
      await db.copyProdromalLogs(_lastDate!, _todayDate);
      await _loadData(); // Reload to show copied data
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppLocalizations.of(context).voortekenenGekopieerdPas(_lastDate!)),
            backgroundColor: Theme.of(context).colorScheme.primary,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).foutKopieren), backgroundColor: AppTheme.error),
        );
        setState(() => _isLoading = false);
      }
    }
  }

  String _categoryLabel(String category) {
    switch (category) {
      case 'manie':
        return AppLocalizations.of(context).manieHypomanie;
      case 'depressie':
        return '🔵 Depressie';
      case 'gemengd':
        return AppLocalizations.of(context).gemengdStress;
      default:
        return category;
    }
  }

  Color _categoryColor(String category) {
    switch (category) {
      case 'manie':
        return Colors.orange;
      case 'depressie':
        return Colors.blue;
      case 'gemengd':
        return Colors.amber.shade700;
      default:
        return Colors.grey;
    }
  }

  Future<void> _saveAll() async {
    setState(() => _isSaving = true);
    try {
      for (var item in _checklist) {
        final cid = item['id'] as int;
        final log = _todaysLogs[cid];
        await db.upsertProdromalLog({
          'date': _todayDate,
          'checklist_id': cid,
          'present': log?['present'] ?? 0,
          'severity': log?['severity'] ?? 1,
          'notes': _todaysNotes[cid] ?? '',
        });
      }

      // Check for warnings
      final summary = await db.getProdromalSummary(_todayDate);
      final manieCount = summary?['manie_count'];
      final depressieCount = summary?['depressie_count'];

      if (mounted) {
        String message = 'Voortekenen opgeslagen ✓';
        if (manieCount != null && manieCount > 3) {
          message += '\n⚠️ Let op: $manieCount manie-voortekenen vandaag';
        }
        if (depressieCount != null && depressieCount > 3) {
          message += '\n⚠️ Let op: $depressieCount depressie-voortekenen vandaag';
        }

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: (manieCount > 3 || depressieCount > 3) ? AppTheme.warning : Theme.of(context).colorScheme.primary,
            duration: const Duration(seconds: 4),
          ),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).foutOpslaan), backgroundColor: AppTheme.error),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(title: Text(AppLocalizations.of(context).voortekenen2, style: TextStyle(color: Theme.of(context).colorScheme.onSurface))),
        body: Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary)),
      );
    }

    String? lastCategory;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        title: Text(AppLocalizations.of(context).voortekenen2, style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
        leading: IconButton(icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface), onPressed: () => Navigator.pop(context)),
        actions: [
          TextButton.icon(
            onPressed: () => _showHistory(context),
            icon: Icon(Icons.history, color: Theme.of(context).colorScheme.onSurface),
            label: Text(AppLocalizations.of(context).historie, style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Info card — kleuren volgen de mode: een licht-oranje kaart
            // met diep-oranje tekst werkt niet op een donkere ondergrond.
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.streakText(Theme.of(context).brightness).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.streakText(Theme.of(context).brightness).withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  Icon(Icons.info_outline, color: AppTheme.streakText(Theme.of(context).brightness)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context).checkDagelijksVoortekenen,
                      style: TextStyle(color: AppTheme.streakText(Theme.of(context).brightness), fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Copy from yesterday button
            if (_showCopyButton) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.infoOn(Theme.of(context).brightness).withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.infoOn(Theme.of(context).brightness).withValues(alpha: 0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.content_copy, color: AppTheme.infoOn(Theme.of(context).brightness), size: 20),
                        const SizedBox(width: 8),
                        Text(
                          AppLocalizations.of(context).snelStarten,
                          style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.infoOn(Theme.of(context).brightness), fontSize: 14),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      AppLocalizations.of(context).kopieerVorigeDag(_lastDate ?? ''),
                      style: TextStyle(color: AppTheme.infoOn(Theme.of(context).brightness), fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _copyFromLastDate,
                        icon: Icon(Icons.copy, size: 18, color: AppTheme.infoOn(Theme.of(context).brightness)),
                        label: Text(AppLocalizations.of(context).kopieer(_lastDate!), style: TextStyle(color: AppTheme.infoOn(Theme.of(context).brightness))),
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(color: AppTheme.infoOn(Theme.of(context).brightness).withValues(alpha: 0.55)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
            ],

            // Checklist items grouped by category
            ..._checklist.map((item) {
              final category = item['category'] as String;
              final showHeader = category != lastCategory;
              lastCategory = category;
              final cid = item['id'] as int;
              final log = _todaysLogs[cid];
              final isPresent = (log?['present'] ?? 0) == 1;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (showHeader) ...[
                    const SizedBox(height: 8),
                    Text(
                      _categoryLabel(category),
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: _categoryColor(category)),
                    ),
                    const SizedBox(height: 8),
                  ],
                  _buildCheckItem(item, isPresent, cid, log?['severity'] ?? 1),
                ],
              );
            }),

            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                onPressed: _isSaving ? null : _saveAll,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                ),
                child: _isSaving
                    ? SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Theme.of(context).colorScheme.surface, strokeWidth: 2))
                    : Text(AppLocalizations.of(context).opslaan, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 80),
          ],
        ),
      ),
    );
  }

  Widget _buildCheckItem(Map<String, dynamic> item, bool isPresent, int cid, int severity) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: isPresent
            ? AppTheme.streakText(Theme.of(context).brightness).withValues(alpha: 0.10)
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
        border: Border.all(
          color: isPresent
              ? AppTheme.streakText(Theme.of(context).brightness).withValues(alpha: 0.55)
              : Theme.of(context).colorScheme.outline.withValues(alpha: 0.35),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
        onTap: () {
          setState(() {
            final newPresent = isPresent ? 0 : 1;
            _todaysLogs[cid] = {'present': newPresent, 'severity': severity};
            if (!isPresent) {
              _todaysNotes[cid] = _todaysNotes[cid] ?? '';
            }
          });
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Icon(
                isPresent ? Icons.check_box : Icons.check_box_outline_blank,
                color: isPresent ? AppTheme.streakText(Theme.of(context).brightness) : Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  item['sign'] as String,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isPresent ? FontWeight.w600 : FontWeight.normal,
                    color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal,
                  ),
                ),
              ),
              if (isPresent)
                PopupMenuButton<int>(
                  padding: EdgeInsets.zero,
                  icon: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: (severity >= 3 ? AppTheme.dangerOn(Theme.of(context).brightness) : severity == 2 ? AppTheme.streakText(Theme.of(context).brightness) : AppTheme.successOn(Theme.of(context).brightness)).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(AppTheme.smallRadius),
                    ),
                    child: Text(
                      severity >= 3 ? AppLocalizations.of(context).ernstig : severity == 2 ? AppLocalizations.of(context).matig : AppLocalizations.of(context).licht,
                      style: TextStyle(fontSize: 12, color: severity >= 3 ? AppTheme.dangerOn(Theme.of(context).brightness) : severity == 2 ? AppTheme.streakText(Theme.of(context).brightness) : AppTheme.successOn(Theme.of(context).brightness)),
                    ),
                  ),
                  onSelected: (val) {
                    setState(() {
                      _todaysLogs[cid] = {'present': 1, 'severity': val};
                    });
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(value: 1, child: Text(AppLocalizations.of(context).licht, style: TextStyle(color: AppTheme.successOn(Theme.of(context).brightness)))),
                    PopupMenuItem(value: 2, child: Text(AppLocalizations.of(context).matig, style: TextStyle(color: AppTheme.streakText(Theme.of(context).brightness)))),
                    PopupMenuItem(value: 3, child: Text(AppLocalizations.of(context).ernstig, style: TextStyle(color: AppTheme.dangerOn(Theme.of(context).brightness)))),
                  ],
                ),
              // Notes icon
              if (isPresent)
                IconButton(
                  icon: Icon(
                    (_todaysNotes[cid] ?? '').isNotEmpty ? Icons.edit_note : Icons.add_comment_outlined,
                    size: 20,
                    color: (_todaysNotes[cid] ?? '').isNotEmpty ? AppTheme.streakText(Theme.of(context).brightness) : Theme.of(context).colorScheme.outline,
                  ),
                  onPressed: () => _showNoteDialog(cid, item['sign'] as String),
                  tooltip: AppLocalizations.of(context).opmerkingToevoegen,
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showNoteDialog(int cid, String signName) {
    final controller = TextEditingController(text: _todaysNotes[cid] ?? '');
    showDialog(
      context: context,
      builder: (ctx) => OwnedControllers(
        controllers: [controller],
        child: AlertDialog(
          title: Text(AppLocalizations.of(context).opmerking(signName), style: const TextStyle(fontSize: 16)),
          content: TextField(
            controller: controller,
            maxLines: 3,
            decoration: InputDecoration(
              hintText: AppLocalizations.of(context).beschrijfHoeVoortekenZich,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(AppLocalizations.of(context).annuleren),
            ),
            ElevatedButton(
              onPressed: () {
                setState(() {
                  _todaysNotes[cid] = controller.text;
                });
                Navigator.pop(ctx);
              },
              style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary),
              child: Text(AppLocalizations.of(context).opslaan, style: TextStyle(color: Theme.of(context).colorScheme.onPrimary)),
            ),
          ],
        ),
      ),
    );
  }

  void _showHistory(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(AppLocalizations.of(context).voortekenenHistorie),
        content: SizedBox(
          width: double.maxFinite,
          height: 300,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: db.getRecentProdromalTrends(14),
            builder: (context, snapshot) {
              if (!snapshot.hasData || snapshot.data!.isEmpty) {
                return EmptyState(
                  icon: Icons.flag_outlined,
                  title: AppLocalizations.of(context).nogGeenHistorie,
                  subtitle: AppLocalizations.of(context).geenVoortekenenLaatste14Dagen,
                );
              }
              return ListView.builder(
                itemCount: snapshot.data!.length,
                itemBuilder: (context, i) {
                  final item = snapshot.data![i];
                  final count = item['warning_count'];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: (count > 5 ? AppTheme.dangerOn(Theme.of(context).brightness) : AppTheme.streakText(Theme.of(context).brightness)).withValues(alpha: 0.18),
                      child: Text(count.toString(), style: TextStyle(color: count > 5 ? AppTheme.dangerOn(Theme.of(context).brightness) : AppTheme.streakText(Theme.of(context).brightness), fontWeight: FontWeight.bold)),
                    ),
                    title: Text(item['date'] as String),
                    subtitle: Text(AppLocalizations.of(context).voortekenen, style: TextStyle(color: Theme.of(context).textTheme.bodyMedium?.color)),
                  );
                },
              );
            },
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(AppLocalizations.of(context).sluiten))],
      ),
    );
  }
}

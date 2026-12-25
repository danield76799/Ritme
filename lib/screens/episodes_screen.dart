import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import '../service_locator.dart';
import '../widgets/owned_controllers.dart';
import '../generated/l10n/app_localizations.dart';

class EpisodesScreen extends StatefulWidget {
  const EpisodesScreen({super.key});

  @override
  State<EpisodesScreen> createState() => _EpisodesScreenState();
}

class _EpisodesScreenState extends State<EpisodesScreen> {
  List<Map<String, dynamic>> _episodes = [];
  bool _isLoading = true;

  // Semantiek per type (manie = rood, depressie = blauw, ...) blijft;
  // de tint wordt pas bij gebruik modus-bewust gekozen (zie _typeKleur),
  // zodat de iconen in dark mode leesbaar blijven.
  final _types = [
    {'value': 'hypomanie', 'key': 'hypomanie', 'icon': Icons.trending_up, 'tint': 'amber'},
    {'value': 'manie', 'key': 'manie', 'icon': Icons.warning, 'tint': 'red'},
    {'value': 'depressie', 'key': 'depressie', 'icon': Icons.trending_down, 'tint': 'blue'},
    {'value': 'gemengd', 'key': 'gemengd', 'icon': Icons.compare_arrows, 'tint': 'purple'},
    {'value': 'euthym', 'key': 'stabielEuthym', 'icon': Icons.check_circle, 'tint': 'green'},
  ];

  /// Modus-bewuste tint bij een episourcetype. Paars (gemengd) heeft geen
  /// helper; effen paars haalt als icoon ~3.3:1 op donker — genoeg voor
  /// grafische elementen.
  Color _typeKleur(String tint, Brightness helderheid) {
    switch (tint) {
      case 'amber':
        return AppTheme.streakText(helderheid);
      case 'red':
        return AppTheme.dangerOn(helderheid);
      case 'blue':
        return AppTheme.infoOn(helderheid);
      case 'green':
        return AppTheme.successOn(helderheid);
      default:
        return Colors.purple;
    }
  }

  /// Tint van een type-info (uit _types of een losse map met 'tint').
  Color _kleurVan(Map<String, dynamic>? typeInfo, BuildContext context) {
    if (typeInfo == null) return Colors.grey;
    if (typeInfo['tint'] is String) {
      return _typeKleur(typeInfo['tint'] as String, Theme.of(context).brightness);
    }
    return typeInfo['color'] as Color? ?? Colors.grey;
  }

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final episodes = await db.getEpisodes();
      if (mounted) {
        setState(() {
          _episodes = episodes;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showAddEpisode() {
    String? selectedType;
    final startController = TextEditingController(text: _todayDate);
    bool isActive = true;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => OwnedControllers(
        controllers: [startController],
        child: StatefulBuilder(
          builder: (ctx, setModalState) => Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 20),
              Text(AppLocalizations.of(context).nieuweEpisode, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 20),

              // Type selector
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _types.map((t) {
                  final isSelected = selectedType == t['value'];
                  return ChoiceChip(
                    label: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(t['icon'] as IconData, size: 16, color: isSelected ? Colors.white : _typeKleur(t['tint'] as String, Theme.of(context).brightness)),
                      const SizedBox(width: 6),
                      Text(_labelFor(context, t['key'] as String)),
                    ]),
                    selected: isSelected,
                    selectedColor: _typeKleur(t['tint'] as String, Theme.of(context).brightness),
                    onSelected: (val) => setModalState(() => selectedType = val ? t['value'] as String : null),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              // Start date
              TextField(
                controller: startController,
                decoration: InputDecoration(
                  labelText: AppLocalizations.of(context).startdatum,
                  border: const OutlineInputBorder(),
                  hintText: AppLocalizations.of(context).yyyyMmDd,
                ),
              ),
              const SizedBox(height: 12),

              // Active toggle
              SwitchListTile(
                title: Text(AppLocalizations.of(context).nogBezig),
                value: isActive,
                onChanged: (val) => setModalState(() => isActive = val),
                activeThumbColor: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),

              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: selectedType == null ? null : () async {
                    await db.insertEpisode({
                      'start_date': startController.text,
                      'end_date': isActive ? null : DateTime.now().toIso8601String().split('T')[0],
                      'episode_type': selectedType,
                      'severity': 3,
                    });
                    if (!ctx.mounted) return;
                    Navigator.pop(ctx);
                    _loadData();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                  ),
                  child: Text(AppLocalizations.of(context).toevoegen, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
        ),
      ),
    );
  }

  Future<void> _endEpisode(int id) async {
    final now = DateTime.now();
    final dateStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    await db.endEpisode(id, dateStr);
    _loadData();
  }

  String get _todayDate {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  String _formatDate(String? dateStr) {
    if (dateStr == null) return '...';
    try {
      final d = DateTime.parse(dateStr);
      return '${d.day}-${d.month}-${d.year}';
    } catch (e) {
      return dateStr;
    }
  }

  String _labelFor(BuildContext context, String key) {
    final l10n = AppLocalizations.of(context);
    switch (key) {
      case 'hypomanie': return l10n.hypomanie;
      case 'manie': return l10n.manie;
      case 'depressie': return l10n.depressie;
      case 'gemengd': return l10n.gemengd;
      case 'stabielEuthym': return l10n.stabielEuthym;
      default: return key;
    }
  }

  Map<String, dynamic>? _getTypeInfo(String type) {
    for (final t in _types) {
      if (t['value'] == type) return t;
    }
    return null;
  }

  String _durationText(BuildContext context, String start, String? end) {
    final l10n = AppLocalizations.of(context);
    try {
      final s = DateTime.parse(start);
      final e = end != null ? DateTime.parse(end) : DateTime.now();
      final days = e.difference(s).inDays;
      if (days == 0) return l10n.eenDag;
      if (days < 7) return l10n.dagen(days);
      final weeks = days ~/ 7;
      final remainder = days % 7;
      if (remainder == 0) return l10n.weken(weeks);
      return l10n.wekenDagen(remainder, weeks);
    } catch (e) {
      return '?';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(title: Text(AppLocalizations.of(context).episodes, style: TextStyle(color: Theme.of(context).colorScheme.onSurface))),
        body: Center(child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary)),
      );
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        title: Text(AppLocalizations.of(context).episodes, style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
        leading: IconButton(icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface), onPressed: () => Navigator.pop(context)),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showAddEpisode,
        backgroundColor: Theme.of(context).colorScheme.primary,
        child: Icon(Icons.add, color: Theme.of(context).colorScheme.onPrimary),
      ),
      body: _episodes.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.timeline, size: 64, color: Theme.of(context).colorScheme.outline),
                  const SizedBox(height: 16),
                  Text(AppLocalizations.of(context).nogGeenEpisodes, style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 16)),
                  const SizedBox(height: 8),
                  Text(AppLocalizations.of(context).tikJeEersteEpisode, style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 14)),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _episodes.length,
              itemBuilder: (context, i) {
                final ep = _episodes[i];
                final type = ep['episode_type'] as String;
                final typeInfo = _getTypeInfo(type);
                final isActive = ep['end_date'] == null;
                final color = _kleurVan(typeInfo, context);

                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: isActive ? 0.2 : 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(typeInfo?['icon'] as IconData?, color: color, size: 24),
                    ),
                    title: Row(
                      children: [
                        Text(typeInfo?['label'] as String? ?? type, style: TextStyle(fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface)),
                        if (isActive) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                            child: Text(AppLocalizations.of(context).actiefLabel, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ],
                    ),
                    subtitle: Text(
                      '${_formatDate(ep['start_date'] as String)} — ${isActive ? "loopt nog" : _formatDate(ep['end_date'] as String)}\n${_durationText(context, ep['start_date'] as String, ep['end_date'] as String?)}',
                      style: TextStyle(color: Theme.of(context).textTheme.bodyMedium?.color, fontSize: 13),
                    ),
                    isThreeLine: true,
                    trailing: isActive
                        ? IconButton(
                            icon: const Icon(Icons.stop_circle_outlined, color: Colors.red),
                            tooltip: AppLocalizations.of(context).episodeBeeindigen,
                            onPressed: () => _endEpisode(ep['id'] as int),
                          )
                        : null,
                    onLongPress: () async {
                      final confirm = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: Text(AppLocalizations.of(context).verwijderen2),
                          content: Text(AppLocalizations.of(context).dezeEpisodeDefinitiefVerwijderen),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(AppLocalizations.of(context).annuleren)),
                            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(AppLocalizations.of(context).verwijderen, style: const TextStyle(color: Colors.red))),
                          ],
                        ),
                      );
                      if (confirm == true) {
                        await db.deleteEpisode(ep['id'] as int);
                        _loadData();
                      }
                    },
                  ),
                );
              },
            ),
    );
  }
}

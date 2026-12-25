import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import '../theme/app_theme.dart';
import '../services/rapport_generator.dart';
import '../services/rapport_pdf.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import '../generated/l10n/app_localizations.dart';
import '../service_locator.dart';

String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class RapportScreen extends StatefulWidget {
  const RapportScreen({super.key});

  @override
  State<RapportScreen> createState() => _RapportScreenState();
}

class _RapportScreenState extends State<RapportScreen> {
  bool _isGenerating = false;
  bool _isSharing = false;
  String? _reportText;
  int _selectedDays = 30;

  // Voorproefje van de gekozen periode: hoe vol is hij? Zichtbaar vóór het
  // genereren, zodat het scherm ook zonder rapport iets vertelt.
  int _previewStemmingDagen = 0;
  int _previewDagboek = 0;
  int _previewMedicatie = 0;
  bool _previewLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadPreview();
  }

  Future<void> _loadPreview() async {
    try {
      final now = DateTime.now();
      final end = DateTime(now.year, now.month, now.day);
      final start = end.subtract(Duration(days: _selectedDays - 1));
      final mood = await db.getMoodAssessmentRange(_iso(start), _iso(end));
      final dagen = <String>{};
      for (final r in mood) {
        final d = r['date']?.toString() ?? '';
        if (d.isNotEmpty) dagen.add(d);
      }
      final dagboek = await db.getDagboekRange(_iso(start), _iso(end));
      final medicatie = await db.getMedicationConfigs();
      if (!mounted) return;
      setState(() {
        _previewStemmingDagen = dagen.length;
        _previewDagboek = dagboek.length;
        _previewMedicatie = medicatie.length;
        _previewLoaded = true;
      });
    } catch (_) {
      // Het voorproefje is sier — een fout mag het scherm niet blokkeren.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        elevation: 0,
        title: Text(AppLocalizations.of(context).rapport, style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
        leading: IconButton(icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface), onPressed: () => Navigator.pop(context)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Info
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(Icons.description_outlined, color: Theme.of(context).colorScheme.primary, size: 32),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      AppLocalizations.of(context).genereerRapportDesc,
                      style: TextStyle(color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Period selector
            Text(AppLocalizations.of(context).periode, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [7, 14, 30, 90, 365].map((days) {
                final isSelected = _selectedDays == days;
                final l10n = AppLocalizations.of(context);
                final label = days == 365 ? l10n.periodeJaar : days == 90 ? l10n.periode3Maanden : days == 30 ? l10n.periode30Dagen : days == 14 ? l10n.periode2Weken : l10n.periode1Week;
                return ChoiceChip(
                  label: Text(label),
                  selected: isSelected,
                  selectedColor: Theme.of(context).colorScheme.primary,
                  onSelected: (val) {
                    setState(() => _selectedDays = days);
                    _loadPreview();
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            // Generate button
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton.icon(
                onPressed: _isGenerating ? null : _generateAndShare,
                icon: _isGenerating
                    ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Theme.of(context).colorScheme.surface, strokeWidth: 2))
                    : const Icon(Icons.picture_as_pdf, size: 22),
                label: Text(
                  _isGenerating ? AppLocalizations.of(context).genereren : AppLocalizations.of(context).genereerDeelRapport,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Theme.of(context).colorScheme.onPrimary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Voorproefje van de gekozen periode — vult het scherm ook vóór
            // het genereren en vertelt meteen hoe vol de periode is.
            if (_previewLoaded) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(16),
                  border: AppTheme.cardBorder(context),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppLocalizations.of(context).rapportPreviewTitel,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryText(context),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _previewRij(
                      AppLocalizations.of(context).rapportPreviewStemmingDagen,
                      '$_previewStemmingDagen / $_selectedDays',
                    ),
                    const SizedBox(height: 8),
                    _previewRij(
                      AppLocalizations.of(context).rapportPreviewDagboek,
                      '$_previewDagboek',
                    ),
                    const SizedBox(height: 8),
                    _previewRij(
                      AppLocalizations.of(context).rapportPreviewMedicatie,
                      '$_previewMedicatie',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],

            // Preview (if generated)
            if (_reportText != null) ...[
              const SizedBox(height: 24),
              // Deel-knop: tekst (WhatsApp/e-mail) of echte PDF (behandelaar).
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton.icon(
                  onPressed: _isSharing ? null : _kiesDeelvorm,
                  icon: _isSharing
                      ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Theme.of(context).colorScheme.surface, strokeWidth: 2))
                      : const Icon(Icons.share, size: 22),
                  label: Text(
                    AppLocalizations.of(context).delen,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.success,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // Kopieer-knop: plak het rapport direct in een chat/AI-app
              SizedBox(
                width: double.infinity,
                height: 54,
                child: OutlinedButton.icon(
                  onPressed: _kopieerRapport,
                  icon: const Icon(Icons.copy, size: 22),
                  label: Text(
                    AppLocalizations.of(context).kopieerRapport,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                    foregroundColor: Theme.of(context).colorScheme.onSurface,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              // CSV-export: compact tabellair voor Excel/Obsidian
              SizedBox(
                width: double.infinity,
                height: 54,
                child: OutlinedButton.icon(
                  onPressed: _isSharing ? null : _exporterenAlsCsv,
                  icon: const Icon(Icons.table_chart, size: 22),
                  label: Text(
                    AppLocalizations.of(context).exporteerAlsCsv,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                    foregroundColor: Theme.of(context).colorScheme.onSurface,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Container(width: 4, height: 24, decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary, borderRadius: BorderRadius.circular(2))),
                  const SizedBox(width: 12),
                  Text(AppLocalizations.of(context).voorbeeld, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Theme.of(context).textTheme.bodyMedium?.color ?? AppTheme.textCharcoal)),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade200),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SelectableText(
                    _reportText!,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12, height: 1.4),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  Widget _previewRij(String label, String waarde) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: AppTheme.secondaryText(context),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Text(
          waarde,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: AppTheme.primaryText(context),
          ),
        ),
      ],
    );
  }

  Future<void> _generateAndShare() async {
    setState(() => _isGenerating = true);

    try {
      final report = await RapportGenerator.instance.generateLCMReport(days: _selectedDays, localeCode: Localizations.localeOf(context).languageCode);
      if (!mounted) return;
      setState(() {
        _reportText = report;
        _isGenerating = false;
      });
      // Scroll naar beneden zodat de preview + Delen-knop zichtbaar zijn.
      await Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 300),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isGenerating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).fout(e)), backgroundColor: Colors.red),
        );
      }
    }
  }

  /// Vraagt Tekst of PDF en deelt daarna (zelfde keuzemenu als Dagboek).
  Future<void> _kiesDeelvorm() async {
    if (_reportText == null || _reportText!.isEmpty) return;
    final keuze = await showMenu<String>(
      context: context,
      position: RelativeRect.fill,
      items: [
        PopupMenuItem(
          value: 'tekst',
          child: Text(AppLocalizations.of(context).alsTekstDelen),
        ),
        PopupMenuItem(
          value: 'pdf',
          child: Text(AppLocalizations.of(context).alsPdfDelen),
        ),
      ],
    );
    if (!mounted) return;
    if (keuze == 'pdf') {
      await _deelPdf();
    } else if (keuze == 'tekst') {
      await _deelRapport();
    }
  }

  /// Deelt het rapport als echte PDF (systeem-deeldialoog), gebouwd uit
  /// hetzelfde markdown via RapportPdf. Emoji/speciale tekens worden
  /// PDF-veilig gemaakt (zie sanitizeVoorPdf).
  Future<void> _deelPdf() async {
    if (_reportText == null || _reportText!.isEmpty) return;
    setState(() => _isSharing = true);
    try {
      final bytes = await bouwRapportPdf(
        titel: AppLocalizations.of(context).ritmeRapportOnderwerp,
        markdown: _reportText!,
      );
      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => bytes,
        name: 'ritme_rapport.pdf',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).fout(e)), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  /// Deelt het gegenereerde rapport als tekst (werkt in WhatsApp, e-mail,
  /// etc.) met het .md-bestand als bijlage-variant.
  Future<void> _deelRapport() async {
    if (_reportText == null || _reportText!.isEmpty) return;
    setState(() => _isSharing = true);
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/ritme_rapport_${DateTime.now().millisecondsSinceEpoch}.md');
      await file.writeAsString(_reportText!);

      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          text: _reportText,
          files: [XFile(file.path)],
          subject: AppLocalizations.of(context).ritmeRapportOnderwerp,
          title: AppLocalizations.of(context).ritmeRapportOnderwerp,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).fout(e)), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _exporterenAlsCsv() async {
    if (_reportText == null || _reportText!.isEmpty) return;
    setState(() => _isSharing = true);
    try {
      final csv = await RapportGenerator.instance.generateCsvReport(days: _selectedDays);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/ritme_export_${DateTime.now().millisecondsSinceEpoch}.csv');
      await file.writeAsString(csv);

      if (!mounted) return;
      await SharePlus.instance.share(
        ShareParams(
          text: csv,
          files: [XFile(file.path)],
          subject: AppLocalizations.of(context).ritmeRapportOnderwerp,
          title: AppLocalizations.of(context).exporteerAlsCsv,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).fout(e)), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _kopieerRapport() async {
    if (_reportText == null || _reportText!.isEmpty) return;
    try {
      await Clipboard.setData(ClipboardData(text: _reportText!));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).samenvattingGekopieerdKlembord)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).konRapportKopieren(e.toString())), backgroundColor: Colors.red),
        );
      }
    }
  }
}

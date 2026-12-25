import 'dart:io';

/// Leest een Dart-bestand inclusief al zijn `part '...';`-bestanden, zodat
/// statische structuurtests de hele library blijven zien na het opsplitsen van
/// grote bestanden.
String leesLibraryBron(String pad) {
  final hoofd = File(pad);
  final inhoud = hoofd.readAsStringSync();
  final dir = hoofd.parent.path;
  final buf = StringBuffer(inhoud);
  for (final match in RegExp(r"^part\s+'([^']+)';", multiLine: true)
      .allMatches(inhoud)) {
    final partPad = '$dir/${match.group(1)!}';
    final partFile = File(partPad);
    if (partFile.existsSync()) {
      buf.writeln('\n// --- part: $partPad ---');
      buf.writeln(partFile.readAsStringSync());
    }
  }
  return buf.toString();
}

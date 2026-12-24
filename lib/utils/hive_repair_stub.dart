/// Web: geen bestandssysteem, altijd null.
Future<int?> boxFileSize(String name, String? dirOverride) async => null;

Future<bool> isUnencryptedHiveBoxFile(
  String name,
  String? dirOverride,
  int expectedKeyCrc,
) async =>
    false;

Future<void> backupBoxFileForMigration(String name, String? dirOverride) async {}

Future<void> restoreBoxFileFromMigrationBackupIfNeeded(
  String name,
  String? dirOverride,
) async {}

Future<void> deleteMigrationBackup(String name, String? dirOverride) async {}

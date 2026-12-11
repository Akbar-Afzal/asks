# ASKS - fix: the database was opened twice at once on a fresh install
# (main screen + background reminder task). Patches 2 files, makes a backup first.
# If any anchor text is not found, NOTHING is changed.

$ErrorActionPreference = 'Stop'

$root     = 'C:\asks\mobile'
$dbHelper = Join-Path $root 'lib\core\database\db_helper.dart'
$bgFile   = Join-Path $root 'lib\features\customers\services\background_reminders.dart'

foreach ($f in @($dbHelper, $bgFile)) {
  if (-not (Test-Path $f)) { throw "File not found: $f" }
}

$utf8 = New-Object System.Text.UTF8Encoding($false)

function Read-Lf([string]$path) {
  $raw = [System.IO.File]::ReadAllText($path, [System.Text.Encoding]::UTF8)
  return [pscustomobject]@{ Crlf = $raw.Contains("`r`n"); Text = $raw.Replace("`r`n", "`n") }
}
function Write-Back([string]$path, [string]$text, [bool]$crlf) {
  if ($crlf) { $text = $text.Replace("`n", "`r`n") }
  [System.IO.File]::WriteAllText($path, $text, $utf8)
}
function Swap([string]$text, [string]$old, [string]$new, [string]$label) {
  $i = $text.IndexOf($old)
  if ($i -lt 0) { throw "Anchor not found ($label). Nothing was changed." }
  if ($text.IndexOf($old, $i + 1) -ge 0) { throw "Anchor found twice ($label). Nothing was changed." }
  return $text.Replace($old, $new)
}
function Lf([string]$s) { return $s.Replace("`r`n", "`n") }

$db = Read-Lf $dbHelper
$bg = Read-Lf $bgFile

if ($db.Text.Contains('_openOnce') -or $bg.Text.Contains('DbHelper.readyKey')) {
  Write-Host 'Already patched. Nothing to do.' -ForegroundColor Yellow
  return
}

# ---------- db_helper.dart ----------
$dbText = $db.Text

$dbText = Swap $dbText "import 'package:sqflite/sqflite.dart';" (Lf @'
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
'@).TrimEnd("`n") 'db import'

$members = Lf @'
static const fileName = 'asks.db';

  /// shared_preferences key: true once the main app has opened (and, on a
  /// fresh install, created) the database. The background reminder task
  /// does nothing until it is true, so two isolates never create the
  /// database at the same time.
  static const readyKey = 'db_ready';

  /// The open that is running right now: every caller waits for this one
  /// open instead of starting its own.
  Future<Database>? _opening;

  Future<Database> _openOnce() async {
    try {
      final db = await _initDatabase();
      _database = db;
      await _markReady(true);
      return db;
    } finally {
      _opening = null;
    }
  }

  static Future<void> _markReady(bool ready) async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(readyKey, ready);
    } catch (_) {
      // No storage: the app still works, the background task just waits.
    }
  }
'@
$dbText = Swap $dbText "static const fileName = 'asks.db';" $members.TrimEnd("`n") 'db members'

$rx = '_database = await _initDatabase\(\);\s*\n\s*return _database!;'
if ([regex]::Matches($dbText, $rx).Count -ne 1) { throw 'Anchor not found (database getter). Nothing was changed.' }
$dbText = [regex]::Replace($dbText, $rx, 'return _opening ??= _openOnce();')

$dbText = Swap $dbText "await deleteDatabase(join(await getDatabasesPath(), 'asks.db'));" (Lf @'
_opening = null;
    await _markReady(false);
    await deleteDatabase(join(await getDatabasesPath(), 'asks.db'));
'@).TrimEnd("`n") 'deleteAll'

# ---------- background_reminders.dart ----------
$bgText = $bg.Text

$bgText = Swap $bgText "import 'package:workmanager/workmanager.dart';" (Lf @'
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
'@).TrimEnd("`n") 'bg import 1'

$bgText = Swap $bgText "import 'package:asks/core/notifications/notification_service.dart';" (Lf @'
import 'package:asks/core/database/db_helper.dart';
import 'package:asks/core/notifications/notification_service.dart';
'@).TrimEnd("`n") 'bg import 2'

$bgText = Swap $bgText 'await ReminderService().runAutoReminders();' (Lf @'
final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      // Fresh install: wait until the app itself has created the database.
      if (prefs.getBool(DbHelper.readyKey) != true) return true;
      await ReminderService().runAutoReminders();
'@).TrimEnd("`n") 'bg callback'

$bgText = Swap $bgText 'frequency: const Duration(hours: 1),' (Lf @'
frequency: const Duration(hours: 1),
        // First run after 15 minutes: the app finishes starting first.
        initialDelay: const Duration(minutes: 15),
'@).TrimEnd("`n") 'bg schedule'

# ---------- all anchors found: backup, then write ----------
$stamp  = Get-Date -Format 'yyyyMMdd_HHmmss'
$backup = "C:\asks\backup_before_fix\$stamp"
New-Item -ItemType Directory -Path $backup -Force | Out-Null
Copy-Item $dbHelper (Join-Path $backup 'db_helper.dart')
Copy-Item $bgFile   (Join-Path $backup 'background_reminders.dart')

Write-Back $dbHelper $dbText $db.Crlf
Write-Back $bgFile   $bgText $bg.Crlf

Write-Host ''
Write-Host 'DONE. 2 files patched:' -ForegroundColor Green
Write-Host "  $dbHelper"
Write-Host "  $bgFile"
Write-Host "Backup of the originals: $backup"
Write-Host ''

try {
  Push-Location $root
  Write-Host 'Running flutter analyze on the 2 files...' -ForegroundColor Cyan
  flutter analyze lib/core/database/db_helper.dart lib/features/customers/services/background_reminders.dart
} catch {
  Write-Host 'flutter analyze could not run (skipped).' -ForegroundColor Yellow
} finally {
  Pop-Location
}

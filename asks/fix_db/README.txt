ASKS - database fresh-install fix

apply_fix.ps1 patches 2 files in C:\asks\mobile:
  lib\core\database\db_helper.dart
  lib\features\customers\services\background_reminders.dart
A backup of both originals goes to C:\asks\backup_before_fix\<date_time>.
If any expected text is not found, nothing is changed.

To undo: copy the 2 files from the backup folder back to their places.

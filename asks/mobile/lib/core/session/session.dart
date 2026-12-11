// ASKS — Who is logged in (paper Step 12). Set by the Login screen,
// cleared by Logout. Screens read it to show only what the person may
// open; services read it to put the right person in the Audit Log.

import '../../features/auth/models/user_model.dart';

class Session {
  static UserModel? current;

  /// False when nobody is logged in.
  static bool can(String permission) => current?.can(permission) ?? false;

  static bool get isOwner => current?.isOwner ?? false;

  static String? get userId => current?.userId;
}

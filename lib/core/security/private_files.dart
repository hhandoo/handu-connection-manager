import 'dart:io';

/// Makes the app's files readable by the user alone on Linux and macOS,
/// where new files otherwise get the umask's permissions (usually readable by
/// everyone on the machine). Windows and Android keep the app's folders
/// private already, so nothing is done there.
///
/// dart:io cannot change permissions, so this runs `chmod`. It is best
/// effort: a failure leaves the permissions as they were.
class PrivateFiles {
  const PrivateFiles._();

  static bool get applies => Platform.isLinux || Platform.isMacOS;

  /// Folders become 0700 and files 0600 (0700 if they were executable).
  /// With [recursive], everything inside folders too; symbolic links inside
  /// are not followed.
  static Future<void> restrict(List<String> paths, {bool recursive = false}) async {
    if (!applies || paths.isEmpty) return;
    try {
      await Process.run('chmod', [if (recursive) '-R', 'u+rwX,go-rwx', '--', ...paths]);
    } on Object {
      // Best effort; see the class comment.
    }
  }

  /// Restricts a file the user saved through the system's save dialog, which
  /// writes it with the umask's permissions. [path] is what the dialog
  /// returned: on Android a name to show rather than a path, left alone.
  static Future<void> restrictSaved(String? path) async {
    if (path != null && File(path).isAbsolute) await restrict([path]);
  }
}

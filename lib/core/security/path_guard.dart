import 'package:path/path.dart' as p;

import '../errors/app_exception.dart';

/// Protection against path traversal when names come from elsewhere: a file
/// listing sent by a server, an archive, an import.
///
/// A malicious or broken server can list an entry called `..`, `../x` or an
/// absolute path. Joining such a name to a local folder during a recursive
/// download would write outside the folder the user chose (the scp flaw
/// CVE-2019-6111). Names from outside are therefore joined with [child].
abstract final class PathGuard {
  static const _windowsDevices = {
    'CON', 'PRN', 'AUX', 'NUL', //
    'COM1', 'COM2', 'COM3', 'COM4', 'COM5', 'COM6', 'COM7', 'COM8', 'COM9',
    'LPT1', 'LPT2', 'LPT3', 'LPT4', 'LPT5', 'LPT6', 'LPT7', 'LPT8', 'LPT9',
  };

  /// Why [name] cannot be used as the name of one entry inside a folder on
  /// a file system following [context], or `null` when it can.
  static String? entryNameError(String name, {p.Context? context}) {
    final ctx = context ?? p.context;
    if (name.isEmpty || name == '.' || name == '..') return 'it is not a file name';
    if (name.contains('\u0000')) return 'it contains a NUL character';
    if (name.contains('/')) return 'it contains "/"';
    if (ctx.style == p.Style.windows) {
      if (name.contains(r'\')) return r'it contains "\"';
      // A colon would create an NTFS alternate data stream or name a drive.
      if (name.contains(':')) return 'Windows does not allow ":" in file names';
      if (RegExp(r'[<>"|?*\x00-\x1f]').hasMatch(name)) return 'Windows does not allow it as a file name';
      final stem = name.split('.').first.trimRight().toUpperCase();
      if (_windowsDevices.contains(stem)) return 'it is a reserved device name on Windows';
    }
    return null;
  }

  /// Joins [name], received from outside, to [dir]. Throws a validation
  /// [AppException] when the result would not be a direct child of [dir].
  static String child(String dir, String name, {p.Context? context}) {
    final ctx = context ?? p.context;
    final error = entryNameError(name, context: ctx);
    final shown = name.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '?');
    if (error != null) {
      throw AppException(
        FailureKind.validation,
        'Refused the file name "$shown": $error.',
        hint: 'Names received from a server are never allowed to place files outside the chosen folder.',
      );
    }
    final joined = ctx.join(dir, name);
    if (!ctx.equals(ctx.dirname(joined), ctx.normalize(dir)) && !isWithin(dir, joined, context: ctx)) {
      throw AppException(FailureKind.validation, 'Refused the file name "$shown": it leaves the folder.');
    }
    return joined;
  }

  /// Whether [path] is [root] or inside it, after normalising both.
  static bool isWithin(String root, String path, {p.Context? context}) {
    final ctx = context ?? p.context;
    final r = ctx.normalize(ctx.absolute(root));
    final c = ctx.normalize(ctx.absolute(path));
    return ctx.equals(r, c) || ctx.isWithin(r, c);
  }
}

import 'package:path/path.dart' as p;

import '../../core/errors/app_exception.dart';
import '../../core/security/path_guard.dart';
import '../../core/utilities/batches.dart';
import '../../core/utilities/format.dart';
import '../../domain/entities/entities.dart';
import 'file_source.dart';

/// Where the items of a transfer into one folder are written.
class TransferTargets {
  const TransferTargets(this.targets, {this.skipped = 0, this.refused = const []});

  /// Each item, with the name it is written under.
  final List<(FileEntry, String)> targets;

  /// Items left out because the name is taken and the choice is to skip.
  final int skipped;

  /// Items left out because their names cannot be used there, with why.
  final List<AppException> refused;

  /// What to tell the user about [refused], or null when nothing was.
  AppException? get refusal {
    if (refused.length <= 1) return refused.firstOrNull;
    return AppException(
      FailureKind.validation,
      'Not transferred: ${refused.length} names from the server cannot be used on this computer.',
      hint: refused.take(5).map((e) => e.message).join('\n'),
    );
  }
}

/// Chooses the name each of [entries] is written under in [dir] on [dest],
/// following [policy] when a name is taken there. Returns null when
/// [confirmReplace] is asked and declines.
///
/// With [namesFromServer], each name is first checked as a file name for
/// [dest]: a server can send any name, and on Windows a name such as
/// `\\host\share\x` replaces the folder when joined to it. Even asking
/// whether that path exists sends the user's sign-in to the host, so names
/// are checked before anything in [dest] is looked at.
Future<TransferTargets?> chooseTransferTargets(
  List<FileEntry> entries,
  FileSource dest,
  String dir, {
  required TransferConflictPolicy policy,
  required bool namesFromServer,
  required Future<bool> Function(List<FileEntry> clashes) confirmReplace,
}) async {
  final ctx = dest.pathContext;
  final refused = <AppException>[];
  final usable = <FileEntry>[];
  for (final e in entries) {
    final error = _refusal(ctx, dir, e.name, fromServer: namesFromServer);
    error == null ? usable.add(e) : refused.add(error);
  }
  // One round trip each, so asked together: a large selection does not
  // wait for hundreds of them in turn before anything starts.
  final exists = await inBatches(usable, (e) => dest.exists(ctx.join(dir, e.name)));
  final clashes = {
    for (var i = 0; i < usable.length; i++)
      if (exists[i]) usable[i],
  };
  final all = [for (final e in usable) (e, e.name)];
  if (clashes.isEmpty) return TransferTargets(all, refused: refused);
  switch (policy) {
    case TransferConflictPolicy.overwrite:
      return TransferTargets(all, refused: refused);
    case TransferConflictPolicy.skip:
      return TransferTargets(
        [
          for (final e in usable)
            if (!clashes.contains(e)) (e, e.name),
        ],
        skipped: clashes.length,
        refused: refused,
      );
    case TransferConflictPolicy.rename:
      final out = <(FileEntry, String)>[];
      for (final e in usable) {
        out.add((e, clashes.contains(e) ? await _freeName(dest, dir, e.name) : e.name));
      }
      return TransferTargets(out, refused: refused);
    case TransferConflictPolicy.ask:
      return await confirmReplace(clashes.toList()) ? TransferTargets(all, refused: refused) : null;
  }
}

/// Why [name] cannot be written in [dir], or null when it can.
AppException? _refusal(p.Context ctx, String dir, String name, {required bool fromServer}) {
  if (fromServer) {
    try {
      PathGuard.child(dir, name, context: ctx);
    } on AppException catch (e) {
      return e;
    }
  }
  if (_staysIn(ctx, dir, ctx.join(dir, name))) return null;
  return AppException(FailureKind.validation, 'Refused the file name "${printable(name)}": it leaves the folder.');
}

/// Whether [path], a name joined to [dir], still starts where [dir] does:
/// a name that is a path of its own replaces the folder when joined.
bool _staysIn(p.Context ctx, String dir, String path) =>
    ctx.rootPrefix(path) == ctx.rootPrefix(dir) && (PathGuard.isNetworkPath(dir) || !PathGuard.isNetworkPath(path));

/// `report.pdf` → `report (1).pdf`, the first name not yet taken. [name]
/// has been checked, and the numbered names start the same way.
Future<String> _freeName(FileSource dest, String dir, String name) async {
  final ctx = dest.pathContext;
  final ext = name.startsWith('.') ? '' : ctx.extension(name);
  final stem = ext.isEmpty ? name : name.substring(0, name.length - ext.length);
  for (var i = 1; i < 1000; i++) {
    final candidate = '$stem ($i)$ext';
    if (!await dest.exists(ctx.join(dir, candidate))) return candidate;
  }
  return '$stem (${DateTime.now().millisecondsSinceEpoch})$ext';
}

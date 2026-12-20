import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/security/path_guard.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/sftp/file_source.dart';
import 'package:handu_link/features/sftp/transfer_targets.dart';
import 'package:path/path.dart' as p;

/// A folder on Windows that records every path it is asked about.
class _Folder implements FileSource {
  _Folder(this.existing);

  final Set<String> existing;
  final asked = <String>[];

  @override
  p.Context get pathContext => p.windows;

  @override
  Future<bool> exists(String path) async {
    asked.add(path);
    return existing.contains(path);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

FileEntry _remote(String name) => FileEntry(name: name, path: '/srv/$name', isDirectory: false);

void main() {
  const downloads = r'C:\Users\me\Downloads';
  final evil = _remote(r'\\evil.example\share\x.pdf');
  final report = _remote('report.pdf');

  test('a server name that is a network path is refused before anything on this computer is looked at', () async {
    for (final policy in TransferConflictPolicy.values) {
      final folder = _Folder({'$downloads\\report.pdf'});
      final plan = await chooseTransferTargets(
        [evil, _remote('aux.c'), _remote('a:b'), report],
        folder,
        downloads,
        policy: policy,
        namesFromServer: true,
        confirmReplace: (_) async => true,
      );
      expect(folder.asked.where(PathGuard.isNetworkPath), isEmpty, reason: policy.name);
      expect(folder.asked, everyElement(startsWith('$downloads\\')), reason: policy.name);
      expect(plan!.refused, hasLength(3), reason: policy.name);
      expect(plan.refused.first.message, contains('evil.example'));
      // report.pdf is skipped under "skip", as it is taken.
      expect(plan.targets.map((t) => t.$1), everyElement(same(report)), reason: policy.name);
    }
  });

  test('the names are joined to the folder only after they are checked', () async {
    final folder = _Folder({'$downloads\\report.pdf'});
    final plan = await chooseTransferTargets(
      [evil, report],
      folder,
      downloads,
      policy: TransferConflictPolicy.rename,
      namesFromServer: true,
      confirmReplace: (_) async => true,
    );
    expect(plan!.targets, [(report, 'report (1).pdf')]);
    expect(folder.asked, ['$downloads\\report.pdf', '$downloads\\report (1).pdf']);
  });

  test('several refused names are reported together', () async {
    final plan = await chooseTransferTargets(
      [evil, _remote('con.txt')],
      _Folder({}),
      downloads,
      policy: TransferConflictPolicy.ask,
      namesFromServer: true,
      confirmReplace: (_) async => true,
    );
    expect(plan!.targets, isEmpty);
    expect(plan.refusal!.message, 'Not transferred: 2 names from the server cannot be used on this computer.');
    expect(plan.refusal!.hint, contains('con.txt'));
  });

  test('a name of this computer that would leave the folder is refused too', () async {
    // Uploads take names from this computer, which cannot hold such a name;
    // the folder is still never left.
    final folder = _Folder({});
    final plan = await chooseTransferTargets(
      [evil],
      folder,
      downloads,
      policy: TransferConflictPolicy.rename,
      namesFromServer: false,
      confirmReplace: (_) async => true,
    );
    expect(plan!.targets, isEmpty);
    expect(plan.refused, hasLength(1));
    expect(folder.asked, isEmpty);
  });

  test('a folder that is itself on a network share is checked as usual', () async {
    const share = r'\\nas\share';
    final folder = _Folder({'$share\\x.pdf'});
    final plan = await chooseTransferTargets(
      [_remote('x.pdf')],
      folder,
      share,
      policy: TransferConflictPolicy.rename,
      namesFromServer: true,
      confirmReplace: (_) async => true,
    );
    expect(plan!.refused, isEmpty);
    expect(plan.targets.single.$2, 'x (1).pdf');
    expect(folder.asked, ['$share\\x.pdf', '$share\\x (1).pdf']);
  });

  test('the conflict choices are kept', () async {
    final taken = {'$downloads\\report.pdf'};
    final other = _remote('other.txt');
    Future<TransferTargets?> plan(TransferConflictPolicy policy, {bool confirm = true}) => chooseTransferTargets(
      [report, other],
      _Folder(taken),
      downloads,
      policy: policy,
      namesFromServer: true,
      confirmReplace: (clashes) async {
        expect(clashes, [report]);
        return confirm;
      },
    );

    expect((await plan(TransferConflictPolicy.overwrite))!.targets, [(report, 'report.pdf'), (other, 'other.txt')]);
    final skip = (await plan(TransferConflictPolicy.skip))!;
    expect(skip.targets, [(other, 'other.txt')]);
    expect(skip.skipped, 1);
    expect((await plan(TransferConflictPolicy.ask))!.targets, hasLength(2));
    expect(await plan(TransferConflictPolicy.ask, confirm: false), isNull);
  });
}

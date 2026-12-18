import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/features/sftp/directory_size.dart';
import 'package:path/path.dart' as p;

/// A folder tree in memory. A folder listed in [denied] cannot be read.
class _FakeTree implements SizeWalkSource {
  _FakeTree(this.tree, {this.denied = const {}, this.delay});
  final Map<String, List<SizeWalkEntry>> tree;
  final Set<String> denied;
  final Duration? delay;
  final listed = <String>[];

  @override
  Future<List<SizeWalkEntry>> listForSize(String dir) async {
    listed.add(dir);
    if (delay != null) await Future<void>.delayed(delay!);
    if (denied.contains(dir)) throw const FileSystemException('Permission denied');
    return tree[dir] ?? const [];
  }

  @override
  String join(String dir, String name) => p.posix.join(dir, name);
}

SizeWalkEntry _file(String name, int size) => SizeWalkEntry(name: name, kind: SizeWalkKind.file, size: size);
SizeWalkEntry _dir(String name) => SizeWalkEntry(name: name, kind: SizeWalkKind.directory);
SizeWalkEntry _link(String name) => SizeWalkEntry(name: name, kind: SizeWalkKind.symlink);

void main() {
  test('adds up files in every folder and counts folders below the root', () async {
    final source = _FakeTree({
      '/srv': [_file('a', 100), _dir('logs'), _dir('data')],
      '/srv/logs': [_file('1.log', 1000), _file('2.log', 2000)],
      '/srv/data': [_dir('deep')],
      '/srv/data/deep': [_file('blob', 50)],
    });
    final r = await DirectorySizeCalculator(source: source).run('/srv', name: 'srv');
    expect(r.status, DirectorySizeStatus.complete);
    expect(r.bytes, 3150);
    expect(r.files, 4);
    expect(r.directories, 3);
    expect(r.unreadable, isEmpty);
  });

  test('links are counted but never followed, so a loop cannot recurse', () async {
    final source = _FakeTree({
      '/a': [_file('f', 10), _link('loop'), _dir('b')],
      '/a/b': [_link('back-to-a')],
    });
    final r = await DirectorySizeCalculator(source: source).run('/a', name: 'a');
    expect(r.status, DirectorySizeStatus.complete);
    expect(r.bytes, 10);
    expect(r.symlinks, 2);
    expect(source.listed, ['/a', '/a/b']);
  });

  test('a folder that cannot be read makes the result incomplete, never complete', () async {
    final source = _FakeTree(
      {
        '/home': [_file('x', 5), _dir('secret'), _dir('open')],
        '/home/open': [_file('y', 7)],
      },
      denied: {'/home/secret'},
    );
    final r = await DirectorySizeCalculator(source: source).run('/home', name: 'home');
    expect(r.status, DirectorySizeStatus.incomplete);
    expect(r.unreadable, ['/home/secret']);
    expect(r.bytes, 12);
  });

  test('a root that cannot be read fails with the reason', () async {
    final source = _FakeTree(const {}, denied: {'/root'});
    final r = await DirectorySizeCalculator(source: source).run('/root', name: 'root');
    expect(r.status, DirectorySizeStatus.failed);
    expect(r.error, isNotNull);
  });

  test('cancelling stops the walk and keeps the partial figure as cancelled', () async {
    // A wide, slow tree: 50 folders of one file each.
    final tree = <String, List<SizeWalkEntry>>{
      '/w': [for (var i = 0; i < 50; i++) _dir('d$i')],
      for (var i = 0; i < 50; i++) '/w/d$i': [_file('f', 1)],
    };
    final source = _FakeTree(tree, delay: const Duration(milliseconds: 5));
    final cancel = SizeCancellation();
    final progress = <DirectorySizeResult>[];
    final future = DirectorySizeCalculator(source: source, progressInterval: Duration.zero).run(
      '/w',
      name: 'w',
      cancellation: cancel,
      onProgress: (r) {
        progress.add(r);
        if (r.files >= 8) cancel.cancel();
      },
    );
    final r = await future;
    expect(r.status, DirectorySizeStatus.cancelled);
    expect(r.files, lessThan(50));
    expect(source.listed.length, lessThan(51));
    expect(progress, isNotEmpty);
    expect(progress.every((p) => p.status == DirectorySizeStatus.running), isTrue);
  });

  test('depth beyond the cap is skipped and reported, not walked', () async {
    final tree = <String, List<SizeWalkEntry>>{};
    var path = '/d';
    for (var i = 0; i < 10; i++) {
      tree[path] = [_dir('n')];
      path = '$path/n';
    }
    final r = await DirectorySizeCalculator(source: _FakeTree(tree), maxDepth: 3).run('/d', name: 'd');
    expect(r.status, DirectorySizeStatus.incomplete);
    expect(r.directories, 3);
  });

  test('a local folder with a symlink loop is measured once', () async {
    final dir = await Directory.systemTemp.createTemp('dirsize');
    addTearDown(() => dir.delete(recursive: true));
    await File(p.join(dir.path, 'a.bin')).writeAsBytes(List.filled(1234, 0));
    await Directory(p.join(dir.path, 'sub')).create();
    await File(p.join(dir.path, 'sub', 'b.bin')).writeAsBytes(List.filled(766, 0));
    if (!Platform.isWindows) await Link(p.join(dir.path, 'sub', 'up')).create(dir.path);

    final r = await DirectorySizeCalculator(source: const LocalSizeWalkSource()).run(dir.path, name: 'tmp');
    expect(r.status, DirectorySizeStatus.complete);
    expect(r.bytes, 2000);
    expect(r.files, 2);
    expect(r.directories, 1);
    if (!Platform.isWindows) expect(r.symlinks, 1);
  });

  group('cache', () {
    DirectorySizeResult result(String path, DirectorySizeStatus status) => DirectorySizeResult(
      path: path,
      name: p.basename(path),
      status: status,
      bytes: 1,
      files: 1,
      directories: 0,
      symlinks: 0,
      unreadable: const [],
      elapsed: Duration.zero,
      startedAt: DateTime(2026),
    );

    test('keeps finished results per source and marks them as cached', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final cache = container.read(directorySizeCacheProvider.notifier);
      cache.store('sftp:a', result('/x', DirectorySizeStatus.complete));
      expect(cache.lookup('sftp:a', '/x')!.cached, isTrue);
      expect(cache.lookup('sftp:b', '/x'), isNull, reason: 'another server');
      cache.forget('sftp:a', '/x');
      expect(cache.lookup('sftp:a', '/x'), isNull);
    });

    test('does not keep a cancelled or failed result', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final cache = container.read(directorySizeCacheProvider.notifier);
      cache.store('local', result('/c', DirectorySizeStatus.cancelled));
      cache.store('local', result('/f', DirectorySizeStatus.failed));
      expect(container.read(directorySizeCacheProvider), isEmpty);
    });
  });
}

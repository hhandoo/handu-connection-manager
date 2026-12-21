import 'dart:io';

import 'package:handu_link/features/updates/update_model.dart';
import 'package:handu_link/features/updates/update_service.dart';

/// A release source with no releases, which opens no connection.
class NoReleases implements ReleaseSource {
  const NoReleases();
  @override
  Future<List<ReleaseInfo>> recent({int count = 10}) async => const [];
  @override
  Future<ReleaseInfo?> latest() async => null;
  @override
  Future<void> download(Uri url, File file, {required int limit, void Function(int received)? onProgress}) =>
      throw UnsupportedError('no downloads in tests');
  @override
  Future<String> text(Uri url) => throw UnsupportedError('no downloads in tests');
}

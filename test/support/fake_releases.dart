import 'dart:io';

import 'package:handu_connection_manager/features/updates/update_model.dart';
import 'package:handu_connection_manager/features/updates/update_service.dart';

/// A release source with no releases, which opens no connection.
class NoReleases implements ReleaseSource {
  const NoReleases();
  @override
  Future<ReleaseInfo?> latest() async => null;
  @override
  Future<void> download(Uri url, File file, {void Function(int received)? onProgress}) =>
      throw UnsupportedError('no downloads in tests');
  @override
  Future<String> text(Uri url) => throw UnsupportedError('no downloads in tests');
}

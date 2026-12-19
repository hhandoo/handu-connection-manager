import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

import '../../core/platform/android_bridge.dart';
import '../../core/platform/platform_info.dart';

/// Opens the system file dialog, passes the chosen path to [read] and returns
/// its result, or null when the user cancels.
///
/// Android hands over a copy in the app's cache. That copy may be a private
/// key, so it is deleted as soon as [read] completes. Do not keep the path.
Future<T?> withPickedFile<T>({
  required String title,
  String? initialDirectory,
  List<String>? extensions,
  required FutureOr<T> Function(String path) read,
}) async {
  final picked = await FilePicker.pickFiles(
    dialogTitle: title,
    initialDirectory: PlatformInfo.isAndroid ? null : initialDirectory,
    type: extensions == null ? FileType.any : FileType.custom,
    allowedExtensions: extensions,
  );
  try {
    final path = picked.firstOrNull?.path;
    return path == null ? null : await read(path);
  } finally {
    if (PlatformInfo.isAndroid) await FilePicker.clearTemporaryFiles();
  }
}

/// Opens the system folder dialog. Returns the chosen folder, or null when
/// the user cancels or the platform has no folder dialog.
Future<String?> pickFolder({required String title, String? initialDirectory}) async {
  if (PlatformInfo.isAndroid) return null;
  final uri = await FilePicker.pickDirectory(dialogTitle: title, initialDirectory: initialDirectory);
  if (uri == null) return null;
  return uri.isScheme('file') ? uri.toFilePath() : null;
}

/// Asks where to save [content]. Returns the place to show the user, or null
/// when they cancel.
Future<String?> saveTextAs({required String fileName, required String content, String? title}) async {
  final uri = await FilePicker.saveFile(fileName: fileName, bytes: utf8.encode(content), dialogTitle: title);
  if (uri == null) return null;
  // Android returns a content:// address, which says nothing to a person.
  return uri.isScheme('file') ? uri.toFilePath() : fileName;
}

/// Lets [write] create a file called [fileName] where the user chooses.
/// Returns the place to show the user, or null when they cancel.
Future<String?> saveFileAs({
  required String fileName,
  required String directoryTitle,
  required Future<void> Function(String path) write,
}) async {
  if (!PlatformInfo.isAndroid) {
    final uri = await FilePicker.pickDirectory(dialogTitle: directoryTitle);
    if (uri == null) return null;
    final path = p.join(uri.toFilePath(), fileName);
    await write(path);
    return path;
  }
  final dir = await Directory.systemTemp.createTemp('save');
  try {
    final path = p.join(dir.path, fileName);
    await write(path);
    return await AndroidBridge.saveToPhone(path) ? fileName : null;
  } finally {
    await dir.delete(recursive: true);
  }
}

/// Android: copies files the user picks into [directory] and returns how many.
/// A name that is taken gets a number, so nothing is overwritten.
Future<int> copyPickedFilesTo(String directory) async {
  final picked = await FilePicker.pickFiles(dialogTitle: 'Add files');
  var copied = 0;
  try {
    for (final file in picked) {
      final path = file.path;
      if (path == null) continue;
      final name = p.basename(file.name);
      var target = p.join(directory, name);
      for (var i = 2; await FileSystemEntity.type(target) != FileSystemEntityType.notFound; i++) {
        target = p.join(directory, '${p.basenameWithoutExtension(name)} ($i)${p.extension(name)}');
      }
      await File(path).copy(target);
      copied++;
    }
  } finally {
    if (PlatformInfo.isAndroid) await FilePicker.clearTemporaryFiles();
  }
  return copied;
}

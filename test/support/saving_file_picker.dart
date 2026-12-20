import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// The system's file dialogs: a save dialog answered with a file in [folder],
/// written there as the dialog would, with the umask's permissions; and an
/// open dialog answered with [picks].
class SavingFilePicker extends FilePickerPlatform {
  SavingFilePicker(this.folder);

  final String folder;

  /// The files saved so far.
  final saved = <String>[];

  /// The files the next open dialog chooses.
  List<String> picks = const [];

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => [for (final path in picks) _LocalFile(path)];

  /// Answers the app's save dialogs until the test ends.
  static SavingFilePicker install(WidgetTester tester) {
    final dir = Directory.systemTemp.createTempSync('hcm-saved');
    final previous = FilePickerPlatform.instance;
    final picker = SavingFilePicker(dir.path);
    FilePickerPlatform.instance = picker;
    addTearDown(() {
      FilePickerPlatform.instance = previous;
      dir.deleteSync(recursive: true);
    });
    return picker;
  }

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    final path = p.join(folder, fileName);
    File(path).writeAsBytesSync(bytes);
    saved.add(path);
    return Uri.file(path);
  }

  /// The permission bits of the only file saved, once the app has had time
  /// to change them.
  Future<int> modeOfSaved(WidgetTester tester) async {
    expect(saved, hasLength(1));
    final file = File(saved.single);
    for (var i = 0; i < 50 && (file.statSync().mode & 0x1ff) != 0x180; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      // With time passing: dart:io starts a process from a timer.
      await tester.pump(const Duration(milliseconds: 20));
    }
    return file.statSync().mode & 0x1ff;
  }
}

/// A chosen file on this computer.
final class _LocalFile extends PlatformFile {
  _LocalFile(this.path);

  @override
  final String path;

  @override
  String get name => p.basename(path);

  @override
  Uri get uri => Uri.file(path);

  @override
  Never get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => File(path).lengthSync();

  @override
  Future<int?> length() => File(path).length();

  @override
  Future<Uint8List> readAsBytes() => File(path).readAsBytes();

  @override
  Stream<Uint8List> readAsByteStream() => File(path).openRead().map(Uint8List.fromList);
}

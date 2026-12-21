import 'dart:io';

import 'package:path/path.dart' as p;

import 'capabilities.dart';

/// Programs installed by the user that the app can run, each as a separate
/// process: the app links none of them.
enum ExternalTool {
  aws('aws', 'AWS CLI'),
  doctl('doctl', 'DigitalOcean CLI'),
  az('az', 'Azure CLI'),
  ansiblePlaybook('ansible-playbook', 'Ansible');

  const ExternalTool(this.program, this.label);

  /// The program's file name without an extension; also the key of its
  /// path override in `AppSettings.toolPaths`.
  final String program;
  final String label;

  /// Environment variables that switch off the tool's usage reporting,
  /// prompts and pagers, so a run sends nothing extra and never waits for
  /// input the app does not give.
  Map<String, String> get quietEnvironment => switch (this) {
    // A pager would wait for a key press that never comes.
    ExternalTool.aws => const {'AWS_PAGER': '', 'AWS_CLI_AUTO_PROMPT': 'off'},
    ExternalTool.az => const {
      'AZURE_CORE_COLLECT_TELEMETRY': 'false',
      'AZURE_CORE_SURVEY_MESSAGE': 'false',
      'AZURE_CORE_NO_COLOR': 'true',
      'AZURE_CORE_ONLY_SHOW_ERRORS': 'true',
    },
    ExternalTool.doctl => const {},
    ExternalTool.ansiblePlaybook => const {'ANSIBLE_NOCOLOR': '1', 'ANSIBLE_RETRY_FILES_ENABLED': '0'},
  };

  static ExternalTool? byProgram(String program) {
    for (final t in values) {
      if (t.program == program) return t;
    }
    return null;
  }
}

/// Where a program was found.
enum ToolSource {
  /// The full path saved in Settings → Integrations.
  override,

  /// A directory on `PATH`.
  path,

  /// A usual install directory that is often missing from the `PATH` of an
  /// app started from the desktop (`/opt/homebrew/bin`, `~/.local/bin`...).
  extraDirectory,
}

/// The answer to "where is this program?".
class ToolLookup {
  const ToolLookup.found(String this.path, this.source) : problem = null;
  const ToolLookup.missing([this.problem]) : path = null, source = null;

  /// The full path, or null when the program was not found.
  final String? path;
  final ToolSource? source;

  /// Why a saved path cannot be used; null when there is no saved path or
  /// it is fine. A bad saved path is reported, never silently replaced by
  /// another copy of the program.
  final String? problem;

  bool get found => path != null;
}

/// Finds installed programs and builds the environment they run in.
///
/// Only file names are looked at: nothing is run and nothing is read from
/// the programs' own configuration folders.
class ExternalToolLocator {
  ExternalToolLocator({
    HostOs? os,
    Map<String, String>? environment,
    this.overrides = const {},
    bool Function(String path)? fileExists,
  }) : os = os ?? HostOs.current,
       _env = environment ?? Platform.environment,
       _exists = fileExists ?? ((path) => File(path).existsSync());

  final HostOs os;
  final Map<String, String> _env;

  /// Saved full paths by program name (`AppSettings.toolPaths`).
  final Map<String, String> overrides;
  final bool Function(String path) _exists;
  final _found = <String, String?>{};

  bool get _windows => os == HostOs.windows;
  p.Context get _ctx => _windows ? p.windows : p.posix;

  /// The `PATH` directories, in order.
  List<String> get pathDirectories {
    final path = _env['PATH'] ?? _env['Path'] ?? '';
    return [
      for (final dir in path.split(_windows ? ';' : ':'))
        if (dir.trim().isNotEmpty) dir.trim(),
    ];
  }

  /// Usual install directories searched after `PATH` on macOS and Linux.
  /// An app started from the Dock or a desktop launcher often gets a short
  /// `PATH` without them.
  List<String> get extraDirectories {
    if (os != HostOs.macos && os != HostOs.linux) return const [];
    final home = _env['HOME'];
    return [
      if (os == HostOs.macos) '/opt/homebrew/bin',
      '/usr/local/bin',
      if (os == HostOs.macos) '/opt/local/bin',
      if (home != null && home.isNotEmpty) p.posix.join(home, '.local', 'bin'),
      if (os == HostOs.linux) '/snap/bin',
    ];
  }

  /// The PATHEXT extensions, lower case, with their dots.
  List<String> get _pathExt => [
    for (final e in (_env['PATHEXT'] ?? '.EXE;.CMD;.BAT;.COM').toLowerCase().split(';'))
      if (e.trim().isNotEmpty) e.trim(),
  ];

  /// The names [program] may have on disk. On Windows only the PATHEXT
  /// extensions, as cmd and `where.exe` search: a file without one next to
  /// the real program (the Azure CLI installs a bash script `az` beside
  /// `az.cmd`) is not a program Windows can start. The bare name is tried
  /// only when it already ends in one of them.
  List<String> _extensionsFor(String program) {
    if (!_windows) return const [''];
    final pathExt = _pathExt;
    return [if (pathExt.contains(p.windows.extension(program).toLowerCase())) '', ...pathExt];
  }

  /// The full path of [program] on `PATH` or in [extraDirectories], or
  /// null. Results are cached.
  String? findExecutable(String program) => _search(program)?.$1;

  (String, ToolSource)? _search(String program) {
    String? inDirs(List<String> dirs) {
      for (final dir in dirs) {
        for (final ext in _extensionsFor(program)) {
          final candidate = _ctx.join(dir, '$program$ext');
          if (_exists(candidate)) return candidate;
        }
      }
      return null;
    }

    final onPath = _found.putIfAbsent('path:$program', () => inDirs(pathDirectories));
    if (onPath != null) return (onPath, ToolSource.path);
    final pathDirs = pathDirectories.toSet();
    final extra = _found.putIfAbsent(
      'extra:$program',
      () => inDirs([
        for (final d in extraDirectories)
          if (!pathDirs.contains(d)) d,
      ]),
    );
    return extra == null ? null : (extra, ToolSource.extraDirectory);
  }

  /// Where [tool] is: the saved path when there is one, otherwise a search.
  ToolLookup locate(ExternalTool tool) {
    final saved = overrides[tool.program]?.trim();
    if (saved != null && saved.isNotEmpty) {
      if (validateOverride(saved) case final problem?) return ToolLookup.missing(problem);
      return _exists(saved)
          ? ToolLookup.found(saved, ToolSource.override)
          : ToolLookup.missing('The saved path $saved does not exist.');
    }
    final hit = _search(tool.program);
    return hit == null ? const ToolLookup.missing() : ToolLookup.found(hit.$1, hit.$2);
  }

  /// What is wrong with a path typed into Settings → Integrations, or null.
  String? validateOverride(String path) {
    final value = path.trim();
    if (value.isEmpty) return null;
    if (value.contains('\n') || value.contains('\r') || value.contains('\x00')) {
      return 'The path cannot contain line breaks.';
    }
    if (!isFullPath(value, os)) return 'Enter the full path, starting from the root of the drive.';
    if (os == HostOs.windows && hasAmbiguousWindowsName(value)) {
      return 'The file name cannot end with a dot or a space, or contain ":" after the drive letter.';
    }
    return null;
  }

  /// Whether Windows would start a different file than [path] seems to name:
  /// it drops dots and spaces at the end of a name (`az.cmd.` runs
  /// `az.cmd`), and `name:stream` names an alternate data stream.
  static bool hasAmbiguousWindowsName(String path) {
    final name = p.windows.basename(path);
    final afterDrive = RegExp(r'^[A-Za-z]:').hasMatch(path) ? path.substring(2) : path;
    return name.endsWith('.') || name.endsWith(' ') || afterDrive.contains(':');
  }

  /// Whether [path] names one file wherever the app runs: from `/` on macOS,
  /// Linux and Android; with a drive letter or a UNC share on Windows
  /// (`\tools\aws.exe` would depend on the current drive).
  static bool isFullPath(String path, HostOs os) =>
      os == HostOs.windows ? RegExp(r'^([A-Za-z]:[\\/]|\\\\[^\\])').hasMatch(path) : p.posix.isAbsolute(path);

  /// The environment a tool runs in: this app's environment without what an
  /// AppImage adds ([cleanEnvironment]), with [extraDirectories] added to
  /// `PATH` (a CLI may start other programs from there) and the tool's
  /// [ExternalTool.quietEnvironment] set.
  Map<String, String> environmentFor(ExternalTool tool) {
    final env = cleanEnvironment(_env);
    final key = env.containsKey('PATH') || !_windows ? 'PATH' : 'Path';
    final current = env[key] ?? '';
    final parts = current.split(_windows ? ';' : ':').where((e) => e.isNotEmpty).toList();
    for (final dir in extraDirectories) {
      if (!parts.contains(dir)) parts.add(dir);
    }
    if (parts.isNotEmpty) env[key] = parts.join(_windows ? ';' : ':');
    return {...env, 'DO_NOT_TRACK': '1', ...tool.quietEnvironment};
  }

  /// Variables an AppImage sets for itself, which would make another
  /// program load the AppImage's libraries or think it is the AppImage.
  static const appImageVariables = ['APPDIR', 'APPIMAGE', 'ARGV0', 'OWD'];

  /// [environment] without the AppImage's own variables, and with every
  /// path inside the AppImage's mount removed from path lists such as
  /// `LD_LIBRARY_PATH` (a variable left empty is removed). Outside an
  /// AppImage (no `APPDIR`), only the named variables are removed.
  static Map<String, String> cleanEnvironment(Map<String, String> environment) {
    final env = Map<String, String>.of(environment);
    final appDir = env['APPDIR'];
    for (final name in appImageVariables) {
      env.remove(name);
    }
    if (appDir == null || appDir.trim().length < 2) return env;
    final root = appDir.endsWith('/') ? appDir.substring(0, appDir.length - 1) : appDir;
    bool inside(String entry) => entry == root || entry.startsWith('$root/');
    for (final name in env.keys.toList()) {
      final value = env[name]!;
      if (!value.contains(root)) continue;
      final kept = value.split(':').where((e) => e.isNotEmpty && !inside(e)).toList();
      if (kept.isEmpty) {
        env.remove(name);
      } else {
        env[name] = kept.join(':');
      }
    }
    return env;
  }
}

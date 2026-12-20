import '../../core/utilities/format.dart';
import '../entities/server_metrics.dart';

/// The read-only shell scripts that read a Linux server's state, and the
/// parsers for what they print.
///
/// One script runs per poll, so a poll costs one round trip. Each part of
/// the output follows a marker line carrying a random value chosen for that
/// poll ([isValidNonce]): text on the server, such as a process name, cannot
/// pose as a section because it cannot know that value.
///
/// The scripts use only commands that `CommandPolicy` knows to be
/// read-only (cat, grep, cut, df, stat, uname, getconf, nproc), with no
/// loops or substitutions, so a server set to "Read-only" runs them. They
/// read nothing secret: no command lines, environments or key files; DMI
/// serial numbers are not read. Errors go to /dev/null and a missing part
/// is reported, not fatal.
abstract final class LinuxProbe {
  static const _prefix = '@@hcm-';

  /// A nonce is 8 to 32 lowercase letters and digits, so it needs no quoting.
  static bool isValidNonce(String nonce) => RegExp(r'^[a-z0-9]{8,32}$').hasMatch(nonce);

  static String _marker(String nonce, String name) => "echo '$_prefix$nonce:$name'";

  static void _checkNonce(String nonce) {
    if (!isValidNonce(nonce)) throw ArgumentError.value(nonce, 'nonce', 'must be 8 to 32 of [a-z0-9]');
  }

  // ---------------------------------------------------------------- scripts

  /// What the server is: run once per session.
  static String factsScript(String nonce) {
    _checkNonce(nonce);
    String part(String name, String command) => '${_marker(nonce, name)}\n$command';
    return [
      part('uname', 'uname -s -n -r -m 2>/dev/null'),
      part('os', 'cat /etc/os-release 2>/dev/null || cat /usr/lib/os-release 2>/dev/null'),
      part(
        'cpuinfo',
        "grep -E '^(processor|model name|Hardware|Model|cpu model|machine)[[:space:]]*:' /proc/cpuinfo 2>/dev/null",
      ),
      part('nproc', 'nproc 2>/dev/null'),
      part('pagesize', 'getconf PAGESIZE 2>/dev/null'),
      part('clktck', 'getconf CLK_TCK 2>/dev/null'),
      part(
        'dmi',
        'grep -H . /sys/class/dmi/id/sys_vendor /sys/class/dmi/id/product_name /sys/class/dmi/id/board_vendor '
            '/sys/class/dmi/id/board_name /sys/class/dmi/id/bios_version 2>/dev/null',
      ),
      part('users', 'cut -d: -f1,3 /etc/passwd 2>/dev/null'),
      _marker(nonce, 'end'),
    ].join('\n');
  }

  /// One snapshot of the [sections] asked for. The server's uptime is always
  /// read: rates are measured with it.
  static String snapshotScript(String nonce, Set<ProbeSection> sections) {
    _checkNonce(nonce);
    String part(String name, String command) => '${_marker(nonce, name)}\n$command';
    return [
      part('uptime', 'cat /proc/uptime 2>/dev/null'),
      if (sections.contains(ProbeSection.cpu) || sections.contains(ProbeSection.processes))
        part('stat', "grep '^cpu' /proc/stat 2>/dev/null"),
      if (sections.contains(ProbeSection.memory)) part('meminfo', 'cat /proc/meminfo 2>/dev/null'),
      if (sections.contains(ProbeSection.load)) part('loadavg', 'cat /proc/loadavg 2>/dev/null'),
      if (sections.contains(ProbeSection.network)) ...[
        part('netdev', 'cat /proc/net/dev 2>/dev/null'),
        part('netphys', 'ls -d /sys/class/net/*/device 2>/dev/null'),
      ],
      if (sections.contains(ProbeSection.filesystems)) ...[
        // A hung network filesystem would hang df; five seconds is plenty.
        part('df', 'timeout 5 df -P -k 2>/dev/null'),
        part('dfi', 'timeout 5 df -P -i 2>/dev/null'),
        part('mounts', 'cat /proc/mounts 2>/dev/null'),
      ],
      if (sections.contains(ProbeSection.temperatures)) ...[
        part(
          'hwmon',
          'grep -H . /sys/class/hwmon/hwmon*/name /sys/class/hwmon/hwmon*/temp*_input '
              '/sys/class/hwmon/hwmon*/temp*_label 2>/dev/null',
        ),
        part(
          'thermal',
          'grep -H . /sys/class/thermal/thermal_zone*/type /sys/class/thermal/thermal_zone*/temp 2>/dev/null',
        ),
      ],
      if (sections.contains(ProbeSection.processes)) ...[
        part('procstat', 'cat /proc/[0-9]*/stat 2>/dev/null'),
        part('procuid', "stat -c '%u %n' /proc/[0-9]* 2>/dev/null"),
      ],
      _marker(nonce, 'end'),
    ].join('\n');
  }

  // ---------------------------------------------------------------- output

  /// Splits [output] at this poll's markers. Text before the first marker
  /// is dropped. The key `end` is present only when the output is complete.
  static Map<String, List<String>> sections(String output, String nonce) {
    final start = '$_prefix$nonce:';
    final out = <String, List<String>>{};
    List<String>? current;
    for (var line in output.split('\n')) {
      if (line.endsWith('\r')) line = line.substring(0, line.length - 1);
      if (line.startsWith(start)) {
        current = out[line.substring(start.length)] = <String>[];
      } else {
        current?.add(line);
      }
    }
    return out;
  }

  static HostFacts parseFacts(String output, String nonce) {
    final s = sections(output, nonce);
    final uname = _words(s['uname']?.firstWhere((l) => l.trim().isNotEmpty, orElse: () => '') ?? '');
    final os = parseOsRelease(s['os'] ?? const []);
    final cpu = parseCpuInfo(s['cpuinfo'] ?? const []);
    final dmi = <String, String>{};
    for (final line in s['dmi'] ?? const <String>[]) {
      final m = RegExp(r'^/sys/class/dmi/id/(\w+):(.*)$').firstMatch(line);
      final value = m?.group(2)!.trim() ?? '';
      if (m != null && value.isNotEmpty && !_placeholderDmi.contains(value.toLowerCase())) dmi[m.group(1)!] = value;
    }
    final users = <int, String>{};
    for (final line in s['users'] ?? const <String>[]) {
      final i = line.lastIndexOf(':');
      final uid = i < 1 ? null : int.tryParse(line.substring(i + 1).trim());
      if (uid != null) users.putIfAbsent(uid, () => printable(line.substring(0, i)));
    }
    String word(int i) => uname.length > i ? printable(uname[i]) : '';
    return HostFacts(
      kernelName: word(0),
      hostname: word(1),
      kernelRelease: word(2),
      machine: word(3),
      osName: printable(os['PRETTY_NAME'] ?? [os['NAME'], os['VERSION']].whereType<String>().join(' ')),
      osId: printable(os['ID'] ?? ''),
      osVersion: printable(os['VERSION_ID'] ?? ''),
      cpuModel: printable(cpu.model),
      cpuCount: _firstInt(s['nproc']) ?? cpu.processors,
      pageSize: _firstInt(s['pagesize']) ?? 4096,
      clockTicks: _firstInt(s['clktck']) ?? 100,
      vendor: printable(dmi['sys_vendor'] ?? ''),
      product: printable(dmi['product_name'] ?? ''),
      board: printable([dmi['board_vendor'], dmi['board_name']].whereType<String>().join(' ')),
      biosVersion: printable(dmi['bios_version'] ?? ''),
      users: users,
    );
  }

  /// Text firmware leaves in DMI fields it does not fill.
  static const _placeholderDmi = {
    'to be filled by o.e.m.',
    'default string',
    'system product name',
    'system manufacturer',
    'not specified',
    'none',
  };

  /// Parses a snapshot. [sections] says what was asked for, so that a
  /// missing part can be told apart from one that was not wanted.
  static ProbeSnapshot parseSnapshot(String output, String nonce, Set<ProbeSection> sections, {required DateTime at}) {
    final s = LinuxProbe.sections(output, nonce);
    final problems = <String>[];
    if (!s.containsKey('end')) problems.add('The answer was cut short.');
    T? need<T>(ProbeSection section, String what, T? value) {
      if (sections.contains(section) && value == null) problems.add('$what could not be read.');
      return sections.contains(section) ? value : null;
    }

    final cpu = (sections.contains(ProbeSection.cpu) || sections.contains(ProbeSection.processes))
        ? parseCpu(s['stat'] ?? const [])
        : null;
    if (sections.contains(ProbeSection.cpu) && cpu == null) problems.add('CPU use could not be read.');
    final memory = need(ProbeSection.memory, 'Memory use', parseMeminfo(s['meminfo'] ?? const []));
    final load = need(ProbeSection.load, 'The load average', parseLoadavg(_joined(s['loadavg'])));
    final network = sections.contains(ProbeSection.network) ? parseNetDev(s['netdev'] ?? const []) : <NetCounters>[];
    if (sections.contains(ProbeSection.network) && network.isEmpty) {
      problems.add('Network counters could not be read.');
    }
    final filesystems = sections.contains(ProbeSection.filesystems)
        ? parseFilesystems(df: s['df'] ?? const [], inodes: s['dfi'] ?? const [], mounts: s['mounts'] ?? const [])
        : <FilesystemUsage>[];
    if (sections.contains(ProbeSection.filesystems) && filesystems.isEmpty) {
      problems.add('Filesystems could not be read (df did not answer within 5 seconds, or is missing).');
    }
    final temperatures = sections.contains(ProbeSection.temperatures)
        ? parseTemperatures(hwmon: s['hwmon'] ?? const [], thermal: s['thermal'] ?? const [])
        : <Temperature>[];
    List<ProcessStat>? processes;
    if (sections.contains(ProbeSection.processes)) {
      processes = parseProcesses(s['procstat'] ?? const [], owners: s['procuid'] ?? const []);
      if (processes.isEmpty) problems.add('Processes could not be read.');
    }
    return ProbeSnapshot(
      at: at,
      uptime: parseUptime(_joined(s['uptime'])),
      cpu: cpu,
      memory: memory,
      load: load,
      network: network,
      physicalInterfaces: sections.contains(ProbeSection.network) ? parsePhysicalInterfaces(s['netphys']) : null,
      filesystems: filesystems,
      temperatures: temperatures,
      processes: processes,
      problems: problems,
    );
  }

  // ---------------------------------------------------------------- parsers

  /// /proc/stat lines starting with `cpu`.
  static CpuStat? parseCpu(List<String> lines) {
    CpuTimes? total;
    final cores = <int, CpuTimes>{};
    for (final line in lines) {
      final m = RegExp(r'^cpu(\d*)\s+(.*)$').firstMatch(line.trim());
      if (m == null) continue;
      final v = _words(m.group(2)!).map(int.tryParse).toList();
      if (v.length < 4 || v.take(4).any((x) => x == null)) continue;
      int at(int i) => i < v.length ? (v[i] ?? 0) : 0;
      final times = CpuTimes(
        user: at(0),
        nice: at(1),
        system: at(2),
        idle: at(3),
        iowait: at(4),
        irq: at(5),
        softirq: at(6),
        steal: at(7),
      );
      if (m.group(1)!.isEmpty) {
        total = times;
      } else {
        cores[int.parse(m.group(1)!)] = times;
      }
    }
    if (total == null) return null;
    final order = cores.keys.toList()..sort();
    return CpuStat(total: total, cores: [for (final k in order) cores[k]!]);
  }

  /// /proc/meminfo. Kernels before 3.14 have no MemAvailable; free plus
  /// buffers and page cache stands in for it, as `free` did then.
  static MemoryInfo? parseMeminfo(List<String> lines) {
    final kb = <String, int>{};
    for (final line in lines) {
      final m = RegExp(r'^([A-Za-z0-9_()]+):\s+(\d+)').firstMatch(line);
      if (m != null) kb[m.group(1)!] = int.parse(m.group(2)!);
    }
    final total = kb['MemTotal'];
    if (total == null || total <= 0) return null;
    final available = kb['MemAvailable'] ?? ((kb['MemFree'] ?? 0) + (kb['Buffers'] ?? 0) + (kb['Cached'] ?? 0));
    return MemoryInfo(
      total: total * 1024,
      available: available.clamp(0, total) * 1024,
      swapTotal: (kb['SwapTotal'] ?? 0) * 1024,
      swapFree: (kb['SwapFree'] ?? 0) * 1024,
    );
  }

  /// /proc/loadavg: `0.42 0.36 0.30 2/412 12345`.
  static LoadAverage? parseLoadavg(String text) {
    final w = _words(text);
    if (w.length < 3) return null;
    final v = w.take(3).map(double.tryParse).toList();
    if (v.any((x) => x == null)) return null;
    final tasks = w.length > 3 ? w[3].split('/') : const <String>[];
    return LoadAverage(
      v[0]!,
      v[1]!,
      v[2]!,
      running: tasks.length == 2 ? int.tryParse(tasks[0]) : null,
      tasks: tasks.length == 2 ? int.tryParse(tasks[1]) : null,
    );
  }

  /// /proc/uptime: seconds since boot, then idle seconds.
  static Duration? parseUptime(String text) {
    final w = _words(text);
    final seconds = w.isEmpty ? null : double.tryParse(w.first);
    if (seconds == null || seconds < 0) return null;
    return Duration(microseconds: (seconds * 1e6).round());
  }

  /// /proc/net/dev. The two header lines have no counters and are skipped.
  static List<NetCounters> parseNetDev(List<String> lines) {
    final out = <NetCounters>[];
    for (final line in lines) {
      final colon = line.indexOf(':');
      if (colon < 0) continue;
      final name = line.substring(0, colon).trim();
      final v = _words(line.substring(colon + 1)).map(int.tryParse).toList();
      if (name.isEmpty || name.contains('|') || v.length < 16 || v.any((x) => x == null)) continue;
      out.add(
        NetCounters(
          name: printable(name),
          rxBytes: v[0]!,
          rxPackets: v[1]!,
          rxErrors: v[2]!,
          rxDropped: v[3]!,
          txBytes: v[8]!,
          txPackets: v[9]!,
          txErrors: v[10]!,
          txDropped: v[11]!,
        ),
      );
    }
    return out;
  }

  /// `ls -d /sys/class/net/*/device`: the interfaces backed by a device.
  static Set<String> parsePhysicalInterfaces(List<String>? lines) => {
    for (final line in lines ?? const <String>[])
      if (RegExp(r'^/sys/class/net/([^/]+)/device$').firstMatch(line.trim()) case final m?) printable(m.group(1)!),
  };

  static final _dfLine = RegExp(r'^(\S.*?)\s+(\d+)\s+(-?\d+)\s+(-?\d+)\s+(\d+%|-)\s+(/.*)$');
  static final _dfInodeLine = RegExp(r'^(\S.*?)\s+(\d+|-)\s+(\d+|-)\s+(\d+|-)\s+(\d+%|-)\s+(/.*)$');

  /// `df -P -k` sizes, `df -P -i` inode counts and /proc/mounts types,
  /// joined by mount point. A mount point listed twice (one mounted over
  /// the other) keeps the visible, later one.
  ///
  /// People on the server can choose mount point and device names (with
  /// FUSE, for one), line breaks included. GNU df prints control
  /// characters as `?`; busybox prints them as they are, so a name could
  /// carry a made-up row. /proc/mounts writes every name on one line, so
  /// when it was read, the names it shows with line breaks are put back on
  /// one line before df's answer is split, and only rows for mount points it
  /// lists are kept. Left over: on a busybox system, a FUSE mount made and
  /// removed between df and the read of /proc/mounts, a few milliseconds
  /// later.
  static List<FilesystemUsage> parseFilesystems({
    required List<String> df,
    List<String> inodes = const [],
    List<String> mounts = const [],
  }) {
    // Keyed by mount point as GNU df prints it.
    final types = <String, String>{};
    final broken = <String>{};
    for (final line in mounts) {
      final f = line.split(' ');
      if (f.length < 3) continue;
      final device = unescapeMountField(f[0]), mount = unescapeMountField(f[1]);
      for (final name in [device, mount]) {
        if (name.contains('\n')) broken.add(name);
      }
      types[_asDfPrints(mount)] = f[2];
    }
    List<String> rows(List<String> lines) {
      if (broken.isEmpty) return [for (final line in lines) _asDfPrints(line)];
      var text = lines.join('\n');
      // Longest first, so that a name inside another is not mended first.
      for (final name in broken.toList()..sort((a, b) => b.length.compareTo(a.length))) {
        // [sections] dropped the carriage return before each line break.
        text = text.replaceAll(name.replaceAll('\r\n', '\n'), _asDfPrints(name));
      }
      return [for (final line in text.split('\n')) _asDfPrints(line)];
    }

    bool listed(String mount) => types.isEmpty || types.containsKey(mount);
    final inodeCounts = <String, (int?, int?)>{};
    for (final line in rows(inodes)) {
      final m = _dfInodeLine.firstMatch(line);
      if (m == null || !listed(m.group(6)!)) continue;
      final total = int.tryParse(m.group(2)!), used = int.tryParse(m.group(3)!);
      // Filesystems without inode counts report 0 or "-".
      inodeCounts[m.group(6)!] = total == null || total == 0 ? (null, null) : (total, used);
    }
    final byMount = <String, FilesystemUsage>{};
    for (final line in rows(df)) {
      final m = _dfLine.firstMatch(line);
      if (m == null || !listed(m.group(6)!)) continue;
      final mount = m.group(6)!;
      final counts = inodeCounts[mount];
      byMount.remove(mount);
      byMount[mount] = FilesystemUsage(
        device: printable(m.group(1)!),
        mountPoint: printable(mount),
        type: printable(types[mount] ?? ''),
        sizeBytes: int.parse(m.group(2)!) * 1024,
        usedBytes: int.parse(m.group(3)!).clamp(0, 1 << 62) * 1024,
        availableBytes: int.parse(m.group(4)!).clamp(0, 1 << 62) * 1024,
        inodes: counts?.$1,
        inodesUsed: counts?.$2,
      );
    }
    return byMount.values.toList();
  }

  /// A name as GNU df prints it when its output is not a terminal: control
  /// characters as `?`.
  static String _asDfPrints(String name) => name.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '?');

  /// /proc/mounts writes space, tab, newline and backslash as `\040`,
  /// `\011`, `\012` and `\134`.
  static String unescapeMountField(String s) =>
      s.replaceAllMapped(RegExp(r'\\([0-7]{3})'), (m) => String.fromCharCode(int.parse(m.group(1)!, radix: 8)));

  /// os-release: `KEY=value`, `KEY="value"` or `KEY='value'`; inside double
  /// quotes a backslash escapes `"`, `\`, `$` and `` ` ``.
  static Map<String, String> parseOsRelease(List<String> lines) {
    final out = <String, String>{};
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final eq = line.indexOf('=');
      if (eq < 1) continue;
      final key = line.substring(0, eq);
      if (!RegExp(r'^[A-Z0-9_]+$').hasMatch(key)) continue;
      var value = line.substring(eq + 1);
      if (value.startsWith('"')) {
        final b = StringBuffer();
        for (var i = 1; i < value.length; i++) {
          final c = value[i];
          if (c == r'\' && i + 1 < value.length && r'"\$`'.contains(value[i + 1])) {
            b.write(value[++i]);
          } else if (c == '"') {
            break;
          } else {
            b.write(c);
          }
        }
        value = b.toString();
      } else if (value.startsWith("'")) {
        final end = value.indexOf("'", 1);
        value = end < 0 ? value.substring(1) : value.substring(1, end);
      }
      out[key] = value;
    }
    return out;
  }

  /// Lines of /proc/cpuinfo: the model (x86 `model name`, ARM `Model` or
  /// `Hardware`, MIPS `cpu model`, s390 `machine`) and how many processors.
  static ({String model, int processors}) parseCpuInfo(List<String> lines) {
    final values = <String, String>{};
    var processors = 0;
    for (final line in lines) {
      final colon = line.indexOf(':');
      if (colon < 0) continue;
      final key = line.substring(0, colon).trim();
      final value = line.substring(colon + 1).trim();
      if (key == 'processor') {
        processors++;
      } else if (value.isNotEmpty) {
        values.putIfAbsent(key, () => value);
      }
    }
    final model = values['model name'] ?? values['Model'] ?? values['cpu model'] ?? values['Hardware'] ?? '';
    return (model: model.replaceAll(RegExp(r'\s+'), ' '), processors: processors);
  }

  /// hwmon sensors (`name`, `tempN_input`, `tempN_label`) or, when there
  /// are none, thermal zones (`type`, `temp`). Values are in thousandths of
  /// a degree; readings outside -40 to 150 °C are dropped as faulty.
  static List<Temperature> parseTemperatures({List<String> hwmon = const [], List<String> thermal = const []}) {
    final names = <String, String>{};
    final inputs = <(String, int), double>{};
    final labels = <(String, int), String>{};
    for (final line in hwmon) {
      final m = RegExp(r'^/sys/class/hwmon/(hwmon\d+)/(name|temp(\d+)_(input|label)):(.*)$').firstMatch(line);
      if (m == null) continue;
      final dev = m.group(1)!, value = m.group(5)!.trim();
      if (m.group(2) == 'name') {
        names[dev] = value;
        continue;
      }
      final key = (dev, int.parse(m.group(3)!));
      if (m.group(4) == 'input') {
        final v = int.tryParse(value);
        if (v != null) inputs[key] = v / 1000;
      } else {
        labels[key] = value;
      }
    }
    final out = <Temperature>[];
    final keys = inputs.keys.toList()..sort((a, b) => a.$1 == b.$1 ? a.$2.compareTo(b.$2) : _natural(a.$1, b.$1));
    for (final key in keys) {
      final c = inputs[key]!;
      if (!_plausible(c)) continue;
      final source = printable(names[key.$1] ?? key.$1);
      out.add(Temperature(source: source, label: printable(labels[key] ?? source), celsius: c));
    }
    if (out.isNotEmpty) return out;

    final types = <String, String>{};
    final temps = <String, double>{};
    for (final line in thermal) {
      final m = RegExp(r'^/sys/class/thermal/(thermal_zone\d+)/(type|temp):(.*)$').firstMatch(line);
      if (m == null) continue;
      if (m.group(2) == 'type') {
        types[m.group(1)!] = m.group(3)!.trim();
      } else {
        final v = int.tryParse(m.group(3)!.trim());
        if (v != null) temps[m.group(1)!] = v / 1000;
      }
    }
    final zones = temps.keys.toList()..sort(_natural);
    for (final zone in zones) {
      final c = temps[zone]!;
      if (!_plausible(c)) continue;
      final type = printable(types[zone] ?? zone);
      out.add(Temperature(source: type, label: type, celsius: c));
    }
    return out;
  }

  static bool _plausible(double c) => c > -40 && c < 150;

  /// "hwmon2" before "hwmon10".
  static int _natural(String a, String b) {
    final na = RegExp(r'^(\D*)(\d+)$').firstMatch(a), nb = RegExp(r'^(\D*)(\d+)$').firstMatch(b);
    if (na != null && nb != null && na.group(1) == nb.group(1)) {
      return int.parse(na.group(2)!).compareTo(int.parse(nb.group(2)!));
    }
    return a.compareTo(b);
  }

  static final _procStart = RegExp(r'^\d+ \(');
  static final _procRecord = RegExp(r'^(\d+) \((.*)\) (\S) (.*)$', dotAll: true);
  static final _procOwner = RegExp(r'^(\d+) /proc/(\d+)$');

  /// The fewest numbers after the state in a `/proc/<pid>/stat` line: 36
  /// since Linux 2.2, 49 today. A process name cannot hold that many.
  static const _procNumbers = 36;

  /// `/proc/<pid>/stat` lines, with owners from `stat -c '%u %n' /proc/<pid>`.
  ///
  /// The name is the kernel's short name in parentheses, and any program
  /// can set its own to anything up to 15 bytes: spaces, parentheses and
  /// line breaks included. So the last `) ` ends a name, and a line that
  /// stops before the process's numbers goes on in the next line. A name
  /// with a line break then cannot pass for another process, or push one
  /// out of the list.
  static List<ProcessStat> parseProcesses(List<String> stat, {List<String> owners = const []}) {
    final uids = <int, int>{};
    for (final line in owners) {
      final m = _procOwner.firstMatch(line.trim());
      if (m != null) uids[int.parse(m.group(2)!)] = int.parse(m.group(1)!);
    }
    final out = <ProcessStat>[];
    final seen = <int>{};
    final pending = <String>[];
    for (final line in stat) {
      if (pending.isEmpty && !_procStart.hasMatch(line)) continue;
      pending.add(line);
      final m = _procRecord.firstMatch(pending.join('\n'));
      final rest = m == null ? const <String>[] : _words(m.group(4)!);
      if (m == null || rest.length < _procNumbers) {
        // 15 bytes hold at most 15 line breaks: past that, this is no process.
        if (pending.length > 16) pending.clear();
        continue;
      }
      pending.clear();
      final f = rest.map(int.tryParse).toList();
      int at(int i) => f[i] ?? 0;
      final pid = int.parse(m.group(1)!);
      if (!seen.add(pid)) continue;
      out.add(
        ProcessStat(
          pid: pid,
          ppid: at(0),
          name: printable(m.group(2)!),
          state: m.group(3)!,
          cpuTicks: at(10) + at(11),
          threads: at(16),
          startTicks: at(18),
          virtualBytes: at(19),
          rssPages: at(20),
          uid: uids[pid],
        ),
      );
    }
    return out;
  }

  // ---------------------------------------------------------------- helpers

  static List<String> _words(String s) => s.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

  static String _joined(List<String>? lines) => (lines ?? const []).join('\n');

  static int? _firstInt(List<String>? lines) {
    for (final line in lines ?? const <String>[]) {
      final v = int.tryParse(line.trim());
      if (v != null) return v;
    }
    return null;
  }
}

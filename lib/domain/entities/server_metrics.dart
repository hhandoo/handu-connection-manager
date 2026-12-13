/// What a server reports about itself, as read by a collector.
///
/// Raw values (counters, sizes in bytes) live in [ProbeSnapshot]; rates and
/// percentages need two snapshots and are worked out by `ServerReadings`.
library;

/// What a server is. Read once per session; it changes only on upgrades.
class HostFacts {
  const HostFacts({
    required this.kernelName,
    this.hostname = '',
    this.kernelRelease = '',
    this.machine = '',
    this.osName = '',
    this.osId = '',
    this.osVersion = '',
    this.cpuModel = '',
    this.cpuCount = 0,
    this.pageSize = 4096,
    this.clockTicks = 100,
    this.vendor = '',
    this.product = '',
    this.board = '',
    this.biosVersion = '',
    this.users = const {},
  });

  /// `uname -s`: `Linux`, `FreeBSD`, `Darwin`, … Empty when the server did
  /// not answer like a Unix system.
  final String kernelName;
  final String hostname;
  final String kernelRelease;

  /// `uname -m`: `x86_64`, `aarch64`, …
  final String machine;

  /// From os-release: "Ubuntu 24.04.5 LTS", `ubuntu`, `24.04`.
  final String osName;
  final String osId;
  final String osVersion;
  final String cpuModel;

  /// Processors online.
  final int cpuCount;

  /// Bytes per memory page, for process memory.
  final int pageSize;

  /// Clock ticks per second, for process start times.
  final int clockTicks;

  /// From DMI where the kernel lets ordinary users read it. Serial numbers
  /// and UUIDs are not read.
  final String vendor;
  final String product;
  final String board;
  final String biosVersion;

  /// User names by uid, from /etc/passwd (local accounts only).
  final Map<int, String> users;

  bool get isLinux => kernelName == 'Linux';

  /// "Ubuntu 24.04.5 LTS (Linux 6.8.0, x86_64)".
  String get systemLabel {
    final kernel = [kernelName, kernelRelease].where((s) => s.isNotEmpty).join(' ');
    final detail = [kernel, machine].where((s) => s.isNotEmpty).join(', ');
    if (osName.isEmpty) return detail;
    return detail.isEmpty ? osName : '$osName ($detail)';
  }

  /// "QEMU Standard PC (Q35 + ICH9, 2009)", or empty.
  String get hardwareLabel => [vendor, product].where((s) => s.isNotEmpty).join(' ');
}

/// CPU time counters of one line of /proc/stat, in clock ticks since boot.
class CpuTimes {
  const CpuTimes({
    required this.user,
    required this.nice,
    required this.system,
    required this.idle,
    this.iowait = 0,
    this.irq = 0,
    this.softirq = 0,
    this.steal = 0,
  });

  final int user;
  final int nice;
  final int system;
  final int idle;
  final int iowait;
  final int irq;
  final int softirq;

  /// Time a hypervisor gave to other guests while this one wanted to run.
  final int steal;

  /// Guest time is already counted in [user] and [nice], so it is left out.
  int get total => user + nice + system + idle + iowait + irq + softirq + steal;
  int get idleAll => idle + iowait;
}

/// All processors together, and each one.
class CpuStat {
  const CpuStat({required this.total, this.cores = const []});
  final CpuTimes total;
  final List<CpuTimes> cores;
}

/// From /proc/meminfo, in bytes.
class MemoryInfo {
  const MemoryInfo({required this.total, required this.available, this.swapTotal = 0, this.swapFree = 0});

  final int total;

  /// Memory that can be given to programs without swapping: MemAvailable,
  /// or an estimate on kernels older than 3.14.
  final int available;
  final int swapTotal;
  final int swapFree;

  int get used => (total - available).clamp(0, total);
  int get swapUsed => (swapTotal - swapFree).clamp(0, swapTotal);
  double? get usedPercent => total <= 0 ? null : used * 100 / total;
  double? get swapPercent => swapTotal <= 0 ? null : swapUsed * 100 / swapTotal;
}

/// From /proc/loadavg.
class LoadAverage {
  const LoadAverage(this.one, this.five, this.fifteen, {this.running, this.tasks});
  final double one;
  final double five;
  final double fifteen;

  /// Runnable tasks and all tasks, when the kernel reports them.
  final int? running;
  final int? tasks;
}

/// Counters of one network interface from /proc/net/dev.
class NetCounters {
  const NetCounters({
    required this.name,
    required this.rxBytes,
    required this.txBytes,
    this.rxPackets = 0,
    this.txPackets = 0,
    this.rxErrors = 0,
    this.txErrors = 0,
    this.rxDropped = 0,
    this.txDropped = 0,
  });

  final String name;
  final int rxBytes;
  final int txBytes;
  final int rxPackets;
  final int txPackets;
  final int rxErrors;
  final int txErrors;
  final int rxDropped;
  final int txDropped;

  bool get isLoopback => name == 'lo';
}

/// One mounted filesystem, from df (sizes) and /proc/mounts (its type).
class FilesystemUsage {
  const FilesystemUsage({
    required this.device,
    required this.mountPoint,
    required this.sizeBytes,
    required this.usedBytes,
    required this.availableBytes,
    this.type = '',
    this.inodes,
    this.inodesUsed,
  });

  final String device;
  final String mountPoint;

  /// From /proc/mounts; empty when it was not found there.
  final String type;
  final int sizeBytes;
  final int usedBytes;

  /// What ordinary users can still write; less than size - used when the
  /// filesystem keeps space for root.
  final int availableBytes;

  /// Null when the filesystem does not count inodes (btrfs, many network
  /// filesystems).
  final int? inodes;
  final int? inodesUsed;

  /// Used as df counts it: of the space ordinary users can have.
  double? get usedPercent {
    final usable = usedBytes + availableBytes;
    return usable <= 0 ? null : usedBytes * 100 / usable;
  }

  double? get inodesPercent {
    final total = inodes, used = inodesUsed;
    if (total == null || used == null || total <= 0) return null;
    return used * 100 / total;
  }

  /// Kernel, memory and read-only image filesystems, which are not disks
  /// someone fills up: hidden from disk views unless asked for.
  bool get isPseudo {
    if (_pseudoTypes.contains(type)) return true;
    if (type.isEmpty) return _pseudoDevices.contains(device);
    return false;
  }

  static const _pseudoTypes = {
    'tmpfs', 'devtmpfs', 'ramfs', 'squashfs', 'proc', 'sysfs', 'cgroup', 'cgroup2', 'devpts', 'mqueue', //
    'debugfs', 'tracefs', 'securityfs', 'pstore', 'bpf', 'autofs', 'hugetlbfs', 'fusectl', 'configfs',
    'binfmt_misc', 'nsfs', 'efivarfs', 'rpc_pipefs', 'nfsd', 'selinuxfs', 'fuse.lxcfs', 'fuse.snapfuse',
    'fuse.gvfsd-fuse', 'fuse.portal', 'overlay.tmpfs',
  };
  static const _pseudoDevices = {'tmpfs', 'devtmpfs', 'udev', 'none', 'shm', 'run', 'overlay.tmpfs'};
}

/// One temperature sensor, in degrees Celsius.
class Temperature {
  const Temperature({required this.source, required this.label, required this.celsius});

  /// The driver or zone type: `coretemp`, `k10temp`, `acpitz`, `x86_pkg_temp`.
  final String source;

  /// The sensor's own label (`Package id 0`, `Core 3`), or the source.
  final String label;
  final double celsius;
}

/// One process from `/proc/<pid>/stat`.
class ProcessStat {
  const ProcessStat({
    required this.pid,
    required this.ppid,
    required this.name,
    required this.state,
    required this.cpuTicks,
    required this.startTicks,
    required this.rssPages,
    required this.virtualBytes,
    this.threads = 1,
    this.uid,
  });

  final int pid;
  final int ppid;

  /// The kernel's short name (at most 15 characters), not the command line:
  /// command lines can hold passwords and are not read.
  final String name;

  /// R running, S sleeping, D waiting for I/O, Z zombie, T stopped, I idle.
  final String state;

  /// User plus system CPU time since it started.
  final int cpuTicks;

  /// When it started, in clock ticks after boot.
  final int startTicks;
  final int rssPages;
  final int virtualBytes;
  final int threads;
  final int? uid;

  /// Kernel threads have no memory of their own.
  bool get isKernelThread => virtualBytes == 0 && (ppid == 2 || pid == 2);

  ProcessStat withUid(int? value) => ProcessStat(
    pid: pid,
    ppid: ppid,
    name: name,
    state: state,
    cpuTicks: cpuTicks,
    startTicks: startTicks,
    rssPages: rssPages,
    virtualBytes: virtualBytes,
    threads: threads,
    uid: value,
  );
}

/// Parts of a snapshot a caller can ask for. Each costs a little on the
/// server; [processes] costs most, so it is read only while shown.
enum ProbeSection { cpu, memory, load, network, filesystems, temperatures, processes }

/// Everything one probe read, unprocessed. Missing parts are null or empty
/// and named in [problems].
class ProbeSnapshot {
  const ProbeSnapshot({
    required this.at,
    this.uptime,
    this.cpu,
    this.memory,
    this.load,
    this.network = const [],
    this.physicalInterfaces,
    this.filesystems = const [],
    this.temperatures = const [],
    this.processes,
    this.problems = const [],
  });

  /// When the snapshot arrived, by this computer's clock.
  final DateTime at;

  /// The server's own clock since boot. Rates use it, so a slow network
  /// does not distort them, and a reboot (it goes back) is noticed.
  final Duration? uptime;
  final CpuStat? cpu;
  final MemoryInfo? memory;
  final LoadAverage? load;
  final List<NetCounters> network;

  /// Interfaces backed by a device (a network card, or a virtual machine's
  /// virtio card); null when not read. Bridges, bonds, veth pairs and
  /// tunnels have none.
  final Set<String>? physicalInterfaces;
  final List<FilesystemUsage> filesystems;
  final List<Temperature> temperatures;

  /// Null when processes were not asked for.
  final List<ProcessStat>? processes;

  /// Sections that were asked for and could not be read, for the user.
  final List<String> problems;
}

/// A process with its share of the CPU over the last interval.
class ProcessUsage {
  const ProcessUsage({required this.process, required this.user, required this.memoryBytes, this.cpuPercent});
  final ProcessStat process;

  /// The user name, or the uid when it is not a local account.
  final String user;

  /// Percent of one processor (top's convention: may exceed 100); null for
  /// a process seen for the first time.
  final double? cpuPercent;
  final int memoryBytes;
}

/// Rates of one network interface, in bytes per second.
class NetRate {
  const NetRate({required this.name, required this.rxPerSecond, required this.txPerSecond});
  final String name;
  final double rxPerSecond;
  final double txPerSecond;
}

/// What the user sees: a snapshot with rates and percentages worked out
/// against the one before it.
class ServerReading {
  const ServerReading({
    required this.snapshot,
    this.cpuPercent,
    this.corePercents = const [],
    this.stealPercent,
    this.ioWaitPercent,
    this.rxPerSecond,
    this.txPerSecond,
    this.interfaces = const [],
    this.processes,
    this.restarted = false,
  });

  final ProbeSnapshot snapshot;

  /// Busy share of all processors, 0 to 100; null on the first snapshot.
  final double? cpuPercent;
  final List<double?> corePercents;
  final double? stealPercent;
  final double? ioWaitPercent;

  /// Interfaces that carry traffic once: those backed by a device, or when
  /// none is (a container), all but loopback, bridges, veth pairs and
  /// tunnels.
  final double? rxPerSecond;
  final double? txPerSecond;
  final List<NetRate> interfaces;

  /// Sorted by CPU, then memory. Null when processes were not read.
  final List<ProcessUsage>? processes;

  /// The server's uptime went back: it restarted between the snapshots,
  /// so no rates are given.
  final bool restarted;

  /// This reading without its process lists, for keeping many readings:
  /// a busy server's list runs to megabytes.
  ServerReading withoutProcesses() => processes == null && snapshot.processes == null
      ? this
      : ServerReading(
          snapshot: ProbeSnapshot(
            at: snapshot.at,
            uptime: snapshot.uptime,
            cpu: snapshot.cpu,
            memory: snapshot.memory,
            load: snapshot.load,
            network: snapshot.network,
            physicalInterfaces: snapshot.physicalInterfaces,
            filesystems: snapshot.filesystems,
            temperatures: snapshot.temperatures,
            problems: snapshot.problems,
          ),
          cpuPercent: cpuPercent,
          corePercents: corePercents,
          stealPercent: stealPercent,
          ioWaitPercent: ioWaitPercent,
          rxPerSecond: rxPerSecond,
          txPerSecond: txPerSecond,
          interfaces: interfaces,
          restarted: restarted,
        );

  DateTime get at => snapshot.at;
  MemoryInfo? get memory => snapshot.memory;
  LoadAverage? get load => snapshot.load;
  Duration? get uptime => snapshot.uptime;
  List<FilesystemUsage> get filesystems => snapshot.filesystems;
  List<Temperature> get temperatures => snapshot.temperatures;
}

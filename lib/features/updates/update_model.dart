/// What a GitHub release offers and which of its files fits this install.
/// No I/O.
library;

/// A version as `major.minor.patch`, with an optional pre-release suffix.
class AppVersion implements Comparable<AppVersion> {
  const AppVersion(this.major, this.minor, this.patch, [this.suffix = '']);

  final int major;
  final int minor;
  final int patch;

  /// `beta.1` in `1.0.0-beta.1`; empty for a release.
  final String suffix;

  /// `1.2.3`, `v1.2.3`, `1.2.3-beta.1` or `1.2.3+4` (the build number is
  /// ignored); null for anything else.
  static AppVersion? tryParse(String text) {
    final m = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z.-]+))?(?:\+[0-9A-Za-z.-]+)?$').firstMatch(text.trim());
    if (m == null) return null;
    return AppVersion(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!), m.group(4) ?? '');
  }

  @override
  int compareTo(AppVersion o) {
    for (final (a, b) in [(major, o.major), (minor, o.minor), (patch, o.patch)]) {
      if (a != b) return a.compareTo(b);
    }
    // A release comes after its pre-releases.
    if (suffix == o.suffix) return 0;
    if (suffix.isEmpty) return 1;
    if (o.suffix.isEmpty) return -1;
    return _comparePreReleases(suffix, o.suffix);
  }

  /// The order of Semantic Versioning: the dot-separated parts one by one,
  /// numbers by their value and before words, words in ASCII order, and with
  /// the same first parts, fewer parts first (`beta` < `beta.2` < `beta.10`).
  static int _comparePreReleases(String a, String b) {
    final (x, y) = (a.split('.'), b.split('.'));
    for (var i = 0; i < x.length && i < y.length; i++) {
      final c = _compareParts(x[i], y[i]);
      if (c != 0) return c;
    }
    if (x.length != y.length) return x.length.compareTo(y.length);
    // Equal but for leading zeros, which Semantic Versioning does not allow:
    // still told apart, so that versions equal only when their text is.
    return a.compareTo(b);
  }

  static final _number = RegExp(r'^\d+$');

  static int _compareParts(String a, String b) {
    final (an, bn) = (_number.hasMatch(a), _number.hasMatch(b));
    if (an != bn) return an ? -1 : 1;
    if (!an) return a.compareTo(b);
    // By value, without limits on the size of the number.
    final (x, y) = (a.replaceFirst(RegExp(r'^0+(?=\d)'), ''), b.replaceFirst(RegExp(r'^0+(?=\d)'), ''));
    return x.length != y.length ? x.length.compareTo(y.length) : x.compareTo(y);
  }

  bool operator >(AppVersion o) => compareTo(o) > 0;

  @override
  bool operator ==(Object other) => other is AppVersion && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch, suffix);

  @override
  String toString() => '$major.$minor.$patch${suffix.isEmpty ? '' : '-$suffix'}';
}

class ReleaseAsset {
  const ReleaseAsset({required this.name, required this.url, required this.size});
  final String name;
  final Uri url;
  final int size;
}

/// The latest release, from the GitHub API.
class ReleaseInfo {
  const ReleaseInfo({
    required this.version,
    required this.tag,
    required this.page,
    required this.notes,
    required this.assets,
    this.publishedAt,
  });

  final AppVersion version;
  final String tag;
  final Uri page;
  final String notes;
  final List<ReleaseAsset> assets;
  final DateTime? publishedAt;

  /// Null when the answer is not a published release with a version tag.
  /// Downloads are accepted only from GitHub, over HTTPS.
  static ReleaseInfo? fromJson(Object? json) {
    if (json is! Map<String, Object?>) return null;
    if (json['draft'] == true || json['prerelease'] == true) return null;
    final tag = json['tag_name'];
    final version = tag is String ? AppVersion.tryParse(tag) : null;
    final page = Uri.tryParse('${json['html_url']}');
    if (tag is! String || version == null || page == null || !_fromGitHub(page)) return null;
    return ReleaseInfo(
      version: version,
      tag: tag,
      page: page,
      notes: switch (json['body']) {
        final String b => b,
        _ => '',
      },
      publishedAt: DateTime.tryParse('${json['published_at']}'),
      assets: [
        if (json['assets'] case final List<Object?> list)
          for (final a in list.whereType<Map<String, Object?>>())
            if ((a['name'], Uri.tryParse('${a['browser_download_url']}'), a['size'])
                case (final String name, final Uri url, final int size) when _fromGitHub(url))
              ReleaseAsset(name: name, url: url, size: size),
      ],
    );
  }

  /// The published releases in a list from the API, in its order; drafts,
  /// pre-releases and anything unreadable are left out.
  static List<ReleaseInfo> listFromJson(Object? json) => [
    if (json is List<Object?>)
      for (final r in json)
        if (fromJson(r) case final ReleaseInfo info) info,
  ];

  static bool _fromGitHub(Uri u) => u.scheme == 'https' && (u.host == 'github.com' || u.host.endsWith('.github.com'));

  ReleaseAsset? named(String name) => assets.where((a) => a.name == name).firstOrNull;
}

/// How this copy of the app was installed, which decides the file to
/// download and how it replaces the running version.
enum InstallKind {
  /// Windows installer (`…-windows-x64-setup.exe`), run silently.
  windowsSetup('-windows-x64-setup.exe'),

  /// macOS disk image; the app in it replaces the running app bundle.
  macDmg('-macos.dmg'),

  /// Android package, handed to the system installer.
  androidApk('-android.apk'),

  /// Linux AppImage; the file replaces the running AppImage.
  appImage('.AppImage'),

  /// Debian or Ubuntu package, installed with the administrator's password.
  deb('.deb'),

  /// Fedora package, installed with the administrator's password.
  rpm('.rpm'),

  /// Linux archive; its folder replaces the folder the app runs from.
  tarball('.tar.gz'),

  /// Run from source, or installed some other way: the release page is
  /// opened instead.
  manual('');

  const InstallKind(this.suffix);
  final String suffix;

  bool get canInstall => this != manual;
}

/// The file of [release] for [kind], or null when it has none.
///
/// Its name must carry the release's own version
/// (`handu-link-<version>-…`), so that a release cannot hand out the file of
/// an older version. Linux files must also be built for [arch], the CPU
/// name they carry; with none, no Linux file fits.
ReleaseAsset? assetFor(ReleaseInfo release, InstallKind kind, {String? arch = 'x64'}) {
  if (!kind.canInstall) return null;
  final linux = {InstallKind.appImage, InstallKind.deb, InstallKind.rpm, InstallKind.tarball}.contains(kind);
  if (linux && arch == null) return null;
  final prefix = 'handu-link-${release.version}-';
  return release.assets
      .where((a) => a.name.startsWith(prefix) && a.name.endsWith(kind.suffix))
      .where((a) => !linux || a.name.contains('-linux-$arch'))
      .firstOrNull;
}

/// `SHA256SUMS` as `sha256sum` writes it: file name → lower-case hex digest.
Map<String, String> parseSha256Sums(String text) => {
  for (final line in text.split('\n'))
    if (RegExp(r'^([0-9a-fA-F]{64}) [ *](.+)$').firstMatch(line.trim()) case final m?)
      m.group(2)!.trim(): m.group(1)!.toLowerCase(),
};

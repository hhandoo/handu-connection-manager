import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart' as pc;

import '../../core/platform/external_tool.dart';
import '../../core/security/validators.dart';

/// A cloud whose servers can be listed through its own command-line tool.
///
/// The app never signs in, never reads the tool's configuration folder and
/// stores no cloud keys: it runs the installed, signed-in tool and reads
/// what it prints.
enum CloudProvider {
  aws('aws', 'AWS', ExternalTool.aws, 'Profile', 'EC2 instances'),
  digitalOcean('digitalocean', 'DigitalOcean', ExternalTool.doctl, 'Context', 'Droplets'),
  azure('azure', 'Azure', ExternalTool.az, 'Subscription', 'Virtual machines');

  const CloudProvider(this.id, this.label, this.tool, this.scopeLabel, this.serversLabel);

  /// Stored in `cloud.provider` metadata: never change one.
  final String id;
  final String label;
  final ExternalTool tool;

  /// What the tool calls its sign-in selection (`--profile`, `--context`,
  /// `--subscription`).
  final String scopeLabel;
  final String serversLabel;

  bool get hasRegion => this == aws;

  static CloudProvider? byId(String? id) {
    for (final p in values) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// The command that signs in, for the user to run themselves. The app
  /// never runs it.
  String loginCommand(String scope) => switch (this) {
    aws => scope.isEmpty ? 'aws sso login   (or: aws configure)' : 'aws sso login --profile $scope',
    digitalOcean => scope.isEmpty ? 'doctl auth init' : 'doctl auth init --context $scope',
    azure => 'az login',
  };

  /// What the user may type as the scope; null when fine.
  String? validateScope(String scope) => scope.isEmpty ? null : Validators.cloudProfileName(scope);

  String? validateRegion(String region) => !hasRegion || region.isEmpty ? null : Validators.awsRegion(region);

  List<String> _scopeArgs(String scope, String region) => [
    if (scope.isNotEmpty)
      ...switch (this) {
        aws => ['--profile', scope],
        digitalOcean => ['--context', scope],
        azure => ['--subscription', scope],
      },
    if (hasRegion && region.isNotEmpty) ...['--region', region],
  ];

  /// Arguments that ask who the tool is signed in as. Read-only.
  List<String> identityArguments({String scope = '', String region = ''}) => [
    ...switch (this) {
      aws => ['sts', 'get-caller-identity', '--output', 'json'],
      digitalOcean => ['account', 'get', '--output', 'json'],
      azure => ['account', 'show', '--output', 'json'],
    },
    ..._scopeArgs(scope, region),
  ];

  /// Arguments that list the servers. Read-only: nothing is created or
  /// changed in the cloud.
  List<String> listArguments({String scope = '', String region = ''}) => [
    ...switch (this) {
      aws => ['ec2', 'describe-instances', '--output', 'json'],
      digitalOcean => ['compute', 'droplet', 'list', '--output', 'json'],
      azure => ['vm', 'list', '--show-details', '--output', 'json'],
    },
    ..._scopeArgs(scope, region),
  ];
}

/// Who the tool is signed in as. Shown before anything is listed; never
/// stored or logged (account ids and ARNs included).
class CloudAccount {
  const CloudAccount({required this.provider, required this.rows});
  final CloudProvider provider;

  /// Label → value pairs to show, such as ('Account', '123456789012').
  final List<(String, String)> rows;

  /// The main identity line ("arn:aws:iam::…:user/x", "you@example.com").
  String get identity => rows.isEmpty ? '' : rows.first.$2;
}

/// One server the tool listed, after cleaning. Every text field is
/// printable, bounded and checked; addresses are valid host names or IPs.
class CloudServer {
  const CloudServer({
    required this.provider,
    required this.id,
    required this.name,
    this.region = '',
    this.state = '',
    this.publicIp,
    this.privateIp,
    this.publicDns,
    this.privateDns,
    this.defaultUser,
    this.tags = const [],
    this.shownId,
  });

  final CloudProvider provider;

  /// The provider's id for the server (`i-0abc…`, a droplet number). For
  /// Azure, the resource group and name after a pseudonym of the
  /// subscription ([CloudPseudonym]), so the subscription id itself is
  /// never saved.
  final String id;

  /// The id to show when it differs from [id] (Azure: `resource-group/name`).
  final String? shownId;

  /// The id to show and to write in a connection's description.
  String get displayId => shownId ?? id;
  final String name;
  final String region;

  /// `running`, `stopped`, `active`, `off`, `VM running`…
  final String state;
  final String? publicIp;
  final String? privateIp;
  final String? publicDns;
  final String? privateDns;

  /// A user name the cloud reports for the server (Azure's admin user).
  final String? defaultUser;
  final List<String> tags;

  /// The address to save for [choice], falling back to the others in a
  /// fixed order when that one is missing. Null when there is none.
  String? addressFor(AddressChoice choice) {
    final ordered = switch (choice) {
      AddressChoice.publicIp => [publicIp, publicDns, privateIp, privateDns],
      AddressChoice.publicDns => [publicDns, publicIp, privateDns, privateIp],
      AddressChoice.privateIp => [privateIp, privateDns, publicIp, publicDns],
      AddressChoice.privateDns => [privateDns, privateIp, publicDns, publicIp],
    };
    return ordered.firstWhere((a) => a != null && a.isNotEmpty, orElse: () => null);
  }

  bool get hasAddress => addressFor(AddressChoice.publicIp) != null;
}

/// Which of a server's addresses to save.
enum AddressChoice {
  publicIp('Public IP'),
  publicDns('Public DNS name'),
  privateIp('Private IP'),
  privateDns('Private DNS name');

  const AddressChoice(this.label);
  final String label;
}

/// The result of reading a listing.
class CloudListing {
  const CloudListing(this.servers, {this.skipped = 0, this.truncated = false});
  final List<CloudServer> servers;

  /// Entries that were not servers the app could use (malformed, no id).
  final int skipped;

  /// More than [CloudParsers.maxServers] were listed; the rest were dropped.
  final bool truncated;
}

/// A short, stable stand-in for an account id (an Azure subscription), so
/// servers and listings can be told apart without saving the id itself:
/// the first 12 hex digits of its SHA-256. A subscription id is a random
/// UUID, so the pseudonym does not give it away.
abstract final class CloudPseudonym {
  static String of(String accountId) {
    final digest = pc.SHA256Digest().process(Uint8List.fromList(utf8.encode(accountId.trim().toLowerCase())));
    return 'sub-${[for (final b in digest.take(6)) b.toRadixString(16).padLeft(2, '0')].join()}';
  }
}

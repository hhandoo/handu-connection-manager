import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../features/activity/activity_page.dart';
import '../features/connections/ui/connections_page.dart';
import '../features/credentials/ui/credentials_page.dart';
import '../features/credentials/ui/keys_page.dart';
import '../features/dashboard/dashboard_page.dart';
import '../features/endpoints/ui/endpoints_page.dart';
import '../features/known_hosts/known_hosts_page.dart';
import '../features/port_forwarding/ui/forwarding_page.dart';
import '../features/server_monitoring/ui/monitor_page.dart';
import '../features/settings/ui/settings_page.dart';
import '../features/ansible/ui/ansible_page.dart';
import '../features/sftp/ui/sftp_page.dart';
import '../features/sftp/ui/sftp_servers_page.dart';
import '../features/snippets/snippets_page.dart';
import '../shared/shell/app_shell.dart';

/// Top-level destinations, in sidebar order.
enum AppDestination {
  dashboard('/dashboard', 'Overview', LucideIcons.layoutDashboard),
  terminal('/terminal', 'Terminals', LucideIcons.squareTerminal),
  connections('/connections', 'SSH connections', LucideIcons.server),
  favorites('/connections/favorites', 'Favorites', LucideIcons.star),
  recent('/connections/recent', 'Recent', LucideIcons.history),
  groups('/connections/groups', 'Groups', LucideIcons.folder),
  endpoints('/endpoints', 'Endpoints', LucideIcons.globe),
  credentials('/credentials', 'Credentials', LucideIcons.keyRound),
  keys('/keys', 'SSH keys', LucideIcons.key),
  knownHosts('/known-hosts', 'Known hosts', LucideIcons.fingerprint),
  sftp('/sftp', 'File browser', LucideIcons.hardDrive),
  sftpServers('/sftp/servers', 'SFTP connections', LucideIcons.hardDriveUpload),
  forwarding('/forwarding', 'Port forwarding', LucideIcons.arrowLeftRight),
  snippets('/snippets', 'Snippets', LucideIcons.code),
  ansible('/ansible', 'Ansible', LucideIcons.workflow),
  monitor('/monitor', 'Server monitor', LucideIcons.activity),
  activity('/activity', 'Activity', LucideIcons.scrollText),
  settings('/settings', 'Settings', LucideIcons.settings);

  const AppDestination(this.path, this.label, this.icon);
  final String path;
  final String label;
  final IconData icon;

  static AppDestination fromLocation(String location) {
    AppDestination? best;
    for (final d in values) {
      final matches = location == d.path || location.startsWith('${d.path}/') || location.startsWith('${d.path}?');
      // The longest match wins: /connections/recent over /connections.
      if (matches && (best == null || d.path.length > best.path.length)) best = d;
    }
    return best ?? AppDestination.dashboard;
  }
}

/// The sidebar's sections, in order. Each destination belongs to exactly one
/// section (a test checks this), so a new page only needs adding here.
enum NavSection {
  start(null, [AppDestination.dashboard, AppDestination.terminal]),
  connections('SSH', [
    AppDestination.connections,
    AppDestination.favorites,
    AppDestination.recent,
    AppDestination.groups,
  ]),
  sftp('SFTP', [AppDestination.sftpServers, AppDestination.sftp]),
  network('Network', [AppDestination.forwarding, AppDestination.endpoints]),
  security('Security', [AppDestination.credentials, AppDestination.keys, AppDestination.knownHosts]),
  automation('Automation', [AppDestination.snippets, AppDestination.ansible]),
  infrastructure('Infrastructure', [AppDestination.monitor]),
  operations('Operations', [AppDestination.activity]),
  app(null, [AppDestination.settings]);

  const NavSection(this.label, this.destinations);

  /// The heading shown above the section. A section without one has no
  /// heading and cannot be collapsed.
  final String? label;
  final List<AppDestination> destinations;

  bool get collapsible => label != null;

  static NavSection of(AppDestination d) => values.firstWhere((s) => s.destinations.contains(d));
}

final rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

GoRouter buildRouter({required String initialLocation}) => GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: initialLocation,
  routes: [
    ShellRoute(
      builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
      routes: [
        GoRoute(path: '/', redirect: (_, _) => '/dashboard'),
        _page('/dashboard', (_) => const DashboardPage()),
        // The terminal workspace is kept alive by the shell; this route
        // only selects it.
        _page('/terminal', (_) => const SizedBox.shrink()),
        _page(
          '/connections',
          (s) => ConnectionsPage(filter: ConnectionFilter.all, selectId: s.uri.queryParameters['id']),
        ),
        _page('/connections/favorites', (_) => const ConnectionsPage(filter: ConnectionFilter.favorites)),
        _page('/connections/recent', (_) => const ConnectionsPage(filter: ConnectionFilter.recent)),
        _page(
          '/connections/groups',
          (s) => ConnectionsPage(filter: ConnectionFilter.groups, groupId: s.uri.queryParameters['group']),
        ),
        _page('/endpoints', (_) => const EndpointsPage()),
        _page('/credentials', (_) => const CredentialsPage()),
        _page('/keys', (_) => const KeysPage()),
        _page('/known-hosts', (_) => const KnownHostsPage()),
        _page(
          '/sftp',
          (s) => SftpPage(
            initialServerId: s.uri.queryParameters['server'],
            initialSshProfileId: s.uri.queryParameters['profile'],
          ),
        ),
        _page('/sftp/servers', (s) => const SftpServersPage()),
        _page('/forwarding', (_) => const ForwardingPage()),
        _page('/snippets', (_) => const SnippetsPage()),
        _page('/ansible', (_) => const AnsiblePage()),
        _page(
          '/monitor',
          (s) => MonitorPage(
            server: s.uri.queryParameters['server'],
            compare: switch (s.uri.queryParameters['compare']) {
              final String ids => [
                for (final id in ids.split(','))
                  if (id.isNotEmpty) id,
              ],
              null => null,
            },
          ),
        ),
        _page('/activity', (s) => ActivityPage(connectionId: s.uri.queryParameters['server'])),
        _page('/settings', (s) => SettingsPage(section: s.uri.queryParameters['section'])),
      ],
    ),
  ],
);

GoRoute _page(String path, Widget Function(GoRouterState) build) => GoRoute(
  path: path,
  pageBuilder: (context, state) => NoTransitionPage(key: state.pageKey, child: build(state)),
);

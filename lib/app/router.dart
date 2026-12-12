import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../features/connections/ui/connections_page.dart';
import '../features/credentials/ui/credentials_page.dart';
import '../features/credentials/ui/keys_page.dart';
import '../features/dashboard/dashboard_page.dart';
import '../features/known_hosts/known_hosts_page.dart';
import '../features/port_forwarding/ui/forwarding_page.dart';
import '../features/settings/ui/settings_page.dart';
import '../features/sftp/ui/sftp_page.dart';
import '../features/snippets/snippets_page.dart';
import '../shared/shell/app_shell.dart';

/// Top-level destinations, in sidebar order.
enum AppDestination {
  dashboard('/dashboard', 'Dashboard', LucideIcons.layoutDashboard),
  terminal('/terminal', 'Terminals', LucideIcons.squareTerminal),
  connections('/connections', 'All connections', LucideIcons.server),
  favorites('/connections/favorites', 'Favorites', LucideIcons.star),
  recent('/connections/recent', 'Recent', LucideIcons.history),
  groups('/connections/groups', 'Groups', LucideIcons.folder),
  credentials('/credentials', 'Credentials', LucideIcons.keyRound),
  keys('/keys', 'SSH keys', LucideIcons.key),
  knownHosts('/known-hosts', 'Known hosts', LucideIcons.fingerprint),
  sftp('/sftp', 'SFTP', LucideIcons.hardDrive),
  forwarding('/forwarding', 'Port forwarding', LucideIcons.arrowLeftRight),
  snippets('/snippets', 'Snippets', LucideIcons.code),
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
        _page('/credentials', (_) => const CredentialsPage()),
        _page('/keys', (_) => const KeysPage()),
        _page('/known-hosts', (_) => const KnownHostsPage()),
        _page('/sftp', (s) => SftpPage(initialProfileId: s.uri.queryParameters['profile'])),
        _page('/forwarding', (_) => const ForwardingPage()),
        _page('/snippets', (_) => const SnippetsPage()),
        _page('/settings', (s) => SettingsPage(section: s.uri.queryParameters['section'])),
      ],
    ),
  ],
);

GoRoute _page(String path, Widget Function(GoRouterState) build) => GoRoute(
  path: path,
  pageBuilder: (context, state) => NoTransitionPage(key: state.pageKey, child: build(state)),
);

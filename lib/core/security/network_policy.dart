import 'dart:io';
import 'dart:typed_data';

import '../errors/app_exception.dart';

/// Restricts features that must stay on the user's own machine or network
/// (the local AI connector, local webhooks) to local addresses.
///
/// Local means loopback, private IPv4 ranges (RFC 1918), carrier-grade NAT
/// (100.64.0.0/10, used by Tailscale and similar), link-local addresses and
/// IPv6 unique local addresses (fc00::/7). Public addresses are refused.
///
/// The check runs on the resolved addresses, so a name that resolves to a
/// public address is refused too, and callers connect to the address that
/// was checked rather than resolving the name again (which would allow a DNS
/// answer to change in between).
abstract final class LocalNetworkPolicy {
  /// Whether [address] belongs to this computer or a private network.
  static bool isLocalAddress(InternetAddress address) {
    if (address.type == InternetAddressType.unix) return true;
    final b = address.rawAddress;
    if (address.type == InternetAddressType.IPv4) return _localV4(b);
    if (b.length != 16) return false;
    // IPv4-mapped (::ffff:a.b.c.d): judge the IPv4 address.
    final mapped = b.sublist(0, 10).every((x) => x == 0) && b[10] == 0xff && b[11] == 0xff;
    if (mapped) return _localV4(Uint8List.fromList(b.sublist(12)));
    final loopback = b.sublist(0, 15).every((x) => x == 0) && b[15] == 1;
    final uniqueLocal = (b[0] & 0xfe) == 0xfc; // fc00::/7
    final linkLocal = b[0] == 0xfe && (b[1] & 0xc0) == 0x80; // fe80::/10
    return loopback || uniqueLocal || linkLocal;
  }

  static bool _localV4(Uint8List b) {
    final (a, c) = (b[0], b[1]);
    return a == 127 || // loopback
        a == 10 ||
        (a == 172 && c >= 16 && c <= 31) ||
        (a == 192 && c == 168) ||
        (a == 169 && c == 254) || // link-local
        (a == 100 && c >= 64 && c <= 127); // carrier-grade NAT
  }

  /// Resolves [host] and returns its addresses when every one is local.
  ///
  /// Throws an [AppException] of kind [FailureKind.validation] naming the
  /// first public address, or of kind [FailureKind.network] when the name
  /// cannot be resolved. [lookup] replaces name resolution in tests.
  static Future<List<InternetAddress>> resolveLocal(
    String host, {
    Future<List<InternetAddress>> Function(String host)? lookup,
  }) async {
    final literal = InternetAddress.tryParse(
      host.startsWith('[') && host.endsWith(']') ? host.substring(1, host.length - 1) : host,
    );
    final List<InternetAddress> addresses;
    if (literal != null) {
      addresses = [literal];
    } else {
      try {
        addresses = await (lookup ?? InternetAddress.lookup)(host);
      } on SocketException catch (e) {
        throw AppException(
          FailureKind.network,
          'Could not resolve $host',
          cause: e,
          hint: 'Check the endpoint address.',
        );
      }
    }
    if (addresses.isEmpty) throw AppException(FailureKind.network, 'Could not resolve $host');
    for (final a in addresses) {
      if (!isLocalAddress(a)) {
        throw AppException(
          FailureKind.validation,
          '$host resolves to ${a.address}, which is not on this computer or a private network.',
          hint: 'Only engines on this computer or your own network can be used. Hosted services are not supported.',
        );
      }
    }
    return addresses;
  }
}

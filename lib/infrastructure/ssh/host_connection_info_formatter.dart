import '../../domain/models/host.dart';
import '../../domain/models/vault.dart';
import 'host_auth_resolver.dart';

/// Builds a sanitized suggested filename for an SSH identity.
String suggestedPrivateKeyFileName(SshKeyProfile key) {
  final raw = key.label.trim();
  final safe = raw
      .replaceAll(RegExp(r'[^A-Za-z0-9_.-]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  final base = safe.isEmpty ? 'id_netcatty' : safe;
  final lower = base.toLowerCase();
  if (lower.endsWith('.pem') || lower.endsWith('.key')) {
    return base;
  }
  return '$base.pem';
}

/// Formats structured host connection details for pasting into an AI agent.
///
/// Includes host, route, and authentication metadata without credentials.
String formatHostConnectionInfoForAgent(HostProfile host, VaultData vault) {
  final resolved = resolveHostAuth(
    host,
    identities: vaultIdentitiesOf(vault),
    groupConfigs: vaultGroupConfigsOf(vault),
    keys: vault.keys,
  );
  final effectiveHost = resolved.effectiveHost;
  final lines = <String>[
    'Host: ${host.label}',
    'Protocol: ${effectiveHost.protocol.name.toUpperCase()}',
    'IP: ${effectiveHost.hostname}',
    'Port: ${effectiveHost.port}',
    'Username: ${resolved.username.isEmpty ? '-' : resolved.username}',
  ];

  final hasPassword =
      resolved.allowPasswordAuth && (resolved.password?.isNotEmpty ?? false);
  final matchedKey = resolved.identityFileId == null
      ? null
      : vault.keys.where((k) => k.id == resolved.identityFileId).firstOrNull;
  final rawKeyPaths = effectiveHost.data['identityFilePaths'];
  String? desktopKeyFileName;
  if (rawKeyPaths is List && rawKeyPaths.isNotEmpty) {
    final first = rawKeyPaths.first.toString().trim();
    if (first.isNotEmpty) {
      desktopKeyFileName = first.split(RegExp(r'[/\\]+')).last;
    }
  }
  final keyFileName = matchedKey != null
      ? suggestedPrivateKeyFileName(matchedKey)
      : desktopKeyFileName;

  final authModes = <String>[
    if (resolved.allowKeyAuth && keyFileName != null) 'SSH Key',
    if (hasPassword) 'Password',
  ];
  lines.add(
    'Auth: ${authModes.isEmpty ? effectiveHost.authMethod.name : authModes.join(' + ')}',
  );

  if (resolved.allowKeyAuth && keyFileName != null) {
    lines.add('SSH Key File: $keyFileName');
  }

  final rawChain = effectiveHost.data['hostChain'];
  if (rawChain is List && rawChain.isNotEmpty) {
    final jumpLabels = <String>[];
    for (final jumpId in rawChain.map((e) => e.toString())) {
      final jumpHost = vault.hosts.where((h) => h.id == jumpId).firstOrNull;
      if (jumpHost != null) {
        jumpLabels.add(
          '${jumpHost.username}@${jumpHost.hostname}:${jumpHost.port}',
        );
      }
    }
    if (jumpLabels.isNotEmpty) {
      lines.add('Jump Host: ${jumpLabels.join(' -> ')}');
    }
  }

  final proxy = effectiveHost.proxyConfig ??
      (effectiveHost.proxyProfileId == null
          ? null
          : vault.proxyProfiles
              .where((p) => p.id == effectiveHost.proxyProfileId)
              .firstOrNull
              ?.config);
  if (proxy != null && proxy.host.isNotEmpty) {
    lines.add(
      'Proxy: ${proxy.type.name}://${proxy.host}:${proxy.port}',
    );
  }

  return lines.join('\n');
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../infrastructure/http_client_provider.dart';
import '../infrastructure/update_check_service.dart';

final updateCheckServiceProvider = Provider<UpdateCheckService>((ref) {
  final service = UpdateCheckService(client: ref.watch(httpClientProvider));
  ref.onDispose(service.close);
  return service;
});

final currentAppVersionProvider = FutureProvider<String>((ref) async {
  final info = await PackageInfo.fromPlatform();
  return info.version;
});

final updateReleaseLauncherProvider = Provider<Future<bool> Function(Uri)>(
  (ref) => (uri) => launchUrl(uri, mode: LaunchMode.externalApplication),
);

final appUpdateCheckProvider = Provider<Future<UpdateCheckResult> Function()>(
  (ref) => () async {
    final service = ref.read(updateCheckServiceProvider);
    final version = await ref.read(currentAppVersionProvider.future);
    return service.check(version);
  },
);

bool shouldPromptForUpdate(
  UpdateCheckResult result, {
  required bool autoCheckUpdates,
  required String skippedVersion,
}) {
  if (!autoCheckUpdates || !result.updateAvailable) return false;
  final skipped = skippedVersion.trim();
  if (skipped.isEmpty) return true;
  try {
    return compareReleaseVersions(result.latestVersion, skipped) > 0;
  } on FormatException {
    return result.latestVersion.trim() != skipped;
  }
}

/// Ensures the automatic startup update prompt only runs once per cold launch.
final startupUpdateCheckTriggeredProvider = StateProvider<bool>((ref) => false);

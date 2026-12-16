import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:netcatty_mobile/application/app_update_controller.dart';
import 'package:netcatty_mobile/domain/models/settings.dart';
import 'package:netcatty_mobile/domain/models/vault.dart';
import 'package:netcatty_mobile/infrastructure/storage/vault_repository.dart';
import 'package:netcatty_mobile/infrastructure/update_check_service.dart';
import 'package:netcatty_mobile/presentation/home_shell.dart';
import 'package:netcatty_mobile/presentation/screens/settings_screen.dart';
import 'package:netcatty_mobile/presentation/theme.dart';
import 'package:netcatty_mobile/presentation/widgets/apple_controls.dart';
import 'package:netcatty_mobile/presentation/widgets/prism_bridge.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingLauncher {
  final launched = <Uri>[];

  Future<bool> call(Uri uri) async {
    launched.add(uri);
    return true;
  }
}

Uri _releaseUri(String tag) => UpdateCheckService.latestReleasePage.replace(
      pathSegments: [
        ...UpdateCheckService.latestReleasePage.pathSegments,
        'tag',
        tag,
      ],
    );

Map<String, Object> _release(String tag, {bool prerelease = false}) => {
      'tag_name': tag,
      'html_url': _releaseUri(tag).toString(),
      'prerelease': prerelease,
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const secureStorageChannel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  const packageInfoChannel =
      MethodChannel('dev.fluttercommunity.plus/package_info');

  void installPlatformMocks() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, (_) async => null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(packageInfoChannel, (call) async {
      if (call.method == 'getAll') {
        return <String, dynamic>{
          'appName': 'Netcatty',
          'packageName': 'app.netcatty.mobile',
          'version': '1.6.0',
          'buildNumber': '30',
        };
      }
      return null;
    });
  }

  void clearPlatformMocks() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(secureStorageChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(packageInfoChannel, null);
  }

  test('local update fields serialize cleanly and never pollute vault sync',
      () {
    const defaults = AppSettings();
    expect(defaults.autoCheckUpdates, isFalse);
    expect(defaults.skippedUpdateVersion, '');

    final parsed = AppSettings.fromJson(const {});
    expect(parsed.autoCheckUpdates, isFalse);
    expect(parsed.skippedUpdateVersion, '');

    final updated = defaults.copyWith(
      autoCheckUpdates: true,
      skippedUpdateVersion: '1.6.1',
    );
    final roundTripped = AppSettings.fromJson(updated.toJson());
    expect(roundTripped.autoCheckUpdates, isTrue);
    expect(roundTripped.skippedUpdateVersion, '1.6.1');

    final vaultJson = VaultData.empty().toJson();
    expect(vaultJson.containsKey('autoCheckUpdates'), isFalse);
    expect(vaultJson.containsKey('skippedUpdateVersion'), isFalse);
  });

  testWidgets(
      'SettingsScreen places automatic update switch below update tile and persists it locally',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    installPlatformMocks();
    addTearDown(clearPlatformMocks);
    SharedPreferences.setMockInitialValues({});
    final repository = await VaultRepository.open();

    var checkCount = 0;
    final requestedUrls = <Uri>[];
    final service = UpdateCheckService(
      client: MockClient((request) async {
        checkCount++;
        requestedUrls.add(request.url);
        return http.Response(jsonEncode([_release('v1.6.0')]), 200);
      }),
    );
    addTearDown(service.close);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          vaultRepositoryProvider.overrideWithValue(repository),
          updateCheckServiceProvider.overrideWithValue(service),
          currentAppVersionProvider.overrideWith((_) async => '1.6.0'),
        ],
        child: PrismAppScope(
          liquidGlassMode: 'none',
          child: MaterialApp(
            theme:
                NetcattyTheme.build(Brightness.dark, NetcattyTheme.defaultId),
            home: const SettingsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(checkCount, 0);

    final switchFinder =
        find.byKey(const ValueKey('settings-auto-check-updates'));
    await tester.scrollUntilVisible(switchFinder, 240);
    await tester.pumpAndSettle();

    final updateTile =
        find.byKey(const ValueKey('settings-manual-update-check'));
    expect(updateTile, findsOneWidget);
    expect(switchFinder, findsOneWidget);
    expect(
      tester.getCenter(switchFinder).dy,
      greaterThan(tester.getCenter(updateTile).dy),
    );
    await tester.tap(switchFinder);
    await tester.pumpAndSettle();
    expect((await repository.loadSettings()).autoCheckUpdates, isTrue);
    expect(checkCount, 1);
    expect(requestedUrls, [UpdateCheckService.latestReleaseApi]);
    expect(find.text('已是最新版本'), findsOneWidget);

    await tester.tap(switchFinder);
    await tester.pumpAndSettle();
    expect((await repository.loadSettings()).autoCheckUpdates, isFalse);

    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          vaultRepositoryProvider.overrideWithValue(repository),
          updateCheckServiceProvider.overrideWithValue(service),
          currentAppVersionProvider.overrideWith((_) async => '1.6.0'),
        ],
        child: PrismAppScope(
          liquidGlassMode: 'none',
          child: MaterialApp(
            theme:
                NetcattyTheme.build(Brightness.dark, NetcattyTheme.defaultId),
            home: const SettingsScreen(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(checkCount, 1);
    final manualTile =
        find.byKey(const ValueKey('settings-manual-update-check'));
    await tester.scrollUntilVisible(manualTile, 240);
    await tester.pumpAndSettle();
    await tester.tap(manualTile);
    await tester.pumpAndSettle();
    expect(checkCount, 1);
    expect(find.text('已是最新版本'), findsOneWidget);
  });

  Future<void> pumpColdLaunchHomeShell(
    WidgetTester tester, {
    required VaultRepository repository,
    required UpdateCheckService service,
    required _RecordingLauncher launcher,
    String currentVersion = '1.6.0',
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          vaultRepositoryProvider.overrideWithValue(repository),
          updateCheckServiceProvider.overrideWithValue(service),
          currentAppVersionProvider.overrideWith((_) async => currentVersion),
          updateReleaseLauncherProvider.overrideWithValue(launcher.call),
        ],
        child: PrismAppScope(
          liquidGlassMode: 'none',
          child: MaterialApp(
            theme:
                NetcattyTheme.build(Brightness.dark, NetcattyTheme.defaultId),
            home: const HomeShell(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
      'HomeShell launch prompt supports Skip this version, Remind me later, and Update actions',
      (tester) async {
    tester.view.physicalSize = const Size(420, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    installPlatformMocks();
    addTearDown(clearPlatformMocks);
    SharedPreferences.setMockInitialValues({});
    final repository = await VaultRepository.open();

    var latestTag = 'v1.6.1';
    var requestCount = 0;
    var now = DateTime.utc(2026, 12, 16);
    final service = UpdateCheckService(
      clock: () => now,
      client: MockClient((_) async {
        requestCount++;
        return http.Response(jsonEncode([_release(latestTag)]), 200);
      }),
    );
    addTearDown(service.close);
    final launcher = _RecordingLauncher();

    await pumpColdLaunchHomeShell(
      tester,
      repository: repository,
      service: service,
      launcher: launcher,
    );
    expect(requestCount, 0);
    expect(find.byType(AppleAlertDialog), findsNothing);
    await repository.saveSettings(
      (await repository.loadSettings()).copyWith(autoCheckUpdates: true),
    );

    // 1. Cold launch shows Apple-style dialog with ordered actions.
    await pumpColdLaunchHomeShell(
      tester,
      repository: repository,
      service: service,
      launcher: launcher,
    );
    expect(requestCount, 1);
    expect(find.byType(AppleAlertDialog), findsOneWidget);
    expect(find.text('发现新版本 v1.6.1'), findsOneWidget);

    final updateBtn = find.byKey(const ValueKey('update-dialog-update'));
    final skipBtn = find.byKey(const ValueKey('update-dialog-skip'));
    final laterBtn = find.byKey(const ValueKey('update-dialog-later'));
    expect(
      tester.getCenter(updateBtn).dy,
      lessThan(tester.getCenter(skipBtn).dy),
    );
    expect(
      tester.getCenter(skipBtn).dy,
      lessThan(tester.getCenter(laterBtn).dy),
    );

    // 2. Tap "下次再说" -> dialog closes, does not persist skip, resume does not re-open.
    await tester.tap(laterBtn);
    await tester.pumpAndSettle();
    expect(find.byType(AppleAlertDialog), findsNothing);
    expect((await repository.loadSettings()).skippedUpdateVersion, '');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.byType(AppleAlertDialog), findsNothing);

    // 3. Next cold launch prompts again -> tap "跳过此版本".
    await pumpColdLaunchHomeShell(
      tester,
      repository: repository,
      service: service,
      launcher: launcher,
    );
    expect(requestCount, 1);
    expect(find.byType(AppleAlertDialog), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('update-dialog-skip')));
    await tester.pumpAndSettle();
    expect(find.byType(AppleAlertDialog), findsNothing);
    expect((await repository.loadSettings()).skippedUpdateVersion, '1.6.1');

    // 4. Next cold launch with same latest version stays silent.
    await pumpColdLaunchHomeShell(
      tester,
      repository: repository,
      service: service,
      launcher: launcher,
    );
    expect(requestCount, 1);
    expect(find.byType(AppleAlertDialog), findsNothing);

    // 5. After the service cache expires, the newer release prompts again.
    latestTag = 'v1.6.2';
    now = now.add(UpdateCheckService.cacheDuration);
    await pumpColdLaunchHomeShell(
      tester,
      repository: repository,
      service: service,
      launcher: launcher,
    );
    expect(requestCount, 2);
    expect(find.text('发现新版本 v1.6.2'), findsOneWidget);
    expect(launcher.launched, isEmpty);
    await tester.tap(find.byKey(const ValueKey('update-dialog-update')));
    await tester.pumpAndSettle();
    expect(find.byType(AppleAlertDialog), findsNothing);
    expect(
      launcher.launched,
      [_releaseUri('v1.6.2')],
    );

    // 6. Disabling autoCheckUpdates skips cold-launch HTTP request completely.
    await repository.saveSettings(
      (await repository.loadSettings()).copyWith(autoCheckUpdates: false),
    );
    await pumpColdLaunchHomeShell(
      tester,
      repository: repository,
      service: service,
      launcher: launcher,
    );
    expect(requestCount, 2);
    expect(find.byType(AppleAlertDialog), findsNothing);
  });

  testWidgets('HomeShell opt-in includes newer prereleases from the owner feed',
      (tester) async {
    tester.view.physicalSize = const Size(420, 860);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    installPlatformMocks();
    addTearDown(clearPlatformMocks);
    SharedPreferences.setMockInitialValues({});
    final repository = await VaultRepository.open();

    await repository.saveSettings(
      (await repository.loadSettings()).copyWith(autoCheckUpdates: true),
    );

    final requestedUrls = <Uri>[];
    final service = UpdateCheckService(
      client: MockClient((request) async {
        requestedUrls.add(request.url);
        return http.Response(
          jsonEncode([
            _release('v1.5.0'),
            _release('v1.6.0-beta.2', prerelease: true),
          ]),
          200,
        );
      }),
    );
    addTearDown(service.close);
    final launcher = _RecordingLauncher();

    await pumpColdLaunchHomeShell(
      tester,
      repository: repository,
      service: service,
      launcher: launcher,
      currentVersion: '1.6.0-beta.1',
    );
    expect(requestedUrls, [UpdateCheckService.latestReleaseApi]);
    expect(find.byType(AppleAlertDialog), findsOneWidget);
    expect(find.text('发现新版本 v1.6.0-beta.2'), findsOneWidget);
    expect(launcher.launched, isEmpty);
  });
}

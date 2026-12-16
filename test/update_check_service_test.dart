import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:netcatty_mobile/infrastructure/update_check_service.dart';

Map<String, Object?> release(
  String tag, {
  String? url,
  bool draft = false,
  bool prerelease = false,
}) =>
    {
      'tag_name': tag,
      'html_url': url ??
          'https://github.com/pandablin/Netcatty-mobile/releases/tag/$tag',
      'draft': draft,
      'prerelease': prerelease,
    };

UpdateCheckService serviceFor(List<Object?> releases) => UpdateCheckService(
      client: MockClient((_) async => http.Response(jsonEncode(releases), 200)),
    );

String atomEntry(String tag, {String? url, String title = 'Release'}) =>
    '<entry><title>$title</title><link rel="alternate" href="${(url ?? 'https://github.com/pandablin/Netcatty-mobile/releases/tag/$tag').replaceAll('&', '&amp;').replaceAll('"', '&quot;')}"/></entry>';

String atomFeed(List<String> entries) =>
    '<feed xmlns="http://www.w3.org/2005/Atom">${entries.join()}</feed>';

void main() {
  test('matching app version checks only the fork release list', () async {
    late http.Request captured;
    final service = UpdateCheckService(
      client: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode([release('v1.2.2')]), 200);
      }),
    );

    final result = await service.check('1.2.2');

    expect(
      captured.url.toString(),
      'https://api.github.com/repos/pandablin/Netcatty-mobile/releases?per_page=30',
    );
    expect(captured.url, UpdateCheckService.latestReleaseApi);
    expect(captured.headers['accept'], 'application/vnd.github+json');
    expect(captured.headers.containsKey('authorization'), isFalse);
    expect(captured.headers.containsKey('cookie'), isFalse);
    expect(captured.followRedirects, isFalse);
    expect(result.currentVersion, '1.2.2');
    expect(result.latestVersion, '1.2.2');
    expect(result.isLatest, isTrue);
    expect(result.updateAvailable, isFalse);
    expect(result.isDevelopmentVersion, isFalse);
    expect(
      result.releaseUri.toString(),
      'https://github.com/pandablin/Netcatty-mobile/releases/tag/v1.2.2',
    );
  });

  test(
    'fork prereleases remain available when there is no stable release',
    () async {
      final service = serviceFor([
        release('v1.9.4', prerelease: true),
        release('v1.10.0', prerelease: true),
        release('v1.9.5', prerelease: true),
      ]);

      final result = await service.check('1.9.5');

      expect(result.latestVersion, '1.10.0');
      expect(result.updateAvailable, isTrue);
      expect(
        result.releaseUri.toString(),
        'https://github.com/pandablin/Netcatty-mobile/releases/tag/v1.10.0',
      );
    },
  );

  test('selects the highest valid semantic version and skips drafts', () async {
    final service = serviceFor([
      release('v1.11.0-beta.2', prerelease: true),
      release('v90.0.0', draft: true),
      release('v1.10.0'),
      release('v1.11.0-beta.10', prerelease: true),
      release('v99.0.0/other-repository'),
      release('v100.0.0-'),
      release('v101.0.0-..'),
      {'tag_name': 999},
      {'html_url': 'https://example.com'},
      null,
    ]);

    final result = await service.check('1.10.0');

    expect(result.latestVersion, '1.11.0-beta.10');
    expect(result.updateAvailable, isTrue);
  });

  test(
    'a stable release wins over prereleases of the same core version',
    () async {
      final result = await serviceFor([
        release('v1.11.0-beta.10', prerelease: true),
        release('v1.11.0'),
        release('v1.11.0-rc.1', prerelease: true),
      ]).check('1.10.0');

      expect(result.latestVersion, '1.11.0');
    },
  );

  test(
    'version newer than published builds is treated as development',
    () async {
      final result = await serviceFor([
        release('v1.2.2', url: 'https://example.com/untrusted-release'),
      ]).check('1.3.0');

      expect(result.isLatest, isFalse);
      expect(result.updateAvailable, isFalse);
      expect(result.isDevelopmentVersion, isTrue);
      expect(result.releaseUri, UpdateCheckService.latestReleasePage);
      expect(
        result.releaseUri.toString(),
        'https://github.com/pandablin/Netcatty-mobile/releases',
      );
    },
  );

  test('foreign or mismatched release links fall back only to the fork page',
      () async {
    for (final url in [
      'https://github.com/another-owner/Netcatty-mobile/releases/tag/v2.0.0',
      'https://github.com/pandablin/another-repository/releases/tag/v2.0.0',
      'https://github.com/pandablin/Netcatty-mobile-other/releases/tag/v2.0.0',
      'https://github.com/pandablin/Netcatty-mobile/releases/tag/v1.0.0',
      'https://github.com/pandablin/Netcatty-mobile/releases/tag/v2.0.0/extra',
      'https://github.com/pandablin/Netcatty-mobile/releases/tag/v2.0.0?redirect=other',
      'https://github.com/pandablin/Netcatty-mobile/releases/tag/v2.0.0#other',
      'https://other@github.com/pandablin/Netcatty-mobile/releases/tag/v2.0.0',
      'https://github.com:444/pandablin/Netcatty-mobile/releases/tag/v2.0.0',
      'http://github.com/pandablin/Netcatty-mobile/releases/tag/v2.0.0',
      'https://github.com.example.com/pandablin/Netcatty-mobile/releases/tag/v2.0.0',
      'javascript:alert(1)',
      'not a URL',
    ]) {
      final result = await serviceFor([
        release('v2.0.0', url: url),
      ]).check('1.0.0');
      expect(
        result.releaseUri,
        UpdateCheckService.latestReleasePage,
        reason: url,
      );
      expect(result.updateAvailable, isTrue);
    }
  });

  test('empty or unusable release lists produce a readable error', () async {
    for (final releases in <List<Object?>>[
      [],
      [release('v9.0.0', draft: true)],
      [
        release('not-a-version'),
        {'html_url': 'https://example.com'},
        null,
      ],
    ]) {
      await expectLater(
        serviceFor(releases).check('1.2.2'),
        throwsA(
          isA<UpdateCheckException>().having(
            (error) => error.message,
            'message',
            contains('没有可用的 Release'),
          ),
        ),
      );
    }
  });

  test(
    'invalid JSON or the wrong API response shape produces a readable error',
    () async {
      for (final body in ['{', '{}', 'null', '"unexpected"']) {
        final service = UpdateCheckService(
          client: MockClient((_) async => http.Response(body, 200)),
        );
        await expectLater(
          service.check('1.2.2'),
          throwsA(
            isA<UpdateCheckException>().having(
              (error) => error.message,
              'message',
              contains('无法识别的版本信息'),
            ),
          ),
        );
      }
    },
  );

  test(
    'HTTP failures retain their status and only try the owned feed',
    () async {
      for (final status in [401, 403, 404, 429, 500, 502, 503, 504]) {
        final requests = <Uri>[];
        final service = UpdateCheckService(
          client: MockClient((request) async {
            requests.add(request.url);
            return http.Response('{}', status);
          }),
        );
        await expectLater(
          service.check('1.2.2'),
          throwsA(
            isA<UpdateCheckException>().having(
              (error) => error.message,
              'message',
              contains(status == 429 ? '请求过于频繁' : 'HTTP $status'),
            ),
          ),
        );
        expect(requests, [
          UpdateCheckService.latestReleaseApi,
          if (status == 403 || status == 429 || status >= 500)
            UpdateCheckService.releaseFeed,
        ]);
      }
    },
  );

  test(
    'rate limits and temporary API failures use public Atom without secrets',
    () async {
      for (final status in [403, 429, 500, 502, 503, 504]) {
        final requests = <http.Request>[];
        final service = UpdateCheckService(
          client: MockClient((request) async {
            requests.add(request);
            if (request.url == UpdateCheckService.latestReleaseApi) {
              return http.Response('{}', status);
            }
            expect(request.url, UpdateCheckService.releaseFeed);
            return http.Response(atomFeed([atomEntry('v1.14.1')]), 200);
          }),
        );

        final result = await service.check('1.14.0');

        expect(result.latestVersion, '1.14.1');
        expect(result.updateAvailable, isTrue);
        expect(
          result.releaseUri.toString(),
          'https://github.com/pandablin/Netcatty-mobile/releases/tag/v1.14.1',
        );
        expect(requests.length, 2);
        for (final request in requests) {
          expect(request.headers.containsKey('authorization'), isFalse);
          expect(request.headers.containsKey('cookie'), isFalse);
          expect(request.followRedirects, isFalse);
        }
        expect(requests.last.headers['accept'], 'application/atom+xml');
        expect(
          requests.last.headers.containsKey('x-github-api-version'),
          isFalse,
        );
      }
    },
  );

  test(
    'API network timeout and malformed JSON can recover through Atom',
    () async {
      for (final failure in ['network', 'timeout', '{', '{}', 'null']) {
        final service = UpdateCheckService(
          client: MockClient((request) async {
            if (request.url == UpdateCheckService.releaseFeed) {
              return http.Response(atomFeed([atomEntry('v1.14.1')]), 200);
            }
            if (failure == 'network') throw http.ClientException('offline');
            if (failure == 'timeout') throw TimeoutException('fixture');
            return http.Response(failure, 200);
          }),
        );

        expect((await service.check('1.14.0')).latestVersion, '1.14.1');
      }
    },
  );

  test('Atom uses versions in direct alternate links including prereleases',
      () async {
    final feed = atomFeed([
      atomEntry('v1.14.0', title: 'v99.0.0'),
      atomEntry('v1.15.0-beta.2', title: 'An ordinary release title'),
      atomEntry('v1.15.0-beta.10'),
      atomEntry('v100.0.0', url: 'https://example.com/releases/tag/v100.0.0'),
      '<entry><title>v500.0.0</title><content type="xhtml">'
          '<div xmlns="http://www.w3.org/1999/xhtml">'
          '<link rel="alternate" href="https://github.com/pandablin/Netcatty-mobile/releases/tag/v500.0.0"/>'
          '</div></content></entry>',
      '<wrapper>${atomEntry('v600.0.0')}</wrapper>',
      '<entry><wrapper><link rel="alternate" href="https://github.com/pandablin/Netcatty-mobile/releases/tag/v700.0.0"/></wrapper></entry>',
      '<entry><link rel="self" href="https://github.com/pandablin/Netcatty-mobile/releases/tag/v800.0.0"/></entry>',
      '<entry xmlns="https://example.com">'
          '<link rel="alternate" href="https://github.com/pandablin/Netcatty-mobile/releases/tag/v900.0.0"/></entry>',
    ]);
    final service = UpdateCheckService(
      client: MockClient(
        (request) async => request.url == UpdateCheckService.latestReleaseApi
            ? http.Response('{}', 403)
            : http.Response(feed, 200),
      ),
    );

    final result = await service.check('1.14.0');

    expect(result.latestVersion, '1.15.0-beta.10');
    expect(result.updateAvailable, isTrue);
  });

  test(
    'Atom accepts namespaced feeds and stable wins over the same prerelease',
    () async {
      const feed = '<a:feed xmlns:a="http://www.w3.org/2005/Atom">'
          '<a:entry><a:link rel="alternate" href="https://github.com/pandablin/Netcatty-mobile/releases/tag/v1.15.0-rc.1"/></a:entry>'
          '<a:entry><a:link rel="alternate" href="https://github.com/pandablin/Netcatty-mobile/releases/tag/v1.15.0"/></a:entry>'
          '</a:feed>';
      final service = UpdateCheckService(
        client: MockClient(
          (request) async => request.url == UpdateCheckService.latestReleaseApi
              ? http.Response('{}', 403)
              : http.Response(feed, 200),
        ),
      );

      expect((await service.check('1.14.0')).latestVersion, '1.15.0');
    },
  );

  test('Atom is decoded as UTF-8 without a response charset', () async {
    const feed = '<更新:feed xmlns:更新="http://www.w3.org/2005/Atom">'
        '<更新:title>版本更新</更新:title><更新:entry>'
        '<更新:link rel="alternate" href="https://github.com/pandablin/Netcatty-mobile/releases/tag/v1.14.1"/>'
        '</更新:entry></更新:feed>';
    final service = UpdateCheckService(
        client: MockClient((request) async =>
            request.url == UpdateCheckService.latestReleaseApi
                ? http.Response('{}', 403)
                : http.Response.bytes(utf8.encode(feed), 200,
                    headers: {'content-type': 'application/atom+xml'})));

    expect((await service.check('1.14.0')).latestVersion, '1.14.1');
  });

  test('invalid API UTF-8 falls back instead of accepting Latin-1 JSON',
      () async {
    final invalid = latin1.encode(jsonEncode([
      {...release('v1.14.1'), 'name': 'ÿ'}
    ]));
    final requests = <Uri>[];
    final service = UpdateCheckService(client: MockClient((request) async {
      requests.add(request.url);
      return request.url == UpdateCheckService.latestReleaseApi
          ? http.Response.bytes(invalid, 200)
          : http.Response(atomFeed([atomEntry('v1.14.2')]), 200);
    }));

    expect((await service.check('1.14.0')).latestVersion, '1.14.2');
    expect(requests, [
      UpdateCheckService.latestReleaseApi,
      UpdateCheckService.releaseFeed,
    ]);
  });

  test('invalid Atom UTF-8 is rejected even inside an unused title', () async {
    final invalid = latin1.encode(atomFeed([
      atomEntry('v1.14.1', title: 'ÿ'),
    ]));
    final service = UpdateCheckService(
        client: MockClient((request) async =>
            request.url == UpdateCheckService.latestReleaseApi
                ? http.Response('{', 200)
                : http.Response.bytes(invalid, 200,
                    headers: {'content-type': 'application/atom+xml'})));

    await expectLater(
      service.check('1.14.0'),
      throwsA(isA<UpdateCheckException>()
          .having((e) => e.message, 'message', contains('无法识别的版本信息'))),
    );
  });

  test('Atom rejects foreign encoded and malformed release links', () async {
    for (final url in [
      'https://github.com/wxte/Netcatty-mobile/releases/tag/v99.0.0',
      'https://github.com/pandablin/another-repo/releases/tag/v99.0.0',
      'https://github.com/pandablin/Netcatty-mobile-other/releases/tag/v99.0.0',
      'https://github.com/pandablin/Netcatty-mobile/releases/tag/v99.0.0/extra',
      'https://github.com/pandablin/Netcatty-mobile/releases/tag/v99.0.0?query=1',
      'https://github.com/pandablin/Netcatty-mobile/releases/tag/v99.0.0#fragment',
      'https://other@github.com/pandablin/Netcatty-mobile/releases/tag/v99.0.0',
      'https://github.com:444/pandablin/Netcatty-mobile/releases/tag/v99.0.0',
      'http://github.com/pandablin/Netcatty-mobile/releases/tag/v99.0.0',
      'https://github.com.example.com/pandablin/Netcatty-mobile/releases/tag/v99.0.0',
      'https://github.com/pandablin%2FNetcatty-mobile/releases/tag/v99.0.0',
      'https://github.com/pandablin/Netcatty-mobile/releases/tag/v99.0.0%2fextra',
      'https://github.com/pandablin/Netcatty-mobile/releases/tag/v99.0.0%5Cextra',
      'https://github.com/pandablin/Netcatty-mobile/releases/tag/not-a-version',
      'https://github.com/pandablin/Netcatty-mobile/releases/tag/v99.0.0-',
      'https://github.com/pandablin/Netcatty-mobile/releases/tag/v99.0.0-..',
      '/pandablin/Netcatty-mobile/releases/tag/v99.0.0',
      'javascript:alert(1)',
    ]) {
      final service = UpdateCheckService(
        client: MockClient(
          (request) async => request.url == UpdateCheckService.latestReleaseApi
              ? http.Response('{}', 403)
              : http.Response(
                  atomFeed([
                    atomEntry('v1.14.1'),
                    atomEntry('v99.0.0', url: url),
                  ]),
                  200,
                ),
        ),
      );

      expect(
        (await service.check('1.14.0')).latestVersion,
        '1.14.1',
        reason: url,
      );
    }
  });

  test(
    'Atom rejects malformed XML wrong roots DTD and entity declarations',
    () async {
      for (final feed in [
        '',
        '<feed',
        '<html>${atomEntry('v99.0.0')}</html>',
        '<feed>${atomEntry('v99.0.0')}</feed>',
        atomFeed([]),
        '<!DOCTYPE feed SYSTEM "https://example.com/secret">${atomFeed([
              atomEntry('v99.0.0')
            ])}',
        '<!DOCTYPE feed [<!ENTITY payload "v99.0.0">]>${atomFeed([
              atomEntry('v1.14.1')
            ])}',
        '<!ENTITY payload SYSTEM "file:///etc/passwd">${atomFeed([
              atomEntry('v1.14.1')
            ])}',
      ]) {
        final requests = <Uri>[];
        final service = UpdateCheckService(
          client: MockClient((request) async {
            requests.add(request.url);
            return request.url == UpdateCheckService.latestReleaseApi
                ? http.Response('{}', 503)
                : http.Response(feed, 200);
          }),
        );

        await expectLater(
          service.check('1.14.0'),
          throwsA(isA<UpdateCheckException>()),
          reason: feed,
        );
        expect(requests, [
          UpdateCheckService.latestReleaseApi,
          UpdateCheckService.releaseFeed,
        ]);
      }
    },
  );

  test('API and Atom redirects are never followed', () async {
    for (final redirectApi in [true, false]) {
      final requests = <Uri>[];
      final service = UpdateCheckService(
        client: MockClient((request) async {
          requests.add(request.url);
          expect(request.followRedirects, isFalse);
          if (redirectApi || request.url == UpdateCheckService.releaseFeed) {
            return http.Response(
              '',
              302,
              headers: {
                'location':
                    'https://github.com/wxte/Netcatty-mobile/releases.atom',
              },
            );
          }
          return http.Response('{}', 503);
        }),
      );

      await expectLater(
        service.check('1.14.0'),
        throwsA(isA<UpdateCheckException>()),
      );
      expect(requests, [
        UpdateCheckService.latestReleaseApi,
        if (!redirectApi) UpdateCheckService.releaseFeed,
      ]);
    }
  });

  test('success cache stores metadata and expires after ten minutes', () async {
    var now = DateTime.utc(2026, 12, 4);
    var requests = 0;
    final service = UpdateCheckService(
      clock: () => now,
      client: MockClient((_) async {
        requests++;
        return http.Response(jsonEncode([release('v1.14.1')]), 200);
      }),
    );

    expect((await service.check('1.14.0')).updateAvailable, isTrue);
    now = now.add(const Duration(minutes: 9, seconds: 59));
    final latest = await service.check('1.14.1');
    expect(latest.currentVersion, '1.14.1');
    expect(latest.isLatest, isTrue);
    expect(requests, 1);
    now = now.add(const Duration(seconds: 1));
    await service.check('1.14.1');
    expect(requests, 2);
  });

  test(
    'concurrent checks share one fetch without sharing caller versions',
    () async {
      final gate = Completer<http.Response>();
      var requests = 0;
      final service = UpdateCheckService(
        client: MockClient((_) {
          requests++;
          return gate.future;
        }),
      );
      final older = service.check('1.14.0');
      final current = service.check('1.14.1');
      gate.complete(http.Response(jsonEncode([release('v1.14.1')]), 200));

      expect((await older).updateAvailable, isTrue);
      expect((await current).isLatest, isTrue);
      expect(requests, 1);
    },
  );

  test(
    'failed checks cool down for one minute and never return stale cache',
    () async {
      var now = DateTime.utc(2026, 12, 4);
      var unavailable = false;
      var requests = 0;
      final service = UpdateCheckService(
        clock: () => now,
        client: MockClient((_) async {
          requests++;
          return unavailable
              ? http.Response('{}', 503)
              : http.Response(jsonEncode([release('v1.14.1')]), 200);
        }),
      );
      await service.check('1.14.1');
      now = now.add(const Duration(minutes: 10));
      unavailable = true;
      await expectLater(
        service.check('1.14.1'),
        throwsA(isA<UpdateCheckException>()),
      );
      expect(requests, 3);
      now = now.add(const Duration(seconds: 59));
      await expectLater(
        service.check('1.14.1'),
        throwsA(isA<UpdateCheckException>()),
      );
      expect(requests, 3);
      now = now.add(const Duration(seconds: 1));
      unavailable = false;
      expect((await service.check('1.14.1')).isLatest, isTrue);
      expect(requests, 4);
    },
  );

  test('API cooldown honors Retry-After seconds and HTTP dates', () async {
    for (final dateHeader in [false, true]) {
      var now = DateTime.utc(2026, 12, 4);
      final retryAt = now.add(const Duration(minutes: 30));
      var apiRequests = 0;
      var feedRequests = 0;
      final service = UpdateCheckService(
        clock: () => now,
        client: MockClient((request) async {
          if (request.url == UpdateCheckService.latestReleaseApi) {
            apiRequests++;
            return http.Response(
              '{}',
              429,
              headers: {
                'retry-after': dateHeader ? HttpDate.format(retryAt) : '1800',
              },
            );
          }
          feedRequests++;
          return http.Response(atomFeed([atomEntry('v1.14.1')]), 200);
        }),
      );

      await service.check('1.14.0');
      now = now.add(const Duration(minutes: 10));
      await service.check('1.14.0');
      expect(apiRequests, 1);
      expect(feedRequests, 2);
      now = retryAt;
      await service.check('1.14.0');
      expect(apiRequests, 2);
    }
  });

  test(
    'exhausted API uses the later Retry-After and rate-limit reset',
    () async {
      var now = DateTime.utc(2026, 12, 4);
      final retryAt = now.add(const Duration(minutes: 45));
      var apiRequests = 0;
      final service = UpdateCheckService(
        clock: () => now,
        client: MockClient((request) async {
          if (request.url == UpdateCheckService.latestReleaseApi) {
            apiRequests++;
            return http.Response(
              '{}',
              403,
              headers: {
                'x-ratelimit-remaining': '0',
                'x-ratelimit-reset':
                    '${retryAt.millisecondsSinceEpoch ~/ 1000}',
                'retry-after': '1800',
              },
            );
          }
          return http.Response(atomFeed([atomEntry('v1.14.1')]), 200);
        }),
      );

      await service.check('1.14.0');
      now = now.add(const Duration(minutes: 30));
      await service.check('1.14.0');
      expect(apiRequests, 1);
      now = retryAt;
      await service.check('1.14.0');
      expect(apiRequests, 2);
    },
  );

  test('ordinary 403 remains distinct from evidenced rate limits', () async {
    for (final headers in <Map<String, String>>[
      {},
      {'retry-after': 'invalid', 'x-ratelimit-reset': 'invalid'},
      {'x-ratelimit-remaining': '0'},
      {'retry-after': '120'},
    ]) {
      final service = UpdateCheckService(
        client: MockClient(
          (request) async => request.url == UpdateCheckService.latestReleaseApi
              ? http.Response('{}', 403, headers: headers)
              : http.Response('{}', 503),
        ),
      );
      final limited = headers['x-ratelimit-remaining'] == '0' ||
          headers['retry-after'] == '120';

      await expectLater(
        service.check('1.14.0'),
        throwsA(
          isA<UpdateCheckException>().having(
            (e) => e.message,
            'message',
            contains(limited ? '请求过于频繁' : 'HTTP 403'),
          ),
        ),
      );
    }
  });

  test('API cooldown survives a failed Atom check', () async {
    var now = DateTime.utc(2026, 12, 4);
    var apiRequests = 0;
    var feedRequests = 0;
    final service = UpdateCheckService(
      clock: () => now,
      client: MockClient((request) async {
        if (request.url == UpdateCheckService.latestReleaseApi) {
          apiRequests++;
          return http.Response('{}', 403, headers: {'retry-after': '1800'});
        }
        feedRequests++;
        return http.Response('{}', 503);
      }),
    );

    await expectLater(
      service.check('1.14.0'),
      throwsA(isA<UpdateCheckException>()),
    );
    now = now.add(const Duration(minutes: 1));
    await expectLater(
      service.check('1.14.0'),
      throwsA(isA<UpdateCheckException>()),
    );
    expect(apiRequests, 1);
    expect(feedRequests, 2);
  });

  test('network failure produces a retryable error', () async {
    final service = UpdateCheckService(
      client: MockClient((_) async {
        throw http.ClientException('connection aborted');
      }),
    );

    await expectLater(
      service.check('1.2.2'),
      throwsA(
        isA<UpdateCheckException>().having(
          (error) => error.message,
          'message',
          contains('无法连接 GitHub'),
        ),
      ),
    );
  });

  test('request timeout produces a readable error', () async {
    final service = UpdateCheckService(
      client: MockClient(
        (_) async => throw TimeoutException('fixture timeout'),
      ),
    );

    await expectLater(
      service.check('1.2.2'),
      throwsA(
        isA<UpdateCheckException>().having(
          (error) => error.message,
          'message',
          contains('检查更新超时'),
        ),
      ),
    );
  });

  test('headers timeout triggers abort and cancels a late response body',
      () async {
    final pending = Completer<http.StreamedResponse>();
    final aborted = Completer<void>();
    final cancelled = Completer<void>();
    final lateBody = StreamController<List<int>>(
      onCancel: () => cancelled.complete(),
    );
    final service = UpdateCheckService(
      requestTimeout: const Duration(milliseconds: 10),
      client: _HandlerClient((request) {
        if (request.url == UpdateCheckService.latestReleaseApi) {
          expect(request, isA<http.AbortableRequest>());
          unawaited((request as http.AbortableRequest)
              .abortTrigger!
              .then((_) => aborted.complete()));
          return pending.future;
        }
        return Future.value(http.StreamedResponse(
            Stream.value(utf8.encode(atomFeed([atomEntry('v1.14.1')]))), 200));
      }),
    );

    expect((await service.check('1.14.0')).latestVersion, '1.14.1');
    await aborted.future.timeout(const Duration(seconds: 1));
    pending.complete(http.StreamedResponse(lateBody.stream, 200));
    await cancelled.future.timeout(const Duration(seconds: 1));
    await lateBody.close();
  });

  test('timeouts cancel an already subscribed API or Atom body', () async {
    for (final timeoutApi in [true, false]) {
      final aborted = Completer<void>();
      final listened = Completer<void>();
      final cancelled = Completer<void>();
      final body = StreamController<List<int>>(
        onListen: () => listened.complete(),
        onCancel: () => cancelled.complete(),
      );
      final service = UpdateCheckService(
        requestTimeout: const Duration(milliseconds: 10),
        client: _HandlerClient((request) async {
          if (request.url ==
              (timeoutApi
                  ? UpdateCheckService.latestReleaseApi
                  : UpdateCheckService.releaseFeed)) {
            expect(request, isA<http.AbortableRequest>());
            unawaited((request as http.AbortableRequest)
                .abortTrigger!
                .then((_) => aborted.complete()));
            return http.StreamedResponse(body.stream, 200);
          }
          return request.url == UpdateCheckService.latestReleaseApi
              ? http.StreamedResponse(Stream.value(utf8.encode('{}')), 403)
              : http.StreamedResponse(
                  Stream.value(utf8.encode(atomFeed([atomEntry('v1.14.1')]))),
                  200);
        }),
      );

      final check = service.check('1.14.0');
      if (timeoutApi) {
        expect((await check).latestVersion, '1.14.1');
      } else {
        await expectLater(check, throwsA(isA<UpdateCheckException>()));
      }
      await listened.future.timeout(const Duration(seconds: 1));
      await aborted.future.timeout(const Duration(seconds: 1));
      await cancelled.future.timeout(const Duration(seconds: 1));
      await body.close();
    }
  });

  test('a hanging body cancellation cannot extend the request deadline',
      () async {
    final cancellation = Completer<void>();
    final cancelled = Completer<void>();
    final body = StreamController<List<int>>(onCancel: () {
      cancelled.complete();
      return cancellation.future;
    });
    final service = UpdateCheckService(
      requestTimeout: const Duration(milliseconds: 10),
      client: _HandlerClient((request) async =>
          request.url == UpdateCheckService.latestReleaseApi
              ? http.StreamedResponse(body.stream, 200)
              : http.StreamedResponse(
                  Stream.value(utf8.encode(atomFeed([atomEntry('v1.14.1')]))),
                  200)),
    );

    expect(
        (await service.check('1.14.0').timeout(const Duration(seconds: 1)))
            .latestVersion,
        '1.14.1');
    expect(cancelled.isCompleted, isTrue);
    expect(cancellation.isCompleted, isFalse);
    cancellation.complete();
    await body.close();
  });

  test(
    'both sources reject an oversized declared length before reading',
    () async {
      for (final oversizedApi in [true, false]) {
        final requests = <Uri>[];
        var cancelled = false;
        final stream = StreamController<List<int>>(
          onCancel: () => cancelled = true,
        );
        final service = UpdateCheckService(
          client: _HandlerClient((request) async {
            requests.add(request.url);
            if (!oversizedApi &&
                request.url == UpdateCheckService.latestReleaseApi) {
              return http.StreamedResponse(
                Stream.value(utf8.encode('{}')),
                403,
              );
            }
            return http.StreamedResponse(
              stream.stream,
              200,
              contentLength: UpdateCheckService.maxResponseBytes + 1,
            );
          }),
        );

        await expectLater(
          service.check('1.14.0'),
          throwsA(
            isA<UpdateCheckException>().having(
              (e) => e.message,
              'message',
              contains('安全大小限制'),
            ),
          ),
        );
        expect(cancelled, isTrue);
        expect(requests, [
          UpdateCheckService.latestReleaseApi,
          if (!oversizedApi) UpdateCheckService.releaseFeed,
        ]);
        await stream.close();
      }
    },
  );

  test(
    'oversized chunked Atom stops after the two fixed sources',
    () async {
      var cancelled = false;
      final stream = StreamController<List<int>>(
        onCancel: () => cancelled = true,
      );
      final requests = <Uri>[];
      final service = UpdateCheckService(
        client: _HandlerClient((request) async {
          requests.add(request.url);
          return request.url == UpdateCheckService.latestReleaseApi
              ? http.StreamedResponse(Stream.value(utf8.encode('{}')), 403)
              : http.StreamedResponse(stream.stream, 200);
        }),
      );
      final assertion = expectLater(
        service.check('1.14.0'),
        throwsA(
          isA<UpdateCheckException>().having(
            (e) => e.message,
            'message',
            contains('安全大小限制'),
          ),
        ),
      );
      stream.add(List<int>.filled(UpdateCheckService.maxResponseBytes, 32));
      stream.add([32]);
      await assertion;
      expect(cancelled, isTrue);
      expect(requests, [
        UpdateCheckService.latestReleaseApi,
        UpdateCheckService.releaseFeed,
      ]);
      await stream.close();
    },
  );

  test(
    'oversized chunked responses are stopped before decoding or buffering',
    () async {
      var cancelled = false;
      final stream = StreamController<List<int>>(
        onCancel: () => cancelled = true,
      );
      final service = UpdateCheckService(client: _StreamClient(stream.stream));
      final assertion = expectLater(
        service.check('1.2.2'),
        throwsA(
          isA<UpdateCheckException>().having(
            (error) => error.message,
            'message',
            contains('安全大小限制'),
          ),
        ),
      );
      stream.add(List<int>.filled(UpdateCheckService.maxResponseBytes, 32));
      stream.add([32]);
      await assertion;
      expect(cancelled, isTrue);
      await stream.close();
    },
  );

  test(
    'closing the service preserves ownership of an injected HTTP client',
    () {
      final client = _StreamClient(const Stream.empty());
      UpdateCheckService(client: client).close();
      expect(client.closed, isFalse);
    },
  );

  test('release version comparison follows semantic ordering', () {
    expect(compareReleaseVersions('v1.2.2', '1.2.2'), 0);
    expect(compareReleaseVersions('1.10.0', '1.9.9'), greaterThan(0));
    expect(compareReleaseVersions('2.0', '1.99.99'), greaterThan(0));
    expect(compareReleaseVersions('1.2.2', '1.2.2-beta.1'), greaterThan(0));
    expect(
      compareReleaseVersions('1.2.2-beta.2', '1.2.2-beta.10'),
      lessThan(0),
    );
    expect(compareReleaseVersions('1.2.2+4', '1.2.2+30'), 0);
  });
}

class _StreamClient extends http.BaseClient {
  _StreamClient(this.stream);
  final Stream<List<int>> stream;
  var closed = false;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async =>
      http.StreamedResponse(stream, 200, request: request);

  @override
  void close() => closed = true;
}

class _HandlerClient extends http.BaseClient {
  _HandlerClient(this.handler);

  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);
}

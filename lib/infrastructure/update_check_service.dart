import 'dart:async';
import 'dart:convert';
import 'dart:io' show HttpDate, HttpException;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

class UpdateCheckException implements Exception {
  const UpdateCheckException(this.message);

  final String message;

  @override
  String toString() => message;
}

class UpdateCheckResult {
  const UpdateCheckResult({
    required this.currentVersion,
    required this.latestVersion,
    required this.releaseUri,
  });

  final String currentVersion;
  final String latestVersion;
  final Uri releaseUri;

  bool get isLatest =>
      compareReleaseVersions(currentVersion, latestVersion) == 0;

  bool get updateAvailable =>
      compareReleaseVersions(latestVersion, currentVersion) > 0;

  bool get isDevelopmentVersion =>
      compareReleaseVersions(currentVersion, latestVersion) > 0;
}

class UpdateCheckService {
  UpdateCheckService({
    http.Client? client,
    DateTime Function()? clock,
    this.requestTimeout = const Duration(seconds: 15),
  })  : _client = client ?? http.Client(),
        _ownsClient = client == null,
        _clock = clock ?? DateTime.now;

  /// This fork publishes Android test builds as prereleases. The release list
  /// includes them, whereas GitHub's /latest endpoint can return 404.
  static final latestReleaseApi = Uri.parse(
    'https://api.github.com/repos/pandablin/Netcatty-mobile/releases?per_page=30',
  );
  static final latestReleasePage = Uri.parse(
    'https://github.com/pandablin/Netcatty-mobile/releases',
  );
  static final releaseFeed = Uri.parse(
    'https://github.com/pandablin/Netcatty-mobile/releases.atom',
  );
  static const maxResponseBytes = 2 * 1024 * 1024;
  static const cacheDuration = Duration(minutes: 10);
  static const failureCooldown = Duration(minutes: 1);
  static const _atomNamespace = 'http://www.w3.org/2005/Atom';
  static final _releaseTag = RegExp(
    r'^[vV]?[0-9]+(?:\.[0-9]+){0,2}'
    r'(?:-[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?'
    r'(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?$',
  );

  final http.Client _client;
  final bool _ownsClient;
  final DateTime Function() _clock;
  final Duration requestTimeout;
  _ReleaseMetadata? _cached;
  DateTime? _cacheExpiresAt;
  Future<_ReleaseMetadata>? _inFlight;
  UpdateCheckException? _lastFailure;
  DateTime? _failureExpiresAt;
  DateTime? _apiRetryAt;
  UpdateCheckException? _apiFailure;

  Future<UpdateCheckResult> check(String currentVersion) async {
    final release = await _latest();
    try {
      compareReleaseVersions(currentVersion, release.version);
    } on FormatException {
      throw const UpdateCheckException('最新 Release 版本号格式无效');
    }
    return UpdateCheckResult(
      currentVersion: currentVersion,
      latestVersion: release.version,
      releaseUri: release.uri,
    );
  }

  Future<_ReleaseMetadata> _latest() {
    final now = _clock();
    final cached = _cached;
    if (cached != null && now.isBefore(_cacheExpiresAt!)) {
      return Future.value(cached);
    }
    final failure = _lastFailure;
    if (failure != null && now.isBefore(_failureExpiresAt!)) {
      return Future.error(failure);
    }
    return _inFlight ??= _refresh();
  }

  Future<_ReleaseMetadata> _refresh() async {
    try {
      final release = await _fetchLatest();
      _cached = release;
      _cacheExpiresAt = _clock().add(cacheDuration);
      _lastFailure = null;
      _failureExpiresAt = null;
      return release;
    } on StateError catch (error) {
      // A bounded response failure must stop the whole check, not try another
      // source or return an expired success as if it were current.
      final failure = UpdateCheckException(error.message);
      _rememberFailure(failure);
      throw failure;
    } on UpdateCheckException catch (error) {
      _rememberFailure(error);
      rethrow;
    } finally {
      _inFlight = null;
    }
  }

  void _rememberFailure(UpdateCheckException error) {
    _lastFailure = error;
    _failureExpiresAt = _clock().add(failureCooldown);
  }

  Future<_ReleaseMetadata> _fetchLatest() async {
    UpdateCheckException? apiError = _apiFailure;
    final retryAt = _apiRetryAt;
    if (retryAt == null || !_clock().isBefore(retryAt)) {
      http.Response? response;
      try {
        response = await _request(latestReleaseApi, api: true);
      } on UpdateCheckException catch (error) {
        apiError = error;
      }
      if (response != null) {
        final status = response.statusCode;
        if (status >= 200 && status < 300) {
          _apiRetryAt = null;
          _apiFailure = null;
          try {
            return _parseApi(utf8.decode(response.bodyBytes));
          } on FormatException {
            apiError = const UpdateCheckException('GitHub 返回了无法识别的版本信息');
          }
        } else if (status == 403 || status == 429) {
          final now = _clock();
          final retryAfter = _retryAfter(response.headers['retry-after'], now);
          final exhausted =
              response.headers['x-ratelimit-remaining']?.trim() == '0';
          final reset = exhausted
              ? _rateLimitReset(response.headers['x-ratelimit-reset'])
              : null;
          var nextAttempt = now.add(failureCooldown);
          for (final candidate in [retryAfter, reset]) {
            if (candidate != null && candidate.isAfter(nextAttempt)) {
              nextAttempt = candidate;
            }
          }
          _apiRetryAt = nextAttempt;
          // An ordinary 403 may be a policy/access denial, not a rate limit.
          apiError = status == 429 || exhausted || retryAfter != null
              ? const UpdateCheckException('GitHub 请求过于频繁，请稍后重试')
              : _httpError(status);
          _apiFailure = apiError;
        } else if (status >= 500 && status <= 599) {
          apiError = _httpError(status);
        } else {
          // In particular, do not follow redirects or conceal missing repos.
          throw _httpError(status);
        }
      }
    }

    try {
      final response = await _request(releaseFeed, api: false);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw _httpError(response.statusCode);
      }
      return _parseAtom(utf8.decode(response.bodyBytes));
    } on UpdateCheckException catch (error) {
      // Preserve a useful primary error, without displaying remote bodies.
      throw apiError ?? error;
    } on FormatException {
      throw apiError ?? const UpdateCheckException('GitHub 返回了无法识别的版本信息');
    }
  }

  Future<http.Response> _request(Uri uri, {required bool api}) async {
    final abort = Completer<void>();
    var timedOut = false;
    StreamIterator<List<int>>? body;
    final request =
        http.AbortableRequest('GET', uri, abortTrigger: abort.future)
          ..followRedirects = false
          ..headers.addAll({
            'accept':
                api ? 'application/vnd.github+json' : 'application/atom+xml',
            if (api) 'x-github-api-version': '2022-11-28',
            'user-agent': 'Netcatty-Mobile',
          });

    void cancelSafely(Future<dynamic> Function() cancel) {
      // A stream's cancellation cleanup may itself block or fail. Start it
      // immediately, but never let it extend the request deadline.
      try {
        unawaited(cancel().then<void>((_) {}, onError: (Object _) {}));
      } catch (_) {
        // Cancellation is best effort for clients with synchronous failures.
      }
    }

    void cancelBody() {
      final reader = body;
      if (reader != null) cancelSafely(reader.cancel);
    }

    Future<http.Response> read() async {
      final response = await _client.send(request);
      // StreamIterator only subscribes on moveNext. For early rejection or a
      // late response, listen and cancel the original body directly instead.
      if (timedOut ||
          (response.contentLength != null &&
              response.contentLength! > maxResponseBytes)) {
        cancelSafely(() =>
            response.stream.listen(null, onError: (Object _) {}).cancel());
        if (timedOut) throw TimeoutException('Update request timed out');
        throw StateError('云端响应超过安全大小限制（$maxResponseBytes 字节），已停止读取');
      }
      body = StreamIterator(response.stream);
      try {
        final bytes = BytesBuilder(copy: false);
        var received = 0;
        while (await body!.moveNext()) {
          if (timedOut) throw TimeoutException('Update request timed out');
          final chunk = body!.current;
          received += chunk.length;
          if (received > maxResponseBytes) {
            throw StateError('云端响应超过安全大小限制（$maxResponseBytes 字节），已停止读取');
          }
          bytes.add(chunk);
        }
        return http.Response.bytes(
          bytes.takeBytes(),
          response.statusCode,
          headers: response.headers,
          request: response.request,
          isRedirect: response.isRedirect,
          persistentConnection: response.persistentConnection,
          reasonPhrase: response.reasonPhrase,
        );
      } finally {
        cancelBody();
      }
    }

    try {
      return await read().timeout(requestTimeout, onTimeout: () {
        timedOut = true;
        abort.complete();
        cancelBody();
        throw TimeoutException('Update request timed out');
      });
    } on TimeoutException {
      throw const UpdateCheckException('检查更新超时，请稍后重试');
    } on http.ClientException {
      throw const UpdateCheckException('无法连接 GitHub，请检查网络后重试');
    }
  }

  UpdateCheckException _httpError(int status) =>
      UpdateCheckException('检查更新失败（HTTP $status）');

  _ReleaseMetadata _parseApi(String body) {
    final decoded = jsonDecode(body);
    if (decoded is! List) {
      throw const FormatException('Invalid release list');
    }
    _ReleaseMetadata? latest;
    for (final release in decoded) {
      if (release is! Map || release['draft'] == true) continue;
      final rawTag = release['tag_name'];
      if (rawTag is! String) continue;
      final tagName = rawTag.trim();
      if (!_releaseTag.hasMatch(tagName)) continue;
      final candidate = _metadata(
        tagName,
        _trustedReleaseUri(release['html_url'], tagName: tagName) ??
            latestReleasePage,
      );
      if (candidate != null &&
          (latest == null ||
              compareReleaseVersions(candidate.version, latest.version) > 0)) {
        latest = candidate;
      }
    }
    if (latest == null) {
      throw const UpdateCheckException('GitHub 仓库中没有可用的 Release');
    }
    return latest;
  }

  _ReleaseMetadata _parseAtom(String body) {
    if (RegExp(
      r'<!\s*(?:DOCTYPE|ENTITY)\b',
      caseSensitive: false,
    ).hasMatch(body)) {
      throw const UpdateCheckException('GitHub 返回了无法识别的版本信息');
    }
    final XmlDocument document;
    try {
      document = XmlDocument.parse(body);
    } on XmlException {
      throw const UpdateCheckException('GitHub 返回了无法识别的版本信息');
    }
    final roots = document.children.whereType<XmlElement>().toList();
    if (roots.length != 1 || !_isAtom(roots.single, 'feed')) {
      throw const UpdateCheckException('GitHub 返回了无法识别的版本信息');
    }
    _ReleaseMetadata? latest;
    for (final entry in roots.single.children.whereType<XmlElement>()) {
      if (!_isAtom(entry, 'entry')) continue;
      for (final link in entry.children.whereType<XmlElement>()) {
        if (!_isAtom(link, 'link') || link.getAttribute('rel') != 'alternate') {
          continue;
        }
        final uri = _trustedReleaseUri(link.getAttribute('href'));
        if (uri == null) continue;
        final candidate = _metadata(uri.pathSegments.last, uri);
        if (candidate != null &&
            (latest == null ||
                compareReleaseVersions(candidate.version, latest.version) >
                    0)) {
          latest = candidate;
        }
      }
    }
    if (latest == null) {
      throw const UpdateCheckException('GitHub 仓库中没有可用的 Release');
    }
    return latest;
  }

  bool _isAtom(XmlElement element, String name) =>
      element.name.local == name && element.name.namespaceUri == _atomNamespace;

  _ReleaseMetadata? _metadata(String tagName, Uri uri) {
    if (!_releaseTag.hasMatch(tagName)) return null;
    final version = tagName.replaceFirst(RegExp(r'^[vV]'), '');
    try {
      compareReleaseVersions(version, version);
      return _ReleaseMetadata(version, uri);
    } on FormatException {
      return null;
    }
  }

  Uri? _trustedReleaseUri(Object? value, {String? tagName}) {
    if (value is! String) return null;
    final candidate = Uri.tryParse(value);
    if (candidate == null ||
        candidate.scheme != 'https' ||
        candidate.host != 'github.com' ||
        candidate.port != 443 ||
        candidate.userInfo.isNotEmpty ||
        candidate.hasQuery ||
        candidate.hasFragment ||
        value.contains('\\') ||
        RegExp(r'%2f|%5c', caseSensitive: false).hasMatch(value)) {
      return null;
    }
    final segments = candidate.pathSegments;
    if (segments.length != 5 ||
        segments[0] != 'pandablin' ||
        segments[1] != 'Netcatty-mobile' ||
        segments[2] != 'releases' ||
        segments[3] != 'tag' ||
        !_releaseTag.hasMatch(segments[4]) ||
        (tagName != null && segments[4] != tagName)) {
      return null;
    }
    return candidate;
  }

  DateTime? _retryAfter(String? value, DateTime now) {
    if (value == null) return null;
    final seconds = int.tryParse(value.trim());
    try {
      if (seconds != null) {
        return seconds >= 0 && seconds <= 8640000000000
            ? now.add(Duration(seconds: seconds))
            : null;
      }
      return HttpDate.parse(value).toUtc();
    } on HttpException {
      return null;
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  DateTime? _rateLimitReset(String? value) {
    final seconds = int.tryParse(value ?? '');
    if (seconds == null || seconds < 0 || seconds > 8640000000000) return null;
    try {
      return DateTime.fromMillisecondsSinceEpoch(seconds * 1000, isUtc: true);
    } on ArgumentError {
      return null;
    }
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}

class _ReleaseMetadata {
  const _ReleaseMetadata(this.version, this.uri);

  final String version;
  final Uri uri;
}

int compareReleaseVersions(String left, String right) {
  final leftVersion = _ReleaseVersion.parse(left);
  final rightVersion = _ReleaseVersion.parse(right);
  for (var index = 0; index < 3; index++) {
    final compared = leftVersion.numbers[index].compareTo(
      rightVersion.numbers[index],
    );
    if (compared != 0) return compared;
  }

  final leftPre = leftVersion.preRelease;
  final rightPre = rightVersion.preRelease;
  if (leftPre == null && rightPre == null) return 0;
  if (leftPre == null) return 1;
  if (rightPre == null) return -1;
  final length =
      leftPre.length > rightPre.length ? leftPre.length : rightPre.length;
  for (var index = 0; index < length; index++) {
    if (index >= leftPre.length) return -1;
    if (index >= rightPre.length) return 1;
    final leftPart = leftPre[index];
    final rightPart = rightPre[index];
    final leftNumber = int.tryParse(leftPart);
    final rightNumber = int.tryParse(rightPart);
    if (leftNumber != null && rightNumber != null) {
      final compared = leftNumber.compareTo(rightNumber);
      if (compared != 0) return compared;
    } else if (leftNumber != null) {
      return -1;
    } else if (rightNumber != null) {
      return 1;
    } else {
      final compared = leftPart.compareTo(rightPart);
      if (compared != 0) return compared;
    }
  }
  return 0;
}

class _ReleaseVersion {
  const _ReleaseVersion(this.numbers, this.preRelease);

  final List<int> numbers;
  final List<String>? preRelease;

  factory _ReleaseVersion.parse(String value) {
    final withoutPrefix = value.trim().replaceFirst(RegExp(r'^[vV]'), '');
    final withoutBuild = withoutPrefix.split('+').first;
    final dash = withoutBuild.indexOf('-');
    final core = dash < 0 ? withoutBuild : withoutBuild.substring(0, dash);
    final rawPre = dash < 0 ? null : withoutBuild.substring(dash + 1);
    final parts = core.split('.');
    if (parts.isEmpty || parts.length > 3) {
      throw FormatException('Invalid release version: $value');
    }
    final numbers = <int>[];
    for (final part in parts) {
      final parsed = int.tryParse(part);
      if (parsed == null || parsed < 0) {
        throw FormatException('Invalid release version: $value');
      }
      numbers.add(parsed);
    }
    while (numbers.length < 3) {
      numbers.add(0);
    }
    final preRelease = rawPre
        ?.split('.')
        .where((part) => part.isNotEmpty)
        .map((part) => part.toLowerCase())
        .toList(growable: false);
    if (preRelease?.isEmpty ?? false) {
      throw FormatException('Invalid release version: $value');
    }
    return _ReleaseVersion(numbers, preRelease);
  }
}

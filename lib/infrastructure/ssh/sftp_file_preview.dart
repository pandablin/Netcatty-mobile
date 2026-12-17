import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'remote_archive.dart';
import 'sftp_service.dart';

/// Preview mode chosen for an SFTP file entry.
enum SftpPreviewKind { image, log, pdf, text, shareOnly }

/// Files larger than this threshold open in the streaming log viewer instead
/// of loading their entire contents into memory for the text editor.
const int largeTextLogThresholdBytes = 256 * 1024;

/// Maximum previewable image size streamed into cache (64 MiB).
const int maxImagePreviewBytes = 64 * 1024 * 1024;

/// Maximum PDF size cached for preview (64 MiB).
const int maxPdfPreviewBytes = 64 * 1024 * 1024;

final _imagePattern = RegExp(
  r'\.(png|jpe?g|webp|gif)$',
  caseSensitive: false,
);
final _pdfPattern = RegExp(r'\.pdf$', caseSensitive: false);
final _logPattern = RegExp(
  r'\.(log|out)(?:\.\d+)?$',
  caseSensitive: false,
);
final _binaryPattern = RegExp(
  r'\.(zip|tar|gz|tgz|bz2|xz|7z|rar|exe|so|dll|dylib|bin|apk|ipa|dmg|iso|img|db|sqlite|sqlite3|woff2?|ttf|otf|mp3|mp4|mov|mkv|avi|wav|flac)$',
  caseSensitive: false,
);

bool isPreviewableImage(String name) => _imagePattern.hasMatch(name);

bool isPdfFile(String name) => _pdfPattern.hasMatch(name);

bool isLogFile(String name) => _logPattern.hasMatch(name);

/// Classifies an entry to pick the safest, most useful default viewer.
SftpPreviewKind classifySftpFile(RemoteEntry entry) {
  if (isPreviewableImage(entry.name)) return SftpPreviewKind.image;
  if (isPdfFile(entry.name)) return SftpPreviewKind.pdf;
  if (isLogFile(entry.name)) return SftpPreviewKind.log;
  if (entry.size > largeTextLogThresholdBytes) {
    if (RemoteArchive.extension(entry.name) != null ||
        _binaryPattern.hasMatch(entry.name)) {
      return SftpPreviewKind.shareOnly;
    }
    return SftpPreviewKind.log;
  }
  return SftpPreviewKind.text;
}

/// Builds a strictly POSIX-quoted `tail` command for streaming logs remotely.
String buildLogTailCommand(
  String remotePath, {
  required int lines,
  required bool follow,
}) {
  final count = lines.clamp(10, 10000);
  final quotedPath = quoteSftpTerminalPath(remotePath);
  if (follow) {
    return 'tail -n $count -f -- $quotedPath';
  }
  return 'tail -n $count -- $quotedPath';
}

/// Materializes [entry] to a local [File] for image/PDF preview or sharing.
///
/// For [LocalFileTransferService], returns the original file directly so the
/// caller does not duplicate it. Use [discardPreviewFile] to release cached
/// copies without touching the original.
Future<File> materializePreviewFile(
  FileTransferService service,
  RemoteEntry entry, {
  int? maxBytes,
  TransferProgressCallback? onProgress,
  TransferCancellationToken? cancellationToken,
}) async {
  cancellationToken?.throwIfCancelled();
  if (maxBytes != null && entry.size > maxBytes) {
    throw StateError('文件过大，暂不支持直接预览');
  }
  if (service is LocalFileTransferService) {
    final file = File(entry.path);
    if (maxBytes != null && file.lengthSync() > maxBytes) {
      throw StateError('文件过大，暂不支持直接预览');
    }
    return file;
  }
  final rootDir = await getTemporaryDirectory();
  final previewDir = Directory('${rootDir.path}/sftp_preview');
  await previewDir.create(recursive: true);
  final safeName = entry.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final sanitizedName = safeName.length <= 96
      ? safeName
      : safeName.substring(safeName.length - 96);
  final file = File(
    '${previewDir.path}/${const Uuid().v4()}-$sanitizedName',
  );
  var receivedBytes = 0;
  final stream = cancelOnDemand(
    service.readStream(entry.path),
    cancellationToken,
  ).map((chunk) {
    receivedBytes += chunk.length;
    if (maxBytes != null && receivedBytes > maxBytes) {
      throw StateError('文件过大，暂不支持直接预览');
    }
    onProgress?.call(receivedBytes);
    return chunk;
  });
  try {
    final sink = file.openWrite(mode: FileMode.writeOnly);
    try {
      await sink.addStream(stream);
      await sink.flush();
    } finally {
      await sink.close();
    }
    cancellationToken?.throwIfCancelled();
    return file;
  } catch (_) {
    await discardPreviewFile(service, file);
    rethrow;
  }
}

Future<void> discardPreviewFile(FileTransferService service, File file) async {
  if (service is LocalFileTransferService) return;
  try {
    await file.delete();
  } on FileSystemException {
    // The cache file may already have been cleared by the operating system.
  }
}

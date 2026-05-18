import 'dart:io';
import 'package:background_downloader/background_downloader.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class ModelInfo {
  final String filename;
  final String displayName;
  final String hfUrl;
  final String? selfHostedUrl;
  final double sizeGb;
  final ModelType modelType;
  final ModelFileType fileType;

  const ModelInfo({
    required this.filename,
    required this.displayName,
    required this.hfUrl,
    this.selfHostedUrl,
    required this.sizeGb,
    required this.modelType,
    required this.fileType,
  });

  bool get canDownloadWithoutToken => selfHostedUrl != null;
  String get downloadUrl => selfHostedUrl ?? hfUrl;
}

class ModelManager {
  static const ModelInfo gemma4 = ModelInfo(
    filename: 'gemma-4-E2B-it.litertlm',
    displayName: 'Gemma 4 E2B',
    hfUrl:
        'https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm/resolve/main/gemma-4-E2B-it.litertlm',
    selfHostedUrl:
        'https://pub-3304373058f34338a85a68468a641bfd.r2.dev/gemma-4-E2B-it.litertlm',
    sizeGb: 2.41,
    modelType: ModelType.gemma4,
    fileType: ModelFileType.litertlm,
  );

  static const _taskId = 'nearcare-gemma4';

  // flutter_gemma stores models directly in ApplicationDocumentsDirectory
  static Future<String> get _internalModelPath async {
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, gemma4.filename);
  }

  static Future<String> get _markerPath async {
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, '.model_installed');
  }

  static Future<bool> isInstalled() async {
    final path = await _internalModelPath;
    if (await File(path).exists()) return true;
    final marker = await _markerPath;
    return File(marker).exists();
  }

  static Future<void> markAsNetworkInstalled() async {
    final marker = await _markerPath;
    await File(marker).writeAsString('ok');
  }

  static Future<void> installFromFile(
    String sourcePath, {
    void Function(double progress)? onProgress,
  }) async {
    final destPath = await _internalModelPath;

    if (sourcePath == destPath) {
      await _registerWithFlutterGemma(destPath);
      return;
    }

    final source = File(sourcePath);
    final sourceSize = await source.length();
    final dest = File(destPath);

    final sink = dest.openWrite();
    int copied = 0;
    await for (final chunk in source.openRead()) {
      sink.add(chunk);
      copied += chunk.length;
      onProgress?.call(copied / sourceSize);
    }
    await sink.close();

    await _registerWithFlutterGemma(destPath);
  }

  /// Download from R2 (no auth). Uses background_downloader so Range headers
  /// are sent on retry — partial downloads resume instead of restarting from 0.
  static Future<void> downloadDirect({
    void Function(double progress)? onProgress,
  }) async {
    assert(gemma4.selfHostedUrl != null,
        'selfHostedUrl must be set before calling downloadDirect()');

    final task = DownloadTask(
      taskId: _taskId,
      url: gemma4.selfHostedUrl!,
      filename: gemma4.filename,
      baseDirectory: BaseDirectory.applicationDocuments,
      updates: Updates.statusAndProgress,
      allowPause: true,
      retries: 5,
    );

    final result = await FileDownloader().download(
      task,
      onProgress: onProgress,
    );

    switch (result.status) {
      case TaskStatus.complete:
        await _registerWithFlutterGemma(await _internalModelPath);
      case TaskStatus.canceled:
        throw Exception('Download cancelled');
      default:
        throw Exception('Download failed: ${result.status.name}');
    }
  }

  static Future<void> cancelDownload() async {
    await FileDownloader().cancelTasksWithIds([_taskId]);
  }

  /// HuggingFace download (coordinator only — requires HF token).
  static Future<void> downloadFromHuggingFace(
    String hfToken, {
    void Function(int progress)? onProgress,
    CancelToken? cancelToken,
  }) async {
    await FlutterGemma.installModel(
      modelType: gemma4.modelType,
      fileType: gemma4.fileType,
    )
        .fromNetwork(gemma4.hfUrl, token: hfToken)
        .withProgress((p) => onProgress?.call(p))
        .withCancelToken(cancelToken ?? CancelToken())
        .install();
  }

  static Future<void> registerExistingFile(String filePath) async {
    await FlutterGemma.installModel(
      modelType: gemma4.modelType,
      fileType: gemma4.fileType,
    ).fromFile(filePath).install();
  }

  static Future<void> _registerWithFlutterGemma(String path) async {
    await FlutterGemma.installModel(
      modelType: gemma4.modelType,
      fileType: gemma4.fileType,
    ).fromFile(path).install();
  }

  static Future<String> get displayPath async => await _internalModelPath;
}

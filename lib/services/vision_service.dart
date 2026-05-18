import 'dart:io';

// VisionService is a lightweight shim — Gemma 4 E2B handles vision natively
// when supportImage: true is set in GemmaService. This class provides
// image validation and the text-fallback path for low-memory devices.
class VisionService {
  bool get isInitialized => true; // No separate model needed

  Future<void> initialize() async {
    // No-op: vision handled by GemmaService with supportImage: true
  }

  Future<bool> validateImage(File imageFile) async {
    final stat = await imageFile.stat();
    if (stat.size < 1024) return false; // < 1 KB is likely corrupt
    if (stat.size > 10 * 1024 * 1024) return false; // > 10 MB too large
    return true;
  }

  // Text-mode fallback prompt when vision is unavailable
  String textFallbackPrompt(File imageFile) =>
      'The patient has a wound or medical condition. '
      'Please provide general first aid assessment and ask the health worker to describe what they see.';

  Future<void> dispose() async {}
}

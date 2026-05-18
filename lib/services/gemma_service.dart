import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'model_manager.dart';
import 'protocol_service.dart';

class AssessmentResult {
  final String urgency; // GREEN, YELLOW, RED
  final String whatISee; // extracted "WHAT I SEE:" section
  final List<String> steps;
  final List<String> dangerSigns;
  final String referralAdvice;
  final int followUpDays;

  const AssessmentResult({
    required this.urgency,
    required this.whatISee,
    required this.steps,
    required this.dangerSigns,
    required this.referralAdvice,
    required this.followUpDays,
  });
}

class GemmaService {
  // Singleton — survives widget rebuilds so _initialized guard actually works.
  static final GemmaService _instance = GemmaService._();
  factory GemmaService() => _instance;
  GemmaService._();

  InferenceModel? _model;
  bool _initialized = false;
  bool _supportsVision = false;

  bool get isInitialized => _initialized;
  bool get supportsVision => _supportsVision;

  void disableVision() => _supportsVision = false;

  Future<void> switchToCpu() async {
    await _model?.close();
    _model = null;
    if (_supportsVision && !Platform.isIOS) {
      try {
        _model = await FlutterGemma.getActiveModel(
          maxTokens: 4096,
          supportImage: true,
          maxNumImages: 1,
          preferredBackend: PreferredBackend.cpu,
        );
        debugPrint('GemmaService: switched to CPU vision mode');
        return;
      } catch (_) {}
    }
    _model = await FlutterGemma.getActiveModel(
      maxTokens: 4096,
      preferredBackend: PreferredBackend.cpu,
    );
    _supportsVision = false;
    debugPrint('GemmaService: switched to CPU text-only mode');
  }

  Future<bool> get modelExists async =>
      File(await ModelManager.displayPath).exists();

  // Structured output prompt — no function calling. The model outputs a fixed
  // schema that parseResult() reads directly. This avoids the bug where
  // flutter_gemma emits Gemma 4 function-call tokens as plain TextResponse
  // tokens, leaking raw JSON into the UI.
  static const String _systemPrompt =
      'You are NearCare, an offline AI health assistant for people in rural India. '
      'Assess wounds and symptoms and give step-by-step first aid guidance.\n\n'
      'ALWAYS respond in EXACTLY this format — no JSON, no brackets, plain text only:\n\n'
      'URGENCY: [GREEN or YELLOW or RED]\n\n'
      'WHAT I SEE:\n'
      '[1–2 sentences describing the visible condition]\n\n'
      'CARE STEPS:\n'
      '1. [specific action]\n'
      '2. [specific action]\n'
      '3. [specific action]\n'
      '(add steps as needed)\n\n'
      'DANGER SIGNS — go to hospital immediately if:\n'
      '- [sign]\n'
      '- [sign]\n\n'
      'FOLLOW UP IN: [number] days\n\n'
      'GREEN=minor home care. YELLOW=monitor at home, refer if worsens. '
      'RED=hospital immediately (heavy bleeding, deep wound, high fever, seizure, '
      'not waking up, difficulty breathing, snakebite, suspected fracture).\n'
      'When uncertain use higher urgency. Steps must be specific and actionable. '
      'Plain text only — no JSON, no markdown.';

  Future<void> initialize({bool tryVision = true}) async {
    if (_initialized) return;

    // Load protocol DB in parallel with model init.
    await ProtocolService().load();

    final path = await ModelManager.displayPath;
    if (await File(path).exists()) {
      await FlutterGemma.installModel(
        modelType: ModelType.gemma4,
        fileType: ModelFileType.litertlm,
      ).fromFile(path).install();
    } else {
      throw Exception('Model not found. Please download or copy the model file.');
    }

    // iOS 3 GB memory limit: model (2.4 GB) + vision encoder exceeds the cap.
    // Skip vision entirely on iOS — text-only fits comfortably.
    if (tryVision && !Platform.isIOS) {
      try {
        _model = await FlutterGemma.getActiveModel(
          maxTokens: 4096,
          supportImage: true,
          maxNumImages: 1,
        );
        _supportsVision = true;
        debugPrint('GemmaService: GPU vision model loaded');
      } catch (_) {
        try {
          _model = await FlutterGemma.getActiveModel(maxTokens: 4096);
          _supportsVision = false;
          debugPrint('GemmaService: GPU text-only model loaded');
        } catch (_) {
          _model = await FlutterGemma.getActiveModel(
            maxTokens: 4096,
            preferredBackend: PreferredBackend.cpu,
          );
          _supportsVision = false;
          debugPrint('GemmaService: CPU fallback model loaded');
        }
      }
    } else {
      try {
        _model = await FlutterGemma.getActiveModel(maxTokens: 4096);
      } catch (_) {
        _model = await FlutterGemma.getActiveModel(
          maxTokens: 4096,
          preferredBackend: PreferredBackend.cpu,
        );
        debugPrint('GemmaService: CPU fallback model loaded');
      }
      _supportsVision = false;
    }

    _initialized = true;
  }

  // No tools registered — avoids the flutter_gemma bug where Gemma 4 function
  // call tokens leak as TextResponse instead of being intercepted as FunctionCallResponse.
  Stream<String> assessStream(
    String textDescription, {
    File? imageFile,
    String? protocolContext,
  }) async* {
    if (!_initialized || _model == null) {
      throw Exception('GemmaService not initialized');
    }

    // Append protocol context to system prompt when available so the model
    // grounds its response in ASHA/MOHFW guidelines for rural India.
    final systemInstruction = protocolContext != null
        ? '$_systemPrompt\n\n$protocolContext'
        : _systemPrompt;

    final chat = await _model!.createChat(
      modelType: ModelType.gemma4,
      systemInstruction: systemInstruction,
      temperature: 0.7,
      topK: 40,
    );

    Message userMessage;
    if (_supportsVision && imageFile != null) {
      final imageBytes = await imageFile.readAsBytes();
      final imagePrompt = textDescription.trim().isNotEmpty
          ? 'The patient says: "$textDescription"\n\n'
              'Assess the wound or symptom in the image AND the description. '
              'Use the exact format from your instructions.'
          : 'Assess the wound or symptom shown in this image. '
              'Use the exact format from your instructions.';
      userMessage = Message.withImage(
        text: imagePrompt,
        imageBytes: imageBytes,
        isUser: true,
      );
    } else {
      userMessage = Message(
        text: 'Patient complaint: $textDescription\n\n'
            'Assess this condition. Use the exact format from your instructions.',
        isUser: true,
      );
    }

    await chat.addQuery(userMessage);

    await for (final response in chat.generateChatResponseAsync()) {
      if (response is TextResponse) {
        yield response.token;
      }
      // Without tools registered, FunctionCallResponse shouldn't occur.
      // If the model tries anyway, tokens are ignored here.
    }
  }

  // Simple conversational prompt — intentionally different from _systemPrompt.
  // The structured URGENCY/CARE STEPS format causes garbage output when used
  // for casual follow-up questions.
  static const String _followUpSystemPrompt =
      'You are NearCare, a helpful offline health assistant. '
      'A patient has already received a first aid assessment. '
      'Answer their follow-up question in 2-3 short sentences. '
      'Plain conversational language only. No bullet points, no headers.';

  Stream<String> followUpStream(
    String question, {
    String? assessmentSummary,
  }) async* {
    if (!_initialized || _model == null) {
      throw Exception('Model not ready');
    }

    final chat = await _model!.createChat(
      modelType: ModelType.gemma4,
      systemInstruction: _followUpSystemPrompt,
      temperature: 0.7,
      topK: 40,
    );

    final prompt = assessmentSummary != null && assessmentSummary.isNotEmpty
        ? 'Assessment: $assessmentSummary\nQuestion: $question'
        : question;

    await chat.addQuery(Message(text: prompt, isUser: true));

    await for (final response in chat.generateChatResponseAsync()) {
      if (response is TextResponse) yield response.token;
    }
  }

  AssessmentResult parseResult(String rawResponse) {
    // Strip any leaked special tokens (Gemma turn markers) or JSON artifacts
    var text = rawResponse
        .replaceAll(RegExp(r'<\|[^|>]*\|>', dotAll: true), '')
        .replaceAll(
            RegExp(r'\{[^{}]*"tool_calls"[^{}]*\}', dotAll: true), '')
        .trim();

    // Parse URGENCY:
    String urgency = 'YELLOW';
    final urgencyMatch =
        RegExp(r'URGENCY:\s*(RED|YELLOW|GREEN)', caseSensitive: false)
            .firstMatch(text);
    if (urgencyMatch != null) {
      urgency = urgencyMatch.group(1)!.toUpperCase();
    } else {
      final lower = text.toLowerCase();
      if (lower.contains('refer now') ||
          lower.contains('hospital immediately') ||
          lower.contains('refer immediately') ||
          lower.contains('go to hospital now') ||
          lower.contains('heavy bleeding')) {
        urgency = 'RED';
      } else if (lower.contains('manage at home') ||
          lower.contains('home care') ||
          lower.contains('minor')) {
        urgency = 'GREEN';
      }
    }

    // Extract "WHAT I SEE:" section
    String whatISee = '';
    final whatISeeMatch = RegExp(
      r'WHAT I SEE:\n(.*?)(?=\n\nCARE STEPS|\n\nDANGER|\n\nFOLLOW|$)',
      dotAll: true,
      caseSensitive: false,
    ).firstMatch(text);
    if (whatISeeMatch != null) {
      whatISee = whatISeeMatch.group(1)!.trim();
    }

    // Parse numbered care steps
    final stepPattern = RegExp(r'^\d+\.\s+(.+)$', multiLine: true);
    final steps = stepPattern
        .allMatches(text)
        .map((m) => m.group(1)!.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    // Parse danger signs (bullet lines under "DANGER SIGNS" section)
    final List<String> dangerSigns = [];
    final dangerSection = RegExp(
      r'DANGER SIGNS[^:\n]*:\n(.*?)(?=\n\nFOLLOW UP|\n\nFOLLOW|$)',
      dotAll: true,
      caseSensitive: false,
    ).firstMatch(text);
    if (dangerSection != null) {
      final lines = dangerSection.group(1)!.split('\n');
      for (final line in lines) {
        final trimmed = line.replaceFirst(RegExp(r'^[-•*]\s*'), '').trim();
        if (trimmed.isNotEmpty) dangerSigns.add(trimmed);
      }
    }

    // Parse "FOLLOW UP IN: X days"
    int followUpDays = urgency == 'RED' ? 0 : 3;
    final followUpMatch =
        RegExp(r'FOLLOW UP IN:\s*(\d+)', caseSensitive: false).firstMatch(text);
    if (followUpMatch != null) {
      followUpDays = int.tryParse(followUpMatch.group(1)!) ?? followUpDays;
    }

    return AssessmentResult(
      urgency: urgency,
      whatISee: whatISee,
      steps: steps,
      dangerSigns: dangerSigns,
      referralAdvice: urgency == 'RED'
          ? 'Go to hospital immediately'
          : urgency == 'YELLOW'
              ? 'Monitor at home. Go to hospital if worsens.'
              : 'Can manage at home with these steps.',
      followUpDays: followUpDays,
    );
  }

  Future<void> dispose() async {
    await _model?.close();
    _model = null;
    _initialized = false;
    _supportsVision = false;
  }
}

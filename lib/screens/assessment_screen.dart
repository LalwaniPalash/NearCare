import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/gemma_service.dart';
import '../services/history_service.dart';
import '../services/protocol_service.dart';
import '../widgets/urgency_card.dart';
import '../widgets/treatment_steps.dart';
import '../widgets/loading_animation.dart';

enum _Phase { input, analysing, done, error }

class AssessmentScreen extends StatefulWidget {
  /// Photo selected from camera/gallery. Null when user came via the
  /// "Describe Situation" text-first path.
  final File? imageFile;
  final GemmaService gemmaService;

  const AssessmentScreen({
    super.key,
    this.imageFile,
    required this.gemmaService,
  });

  @override
  State<AssessmentScreen> createState() => _AssessmentScreenState();
}

class _AssessmentScreenState extends State<AssessmentScreen> {
  _Phase _phase = _Phase.input;
  final StringBuffer _streamBuffer = StringBuffer();
  String _displayText = '';
  AssessmentResult? _result;
  String _errorMessage = '';

  final _descController = TextEditingController();
  final _followUpController = TextEditingController();
  final _scrollController = ScrollController();
  File? _attachedImage;
  bool _visionFailed = false;

  final List<({String role, String text})> _chatMessages = [];
  bool _isFollowingUp = false;

  @override
  void initState() {
    super.initState();
    _attachedImage = widget.imageFile;
  }

  @override
  void dispose() {
    _descController.dispose();
    _followUpController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  bool get _hasImage => _attachedImage != null;
  bool get _canSubmit =>
      _descController.text.trim().isNotEmpty || _hasImage;

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked != null && mounted) {
      setState(() => _attachedImage = File(picked.path));
    }
  }

  Future<void> _takePhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.camera, imageQuality: 80);
    if (picked != null && mounted) {
      setState(() => _attachedImage = File(picked.path));
    }
  }

  Future<void> _runAssessment() async {
    final text = _descController.text.trim();
    if (!_canSubmit) return;

    // Resolve protocol context from the typed description.
    final protocolContext = ProtocolService().buildContext(text);

    setState(() {
      _phase = _Phase.analysing;
      _streamBuffer.clear();
      _displayText = '';
    });

    try {
      await for (final token in widget.gemmaService.assessStream(
        text,
        imageFile: _hasImage && widget.gemmaService.supportsVision
            ? _attachedImage
            : null,
        protocolContext: protocolContext,
      )) {
        _streamBuffer.write(token);
        setState(() => _displayText = _streamBuffer.toString());
      }
      final result = widget.gemmaService.parseResult(_displayText);
      setState(() {
        _result = result;
        _phase = _Phase.done;
      });
      _saveToHistory(result);
    } catch (e) {
      // Vision failed mid-stream — disable and retry with text only.
      if (_hasImage && widget.gemmaService.supportsVision) {
        widget.gemmaService.disableVision();
        setState(() {
          _visionFailed = true;
          _streamBuffer.clear();
          _displayText = '';
        });
        await _retryTextOnly(text, protocolContext);
      } else {
        setState(() {
          _errorMessage = e.toString();
          _phase = _Phase.error;
        });
      }
    }
  }

  Future<void> _retryTextOnly(String text, String? protocolContext) async {
    try {
      await for (final token in widget.gemmaService.assessStream(
        text,
        protocolContext: protocolContext,
      )) {
        _streamBuffer.write(token);
        setState(() => _displayText = _streamBuffer.toString());
      }
      final result = widget.gemmaService.parseResult(_displayText);
      setState(() {
        _result = result;
        _phase = _Phase.done;
      });
      _saveToHistory(result);
    } catch (e) {
      setState(() {
        _errorMessage = e.toString();
        _phase = _Phase.error;
      });
    }
  }

  void _saveToHistory(AssessmentResult result) {
    HistoryService().save(HistoryEntry.fromResult(
      result: result,
      description: _descController.text,
      imagePath: _attachedImage?.path,
    ));
  }

  Future<void> _sendFollowUp() async {
    final question = _followUpController.text.trim();
    if (question.isEmpty || _isFollowingUp) return;
    _followUpController.clear();

    final followUpBuffer = StringBuffer();
    setState(() {
      _chatMessages.add((role: 'user', text: question));
      _chatMessages.add((role: 'assistant', text: ''));
      _isFollowingUp = true;
    });
    _scrollToBottom();

    // Pass only a short summary — the full _displayText uses the structured
    // assessment format which causes garbled output in the follow-up session.
    final summary = _result != null
        ? 'Urgency ${_result!.urgency}. ${_result!.whatISee}'
        : null;

    try {
      await for (final token in widget.gemmaService.followUpStream(
        question,
        assessmentSummary: summary,
      )) {
        followUpBuffer.write(token);
        setState(() {
          _chatMessages[_chatMessages.length - 1] =
              (role: 'assistant', text: followUpBuffer.toString());
        });
        _scrollToBottom();
      }
    } catch (e) {
      setState(() {
        _chatMessages[_chatMessages.length - 1] =
            (role: 'assistant', text: 'Could not get a response. Please try again.');
      });
      debugPrint('followUpStream error: $e');
    } finally {
      setState(() => _isFollowingUp = false);
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String get _streamingStage {
    if (_displayText.contains('FOLLOW UP')) return 'finalizing';
    if (_displayText.contains('DANGER SIGNS')) return 'danger';
    if (_displayText.contains('CARE STEPS')) return 'care_steps';
    if (_displayText.contains('WHAT I SEE') || _displayText.contains('URGENCY')) {
      return 'assessment';
    }
    return _hasImage && widget.gemmaService.supportsVision ? 'vision' : 'reasoning';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('Assessment', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF1565C0),
        foregroundColor: Colors.white,
      ),
      body: switch (_phase) {
        _Phase.input => _buildInputPanel(),
        _Phase.analysing => _buildAnalysing(),
        _Phase.done => _buildResult(),
        _Phase.error => _buildError(),
      },
    );
  }

  // ── Input panel ────────────────────────────────────────────────────────────

  Widget _buildInputPanel() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image area
          _buildImageArea(),
          const SizedBox(height: 20),

          // Text description
          const Text(
            'Describe what is happening',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            _hasImage
                ? 'Add details to help the AI — e.g. how long, any pain, patient age.'
                : 'Describe the symptom or emergency in detail. You can also attach a photo.',
            style: const TextStyle(fontSize: 13, color: Colors.grey),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _descController,
            maxLines: 5,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: _hasImage
                  ? 'e.g. Wound is 3 cm long, bleeding for 10 minutes, patient is 8 years old...'
                  : 'e.g. Someone is having a seizure, unresponsive for 2 minutes... '
                    'or: back acne for 3 months, tried online medicines, no improvement...',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              filled: true,
              fillColor: Colors.white,
            ),
            onChanged: (_) => setState(() {}),
          ),

          if (_visionFailed) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.amber, size: 16),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Photo analysis failed — your description will be used instead.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 20),

          // Submit button
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton.icon(
              onPressed: _canSubmit ? _runAssessment : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1565C0),
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.grey.shade300,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.medical_services, size: 22),
              label: const Text('Get Care Plan',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              'Powered by Gemma 4 • All on-device • No internet needed',
              style: TextStyle(fontSize: 11, color: Colors.grey[400]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageArea() {
    if (_hasImage) {
      return Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.file(
              _attachedImage!,
              width: double.infinity,
              height: 200,
              fit: BoxFit.cover,
            ),
          ),
          Positioned(
            top: 8,
            right: 8,
            child: Row(
              children: [
                _ImageActionChip(
                  icon: Icons.camera_alt,
                  label: 'Retake',
                  onTap: _takePhoto,
                ),
                const SizedBox(width: 6),
                _ImageActionChip(
                  icon: Icons.close,
                  label: 'Remove',
                  onTap: () => setState(() => _attachedImage = null),
                ),
              ],
            ),
          ),
        ],
      );
    }

    // No image — show attach options
    return Container(
      width: double.infinity,
      height: 130,
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.blue.shade200, style: BorderStyle.solid),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _AttachButton(
            icon: Icons.camera_alt,
            label: 'Camera',
            onTap: _takePhoto,
          ),
          const SizedBox(width: 24),
          _AttachButton(
            icon: Icons.photo_library,
            label: 'Gallery',
            onTap: _pickImage,
          ),
        ],
      ),
    );
  }

  // ── Loading / result / error ───────────────────────────────────────────────

  Widget _buildAnalysing() {
    return LoadingAnimation(stage: _streamingStage);
  }

  Widget _buildResult() {
    final result = _result!;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            controller: _scrollController,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_hasImage)
                  SizedBox(
                    height: 160,
                    width: double.infinity,
                    child: Image.file(_attachedImage!, fit: BoxFit.cover),
                  ),
                UrgencyCard(
                  urgency: result.urgency,
                  title: result.referralAdvice,
                  subtitle: result.followUpDays > 0
                      ? 'Follow up in ${result.followUpDays} days'
                      : '',
                ),
                if (result.whatISee.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    child: Text(result.whatISee,
                        style: const TextStyle(fontSize: 15, color: Colors.black87)),
                  ),
                if (result.steps.isNotEmpty)
                  TreatmentSteps(steps: result.steps)
                else
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_displayText, style: const TextStyle(fontSize: 15)),
                  ),
                if (result.dangerSigns.isNotEmpty) _buildDangerSigns(result.dangerSigns),
                const SizedBox(height: 24),
                _buildActions(result.urgency),
                if (_chatMessages.isNotEmpty) _buildChatThread(),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
        _buildFollowUpBar(),
      ],
    );
  }

  Widget _buildChatThread() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(height: 32),
          const Row(
            children: [
              Icon(Icons.chat_bubble_outline, size: 15, color: Colors.grey),
              SizedBox(width: 6),
              Text('Follow-up',
                  style: TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w600, letterSpacing: 0.5)),
            ],
          ),
          const SizedBox(height: 10),
          ..._chatMessages.map(_buildChatBubble),
          if (_isFollowingUp)
            const Padding(
              padding: EdgeInsets.only(top: 6, left: 4),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1565C0)),
                  ),
                  SizedBox(width: 8),
                  Text('Thinking...', style: TextStyle(fontSize: 13, color: Colors.grey)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildChatBubble(({String role, String text}) msg) {
    final isUser = msg.role == 'user';
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        decoration: BoxDecoration(
          color: isUser ? const Color(0xFF1565C0) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: isUser ? null : Border.all(color: Colors.grey.shade200),
        ),
        child: Text(
          msg.text,
          style: TextStyle(
            fontSize: 14,
            color: isUser ? Colors.white : Colors.black87,
            height: 1.4,
          ),
        ),
      ),
    );
  }

  Widget _buildFollowUpBar() {
    return Container(
      padding: EdgeInsets.fromLTRB(
          12, 8, 12, MediaQuery.of(context).padding.bottom + 8),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _followUpController,
              decoration: InputDecoration(
                hintText: 'Ask a follow-up question...',
                hintStyle: const TextStyle(fontSize: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                filled: true,
                fillColor: Colors.grey.shade50,
              ),
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              maxLines: 3,
              minLines: 1,
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            onPressed: _followUpController.text.trim().isNotEmpty && !_isFollowingUp
                ? _sendFollowUp
                : null,
            icon: const Icon(Icons.send_rounded),
            style: IconButton.styleFrom(
              backgroundColor: _followUpController.text.trim().isNotEmpty && !_isFollowingUp
                  ? const Color(0xFF1565C0)
                  : Colors.grey.shade200,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDangerSigns(List<String> signs) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red, size: 18),
            SizedBox(width: 6),
            Text('Go to hospital if you see:',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Colors.red)),
          ]),
          const SizedBox(height: 8),
          ...signs.map((sign) => Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('• ',
                        style: TextStyle(color: Colors.red, fontSize: 13)),
                    Expanded(
                        child: Text(sign,
                            style: const TextStyle(fontSize: 13))),
                  ],
                ),
              )),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 64, color: Colors.red),
            const SizedBox(height: 16),
            const Text('Assessment failed',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(_errorMessage,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => setState(() => _phase = _Phase.input),
              child: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActions(String urgency) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          if (urgency == 'RED') ...[
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => launchUrl(Uri(scheme: 'tel', path: '108')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFD32F2F),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                icon: const Icon(Icons.phone),
                label: const Text('Call Ambulance — 108',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.pop(context),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              icon: const Icon(Icons.add_circle_outline),
              label: const Text('New Assessment',
                  style: TextStyle(fontSize: 16)),
            ),
          ),
        ],
      ),
    );
  }
}

class _AttachButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _AttachButton(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: const Color(0xFF1565C0), size: 32),
            const SizedBox(height: 6),
            Text(label,
                style: const TextStyle(
                    color: Color(0xFF1565C0),
                    fontWeight: FontWeight.w600,
                    fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

class _ImageActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ImageActionChip(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 14),
            const SizedBox(width: 4),
            Text(label,
                style: const TextStyle(color: Colors.white, fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

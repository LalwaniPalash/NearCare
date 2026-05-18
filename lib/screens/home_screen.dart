import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../services/gemma_service.dart';
import 'assessment_screen.dart';
import 'history_screen.dart';
import 'protocols_screen.dart';

class HomeScreen extends StatefulWidget {
  final GemmaService gemmaService;

  const HomeScreen({super.key, required this.gemmaService});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _modelReady = false;
  String _status = 'Initialising AI model...';
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    if (widget.gemmaService.isInitialized) {
      // Already loaded (e.g. rebuilt without Activity recreation) — skip loading.
      _modelReady = true;
      // Still recover any camera image that was lost during Activity recreation.
      _recoverLostData();
    } else {
      _loadModel();
    }
  }

  Future<void> _loadModel() async {
    try {
      setState(() {
        _status = 'Loading Gemma 4 on device...';
        _hasError = false;
      });

      await widget.gemmaService.initialize();

      setState(() {
        _modelReady = true;
        _status = 'Ready';
      });

      // After load, recover any camera image lost during Android Activity recreation.
      await _recoverLostData();
    } catch (e) {
      setState(() {
        _hasError = true;
        _status = 'Model not found. Please go back and download or copy the model file.';
      });
    }
  }

  /// Recovers a camera/gallery image that was captured before Android killed
  /// the Flutter Activity (e.g. while the camera was open). Without this the
  /// picked file is silently lost and the user lands back on the home screen.
  Future<void> _recoverLostData() async {
    if (!mounted) return;
    try {
      final response = await ImagePicker().retrieveLostData();
      if (response.isEmpty || !mounted) return;
      if (response.file != null) {
        _navigate(File(response.file!.path));
      }
    } catch (_) {
      // retrieveLostData is best-effort; ignore errors.
    }
  }

  Future<void> _takePicture() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.camera,
      imageQuality: 80,
      maxWidth: 1024,
      maxHeight: 1024,
    );
    if (picked == null || !mounted) return;
    _navigate(File(picked.path));
  }

  Future<void> _pickFromGallery() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 80,
      maxWidth: 1024,
      maxHeight: 1024,
    );
    if (picked == null || !mounted) return;
    _navigate(File(picked.path));
  }

  void _navigate(File imageFile) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AssessmentScreen(
          imageFile: imageFile,
          gemmaService: widget.gemmaService,
        ),
      ),
    );
  }

  void _describeEmergency() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AssessmentScreen(
          gemmaService: widget.gemmaService,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: _modelReady
                  ? _buildReadyContent()
                  : _buildLoadingContent(),
            ),
            _buildFooter(),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      decoration: const BoxDecoration(
        color: Color(0xFF1565C0),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.health_and_safety, color: Colors.white, size: 32),
              const SizedBox(width: 12),
              const Text(
                'NearCare',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const HistoryScreen()),
                ),
                icon: const Icon(Icons.history, color: Colors.white, size: 24),
                tooltip: 'Past Assessments',
              ),
              IconButton(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ProtocolsScreen()),
                ),
                icon: const Icon(Icons.menu_book, color: Colors.white, size: 24),
                tooltip: 'Health Directory',
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.wifi_off, color: Colors.white, size: 14),
                    SizedBox(width: 4),
                    Text('Offline', style: TextStyle(color: Colors.white, fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Offline Health Assistant for Rural India',
            style: TextStyle(color: Colors.white70, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingContent() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!_hasError)
              const CircularProgressIndicator(color: Color(0xFF1565C0))
            else
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 24),
            Text(
              _status,
              style: const TextStyle(fontSize: 15),
              textAlign: TextAlign.center,
            ),
            if (_hasError) ...[
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _loadModel,
                child: const Text('Retry'),
              ),
            ] else ...[
              const SizedBox(height: 12),
              const Text(
                'Running Gemma 4 fully on your phone.\nNo internet needed.',
                style: TextStyle(fontSize: 13, color: Colors.grey),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildReadyContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const SizedBox(height: 12),
          const Text(
            'Get a care plan — photo, text, or both',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          const Text(
            'Photo a wound, describe an emergency, or combine both.\nAll on-device — works without internet.',
            style: TextStyle(fontSize: 14, color: Colors.grey),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          _buildActionButton(
            icon: Icons.camera_alt,
            label: 'Take Photo',
            color: const Color(0xFF1565C0),
            onTap: _takePicture,
          ),
          const SizedBox(height: 16),
          _buildActionButton(
            icon: Icons.photo_library,
            label: 'Choose from Gallery',
            color: const Color(0xFF2E7D32),
            onTap: _pickFromGallery,
          ),
          const SizedBox(height: 16),
          _buildActionButton(
            icon: Icons.edit_note,
            label: 'Describe Situation',
            color: const Color(0xFF6A1B9A),
            onTap: _describeEmergency,
          ),
          const SizedBox(height: 32),
          _buildInfoCard(),
        ],
      ),
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return SizedBox(
      width: double.infinity,
      height: 64,
      child: ElevatedButton.icon(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          elevation: 2,
        ),
        icon: Icon(icon, size: 28),
        label: Text(label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
      ),
    );
  }

  Widget _buildInfoCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.info_outline, color: Color(0xFF1565C0), size: 20),
              SizedBox(width: 8),
              Text(
                'How it works',
                style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1565C0)),
              ),
            ],
          ),
          SizedBox(height: 8),
          Text(
            '1. Photo a wound — or type what is happening\n'
            '2. Gemma 4 AI runs on your phone (offline)\n'
            '3. Get step-by-step care instructions\n'
            '4. See urgency — Green, Yellow, or Red',
            style: TextStyle(fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _buildFooter() {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Text(
        'Based on MOHFW health guidelines • Powered by Gemma 4 • All on-device',
        style: TextStyle(fontSize: 11, color: Colors.grey[500]),
        textAlign: TextAlign.center,
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import '../services/model_manager.dart';
import '../services/gemma_service.dart';
import 'home_screen.dart';

enum _SetupState {
  checking,
  notInstalled,
  downloading,
  copying,
  ready,
  error,
}

class ModelSetupScreen extends StatefulWidget {
  const ModelSetupScreen({super.key});

  @override
  State<ModelSetupScreen> createState() => _ModelSetupScreenState();
}

class _ModelSetupScreenState extends State<ModelSetupScreen> {
  _SetupState _state = _SetupState.checking;
  String _statusMessage = '';
  double _progress = 0;
  String _errorMessage = '';
  bool _showCoordinatorTools = false;

  final _tokenController = TextEditingController();
  bool _tokenObscured = true;
  // CancelToken only used for the HuggingFace path; direct download uses
  // background_downloader's own cancel mechanism.
  CancelToken? _cancelToken;

  @override
  void initState() {
    super.initState();
    _checkModel();
  }

  @override
  void dispose() {
    _tokenController.dispose();
    _cancelToken?.cancel('screen disposed');
    super.dispose();
  }

  Future<void> _checkModel() async {
    setState(() => _state = _SetupState.checking);
    final exists = await ModelManager.isInstalled();
    if (exists) {
      await _registerAndLaunch(await ModelManager.displayPath);
    } else {
      setState(() => _state = _SetupState.notInstalled);
    }
  }

  Future<void> _registerAndLaunch(String path) async {
    setState(() {
      _state = _SetupState.copying;
      _statusMessage = 'Setting up...';
      _progress = 1.0;
    });
    try {
      await ModelManager.registerExistingFile(path);
      setState(() {
        _state = _SetupState.ready;
        _statusMessage = 'Model ready';
      });
    } catch (e) {
      setState(() {
        _state = _SetupState.error;
        _errorMessage = 'Failed to register model: $e';
      });
    }
  }

  Future<void> _downloadDirect() async {
    setState(() {
      _state = _SetupState.downloading;
      _progress = 0;
      _statusMessage = 'Starting download...';
    });
    try {
      await ModelManager.downloadDirect(
        onProgress: (p) {
          if (mounted) {
            setState(() {
              _progress = p;
              final downloaded =
                  (p * ModelManager.gemma4.sizeGb).toStringAsFixed(2);
              _statusMessage =
                  '$downloaded of ${ModelManager.gemma4.sizeGb} GB  (${(p * 100).toStringAsFixed(0)}%)';
            });
          }
        },
      );
      await ModelManager.markAsNetworkInstalled();
      setState(() {
        _state = _SetupState.ready;
        _statusMessage = 'Download complete';
        _progress = 1.0;
      });
    } catch (e) {
      final cancelled = e.toString().toLowerCase().contains('cancel');
      setState(() {
        _state = cancelled ? _SetupState.notInstalled : _SetupState.error;
        if (!cancelled) _errorMessage = 'Download failed: $e';
        _progress = 0;
      });
    }
  }

  Future<void> _downloadFromHuggingFace() async {
    final token = _tokenController.text.trim();
    if (token.isEmpty || !token.startsWith('hf_')) {
      _showSnack('Enter a valid HuggingFace token (starts with hf_)');
      return;
    }

    _cancelToken = CancelToken();
    setState(() {
      _state = _SetupState.downloading;
      _progress = 0;
      _statusMessage = 'Starting download...';
    });

    try {
      await ModelManager.downloadFromHuggingFace(
        token,
        cancelToken: _cancelToken,
        onProgress: (p) {
          if (mounted) {
            setState(() {
              _progress = p / 100.0;
              final downloaded =
                  (p / 100.0 * ModelManager.gemma4.sizeGb).toStringAsFixed(2);
              _statusMessage =
                  '$downloaded of ${ModelManager.gemma4.sizeGb} GB  ($p%)';
            });
          }
        },
      );
      await ModelManager.markAsNetworkInstalled();
      setState(() {
        _state = _SetupState.ready;
        _statusMessage = 'Download complete';
        _progress = 1.0;
      });
    } catch (e) {
      final cancelled =
          e.toString().toLowerCase().contains('cancel');
      setState(() {
        _state = _SetupState.notInstalled;
        if (!cancelled) {
          _errorMessage =
              'Download failed: $e\n\nCheck your token and internet connection.';
          _state = _SetupState.error;
        }
      });
    }
  }

  Future<void> _cancelDownload() async {
    // Cancel both paths: background_downloader (direct) and CancelToken (HF)
    await ModelManager.cancelDownload();
    _cancelToken?.cancel('User cancelled');
    setState(() {
      _state = _SetupState.notInstalled;
      _progress = 0;
    });
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.any, // litertlm is non-standard MIME — show all files
      dialogTitle: 'Select ${ModelManager.gemma4.filename}',
    );
    if (result == null || result.files.single.path == null) return;

    final sourcePath = result.files.single.path!;
    if (!sourcePath.endsWith('.litertlm')) {
      _showSnack('Please select a .litertlm file');
      return;
    }

    setState(() {
      _state = _SetupState.copying;
      _progress = 0;
      _statusMessage = 'Copying model...';
    });

    try {
      await ModelManager.installFromFile(
        sourcePath,
        onProgress: (p) {
          if (mounted) {
            setState(() {
              _progress = p;
              final gb = (p * ModelManager.gemma4.sizeGb).toStringAsFixed(2);
              _statusMessage = '$gb of ${ModelManager.gemma4.sizeGb} GB';
            });
          }
        },
      );
      setState(() {
        _state = _SetupState.ready;
        _progress = 1.0;
        _statusMessage = 'Model ready';
      });
    } catch (e) {
      setState(() {
        _state = _SetupState.error;
        _errorMessage = 'Copy failed: $e';
      });
    }
  }

  void _showSnack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  void _launchApp() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
          builder: (_) => HomeScreen(gemmaService: GemmaService())),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: _state == _SetupState.checking
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 24),
                    _buildHeader(),
                    const SizedBox(height: 32),
                    _buildBody(),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.health_and_safety, color: Color(0xFF1565C0), size: 40),
            SizedBox(width: 12),
            Text(
              'NearCare',
              style: TextStyle(
                fontSize: 32,
                fontWeight: FontWeight.bold,
                color: Color(0xFF1565C0),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _state == _SetupState.ready
              ? 'Ready to use'
              : 'One-time setup needed',
          style: TextStyle(fontSize: 16, color: Colors.grey[600]),
        ),
      ],
    );
  }

  Widget _buildBody() {
    return switch (_state) {
      _SetupState.checking => const SizedBox.shrink(),
      _SetupState.notInstalled => _buildNotInstalled(),
      _SetupState.downloading => _buildProgress(label: 'Downloading model'),
      _SetupState.copying => _buildProgress(label: 'Setting up model'),
      _SetupState.ready => _buildReady(),
      _SetupState.error => _buildError(),
    };
  }

  Widget _buildNotInstalled() {
    final canSelfDownload = ModelManager.gemma4.canDownloadWithoutToken;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // If self-hosted URL is set: show one-tap download for ASHA workers
        if (canSelfDownload) ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Download NearCare AI',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                ),
                const SizedBox(height: 6),
                Text(
                  '${ModelManager.gemma4.sizeGb} GB • Needs WiFi or mobile data • Downloads once, works offline forever.',
                  style: TextStyle(fontSize: 13, color: Colors.grey[700]),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _downloadDirect,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1565C0),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: const Icon(Icons.download, size: 24),
                    label: const Text('Download AI Model',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ] else ...[
          // No self-hosted URL: coordinator message for end users
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.orange.shade200),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.info_outline, color: Colors.orange, size: 28),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AI model not found',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16),
                      ),
                      SizedBox(height: 6),
                      Text(
                        'The NearCare AI needs to be loaded once before use.\n\n'
                        'Contact your health coordinator to set this up.',
                        style: TextStyle(fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
        ],

        const SizedBox(height: 24),

        // Coordinator tools — collapsed by default
        GestureDetector(
          onTap: () => setState(
              () => _showCoordinatorTools = !_showCoordinatorTools),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.grey.shade200,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Icon(Icons.admin_panel_settings,
                    size: 20, color: Colors.grey),
                const SizedBox(width: 8),
                const Text(
                  'Coordinator / Developer Setup',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.grey),
                ),
                const Spacer(),
                Icon(
                  _showCoordinatorTools
                      ? Icons.expand_less
                      : Icons.expand_more,
                  color: Colors.grey,
                ),
              ],
            ),
          ),
        ),

        if (_showCoordinatorTools) ...[
          const SizedBox(height: 12),
          _buildCoordinatorPanel(),
        ],
      ],
    );
  }

  Widget _buildCoordinatorPanel() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Install model on this device',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          const SizedBox(height: 4),
          Text(
            'Do this once. ASHA workers will never need to do this.',
            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
          ),
          const SizedBox(height: 20),

          // Option A: File picker
          _buildCoordOption(
            icon: Icons.folder_open,
            iconColor: const Color(0xFF2E7D32),
            title: 'Load from this device',
            subtitle: 'Model file already transferred via USB / file manager',
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _pickFile,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2E7D32),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.folder_open),
                  label: const Text('Browse for .litertlm file'),
                ),
              ),
            ),
          ),

          const Divider(height: 32),

          // Option B: HuggingFace download
          _buildCoordOption(
            icon: Icons.cloud_download,
            iconColor: const Color(0xFF1565C0),
            title: 'Download from HuggingFace',
            subtitle:
                '2.58 GB • Requires internet + HF account with Gemma license accepted',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                TextField(
                  controller: _tokenController,
                  obscureText: _tokenObscured,
                  decoration: InputDecoration(
                    labelText: 'HuggingFace Access Token',
                    hintText: 'hf_xxxxxxxxxxxx',
                    border: const OutlineInputBorder(),
                    isDense: true,
                    suffixIcon: IconButton(
                      icon: Icon(_tokenObscured
                          ? Icons.visibility
                          : Icons.visibility_off),
                      onPressed: () => setState(
                          () => _tokenObscured = !_tokenObscured),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _downloadFromHuggingFace,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF1565C0),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    icon: const Icon(Icons.download),
                    label: const Text('Download Gemma 4 E2B'),
                  ),
                ),
              ],
            ),
          ),

          const Divider(height: 32),

          // Option C: ADB instructions
          _buildCoordOption(
            icon: Icons.terminal,
            iconColor: Colors.grey[700]!,
            title: 'ADB push (fastest for bulk setup)',
            subtitle: 'Transfer via USB from computer',
            child: FutureBuilder<String>(
              future: ModelManager.displayPath,
              builder: (context, snap) {
                final destPath = snap.data ?? '…';
                final cmd =
                    'adb push gemma-4-E2B-it.litertlm "$destPath"';
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 12),
                    _CodeBlock(cmd),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _checkModel,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Check again after push'),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCoordOption({
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: iconColor, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 14)),
                  Text(subtitle,
                      style:
                          TextStyle(fontSize: 11, color: Colors.grey[600])),
                ],
              ),
            ),
          ],
        ),
        child,
      ],
    );
  }

  Widget _buildProgress({required String label}) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Column(
        children: [
          const CircularProgressIndicator(color: Color(0xFF1565C0)),
          const SizedBox(height: 20),
          Text(label,
              style: const TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          Text(_statusMessage,
              style: const TextStyle(fontSize: 14),
              textAlign: TextAlign.center),
          const SizedBox(height: 20),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: _progress > 0 ? _progress : null,
              minHeight: 10,
              backgroundColor: Colors.blue.shade100,
              valueColor:
                  const AlwaysStoppedAnimation(Color(0xFF1565C0)),
            ),
          ),
          if (_progress > 0) ...[
            const SizedBox(height: 8),
            Text(
              '${(_progress * 100).toStringAsFixed(0)}%',
              style: const TextStyle(
                  fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ],
          if (_state == _SetupState.downloading) ...[
            const SizedBox(height: 16),
            TextButton.icon(
              onPressed: () => _cancelDownload(),
              icon: const Icon(Icons.cancel, color: Colors.red),
              label: const Text('Cancel',
                  style: TextStyle(color: Colors.red)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReady() {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.green.shade300, width: 1.5),
      ),
      child: Column(
        children: [
          const Icon(Icons.check_circle, size: 72, color: Colors.green),
          const SizedBox(height: 16),
          const Text(
            'NearCare is ready',
            style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Colors.green),
          ),
          const SizedBox(height: 8),
          const Text(
            'Gemma 4 AI is on this phone.\nWorks completely offline.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, color: Colors.black87),
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _launchApp,
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              icon: const Icon(Icons.health_and_safety, size: 26),
              label: const Text('Open NearCare',
                  style: TextStyle(
                      fontSize: 18, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Column(
        children: [
          const Icon(Icons.error_outline, size: 48, color: Colors.red),
          const SizedBox(height: 16),
          Text(_errorMessage,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14)),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () => setState(() {
              _state = _SetupState.notInstalled;
              _errorMessage = '';
            }),
            child: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}

class _CodeBlock extends StatelessWidget {
  final String code;
  const _CodeBlock(this.code);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.grey.shade900,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              code,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: Colors.greenAccent,
              ),
            ),
          ),
          GestureDetector(
            onTap: () => Clipboard.setData(ClipboardData(text: code)),
            child: const Icon(Icons.copy, color: Colors.white54, size: 16),
          ),
        ],
      ),
    );
  }
}

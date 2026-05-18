import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'services/gemma_service.dart';
import 'services/model_manager.dart';
import 'data/database.dart';
import 'screens/model_setup_screen.dart';
import 'screens/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const NearCareApp());
}

class NearCareApp extends StatelessWidget {
  const NearCareApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NearCare',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1565C0),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      home: const _AppStartup(),
    );
  }
}

/// Runs heavy async init inside the widget tree so runApp() is never blocked.
/// White/black screen is eliminated because Flutter renders a spinner immediately.
class _AppStartup extends StatefulWidget {
  const _AppStartup();

  @override
  State<_AppStartup> createState() => _AppStartupState();
}

class _AppStartupState extends State<_AppStartup> {
  late final Future<bool> _initFuture;

  @override
  void initState() {
    super.initState();
    _initFuture = _init();
  }

  Future<bool> _init() async {
    try {
      await FlutterGemma.initialize();
      await ProtocolDatabase.db; // pre-warm SQLite
    } catch (e) {
      debugPrint('NearCare startup error (non-fatal): $e');
    }
    try {
      return await ModelManager.isInstalled();
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _initFuture,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Scaffold(
            backgroundColor: Color(0xFFF5F5F5),
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(color: Color(0xFF1565C0)),
                  SizedBox(height: 24),
                  Text(
                    'Starting NearCare…',
                    style: TextStyle(fontSize: 15, color: Colors.grey),
                  ),
                ],
              ),
            ),
          );
        }
        final modelReady = snapshot.data!;
        return modelReady
            ? HomeScreen(gemmaService: GemmaService())
            : const ModelSetupScreen();
      },
    );
  }
}

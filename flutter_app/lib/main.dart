import 'package:flutter/material.dart';

import 'screens/camera_screen.dart';
import 'screens/home_screen.dart';
import 'screens/plates_screen.dart';
import 'screens/scanner_screen.dart';
import 'screens/walk_scan_screen.dart';

import 'services/plate_recognition_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AnprApp());
}

class AnprApp extends StatelessWidget {
  const AnprApp({super.key});

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFF174A72);

    return MaterialApp(
      title: 'ANPR Mobile',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: primaryColor,
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF5F7FA),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF5F7FA),
          foregroundColor: Color(0xFF172B4D),
          centerTitle: false,
          elevation: 0,
        ),
      ),
      home: MainNavigation(recognitionService: HttpPlateRecognitionService()),
    );
  }
}

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key, required this.recognitionService});

  final PlateRecognitionService recognitionService;

  @override
  State<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends State<MainNavigation> {
  int _selectedIndex = 0;

  void _selectTab(int index) {
    setState(() {
      _selectedIndex = index;
    });
  }

  void _openPlates() {
    Navigator.of(context).popUntil((route) => route.isFirst);
    _selectTab(2);
  }

  void _openSingleCapture() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CameraScreen(
          recognitionService: widget.recognitionService,
          onOpenPlates: _openPlates,
        ),
      ),
    );
  }

  void _openWalkScan() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => WalkScanScreen(
          recognitionService: widget.recognitionService,
          onOpenPlates: _openPlates,
        ),
      ),
    );
  }

  Widget _buildPage() {
    switch (_selectedIndex) {
      case 0:
        return HomeScreen(
          onOpenScanner: _openSingleCapture,
          onOpenWalkScan: _openWalkScan,
          onOpenPlates: _openPlates,
          recognitionService: widget.recognitionService,
        );

      case 1:
        return ScannerScreen(
          onOpenSingleCapture: _openSingleCapture,
          onOpenWalkScan: _openWalkScan,
        );

      case 2:
        return const PlatesScreen();

      default:
        return HomeScreen(
          onOpenScanner: _openSingleCapture,
          onOpenWalkScan: _openWalkScan,
          onOpenPlates: _openPlates,
          recognitionService: widget.recognitionService,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: _buildPage()),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _selectTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Início',
          ),
          NavigationDestination(
            icon: Icon(Icons.document_scanner_outlined),
            selectedIcon: Icon(Icons.document_scanner),
            label: 'Scanner',
          ),
          NavigationDestination(
            icon: Icon(Icons.directions_car_outlined),
            selectedIcon: Icon(Icons.directions_car),
            label: 'Placas',
          ),
        ],
      ),
    );
  }
}

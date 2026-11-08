import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'screens/camera_screen.dart';
import 'screens/plates_screen.dart';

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

      home: const MainNavigation(),
    );
  }
}

class MainNavigation extends StatefulWidget {
  const MainNavigation({super.key});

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

  Widget _buildPage() {
    switch (_selectedIndex) {
      case 0:
        return HomeScreen(onOpenScanner: () => _selectTab(1));

      case 1:
        return const CameraScreen();

      case 2:
        return const PlatesScreen();

      default:
        return HomeScreen(onOpenScanner: () => _selectTab(1));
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

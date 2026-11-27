import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ar_angle_page.dart';
import 'level_page.dart';
import 'protractor_page.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // The level turns its own readout, so the UI itself stays in portrait.
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Draw behind the status and navigation bars.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
    ),
  );
  runApp(const MeasureApp());
}

class MeasureApp extends StatelessWidget {
  const MeasureApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Measure',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: buildTheme(),
      darkTheme: buildTheme(),
      home: const HomePage(),
    );
  }
}

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    // Only the visible tab is built, so the camera and AR session are
    // released when you switch away from them.
    final body = switch (_tab) {
      0 => const LevelPage(),
      1 => const ProtractorPage(),
      _ => const ArAnglePage(),
    };
    return Scaffold(
      // Content runs under the floating tab bar, so the camera fills the screen.
      extendBody: true,
      // No cross-fade: the Protractor and AR tabs both hold the camera and
      // can't have it open at the same time.
      body: body,
      bottomNavigationBar: GlassNavBar(
        // Level has a plain background, so skip the costly blur there.
        blur: _tab != 0,
        index: _tab,
        onSelect: (i) => setState(() => _tab = i),
        items: const [
          (Icons.straighten_rounded, 'Level'),
          (Icons.architecture_rounded, 'Protractor'),
          (Icons.view_in_ar_rounded, 'AR'),
        ],
      ),
    );
  }
}

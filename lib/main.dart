import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game/hud.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const SporeHollowApp());
}

class SporeHollowApp extends StatelessWidget {
  const SporeHollowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sporehollow',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(scaffoldBackgroundColor: const Color(0xFF26331A)),
      home: const Scaffold(body: GameView()),
    );
  }
}

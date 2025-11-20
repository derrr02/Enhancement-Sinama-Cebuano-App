import 'package:flutter/material.dart';
import 'UI/home_screen.dart';
import 'data/word_database.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await WordDatabase.instance.database;
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    const creamBackground = Color(0xFFF7F2E7);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Sinama Translator',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFFE2A24C)),
        scaffoldBackgroundColor: creamBackground,
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}

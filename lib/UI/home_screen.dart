import 'package:flutter/material.dart';
import 'translation_screen.dart';
import 'help_dialog.dart';
import 'app_drawer.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Palette
    const mustard = Color(0xFFE2A24C);
    const tealDark = Color(0xFF0F7F7A);
    const pillBrown = Color(0xFFB9785F);

    return Scaffold(
      drawer: const AppDrawer(),
      body: Column(
        children: [
          // Top header with rounded bottom corners
          Container(
            height: 200,
            decoration: const BoxDecoration(
              color: mustard,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(32),
                bottomRight: Radius.circular(32),
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Builder(
                          builder: (BuildContext context) {
                            return IconButton(
                              icon: const Icon(Icons.menu, color: Colors.white, size: 28),
                              onPressed: () {
                                Scaffold.of(context).openDrawer();
                              },
                            );
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.help_outline, color: tealDark, size: 28),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) => const HelpScreen(),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    const Spacer(),
                    // SINAMA title in header with logo
                    Stack(
                      children: [
                        // Logo positioned to the far left
                        Positioned(
                          left: 5,
                          top: 0,
                          child: Container(
                            width: 55,
                            height: 55,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.transparent,
                            ),
                            child: ClipOval(
                              child: Transform.scale(
                                scale: 1.3,
                                child: Image.asset(
                                  'assets/images/logo.png',
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) {
                                    return const SizedBox(width: 55, height: 55);
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Centered text
                        Center(
                          child: Column(
                            children: const [
                              Text(
                                'SINAMA',
                                style: TextStyle(
                                  color: tealDark,
                                  fontWeight: FontWeight.w900,
                                  fontSize: 40,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    Transform.translate(
                      offset: const Offset(0, -2),
                      child: const Text(
                        'Translator App',
                        style: TextStyle(
                          color: Colors.black,
                          fontStyle: FontStyle.italic,
                          fontWeight: FontWeight.w600,
                          fontSize: 22,
                          letterSpacing: 1.2,
                          height: 0.01,
                          fontFamily: 'cursive',
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ),

          // Middle content with button
          Expanded(
            child: Center(
              child: GestureDetector(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => const TranslationScreen(),
                    ),
                  );
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 70, vertical: 16),
                  decoration: BoxDecoration(
                    color: pillBrown,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                        color: Colors.black12,
                        blurRadius: 8,
                        offset: Offset(0, 4),
                      ),
                    ],
                  ),
                  child: const Text(
                    'SINAMA',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 20,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Bottom bar color strip
          Container(
            height: 64,
            decoration: const BoxDecoration(
              color: mustard,
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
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
  final controller = TextEditingController();
  final tts = FlutterTts();
  bool egyptian = true;

  Future<void> speak() async {
    if (controller.text.trim().isEmpty) return;
    await tts.setLanguage(egyptian ? 'ar-EG' : 'ar-SA');
    await tts.setSpeechRate(0.5);
    await tts.speak(controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('صوت عربي')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: controller,
              maxLines: 6,
              decoration: const InputDecoration(
                hintText: 'اكتب الكلام هنا',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text('مصري'),
                  selected: egyptian,
                  onSelected: (_) => setState(() => egyptian = true),
                ),
                const SizedBox(width: 12),
                ChoiceChip(
                  label: const Text('فصحى'),
                  selected: !egyptian,
                  onSelected: (_) => setState(() => egyptian = false),
                ),
              ],
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: speak,
              child: const Text('تشغيل الصوت'),
            ),
          ],
        ),
      ),
    );
  }
}

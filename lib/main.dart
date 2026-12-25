import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart';

const apiKey = String.fromEnvironment('GEMINI_API_KEY');

void main() => runApp(const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: HomePage(),
    ));

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  final controller = TextEditingController();
  final player = AudioPlayer();
  bool egyptian = true;
  bool loading = false;
  double pitch = 0; // -5 تخين ، 5 رفيع
  double speed = 1;

  String voice = 'Kore';
  final voices = {
    'Kore': 'ست هادية',
    'Puck': 'شاب',
    'Charon': 'راجل تخين',
    'Fenrir': 'راجل قوي',
    'Aoede': 'بنت شابة',
    'Leda': 'بنت ناعمة',
    'Orus': 'راجل كبير',
    'Zephyr': 'ست خفيفة',
  };

  String style = 'عادي';
  final styles = ['عادي', 'فرحان', 'حزين', 'غضبان', 'بيهمس', 'مذيع أخبار', 'بيحكي قصة'];

  Future<void> speak() async {
    final text = controller.text.trim();
    if (text.isEmpty || loading) return;
    setState(() => loading = true);
    try {
      final dialect = egyptian ? 'باللهجة المصرية' : 'بالعربية الفصحى';
      final pitchText = pitch < -1
          ? 'بصوت تخين وعميق'
          : pitch > 1
              ? 'بصوت رفيع وخفيف'
              : 'بصوت طبيعي';
      final prompt = 'اتكلم $dialect، $pitchText، وبأسلوب $style. قول النص ده بس من غير أي كلام زيادة: $text';

      final res = await http.post(
        Uri.parse('https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-preview-tts:generateContent'),
        headers: {'Content-Type': 'application/json', 'x-goog-api-key': apiKey},
        body: jsonEncode({
          'contents': [
            {'parts': [{'text': prompt}]}
          ],
          'generationConfig': {
            'responseModalities': ['AUDIO'],
            'speechConfig': {
              'voiceConfig': {
                'prebuiltVoiceConfig': {'voiceName': voice}
              }
            }
          }
        }),
      );

      if (res.statusCode != 200) throw Exception(res.body);
      final data = jsonDecode(res.body);
      final b64 = data['candidates'][0]['content']['parts'][0]['inlineData']['data'];
      final pcm = base64Decode(b64);
      final wav = makeWav(pcm);
      await player.setPlaybackRate(speed);
      await player.play(BytesSource(wav));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('حصلت مشكلة: $e')),
        );
      }
    }
    if (mounted) setState(() => loading = false);
  }

  Uint8List makeWav(Uint8List pcm) {
    final header = ByteData(44);
    void str(int o, String s) {
      for (int i = 0; i < s.length; i++) header.setUint8(o + i, s.codeUnitAt(i));
    }
    str(0, 'RIFF'); header.setUint32(4, 36 + pcm.length, Endian.little);
    str(8, 'WAVEfmt '); header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little); header.setUint16(22, 1, Endian.little);
    header.setUint32(24, 24000, Endian.little); header.setUint32(28, 48000, Endian.little);
    header.setUint16(32, 2, Endian.little); header.setUint16(34, 16, Endian.little);
    str(36, 'data'); header.setUint32(40, pcm.length, Endian.little);
    return Uint8List.fromList([...header.buffer.asUint8List(), ...pcm]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('صوت عربي')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: controller,
            maxLines: 5,
            decoration: const InputDecoration(
              hintText: 'اكتب الكلام هنا',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            ChoiceChip(label: const Text('مصري'), selected: egyptian,
                onSelected: (_) => setState(() => egyptian = true)),
            const SizedBox(width: 12),
            ChoiceChip(label: const Text('فصحى'), selected: !egyptian,
                onSelected: (_) => setState(() => egyptian = false)),
          ]),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: voice,
            decoration: const InputDecoration(labelText: 'الصوت', border: OutlineInputBorder()),
            items: voices.entries
                .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                .toList(),
            onChanged: (v) => setState(() => voice = v!),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: style,
            decoration: const InputDecoration(labelText: 'طريقة الكلام', border: OutlineInputBorder()),
            items: styles.map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
            onChanged: (v) => setState(() => style = v!),
          ),
          const SizedBox(height: 8),
          Text('طبقة الصوت: ${pitch < -1 ? "تخين" : pitch > 1 ? "رفيع" : "طبيعي"}'),
          Slider(value: pitch, min: -5, max: 5, divisions: 10,
              onChanged: (v) => setState(() => pitch = v)),
          Text('السرعة: ${speed.toStringAsFixed(1)}x'),
          Slider(value: speed, min: 0.5, max: 1.5, divisions: 10,
              onChanged: (v) => setState(() => speed = v)),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: loading ? null : speak,
            child: Text(loading ? 'بيجهز الصوت...' : 'تشغيل الصوت'),
          ),
        ],
      ),
    );
  }
}

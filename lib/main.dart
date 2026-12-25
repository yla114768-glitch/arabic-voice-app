import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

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
  double pitch = 0;
  double speed = 1;
  Uint8List? lastWav;
  List<File> saved = [];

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

  @override
  void initState() {
    super.initState();
    loadSaved();
  }

  Future<Directory> saveDir() async {
    final dir = await getApplicationDocumentsDirectory();
    final folder = Directory('${dir.path}/voices');
    if (!await folder.exists()) await folder.create(recursive: true);
    return folder;
  }

  Future<void> loadSaved() async {
    final folder = await saveDir();
    final files = folder
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.wav'))
        .toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    if (mounted) setState(() => saved = files);
  }

  Future<void> saveAudio() async {
    if (lastWav == null) return;
    final folder = await saveDir();
    final name = 'صوت_${DateTime.now().millisecondsSinceEpoch}.wav';
    await File('${folder.path}/$name').writeAsBytes(lastWav!);
    await loadSaved();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اتحفظ جوه التطبيق تحت')),
      );
    }
  }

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
      final prompt =
          'اتكلم $dialect، $pitchText، وبأسلوب $style. قول النص ده بس من غير أي كلام زيادة: $text';

      final res = await http.post(
        Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash-tts:generateContent'),
        headers: {'Content-Type': 'application/json', 'x-goog-api-key': apiKey},
        body: jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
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

      if (res.statusCode == 429) {
        throw Exception('خلصت حد النهاردة المجاني، جرب بكرة');
      }
      if (res.statusCode != 200) throw Exception(res.body);
      final data = jsonDecode(res.body);
      final b64 =
          data['candidates'][0]['content']['parts'][0]['inlineData']['data'];
      final wav = makeWav(base64Decode(b64));
      setState(() => lastWav = wav);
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
      for (int i = 0; i < s.length; i++) {
        header.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    str(0, 'RIFF');
    header.setUint32(4, 36 + pcm.length, Endian.little);
    str(8, 'WAVEfmt ');
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, 1, Endian.little);
    header.setUint32(24, 24000, Endian.little);
    header.setUint32(28, 48000, Endian.little);
    header.setUint16(32, 2, Endian.little);
    header.setUint16(34, 16, Endian.little);
    str(36, 'data');
    header.setUint32(40, pcm.length, Endian.little);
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
            ChoiceChip(
                label: const Text('مصري'),
                selected: egyptian,
                onSelected: (_) => setState(() => egyptian = true)),
            const SizedBox(width: 12),
            ChoiceChip(
                label: const Text('فصحى'),
                selected: !egyptian,
                onSelected: (_) => setState(() => egyptian = false)),
          ]),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: voice,
            decoration: const InputDecoration(
                labelText: 'الصوت', border: OutlineInputBorder()),
            items: voices.entries
                .map((e) =>
                    DropdownMenuItem(value: e.key, child: Text(e.value)))
                .toList(),
            onChanged: (v) => setState(() => voice = v!),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: style,
            decoration: const InputDecoration(
                labelText: 'طريقة الكلام', border: OutlineInputBorder()),
            items: styles
                .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                .toList(),
            onChanged: (v) => setState(() => style = v!),
          ),
          const SizedBox(height: 8),
          Text('طبقة الصوت: ${pitch < -1 ? "تخين" : pitch > 1 ? "رفيع" : "طبيعي"}'),
          Slider(
              value: pitch,
              min: -5,
              max: 5,
              divisions: 10,
              onChanged: (v) => setState(() => pitch = v)),
          Text('السرعة: ${speed.toStringAsFixed(1)}x'),
          Slider(
              value: speed,
              min: 0.5,
              max: 1.5,
              divisions: 10,
              onChanged: (v) => setState(() => speed = v)),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: loading ? null : speak,
            child: Text(loading ? 'بيجهز الصوت...' : 'تشغيل الصوت'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: lastWav == null ? null : saveAudio,
            icon: const Icon(Icons.download),
            label: const Text('حفظ الصوت على الجهاز'),
          ),
          const SizedBox(height: 24),
          const Text('الأصوات المحفوظة',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          if (saved.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('لسه محفظتش حاجة'),
            ),
          ...saved.map((file) => ListTile(
                leading: const Icon(Icons.audiotrack),
                title: Text(file.path.split('/').last),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    icon: const Icon(Icons.play_arrow),
                    onPressed: () => player.play(DeviceFileSource(file.path)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.share),
                    onPressed: () =>
                        Share.shareXFiles([XFile(file.path)]),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete),
                    onPressed: () async {
                      await file.delete();
                      loadSaved();
                    },
                  ),
                ]),
              )),
        ],
      ),
    );
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:audioplayers/audioplayers.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:web_socket_channel/io.dart';

const apiKey = String.fromEnvironment('GEMINI_API_KEY');
const apiKey2 = String.fromEnvironment('GEMINI_API_KEY2');
const downloadsChannel = MethodChannel('downloads');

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
  bool useEdge = false;
  bool egyptian = true;
  bool loading = false;
  bool playing = false;
  double pitch = 0;
  double speed = 1;
  Uint8List? lastAudio;
  String lastExt = 'wav';
  List<File> saved = [];

  String geminiVoice = 'Kore';
  final geminiVoices = {
    'Kore': 'ست هادية',
    'Puck': 'شاب',
    'Charon': 'راجل تخين',
    'Fenrir': 'راجل قوي',
    'Aoede': 'بنت شابة',
    'Leda': 'بنت ناعمة',
    'Orus': 'راجل كبير',
    'Zephyr': 'ست خفيفة',
  };

  String edgeVoice = 'ar-EG-SalmaNeural';
  final edgeVoices = {
    'ar-EG-SalmaNeural': 'سلمى، مصري',
    'ar-EG-ShakirNeural': 'شاكر، مصري',
    'ar-SA-ZariyahNeural': 'زارية، سعودي',
    'ar-SA-HamedNeural': 'حامد، سعودي',
    'ar-AE-FatimaNeural': 'فاطمة، إماراتي',
    'ar-AE-HamdanNeural': 'حمدان، إماراتي',
    'ar-JO-SanaNeural': 'سنا، أردني',
    'ar-LB-LaylaNeural': 'ليلى، لبناني',
  };

  String style = 'عادي';
  final styles = ['عادي', 'فرحان', 'حزين', 'غضبان', 'بيهمس', 'مذيع أخبار', 'بيحكي قصة'];

  @override
  void initState() {
    super.initState();
    loadSaved();
    player.onPlayerComplete.listen((_) => setState(() => playing = false));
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
        .where((f) => f.path.endsWith('.wav') || f.path.endsWith('.mp3'))
        .toList()
      ..sort((a, b) => b.path.compareTo(a.path));
    if (mounted) setState(() => saved = files);
  }

  Future<void> saveAudio() async {
    if (lastAudio == null) return;
    final folder = await saveDir();
    final name = 'voice_${DateTime.now().millisecondsSinceEpoch}.$lastExt';
    await File('${folder.path}/$name').writeAsBytes(lastAudio!);
    var msg = 'اتحفظ في التنزيلات، فولدر Y-Studio';
    try {
      await downloadsChannel.invokeMethod('save', {
        'name': name,
        'bytes': lastAudio,
        'mime': lastExt == 'mp3' ? 'audio/mpeg' : 'audio/wav',
      });
    } catch (e) {
      msg = 'اتحفظ جوه التطبيق بس، التنزيلات رفضت: $e';
    }
    await loadSaved();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<Uint8List> geminiTts(String text) async {
    final dialect = egyptian ? 'باللهجة المصرية' : 'بالعربية الفصحى';
    final pitchText = pitch < -10
        ? 'بصوت تخين وعميق'
        : pitch > 10
            ? 'بصوت رفيع وخفيف'
            : 'بصوت طبيعي';
    final prompt =
        'اتكلم $dialect، $pitchText، وبأسلوب $style. قول النص ده بس من غير أي كلام زيادة: $text';
    final keys = [apiKey, apiKey2].where((k) => k.isNotEmpty).toList();
    for (final key in keys) {
      final res = await http.post(
        Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.8-flash-tts:generateContent'),
        headers: {'Content-Type': 'application/json', 'x-goog-api-key': key},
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
                'prebuiltVoiceConfig': {'voiceName': geminiVoice}
              }
            }
          }
        }),
      );
      if (res.statusCode == 429) continue;
      if (res.statusCode != 200) throw Exception(res.body);
      final data = jsonDecode(res.body);
      final b64 =
          data['candidates'][0]['content']['parts'][0]['inlineData']['data'];
      return makeWav(base64Decode(b64));
    }
    throw Exception('المفتاحين خلصوا حد النهاردة، حول على Edge');
  }

  String randomHex(int n) {
    final r = Random.secure();
    return List.generate(n, (_) => r.nextInt(16).toRadixString(16))
        .join()
        .toUpperCase();
  }

  String uuid() {
    final r = Random();
    String h(int n) =>
        List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
    return '${h(8)}-${h(4)}-4${h(3)}-a${h(3)}-${h(12)}';
  }

  String secMsGec() {
    const token = '6A5AA1D4EAFF4E9FB37E23D68491D6F4';
    var ticks =
        (DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000 + 11644473600) *
            10000000;
    ticks = ticks - (ticks % 3000000000);
    return sha256.convert(utf8.encode('$ticks$token')).toString().toUpperCase();
  }

  Future<Uint8List> edgeTts(String text) async {
    const token = '6A5AA1D4EAFF4E9FB37E23D68491D6F4';
    final connId = uuid().replaceAll('-', '');
    final url = 'wss://api.msedgeservices.com/tts/cognitiveservices/websocket/v1'
        '?Ocp-Apim-Subscription-Key=$token'
        '&ConnectionId=$connId'
        '&Sec-MS-GEC=${secMsGec()}'
        '&Sec-MS-GEC-Version=1-143.0.3650.75';
    final channel = IOWebSocketChannel.connect(Uri.parse(url), headers: {
      'Origin': 'chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold',
      'User-Agent':
          'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36 Edg/143.0.0.0',
      'Accept-Language': 'en-US,en;q=0.9',
      'Cookie': 'muid=${randomHex(32)};',
    });
    final id = uuid().replaceAll('-', '');
    final date = DateTime.now().toUtc().toIso8601String();
    channel.sink.add('X-Timestamp:$date\r\n'
        'Content-Type:application/json; charset=utf-8\r\n'
        'Path:speech.config\r\n\r\n'
        '{"context":{"synthesis":{"audio":{"metadataoptions":'
        '{"sentenceBoundaryEnabled":"false","wordBoundaryEnabled":"false"},'
        '"outputFormat":"audio-24khz-48kbitrate-mono-mp3"}}}}');
    final safe = text
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;');
    final pitchHz = pitch.round();
    final rate = ((speed - 1) * 100).round();
    final ssml = "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' "
        "xml:lang='ar-EG'><voice name='$edgeVoice'>"
        "<prosody pitch='${pitchHz >= 0 ? '+' : ''}${pitchHz}Hz' "
        "rate='${rate >= 0 ? '+' : ''}$rate%'>$safe</prosody></voice></speak>";
    channel.sink.add('X-RequestId:$id\r\n'
        'Content-Type:application/ssml+xml\r\n'
        'X-Timestamp:$date\r\n'
        'Path:ssml\r\n\r\n$ssml');

    final audio = BytesBuilder();
    await for (final msg in channel.stream) {
      if (msg is String) {
        if (msg.contains('Path:turn.end')) break;
      } else if (msg is List<int>) {
        final bytes = Uint8List.fromList(msg);
        if (bytes.length < 2) continue;
        final headerLen = (bytes[0] << 8) | bytes[1];
        final header = utf8.decode(bytes.sublist(2, 2 + headerLen));
        if (header.contains('Path:audio')) {
          audio.add(bytes.sublist(2 + headerLen));
        }
      }
    }
    await channel.sink.close();
    if (audio.isEmpty) throw Exception('Edge مرجعش صوت، جرب تاني');
    return audio.toBytes();
  }

  Future<void> speak() async {
    final text = controller.text.trim();
    if (text.isEmpty || loading) return;
    setState(() => loading = true);
    try {
      final audio = useEdge ? await edgeTts(text) : await geminiTts(text);
      setState(() {
        lastAudio = audio;
        lastExt = useEdge ? 'mp3' : 'wav';
        playing = true;
      });
      await player.play(BytesSource(audio));
      await player.setPlaybackRate(useEdge ? 1 : speed);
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
    final voices = useEdge ? edgeVoices : geminiVoices;
    return Scaffold(
      appBar: AppBar(title: const Text('صوت عربي')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            ChoiceChip(
                label: const Text('Gemini'),
                selected: !useEdge,
                onSelected: (_) => setState(() => useEdge = false)),
            const SizedBox(width: 12),
            ChoiceChip(
                label: const Text('Edge، من غير حد يومي'),
                selected: useEdge,
                onSelected: (_) => setState(() => useEdge = true)),
          ]),
          const SizedBox(height: 16),
          TextField(
            controller: controller,
            maxLines: 5,
            decoration: const InputDecoration(
              hintText: 'اكتب الكلام هنا',
              border: OutlineInputBorder(),
            ),
          ),
          if (!useEdge) ...[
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
          ],
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            value: useEdge ? edgeVoice : geminiVoice,
            decoration: const InputDecoration(
                labelText: 'الصوت', border: OutlineInputBorder()),
            items: voices.entries
                .map((e) =>
                    DropdownMenuItem(value: e.key, child: Text(e.value)))
                .toList(),
            onChanged: (v) => setState(() {
              if (useEdge) {
                edgeVoice = v!;
              } else {
                geminiVoice = v!;
              }
            }),
          ),
          if (!useEdge) ...[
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
          ],
          const SizedBox(height: 8),
          Text('طبقة الصوت: ${pitch < -10 ? "تخين" : pitch > 10 ? "رفيع" : "طبيعي"} (${pitch.round()})'),
          Slider(
              value: pitch,
              min: -50,
              max: 50,
              divisions: 20,
              onChanged: (v) => setState(() => pitch = v)),
          Text('السرعة: ${speed.toStringAsFixed(1)}x${playing ? "، بيتحكم وهو شغال" : ""}'),
          Slider(
              value: speed,
              min: 0.5,
              max: 1.5,
              divisions: 20,
              onChanged: (v) {
                setState(() => speed = v);
                if (playing) player.setPlaybackRate(v);
              }),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: loading ? null : speak,
            child: Text(loading ? 'بيجهز الصوت...' : 'تشغيل الصوت'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: lastAudio == null ? null : saveAudio,
            icon: const Icon(Icons.download),
            label: const Text('حفظ في التنزيلات'),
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
                    onPressed: () {
                      setState(() => playing = true);
                      player.play(DeviceFileSource(file.path));
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.share),
                    onPressed: () => Share.shareXFiles([XFile(file.path)]),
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

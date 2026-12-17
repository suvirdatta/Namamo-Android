import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const channel = MethodChannel('namamo');
const platforms = ['All', 'Facebook', 'YouTube', 'Instagram', 'TikTok'];
const accents = {
  'Forest': 0xff47efbe,
  'Ocean': 0xff66baff,
  'Iris': 0xffbd9bff,
  'Rose': 0xffff91ba,
  'Ember': 0xffff9966,
  'Amber': 0xfff8cc55,
  'Slate': 0xffaac4e3,
};
typedef Data = Map<String, dynamic>;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = jsonDecode(await channel.invokeMethod<String>('prefs') ?? '{}');
  runApp(Namamo(prefs));
}

class Namamo extends StatefulWidget {
  final Data options;
  const Namamo(this.options, {super.key});
  @override
  State<Namamo> createState() => Dashboard();
}

class Dashboard extends State<Namamo> with WidgetsBindingObserver {
  final link = TextEditingController();
  final focus = FocusNode();
  final scroller = ScrollController();
  final messenger = GlobalKey<ScaffoldMessengerState>();
  final nav = GlobalKey<NavigatorState>();
  Data get prefs => widget.options;
  int tab = 0, platform = 0;
  bool finding = false;
  String quick = 'Video', lastPaste = '', lastReact = '', failure = '';
  List<Data> jobs = [];
  Timer? timer;
  Data catalog = {};
  bool get bn => prefs['language'] != 'English';
  String t(String b, String e) => bn ? b : e;
  bool get dark =>
      prefs['theme'] == 'System'
          ? WidgetsBinding.instance.platformDispatcher.platformBrightness ==
              Brightness.dark
          : prefs['theme'] != 'Light';
  Color get base => Color(accents[prefs['accent']] ?? accents['Forest']!);
  Color get mint => dark ? base : Color.lerp(base, Colors.black, .52)!;
  Color get bg =>
      Color.lerp(
        dark ? const Color(0xff000706) : Colors.white,
        base,
        dark ? 0.075 : .065,
      )!;
  Color get ink => dark ? const Color(0xfff2fff9) : const Color(0xff102520);
  Color get muted => Color.lerp(ink, bg, .29)!;
  Color get panel => Color.lerp(bg, base, dark ? 0.105 : .04)!;
  Color get line => mint.withValues(alpha: .32);
  // Match the desktop artwork's CSS hue-rotate values.
  ColorFilter get artwork {
    const degrees = {
      'Forest': 175,
      'Ocean': 235,
      'Iris': -55,
      'Rose': 0,
      'Ember': 55,
      'Amber': 75,
      'Slate': 235,
    };
    final angle = (degrees[prefs['accent']] ?? 175) * pi / 180;
    final strength = prefs['accent'] == 'Slate' ? .35 : 1.0;
    final c = cos(angle) * strength, s = sin(angle) * strength;
    return ColorFilter.matrix([
      .213 + .787 * c - .213 * s,
      .715 - .715 * c - .715 * s,
      .072 - .072 * c + .928 * s,
      0,
      0,
      .213 - .213 * c + .143 * s,
      .715 + .285 * c + .140 * s,
      .072 - .072 * c - .283 * s,
      0,
      0,
      .213 - .213 * c - .787 * s,
      .715 - .715 * c + .715 * s,
      .072 + .928 * c + .072 * s,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ]);
  }

  List<Data> get library => jobs.where((j) => j['state'] == 'done').toList();
  List<Data> get queue => jobs.where((j) => j['state'] != 'done').toList();
  int get active =>
      jobs
          .where(
            (j) => ['queued', 'downloading', 'saving'].contains(j['state']),
          )
          .length;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
    rootBundle.load('assets/context.bin').then((data) {
      catalog = jsonDecode(
        utf8.decode(
          data.buffer
              .asUint8List(data.offsetInBytes, data.lengthInBytes)
              .map((v) => v ^ 87)
              .toList(),
        ),
      );
    });
    timer = Timer.periodic(const Duration(milliseconds: 750), (_) {
      if (active > 0) refresh();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    link.dispose();
    focus.dispose();
    scroller.dispose();
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refresh();
      if (prefs['auto'] != false &&
          tab == 0 &&
          link.text.isEmpty &&
          !finding &&
          nav.currentState?.canPop() == false)
        paste(true);
    }
  }

  void notice(String text, {bool reaction = false}) {
    messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            text,
            style: TextStyle(
              fontSize: reaction ? 19 : 15,
              color: ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          backgroundColor:
              reaction
                  ? (dark ? const Color(0xff692746) : const Color(0xffffdded))
                  : panel,
          behavior: SnackBarBehavior.floating,
          showCloseIcon: true,
          closeIconColor: ink,
          duration: Duration(seconds: reaction ? 5 : 3),
        ),
      );
  }

  Future<void> refresh() async {
    final raw = await channel.invokeMethod<String>('jobs');
    if (!mounted) return;
    final latest = List<Data>.from(jsonDecode(raw!));
    for (final job in latest) {
      if (jobs.any(
        (old) => old['id'] == job['id'] && old['state'] != job['state'],
      )) {
        if (job['state'] == 'done')
          notice(t('মামা, কাম শেষ!', 'Download completed'));
        if (job['state'] == 'failed')
          notice(t('মামা, কাহিনি হইছে!', 'Download failed'));
      }
    }
    setState(() => jobs = latest);
  }

  Future<void> action(String name, [String? arg]) async {
    try {
      await channel.invokeMethod(name, arg);
      await refresh();
    } on PlatformException catch (e) {
      notice(e.message ?? 'Could not complete');
    }
  }

  void change(String key, dynamic value) {
    setState(() => prefs[key] = value);
    channel.invokeMethod('save', jsonEncode(prefs));
  }

  void go(int page) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      tab = page;
      if (page == 0) {
        platform = 0;
        failure = '';
      }
    });
    if (scroller.hasClients) scroller.jumpTo(0);
  }

  void react(String value) {
    final url = Uri.tryParse(value.trim());
    if (prefs['eggs'] == false ||
        url == null ||
        !['http', 'https'].contains(url.scheme) ||
        lastReact == value ||
        catalog.isEmpty)
      return;
    final host = url.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
    final parts = host.split('.');
    if (parts.length < 2) return;
    final name =
        parts[parts.length -
            (parts.length > 2 &&
                    [
                      'co.uk',
                      'com.au',
                      'com.bd',
                      'com.br',
                      'co.in',
                      'co.jp',
                      'co.za',
                      'com.mx',
                      'com.tr',
                      'com.cn',
                    ].contains(parts.skip(parts.length - 2).join('.'))
                ? 3
                : 2)];
    if ((catalog['hosts'] as List).any(
      (s) => s == name || host == s || host.endsWith('.$s'),
    )) {
      lastReact = value;
      final messages = catalog[bn ? 'banglish' : 'en'] as List;
      notice(messages[Random().nextInt(messages.length)], reaction: true);
    }
  }

  Future<void> paste(bool auto) async {
    final value = (await Clipboard.getData('text/plain'))?.text?.trim() ?? '';
    if (!mounted ||
        value.isEmpty ||
        auto &&
            (value == lastPaste ||
                link.text.isNotEmpty ||
                !RegExp('^https?://', caseSensitive: false).hasMatch(value)))
      return;
    lastPaste = value;
    link.text = value;
    react(value);
    setState(() => failure = '');
  }

  String bytes(num n) {
    if (n >= 1073741824) return '${(n / 1073741824).toStringAsFixed(1)} GB';
    if (n >= 1048576) return '${(n / 1048576).toStringAsFixed(1)} MB';
    return '${(n / 1024).round()} KB';
  }

  String clock(num seconds) {
    final n = seconds.round();
    return '${n ~/ 60}:${(n % 60).toString().padLeft(2, '0')}';
  }

  Future<void> find() async {
    if (finding) return;
    focus.unfocus();
    final url = link.text.trim();
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty) {
      setState(
        () =>
            failure = t(
              'এইটা কী দিলা মামা? পুরো লিংকটা দাও।',
              'Enter a full video URL.',
            ),
      );
      return;
    }
    final domains = [
      [],
      ['facebook.com', 'fb.watch', 'fb.com', 'fb.me'],
      ['youtube.com', 'youtu.be', 'youtube-nocookie.com'],
      ['instagram.com', 'instagr.am'],
      ['tiktok.com'],
    ];
    if (platform != 0 &&
        !domains[platform].any(
          (d) => uri.host == d || uri.host.endsWith('.$d'),
        )) {
      setState(
        () =>
            failure =
                'Use All for this link, or paste a ${platforms[platform]} URL.',
      );
      return;
    }
    setState(() {
      finding = true;
      failure = '';
    });
    try {
      final info =
          jsonDecode((await channel.invokeMethod<String>('find', url))!)
              as Data;
      if (mounted && link.text.trim() == url && tab == 0)
        await options(info, url);
    } on PlatformException catch (e) {
      if (mounted)
        setState(() => failure = e.message ?? 'Unable to load media');
    } finally {
      if (mounted) setState(() => finding = false);
    }
  }

  Future<void> options(Data info, String url) async {
    final heights = List<int>.from(info['heights']);
    final audio = List<Data>.from(info['audio']);
    int limit = prefs['quality'] ?? 0;
    int height =
        limit == 0
            ? 0
            : heights.firstWhere(
              (h) => h <= limit,
              orElse: () => heights.isEmpty ? 0 : heights.last,
            );
    bool music = quick == 'Audio', clip = false;
    String videoExt = 'mp4', audioExt = 'mp3', audioId = 'bestaudio/best';
    int rate = 192;
    final duration = (info['duration'] as num?)?.toDouble() ?? 0;
    RangeValues range = RangeValues(0, duration);
    final direct = RegExp(
      r'\.(mp4|webm|m4a|mp3|mkv)$',
      caseSensitive: false,
    ).hasMatch(Uri.parse(url).path);
    final result = await showModalBottomSheet<Data>(
      context: nav.currentState!.overlay!.context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: panel,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, update) {
              final engine =
                  clip
                      ? 'FFmpeg'
                      : direct
                      ? 'aria2c'
                      : 'yt-dlp';
              return SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        info['title'] ?? 'Media',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: bold(19),
                      ),
                      Text(
                        '${info['extractor']}  ·  $engine  ${duration > 0 ? clock(duration) : ""}',
                        style: sub(),
                      ),
                      if (library.any((j) => j['url'] == url))
                        Text(
                          t(
                            'আরে মামা, এইটা তো আগেই নামাইছি!',
                            'Already downloaded',
                          ),
                          style: TextStyle(color: mint),
                        ),
                      gap(12),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: false, label: Text('Video')),
                          ButtonSegment(value: true, label: Text('Audio')),
                        ],
                        selected: {music},
                        onSelectionChanged:
                            (s) => update(() => music = s.first),
                      ),
                      rowSetting(
                        t('ফরম্যাট', 'Format'),
                        choice(
                          music ? audioExt : videoExt,
                          music ? ['mp3', 'm4a', 'original'] : ['mp4', 'mkv'],
                          (v) => update(() {
                            if (music) {
                              audioExt = v;
                            } else {
                              videoExt = v;
                            }
                          }),
                        ),
                      ),
                      if (!music)
                        rowSetting(
                          t('ভিডিও কোয়ালিটি', 'Video quality'),
                          choice(
                            height,
                            [0, ...heights],
                            (v) => update(() => height = v),
                            label: (h) => h == 0 ? 'Best available' : '${h}p',
                          ),
                        ),
                      if (music && audio.isNotEmpty)
                        rowSetting(
                          'Audio source',
                          choice(
                            audioId,
                            [
                              'bestaudio/best',
                              ...audio.map((a) => a['id'] as String).toSet(),
                            ],
                            (v) => update(() => audioId = v),
                            label: (id) {
                              if (id == 'bestaudio/best')
                                return 'Best available';
                              final a = audio.firstWhere((e) => e['id'] == id);
                              return "${a['rate']} kbps · ${a['ext']}";
                            },
                          ),
                        ),
                      if (music && audioExt != 'original')
                        rowSetting(
                          'Bitrate',
                          choice(
                            rate,
                            [128, 192, 256, 320],
                            (v) => update(() => rate = v),
                            label: (r) => '$r kbps',
                          ),
                        ),
                      if (duration > 1)
                        rowSetting(
                          t('নির্দিষ্ট অংশ নামাও', 'Download a section'),
                          Switch(
                            value: clip,
                            onChanged: (v) => update(() => clip = v),
                          ),
                        ),
                      if (clip) ...[
                        Text(
                          '${clock(range.start)}   —   ${clock(range.end)}',
                          textAlign: TextAlign.center,
                        ),
                        RangeSlider(
                          values: range,
                          max: duration,
                          onChanged: (r) {
                            if (r.end - r.start >= 1) update(() => range = r);
                          },
                        ),
                      ],
                      gap(10),
                      primary(
                        t('নামাই ফেলি', 'Download'),
                        Icons.download_rounded,
                        () => Navigator.pop(ctx, {
                          'url': url,
                          'title': info['title'] ?? 'Media',
                          'thumbnail': info['thumbnail'],
                          'music': music,
                          'ext': music ? audioExt : videoExt,
                          'audioId': audioId,
                          'height': height,
                          'rate': rate,
                          'clip': clip,
                          'start': range.start,
                          'end': range.end,
                          'engine': engine,
                          'folder': prefs['folder'] ?? '',
                          'duration': range.end - range.start,
                        }),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
    );
    if (result != null) {
      await action('start', jsonEncode(result));
      go(1);
    }
  }

  Widget gap(double h) => SizedBox(height: h);
  TextStyle bold(double n) => TextStyle(
    color: ink,
    fontWeight: FontWeight.w700,
    fontSize: n,
    height: 1.18,
  );
  TextStyle sub([double n = 13]) =>
      TextStyle(color: muted, fontSize: n, height: 1.32);
  Widget box(
    Widget child, {
    VoidCallback? tap,
    double pad = 13,
    bool selected = false,
    bool wave = false,
  }) {
    return Material(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: selected ? mint : line),
        borderRadius: BorderRadius.circular(14),
      ),
      color: panel,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              mint.withValues(alpha: selected ? 0.25 : .07),
              Colors.transparent,
            ],
          ),
          image:
              wave
                  ? DecorationImage(
                    image: const AssetImage(
                      'src/assets/dashboard-ribbons-clean.webp',
                    ),
                    fit: BoxFit.cover,
                    opacity: .35,
                    colorFilter: artwork,
                  )
                  : null,
        ),
        child: InkWell(
          onTap: tap,
          child: Padding(padding: EdgeInsets.all(pad), child: child),
        ),
      ),
    );
  }

  Widget primary(String title, IconData icon, VoidCallback? tap) =>
      FilledButton(
        onPressed: tap,
        style: FilledButton.styleFrom(
          minimumSize: const Size(double.infinity, 46),
          backgroundColor: mint,
          foregroundColor: dark ? const Color(0xff00241a) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 22),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.arrow_forward, size: 20),
          ],
        ),
      );
  Widget rowSetting(String title, Widget control) => Row(
    children: [
      Expanded(child: Text(title, style: bold(14))),
      const SizedBox(width: 8),
      Flexible(child: Align(alignment: Alignment.centerRight, child: control)),
    ],
  );
  Widget choice<T>(
    T value,
    List<T> values,
    void Function(T) onChange, {
    String Function(T)? label,
  }) => DropdownButtonHideUnderline(
    child: DropdownButton<T>(
      value: value,
      isExpanded: true,
      dropdownColor: panel,
      style: bold(14),
      icon: Icon(Icons.keyboard_arrow_down, color: mint),
      items: [
        for (final item in values)
          DropdownMenuItem(
            value: item,
            child: Text(
              label?.call(item) ?? '$item',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (v) {
        if (v != null) onChange(v);
      },
    ),
  );
  Widget heading(IconData icon, String title, {Widget? end}) => Row(
    children: [
      Icon(icon, color: mint, size: 23),
      const SizedBox(width: 7),
      Expanded(child: Text(title, style: bold(19))),
      if (end != null) end,
    ],
  );
  Widget get header => Row(
    children: [
      Container(
        decoration: BoxDecoration(
          color: Color.lerp(base, Colors.black, .52),
          borderRadius: BorderRadius.circular(10),
        ),
        padding: const EdgeInsets.all(6),
        child: const Icon(
          Icons.file_download_outlined,
          size: 22,
          color: Colors.white,
        ),
      ),
      const SizedBox(width: 9),
      Expanded(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text.rich(
            TextSpan(
              text: 'Namamo',
              children: [TextSpan(text: '.', style: TextStyle(color: mint))],
            ),
            style: bold(25).copyWith(letterSpacing: -.7),
          ),
        ),
      ),
      PopupMenuButton<String>(
        onSelected: (v) => change('language', v),
        itemBuilder:
            (_) => [
              for (final l in ['Banglish', 'English'])
                PopupMenuItem(value: l, child: Text(l)),
            ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          decoration: BoxDecoration(
            border: Border.all(color: line),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Icon(Icons.language, color: mint, size: 17),
              const SizedBox(width: 5),
              Text(bn ? 'Banglish' : 'English', style: bold(13)),
              const Icon(Icons.expand_more, size: 17),
            ],
          ),
        ),
      ),
      IconButton(
        onPressed: () => change('theme', dark ? 'Light' : 'Dark'),
        icon: Icon(
          dark ? Icons.light_mode_outlined : Icons.nightlight_outlined,
          color: ink,
        ),
      ),
    ],
  );
  Widget get home {
    final total = library.fold<int>(0, (a, j) => a + (j['size'] as int));
    final stats = [
      ('Saved', '${library.length}', Icons.file_download_outlined, 2),
      ('Active', '$active', Icons.monitor_heart_outlined, 1),
      ('Storage', bytes(total), Icons.storage_rounded, 2),
    ];
    final shortcuts = [
      ('Video', 'MP4, WebM, MKV', Icons.videocam_outlined),
      ('Audio', 'MP3, M4A, AAC', Icons.music_note_outlined),
      ('HLS / m3u8', 'HLS stream', Icons.layers_outlined),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gap(10),
        Row(
          children: [
            Expanded(
              flex: 59,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: mint.withValues(alpha: .09),
                      borderRadius: BorderRadius.circular(30),
                      border: Border.all(color: line),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.auto_awesome_outlined,
                          color: mint,
                          size: 15,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          platform == 0
                              ? t('মামা, সব নামা', 'All platforms')
                              : platforms[platform],
                          style: bold(13).copyWith(color: mint),
                        ),
                      ],
                    ),
                  ),
                  gap(10),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text.rich(
                      TextSpan(
                        text:
                            platform == 0
                                ? t('মামা, কী ', 'What to ')
                                : platforms[platform],
                        children: [
                          TextSpan(
                            text: platform == 0 ? t('নামাবা', 'save') : '',
                            style: TextStyle(color: mint),
                          ),
                          TextSpan(
                            text:
                                platform == 0
                                    ? t('\nআজকে?', '\ntoday?')
                                    : '\nDownloader',
                          ),
                        ],
                      ),
                      style: bold(32).copyWith(height: 1.17),
                    ),
                  ),
                  gap(7),
                  Text(
                    platform == 0
                        ? t(
                          'তোমার পছন্দের Video, Audio বা HLS stream — এক জায়গায়, সহজে নামাও।',
                          'Save video, audio or HLS streams in one place.',
                        )
                        : 'Paste a ${platforms[platform]} link below.',
                    style: sub(13),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 41,
              child: ColorFiltered(
                colorFilter: artwork,
                child: Image.asset(
                  'src/assets/download-hero.webp',
                  fit: BoxFit.contain,
                ),
              ),
            ),
          ],
        ),
        gap(15),
        TextField(
          controller: link,
          focusNode: focus,
          keyboardType: TextInputType.url,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => find(),
          onChanged: (v) {
            react(v);
            if (failure.isNotEmpty) setState(() => failure = '');
          },
          style: TextStyle(fontSize: 15, color: ink),
          decoration: InputDecoration(
            filled: true,
            fillColor: bg.withValues(alpha: .75),
            prefixIcon: Transform.rotate(
              angle: -.72,
              child: Icon(Icons.link, color: muted),
            ),
            hintText:
                platform != 0
                    ? 'Paste ${platforms[platform]} URL'
                    : quick == 'HLS / m3u8'
                    ? 'Paste .m3u8 URL here…'
                    : 'Paste ${quick.toLowerCase()} URL here…',
            hintStyle: sub(14),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(vertical: 15),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: mint.withValues(alpha: .65)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: mint),
            ),
            suffixIcon: TextButton.icon(
              onPressed: () => paste(false),
              icon: const Icon(Icons.content_paste_rounded, size: 17),
              label: const Text('Paste'),
            ),
          ),
        ),
        gap(9),
        primary(
          finding
              ? t('খুঁজছি…', 'Checking…')
              : t('খুঁইজা দেখি', 'Find formats'),
          Icons.search_rounded,
          finding ? null : find,
        ),
        if (finding) const LinearProgressIndicator(),
        if (failure.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              failure,
              style: TextStyle(
                color: dark ? Colors.orange.shade200 : Colors.red.shade800,
              ),
            ),
          ),
        gap(14),
        Row(
          children: [
            for (int i = 0; i < 5; i++)
              Expanded(
                flex: [67, 92, 86, 95, 78][i],
                child: Padding(
                  padding: EdgeInsets.only(right: i == 4 ? 0 : 4),
                  child: box(
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (i == 0)
                            Icon(
                              Icons.auto_awesome_outlined,
                              size: 17,
                              color: mint,
                            )
                          else
                            Image.asset(
                              'assets/${platforms[i]}.png',
                              width: 18,
                            ),
                          const SizedBox(width: 4),
                          Text(platforms[i], style: bold(12)),
                        ],
                      ),
                    ),
                    pad: 7,
                    selected: platform == i,
                    tap:
                        () => setState(() {
                          platform = i;
                          failure = '';
                          quick = 'Video';
                        }),
                  ),
                ),
              ),
          ],
        ),
        gap(15),
        Row(
          children: [
            for (final s in stats)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: s == stats.last ? 0 : 7),
                  child: box(
                    SizedBox(
                      height: 51,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: mint.withValues(alpha: .7),
                                ),
                                color: mint.withValues(alpha: .08),
                              ),
                              child: Icon(s.$3, size: 20, color: mint),
                            ),
                            const SizedBox(width: 7),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.$1, style: sub(13)),
                                Text(s.$2, style: bold(20)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    wave: true,
                    pad: 9,
                    tap: () => go(s.$4),
                  ),
                ),
              ),
          ],
        ),
        gap(20),
        heading(Icons.bolt, 'Quick Download'),
        gap(10),
        Row(
          children: [
            for (final s in shortcuts)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: s == shortcuts.last ? 0 : 7),
                  child: box(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(s.$3, color: mint, size: 24),
                        gap(5),
                        FittedBox(
                          child: Row(
                            children: [
                              Text(s.$1, style: bold(15)),
                              const SizedBox(width: 7),
                              Icon(Icons.arrow_forward, color: muted, size: 14),
                            ],
                          ),
                        ),
                        gap(3),
                        FittedBox(child: Text(s.$2, style: sub(12))),
                      ],
                    ),
                    pad: 11,
                    selected: quick == s.$1 && quick != 'Video',
                    tap: () {
                      setState(() {
                        quick = s.$1;
                        platform = 0;
                      });
                      if (link.text.trim().isEmpty) {
                        focus.requestFocus();
                      } else {
                        find();
                      }
                    },
                  ),
                ),
              ),
          ],
        ),
        gap(11),
        heading(
          Icons.access_time_rounded,
          'Recent Downloads',
          end: TextButton(
            onPressed: () => go(2),
            child: const Text('View all  →'),
          ),
        ),
        box(
          library.isEmpty
              ? Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                  children: [
                    Icon(Icons.folder_open, color: mint),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        t(
                          'ভান্ডার খালি মামা!',
                          'Your saved media will appear here.',
                        ),
                        style: sub(14),
                      ),
                    ),
                  ],
                ),
              )
              : Column(children: [for (final j in library.take(3)) saved(j)]),
          pad: 9,
        ),
      ],
    );
  }

  Future<void> remove(String method, [String id = 'all']) async {
    final yes = await showDialog<bool>(
      context: nav.currentState!.overlay!.context,
      builder:
          (ctx) => AlertDialog(
            title: Text(t('হিস্ট্রি সরাবে?', 'Remove history?')),
            content: Text(
              t(
                'সেভ করা ফাইল ফোনেই থাকবে।',
                'Saved files stay on your phone. Active transfers continue.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Remove'),
              ),
            ],
          ),
    );
    if (yes == true) await action(method, id);
  }

  Widget saved(Data j) {
    final fallback = Container(
      color: mint.withValues(alpha: .1),
      alignment: Alignment.center,
      child: Icon(
        j['music'] ? Icons.music_note : Icons.movie_outlined,
        color: mint,
      ),
    );
    return InkWell(
      onTap: () => action('open', j['uri']),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: SizedBox(
                width: 74,
                height: 49,
                child:
                    j['thumbnail'] != null && !j['music']
                        ? Image.network(
                          j['thumbnail'],
                          cacheWidth: 200,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => fallback,
                        )
                        : fallback,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    j['title'],
                    style: bold(14),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  gap(4),
                  Text(
                    "${j['name'].split('.').last.toUpperCase()}  ·  ${bytes(j['size'])}",
                    style: sub(12),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => action('open', j['uri']),
              icon: Icon(Icons.play_circle_outline, color: mint, size: 27),
            ),
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.more_horiz),
              onSelected: (v) {
                if (v == 'Remove history') {
                  remove('remove', j['id']);
                } else if (v == 'Copy link') {
                  Clipboard.setData(ClipboardData(text: j['url']));
                  notice('Link copied');
                } else {
                  action('show', j['folder']);
                }
              },
              itemBuilder:
                  (_) => [
                    for (final s in [
                      'Open folder',
                      'Copy link',
                      'Remove history',
                    ])
                      PopupMenuItem(value: s, child: Text(s)),
                  ],
            ),
          ],
        ),
      ),
    );
  }

  Widget transfers(bool done) {
    final items = done ? library : queue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gap(14),
        heading(
          done ? Icons.layers_outlined : Icons.download_rounded,
          done
              ? t('মামার কালেকশন', 'Library')
              : t('নামতেছে মামা…', 'Downloads'),
          end: ifClear(items, done),
        ),
        gap(12),
        if (items.isEmpty)
          box(
            Column(
              children: [
                gap(35),
                Icon(
                  done ? Icons.folder_open : Icons.cloud_download_outlined,
                  size: 48,
                  color: mint,
                ),
                gap(14),
                Text(
                  t('ভান্ডার খালি মামা!', 'No downloads yet'),
                  style: bold(18),
                ),
                gap(14),
                TextButton(
                  onPressed: () => go(0),
                  child: const Text('New download  →'),
                ),
                gap(32),
              ],
            ),
          ),
        for (final j in items) ...[box(done ? saved(j) : transfer(j)), gap(10)],
      ],
    );
  }

  Widget? ifClear(List<Data> items, bool done) =>
      items.isEmpty
          ? null
          : TextButton(
            onPressed: () => remove(done ? 'clearDone' : 'clearActive'),
            child: const Text('Clear history'),
          );
  Widget transfer(Data j) {
    final state = j['state'];
    final moving = state == 'downloading' || state == 'queued';
    final p = (j['percent'] ?? 0).toDouble() / 100;
    final duration = j['duration'] ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          j['title'],
          style: bold(16),
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        gap(7),
        Text(
          "${j['ext'].toUpperCase()}  ·  ${j['engine']}  ·  $state",
          style: sub(),
        ),
        gap(12),
        TweenAnimationBuilder<double>(
          tween: Tween(end: p),
          duration: Duration(
            milliseconds:
                prefs['motion'] == 'Off' ||
                        (prefs['motion'] != 'Smooth' &&
                            WidgetsBinding
                                .instance
                                .platformDispatcher
                                .accessibilityFeatures
                                .disableAnimations)
                    ? 0
                    : 600,
          ),
          builder:
              (_, v, __) => LinearProgressIndicator(
                value: state == 'saving' ? 1.0 : v,
                minHeight: 6,
                borderRadius: BorderRadius.circular(8),
              ),
        ),
        gap(6),
        Text(
          "${(p * 100).toStringAsFixed(1)}%   ${j['speed'] ?? ''}   ${j['eta'] == null ? '' : clock(j['eta']) + ' left'}",
          style: sub(),
        ),
        if (duration > 0)
          Text("≈ ${clock(duration * p)} / ${clock(duration)}", style: sub()),
        if (j['error'] != null)
          SelectableText(
            j['error'],
            style: TextStyle(
              color: dark ? Colors.orange.shade200 : Colors.red.shade800,
            ),
          ),
        if (state != 'saving')
          Wrap(
            children: [
              TextButton.icon(
                onPressed: () => action(moving ? 'pause' : 'resume', j['id']),
                icon: Icon(moving ? Icons.pause : Icons.play_arrow),
                label: Text(
                  moving
                      ? 'Pause'
                      : state == 'paused'
                      ? 'Resume'
                      : 'Retry',
                ),
              ),
              if (moving || state == 'paused')
                TextButton(
                  onPressed: () => action('cancel', j['id']),
                  child: const Text('Cancel'),
                ),
              if (!moving)
                IconButton(
                  tooltip: 'Remove history',
                  onPressed: () => remove('remove', j['id']),
                  icon: const Icon(Icons.delete_outline),
                ),
            ],
          ),
      ],
    );
  }

  Widget get settings {
    final folder = prefs['folder'] ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gap(13),
        heading(Icons.tune, t('নাট-বল্টু', 'Settings')),
        gap(14),
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('সাজসজ্জা', 'Appearance'), style: bold(16)),
              gap(12),
              Wrap(
                spacing: 7,
                runSpacing: 6,
                children: [
                  for (final entry in accents.entries)
                    ChoiceChip(
                      avatar: CircleAvatar(backgroundColor: Color(entry.value)),
                      showCheckmark: false,
                      label: Text(entry.key),
                      selected: (prefs['accent'] ?? 'Forest') == entry.key,
                      onSelected: (_) => change('accent', entry.key),
                    ),
                ],
              ),
              rowSetting(
                t('থিম', 'Theme'),
                choice<String>(prefs['theme'] ?? 'Dark', [
                  'Dark',
                  'Light',
                  'System',
                ], (v) => change('theme', v)),
              ),
              rowSetting(
                t('ভাষা', 'Language'),
                choice<String>(prefs['language'] ?? 'Banglish', [
                  'Banglish',
                  'English',
                ], (v) => change('language', v)),
              ),
              rowSetting(
                t('লেখার সাইজ', 'Font size'),
                choice<String>(prefs['font'] ?? 'Normal', [
                  'Normal',
                  'Large',
                  'Extra large',
                ], (v) => change('font', v)),
              ),
              rowSetting(
                t('বারের নড়াচড়া', 'Progress motion'),
                choice<String>(prefs['motion'] ?? 'System', [
                  'System',
                  'Smooth',
                  'Off',
                ], (v) => change('motion', v)),
              ),
            ],
          ),
        ),
        gap(12),
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('ফাইল রাখার জায়গা', 'Download folder'), style: bold(16)),
              gap(8),
              Text(
                folder == ''
                    ? 'Downloads / Namamo'
                    : Uri.decodeFull(folder.split('/').last),
                style: sub(),
              ),
              Wrap(
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        final path = await channel.invokeMethod<String>(
                          'folder',
                        );
                        if (path != null) change('folder', path);
                      } on PlatformException catch (e) {
                        notice(e.message ?? 'Cannot open folder');
                      }
                    },
                    icon: const Icon(Icons.folder_open),
                    label: Text(t('ফোল্ডার বাছো', 'Choose folder')),
                  ),
                  if (folder != '')
                    TextButton(
                      onPressed: () => change('folder', ''),
                      child: const Text('Reset'),
                    ),
                ],
              ),
              rowSetting(
                t('ভিডিও কোয়ালিটি', 'Default quality'),
                choice<int>(
                  prefs['quality'] ?? 0,
                  [0, 2160, 1440, 1080, 720, 480, 360],
                  (v) => change('quality', v),
                  label: (v) => v == 0 ? 'Best available' : 'Up to ${v}p',
                ),
              ),
              rowSetting(
                t('একসাথে কয়টা নামবে', 'Parallel downloads'),
                choice<int>(
                  prefs['parallel'] ?? 2,
                  [1, 2, 3],
                  (v) => change('parallel', v),
                  label: (v) => '$v at a time',
                ),
              ),
              rowSetting(
                t('কপি করা লিংক নিজে বসাও', 'Autofill copied links'),
                Switch(
                  value: prefs['auto'] != false,
                  onChanged: (v) => change('auto', v),
                ),
              ),
              rowSetting(
                t('মামার মজার মেসেজ', 'Easter Egg Messages'),
                Switch(
                  value: prefs['eggs'] != false,
                  onChanged: (v) => change('eggs', v),
                ),
              ),
            ],
          ),
        ),
        gap(12),
        box(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading(Icons.memory, 'Download engines'),
              gap(10),
              Text(
                'yt-dlp 2026.12.12  ·  FFmpeg  ·  aria2c  ·  QuickJS',
                style: sub(14),
              ),
              gap(12),
              Text('Namamo for Android  v0.2.0', style: bold(15)),
              gap(4),
              Text(
                t('লিংক দাও, নামায়া দিমু!', 'Video, audio and on-demand HLS'),
                style: sub(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: base,
      brightness: dark ? Brightness.dark : Brightness.light,
    ).copyWith(primary: mint, surface: panel, onSurface: ink);
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: nav,
      scaffoldMessengerKey: messenger,
      theme: ThemeData(
        colorScheme: scheme,
        scaffoldBackgroundColor: bg,
        fontFamilyFallback: const ['Hind'],
        useMaterial3: true,
      ),
      builder:
          (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(
                prefs['font'] == 'Extra large'
                    ? 1.22
                    : prefs['font'] == 'Large'
                    ? 1.12
                    : 1,
              ),
            ),
            child: child!,
          ),
      home: PopScope(
        canPop: tab == 0 && platform == 0,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) go(0);
        },
        child: Scaffold(
          body: SafeArea(
            bottom: false,
            child: Stack(
              children: [
                if (tab == 0)
                  Positioned(
                    top: 12,
                    left: 0,
                    right: 0,
                    child: IgnorePointer(
                      child: ColorFiltered(
                        colorFilter: artwork,
                        child: Image.asset(
                          'src/assets/dashboard-ribbons-clean.webp',
                          fit: BoxFit.cover,
                          height: 167,
                          opacity: AlwaysStoppedAnimation(dark ? 0.42 : .17),
                        ),
                      ),
                    ),
                  ),
                ListView(
                  controller: scroller,
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 18),
                  children: [
                    header,
                    if (tab == 0)
                      home
                    else if (tab == 3)
                      settings
                    else
                      transfers(tab == 2),
                  ],
                ),
              ],
            ),
          ),
          bottomNavigationBar: DecoratedBox(
            decoration: BoxDecoration(
              color: panel,
              border: Border(top: BorderSide(color: line)),
            ),
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  for (int i = 0; i < 4; i++)
                    Expanded(
                      child: InkWell(
                        onTap: () => go(i),
                        child: Container(
                          margin: const EdgeInsets.all(5),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(13),
                            color:
                                tab == i ? mint.withValues(alpha: .14) : null,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Badge(
                                isLabelVisible: i == 1 && active > 0,
                                label: Text('$active'),
                                backgroundColor: base,
                                textColor: Colors.black,
                                child: Icon(
                                  [
                                    Icons.home_rounded,
                                    Icons.file_download_outlined,
                                    Icons.layers_outlined,
                                    Icons.settings_outlined,
                                  ][i],
                                  color: i == tab ? mint : muted,
                                  size: 25,
                                ),
                              ),
                              gap(3),
                              FittedBox(
                                child: Text(
                                  [
                                    'Home',
                                    'Downloads',
                                    'Library',
                                    'Settings',
                                  ][i],
                                  style: TextStyle(
                                    color: i == tab ? mint : muted,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

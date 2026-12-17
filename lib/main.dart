// lib/main.dart
import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'auth_screens.dart';
import 'db.dart';
import 'server.dart';
import 'dart:isolate';

const bundleVersion = '1'; // bump when assets/bundle.zip changes

/// Extracts foods, images and screens into phone storage on first launch.
Future<String> install() async {
  final web = '${(await getApplicationDocumentsDirectory()).path}/web';
  final marker = File('$web/.v$bundleVersion');
  if (!marker.existsSync()) {
    final data = await rootBundle.load('assets/bundle.zip');
    final bytes = data.buffer.asUint8List();
    await Isolate.run(() {
      for (final f in ZipDecoder().decodeBytes(bytes)) {
        if (!f.isFile) continue;
        File('$web/${f.name}')
          ..createSync(recursive: true)
          ..writeAsBytesSync(f.content as List<int>);
      }
    });
    marker.createSync();
  }
  return web;
}

const _burgundy = Color(0xFF800020);

/// App-wide theme: burgundy, white pages, Figtree (falls back if the font isn't bundled).
ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: _burgundy).copyWith(
    primary: _burgundy,
    onPrimary: Colors.white,
    surface: Colors.white,
    surfaceTint: Colors.transparent,
    onSurface: const Color(0xFF34000D),
    outline: const Color(0xFFF0DDE1),
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Figtree',
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.white,
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: _burgundy),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: _burgundy),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    // Login / sign-up / quick-login happen first; the diet planner only starts after that.
    home: AuthGate(
      homeBuilder: (context, logout, locked) => Home(onLogout: logout, locked: locked),
    ),
  ));
}

class Home extends StatefulWidget {
  const Home({super.key, required this.onLogout, this.locked = false});
  final VoidCallback onLogout;
  final bool locked; // PIN/fingerprint screen is covering the app
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  WebViewController? web;
  LocalServer? server;
  String? error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    server?.stop(); // logging out must not leave the local server running
    super.dispose();
  }

  /// Reads the name / phone saved on this phone at login and hands them to the page, which
  /// uses them in place of the gym name and the avatar letters.
  Future<void> _sendUser() async {
    final c = web;
    if (c == null) return;
    try {
      const store = FlutterSecureStorage();
      final phone = (await store.read(key: 'username') ?? '').trim();
      var name = (await store.read(key: 'name') ?? '').trim();
      if (name.isEmpty) name = phone;
      if (name.isEmpty) return;
      final words = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
      final initials = words.take(2).map((w) => String.fromCharCode(w.runes.first)).join().toUpperCase();
      final user = jsonEncode({'name': name, 'phone': phone, 'initials': initials});
      await c.runJavaScript('try{var u=$user;sessionStorage.setItem("appUser",JSON.stringify(u));'
          'if(window.applyUser)window.applyUser(u);}catch(e){}');
    } catch (_) {} // the page keeps its default text and shows it after a moment
  }

  Future<void> _start() async {
    try {
      final dir = await install();
      server = LocalServer(await openDb(dir), dir);
      final url = await server!.start();
      final c = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.white)
        // the poster page sends its image/PDF files to this channel
        ..addJavaScriptChannel('ReactNativeWebView', onMessageReceived: _save)
        ..setNavigationDelegate(NavigationDelegate(
          onPageFinished: (_) => _sendUser(),
          onNavigationRequest: (r) {
            // The WhatsApp contact link opens outside the app.
            if (r.url.startsWith('https://wa.me/')) {
              _openWhatsApp(r.url);
              return NavigationDecision.prevent;
            }
            // The "Log out" link in the web screens points here.
            if (r.url.startsWith('http://127.0.0.1:') && Uri.parse(r.url).path == '/app/logout/') {
              widget.onLogout();
              return NavigationDecision.prevent;
            }
            return r.url.startsWith('http://127.0.0.1:')
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
        ))
        ..loadRequest(Uri.parse(url));
      if (mounted) setState(() => web = c);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> _openWhatsApp(String url) async {
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {} // nothing on the phone can open the link
  }

  /// PREPARE_FILES writes the files ahead of time; SHARE_FILES only opens the share sheet.
  Future<void> _save(JavaScriptMessage m) async {
    final msg = jsonDecode(m.message);
    final dir = await getTemporaryDirectory();
    final files = <XFile>[];
    for (final f in msg['files']) {
      final file = File('${dir.path}/${f['name']}');
      if (f['base64'] != null) file.writeAsBytesSync(base64Decode(f['base64']));
      files.add(XFile(file.path, mimeType: f['mime']));
    }
    if (msg['type'] == 'PREPARE_FILES') return;
    await SharePlus.instance.share(ShareParams(files: files));
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) async {
          if (popped) return;
          if (widget.locked) return SystemNavigator.pop(); // back on the lock screen leaves the app
          web != null && await web!.canGoBack() ? web!.goBack() : SystemNavigator.pop();
        },
        child: Scaffold(
          body: SafeArea(
            child: web != null
                ? WebViewWidget(controller: web!)
                : Center(child: error == null ? const CircularProgressIndicator() : Text(error!)),
          ),
        ),
      );
}
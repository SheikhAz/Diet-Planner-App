// lib/auth_service.dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:local_auth/local_auth.dart';

/// Override per build: flutter run --dart-define=API_BASE=http://10.0.2.2:8000
const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'https://entergym.in');

const maxPinFails = 5;
const pinLength = 4;

/// PIN / fingerprint are used ONLY to log in again after a logout or the monthly expiry.
enum QuickMethod { none, fingerprint, pin }

extension QuickMethodX on QuickMethod {
  static QuickMethod parse(String? s) =>
      QuickMethod.values.firstWhere((m) => m.name == s, orElse: () => QuickMethod.none);
}

class AuthException implements Exception {
  AuthException(this.code, this.message, {this.status = 0});
  final String code, message;
  final int status;
  @override
  String toString() => message;
}

/// Result of asking the server "is this phone still the logged-in one?"
class SessionCheck {
  const SessionCheck.valid() : ended = false, offline = false, message = '';
  const SessionCheck.offline() : ended = false, offline = true, message = '';
  const SessionCheck.ended(this.message) : ended = true, offline = false;
  final bool ended, offline;
  final String message;
}

enum PinResult { ok, wrong, tooMany }

class AuthService {
  AuthService() : _s = const FlutterSecureStorage();
  final FlutterSecureStorage _s;
  final _bio = LocalAuthentication();

  String? _token, _name, _username, _deviceKey, _email;
  DateTime? _expires, _firstLogin;
  QuickMethod method = QuickMethod.none;
  bool setupDone = false;
  String? _deviceId;
  String _deviceName = 'Android phone';
  int pinFails = 0;

  String get displayName => (_name?.isNotEmpty ?? false) ? _name! : (_username ?? '');
  String get username => _username ?? '';
  String get email => _email ?? '';

  /// First login / sign-up on this phone for the current 30-day cycle (the expiry counts from here).
  DateTime? get firstLoginAt => _firstLogin;
  DateTime? get expiresAt => _expires;

  /// This phone remembers a user who set up PIN/fingerprint (survives logout and expiry).
  bool get hasQuickLogin => _deviceKey != null && _username != null && method != QuickMethod.none;
  bool get hasSession => _token != null && _expires != null && _expires!.isAfter(DateTime.now());

  // ───────────── storage ─────────────
  Future<void> load() async {
    _token = await _s.read(key: 'token');
    _expires = DateTime.tryParse(await _s.read(key: 'expires') ?? '');
    _name = await _s.read(key: 'name');
    _username = await _s.read(key: 'username');
    _deviceKey = await _s.read(key: 'device_key');
    _email = await _s.read(key: 'email');
    _firstLogin = DateTime.tryParse(await _s.read(key: 'first_login_at') ?? '');
    method = QuickMethodX.parse(await _s.read(key: 'method'));
    setupDone = await _s.read(key: 'setup_done') == '1';
    pinFails = int.tryParse(await _s.read(key: 'pin_fails') ?? '') ?? 0;
    try {
      final a = await DeviceInfoPlugin().androidInfo; // e.g. "samsung SM-A546E"
      final maker = a.manufacturer.isEmpty ? '' : '${a.manufacturer[0].toUpperCase()}${a.manufacturer.substring(1)} ';
      _deviceName = '$maker${a.model}'.trim();
    } catch (_) {} // keep the generic fallback
    _deviceId = await _s.read(key: 'device_id');
    if (_deviceId == null) {
      final r = Random.secure();
      _deviceId = List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
      await _s.write(key: 'device_id', value: _deviceId); // survives logout, identifies this phone
    }
    if (_token != null && !hasSession) await clearSession(); // a month passed: ask phone + PIN again
  }

  /// End the session but KEEP the saved PIN/fingerprint login, so the user only types phone + PIN next time.
  Future<void> clearSession() async {
    await _s.delete(key: 'token');
    await _s.delete(key: 'expires');
    _token = null;
    _expires = null;
  }

  /// Forget everything about the user on this phone (keeps the device id). Password login is needed next.
  Future<void> clearAll() async {
    await clearSession();
    for (final k in ['name', 'username', 'method', 'setup_done', 'pin_hash', 'pin_salt', 'pin_fails', 'device_key', 'email', 'first_login_at']) {
      await _s.delete(key: k);
    }
    _name = _username = _deviceKey = _email = null;
    _firstLogin = null;
    method = QuickMethod.none;
    setupDone = false;
    pinFails = 0;
  }

  // ───────────── http ─────────────
  Future<Map<String, dynamic>> _call(String path, {Map<String, Object?>? body, bool auth = false}) async {
    final uri = Uri.parse('$apiBase/api/mobile/auth/$path');
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (auth && _token != null) 'Authorization': 'Bearer $_token',
    };
    http.Response r;
    try {
      final req = body == null && path == 'session/'
          ? http.get(uri, headers: headers)
          : http.post(uri, headers: headers, body: jsonEncode(body ?? {}));
      r = await req.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw AuthException('network', 'The server took too long to respond. Try again.');
    } on SocketException {
      throw AuthException('network', 'No internet connection. Please connect and try again.');
    } on http.ClientException {
      throw AuthException('network', 'No internet connection. Please connect and try again.');
    }
    Map<String, dynamic> data;
    try {
      data = jsonDecode(r.body) as Map<String, dynamic>;
    } catch (_) {
      throw AuthException('server', 'Unexpected server response (${r.statusCode}).', status: r.statusCode);
    }
    if (r.statusCode >= 200 && r.statusCode < 300 && data['ok'] == true) return data;
    var message = '${data['message'] ?? data['detail'] ?? 'Something went wrong.'}';
    final fields = data['fields'];
    if (fields is Map && fields.isNotEmpty) {
      message = fields.values.expand((v) => v is List ? v : [v]).map((e) => '$e').join('\n');
    }
    throw AuthException('${data['code'] ?? 'error'}', message, status: r.statusCode);
  }

  Map<String, Object?> get _device => {'device_id': _deviceId, 'device_name': _deviceName};

  // ───────────── login / signup ─────────────
  Future<void> login(String phone, String password) async =>
      _finish(await _call('login/', body: {'username': phone, 'password': password, ..._device}));

  /// Call only AFTER the PIN/fingerprint was verified on the phone.
  Future<void> quickLogin() async {
    try {
      await _finish(
        await _call('quick-login/', body: {'username': _username, 'device_key': _deviceKey, ..._device}),
        keepQuick: true,
      );
    } on AuthException catch (e) {
      if (e.code == 'invalid_device_key') await clearAll(); // password changed / key revoked
      rethrow;
    }
  }

  Future<void> signup({required String phone, required String password, String email = '', String name = ''}) async =>
      _finish(
        await _call('signup/', body: {
          'username': phone, 'password1': password, 'password2': password,
          if (email.isNotEmpty) 'email': email,
          if (name.isNotEmpty) 'first_name': name,
          ..._device,
        }),
        name: name,
        email: email, // kept on the phone after sign-up (the password is never stored)
      );

  /// Server handed us a PENDING token. Tell the server the login worked; only then does it
  /// become the active session and the previous phone (if any) get logged out.
  Future<void> _finish(Map<String, dynamic> d, {bool keepQuick = false, String? name, String? email}) async {
    // Profile saved on this phone is sent along so the server can fill in a missing name/email.
    final myName = (name?.isNotEmpty ?? false) ? name : (keepQuick ? _name : null);
    final myEmail = (email?.isNotEmpty ?? false) ? email : (keepQuick ? _email : null);
    // A password login starts fresh: never mix the previous account's PIN with the new login.
    keepQuick ? await clearSession() : await clearAll();
    _token = d['token'] as String;
    try {
      final c = await _call('confirm/', auth: true, body: {
        if (myName?.isNotEmpty ?? false) 'name': myName,
        if (myEmail?.isNotEmpty ?? false) 'email': myEmail,
      });
      final user = (c['user'] ?? d['user']) as Map;
      _expires = DateTime.parse('${c['expires_at']}');
      _firstLogin = DateTime.tryParse('${c['first_login_at']}');
      final sName = '${user['name'] ?? ''}', sEmail = '${user['email'] ?? ''}';
      _name = sName.isNotEmpty ? sName : (myName ?? '');
      _email = sEmail.isNotEmpty ? sEmail : (myEmail ?? '');
      _username = '${user['username'] ?? ''}';
    } catch (_) {
      _token = null;
      rethrow;
    }
    await _s.write(key: 'token', value: _token);
    await _s.write(key: 'expires', value: _expires!.toIso8601String());
    await _s.write(key: 'name', value: _name);
    await _s.write(key: 'username', value: _username);
    await _s.write(key: 'email', value: _email);
    // Kept across logouts: a logout + login inside the same 30 days does not move the expiry.
    if (_firstLogin != null) await _s.write(key: 'first_login_at', value: _firstLogin!.toIso8601String());
  }

  /// Called on launch, on resume and every few minutes while open.
  Future<SessionCheck> checkSession() async {
    if (!hasSession) return const SessionCheck.ended('Your session expired. Please log in again.');
    try {
      await _call('session/', auth: true);
      return const SessionCheck.valid();
    } on AuthException catch (e) {
      if (e.status == 401) return SessionCheck.ended(e.message);
      return const SessionCheck.offline(); // network or 5xx: the app blocks use until we are online
    }
  }

  Future<void> logout() async {
    try {
      if (_token != null) await _call('logout/', auth: true);
    } catch (_) {} // best effort: local logout always happens
    await clearSession(); // keeps PIN login: next time only phone number + PIN
  }

  // ───────────── quick unlock (fingerprint / PIN / MPIN) ─────────────
  Future<bool> biometricAvailable() async {
    try {
      return await _bio.isDeviceSupported() && (await _bio.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> _askBiometric(String reason) async {
    try {
      return await _bio.authenticate(localizedReason: reason, biometricOnly: true);
    } catch (_) {
      return false;
    }
  }

  Future<bool> unlockWithFingerprint() => _askBiometric('Unlock Diet Planner');

  Future<bool> enableFingerprint() async {
    if (!await _askBiometric('Confirm your fingerprint to turn on fingerprint login')) return false;
    await _setMethod(QuickMethod.fingerprint);
    return true;
  }

  Future<void> enablePin(String pin) async {
    await _setMethod(QuickMethod.pin, pin: pin);
  }

  Future<void> skipSetup() async {
    setupDone = true;
    await _s.write(key: 'setup_done', value: '1');
  }

  Future<PinResult> unlockWithPin(String pin) async {
    final salt = base64Decode(await _s.read(key: 'pin_salt') ?? '');
    final good = await _s.read(key: 'pin_hash');
    if (good != null && _hash(pin, salt) == good) {
      pinFails = 0;
      await _s.write(key: 'pin_fails', value: '0');
      return PinResult.ok;
    }
    pinFails++;
    await _s.write(key: 'pin_fails', value: '$pinFails');
    return pinFails >= maxPinFails ? PinResult.tooMany : PinResult.wrong;
  }

  /// Registers the choice with Django (which returns a random device key), then saves
  /// everything on the phone. The PIN itself never leaves the phone. Throws if offline.
  Future<void> _setMethod(QuickMethod m, {String? pin}) async {
    final res = await _call('quick-unlock/', body: {'method': m.name}, auth: true);
    final key = '${res['device_key']}';
    if (pin != null) {
      final salt = List.generate(16, (_) => Random.secure().nextInt(256));
      await _s.write(key: 'pin_salt', value: base64Encode(salt));
      await _s.write(key: 'pin_hash', value: _hash(pin, salt));
    }
    await _s.write(key: 'device_key', value: key);
    await _s.write(key: 'method', value: m.name);
    await _s.write(key: 'setup_done', value: '1');
    await _s.write(key: 'pin_fails', value: '0');
    _deviceKey = key;
    method = m;
    setupDone = true;
    pinFails = 0;
  }

  /// Salted, iterated SHA-256. The value sits inside Android Keystore-backed storage, and
  /// guesses are capped by [maxPinFails], after which the password is required again.
  String _hash(String pin, List<int> salt) {
    var h = [...salt, ...utf8.encode(pin)];
    for (var i = 0; i < 20000; i++) {
      h = sha256.convert([...h, ...salt]).bytes;
    }
    return base64Encode(h);
  }
}
// lib/auth_screens.dart
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'auth_service.dart';

// ───────── theme tokens (match the EnterGYM web template) ─────────
const _brand = Color(0xFF800020);
const _accent = _brand;
const _tint = Color(0xFFF8EBEE);
const _line = Color(0xFFF0DDE1);
const _ink = Color(0xFF34000D);
const _muted = Color(0xFF865661);
const _errorRed = Color(0xFFB3261E);
const _font = 'Figtree'; // falls back to the default font if Figtree isn't bundled

// ═════════════════════════ Shared design pieces ═════════════════════════

InputDecoration _fieldDec(String label, IconData icon, {Widget? suffix}) {
  OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    labelText: label,
    counterText: '',
    prefixIcon: Icon(icon, size: 20),
    suffixIcon: suffix,
    prefixIconColor: _muted,
    suffixIconColor: _muted,
    labelStyle: const TextStyle(color: _muted, fontFamily: _font),
    floatingLabelStyle: const TextStyle(color: _accent, fontWeight: FontWeight.w600, fontFamily: _font),
    errorStyle: const TextStyle(color: _errorRed, fontFamily: _font),
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    filled: true,
    fillColor: Colors.white,
    border: b(_line),
    enabledBorder: b(_line),
    disabledBorder: b(_line),
    focusedBorder: b(_accent, 2),
    errorBorder: b(_errorRed),
    focusedErrorBorder: b(_errorRed, 2),
  );
}

ButtonStyle _linkStyle() => TextButton.styleFrom(
      foregroundColor: _accent,
      textStyle: const TextStyle(fontFamily: _font, fontWeight: FontWeight.w700, fontSize: 14),
    );

/// Barbell + "EnterGYM / Diet Planner".
class _Brand extends StatelessWidget {
  const _Brand();
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: const [
        _Logo(size: 58),
        SizedBox(width: 12),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('EnterGYM',
              style: TextStyle(fontFamily: _font, fontSize: 18, fontWeight: FontWeight.w800, color: _ink)),
          Text('Diet Planner', style: TextStyle(fontFamily: _font, fontSize: 13, color: _muted)),
        ]),
      ]);
}

class _Headline extends StatelessWidget {
  const _Headline(this.text, {this.size = 44});
  final String text;
  final double size;
  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
          fontFamily: _font,
          fontSize: size,
          height: 1.05,
          fontWeight: FontWeight.w800,
          letterSpacing: -size * .03,
          color: _ink,
        ),
      );
}

class _Lead extends StatelessWidget {
  const _Lead(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Text(text, style: const TextStyle(fontFamily: _font, fontSize: 16, height: 1.45, color: _muted));
}

class _Banner extends StatelessWidget {
  const _Banner(this.text, {required this.isError});
  final String text;
  final bool isError;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _tint,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isError ? _accent : _line),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontFamily: _font,
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: isError ? _accent : _ink,
          ),
        ),
      );
}

class _PrimaryButton extends StatefulWidget {
  const _PrimaryButton({required this.label, required this.onPressed, this.busy = false, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final IconData? icon;

  @override
  State<_PrimaryButton> createState() => _PrimaryButtonState();
}

class _PrimaryButtonState extends State<_PrimaryButton> with SingleTickerProviderStateMixin {
  // One glossy sweep every ~3 seconds (the colour of the button itself is unchanged).
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _shine() => IgnorePointer(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: LayoutBuilder(builder: (context, box) {
            final w = box.maxWidth, band = w * .26;
            return AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                // sweep during the first half of the cycle, rest during the second half
                final t = Curves.easeInOut.transform((_c.value / .5).clamp(0.0, 1.0));
                return Stack(children: [
                  Positioned(
                    left: -band * 1.5 + t * (w + band * 3),
                    top: -24,
                    bottom: -24,
                    width: band,
                    child: Transform.rotate(
                      angle: .5,
                      child: const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0x00FFFFFF), Color(0x4DFFFFFF), Color(0x00FFFFFF)],
                            stops: [0, .5, 1],
                          ),
                        ),
                      ),
                    ),
                  ),
                ]);
              },
            );
          }),
        ),
      );

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 54,
        width: double.infinity,
        child: Stack(children: [
          Positioned.fill(
            child: FilledButton(
              onPressed: widget.busy ? null : widget.onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0x99800020),
                disabledForegroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                textStyle: const TextStyle(fontFamily: _font, fontSize: 17, fontWeight: FontWeight.w700),
              ),
              child: widget.busy
                  ? const SizedBox(
                      width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      if (widget.icon != null) ...[Icon(widget.icon, size: 22), const SizedBox(width: 8)],
                      Text(widget.label),
                    ]),
            ),
          ),
          // RepaintBoundary: the moving shine repaints on its own layer, not the whole screen.
          if (!widget.busy) Positioned.fill(child: RepaintBoundary(child: _shine())),
        ]),
      );
}

/// Screen frame: white page, centred, scrollable, max 420 wide.
class _Frame extends StatelessWidget {
  const _Frame({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: child),
            ),
          ),
        ),
      );
}

enum _Stage { boot, auth, quick, setup, ready }

/// Decides what the user sees:
///   no session  → phone + PIN/fingerprint (if set up on this phone) or phone + password
///   first login → one-time PIN / fingerprint setup
///   session ok  → straight into the app (no PIN prompt on every open)
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.homeBuilder});

  /// Builds the real app. `covered` is true while a full-screen message (no internet) hides it.
  final Widget Function(BuildContext context, VoidCallback logout, bool covered) homeBuilder;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> with WidgetsBindingObserver {
  final auth = AuthService();
  _Stage stage = _Stage.boot;
  bool homeStarted = false, offline = false, retrying = false, forcePassword = false;
  String? notice;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _boot();
    // Notice "you were logged in on another phone" even if the app stays open.
    _timer = Timer.periodic(const Duration(minutes: 5), (_) => _verify());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  _Stage get _loggedOutStage => auth.hasQuickLogin && !forcePassword ? _Stage.quick : _Stage.auth;

  Future<void> _boot() async {
    await auth.load();
    if (!mounted) return;
    if (!auth.hasSession) return setState(() => stage = _loggedOutStage);
    // Online check first: the app cannot be used offline.
    final r = await auth.checkSession();
    if (!mounted) return;
    if (r.ended) return _end(r.message);
    offline = r.offline;
    final needSetup = auth.method == QuickMethod.none && !auth.setupDone;
    setState(() {
      stage = needSetup ? _Stage.setup : _Stage.ready;
      homeStarted = !needSetup;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _verify();
  }

  Future<void> _verify() async {
    if (stage != _Stage.ready && stage != _Stage.setup) return;
    final r = await auth.checkSession();
    if (!mounted) return;
    if (r.ended) return _end(r.message);
    if (offline != r.offline) setState(() => offline = r.offline);
  }

  Future<void> _retry() async {
    setState(() => retrying = true);
    await _verify();
    if (mounted) setState(() => retrying = false);
  }

  /// Session ended (expired / logged in elsewhere). The saved PIN login is kept.
  Future<void> _end(String message) async {
    await auth.clearSession();
    if (!mounted) return;
    setState(() {
      forcePassword = false;
      stage = _loggedOutStage;
      notice = message;
      homeStarted = false;
      offline = false;
    });
  }

  /// PIN no longer usable (too many wrong tries / server says key invalid): password is required.
  Future<void> _needPassword(String message) async {
    await auth.clearAll();
    if (!mounted) return;
    setState(() {
      forcePassword = true;
      stage = _Stage.auth;
      notice = message;
      homeStarted = false;
    });
  }

  void _loggedIn() => setState(() {
        notice = null;
        forcePassword = false;
        final needSetup = auth.method == QuickMethod.none && !auth.setupDone;
        stage = needSetup ? _Stage.setup : _Stage.ready;
        homeStarted = !needSetup;
      });

  void _setupDone() => setState(() {
        stage = _Stage.ready;
        homeStarted = true;
      });

  Future<void> _logout() async {
    await auth.logout(); // ends the session; PIN login stays for next time
    if (!mounted) return;
    setState(() {
      forcePassword = false;
      stage = _loggedOutStage;
      notice = null;
      homeStarted = false;
      offline = false;
    });
  }

  /// Smooth hand-over between screens: the login / PIN / setup screens fade and slide in softly.
  /// The WebView (stage ready) is never faded, because fading a platform view looks glitchy.
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, anim) => child.key == const ValueKey(_Stage.ready)
            ? child
            : FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, .02), end: Offset.zero).animate(anim),
                  child: child,
                ),
              ),
        child: KeyedSubtree(key: ValueKey(stage), child: _screen()),
      );

  Widget _screen() {
    switch (stage) {
      case _Stage.boot:
        return const Scaffold(backgroundColor: Colors.white, body: Center(child: _Logo(size: 96)));
      case _Stage.auth:
        return AuthScreen(
          auth: auth,
          notice: notice,
          onDone: _loggedIn,
          onBack: auth.hasQuickLogin ? () => setState(() { forcePassword = false; notice = null; stage = _Stage.quick; }) : null,
        );
      case _Stage.quick:
        return QuickLoginScreen(
          auth: auth,
          notice: notice,
          onDone: _loggedIn,
          onUsePassword: () => setState(() { forcePassword = true; notice = null; stage = _Stage.auth; }),
          onNeedPassword: _needPassword,
        );
      case _Stage.setup:
        if (offline) return NoInternetScreen(busy: retrying, onRetry: _retry);
        return QuickUnlockSetup(auth: auth, onDone: _setupDone);
      case _Stage.ready:
        return Stack(children: [
          if (homeStarted)
            KeyedSubtree(key: const ValueKey('home'), child: widget.homeBuilder(context, _logout, offline)),
          if (offline) Positioned.fill(child: NoInternetScreen(busy: retrying, onRetry: _retry)),
        ]);
    }
  }
}

/// Shown instead of the app whenever the phone cannot reach the server.
class NoInternetScreen extends StatelessWidget {
  const NoInternetScreen({super.key, required this.onRetry, this.busy = false});
  final VoidCallback onRetry;
  final bool busy;

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        child: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 84,
                    height: 84,
                    decoration: const BoxDecoration(shape: BoxShape.circle, color: _tint),
                    child: const Icon(Icons.wifi_off, size: 38, color: _accent),
                  ),
                  const SizedBox(height: 22),
                  const _Headline('No internet\nconnection.', size: 34),
                  const SizedBox(height: 12),
                  const Text(
                    'Connect to Wi-Fi or mobile data to use Diet Planner.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: _font, fontSize: 16, height: 1.45, color: _muted),
                  ),
                  const SizedBox(height: 26),
                  _PrimaryButton(label: 'Try again', busy: busy, onPressed: onRetry),
                ]),
              ),
            ),
          ),
        ),
      );
}

// ═════════════════════════ Login / Sign up ═════════════════════════

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.auth, required this.onDone, this.notice, this.onBack});
  final AuthService auth;
  final VoidCallback onDone;
  final VoidCallback? onBack;
  final String? notice;
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _phone = TextEditingController(), _pass = TextEditingController(),
      _pass2 = TextEditingController(), _email = TextEditingController(), _name = TextEditingController();
  bool signup = false, busy = false, hide = true;
  String? error;

  @override
  void dispose() {
    for (final c in [_phone, _pass, _pass2, _email, _name]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() { busy = true; error = null; });
    try {
      if (signup) {
        await widget.auth.signup(
            phone: _phone.text.trim(), password: _pass.text, email: _email.text.trim(), name: _name.text.trim());
      } else {
        await widget.auth.login(_phone.text.trim(), _pass.text);
      }
      if (mounted) widget.onDone();
    } on AuthException catch (e) {
      if (mounted) setState(() => error = e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _setMode(bool s) => setState(() { signup = s; error = null; });

  Widget _modeToggle() {
    Widget seg(String label, bool value) {
      final on = signup == value;
      return Expanded(
        child: GestureDetector(
          onTap: busy ? null : () => _setMode(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: on ? _accent : Colors.transparent,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontFamily: _font,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: on ? Colors.white : _accent,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: _tint, borderRadius: BorderRadius.circular(99)),
      child: Row(children: [seg('Log in', false), seg('Sign up', true)]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final msg = error ?? widget.notice;
    return _Frame(
      child: Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Brand(),
          const SizedBox(height: 32),
          _Headline(signup ? 'Create your\naccount.' : 'Welcome\nback.'),
          const SizedBox(height: 12),
          const _Lead('Create personalized nutrition plans and keep every member on track.'),
          const SizedBox(height: 24),
          _modeToggle(),
          const SizedBox(height: 20),
          if (msg != null) _Banner(msg, isError: error != null),
          if (signup) ...[
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: _fieldDec('Name', Icons.person_outline),
              validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter your name' : null,
            ),
            const SizedBox(height: 14),
          ],
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.username],
            maxLength: 10,
            decoration: _fieldDec('Phone number', Icons.phone_outlined),
            validator: (v) => RegExp(r'^[6-9]\d{9}$').hasMatch((v ?? '').trim())
                ? null
                : 'Enter a valid 10-digit mobile number',
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _pass,
            obscureText: hide,
            autofillHints: [signup ? AutofillHints.newPassword : AutofillHints.password],
            decoration: _fieldDec(
              'Password',
              Icons.lock_outline,
              suffix: IconButton(
                icon: Icon(hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                onPressed: () => setState(() => hide = !hide),
              ),
            ),
            validator: (v) =>
                (v == null || v.isEmpty) ? 'Required' : (signup && v.length < 8 ? 'At least 8 characters' : null),
          ),
          if (signup) ...[
            const SizedBox(height: 14),
            TextFormField(
              controller: _pass2,
              obscureText: hide,
              decoration: _fieldDec('Confirm password', Icons.lock_reset_outlined),
              validator: (v) => v != _pass.text ? 'Passwords do not match' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: _fieldDec('Email', Icons.mail_outline),
              validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch((v ?? '').trim())
                  ? null
                  : 'Enter a valid email address',
            ),
          ],
          const SizedBox(height: 22),
          _PrimaryButton(label: signup ? 'Create account' : 'Log in', busy: busy, onPressed: _submit),
          if (widget.onBack != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: TextButton(
                  onPressed: busy ? null : widget.onBack,
                  style: _linkStyle(),
                  child: const Text('Back to PIN / fingerprint login'),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// EnterGYM logo (assets/images/Logo.png).
class _Logo extends StatelessWidget {
  const _Logo({this.size = 58});
  final double size;
  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/images/Logo.png', width: size, height: size, fit: BoxFit.contain);
}

// ═════════════════════════ Quick-login setup (once, after sign up / password login) ═════════════════════════

class QuickUnlockSetup extends StatefulWidget {
  const QuickUnlockSetup({super.key, required this.auth, required this.onDone});
  final AuthService auth;
  final VoidCallback onDone;
  @override
  State<QuickUnlockSetup> createState() => _QuickUnlockSetupState();
}

class _QuickUnlockSetupState extends State<QuickUnlockSetup> {
  bool pinStep = false; // typing the PIN
  String? first, error;
  bool bioOk = false, busy = false;
  final _ctl = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.auth.biometricAvailable().then((v) => mounted ? setState(() => bioOk = v) : null);
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _fingerprint() async {
    setState(() { busy = true; error = null; });
    try {
      final ok = await widget.auth.enableFingerprint();
      if (!mounted) return;
      setState(() => busy = false);
      ok ? widget.onDone() : setState(() => error = 'Fingerprint was not confirmed. Try again or use a PIN.');
    } on AuthException catch (e) {
      if (mounted) setState(() { busy = false; error = e.message; });
    }
  }

  Future<void> _codeEntered(String code) async {
    if (first == null) {
      setState(() { first = code; error = null; _ctl.clear(); });
    } else if (first == code) {
      setState(() => busy = true);
      try {
        await widget.auth.enablePin(code);
        if (mounted) widget.onDone();
      } on AuthException catch (e) {
        if (mounted) setState(() { busy = false; first = null; error = e.message; _ctl.clear(); });
      }
    } else {
      setState(() { first = null; error = 'PINs did not match. Start again.'; _ctl.clear(); });
    }
  }

  @override
  Widget build(BuildContext context) => _Frame(child: pinStep ? _entry() : _chooser());

  Widget _chooser() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const _Brand(),
        const SizedBox(height: 32),
        const _Headline('Log in\nfaster.'),
        const SizedBox(height: 12),
        const _Lead('Next time, just use your phone number and a 4-digit PIN or your fingerprint. No password needed.'),
        const SizedBox(height: 24),
        if (error != null) _Banner(error!, isError: true),
        _OptionTile(
          icon: Icons.fingerprint,
          title: 'Fingerprint',
          subtitle: bioOk ? 'Use your phone fingerprint' : 'Not available on this phone',
          onTap: bioOk && !busy ? _fingerprint : null,
        ),
        const SizedBox(height: 12),
        _OptionTile(
          icon: Icons.pin_outlined,
          title: '4-digit PIN',
          subtitle: 'Quick and simple',
          onTap: busy ? null : () => setState(() { pinStep = true; first = error = null; }),
        ),
        const SizedBox(height: 12),
        Center(
          child: TextButton(
            onPressed: busy ? null : () async { await widget.auth.skipSetup(); widget.onDone(); },
            style: _linkStyle(),
            child: const Text('Skip for now'),
          ),
        ),
      ]);

  Widget _entry() => Column(children: [
        Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            icon: const Icon(Icons.arrow_back, color: _accent),
            onPressed: busy ? null : () => setState(() { pinStep = false; first = null; _ctl.clear(); }),
          ),
        ),
        const SizedBox(height: 8),
        const _Logo(size: 72),
        const SizedBox(height: 20),
        _Headline(first == null ? 'Choose a PIN' : 'Confirm\nyour PIN', size: 34),
        const SizedBox(height: 10),
        Text(
          first == null ? 'Pick $pinLength digits you will remember.' : 'Enter the same PIN once more.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontFamily: _font, fontSize: 15, color: _muted),
        ),
        const SizedBox(height: 28),
        busy ? const CircularProgressIndicator() : PinInput(controller: _ctl, length: pinLength, onCompleted: _codeEntered),
        if (error != null) Padding(padding: const EdgeInsets.only(top: 20), child: _Banner(error!, isError: true)),
      ]);
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final on = onTap != null;
    return Material(
      color: _tint,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(shape: BoxShape.circle, color: on ? _accent : const Color(0xFFC9B3B8)),
              child: Icon(icon, color: Colors.white),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    style: TextStyle(
                        fontFamily: _font, fontSize: 16, fontWeight: FontWeight.w700, color: on ? _ink : _muted)),
                Text(subtitle, style: const TextStyle(fontFamily: _font, fontSize: 13, color: _muted)),
              ]),
            ),
            Icon(Icons.chevron_right, color: on ? _accent : _muted),
          ]),
        ),
      ),
    );
  }
}

// ═════════════════════════ Quick login: phone number + PIN / fingerprint ═════════════════════════

/// Shown after a logout or when the 30 days are over. The PIN is checked on the phone; only then
/// does the app ask Django for a new session.
class QuickLoginScreen extends StatefulWidget {
  const QuickLoginScreen({
    super.key, required this.auth, required this.onDone, required this.onUsePassword,
    required this.onNeedPassword, this.notice,
  });
  final AuthService auth;
  final String? notice;
  final VoidCallback onDone, onUsePassword;
  final ValueChanged<String> onNeedPassword;
  @override
  State<QuickLoginScreen> createState() => _QuickLoginScreenState();
}

class _QuickLoginScreenState extends State<QuickLoginScreen> {
  final _phone = TextEditingController(), _pin = TextEditingController();
  String? error;
  bool busy = false;

  bool get isPin => widget.auth.method == QuickMethod.pin;

  @override
  void dispose() {
    _phone.dispose();
    _pin.dispose();
    super.dispose();
  }

  /// null when the typed number is the one saved on this phone.
  String? _phoneError() {
    final p = _phone.text.trim();
    if (p.isEmpty) return 'Enter your phone number first.';
    if (p != widget.auth.username) return 'This number is not saved on this phone. Use your password instead.';
    return null;
  }

  Future<void> _go() async {
    setState(() { busy = true; error = null; });
    try {
      await widget.auth.quickLogin();
      if (mounted) widget.onDone();
    } on AuthException catch (e) {
      if (!mounted) return;
      if (e.code == 'invalid_device_key') {
        widget.onNeedPassword('Quick login is no longer valid. Please log in with your password.');
      } else {
        setState(() { busy = false; error = e.message; _pin.clear(); });
      }
    }
  }

  Future<void> _pinEntered(String code) async {
    final pe = _phoneError();
    if (pe != null) return setState(() { error = pe; _pin.clear(); });
    switch (await widget.auth.unlockWithPin(code)) {
      case PinResult.ok:
        await _go();
      case PinResult.wrong:
        HapticFeedback.mediumImpact();
        if (mounted) {
          setState(() {
            error = 'Wrong PIN. ${maxPinFails - widget.auth.pinFails} attempts left.';
            _pin.clear();
          });
        }
      case PinResult.tooMany:
        widget.onNeedPassword('Too many wrong PIN attempts. Please log in with your password.');
    }
  }

  Future<void> _fingerprint() async {
    final pe = _phoneError();
    if (pe != null) return setState(() => error = pe);
    if (await widget.auth.unlockWithFingerprint()) {
      await _go();
    } else if (mounted) {
      setState(() => error = 'Fingerprint not recognised.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final msg = error ?? widget.notice;
    return _Frame(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const _Brand(),
        const SizedBox(height: 32),
        const _Headline('Welcome\nback.'),
        const SizedBox(height: 12),
        _Lead('${widget.auth.displayName.isNotEmpty && widget.auth.displayName != widget.auth.username ? 'Hi ${widget.auth.displayName}. ' : ''}'
            '${isPin ? 'Enter your phone number and PIN to continue.' : 'Enter your phone number, then use your fingerprint.'}'),
        const SizedBox(height: 24),
        if (msg != null) _Banner(msg, isError: error != null),
        TextField(
          controller: _phone,
          autofocus: true,
          enabled: !busy,
          keyboardType: TextInputType.phone,
          maxLength: 10,
          decoration: _fieldDec('Phone number', Icons.phone_outlined),
        ),
        const SizedBox(height: 26),
        if (busy)
          const Center(child: CircularProgressIndicator())
        else if (isPin) ...[
          const Center(
            child: Text('Your PIN',
                style: TextStyle(fontFamily: _font, fontSize: 14, fontWeight: FontWeight.w700, color: _muted)),
          ),
          const SizedBox(height: 12),
          Center(child: PinInput(controller: _pin, length: pinLength, autofocus: false, onCompleted: _pinEntered)),
        ] else
          _PrimaryButton(label: 'Use fingerprint', icon: Icons.fingerprint, onPressed: _fingerprint),
        const SizedBox(height: 18),
        Center(
          child: TextButton(
            onPressed: busy ? null : widget.onUsePassword,
            style: _linkStyle(),
            child: const Text('Use password instead'),
          ),
        ),
      ]),
    );
  }
}

// ═════════════════════════ PIN field ═════════════════════════

/// Four digit boxes; a transparent TextField on top handles typing and the keyboard.
/// Fires [onCompleted] as soon as [length] digits are typed. Clear it with controller.clear().
class PinInput extends StatefulWidget {
  const PinInput({super.key, required this.controller, required this.length, required this.onCompleted, this.autofocus = true});
  final bool autofocus;
  final TextEditingController controller;
  final int length;
  final ValueChanged<String> onCompleted;

  @override
  State<PinInput> createState() => _PinInputState();
}

class _PinInputState extends State<PinInput> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const box = 58.0, gap = 12.0;
    final width = widget.length * box + (widget.length - 1) * gap;
    return SizedBox(
      width: width,
      height: 66,
      child: AnimatedBuilder(
        animation: Listenable.merge([widget.controller, _focus]),
        builder: (context, _) {
          final text = widget.controller.text;
          return Stack(children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(widget.length, (i) {
                final current = _focus.hasFocus && i == text.length.clamp(0, widget.length - 1);
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 120),
                  width: box,
                  height: 66,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i < text.length ? _tint : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: current ? _accent : _line, width: current ? 2 : 1),
                  ),
                  child: i < text.length
                      ? Container(width: 14, height: 14, decoration: const BoxDecoration(shape: BoxShape.circle, color: _accent))
                      : null,
                );
              }),
            ),
            Positioned.fill(
              child: TextField(
                controller: widget.controller,
                focusNode: _focus,
                autofocus: widget.autofocus,
                keyboardType: TextInputType.number,
                maxLength: widget.length,
                showCursor: false,
                enableInteractiveSelection: false,
                obscureText: true,
                style: const TextStyle(color: Colors.transparent, fontSize: 1),
                cursorColor: Colors.transparent,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(counterText: '', border: InputBorder.none, filled: false),
                onChanged: (v) {
                  if (v.length == widget.length) widget.onCompleted(v);
                },
              ),
            ),
          ]);
        },
      ),
    );
  }
}
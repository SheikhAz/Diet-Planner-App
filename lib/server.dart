// lib/server.dart
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:sqflite/sqflite.dart';
import 'db.dart';

const _pages = {'planner': '/diet_planner/', 'member': '/diet_planner/member/',
  'details': '/diet_planner/details/', 'builder': '/diet_planner/builder/'};
const _urls = {'diet_planner:food_catalog': '/api/foods/catalog/',
  'diet_planner:plan_create': '/api/plans/', 'diet_planner:calculate': '/api/calculate/',
  'dashboard_home': '/diet_planner/settings/'};
const _goals = {'weight_loss': [0.80, 1.8], 'weight_gain': [1.10, 1.8], 'recomposition': [0.95, 2.0],
  'athletic': [1.05, 1.8], 'special_wellness': [1.0, 1.2], 'custom': [1.0, 1.6]};

/// Loopback-only replacement for the Django views. No internet is used.
class LocalServer {
  LocalServer(this.db, this.web);
  final Database db;
  final String web;
  final token = '${Random.secure().nextInt(1 << 32)}${Random.secure().nextInt(1 << 32)}';
  HttpServer? _server;

  // Smoothness: screens and the food list never change while the app runs, so read them once.
  final _templates = <String, String>{};
  List<Map>? _catalogCache;

  /// Called when the user logs out, so the loopback server does not keep running.
  Future<void> stop() async => _server?.close(force: true);

  Future<String> start() async {
    final s = _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    s.listen((r) async {
      try {
        await _handle(r);
      } catch (e) {
        _json(r, {'errors': [e is FormatException ? e.message : 'Invalid request data.']}, 400);
      }
      await r.response.close();
    });
    // Warm the caches so the first screens open instantly.
    _catalog().ignore();
    for (final p in ['planner', 'member', 'details', 'builder', 'preview', 'settings']) {
      try {
        _template(p);
      } catch (_) {} // a missing screen is reported when it is opened
    }
    return 'http://127.0.0.1:${s.port}/?k=$token';
  }

  String _template(String page) =>
      _templates[page] ??= File('$web/templates/$page.html').readAsStringSync();

  void _json(HttpRequest r, Object data, [int status = 200]) {
    r.response.statusCode = status;
    r.response.headers.contentType = ContentType.json;
    r.response.write(jsonEncode(data));
  }

  Future<void> _handle(HttpRequest r) async {
    final path = r.uri.path, q = r.uri.queryParameters;
    if (q['k'] == token) {
      r.response.cookies.add(Cookie('k', token)..path = '/');
      await r.response.redirect(Uri.parse('/diet_planner/'));
      return;
    }
    // other apps on the phone can reach loopback, so require the cookie
    if (!r.cookies.any((c) => c.name == 'k' && c.value == token)) {
      r.response.statusCode = 403;
      return;
    }
    if (path.startsWith('/static/')) {
      final file = File('$web$path');
      if (path.contains('..') || !file.existsSync()) {
        r.response.statusCode = 404;
        return;
      }
      final type = {'js': 'text/javascript', 'css': 'text/css', 'webp': 'image/webp',
        'jpg': 'image/jpeg', 'woff2': 'font/woff2'}[path.split('.').last];
      r.response.headers.set('content-type', type ?? 'text/plain');
      // fonts, Chart.js and images are reused by every screen: let the WebView keep them
      r.response.headers.set('cache-control', 'public, max-age=86400');
      await r.response.addStream(file.openRead());
      return;
    }
    final poster = RegExp(r'^/api/plans/(\d+)/poster/$').firstMatch(path);
    final preview = RegExp(r'^/diet_planner/preview/(\d+)/$').firstMatch(path);
    if (path == '/api/foods/catalog/') {
      _json(r, {'results': await _catalog()});
    } else if (path == '/api/calculate/') {
      _calculate(r, q);
    } else if (path == '/api/plans/' && r.method == 'POST') {
      final data = jsonDecode(await utf8.decoder.bind(r).join());
      _json(r, {'id': await savePlan(db, data)}, 201);
    } else if (path == '/api/plans/') {
      _json(r, {'results': await _plans(q)});
    } else if (poster != null) {
      _json(r, await _poster(int.parse(poster[1]!), (await db.query('gym')).first));
    } else if (path == '/api/gym/') {
      final gym = (await db.query('gym')).first;
      if (r.method == 'POST') {
        final data = jsonDecode(await utf8.decoder.bind(r).join()) as Map;
        await db.update('gym', {for (final k in gym.keys) k: '${data[k] ?? ''}'.trim()});
      }
      _json(r, gym);
    } else {
      final page = preview != null ? 'preview' : path == '/diet_planner/settings/' ? 'settings'
          : _pages.entries.where((e) => e.value == path).firstOrNull?.key;
      if (page == null) {
        r.response.statusCode = 404;
        return;
      }
      r.response.headers.contentType = ContentType.html;
      r.response.headers.set('cache-control', 'no-store'); // gym name / colour can change
      r.response.write(_render(page, (await db.query('gym')).first, preview?[1]));
    }
  }

  /// Renders the small subset of Django template syntax the screens use.
  String _render(String page, Map gym, String? planId) {
    String v(String k) => '${gym[k] ?? ''}';
    String initials(String n) => n.split(' ').where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    final color = v('theme_color');
    final vars = <String, String>{
      'gym_name': v('gym_name'), 'gym_owner_name': v('owner_name'), 'staff_name': v('coach_name'),
      'staff_initials': initials(v('coach_name')), 'owner_initials': initials(v('owner_name')),
      'brand_color': RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(color) ? color : '#ff7f1f',
      'request.user.is_authenticated': '1',
      for (final k in ['email', 'phone', 'address', 'city']) 'gym_details.$k': v(k),
    };
    var h = _template(page);
    h = h.replaceAll(RegExp(r"""https://fonts\.googleapis\.com/css2[^"']*"""), '/static/fonts/figtree.css');
    h = h.replaceAllMapped(RegExp(r"\{% static '([^']+)' %\}"), (m) => '/static/${m[1]}');
    h = h.replaceAllMapped(RegExp(r"\{% url '([^']+)'[^%]*%\}"), (m) {
      final name = m[1]!;
      if (name == 'diet_planner:preview') return '/diet_planner/preview/0/';
      if (name == 'diet_planner:plan_poster') return '/api/plans/$planId/poster/';
      return _urls[name] ?? _pages[name.split(':').last] ?? '#';
    });
    final cond = RegExp(r'\{% if ([\w.]+) %\}((?:(?!\{% if )[\s\S])*?)\{% endif %\}');
    while (cond.hasMatch(h)) {
      h = h.replaceAllMapped(cond, (m) {
        final parts = m[2]!.split('{% else %}');
        return (vars[m[1]] ?? '').isNotEmpty ? parts[0] : (parts.length > 1 ? parts[1] : '');
      });
    }
    h = h.replaceAll('href="#">Log out', 'href="/app/logout/">Log out'); // intercepted by the WebView in main.dart
    h = h.replaceAll('Visit Dashboard', 'Gym settings');
    h = h.replaceAllMapped(RegExp(r'\{\{ ?([\w.]+)[^}]*\}\}'), (m) {
      final key = m[1]!.startsWith('request.user') ? 'staff_name' : m[1]!;
      return const HtmlEscape().convert(vars[key] ?? '');
    });
    h = h.replaceAll('{% csrf_token %}', '<input type="hidden" name="csrfmiddlewaretoken">');
    return h.replaceAll(RegExp(r'\{%[^%]*%\}'), '');
  }

  Future<List<Map>> _catalog() async => _catalogCache ??= await _buildCatalog();

  Future<List<Map>> _buildCatalog() async {
    // one pass over the units instead of a scan per food; the sort_order keeps the default unit first
    final byFood = <Object?, List<Map>>{};
    for (final u in await db.query('serving_units', orderBy: 'sort_order,id')) {
      (byFood[u['food_id']] ??= []).add(u);
    }
    return [
      for (final f in await db.query('food_items', orderBy: 'name'))
        {...f, 'aliases': jsonDecode(f['aliases'] as String), 'is_custom': false,
          'is_low_gi': false, 'is_estimated': f['is_estimated'] == 1,
          'is_lactose_free': f['is_lactose_free'] == 1,
          'serving_units': byFood[f['id']] ?? <Map>[]}
    ];
  }

  void _calculate(HttpRequest r, Map<String, String> q) {
    final goal = _goals[q['goal_type'] ?? 'custom']!;
    final age = int.parse(q['age']!);
    final h = double.parse(q['height_cm']!), w = double.parse(q['weight_kg']!);
    final act = double.parse(q['activity_factor'] ?? '1.375');
    if (age < 18 || age > 80 || h < 120 || h > 230 || w < 30 || w > 250 || act < 1.2 || act > 1.9) {
      throw const FormatException('Values out of range. The calculator is for adults 18 to 80.');
    }
    final bmr = 10 * w + 6.25 * h - 5 * age + {'M': 5, 'F': -161}[q['gender']]!;
    final cal = max(bmr * act * goal[0], bmr);
    final protein = goal[1] * w, fats = cal * 0.25 / 9;
    _json(r, {'inputs': q, 'bmr': bmr.round(), 'tdee': (bmr * act).round(), 'goal_type': q['goal_type'],
      'method': 'mifflin_st_jeor',
      'note': 'Estimate for adults only. Medical conditions or pregnancy need a qualified dietitian.',
      'defaults': {'target_calories': cal.round(), 'target_protein': protein.round(),
        'target_carbs': (max(cal - protein * 4 - fats * 9, 0) / 4).round(),
        'target_fats': fats.round(), 'target_fiber': (cal * 14 / 1000).round()}});
  }

  Future<List<Map>> _slots(Object plan) =>
      db.query('meal_slots', where: 'plan_id=?', whereArgs: [plan], orderBy: 'sort_order,id');

  Future<List<Map>> _plans(Map<String, String> q) async {
    final goal = q['goal_type'];
    final rows = await db.query('diet_plans',
        where: 'ifnull(is_template,0)=?${goal == null ? '' : ' AND goal_type=?'}',
        whereArgs: [q.containsKey('templates') ? 1 : 0, if (goal != null) goal], orderBy: 'id', limit: 50);
    final out = <Map>[];
    for (final p in rows) {
      final meals = [];
      for (final s in await _slots(p['id']!)) {
        meals.add({...s, 'items': await db.query('meal_items',
            columns: ['food_id', 'serving_unit_id', 'quantity'], where: 'slot_id=?', whereArgs: [s['id']])});
      }
      out.add({...p, 'goal_label': '${p['goal_type']}'.replaceAll('_', ' '),
        'slots': meals.length, 'meals': meals, 'updated': p['created_at']});
    }
    return out;
  }

  Future<Map> _poster(int id, Map gym) async {
    final plan = (await db.query('diet_plans', where: 'id=?', whereArgs: [id])).single;
    final totals = {for (final m in macros) m: 0.0};
    final meals = [];
    for (final s in await _slots(id)) {
      final items = [];
      for (final i in await db.rawQuery('SELECT i.*, f.name AS food, u.unit_name AS unit FROM meal_items i '
          'JOIN food_items f ON f.id=i.food_id JOIN serving_units u ON u.id=i.serving_unit_id '
          'WHERE i.slot_id=? ORDER BY i.id', [s['id']])) {
        for (final m in macros) {
          totals[m] = totals[m]! + (i[m] as num);
        }
        final swaps = [];
        for (final w in jsonDecode(i['swap_alternatives'] as String)) {
          final u = await db.rawQuery('SELECT f.name AS food, u.unit_name AS unit FROM serving_units u '
              'JOIN food_items f ON f.id=u.food_id WHERE u.id=?', [w['serving_unit_id']]);
          if (u.isNotEmpty) swaps.add({...u.first, 'quantity': num.parse('${w['quantity']}')});
        }
        items.add({...i, 'or': swaps});
      }
      meals.add({'id': s['id'], 'name': s['slot_name'], 'time': s['time_label'], 'items': items});
    }
    return {'gym': {'name': gym['gym_name'], 'logo': null, 'theme_color': gym['theme_color'],
        'phone': gym['phone'], 'email': gym['email'], 'address': gym['address'], 'city': gym['city']},
      'owner_name': gym['owner_name'], 'coach_name': gym['coach_name'],
      'member_name': plan['member_name'], 'member_age': plan['member_age'],
      'plan': plan, 'meals': meals, 'totals': totals};
  }
}
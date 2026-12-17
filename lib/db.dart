// lib/db.dart
import 'dart:convert';
import 'dart:io';
import 'package:sqflite/sqflite.dart';

const macros = ['calories', 'protein', 'carbs', 'fats', 'fiber', 'calcium_mg', 'iron_mg'];
const planFields = ['member_name', 'member_age', 'goal_type', 'is_template', 'template_id',
  'template_name', 'target_calories', 'target_protein', 'target_carbs', 'target_fats',
  'water_liters', 'supplements_notes', 'foods_to_avoid', 'coach_notes'];
final _macroCols = macros.map((m) => '$m REAL NOT NULL DEFAULT 0').join(',');

Future<Database> openDb(String web) async => openDatabase(
    '${await getDatabasesPath()}/diet.db',
    version: 3,
    onConfigure: (d) => d.execute('PRAGMA foreign_keys=ON'),
    onUpgrade: (d, from, _) async {
      // Version 3 also rebuilds the built-in templates (and so covers the version 2 change).
      if (from < 3) {
        await _refreshServings(d, web);
        await _reseedTemplates(d, web);
      }
    },
    onCreate: (d, _) async {
      for (final sql in [
        'CREATE TABLE gym(gym_name TEXT, owner_name TEXT, coach_name TEXT, phone TEXT, email TEXT, address TEXT, city TEXT, theme_color TEXT)',
        'CREATE TABLE food_items(id INTEGER PRIMARY KEY, name TEXT UNIQUE, aliases TEXT, category TEXT, diet_type TEXT, state TEXT, source TEXT, is_estimated INTEGER, is_lactose_free INTEGER, $_macroCols)',
        'CREATE TABLE serving_units(id INTEGER PRIMARY KEY, food_id INTEGER NOT NULL REFERENCES food_items(id) ON DELETE CASCADE, unit_name TEXT, grams REAL, sort_order INTEGER NOT NULL DEFAULT 0, UNIQUE(food_id, unit_name))',
        'CREATE TABLE diet_plans(id INTEGER PRIMARY KEY, ${planFields.join(',')}, created_at TEXT)',
        'CREATE TABLE meal_slots(id INTEGER PRIMARY KEY, plan_id INTEGER NOT NULL REFERENCES diet_plans(id) ON DELETE CASCADE, slot_name TEXT, time_label TEXT, sort_order INTEGER)',
        'CREATE TABLE meal_items(id INTEGER PRIMARY KEY, slot_id INTEGER NOT NULL REFERENCES meal_slots(id) ON DELETE CASCADE, food_id INTEGER REFERENCES food_items(id), serving_unit_id INTEGER REFERENCES serving_units(id), quantity REAL, swap_alternatives TEXT, $_macroCols)',
      ]) {
        await d.execute(sql);
      }
      await d.insert('gym', {'gym_name': 'Your Gym', 'owner_name': '', 'coach_name': 'Coach',
        'phone': '', 'email': '', 'address': '', 'city': '', 'theme_color': '#ff7f1f'});
      await _seed(d, web);
    });

Future<void> _seed(Database d, String web) async {
  dynamic read(String f) => jsonDecode(File('$web/data/$f').readAsStringSync());
  final lookup = <String, int>{};
  final aliases = <String, int>{};
  for (final f in read('foods.json')) {
    final id = await d.insert('food_items', {
      for (final k in ['name', 'category', 'diet_type', 'state', 'source', ...macros]) k: f[k],
      'aliases': jsonEncode(f['aliases']),
      'is_estimated': f['is_estimated'] == true ? 1 : 0,
      'is_lactose_free': f['is_lactose_free'] == true ? 1 : 0,
    });
    lookup[f['name'].toString().toLowerCase()] = id;
    for (final a in f['aliases']) {
      aliases['$a'.toLowerCase()] = id;
    }
    var order = 0;
    for (final u in f['units']) {
      // The first unit is the default one the builder picks, so keep the JSON order.
      await d.insert('serving_units',
          {'food_id': id, 'unit_name': u[0], 'grams': u[1], 'sort_order': order++});
    }
  }
  await _seedTemplates(d, web, lookup, aliases);
}

/// Version 3: every serving states its weight ("150 g", "1 medium roti (40 g)"), the generic
/// "100 g" unit is gone and units keep the order of foods.json. Existing member plans survive:
/// a unit with the same grams is only renamed, and a unit that disappears is replaced by the
/// food's first unit with the quantity rescaled so the weight (and the saved nutrients) stay.
Future<void> _refreshServings(Database d, String web) async {
  await d.execute('ALTER TABLE serving_units ADD COLUMN sort_order INTEGER NOT NULL DEFAULT 0');
  final moved = <int, List<num>>{}; // old unit id -> [new unit id, old grams / new grams]
  final foods = jsonDecode(File('$web/data/foods.json').readAsStringSync()) as List;
  for (final f in foods) {
    final found = await d.query('food_items',
        columns: ['id'], where: 'lower(name)=?', whereArgs: ['${f['name']}'.toLowerCase()]);
    if (found.isEmpty) continue; // foods added by the owner keep their units
    final id = found.first['id'] as int;
    final free = [...await d.query('serving_units', where: 'food_id=?', whereArgs: [id])];
    // free the names first so the UNIQUE(food_id, unit_name) rule cannot clash mid-way
    await d.rawUpdate("UPDATE serving_units SET unit_name='~'||id WHERE food_id=?", [id]);
    final units = f['units'] as List;
    final ids = <int>[];
    for (var n = 0; n < units.length; n++) {
      final grams = (units[n][1] as num).toDouble();
      final row = {'unit_name': units[n][0], 'grams': grams, 'sort_order': n};
      final i = free.indexWhere((u) => ((u['grams'] as num) - grams).abs() < 0.01);
      if (i >= 0) {
        final u = free.removeAt(i);
        await d.update('serving_units', row, where: 'id=?', whereArgs: [u['id']]);
        ids.add(u['id'] as int);
      } else {
        ids.add(await d.insert('serving_units', {...row, 'food_id': id}));
      }
    }
    final firstGrams = (units[0][1] as num).toDouble();
    for (final u in free) {
      final ratio = (u['grams'] as num) / firstGrams;
      moved[u['id'] as int] = [ids.first, ratio];
      await d.rawUpdate('UPDATE meal_items SET serving_unit_id=?, quantity=quantity*? WHERE serving_unit_id=?',
          [ids.first, ratio, u['id']]);
    }
  }
  // "or" alternatives keep the unit id inside a JSON column
  for (final r in await d.query('meal_items',
      columns: ['id', 'swap_alternatives'], where: "swap_alternatives IS NOT NULL AND swap_alternatives!='[]'")) {
    final list = jsonDecode(r['swap_alternatives'] as String) as List;
    var changed = false;
    for (final w in list) {
      final m = moved[w['serving_unit_id']];
      if (m == null) continue;
      w['serving_unit_id'] = m[0].toInt();
      w['quantity'] = num.parse('${w['quantity']}') * m[1];
      changed = true;
    }
    if (changed) {
      await d.update('meal_items', {'swap_alternatives': jsonEncode(list)}, where: 'id=?', whereArgs: [r['id']]);
    }
  }
  for (final oldId in moved.keys) {
    await d.delete('serving_units', where: 'id=?', whereArgs: [oldId]);
  }
}

/// Rebuilds the built-in templates (three per goal: non-veg, veg, vegan).
Future<void> _reseedTemplates(Database d, String web) async {
  final old = [
    for (final g in ['Weight Loss', 'Weight Gain', 'Recomposition', 'Athletic'])
      for (final l in ['Low', 'Medium', 'Max'])
        for (final s in ['', ' Non-Veg']) '$g $l$s',
    for (final g in ['Weight Loss', 'Weight Gain', 'Recomposition', 'Athletic'])
      for (final s in ['Non-Veg', 'Veg', 'Vegan']) '$g $s',
  ];
  // Only the built-in templates go; templates the owner saved under other names stay.
  // Slots and items cascade.
  await d.delete('diet_plans',
      where: 'is_template=1 AND template_name IN (${old.map((_) => '?').join(',')})', whereArgs: old);
  final lookup = <String, int>{};
  final aliases = <String, int>{};
  for (final f in await d.query('food_items', columns: ['id', 'name', 'aliases'])) {
    lookup['${f['name']}'.toLowerCase()] = f['id'] as int;
    for (final a in jsonDecode('${f['aliases']}')) {
      aliases['$a'.toLowerCase()] = f['id'] as int;
    }
  }
  await _seedTemplates(d, web, lookup, aliases);
}

Future<void> _seedTemplates(Database d, String web, Map<String, int> lookup, Map<String, int> aliases) async {
  dynamic read(String f) => jsonDecode(File('$web/data/$f').readAsStringSync());
  for (final file in ['non_veg_templates.json', 'template.json', 'vegan_templates.json']) {
    for (final t in read(file)['templates']) {
      final slots = [];
      for (final s in t['slots']) {
        final items = [];
        for (final i in s['items']) {
          final key = i['food'].toString().toLowerCase();
          final food = lookup[key] ?? aliases[key];
          final unit = await d.query('serving_units',
              where: 'food_id=? AND lower(unit_name)=?',
              whereArgs: [food, i['unit'].toString().toLowerCase()]);
          if (unit.isNotEmpty) {
            items.add({'food_id': food, 'serving_unit_id': unit.first['id'], 'quantity': i['quantity']});
          }
        }
        slots.add({...s, 'items': items});
      }
      await savePlan(d, {...t, 'is_template': true, 'slots': slots});
    }
  }
}

/// Saves a plan with a nutrient snapshot per item, all or nothing.
Future<int> savePlan(Database db, Map data) => db.transaction((t) async {
  if (data['is_template'] != true) {
    final age = int.tryParse('${data['member_age']}') ?? 0;
    if ('${data['member_name'] ?? ''}'.trim().isEmpty || age < 18 || age > 80) {
      throw const FormatException('Enter the member name and an age from 18 to 80.');
    }
  }
  final id = await t.insert('diet_plans', {
    for (final k in planFields) k: data[k] is bool ? (data[k] ? 1 : 0) : data[k],
    'created_at': DateTime.now().toIso8601String(),
  });
  var order = 0;
  for (final s in data['slots'] ?? []) {
    final slot = await t.insert('meal_slots', {'plan_id': id, 'slot_name': s['slot_name'],
      'time_label': s['time_label'] ?? '', 'sort_order': s['sort_order'] ?? order++});
    for (final i in s['items'] ?? []) {
      final unit = (await t.query('serving_units', where: 'id=? AND food_id=?',
          whereArgs: [i['serving_unit_id'], i['food_id']])).single;
      final food = (await t.query('food_items', where: 'id=?', whereArgs: [i['food_id']])).single;
      final qty = num.parse('${i['quantity'] ?? 1}');
      if (qty <= 0 || qty > 100) throw const FormatException('Invalid quantity.');
      await t.insert('meal_items', {'slot_id': slot, 'food_id': food['id'],
        'serving_unit_id': unit['id'], 'quantity': qty,
        'swap_alternatives': jsonEncode(i['swap_alternatives'] ?? []),
        for (final m in macros) m: (food[m] as num) * (unit['grams'] as num) * qty / 100});
    }
  }
  return id;
});
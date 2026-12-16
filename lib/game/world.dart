// Area building, collisions, progress checks and interaction lookup.
import 'dart:math' as math;

import 'data/areas.dart';
import 'sprites.dart';
import 'state.dart';

int _uid = 1;
String _nextId(String p) => '$p${_uid++}';

const Map<String, double> _solidR = {
  'chest': 0.42, 'kuncup': 0.45, 'lantern': 0.25, 'totem': 0.3, 'bell': 0.35, 'lever': 0.32, 'ring': 0.36, 'npc': 0.42,
  'stone': 0.55, 'hook': 0.3, 'pod': 0.42, 'sprayer': 0.42, 'mural': 0.7, 'core': 0.3, 'bench': 0.6,
};

double _hypot(double a, double b) => math.sqrt(a * a + b * b);

class ReqStatus {
  final bool ok;
  final String label;
  const ReqStatus(this.ok, [this.label = '']);
}

// ---------- progress checks ----------
ReqStatus reqStatus(GameState state, String? req, Obj? door) {
  if (state.trial && door != null && kAreaNames.containsKey(door.to)) return const ReqStatus(true);
  final f = state.pr;
  final built = door != null && kAreas.containsKey(door.to);
  final soon = ReqStatus(false, '${kAreaNames[door?.to] ?? ''} · Segera hadir');
  switch (req) {
    case 'none':
      return const ReqStatus(true);
    case 'training':
      return f.flag('training') ? const ReqStatus(true) : const ReqStatus(false, 'Selesaikan latihan dulu');
    case 'hooks':
      if (!(f.flag('hook_h1') && f.flag('hook_h2'))) return const ReqStatus(false, 'Tarik dua pengait rendah');
      return built ? const ReqStatus(true) : soon;
    case 'rings':
      return f.flag('rings') ? const ReqStatus(true) : const ReqStatus(false, 'Sejajarkan tiga cincin');
    case 'core':
      if (!f.flag('core')) return const ReqStatus(false, 'Ambil Inti Lumut');
      return built ? const ReqStatus(true) : soon;
    case 'bells':
      return f.flag('bells') ? const ReqStatus(true) : const ReqStatus(false, 'Bunyikan urutan lonceng');
    case 'arena7':
      if (!f.flag('arena7')) return const ReqStatus(false, 'Menangkan Arena Kumbang');
      return built ? const ReqStatus(true) : soon;
    case 'capDaun':
      return f.flag('capDaun') ? const ReqStatus(true) : const ReqStatus(false, 'Butuh Cap Daun');
    case 'lift':
      return f.flag('lift') ? const ReqStatus(true) : const ReqStatus(false, 'Aktifkan lift dari Menara Kanopi');
    case 'caps3':
      return ReqStatus(false, 'Butuh 3 Cap (${f.caps.length}/3)');
    default:
      return const ReqStatus(false, 'Terkunci');
  }
}

// ---------- building ----------
List<Obj> _borderProps(double w, double h, List<Obj> doors) {
  final out = <Obj>[];
  bool nearDoor(double x, double y) => doors.any((d) => _hypot(d.x - x, d.y - y) < 1.8);
  int seed = (w * 31 + h * 7).round();
  double rnd() {
    seed = (seed * 9301 + 49297) % 233280;
    return seed / 233280;
  }

  Obj prop(String f, double x, double y, double s, {bool flip = false, bool front = false}) {
    final o = Obj(t: 'prop', x: x, y: y)
      ..f = f
      ..s = s
      ..flip = flip
      ..front = front
      ..border = true
      ..uid = _nextId('b');
    return o;
  }

  const top = ['tree_trunk', 'bush', 'big_mushroom', 'tree_trunk', 'fern', 'bush'];
  for (double x = 0.6; x < w; x += 1.6 + rnd() * 0.6) {
    if (!nearDoor(x, 0.4)) out.add(prop(top[(rnd() * top.length).floor()], x, 0.9, 1.7 + rnd() * 0.5));
  }
  for (double y = 2.2; y < h - 0.8; y += 1.4 + rnd() * 0.5) {
    if (!nearDoor(0.2, y)) out.add(prop(rnd() < 0.5 ? 'bush' : 'fern', 0.1 + rnd() * 0.3, y, 1.2 + rnd() * 0.4));
    if (!nearDoor(w - 0.2, y)) {
      out.add(prop(rnd() < 0.5 ? 'bush' : 'fern', w - 0.1 - rnd() * 0.3, y, 1.2 + rnd() * 0.4, flip: true));
    }
  }
  for (double x = 0.8; x < w; x += 1.8 + rnd() * 0.8) {
    if (!nearDoor(x, h)) out.add(prop(rnd() < 0.6 ? 'fern' : 'bush', x, h + 0.55, 1.3 + rnd() * 0.3, front: true));
  }
  return out;
}

void buildArea(GameState state, String areaId, String? entryDoor, {AreaArt? previewArt}) {
  final def = kAreas[areaId] ?? (state.trial && previewArt != null ? <String, dynamic>{
    'w': previewArt.size.width,
    'h': previewArt.size.height,
    'ground': previewArt.ground,
    'spawn': [previewArt.size.width / 2, previewArt.size.height - 2],
    'doors': const [],
    'objects': const [],
  } : null);
  if (def == null) throw ArgumentError.value(areaId, 'areaId', 'Area belum tersedia');
  final f = state.pr;
  final doors = (def['doors'] as List).map((d) => Obj.door(Map<String, dynamic>.from(d as Map))).toList();
  final w = (def['w'] as num).toDouble();
  final h = (def['h'] as num).toDouble();
  if (state.trial) _addTrialDoors(doors, areaId, w, h);
  final objects = <Obj>[];
  for (final raw in def['objects'] as List) {
    final m = Map<String, dynamic>.from(raw as Map);
    final o = Obj.fromMap(m);
    if (o.t == 'prop') {
      o.uid = _nextId('p');
      o.r = o.solid != null ? o.solid! * (o.s ?? 1) * 0.6 : 0;
      objects.add(o);
      continue;
    }
    if (o.after != null && !f.flag(o.after!)) continue;
    o.uid = _nextId('o');
    o.r = _solidR[o.t] ?? 0;
    if (o.t == 'chest') o.open = f.chests.containsKey('$areaId:${o.id}');
    if (o.t == 'hook') o.on = f.flag('hook_${o.id}');
    if (o.t == 'marker') o.done = f.flag('training') || state.run.markers[o.id] == true;
    if (o.t == 'pod') o.broken = f.flag('training');
    if (o.t == 'totem') o.done = f.flag('training');
    if (o.t == 'ring') o.v = f.flag('rings') ? o.want : const [2, 0, 1][int.parse(o.id!.substring(1))];
    if (o.t == 'stone') {
      o.r = _solidR['stone']!;
      if (f.flag('core') || f.flag('plate')) o.x = 15;
    }
    if (o.t == 'core') o.hidden = !f.flag('plate') || f.flag('core');
    if (o.t == 'blocker') o.open = f.flag('open_${o.id}');
    if (o.t == 'serbuk') o.taken = f.flag('serbuk_${areaId}_${o.id}');
    if (o.t == 'sprayer') o.timer = 1.5;
    if (o.t == 'lever' && o.kind == 'root') o.glow = 0;
    objects.add(o);
  }
  objects.addAll(_borderProps(w, h, doors));

  state.area = areaId;
  f.visited[areaId] = true;
  final world = World(
    w: w,
    h: h,
    ground: def['ground'] as String,
    doors: doors,
    objects: objects,
    ledges: ((def['ledges'] as List?) ?? const []).map((l) => Ledge.fromMap(Map<String, dynamic>.from(l as Map))).toList(),
  );
  state.world = world;
  final enc = def['encounter'] as Map?;
  if (enc != null && !f.flag(enc['id'] as String)) {
    world.encounter = Encounter(
      id: enc['id'] as String,
      waves: (enc['waves'] as List).map((wv) => (wv as List).cast<String>().toList()).toList(),
      spawns: (enc['spawns'] as List).map((s) => (s as List).map((n) => (n as num).toDouble()).toList()).toList(),
      trigger: (enc['trigger'] as num).toDouble(),
      lock: enc['lock'] == true,
    );
  }
  final boss = def['boss'] as Map?;
  if (boss != null && !f.flag('capDaun')) {
    world.boss = Boss(BossDef(boss['id'] as String, (boss['x'] as num).toDouble(), (boss['y'] as num).toDouble(),
        (boss['trigger'] as num).toDouble()));
  }

  final p = state.player;
  final spawn = def['spawn'] as List;
  double px = (spawn[0] as num).toDouble();
  double py = (spawn[1] as num).toDouble();
  if (entryDoor != null) {
    final d = doors.where((dd) => dd.id == entryDoor).firstOrNull;
    if (d != null) {
      const inward = {
        'left': [1.4, 0.0],
        'right': [-1.4, 0.0],
        'top': [0.0, 1.6],
        'bottom': [0.0, -1.5],
      };
      final iv = inward[d.side]!;
      px = d.x + iv[0];
      py = d.y + iv[1];
    }
  }
  p.x = px;
  p.y = py;
  p.z = 0;
  p.vz = 0;
  p.layer = 0;
  p.ledge = null;
}

void _addTrialDoors(List<Obj> doors, String areaId, double w, double h) {
  for (final entry in kTrialConnections.entries) {
    final (first, last) = entry.value;
    final ((from, side, position), (to, _, _)) = first.$1 == areaId ? (first, last) : (last, first);
    if (from != areaId || doors.any((door) => door.id == entry.key)) continue;
    doors.add(Obj.door({
      'id': entry.key, 'side': side, 'to': to, 'req': 'none',
      'x': side == 'left' ? 0.6 : side == 'right' ? w - 0.6 : w * position,
      'y': side == 'top' ? 0.6 : side == 'bottom' ? h - 0.6 : h * position,
    }));
  }
}

// ---------- collision ----------
void resolve(GameState state, Body e, [double rad = 0.3]) {
  final w = state.w;
  if (e.layer == 1 && e.ledge != null) {
    final l = w.ledges.where((q) => q.id == e.ledge).firstOrNull;
    if (l != null) {
      e.x = math.max(l.x + rad, math.min(l.x + l.w - rad, e.x));
      e.y = math.max(l.y + rad, math.min(l.y + l.h - rad, e.y));
      return;
    }
  }
  e.x = math.max(0.9 + rad * 0.2, math.min(w.w - 0.9 - rad * 0.2, e.x));
  e.y = math.max(1.4, math.min(w.h - 0.5, e.y));
  for (final o in w.objects) {
    if (o.t == 'blocker') {
      if (o.open) continue;
      _pushOutRect(e, o.x - o.w / 2, o.y - 0.45, o.w, 0.8, rad);
      continue;
    }
    if (o.r == 0 || o.hidden || (o.t == 'pod' && o.broken) || o.onLedge != null) continue;
    _pushOutCircle(e, o.x, o.y, o.r + rad);
  }
  for (final l in w.ledges) {
    _pushOutRect(e, l.x, l.y, l.w, l.h, rad);
  }
  final b = w.boss;
  if (b != null && b.active && b.hp > 0) _pushOutCircle(e, b.x, b.y, 1.0 + rad);
}

void _pushOutCircle(Body e, double cx, double cy, double r) {
  final dx = e.x - cx;
  final dy = (e.y - cy) * 1.4;
  final d = _hypot(dx, dy);
  if (d < r && d > 0.0001) {
    final k = (r - d) / d;
    e.x += dx * k;
    e.y += (dy * k) / 1.4;
  } else if (d <= 0.0001) {
    e.y += r;
  }
}

void _pushOutRect(Body e, double x, double y, double w, double h, double r) {
  final nx = math.max(x, math.min(x + w, e.x));
  final ny = math.max(y, math.min(y + h, e.y));
  final dx = e.x - nx;
  final dy = e.y - ny;
  final d = _hypot(dx, dy);
  if (d < r) {
    if (d > 0.0001) {
      e.x += (dx / d) * (r - d);
      e.y += (dy / d) * (r - d);
    } else {
      final opts = [
        [e.x - x + r, -1.0, 0.0],
        [x + w - e.x + r, 1.0, 0.0],
        [e.y - y + r, 0.0, -1.0],
        [y + h - e.y + r, 0.0, 1.0],
      ]..sort((a, b) => a[0].compareTo(b[0]));
      e.x += opts[0][1] * opts[0][0];
      e.y += opts[0][2] * opts[0][0];
    }
  }
}

// ---------- interactions ----------
const Set<String> _interactive = {
  'chest', 'kuncup', 'lantern', 'bench', 'totem', 'hook', 'ring', 'lever', 'npc', 'bell', 'core', 'mural',
};

Obj? findInteract(GameState state) {
  final p = state.player;
  final w = state.world;
  if (w == null) return null;
  Obj? best;
  double bd = 1.25;
  for (final o in w.objects) {
    if (!_interactive.contains(o.t) || o.hidden) continue;
    if (o.onLedge != (p.layer == 1 ? p.ledge : null)) continue;
    if (o.t == 'chest' && o.open) continue;
    if (o.t == 'totem' && o.done) continue;
    if (o.t == 'hook' && o.on) continue;
    final d = _hypot(o.x - p.x, (o.y - p.y) * 1.2) - o.r * 0.5;
    if (d < bd) {
      bd = d;
      best = o;
    }
  }
  if (p.layer == 0) {
    for (final d in w.doors) {
      final dist = _hypot(d.x - p.x, d.y - p.y);
      if (dist < 1.9 && dist < bd + 0.6) {
        best = d;
        bd = dist;
      }
    }
  }
  return best;
}

bool _arenaLocked(GameState state) =>
    !state.trial && ((state.w.encounter?.active ?? false) || (state.w.boss?.active ?? false));

String interactLabel(GameState state, Obj? o) {
  if (o == null) return '';
  if (o.isDoor) {
    final st = reqStatus(state, o.req, o);
    if (_arenaLocked(state)) return 'Arena terkunci';
    return st.ok ? '${o.lift ? 'Naik lift ke' : 'Masuk'} ${kAreaNames[o.to]}' : st.label;
  }
  switch (o.t) {
    case 'chest':
      return 'Buka peti';
    case 'kuncup':
      return 'Kuncup Perubahan';
    case 'lantern':
      return state.trial ? 'Pulihkan HP' : 'Simpan & pulih';
    case 'bench':
      return 'Duduk di bangku';
    case 'totem':
      return 'Sentuh tugu';
    case 'hook':
      return 'Tarik pengait';
    case 'ring':
      return 'Putar cincin';
    case 'lever':
      return o.kind == 'test' ? 'Tarik tuas tes' : o.kind == 'reset' ? 'Tuas reset' : 'Tarik tuas akar';
    case 'npc':
      return 'Bicara';
    case 'bell':
      return 'Bunyikan lonceng';
    case 'core':
      return 'Ambil Inti Lumut';
    case 'mural':
      return 'Baca mural';
    default:
      return 'Interaksi';
  }
}

bool isDoorUsable(GameState state, Obj d) {
  if (_arenaLocked(state)) return false;
  return reqStatus(state, d.req, d).ok;
}

const List<String> kBellOrder = ['leaf', 'rain', 'wind'];
const Map<String, int> kBellIndex = {'leaf': 0, 'rain': 1, 'wind': 2, 'sun': 3};

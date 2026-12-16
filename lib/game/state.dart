// All run-time state of the game. Plain mutable classes mirroring the JS
// objects; logic lives in world.dart, combat.dart and game.dart.

double _d(dynamic v) => (v as num).toDouble();
double? _dn(dynamic v) => v == null ? null : (v as num).toDouble();

/// Anything that collides: the player and enemies.
abstract class Body {
  double get x;
  set x(double v);
  double get y;
  set y(double v);
  int get layer;
  String? get ledge;
}

/// A world object, or a door (t == 'door', kind == 'door').
class Obj {
  String t;
  String uid = '';
  String? id;
  String? kind;
  String? who;
  String? f; // prop frame
  double? s; // prop scale
  double? solid;
  double x;
  double y;
  double r = 0;
  bool flip = false;
  bool front = false;
  bool border = false;
  String? onLedge;
  String? after;
  String? opens;
  double w = 0; // blocker width
  List<String> icons = const [];
  bool heal = false;
  List<double>? jumpTo;
  int jumpLayer = 0;
  // door
  String? side;
  String? to;
  String? req;
  bool lift = false;
  bool big = false;
  // runtime
  bool open = false;
  bool on = false;
  bool done = false;
  bool broken = false;
  int v = 0;
  int want = 0;
  bool ok = false;
  double spin = 0;
  double ringT = 0;
  double shake = 0;
  int? hp;
  bool hidden = false;
  bool taken = false;
  double timer = 0;
  double burst = 0;
  double glow = 0;
  bool pulled = false;

  Obj({required this.t, required this.x, required this.y});

  factory Obj.fromMap(Map<String, dynamic> m) {
    final o = Obj(t: m['t'] as String, x: _d(m['x']), y: _d(m['y']));
    o.id = m['id'] as String?;
    o.kind = m['kind'] as String?;
    o.who = m['who'] as String?;
    o.f = m['f'] as String?;
    o.s = _dn(m['s']);
    o.solid = _dn(m['solid']);
    o.onLedge = m['onLedge'] as String?;
    o.after = m['after'] as String?;
    o.opens = m['opens'] as String?;
    o.w = _dn(m['w']) ?? 0;
    o.icons = (m['icons'] as List?)?.cast<String>() ?? const [];
    o.heal = m['heal'] == true;
    o.want = (m['want'] as num?)?.toInt() ?? 0;
    if (o.t == 'jump') {
      final to = m['to'] as List;
      o.jumpTo = [_d(to[0]), _d(to[1])];
      o.jumpLayer = (m['layer'] as num?)?.toInt() ?? 0;
    }
    return o;
  }

  factory Obj.door(Map<String, dynamic> m) {
    final o = Obj(t: 'door', x: _d(m['x']), y: _d(m['y']));
    o.kind = 'door';
    o.id = m['id'] as String?;
    o.side = m['side'] as String?;
    o.to = m['to'] as String?;
    o.req = m['req'] as String?;
    o.lift = m['lift'] == true;
    o.big = m['big'] == true;
    return o;
  }

  bool get isDoor => kind == 'door';
}

class Ledge {
  final String id;
  final double x, y, w, h;
  Ledge(this.id, this.x, this.y, this.w, this.h);
  factory Ledge.fromMap(Map<String, dynamic> m) =>
      Ledge(m['id'] as String, _d(m['x']), _d(m['y']), _d(m['w']), _d(m['h']));
}

class Slide {
  final double dist;
  final double damage;
  final List<String> hit = [];
  Slide(this.dist, this.damage);
}

class Player implements Body {
  @override
  double x = 0;
  @override
  double y = 0;
  double z = 0, vz = 0;
  @override
  int layer = 0;
  @override
  String? ledge;
  double face = 1, dx = 1, dy = 0;
  double hp = 100;
  int dew = 2;
  int charges = 3;
  double chargeT = 0;
  String act = 'idle';
  double actT = 0, actDur = 0;
  int combo = 0, comboStep = 0;
  double comboT = 0;
  bool hitDone = false;
  double dodgeCd = 0, iframes = 0, hurtT = 0, healT = 0;
  bool moving = false;
  double animT = 0;
  double evolveT = 0;
  double stepT = 0;
  List<double>? jumpTo;
  List<double>? jumpFrom;
  int jumpLayer = 0;
  String? jumpLedge;
  double jumpDur = 0.5, jumpH = 0.8;
  bool dead = false;
  double deadT = 0;
  double kx = 0, ky = 0;
  double ddx = 0, ddy = 0;
  Slide? slide;
}

class Enemy implements Body {
  final String uid;
  final String kind;
  @override
  double x;
  @override
  double y;
  double hp;
  final double maxHp;
  final double r;
  double face = -1;
  String st = 'spawn';
  double t = 0.6;
  double bind = 0, flash = 0, cd, animT = 0;
  double ax = 0, ay = 0;
  bool hitP = false;
  Enemy({required this.uid, required this.kind, required this.x, required this.y, required this.hp, required this.r, required this.cd})
      : maxHp = hp;
  @override
  int get layer => 0;
  @override
  String? get ledge => null;
}

class Hazard {
  final String kind; // circle | line | sweep
  double? x, y;
  double r = 0, hw = 0, x0 = 0, x1 = 0;
  double t;
  final double dmg;
  bool struck = false;
  double fade = 0;
  Hazard(this.kind, {this.x, this.y, this.r = 0, this.hw = 0, this.x0 = 0, this.x1 = 0, required this.t, required this.dmg});
}

class BossDef {
  final String id;
  final double x, y, trigger;
  BossDef(this.id, this.x, this.y, this.trigger);
}

class Boss {
  final BossDef def;
  bool active = false;
  double x = 0, y = 0;
  double maxHp = 280, hp = 280;
  int phase = 1;
  String st = 'idle';
  double t = 0;
  bool open = false;
  double openT = 0, flash = 0;
  int cycle = 0;
  List<Hazard> hazards = [];
  double animT = 0;
  String? activeLever;
  double leverT = 0;
  Boss(this.def);
}

class Encounter {
  final String id;
  final List<List<String>> waves;
  final List<List<double>> spawns;
  final double trigger;
  final bool lock;
  int wave = -1;
  bool active = false;
  double pause = 0;
  bool done = false;
  Encounter({required this.id, required this.waves, required this.spawns, required this.trigger, required this.lock});
}

class Fx {
  final String name;
  final double x, y;
  double t = 0;
  final double scale;
  final double lift;
  final double delay;
  final double r;
  final int color;
  Fx(this.name, this.x, this.y, {this.scale = 1, this.lift = 0, this.delay = 0, this.r = 0, this.color = 0});
}

class Shot {
  double x, y;
  final double vx, vy;
  double life;
  final double dmg;
  final bool friendly;
  double t = 0;
  Shot({required this.x, required this.y, required this.vx, required this.vy, required this.life, required this.dmg, this.friendly = true});
}

class Floater {
  final double x;
  double y;
  final String text;
  final int color;
  double t = 0;
  Floater(this.x, this.y, this.text, this.color);
}

class World {
  final double w, h;
  final String ground;
  final List<Obj> doors;
  final List<Obj> objects;
  final List<Ledge> ledges;
  List<Enemy> enemies = [];
  List<Fx> fx = [];
  List<Shot> shots = [];
  List<Floater> floaters = [];
  Encounter? encounter;
  Boss? boss;
  List<String> bellSeq = [];
  World({required this.w, required this.h, required this.ground, required this.doors, required this.objects, required this.ledges});
}

class Checkpoint {
  final String area;
  final double? x, y;
  Checkpoint(this.area, this.x, this.y);
  Map<String, dynamic> toJson() => {'area': area, 'x': x, 'y': y};
  factory Checkpoint.fromJson(Map<String, dynamic>? m) => m == null
      ? Checkpoint('A01', 10, 9)
      : Checkpoint(m['area'] as String? ?? 'A01', _dn(m['x']), _dn(m['y']));
}

class Profile {
  String family;
  int rank;
  int form;
  Map<String, bool> flags;
  Map<String, int> chests;
  Map<String, bool> visited;
  int serbuk;
  List<String> caps;
  Checkpoint checkpoint;
  Profile({
    required this.family,
    this.rank = 0,
    this.form = 0,
    Map<String, bool>? flags,
    Map<String, int>? chests,
    Map<String, bool>? visited,
    this.serbuk = 0,
    List<String>? caps,
    Checkpoint? checkpoint,
  })  : flags = flags ?? {},
        chests = chests ?? {},
        visited = visited ?? {},
        caps = caps ?? [],
        checkpoint = checkpoint ?? Checkpoint('A01', 10, 9);

  bool flag(String k) => flags[k] == true;

  Map<String, dynamic> toJson() => {
        'family': family,
        'rank': rank,
        'form': form,
        'flags': flags,
        'chests': chests,
        'visited': visited,
        'serbuk': serbuk,
        'caps': caps,
        'checkpoint': checkpoint.toJson(),
      };

  factory Profile.fromJson(Map<String, dynamic> m) => Profile(
        family: m['family'] as String? ?? 'hutan',
        rank: (m['rank'] as num?)?.toInt() ?? 0,
        form: (m['form'] as num?)?.toInt() ?? 0,
        flags: (m['flags'] as Map?)?.map((k, v) => MapEntry(k as String, v == true)) ?? {},
        chests: (m['chests'] as Map?)?.map((k, v) => MapEntry(k as String, (v as num).toInt())) ?? {},
        visited: (m['visited'] as Map?)?.map((k, v) => MapEntry(k as String, v == true)) ?? {},
        serbuk: (m['serbuk'] as num?)?.toInt() ?? 0,
        caps: (m['caps'] as List?)?.cast<String>().toList() ?? [],
        checkpoint: Checkpoint.fromJson(m['checkpoint'] as Map<String, dynamic>?),
      );

  Profile clone() => Profile.fromJson(toJson());
}

class InputState {
  double sx = 0, sy = 0, kx = 0, ky = 0;
  final List<String> queued = [];
}

class RunState {
  int nextUid = 1;
  Map<String, bool> markers = {};
  bool totem = false, dodged = false, pod = false;
  int ringTries = 0, bellTries = 0;
}

class Settings {
  bool santai = false;
  bool mute = false;
}

class Tune {
  double speed = 1, damage = 1, shake = 1;
}

class Timed {
  final String text;
  double t;
  Timed(this.text, this.t);
}

class Trans {
  double t = 0;
  final String to;
  final String? door;
  Trans(this.to, this.door);
}

class ScreenReq {
  final String id;
  final dynamic arg;
  ScreenReq(this.id, this.arg);
}

class DialogLine {
  final String name, text;
  DialogLine(this.name, this.text);
}

class GameState {
  final bool trial;
  String? screen = 'title';
  dynamic screenArg;
  double time = 0, fade = 0, fxShake = 0, hitstop = 0;
  final InputState input = InputState();
  Profile? profile;
  Player player = Player();
  World? world;
  String? area;
  RunState run = RunState();
  final Settings settings;
  Tune tune = Tune();
  bool god = false;
  int maxHp = 100;
  Obj? target;
  String targetLabel = '';
  bool targetOk = false;
  Timed? banner;
  Timed? toast;
  String goal = '';
  Trans? trans;
  List<ScreenReq> screenQueue = [];
  List<DialogLine> dialogQueue = [];
  bool loaded = false;
  int? slot;

  GameState({this.trial = false, Settings? settings}) : settings = settings ?? Settings();

  Profile get pr => profile!;
  World get w => world!;
}

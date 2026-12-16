// Player movement and actions, enemies, the boss, and shared hit logic.
import 'dart:math' as math;

import 'data/families.dart';
import 'state.dart';
import 'world.dart';

final math.Random _rng = math.Random();
double _rand() => _rng.nextDouble();
double _hypot(double a, double b) => math.sqrt(a * a + b * b);
double _sign(double v) => v > 0 ? 1 : (v < 0 ? -1 : 0);

const List<double> _combo = [14, 14, 22];
const double kAttackTime = 0.3;
const double kDodgeTime = 0.26;
const double _dodgeDist = 1.8;

class EnemyStats {
  final double hp, speed, r, dmg;
  final bool shield;
  const EnemyStats(this.hp, this.speed, this.r, this.dmg, {this.shield = false});
}

const Map<String, EnemyStats> kEnemyStats = {
  'kumbang': EnemyStats(42, 1.5, 0.38, 12),
  'siput': EnemyStats(68, 0.7, 0.45, 16, shield: true),
};

/// What combat needs from the game spine.
abstract class CombatHooks {
  void sound(String name, [int arg = 0]);
  void shake(double a);
  void haptic(List<int> pattern);
  void hitstop(double t);
  void banner(String text);
  void interact();
  void jump();
  void skill(Family fam, int rank);
  void hitObjects(double hx, double hy, double reach);
  void bossDefeated();
}

Player newPlayer() => Player();

void spawnEnemy(GameState state, String kind, double x, double y) {
  final s = kEnemyStats[kind]!;
  state.w.enemies.add(Enemy(
    uid: 'e${state.run.nextUid++}',
    kind: kind,
    x: x,
    y: y,
    hp: s.hp,
    r: s.r,
    cd: 1 + _rand(),
  ));
}

void addFx(GameState state, String name, double x, double y, [double scale = 1, double lift = 0, double delay = 0]) {
  state.w.fx.add(Fx(name, x, y, scale: scale, lift: lift, delay: delay));
}

void floater(GameState state, double x, double y, String text, [int color = 0xFFFFF6D8]) {
  state.w.floaters.add(Floater(x, y, text, color));
}

// ---------- damage ----------
bool damagePlayer(GameState state, double amount, double fromX, double fromY, CombatHooks hooks) {
  final p = state.player;
  if (p.iframes > 0 || p.dead || state.god) return false;
  final easy = state.settings.santai ? 0.65 : 1.0;
  final dmg = (amount * easy).roundToDouble();
  p.hp = math.max(0, p.hp - dmg);
  p.iframes = 0.55;
  p.hurtT = 0.3;
  p.healT = 0;
  final dd = _hypot(p.x - fromX, p.y - fromY);
  final d = dd == 0 ? 1.0 : dd;
  p.kx = ((p.x - fromX) / d) * 5;
  p.ky = ((p.y - fromY) / d) * 5;
  floater(state, p.x, p.y - 1.2, '-${dmg.toInt()}', 0xFFFF8A7A);
  hooks.sound('hurt');
  hooks.shake(0.25);
  hooks.haptic([30]);
  if (p.hp <= 0) {
    p.dead = true;
    p.deadT = 0;
    hooks.sound('player_die');
    hooks.haptic([40, 60, 40]);
  }
  return true;
}

bool _damageEnemy(GameState state, Enemy e, double amount, double fromX, double fromY, CombatHooks hooks,
    {double knock = 0, double bind = 0, double stagger = 0, bool pierceShield = false}) {
  if (e.hp <= 0 || e.st == 'spawn') return false;
  if (e.kind == 'siput' && !pierceShield && e.st != 'recover') {
    final ax = fromX - e.x;
    if (_sign(ax) == e.face && ax.abs() > (fromY - e.y).abs() * 0.6) {
      floater(state, e.x, e.y - 1.1, 'Tertahan', 0xFFD8E6FF);
      addFx(state, 'hit', e.x + e.face * 0.4, e.y - 0.5, 0.6);
      hooks.sound('block');
      return false;
    }
  }
  e.hp -= amount;
  e.flash = 0.15;
  floater(state, e.x, e.y - 1.1, '${amount.round()}');
  addFx(state, 'hit', e.x, e.y - 0.45, 0.9);
  hooks.sound('hit');
  hooks.hitstop(0.05);
  if (knock != 0) {
    final dd = _hypot(e.x - fromX, e.y - fromY);
    final d = dd == 0 ? 1.0 : dd;
    e.x += ((e.x - fromX) / d) * knock;
    e.y += ((e.y - fromY) / d) * knock;
  }
  if (bind != 0) e.bind = math.max(e.bind, bind);
  if (stagger != 0 && (e.st == 'windup' || e.st == 'bashwind')) {
    e.st = 'recover';
    e.t = stagger;
  }
  if (e.hp <= 0) {
    e.st = 'dead';
    e.t = 0.5;
    addFx(state, 'clap', e.x, e.y - 0.3, 1.2);
    hooks.sound('enemy_die');
    hooks.haptic([20]);
  }
  return true;
}

bool _damageBoss(GameState state, Boss b, double amount, CombatHooks hooks) {
  if (!b.active || b.hp <= 0) return false;
  if (!b.open) {
    floater(state, b.x, b.y - 2.6, 'Inti tertutup', 0xFFD8E6FF);
    addFx(state, 'hit', b.x, b.y - 1.4, 0.6);
    hooks.sound('block');
    return false;
  }
  b.hp -= amount;
  b.flash = 0.15;
  floater(state, b.x, b.y - 2.6, '${amount.round()}');
  addFx(state, 'hit', b.x, b.y - 1.3, 1.1);
  hooks.sound('hit');
  hooks.hitstop(0.06);
  return true;
}

class _Target {
  final Enemy? enemy;
  final Boss? boss;
  _Target.enemy(Enemy this.enemy) : boss = null;
  _Target.boss(Boss this.boss) : enemy = null;
  bool get isBoss => boss != null;
  double get x => enemy?.x ?? boss!.x;
  double get y => enemy?.y ?? boss!.y;
  double get r => enemy?.r ?? 1.1;
  String get key => isBoss ? 'boss' : enemy!.uid;
}

List<_Target> _targets(GameState state) {
  final list = <_Target>[
    for (final e in state.w.enemies)
      if (e.hp > 0 && e.st != 'spawn') _Target.enemy(e),
  ];
  final b = state.w.boss;
  if (b != null && b.active && b.hp > 0) list.add(_Target.boss(b));
  return list;
}

void _hitTarget(GameState state, _Target t, double dmg, double fromX, double fromY, CombatHooks hooks,
    {double knock = 0, double bind = 0, double stagger = 0}) {
  if (t.isBoss) {
    _damageBoss(state, t.boss!, dmg, hooks);
  } else {
    _damageEnemy(state, t.enemy!, dmg, fromX, fromY, hooks, knock: knock, bind: bind, stagger: stagger);
  }
}

// ---------- player ----------
void updatePlayer(GameState state, double dt, CombatHooks hooks) {
  final p = state.player;
  final inp = state.input;
  final fam = familyById(state.pr.family);
  final rank = state.pr.form;
  final wasMoving = p.moving;
  p.animT += dt;
  p.evolveT = math.max(0, p.evolveT - dt);
  p.iframes = math.max(0, p.iframes - dt);
  p.hurtT = math.max(0, p.hurtT - dt);
  p.dodgeCd = math.max(0, p.dodgeCd - dt);
  p.comboT = math.max(0, p.comboT - dt);
  if (p.comboT <= 0) p.combo = 0;
  if (p.charges < 3) {
    p.chargeT += dt;
    if (p.chargeT >= 4) {
      p.chargeT = 0;
      p.charges++;
    }
  }
  if (p.dead) {
    p.deadT += dt;
    return;
  }

  double mx = inp.sx != 0 ? inp.sx : inp.kx;
  double my = inp.sy != 0 ? inp.sy : inp.ky;
  final ml = _hypot(mx, my);
  if (ml > 1) {
    mx /= ml;
    my /= ml;
  }
  final speed = 3.8 * state.tune.speed;

  final q = List<String>.from(inp.queued);
  inp.queued.clear();
  for (final a in q) {
    if (a == 'attack' && (p.act == 'idle' || (p.act == 'attack' && p.actT > kAttackTime * 0.6)) && p.z == 0) {
      _startAttack(state, hooks);
    } else if (a == 'dodge' && p.dodgeCd <= 0 && p.act != 'dodge' && p.z == 0) {
      _startDodge(state, mx, my, hooks);
    } else if (a == 'jump' && p.z == 0 && p.act == 'idle') {
      hooks.jump();
    } else if (a == 'skill' && p.act == 'idle' && p.z == 0) {
      hooks.skill(fam, rank);
    } else if (a == 'interact' && p.act == 'idle') {
      hooks.interact();
    } else if (a == 'heal' && p.act == 'idle' && p.dew > 0 && p.hp < state.maxHp) {
      p.act = 'heal';
      p.actT = 0;
      p.healT = 0.6;
    }
  }

  if (p.kx != 0 || p.ky != 0) {
    p.x += p.kx * dt;
    p.y += p.ky * dt;
    p.kx *= 0.82;
    p.ky *= 0.82;
    if (p.kx.abs() + p.ky.abs() < 0.05) {
      p.kx = 0;
      p.ky = 0;
    }
  }

  p.actT += dt;
  p.moving = false;
  if (p.act == 'attack') {
    if (!p.hitDone && p.actT > 0.08) {
      p.hitDone = true;
      _attackHit(state, hooks);
    }
    if (p.actT > kAttackTime) p.act = 'idle';
    p.x += p.dx * dt * 0.8;
    p.y += p.dy * dt * 0.8;
  } else if (p.act == 'dodge') {
    const v = _dodgeDist / kDodgeTime;
    p.x += p.ddx * v * dt;
    p.y += p.ddy * v * dt;
    if (p.actT > kDodgeTime) p.act = 'idle';
  } else if (p.act == 'skill') {
    final sl = p.slide;
    if (sl != null) {
      final v = sl.dist / 0.32;
      p.x += p.dx * v * dt;
      p.y += p.dy * v * dt;
      for (final t in _targets(state)) {
        if (sl.hit.contains(t.key)) continue;
        if (_hypot(t.x - p.x, t.y - p.y) < 0.9 + t.r) {
          sl.hit.add(t.key);
          _hitTarget(state, t, sl.damage, p.x, p.y, hooks, knock: 0.5);
        }
      }
      if (p.actT > 0.32) p.slide = null;
    }
    if (p.actT > p.actDur) p.act = 'idle';
  } else if (p.act == 'heal') {
    p.healT -= dt;
    if (p.healT <= 0 && p.act == 'heal') {
      p.dew--;
      p.hp = math.min(state.maxHp.toDouble(), p.hp + 30);
      floater(state, p.x, p.y - 1.3, '+30', 0xFF9FE8A0);
      hooks.sound('heal');
      p.act = 'idle';
    }
    if (p.hurtT > 0) p.act = 'idle';
  } else if (p.act == 'jump') {
    final T = p.jumpDur;
    final k = math.min(1.0, p.actT / T);
    if (p.jumpTo != null) {
      p.x = p.jumpFrom![0] + (p.jumpTo![0] - p.jumpFrom![0]) * k;
      p.y = p.jumpFrom![1] + (p.jumpTo![1] - p.jumpFrom![1]) * k;
    } else {
      p.x += mx * speed * 0.8 * dt;
      p.y += my * speed * 0.8 * dt;
      if (ml > 0.1) _setFacing(p, mx, my);
    }
    p.z = math.sin(k * math.pi) * p.jumpH;
    p.vz = math.cos(k * math.pi);
    if (k >= 1) {
      p.z = 0;
      p.act = 'idle';
      if (p.jumpTo != null) {
        p.layer = p.jumpLayer;
        p.ledge = p.jumpLedge;
        p.jumpTo = null;
      }
      addFx(state, 'dust', p.x, p.y, 0.6);
      hooks.sound('land');
    }
  } else if (p.act == 'idle') {
    if (ml > 0.15) {
      p.x += mx * speed * dt;
      p.y += my * speed * dt;
      _setFacing(p, mx, my);
      p.moving = true;
      p.stepT -= dt;
      if (p.stepT <= 0) {
        p.stepT = 0.34;
        hooks.sound('footstep');
      }
    } else {
      p.stepT = 0;
    }
  }
  if (wasMoving != p.moving) p.animT = 0;
  if (!(p.act == 'jump' && p.jumpTo != null)) resolve(state, p, 0.32);
}

void _setFacing(Player p, double mx, double my) {
  final ll = _hypot(mx, my);
  final l = ll == 0 ? 1.0 : ll;
  p.dx = mx / l;
  p.dy = my / l;
  if (mx.abs() > 0.15) p.face = _sign(mx);
}

void _startAttack(GameState state, CombatHooks hooks) {
  final p = state.player;
  _Target? best;
  double bd = 2.4;
  for (final t in _targets(state)) {
    final dx = t.x - p.x;
    final dy = t.y - p.y;
    final d = _hypot(dx, dy);
    if (d > bd + t.r) continue;
    final dot = (dx * p.dx + dy * p.dy) / (d == 0 ? 1 : d);
    if (dot < math.cos((55 * math.pi) / 180) && d > 0.9) continue;
    best = t;
    bd = d;
  }
  if (best != null) _setFacing(p, best.x - p.x, best.y - p.y);
  if (p.comboT <= 0) p.combo = 0;
  p.act = 'attack';
  p.actT = 0;
  p.hitDone = false;
  p.comboStep = p.combo;
  p.combo = (p.combo + 1) % 3;
  p.comboT = 0.7;
  hooks.sound('attack', p.comboStep);
  addFx(state, 'clap', p.x + p.dx * 0.9, p.y + p.dy * 0.9, 0.75 + p.comboStep * 0.15, 0.5);
}

void _attackHit(GameState state, CombatHooks hooks) {
  final p = state.player;
  final dmg = _combo[p.comboStep] * state.tune.damage;
  const reach = 1.3;
  final hx = p.x + p.dx * 0.75;
  final hy = p.y + p.dy * 0.75;
  for (final t in _targets(state)) {
    if (_hypot(t.x - hx, (t.y - hy) * 1.2) > reach * 0.75 + t.r) continue;
    _hitTarget(state, t, dmg, p.x, p.y, hooks, knock: p.comboStep == 2 ? 0.35 : 0.08);
  }
  hooks.hitObjects(hx, hy, reach);
}

void _startDodge(GameState state, double mx, double my, CombatHooks hooks) {
  final p = state.player;
  final l = _hypot(mx, my);
  p.ddx = l > 0.15 ? mx / l : p.dx;
  p.ddy = l > 0.15 ? my / l : p.dy;
  if (l > 0.15) _setFacing(p, mx, my);
  p.act = 'dodge';
  p.actT = 0;
  p.iframes = math.max(p.iframes, 0.18);
  p.dodgeCd = 1.2;
  addFx(state, 'dust', p.x, p.y, 0.7);
  hooks.sound('dodge');
}

class JumpTarget {
  final List<double> to;
  final int layer;
  final String? ledge;
  JumpTarget(this.to, this.layer, this.ledge);
}

void startJump(GameState state, JumpTarget? target, CombatHooks hooks) {
  final p = state.player;
  p.act = 'jump';
  p.actT = 0;
  if (target != null) {
    p.jumpFrom = [p.x, p.y];
    p.jumpTo = target.to;
    p.jumpLayer = target.layer;
    p.jumpLedge = target.layer == 1 ? target.ledge : null;
    p.jumpDur = 0.62;
    p.jumpH = 1.4;
    final ddx = target.to[0] - p.x;
    _setFacing(p, ddx == 0 ? p.face : ddx, target.to[1] - p.y);
  } else {
    p.jumpTo = null;
    p.jumpDur = 0.5;
    p.jumpH = 0.8;
  }
  hooks.sound('jump');
}

void castSkill(GameState state, Family fam, int rank, CombatHooks hooks) {
  final p = state.player;
  final s = skillStats(fam, rank);
  final dmg = s.damage * state.tune.damage;
  p.act = 'skill';
  p.actT = 0;
  p.actDur = 0.5;
  hooks.sound('skill');
  if (s.radius > 0) {
    final r = s.radius;
    state.w.fx.add(Fx('ring', p.x, p.y, r: r, color: fam.color.toARGB32()));
    for (int i = 0; i < 6; i++) {
      final a = (i / 6) * math.pi * 2;
      addFx(state, 'clap', p.x + math.cos(a) * r * 0.7, p.y + math.sin(a) * r * 0.5, 0.6, 0.3, i * 0.03);
    }
    for (final t in _targets(state)) {
      if (_hypot(t.x - p.x, (t.y - p.y) * 1.2) > r + t.r) continue;
      _hitTarget(state, t, dmg, p.x, p.y, hooks,
          bind: s.bind, stagger: s.stagger, knock: fam.skillKind == 'magnet' ? -0.45 : 0.2);
    }
  } else if (fam.skillKind == 'fire') {
    state.w.shots.add(Shot(
      x: p.x + p.dx * 0.6,
      y: p.y + p.dy * 0.6,
      vx: p.dx * s.speed,
      vy: p.dy * s.speed,
      life: s.range / s.speed,
      dmg: dmg,
    ));
  } else {
    p.slide = Slide(s.distance, dmg);
    p.iframes = math.max(p.iframes, 0.35);
    p.actDur = 0.36;
    addFx(state, 'dust', p.x, p.y, 0.9);
  }
}

// ---------- shots ----------
void updateShots(GameState state, double dt, CombatHooks hooks) {
  final w = state.w;
  for (final s in w.shots) {
    s.t += dt;
    s.x += s.vx * dt;
    s.y += s.vy * dt;
    s.life -= dt;
    if (s.friendly) {
      for (final t in _targets(state)) {
        if (_hypot(t.x - s.x, t.y - s.y) < t.r + 0.35) {
          _hitTarget(state, t, s.dmg, s.x - s.vx, s.y - s.vy, hooks, knock: 0.3);
          addFx(state, 'clap', s.x, s.y - 0.3, 0.8);
          s.life = 0;
          break;
        }
      }
    }
  }
  w.shots = w.shots.where((s) => s.life > 0).toList();
}

// ---------- enemies ----------
void updateEnemies(GameState state, double dt, CombatHooks hooks) {
  final p = state.player;
  final w = state.w;
  final telegraph = state.settings.santai ? 1.3 : 1.0;
  int attacking = w.enemies.where((e) => e.st == 'windup' || e.st == 'charge' || e.st == 'bashwind' || e.st == 'bash').length;
  for (final e in w.enemies) {
    e.animT += dt;
    e.flash = math.max(0, e.flash - dt);
    e.t -= dt;
    if (e.st == 'dead') continue;
    if (e.st == 'spawn') {
      if (e.t <= 0) {
        e.st = 'walk';
        e.t = 0;
      }
      continue;
    }
    if (e.bind > 0) {
      e.bind -= dt;
      continue;
    }
    final dx = p.x - e.x;
    final dy = p.y - e.y;
    final dd = _hypot(dx, dy);
    final d = dd == 0 ? 1.0 : dd;
    final S = kEnemyStats[e.kind]!;
    e.cd -= dt;
    final playerOnGround = p.layer == 0 && !p.dead;
    if (e.kind == 'kumbang') {
      if (e.st == 'walk') {
        if (playerOnGround && d > 1.2) {
          e.x += (dx / d) * S.speed * dt;
          e.y += (dy / d) * S.speed * dt;
        }
        if (dx.abs() > 0.1) e.face = _sign(dx);
        if (playerOnGround && d < 4.5 && e.cd <= 0 && attacking < 2) {
          e.st = 'windup';
          e.t = 0.65 * telegraph;
          e.ax = dx / d;
          e.ay = dy / d;
          attacking++;
          hooks.sound('charge');
        }
      } else if (e.st == 'windup') {
        if (e.t <= 0) {
          e.st = 'charge';
          e.t = 0.55;
          e.hitP = false;
        }
      } else if (e.st == 'charge') {
        e.x += e.ax * 7 * dt;
        e.y += e.ay * 7 * dt;
        if (!e.hitP && _hypot(p.x - e.x, p.y - e.y) < e.r + 0.35 && p.z < 0.4) {
          e.hitP = damagePlayer(state, S.dmg, e.x, e.y, hooks);
        }
        if (e.t <= 0) {
          e.st = 'recover';
          e.t = 0.7;
        }
      } else if (e.st == 'recover' && e.t <= 0) {
        e.st = 'walk';
        e.cd = 1.4 + _rand() * 1.2;
      }
    } else if (e.kind == 'siput') {
      if (e.st == 'walk') {
        if (playerOnGround && d > 1.1) {
          e.x += (dx / d) * S.speed * dt;
          e.y += (dy / d) * S.speed * dt;
        }
        if (dx.abs() > 0.1) e.face = _sign(dx);
        if (playerOnGround && d < 1.7 && e.cd <= 0 && attacking < 2) {
          e.st = 'bashwind';
          e.t = 0.6 * telegraph;
          e.ax = dx / d;
          e.ay = dy / d;
          attacking++;
        }
      } else if (e.st == 'bashwind') {
        if (e.t <= 0) {
          e.st = 'bash';
          e.t = 0.3;
          e.hitP = false;
        }
      } else if (e.st == 'bash') {
        e.x += e.ax * 3 * dt;
        e.y += e.ay * 3 * dt;
        if (!e.hitP && _hypot(p.x - e.x, p.y - e.y) < e.r + 0.55) e.hitP = damagePlayer(state, S.dmg, e.x, e.y, hooks);
        if (e.t <= 0) {
          e.st = 'recover';
          e.t = 0.9;
        }
      } else if (e.st == 'recover' && e.t <= 0) {
        e.st = 'walk';
        e.cd = 1.5 + _rand();
      }
    }
    for (final o in w.enemies) {
      if (identical(o, e) || o.st == 'dead') continue;
      final ox = e.x - o.x;
      final oy = e.y - o.y;
      final od = _hypot(ox, oy);
      if (od < e.r + o.r && od > 0.001) {
        e.x += (ox / od) * (e.r + o.r - od) * 0.5;
        e.y += (oy / od) * (e.r + o.r - od) * 0.5;
      }
    }
    resolve(state, e, e.r);
  }
  w.enemies = w.enemies.where((e) => !(e.st == 'dead' && e.t <= 0)).toList();
}

// ---------- boss: Penjaga Ranting ----------
void startBoss(GameState state, CombatHooks hooks) {
  final b = state.w.boss!;
  final caps = state.pr.caps.length;
  b.active = true;
  b.x = b.def.x;
  b.y = b.def.y;
  b.maxHp = const [280.0, 340.0, 400.0][math.min(2, caps)];
  b.hp = b.maxHp;
  b.phase = 1;
  b.st = 'idle';
  b.t = 1.6;
  b.open = false;
  b.openT = 0;
  b.flash = 0;
  b.cycle = 0;
  b.hazards = [];
  b.animT = 0;
  b.activeLever = null;
  hooks.sound('boss_roar');
  hooks.banner('Penjaga Ranting');
}

void updateBoss(GameState state, double dt, CombatHooks hooks) {
  final w = state.w;
  final b = w.boss;
  if (b == null || !b.active) return;
  final p = state.player;
  b.animT += dt;
  b.flash = math.max(0, b.flash - dt);
  final tele = state.settings.santai ? 1.3 : 1.0;
  for (final h in b.hazards) {
    h.t -= dt;
    if (h.t <= 0 && !h.struck) {
      h.struck = true;
      h.fade = 0.3;
      bool hit = false;
      if (h.kind == 'circle') {
        hit = _hypot(p.x - h.x!, (p.y - h.y!) * 1.2) < h.r;
      } else if (h.kind == 'line') {
        hit = (p.y - h.y!).abs() < h.hw && p.x > h.x0 && p.x < h.x1;
      } else if (h.kind == 'sweep') {
        final dx = p.x - b.x;
        final dy = p.y - b.y;
        hit = dy > -0.5 && _hypot(dx, dy * 1.2) < h.r;
      }
      if (hit && p.layer == 0 && p.z < 0.5) damagePlayer(state, h.dmg, h.x ?? b.x, h.y ?? b.y, hooks);
      addFx(state, 'dust', h.x ?? b.x, h.y ?? (b.y + 1.5), h.kind == 'sweep' ? 1.8 : 1);
      hooks.shake(0.15);
      hooks.sound('boss_slam');
    }
    if (h.struck) h.fade -= dt;
  }
  b.hazards = b.hazards.where((h) => !h.struck || h.fade > 0).toList();

  if (b.hp <= 0) {
    if (b.st != 'dead') {
      b.st = 'dead';
      b.t = 1.6;
      b.hazards = [];
      hooks.sound('enemy_die');
      hooks.haptic([30, 50, 30, 50, 60]);
    }
    b.t -= dt;
    if (b.t <= 0) hooks.bossDefeated();
    return;
  }
  if (b.phase == 1 && b.hp <= b.maxHp * 0.55) {
    b.phase = 2;
    hooks.sound('boss_phase');
    hooks.banner('Fase kedua');
  }

  for (final o in w.objects) {
    if (o.t == 'lever' && o.kind == 'root') o.glow = o.id == b.activeLever ? 1 : 0;
  }

  if (b.open) {
    b.openT -= dt;
    if (b.openT <= 0) {
      b.open = false;
      b.st = 'idle';
      b.t = 1.2;
    }
    return;
  }
  b.t -= dt;
  if (b.st == 'idle' && b.t <= 0) {
    b.cycle++;
    final ph2 = b.phase == 2;
    if (b.cycle % 2 == 1) {
      b.st = 'sweep';
      b.t = 0.9 * tele;
      b.hazards.add(Hazard('sweep', r: 3.6, t: 0.9 * tele, dmg: 16));
    } else {
      b.st = 'seeds';
      b.t = 1.4 * tele;
      if (ph2) {
        const lanes = [7.2, 9.3, 11.4];
        for (int i = 0; i < lanes.length; i++) {
          b.hazards.add(Hazard('line', y: lanes[i], hw: 0.75, x0: 2.6, x1: w.w - 2.6, t: (0.9 + i * 0.55) * tele, dmg: 14));
        }
        b.t = (0.9 + 2 * 0.55) * tele + 0.3;
      } else {
        for (int i = 0; i < 2; i++) {
          final ox = (i == 0 ? -1 : 1) * (0.5 + _rand());
          b.hazards.add(Hazard('circle', x: p.x + ox * 0.6, y: p.y + (_rand() - 0.5), r: 1.1, t: (0.9 + i * 0.3) * tele, dmg: 12));
        }
      }
    }
  } else if ((b.st == 'sweep' || b.st == 'seeds') && b.t <= 0) {
    b.st = 'idle';
    b.t = 0.8;
    b.activeLever = b.activeLever == 'rootL' ? 'rootR' : 'rootL';
    b.leverT = 5.5;
  }
  if (b.activeLever != null) {
    b.leverT -= dt;
    if (b.leverT <= 0) b.activeLever = null;
  }
}

void openBoss(GameState state, CombatHooks hooks) {
  final b = state.w.boss!;
  b.open = true;
  b.openT = 5 + (state.settings.santai ? 2 : 0);
  b.st = 'stunned';
  b.hazards = [];
  b.activeLever = null;
  hooks.sound('lever');
  hooks.banner('Inti terbuka! Serang!');
}

void updateFx(GameState state, double dt) {
  final w = state.w;
  for (final f in w.fx) {
    f.t += dt;
  }
  w.fx = w.fx.where((f) => f.t < (f.name == 'ring' ? 0.5 : 0.6) + f.delay).toList();
  for (final f in w.floaters) {
    f.t += dt;
    f.y -= dt * 0.9;
  }
  w.floaters = w.floaters.where((f) => f.t < 0.9).toList();
}

// Sporehollow — game spine. Game builds the run's state and the
// update loop; the named actions (startNewGame, enterArea, openScreen…) are
// what the UI calls.
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio.dart';
import 'combat.dart';
import 'data/areas.dart';
import 'data/families.dart';
import 'sprites.dart';
import 'state.dart';
import 'world.dart';

const Set<String> kPausing = {'title', 'select', 'pause', 'kuncup', 'journal', 'dialog', 'evolve', 'dead', 'victory', 'trial'};
const String _saveKey = 'spore_hollow_save_v1';

double _hypot(double a, double b) => math.sqrt(a * a + b * b);

class SaveData {
  List<Profile?> slots = [null, null, null];
}

class Game extends ChangeNotifier implements CombatHooks {
  GameState _state = GameState();
  GameState? _storyState;
  GameState get state => _state;
  final Sprites sprites = Sprites();
  final GameAudio audio = GameAudio();
  SaveData save = SaveData();
  String? selectChoice;
  double? skillPreviewAt;
  double screenOpenedAt = 0;
  int? confirmDeleteSlot; // overlay shown over the title screen
  bool _firstInit = true;
  bool _disposed = false;

  // ---------- boot ----------
  Future<void> boot() async {
    await Future.wait([
      sprites.load(),
      _loadSave(),
    ]);
    if (_disposed) return;
    state.loaded = true;
    state.screen = 'title';
    _init();
    notifyListeners();
  }

  Future<void> _loadSave() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_saveKey);
      if (raw == null) return;
      final d = jsonDecode(raw) as Map<String, dynamic>;
      if (d['version'] == 1 && d['slots'] is List) {
        final slots = d['slots'] as List;
        save.slots = List.generate(3, (i) {
          final s = i < slots.length ? slots[i] : null;
          return s == null ? null : Profile.fromJson(Map<String, dynamic>.from(s as Map));
        });
      }
    } catch (_) {}
  }

  Future<void> _writeSave() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ok = await prefs.setString(
          _saveKey, jsonEncode({'version': 1, 'slots': save.slots.map((s) => s?.toJson()).toList()}));
      if (!ok) toast('Progres belum tersimpan');
    } catch (_) {
      toast('Progres belum tersimpan');
    }
  }

  void _init() {
    final s = state;
    s.time = 0;
    s.fade = 0;
    s.trans = null;
    s.screenQueue = [];
    s.input.queued.clear();
    if (_firstInit) {
      _firstInit = false;
      s.screen = 'title';
      openScreen('title');
      return;
    }
    if (s.slot != null && save.slots[s.slot!] != null) {
      continueGame(s.slot!);
    } else {
      openScreen('title');
    }
  }

  // ---------- helpers ----------
  @override
  void sound(String name, [int arg = 0]) => audio.play(name, arg);

  void toast(String text, [double t = 2.4]) => state.toast = Timed(text, t);

  @override
  void banner(String text, [double t = 2.2]) => state.banner = Timed(text, t);

  @override
  void haptic(List<int> pattern) {
    try {
      if (pattern.length > 2) {
        HapticFeedback.heavyImpact();
      } else if (pattern.first >= 30) {
        HapticFeedback.mediumImpact();
      } else {
        HapticFeedback.lightImpact();
      }
    } catch (_) {}
  }

  @override
  void shake(double a) => state.fxShake = math.max(state.fxShake, a * state.tune.shake);

  @override
  void hitstop(double t) => state.hitstop = math.max(state.hitstop, t);

  void persist() {
    if (state.trial || state.slot == null || state.profile == null) return;
    save.slots[state.slot!] = state.pr.clone();
    _writeSave();
  }

  // ---------- screens ----------
  void openScreen(String id, [dynamic arg]) {
    state.screen = id;
    state.screenArg = arg;
    screenOpenedAt = state.time;
    confirmDeleteSlot = null;
    clearInput?.call();
    if (id == 'select') state.screenArg = arg ?? state.slot ?? 0;
    if (id == 'evolve') state.screenArg = arg ?? state.pr.rank;
    _loadFormArt();
    if (id == 'dialog' && state.dialogQueue.isEmpty) closeScreen();
  }

  void closeScreen() {
    if (state.screenQueue.isNotEmpty) {
      final next = state.screenQueue.removeAt(0);
      openScreen(next.id, next.arg);
      return;
    }
    state.screen = null;
    state.screenArg = null;
    _loadFormArt();
  }

  void queueScreen(String id, [dynamic arg]) {
    if (state.screen != null) {
      state.screenQueue.add(ScreenReq(id, arg));
    } else {
      openScreen(id, arg);
    }
  }

  /// Set by the input layer so screens can drop held keys / the stick.
  VoidCallback? clearInput;

  // ---------- flow ----------
  void startNewGame(int slot, String family, {bool quiet = false}) {
    state.slot = slot;
    state.profile = Profile(family: family);
    state.player = newPlayer();
    state.run = RunState();
    _applyForm();
    state.player.hp = state.maxHp.toDouble();
    enterArea('A01', null);
    if (!quiet) persist();
    closeScreen();
    if (!quiet) {
      banner('Sarang Tunggul');
      _say('nenek');
    }
  }

  void continueGame(int slot) {
    state.slot = slot;
    state.profile = save.slots[slot]!.clone();
    final p = state.pr;
    if (!kAreas.containsKey(p.checkpoint.area)) p.checkpoint = Checkpoint('A01', 10, 9);
    state.player = newPlayer();
    state.run = RunState();
    _applyForm();
    state.player.hp = state.maxHp.toDouble();
    _respawn();
    closeScreen();
  }

  void _applyForm() {
    state.maxHp = maxHpForRank(state.pr.rank);
    _loadFormArt();
  }

  void _loadFormArt() {
    final profile = state.profile;
    final active = profile == null ? null : '${familyById(profile.family).key}_E${profile.form}';
    final preview = switch (state.screen) {
      'select' when selectChoice != null => '${familyById(selectChoice).key}_E0',
      'evolve' => '${familyById(profile?.family).key}_E${state.screenArg}',
      _ => null,
    };
    sprites.showForms(active: active, preview: preview);
  }

  void enterArea(String areaId, String? doorId) {
    buildArea(state, areaId, doorId, previewArt: sprites.areas[areaId]);
    if (state.trial) {
      state.pr.checkpoint = Checkpoint(areaId, state.player.x, state.player.y);
    }
    _updateTarget();
    state.goal = _goalText();
    state.fade = 1;
    final enc = state.w.encounter;
    if (enc != null && !enc.lock) _startEncounter();
  }

  void _respawn() {
    final cp = state.pr.checkpoint;
    final p = state.player;
    p.dead = false;
    p.hp = state.maxHp.toDouble();
    p.dew = 2;
    p.charges = 3;
    p.act = 'idle';
    p.evolveT = 0;
    p.iframes = 1;
    enterArea(cp.area, null);
    if (cp.x != null) {
      p.x = cp.x!;
      p.y = cp.y!;
    }
  }

  void _say(String who) {
    final f = state.pr;
    List<String> lines;
    if (f.flag('capDaun')) {
      lines = [
        'Cap Daun! Penjaga Ranting sudah sadar kembali.',
        'Dua Cap lagi menunggu di Sungai dan Tambang. Jalannya masih tumbuh — kembalilah nanti.',
      ];
    } else if (f.flag('core')) {
      lines = [
        'Inti Lumut menyala! Ketiga jalan wilayah di Terowongan Lumut kini terbuka.',
        'Kebun Lonceng di utara menuju Menara Kanopi. Penjaganya dikuasai Layu.',
      ];
    } else {
      lines = [
        'Ah, bibit kecil sudah bangun.',
        'Layu menyumbat tiga jalur cahaya ke Jantung Hutan.',
        'Carilah Cap Daun, Cap Air, dan Cap Bara. Mulailah dari Padang Embun di timur.',
      ];
    }
    state.dialogQueue = lines.map((t) => DialogLine('Nenek Tudung', t)).toList();
    queueScreen('dialog');
  }

  void unlockRank(int rank) {
    final pr = state.pr;
    if (pr.rank >= rank) return;
    pr.rank = rank;
    _applyForm();
    state.player.hp = math.min(state.maxHp.toDouble(), state.player.hp + 10);
    sound('evolve');
    haptic([20, 40, 20, 40, 60]);
    persist();
    queueScreen('evolve', rank);
  }

  String _goalText() {
    if (state.trial) return 'Buka ikon uang untuk mengganti karakter atau pindah area.';
    final f = state.pr;
    if (!f.flag('training')) {
      return 'Selesaikan latihan di Padang Embun: ikuti jejak serbuk, elak semburan, pecahkan polong, sentuh tugu.';
    }
    if (!f.flag('rings')) return 'Buka Pintu Akar: sejajarkan tiga cincin sesuai mural.';
    if (!f.flag('core')) return 'Ambil Inti Lumut di Terowongan Lumut.';
    if (!f.flag('bells')) return 'Bunyikan urutan lonceng di Kebun Lonceng.';
    if (!f.flag('arena7')) return 'Menangkan dua gelombang di Arena Kumbang.';
    if (!f.flag('capDaun')) return 'Kalahkan Penjaga Ranting di Menara Kanopi.';
    return 'Cap Daun didapat! Wilayah Sungai dan Bara segera hadir.';
  }

  // ---------- encounters ----------
  void _startEncounter() {
    final enc = state.w.encounter!;
    enc.active = true;
    enc.wave = -1;
    enc.pause = 0;
    _nextWave();
  }

  void _nextWave() {
    final enc = state.w.encounter!;
    enc.wave++;
    final list = enc.waves[enc.wave];
    for (int i = 0; i < list.length; i++) {
      final sp = enc.spawns[i % enc.spawns.length];
      spawnEnemy(state, list[i], sp[0], sp[1]);
    }
    if (enc.lock) {
      banner('Gelombang ${enc.wave + 1}');
      sound('wave');
    }
  }

  void _updateEncounter(double dt) {
    final w = state.w;
    final enc = w.encounter;
    if (enc == null || enc.done) return;
    if (!enc.active) {
      if (state.player.y < enc.trigger) _startEncounter();
      return;
    }
    if (enc.pause > 0) {
      enc.pause -= dt;
      if (enc.pause <= 0) _nextWave();
      return;
    }
    if (w.enemies.isEmpty) {
      if (enc.wave < enc.waves.length - 1) {
        enc.pause = 3;
        final p = state.player;
        p.hp = math.min(state.maxHp.toDouble(), p.hp + 15);
        floater(state, p.x, p.y - 1.3, '+15', 0xFF9FE8A0);
      } else {
        enc.done = true;
        enc.active = false;
        state.pr.flags[enc.id] = true;
        if (enc.lock) {
          banner('Arena tuntas!');
          sound('solve');
          haptic([20, 30, 40]);
          _spawnAfter(enc.id, state.area!);
        }
        persist();
        state.goal = _goalText();
      }
    }
  }

  void _spawnAfter(String flag, String areaId) {
    for (final raw in kAreas[areaId]!['objects'] as List) {
      final m = Map<String, dynamic>.from(raw as Map);
      if (m['after'] != flag) continue;
      final o = Obj.fromMap(m)
        ..uid = 'o${state.run.nextUid++}'
        ..r = 0.42
        ..open = false;
      state.w.objects.add(o);
    }
  }

  // ---------- interactions ----------
  @override
  void interact() {
    final o = state.target;
    if (o == null) return;
    final pr = state.pr;
    final f = pr.flags;
    final p = state.player;
    if (o.isDoor) {
      if (!isDoorUsable(state, o)) {
        sound('wrong');
        final locked = (state.w.encounter?.active ?? false) || (state.w.boss?.active ?? false);
        toast(locked ? 'Arena terkunci sampai tuntas' : reqStatus(state, o.req, o).label);
        return;
      }
      if (o.lift && !pr.flag('lift')) f['lift'] = true;
      sound('door');
      state.trans = Trans(o.to!, o.id);
      clearInput?.call();
      return;
    }
    switch (o.t) {
      case 'chest':
        o.open = true;
        pr.chests['${state.area}:${o.id}'] = 1;
        pr.serbuk += 10;
        sound('chest');
        haptic([15]);
        floater(state, o.x, o.y - 1.2, '+10 Serbuk', 0xFFFFE08A);
        addFx(state, 'clap', o.x, o.y - 0.5, 1);
        persist();
        break;
      case 'kuncup':
        openScreen('kuncup');
        break;
      case 'lantern':
      case 'bench':
        p.hp = state.maxHp.toDouble();
        p.dew = 2;
        p.charges = 3;
        pr.checkpoint = Checkpoint(state.area!, p.x, p.y);
        sound('checkpoint');
        toast(o.t == 'bench' ? 'Bangku Teduh · HP pulih · tersimpan' : 'Checkpoint · HP pulih · tersimpan');
        persist();
        break;
      case 'totem':
        o.done = true;
        state.run.totem = true;
        sound('solve');
        toast('Tugu tutorial tersentuh');
        _checkTraining();
        break;
      case 'hook':
        o.on = true;
        f['hook_${o.id}'] = true;
        sound('click');
        if (pr.flag('hook_h1') && pr.flag('hook_h2')) {
          toast('Kedua pengait tertarik · Kolam Cermin segera hadir');
        } else {
          toast('Pengait 1/2');
        }
        persist();
        break;
      case 'ring':
        if (pr.flag('rings')) {
          toast('Cincin sudah terkunci');
          return;
        }
        o.v = (o.v + 1) % 3;
        o.spin = 1;
        for (final r in state.w.objects) {
          if (r.t == 'ring') r.ok = false;
        }
        sound('click');
        break;
      case 'lever':
        _leverAction(o);
        break;
      case 'npc':
        _say(o.id!);
        break;
      case 'bell':
        _ringBell(o);
        break;
      case 'core':
        o.hidden = true;
        f['core'] = true;
        sound('solve');
        banner('Inti Lumut · pintu wilayah menyala');
        addFx(state, 'clap', o.x, o.y - 0.6, 1.5);
        persist();
        unlockRank(1);
        state.goal = _goalText();
        break;
      case 'mural':
        toast(state.area == 'A03' ? 'Mural: Daun → Tetes → Bara' : 'Mural: Daun → Hujan → Angin');
        break;
      default:
    }
  }

  void _leverAction(Obj o) {
    final pr = state.pr;
    final rings = state.w.objects.where((r) => r.t == 'ring').toList();
    if (o.kind == 'test') {
      if (pr.flag('rings')) {
        toast('Pintu Akar sudah terbuka');
        return;
      }
      o.pulled = true;
      sound('lever');
      bool all = true;
      for (final r in rings) {
        r.ok = r.v == r.want;
        if (!r.ok) all = false;
      }
      if (all) {
        pr.flags['rings'] = true;
        for (final ring in rings) {
          addFx(state, 'socket_flash', ring.x, ring.y - 0.5, 0.75);
        }
        sound('door');
        haptic([20, 40, 20]);
        banner('Pintu Akar terbuka');
        persist();
        state.goal = _goalText();
      } else {
        sound('wrong');
        state.run.ringTries++;
        toast(state.run.ringTries >= 2
            ? 'Petunjuk: lihat mural di kiri pintu'
            : '${rings.where((r) => r.ok).length}/3 cincin tepat');
      }
    } else if (o.kind == 'reset') {
      if (pr.flag('rings')) return;
      for (int i = 0; i < rings.length; i++) {
        rings[i].v = const [2, 0, 1][i];
        rings[i].ok = false;
      }
      sound('click');
      toast('Cincin kembali ke awal');
    } else if (o.kind == 'root') {
      final b = state.w.boss;
      if (b != null && b.active && b.activeLever == o.id && !b.open) {
        o.pulled = true;
        openBoss(state, this);
      } else {
        sound('wrong');
        toast((b?.active ?? false) ? 'Tunggu tuas akar menyala' : 'Tuas akar diam');
      }
    }
  }

  void _ringBell(Obj o) {
    final w = state.w;
    final pr = state.pr;
    o.ringT = 1;
    addFx(state, 'echo_ripple', o.x, o.y - 0.7, 0.75);
    sound('bell', kBellIndex[o.id] ?? 0);
    if (pr.flag('bells')) return;
    w.bellSeq.add(o.id!);
    bool ok = true;
    for (int i = 0; i < w.bellSeq.length; i++) {
      if (i >= kBellOrder.length || kBellOrder[i] != w.bellSeq[i]) ok = false;
    }
    if (!ok) {
      w.bellSeq = [];
      sound('wrong');
      state.run.bellTries++;
      toast(state.run.bellTries >= 2 ? 'Petunjuk: ikuti mural di tengah kebun' : 'Urutan terhapus');
      return;
    }
    if (w.bellSeq.length == kBellOrder.length) {
      pr.flags['bells'] = true;
      sound('solve');
      banner('Jalan ke Arena Kumbang terbuka');
      persist();
      state.goal = _goalText();
    } else {
      toast('${w.bellSeq.length}/3');
    }
  }

  void _checkTraining() {
    final pr = state.pr;
    if (pr.flag('training')) return;
    final m = state.run.markers;
    final markersDone = const ['m1', 'm2', 'm3', 'm4'].every((k) => m[k] == true);
    final parts = [markersDone, state.run.dodged, state.run.pod, state.run.totem];
    if (parts.every((b) => b)) {
      pr.flags['training'] = true;
      sound('solve');
      banner('Latihan selesai · Pintu Akar terbuka di timur');
      persist();
      state.goal = _goalText();
    } else {
      toast('Latihan ${parts.where((b) => b).length}/4');
    }
  }

  // ---------- hooks for combat ----------
  @override
  void jump() {
    final p = state.player;
    final curLedge = p.layer == 1 ? p.ledge : null;
    final mark = state.w.objects
        .where((o) => o.t == 'jump' && _hypot(o.x - p.x, o.y - p.y) < 1 && o.onLedge == curLedge)
        .firstOrNull;
    if (mark != null) {
      startJump(
          state,
          JumpTarget(mark.jumpTo!, mark.jumpLayer,
              mark.jumpLayer == 1 ? (state.w.ledges.isNotEmpty ? state.w.ledges[0].id : null) : null),
          this);
    } else {
      startJump(state, null, this);
    }
  }

  @override
  void skill(Family fam, int rank) {
    final p = state.player;
    final sock = state.w.objects.where((o) => o.t == 'socket' && _hypot(o.x - p.x, o.y - p.y) < 1.8).firstOrNull;
    if (sock != null) {
      final blk = state.w.objects.where((o) => o.id == sock.opens).firstOrNull;
      if (blk != null && !blk.open) {
        blk.open = true;
        state.pr.flags['open_${blk.id}'] = true;
        const flavor = {
          'bind': 'Sulur spora mengurai akar',
          'fire': 'Hangat bibit melunakkan akar',
          'slide': 'Tubuh jeli menekan akar hingga renggang',
          'echo': 'Gema kristal meretakkan akar',
        };
        toast(flavor[fam.skillKind] ?? 'Akar terbuka');
        sound('skill');
        addFx(state, 'clap', blk.x, blk.y - 0.4, 1.4);
        persist();
        p.act = 'skill';
        p.actT = 0;
        p.actDur = 0.5;
        return;
      }
    }
    if (p.charges <= 0) {
      sound('wrong');
      toast('Muatan skill pulih tiap 4 detik');
      return;
    }
    p.charges--;
    castSkill(state, fam, rank, this);
  }

  @override
  void hitObjects(double hx, double hy, double reach) {
    for (final o in state.w.objects) {
      if (o.t == 'pod' && !o.broken && _hypot(o.x - hx, o.y - hy) < reach + 0.4) {
        o.hp = (o.hp ?? 2) - 1;
        o.shake = 1;
        sound('hit');
        addFx(state, 'hit', o.x, o.y - 0.5, 0.8);
        if (o.hp! <= 0) {
          o.broken = true;
          sound('pod_break');
          addFx(state, 'clap', o.x, o.y - 0.4, 1.4);
          state.run.pod = true;
          _checkTraining();
        }
      }
    }
  }

  @override
  void bossDefeated() {
    final pr = state.pr;
    final w = state.w;
    w.boss!.active = false;
    w.boss!.st = 'gone';
    pr.flags['capDaun'] = true;
    pr.flags['lift'] = true;
    if (!pr.caps.contains('daun')) pr.caps.add('daun');
    _spawnAfter('capDaun', 'A09');
    sound('victory');
    persist();
    state.goal = _goalText();
    queueScreen('victory');
    unlockRank(2);
  }

  // ---------- per-frame world logic ----------
  void _updateWorld(double dt) {
    final w = state.w;
    final p = state.player;
    final pr = state.pr;
    for (final o in List<Obj>.from(w.objects)) {
      if (o.ringT > 0) o.ringT -= dt;
      if (o.spin > 0) o.spin = math.max(0, o.spin - dt * 4);
      if (o.shake > 0) o.shake = math.max(0, o.shake - dt * 5);
      if (o.t == 'marker' && !o.done && _hypot(o.x - p.x, o.y - p.y) < 0.7) {
        o.done = true;
        state.run.markers[o.id!] = true;
        sound('pickup');
        if (const ['m1', 'm2', 'm3', 'm4'].every((k) => state.run.markers[k] == true)) _checkTraining();
      }
      if (o.t == 'serbuk' && !o.taken && _hypot(o.x - p.x, o.y - p.y) < 0.7) {
        o.taken = true;
        pr.flags['serbuk_${state.area}_${o.id}'] = true;
        pr.serbuk += 5;
        sound('pickup');
        floater(state, o.x, o.y - 1, '+5 Serbuk', 0xFFFFE08A);
        persist();
      }
      if (o.t == 'sprayer') {
        o.burst = math.max(0, o.burst - dt * 2);
        o.timer -= dt * (state.settings.santai ? 0.75 : 1);
        if (o.timer <= 0) {
          o.timer = 3;
          o.burst = 0.8;
          addFx(state, 'clap', o.x, o.y - 0.3, 1.6);
          sound('spray');
          if (_hypot(p.x - o.x, (p.y - o.y) * 2.3) < 1.5 && p.z < 0.4) {
            if (p.iframes > 0 && p.act == 'dodge') {
              state.run.dodged = true;
              toast('Elakan tepat!');
              _checkTraining();
            } else {
              _damageSpray();
            }
          }
        }
      }
      if (o.t == 'stone' && !pr.flag('plate') && p.moving) {
        final dx = o.x - p.x;
        final dy = o.y - p.y;
        final sdx = dx > 0 ? 1 : (dx < 0 ? -1 : 0);
        final spdx = p.dx > 0 ? 1 : (p.dx < 0 ? -1 : 0);
        if (dy.abs() < 0.5 && dx.abs() < o.r + 0.42 && sdx == spdx && p.dx.abs() > 0.5) {
          o.x = math.max(4, math.min(15, o.x + p.dx * 2.2 * dt));
          if (o.x >= 14.95) {
            o.x = 15;
            pr.flags['plate'] = true;
            sound('solve');
            banner('Inti Lumut muncul');
            final core = w.objects.where((c) => c.t == 'core').firstOrNull;
            if (core != null) core.hidden = false;
            persist();
          }
        }
      }
    }
    _updateEncounter(dt);
    final b = w.boss;
    if (b != null && !b.active && b.st != 'gone' && p.y < b.def.trigger) startBoss(state, this);
  }

  void _damageSpray() {
    final p = state.player;
    if (p.iframes > 0) return;
    p.hp = math.max(1, p.hp - 6);
    p.hurtT = 0.25;
    p.iframes = 0.6;
    floater(state, p.x, p.y - 1.2, '-6', 0xFFFF8A7A);
    sound('hurt');
    toast('Tekan Elak saat semburan meletus');
  }

  void _updateTarget() {
    final t = findInteract(state);
    state.target = t;
    state.targetLabel = t != null ? interactLabel(state, t) : '';
    state.targetOk = t != null ? (t.isDoor ? isDoorUsable(state, t) : true) : false;
  }

  // ---------- bgm ----------
  /// Picks the music for the current moment: title/select → title; boss fight
  /// → boss; locked arena wave → battle; otherwise explore.
  String? _bgmFor() {
    final s = state;
    if (!s.loaded || s.world == null) return 'bgm_title';
    final scr = s.screen;
    if (scr == 'title' || scr == 'select') return 'bgm_title';
    if (scr == 'dead') return null;
    final w = s.w;
    if (w.boss?.active ?? false) return 'bgm_boss';
    final enc = w.encounter;
    if (enc != null && enc.active && enc.lock) return 'bgm_battle';
    return 'bgm_explore';
  }

  void _syncBgm() {
    audio.ducked = const {'pause', 'journal', 'trial', 'kuncup'}.contains(state.screen);
    audio.playBgm(_bgmFor());
  }

  // ---------- loop ----------
  void update(double dt) {
    final s = state;
    s.time += dt;
    if (s.banner != null) s.banner!.t -= dt;
    if (s.toast != null) s.toast!.t -= dt;
    s.fxShake = math.max(0, s.fxShake - dt);
    _syncBgm();
    if (s.fade > 0 && s.trans == null) s.fade = math.max(0, s.fade - dt * 3);
    if (s.world == null || kPausing.contains(s.screen)) {
      notifyListeners();
      return;
    }
    if (s.trans != null) {
      s.trans!.t += dt;
      s.fade = math.min(1, s.trans!.t / 0.25);
      if (s.trans!.t >= 0.3) {
        final tr = s.trans!;
        s.trans = null;
        enterArea(tr.to, tr.door);
        banner(kAreaNames[tr.to]!);
        persist();
      }
      notifyListeners();
      return;
    }
    if (s.hitstop > 0) {
      s.hitstop -= dt;
      notifyListeners();
      return;
    }
    updatePlayer(s, dt, this);
    if (s.player.act == 'dodge' && s.area == 'A02' && !s.run.dodged) {
      s.run.dodged = true;
      _checkTraining();
    }
    updateEnemies(s, dt, this);
    updateBoss(s, dt, this);
    updateShots(s, dt, this);
    updateFx(s, dt);
    _updateWorld(dt);
    _updateTarget();
    if (s.player.dead && s.player.deadT > 1.1 && s.screen != 'dead') openScreen('dead');
    notifyListeners();
  }

  // ---------- UI actions ----------
  void uiAction(String act, [dynamic arg]) {
    sound(switch (act) {
      'newgame' || 'continue' || 'confirmseed' || 'evonow' || 'respawn' || 'checkpoint' => 'confirm',
      'resume' || 'title' || 'totitle' || 'leavetrial' || 'evolater' || 'delete' => 'back',
      _ => 'click',
    });
    switch (act) {
      case 'opentrial':
        _openTrial();
        break;
      case 'trialtab':
        if (state.screen == 'trial') state.screenArg = arg;
        break;
      case 'trialfamily':
        if (state.trial && state.screen == 'trial' && kFamilies.any((f) => f.id == arg)) {
          state.pr.family = arg as String;
          _setForm(state.pr.form);
        }
        break;
      case 'trialarea':
        if (state.trial && state.screen == 'trial' && sprites.areas.containsKey(arg)) {
          _travelTrial(arg as String);
        }
        break;
      case 'leavetrial':
        _leaveTrial();
        break;
      case 'newgame':
        selectChoice = null;
        skillPreviewAt = null;
        state.slot = arg as int;
        openScreen('select', arg);
        break;
      case 'continue':
        continueGame(arg as int);
        break;
      case 'askdelete':
        confirmDeleteSlot = arg as int;
        break;
      case 'delete':
        save.slots[arg as int] = null;
        _writeSave();
        openScreen('title');
        break;
      case 'title':
        openScreen('title');
        break;
      case 'pickseed':
        selectChoice = arg as String;
        skillPreviewAt = null;
        openScreen('select', state.slot);
        break;
      case 'previewskill':
        skillPreviewAt = state.time;
        break;
      case 'confirmseed':
        startNewGame(arg as int, selectChoice ?? 'hutan');
        break;
      case 'resume':
        closeScreen();
        break;
      case 'next':
        if (state.screen == 'dialog') {
          if (state.dialogQueue.isNotEmpty) state.dialogQueue.removeAt(0);
          if (state.dialogQueue.isNotEmpty) {
            openScreen('dialog');
          } else {
            closeScreen();
          }
        } else {
          closeScreen();
        }
        break;
      case 'checkpoint':
      case 'respawn':
        closeScreen();
        _respawn();
        break;
      case 'santai':
        state.settings.santai = !state.settings.santai;
        break;
      case 'mute':
        state.settings.mute = !state.settings.mute;
        audio.muted = state.settings.mute;
        break;
      case 'totitle':
        if (state.trial) {
          _leaveTrial();
          break;
        }
        persist();
        state.screenQueue = [];
        openScreen('title');
        break;
      case 'setform':
        _setForm(arg as int);
        break;
      case 'evonow':
        _setForm(arg as int);
        closeScreen();
        break;
      case 'evolater':
        closeScreen();
        break;
      default:
    }
    notifyListeners();
  }

  void _openTrial() {
    if (!state.loaded || state.trans != null || (state.screen != null && state.screen != 'title')) return;
    if (!state.trial) {
      clearInput?.call();
      final story = state;
      _storyState = story;
      final inWorld = story.screen == null;
      final original = inWorld ? story.profile : null;
      final family = familyById(original?.family);
      _state = GameState(trial: true, settings: story.settings)
        ..loaded = true
        ..profile = Profile(family: family.id, rank: family.forms.length - 1, form: original?.form ?? 0);
      _applyForm();
      _travelTrial(inWorld ? story.area ?? 'A01' : 'A01');
    }
    openScreen('trial', 'characters');
  }

  void _travelTrial(String area) {
    state.player = newPlayer()..hp = state.maxHp.toDouble();
    state.hitstop = 0;
    state.fxShake = 0;
    state.toast = null;
    closeScreen();
    enterArea(area, null);
    banner(kAreaNames[area]!);
    clearInput?.call();
  }

  void _leaveTrial() {
    final story = _storyState;
    if (story == null) return;
    _state = story;
    _storyState = null;
    _loadFormArt();
    clearInput?.call();
  }

  void _setForm(int rank) {
    if (rank < 0 || rank > state.pr.rank) return;
    if (!state.trial && ((state.world?.encounter?.active ?? false) || (state.world?.boss?.active ?? false))) {
      toast('Wujud terkunci di arena');
      return;
    }
    state.pr.form = rank;
    state.player.evolveT = 0.75;
    _loadFormArt();
    sound('evolve');
    addFx(state, 'clap', state.player.x, state.player.y - 0.6, 1.8);
    persist();
  }

  void openPause() {
    if (!kPausing.contains(state.screen) && state.world != null) {
      sound('pause');
      openScreen('pause');
    }
  }

  void openJournal() {
    if (!kPausing.contains(state.screen) && state.world != null && state.trans == null) {
      if (state.trial) {
        openScreen('trial', 'areas');
      } else {
        openScreen('journal');
      }
    }
  }

  void togglePause() {
    if (state.screen == 'pause' || state.screen == 'trial') {
      closeScreen();
    } else {
      openPause();
    }
  }

  void queueAction(String a) => state.input.queued.add(a);

  @override
  void dispose() {
    _disposed = true;
    audio.dispose();
    sprites.dispose();
    super.dispose();
  }
}

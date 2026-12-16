import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sporehollow/game/data/areas.dart';
import 'package:sporehollow/game/data/families.dart';
import 'package:sporehollow/game/sprites.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'each form ships the required action frames in three source views',
    () async {
      final art =
          jsonDecode(await rootBundle.loadString('assets/json/art.json'))
              as Map;
      expect(kFamilies, hasLength(10));
      for (final family in kFamilies) {
        expect(family.forms, hasLength(7));
        for (var rank = 0; rank < family.forms.length; rank++) {
          final id = '${family.key}_E${rank}_ATLAS';
          final file = (art[id] as Map)['frames'];
          final data =
              jsonDecode(
                    await rootBundle.loadString('assets/json/frames/$file'),
                  )
                  as Map;
          final anims = data['anims'] as Map;
          for (final view in ['side', 'front', 'back']) {
            for (final action in kMoves) {
              final key = '${view}_${action.toLowerCase()}';
              final frames = (anims[key] as Map)['frames'] as List;
              expect(frames.length, greaterThan(1), reason: '$id $key');
            }
          }
        }
      }
    },
  );

  test(
    'selection and gameplay load player atlases on demand',
    () async {
      final sprites = Sprites();
      addTearDown(sprites.dispose);
      await sprites.load();
      expect(sprites.areas.keys.toSet(), kAreaNames.keys.toSet());
      for (final area in sprites.areas.values) {
        expect(sprites.ground(area.ground), isNotNull, reason: area.ground);
        for (final surface in area.surfaces) {
          expect(
            sprites.ground(surface.ground),
            isNotNull,
            reason: surface.ground,
          );
        }
        for (final prop in area.props) {
          expect(sprites.has(prop.sheet), isTrue, reason: prop.sheet);
          expect(
            sprites.frame(prop.sheet, prop.frame) ??
                sprites.anim(prop.sheet, prop.frame),
            isNotNull,
            reason: '${prop.sheet}/${prop.frame}',
          );
        }
      }
      for (final boss in ['RANTING', 'NAGA_LUMPUR', 'KUMBANG_ARANG', 'LURUH']) {
        expect(sprites.has('BOSS_$boss'), isTrue, reason: boss);
      }
      for (final enemy in [
        'KUMBANG',
        'SIPUT',
        'KUTU',
        'NGENGAT',
        'BUNGA',
        'GOLEM',
        'BAYANG',
      ]) {
        expect(sprites.has('ENEMY_$enemy'), isTrue, reason: enemy);
      }
      expect(
        sprites.images.keys.where((key) => key.endsWith('_BASE')),
        hasLength(70),
      );
      expect(sprites.has('SALJU_E0_ATLAS'), isFalse);
      await sprites.showForms(active: 'SALJU_E0', preview: 'MADU_E6');
      expect(
        sprites.playerAnim('SALJU', 0, 'WALK', direction: 'back'),
        isNotNull,
      );
      expect(sprites.playerAnim('MADU', 6, 'EVOLVE'), isNotNull);
      await sprites.showForms(active: 'HUTAN_E0');
      expect(sprites.has('SALJU_E0_ATLAS'), isFalse);
      expect(sprites.has('MADU_E6_ATLAS'), isFalse);
      expect(sprites.playerAnim('HUTAN', 0, 'ATTACK')?.key, 'HUTAN_E0_ATTACK');
      expect(sprites.playerAnim('HUTAN', 0, 'HURT')?.key, 'HUTAN_E0_ATLAS');
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

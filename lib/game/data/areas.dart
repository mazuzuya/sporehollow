// Hand-built areas. Units are world tiles, (0,0) top-left, y grows toward
// the viewer. Doors sit on an edge and lead to the door with the same id in
// the target area. `req` names a progress check resolved in world.dart.

const Map<String, String> kAreaNames = {
  'A01': 'Sarang Tunggul', 'A02': 'Padang Embun', 'A03': 'Pintu Akar', 'A04': 'Kolam Cermin',
  'A05': 'Terowongan Lumut', 'A06': 'Kebun Lonceng', 'A07': 'Arena Kumbang', 'A08': 'Rumah Kaca Retak',
  'A09': 'Menara Kanopi', 'A10': 'Sungai Belah', 'A11': 'Gua Gaung', 'A12': 'Sarang Duri',
  'A13': 'Sumur Arus', 'A14': 'Tambang Bara', 'A15': 'Pabrik Gerimis', 'A16': 'Jantung Bara',
  'A17': 'Teras Es Lilin', 'A18': 'Gerbang Tiga Cap', 'A19': 'Benteng Layu', 'A20': 'Rongga Induk',
};

// Connect preview areas in Mode Uji. Story doors keep their authored positions.
// Each endpoint gives its area, wall and position along that wall.
const kTrialConnections = {
  'D03': (('A02', 'top', 0.5), ('A04', 'bottom', 0.5)),
  'D07': (('A07', 'right', 0.5), ('A08', 'left', 0.5)),
  'D10': (('A05', 'right', 0.5), ('A10', 'left', 0.5)),
  'D11': (('A10', 'top', 0.64), ('A11', 'bottom', 0.5)),
  'D12': (('A11', 'top', 0.5), ('A13', 'bottom', 0.5)),
  'D13': (('A13', 'right', 0.5), ('A05', 'right', 0.27)),
  'D14': (('A10', 'right', 0.72), ('A15', 'left', 0.55)),
  'D15': (('A05', 'left', 0.5), ('A12', 'right', 0.66)),
  'D16': (('A12', 'top', 0.45), ('A14', 'bottom', 0.42)),
  'D17': (('A14', 'top', 0.63), ('A16', 'bottom', 0.5)),
  'D18': (('A14', 'left', 0.55), ('A17', 'right', 0.56)),
  'D19': (('A16', 'right', 0.5), ('A05', 'left', 0.27)),
  'D20': (('A05', 'top', 0.33), ('A18', 'bottom', 0.5)),
  'D21': (('A18', 'top', 0.5), ('A19', 'bottom', 0.5)),
  'D22': (('A19', 'top', 0.5), ('A20', 'bottom', 0.5)),
};

// Areas built in this version; doors to any other area read "Segera hadir".
const Map<String, Map<String, dynamic>> kAreas = {
  'A01': {
    'w': 20, 'h': 14, 'ground': 'moss',
    'spawn': [10, 8],
    'doors': [
      {'id': 'D01', 'x': 19.4, 'y': 7, 'side': 'right', 'to': 'A02', 'req': 'none'},
      {'id': 'D09', 'x': 0.6, 'y': 7, 'side': 'left', 'to': 'A09', 'req': 'lift', 'lift': true},
    ],
    'objects': [
      {'t': 'npc', 'id': 'nenek', 'who': 'nenek_tudung', 'x': 14, 'y': 6},
      {'t': 'kuncup', 'x': 4.5, 'y': 5.5},
      {'t': 'lantern', 'x': 10, 'y': 10.5},
      {'t': 'bench', 'x': 7.5, 'y': 3.6},
      {'t': 'chest', 'id': 'P01', 'x': 3, 'y': 10.5},
      {'t': 'chest', 'id': 'P02', 'x': 16.5, 'y': 3.4},
      {'t': 'prop', 'f': 'stump', 'x': 10, 'y': 3.2, 's': 1.6, 'solid': 0.9},
      {'t': 'prop', 'f': 'mushroom_cluster', 'x': 12.4, 'y': 3.6, 's': 0.9},
      {'t': 'prop', 'f': 'flowers', 'x': 6, 'y': 11.6, 's': 0.8},
      {'t': 'prop', 'f': 'leaf_pile', 'x': 15.5, 'y': 11.2, 's': 0.8},
    ],
  },
  'A02': {
    'w': 24, 'h': 16, 'ground': 'moss',
    'spawn': [2, 8],
    'doors': [
      {'id': 'D01', 'x': 0.6, 'y': 8, 'side': 'left', 'to': 'A01', 'req': 'none'},
      {'id': 'D02', 'x': 23.4, 'y': 8, 'side': 'right', 'to': 'A03', 'req': 'training'},
      {'id': 'D03', 'x': 12, 'y': 0.6, 'side': 'top', 'to': 'A04', 'req': 'hooks'},
    ],
    'ledges': [
      {'id': 'L1', 'x': 3, 'y': 11.4, 'w': 6, 'h': 3.2},
    ],
    'objects': [
      {'t': 'marker', 'id': 'm1', 'x': 4.5, 'y': 7.5},
      {'t': 'marker', 'id': 'm2', 'x': 7.5, 'y': 6},
      {'t': 'marker', 'id': 'm3', 'x': 10.5, 'y': 8.5},
      {'t': 'marker', 'id': 'm4', 'x': 13.5, 'y': 7},
      {'t': 'sprayer', 'id': 's1', 'x': 15.5, 'y': 9},
      {'t': 'pod', 'id': 'pod1', 'x': 18, 'y': 10.5},
      {'t': 'totem', 'id': 'totem', 'x': 20.5, 'y': 6.5},
      {'t': 'hook', 'id': 'h1', 'x': 3, 'y': 2.6},
      {'t': 'hook', 'id': 'h2', 'x': 21.5, 'y': 13.4},
      {'t': 'jump', 'id': 'j1', 'x': 6, 'y': 10.6, 'to': [6, 12.4], 'layer': 1},
      {'t': 'jump', 'id': 'j2', 'x': 6, 'y': 13.9, 'to': [6, 15], 'layer': 0, 'onLedge': 'L1'},
      {'t': 'chest', 'id': 'P01', 'x': 19.5, 'y': 5.2},
      {'t': 'chest', 'id': 'P02', 'x': 4.3, 'y': 12.8, 'onLedge': 'L1'},
      {'t': 'socket', 'id': 'sock', 'x': 16.5, 'y': 3.6, 'opens': 'wall1'},
      {'t': 'blocker', 'id': 'wall1', 'x': 18.6, 'y': 2.4, 'w': 2.2},
      {'t': 'serbuk', 'id': 'bonus', 'x': 18.6, 'y': 1.6},
      {'t': 'prop', 'f': 'big_mushroom', 'x': 9, 'y': 3, 's': 1.8, 'solid': 0.5},
      {'t': 'prop', 'f': 'flowers', 'x': 14, 'y': 12.5, 's': 0.8},
      {'t': 'prop', 'f': 'rocks', 'x': 11, 'y': 12, 's': 0.9, 'solid': 0.6},
    ],
  },
  'A03': {
    'w': 18, 'h': 14, 'ground': 'moss',
    'spawn': [2, 9],
    'doors': [
      {'id': 'D02', 'x': 0.6, 'y': 9, 'side': 'left', 'to': 'A02', 'req': 'none'},
      {'id': 'D04', 'x': 9, 'y': 1.4, 'side': 'top', 'to': 'A05', 'req': 'rings', 'big': true},
    ],
    'objects': [
      {'t': 'ring', 'id': 'r0', 'x': 7, 'y': 5.6, 'want': 0},
      {'t': 'ring', 'id': 'r1', 'x': 9, 'y': 5.6, 'want': 1},
      {'t': 'ring', 'id': 'r2', 'x': 11, 'y': 5.6, 'want': 2},
      {'t': 'mural', 'id': 'mural', 'x': 3.5, 'y': 4.2, 'icons': ['ring_leaf', 'ring_drop', 'ring_ember']},
      {'t': 'lever', 'id': 'test', 'kind': 'test', 'x': 13.4, 'y': 5.6},
      {'t': 'lever', 'id': 'reset', 'kind': 'reset', 'x': 15, 'y': 9},
      {'t': 'chest', 'id': 'P01', 'x': 3.5, 'y': 11},
      {'t': 'chest', 'id': 'P02', 'x': 12.5, 'y': 3.3},
      {'t': 'prop', 'f': 'tree_trunk', 'x': 15.5, 'y': 3, 's': 1.8, 'solid': 0.9},
      {'t': 'prop', 'f': 'fern', 'x': 6, 'y': 11.5, 's': 1},
    ],
  },
  'A05': {
    'w': 24, 'h': 18, 'ground': 'stone',
    'spawn': [12, 15.5],
    'doors': [
      {'id': 'D04', 'x': 12, 'y': 17.4, 'side': 'bottom', 'to': 'A03', 'req': 'none'},
      {'id': 'D05', 'x': 19, 'y': 0.6, 'side': 'top', 'to': 'A06', 'req': 'core'},
      {'id': 'D20', 'x': 8, 'y': 0.6, 'side': 'top', 'to': 'A18', 'req': 'caps3', 'big': true},
      {'id': 'D10', 'x': 23.4, 'y': 9, 'side': 'right', 'to': 'A10', 'req': 'core'},
      {'id': 'D15', 'x': 0.6, 'y': 9, 'side': 'left', 'to': 'A12', 'req': 'core'},
    ],
    'objects': [
      {'t': 'stone', 'id': 'stone', 'x': 7, 'y': 7.5},
      {'t': 'plate', 'id': 'plate', 'x': 15, 'y': 7.5},
      {'t': 'core', 'id': 'core', 'x': 12, 'y': 5},
      {'t': 'kuncup', 'x': 4, 'y': 3.5},
      {'t': 'lantern', 'x': 18, 'y': 14},
      {'t': 'chest', 'id': 'P01', 'x': 5.5, 'y': 10},
      {'t': 'chest', 'id': 'P02', 'x': 21.5, 'y': 3.5},
      {'t': 'prop', 'f': 'root_wall', 'x': 3, 'y': 15, 's': 1.4, 'solid': 0.9},
      {'t': 'prop', 'f': 'root_wall', 'x': 21, 'y': 15, 's': 1.4, 'solid': 0.9},
      {'t': 'prop', 'f': 'mushroom_cluster', 'x': 16, 'y': 12, 's': 0.8},
    ],
    'encounter': {
      'id': 'a05', 'waves': [['kumbang', 'kumbang']], 'spawns': [[10, 11], [14, 12]], 'trigger': 15, 'lock': false,
    },
  },
  'A06': {
    'w': 20, 'h': 14, 'ground': 'moss',
    'spawn': [10, 12],
    'doors': [
      {'id': 'D05', 'x': 10, 'y': 13.4, 'side': 'bottom', 'to': 'A05', 'req': 'none'},
      {'id': 'D06', 'x': 10, 'y': 0.6, 'side': 'top', 'to': 'A07', 'req': 'bells'},
    ],
    'objects': [
      {'t': 'bell', 'id': 'leaf', 'x': 5, 'y': 5.5},
      {'t': 'bell', 'id': 'rain', 'x': 8, 'y': 4.3},
      {'t': 'bell', 'id': 'wind', 'x': 12, 'y': 4.3},
      {'t': 'bell', 'id': 'sun', 'x': 15, 'y': 5.5},
      {'t': 'mural', 'id': 'mural', 'x': 10, 'y': 8, 'icons': ['bell_leaf', 'bell_rain', 'bell_wind']},
      {'t': 'bench', 'x': 3.5, 'y': 10, 'heal': true},
      {'t': 'chest', 'id': 'P01', 'x': 5.4, 'y': 10.8},
      {'t': 'chest', 'id': 'P02', 'x': 17.4, 'y': 3.2},
      {'t': 'prop', 'f': 'big_mushroom', 'x': 16.5, 'y': 10.5, 's': 1.7, 'solid': 0.5},
      {'t': 'prop', 'f': 'mushroom_cluster', 'x': 14, 'y': 11.5, 's': 1},
      {'t': 'prop', 'f': 'flowers', 'x': 7, 'y': 11.7, 's': 0.9},
    ],
  },
  'A07': {
    'w': 16, 'h': 13, 'ground': 'stone',
    'spawn': [8, 11.2],
    'doors': [
      {'id': 'D06', 'x': 8, 'y': 12.4, 'side': 'bottom', 'to': 'A06', 'req': 'none'},
      {'id': 'D08', 'x': 8, 'y': 0.6, 'side': 'top', 'to': 'A09', 'req': 'arena7'},
      {'id': 'D07', 'x': 15.4, 'y': 6, 'side': 'right', 'to': 'A08', 'req': 'arena7'},
    ],
    'objects': [
      {'t': 'lantern', 'x': 11.5, 'y': 11.3},
      {'t': 'prop', 'f': 'rocks', 'x': 5, 'y': 5.5, 's': 1.2, 'solid': 0.7},
      {'t': 'prop', 'f': 'rocks', 'x': 11, 'y': 5.5, 's': 1.2, 'solid': 0.7},
      {'t': 'chest', 'id': 'P01', 'x': 5, 'y': 7, 'after': 'arena7'},
      {'t': 'chest', 'id': 'P02', 'x': 13.8, 'y': 3.6, 'after': 'arena7'},
    ],
    'encounter': {
      'id': 'arena7', 'lock': true, 'trigger': 9.5,
      'waves': [['kumbang', 'kumbang', 'kumbang'], ['kumbang', 'kumbang', 'siput']],
      'spawns': [[4, 3], [8, 2.5], [12, 3], [3, 8], [13, 8]],
    },
  },
  'A09': {
    'w': 18, 'h': 17, 'ground': 'stone',
    'spawn': [9, 15],
    'doors': [
      {'id': 'D08', 'x': 9, 'y': 16.4, 'side': 'bottom', 'to': 'A07', 'req': 'none'},
      {'id': 'D09', 'x': 0.6, 'y': 8, 'side': 'left', 'to': 'A01', 'req': 'capDaun', 'lift': true},
    ],
    'objects': [
      {'t': 'kuncup', 'x': 3.5, 'y': 14},
      {'t': 'lantern', 'x': 14.5, 'y': 14.4},
      {'t': 'chest', 'id': 'P01', 'x': 5.5, 'y': 15},
      {'t': 'chest', 'id': 'P02', 'x': 16, 'y': 9.5, 'after': 'capDaun'},
      {'t': 'lever', 'id': 'rootL', 'kind': 'root', 'x': 3, 'y': 6},
      {'t': 'lever', 'id': 'rootR', 'kind': 'root', 'x': 15, 'y': 6},
    ],
    'boss': {'id': 'ranting', 'x': 9, 'y': 5.5, 'trigger': 11.5},
  },
};

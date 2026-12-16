// The mushroom families. Each has seven forms E0–E6; art keys follow
// `${key}_E${rank}_BASE` (portrait) and `${key}_E${rank}_ATLAS` (animation).
import 'dart:ui';

const List<String> kMoves = [
  'IDLE', 'WALK', 'ATTACK', 'DODGE', 'SKILL', 'HURT', 'EVOLVE', 'JUMP', 'FALL',
];

class FormDef {
  final String name;
  final double h;
  final String skill;
  const FormDef(this.name, this.h, this.skill);
}

class Family {
  final String id;
  final String key;
  final String name;
  final String mark;
  final Color color;
  final String style;
  final String skillKind;
  final List<FormDef> forms;
  const Family({
    required this.id,
    required this.key,
    required this.name,
    required this.mark,
    required this.color,
    required this.style,
    required this.skillKind,
    required this.forms,
  });
}

const List<Family> kFamilies = [
  Family(
    id: 'hutan',
    key: 'HUTAN',
    name: 'Jamur Hutan',
    mark: 'Bulan sabit',
    color: Color(0xFF7A9A3A),
    style: 'Ahli pijakan dan jalan pulang',
    skillKind: 'bind',
    forms: [
      FormDef('Spore', 0.85, 'Menyelinap di lubang bibit. Tempur: denyut spora mengikat musuh dekat.'),
      FormDef('Puffcap', 1.35, 'Melayang 3 tile. Tempur: denyut spora lebih luas.'),
      FormDef('Shelfcap', 1.4, 'Tumbuhkan pijakan di tanda kulit pohon. Tempur: ikat 1 detik.'),
      FormDef('Glowcap', 1.5, 'Sinari jejak tersembunyi. Tempur: tandai dan ikat.'),
      FormDef('Windweaver', 1.6, 'Naiki arus angin. Tempur: embusan pendorong.'),
      FormDef('Rootweaver', 1.65, 'Jembatan akar. Tempur: ikat musuh ringan 1,2 detik.'),
      FormDef('Hollowheart', 1.85, 'Jalan pintas antarsimpul akar. Tempur: pulsa radius 2 tile, ikat 1,5 detik.'),
    ],
  ),
  Family(
    id: 'cabe',
    key: 'CABE',
    name: 'Jamur Cabe',
    mark: 'Tetes bara',
    color: Color(0xFFD4472A),
    style: 'Pijar, asap, dan uap',
    skillKind: 'fire',
    forms: [
      FormDef('Bibit Cabe', 0.85, 'Hangatkan titik semai. Tempur: percikan kecil ke depan.'),
      FormDef('Cabe Tunas', 1.2, 'Aktifkan kuncup hangat. Tempur: denyut pendorong.'),
      FormDef('Cabe Pijar', 1.4, 'Nyalakan sakelar bara. Tempur: percikan 18 damage.'),
      FormDef('Cabe Asap', 1.45, 'Asap menunjukkan ventilasi. Tempur: percikan berasap.'),
      FormDef('Cabe Bara', 1.55, 'Lelehkan resin. Tempur: bara mengikis perisai.'),
      FormDef('Cabe Surya', 1.6, 'Hangatkan dua sakelar. Tempur: semburan 22 damage.'),
      FormDef('Cabe Vulkan', 1.8, 'Semburan uap naik lapis. Tempur: kolom uap 28 damage.'),
    ],
  ),
  Family(
    id: 'jeli',
    key: 'JELI',
    name: 'Jamur Jeli',
    mark: 'Gelembung',
    color: Color(0xFF3FB3C4),
    style: 'Jalur air dan pantulan',
    skillKind: 'slide',
    forms: [
      FormDef('Bibit Jeli', 0.8, 'Menekan tubuh lewat kisi. Tempur: luncuran pendek.'),
      FormDef('Jeli Tetes', 1.2, 'Meluncur lewat saluran air. Tempur: luncuran.'),
      FormDef('Jeli Pantul', 1.3, 'Memantul antar bantalan. Tempur: luncuran 16 damage.'),
      FormDef('Jeli Gelembung', 1.35, 'Gelembung penahan. Tempur: luncuran berpelindung.'),
      FormDef('Jeli Alir', 1.4, 'Meluncur 5 tile. Tempur: 18 damage pada target pertama.'),
      FormDef('Jeli Ombak', 1.55, 'Dorong objek di air. Tempur: sapuan ombak 3 tile.'),
      FormDef('Jeli Telaga', 1.7, 'Hubungkan ceruk air. Tempur: gelombang 24 damage, memperlambat.'),
    ],
  ),
  Family(
    id: 'kristal',
    key: 'KRISTAL',
    name: 'Jamur Kristal',
    mark: 'Berlian',
    color: Color(0xFF9A6BD0),
    style: 'Cahaya dan gema',
    skillKind: 'echo',
    forms: [
      FormDef('Bibit Kristal', 0.85, 'Jejak rahasia berkilau. Tempur: gema kecil.'),
      FormDef('Kristal Kilau', 1.2, 'Pelat cahaya. Tempur: gema yang menampakkan musuh.'),
      FormDef('Kristal Prisma', 1.4, 'Pantulkan sinar. Tempur: gema prisma.'),
      FormDef('Kristal Gema', 1.45, 'Tandai dinding rapuh. Tempur: lawan terhuyung.'),
      FormDef('Kristal Laras', 1.5, 'Ulang satu nada. Tempur: hentikan serangan yang bersiap.'),
      FormDef('Kristal Mahkota', 1.6, 'Pelat resonansi. Tempur: pecahkan perisai.'),
      FormDef('Kristal Simfoni', 1.75, 'Gerbang nada. Tempur: pulsa 26 damage radius 2 tile.'),
    ],
  ),
  Family(
    id: 'salju', key: 'SALJU', name: 'Jamur Salju', mark: 'Kepingan es',
    color: Color(0xFF659CBA), style: 'Membekukan air dan membentuk pijakan', skillKind: 'ice',
    forms: [
      FormDef('Bibit Salju', 0.85, 'Tegakkan satu tetes beku di ceruk pendek.'),
      FormDef('Salju Bedak', 1.2, 'Bekukan genangan bertanda selama 6 detik.'),
      FormDef('Salju Putik', 1.35, 'Tahan semburan lantai kecil atau perlambat target selama 2 detik.'),
      FormDef('Salju Cermin', 1.4, 'Pantulkan sinar atau tahan satu proyektil ringan.'),
      FormDef('Salju Runcing', 1.55, 'Bentuk pijakan es sementara atau tembak pecahan es.'),
      FormDef('Salju Tirai', 1.65, 'Perlambat musuh di sekitar selama 3 detik.'),
      FormDef('Salju Abadi', 1.8, 'Bentangkan jalur es atau tembak pecahan es 26 damage.'),
    ],
  ),
  Family(
    id: 'jarum', key: 'JARUM', name: 'Jamur Jarum', mark: 'Jahitan',
    color: Color(0xFFA86F58), style: 'Membuat jalur dengan benang dan pasak', skillKind: 'thread',
    forms: [
      FormDef('Bibit Jarum', 0.85, 'Kaitkan benang pendek pada pengait rendah.'),
      FormDef('Jarum Sulam', 1.2, 'Tarik tuas ringan bertanda dari jarak 2 tile.'),
      FormDef('Jarum Pilin', 1.35, 'Kaitkan diri ke pasak di seberang celah.'),
      FormDef('Jarum Kait', 1.45, 'Tarik musuh ringan atau ambil benda dari ceruk.'),
      FormDef('Jarum Tenun', 1.55, 'Sambung dua pasak agar platform tetap terbuka.'),
      FormDef('Jarum Seling', 1.6, 'Meluncur di tali atau lucuti perisai kecil.'),
      FormDef('Jarum Langit', 1.8, 'Buat zipline permanen atau ikat musuh sekitar.'),
    ],
  ),
  Family(
    id: 'magnet', key: 'MAGNET', name: 'Jamur Magnet', mark: 'Dua titik',
    color: Color(0xFF4A5A7A), style: 'Menggeser benda logam dan mengubah arah rel', skillKind: 'magnet',
    forms: [
      FormDef('Bibit Magnet', 0.85, 'Tarik token besi dari celah pendek.'),
      FormDef('Magnet Tarik', 1.2, 'Tarik blok besi kecil ke slot terdekat.'),
      FormDef('Magnet Tolak', 1.35, 'Dorong benda besi atau musuh berzirah ringan.'),
      FormDef('Magnet Kutub', 1.45, 'Putar kutub soket untuk mengubah arah rel.'),
      FormDef('Magnet Rel', 1.55, 'Bergerak hingga 5 tile di rel magnet.'),
      FormDef('Magnet Pusar', 1.65, 'Tarik pecahan zirah dan lemahkan penjaga berzirah.'),
      FormDef('Magnet Utara', 1.8, 'Pindahkan blok besi besar atau tarik musuh dengan denyut.'),
    ],
  ),
  Family(
    id: 'roti', key: 'ROTI', name: 'Jamur Roti', mark: 'Tepung',
    color: Color(0xFFAC713B), style: 'Mengembang dan menahan tekanan', skillKind: 'bread',
    forms: [
      FormDef('Bibit Roti', 0.85, 'Ciutkan tubuh untuk masuk ke relung sempit.'),
      FormDef('Roti Ulen', 1.2, 'Mengembang untuk menahan satu pelat berat.'),
      FormDef('Roti Kerak', 1.35, 'Tahan satu serangan ringan dari depan.'),
      FormDef('Roti Saku', 1.45, 'Serap satu proyektil dan tembakkan kembali.'),
      FormDef('Roti Mekar', 1.55, 'Mengembang di cetakan untuk naik satu lapis.'),
      FormDef('Roti Perisai', 1.65, 'Tahan 25 damage atau tutup ventilasi kecil.'),
      FormDef('Roti Kubah', 1.8, 'Tutup aliran uap atau proyeksikan kubah pelindung.'),
    ],
  ),
  Family(
    id: 'senja', key: 'SENJA', name: 'Jamur Senja', mark: 'Bintang',
    color: Color(0xFF5B3F7A), style: 'Berpindah dan mengelabui lewat bayangan', skillKind: 'shadow',
    forms: [
      FormDef('Bibit Senja', 0.85, 'Lewati sulur pengindra cahaya lewat pijakan teduh.'),
      FormDef('Senja Redup', 1.2, 'Bersembunyi dari sensor sinar selama 2 detik.'),
      FormDef('Senja Kelip', 1.35, 'Melompat antarbayangan bertanda sejauh 3 tile.'),
      FormDef('Senja Bayang', 1.45, 'Buat bayangan untuk menahan pelat atau mengalihkan musuh.'),
      FormDef('Senja Gerhana', 1.55, 'Lintasi sinar penjaga atau pindah ke belakang lawan.'),
      FormDef('Senja Kembar', 1.65, 'Tahan dua pelat ringan selama 5 detik.'),
      FormDef('Senja Tengah Malam', 1.8, 'Pindah antarbayangan besar atau serang dari bayangan.'),
    ],
  ),
  Family(
    id: 'madu', key: 'MADU', name: 'Jamur Madu', mark: 'Heksagon',
    color: Color(0xFFB97E28), style: 'Membuat pijakan lengket dan umpan serangga', skillKind: 'honey',
    forms: [
      FormDef('Bibit Madu', 0.85, 'Menempel di tepian madu untuk meraih relung rendah.'),
      FormDef('Madu Tetes', 1.2, 'Lapisi pelat agar menahan posisi selama 5 detik.'),
      FormDef('Madu Sisir', 1.35, 'Pancing serangga atau perlambat musuh ringan.'),
      FormDef('Madu Getah', 1.45, 'Panjat dinding bertanda selama 4 detik.'),
      FormDef('Madu Tambal', 1.55, 'Tambal kebocoran atau pulihkan 18 HP sekali per gelombang.'),
      FormDef('Madu Sarang', 1.65, 'Umpan menahan dua serangga ringan selama 3 detik.'),
      FormDef('Madu Mahkota', 1.8, 'Buat pijakan lengket permanen atau perlambat hingga tiga lawan.'),
    ],
  ),
];

Family familyById(String? id) =>
    kFamilies.firstWhere((f) => f.id == id, orElse: () => kFamilies[0]);

int maxHpForRank(int rank) => 100 + rank * 10;

class SkillStats {
  final double damage;
  final double radius;
  final double bind;
  final double stagger;
  final double range;
  final double speed;
  final double distance;
  const SkillStats({
    required this.damage,
    this.radius = 0,
    this.bind = 0,
    this.stagger = 0,
    this.range = 0,
    this.speed = 0,
    this.distance = 0,
  });
}

SkillStats skillStats(Family family, int rank) {
  switch (family.skillKind) {
    case 'bind':
      return SkillStats(damage: 8 + rank * 3.0, radius: 1.5 + rank * 0.1, bind: 1 + rank * 0.08);
    case 'fire':
      return SkillStats(damage: 14 + rank * 2.5, range: 5, speed: 9);
    case 'slide':
      return SkillStats(damage: 14 + rank * 1.7, distance: 3 + rank * 0.35);
    case 'ice':
      return SkillStats(damage: 14 + rank * 2.0, radius: 1.4 + rank * 0.1, bind: 0.8 + rank * 0.15);
    case 'thread':
    case 'honey':
      return SkillStats(damage: 12 + rank * 2.0, radius: 1.6 + rank * 0.08, bind: 0.8 + rank * 0.1);
    case 'magnet':
      return SkillStats(damage: 12 + rank * 2.0, radius: 1.4 + rank * 0.1, stagger: 0.55);
    case 'bread':
      return SkillStats(damage: 10.0 + rank, radius: 1.35 + rank * 0.08);
    case 'shadow':
      return SkillStats(damage: 12 + rank * 3.0, distance: 2.2 + rank * 0.35);
    default:
      return SkillStats(damage: 12 + rank * 2.4, radius: 1.6 + rank * 0.07, stagger: 0.8);
  }
}

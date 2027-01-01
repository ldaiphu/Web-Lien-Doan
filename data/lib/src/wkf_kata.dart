/// The WKF official kata list (Kata Competition Rules 2026, Appendix 1), in its order: the number
/// of a kata is its position + 1, and the number prevails over the name (art. 6.3). Spelling as the
/// list prints it.
library;

const kWkfKata = [
  'Anan', 'Anan Dai', 'Ananko', 'Aoyagi', 'Bassai', 'Bassai Dai', 'Bassai Sho', 'Chatanyara Kusanku', //
  'Chibana No Kushanku', 'Chinte', 'Chinto', 'Enpi', 'Fukyugata Ichi', 'Fukyugata Ni', 'Gankaku', 'Garyu', //
  'Gekisai (Geksai) 1', 'Gekisai (Geksai) 2', 'Gojushiho', 'Gojushiho Dai', 'Gojushiho Sho', 'Hakusho', //
  'Hangetsu', 'Haufa (Haffa)', 'Heian Shodan', 'Heian Nidan', 'Heian Sandan', 'Heian Yondan', 'Heian Godan', //
  'Heiku', 'Ishimine Bassai', 'Itosu Rohai Shodan', 'Itosu Rohai Nidan', 'Itosu Rohai Sandan', 'Jiin', 'Jion', //
  'Jitte', 'Juroku', 'Kanchin', 'Kanku Dai', 'Kanku Sho', 'Kanshu', 'Kishimono No Kushanku', 'Kousoukun', //
  'Kousoukun Dai', 'Kousoukun Sho', 'Kururunfa', 'Kusanku', 'Kyan No Chinto', 'Kyan No Wanshu', 'Matsukaze', //
  'Matsumura Bassai', 'Matsumura Rohai', 'Meikyo', 'Myojo', 'Naifanchin Shodan', 'Naifanchin Nidan', //
  'Naifanchin Sandan', 'Naihanchi', 'Nijushiho', 'Nipaipo', 'Niseishi', 'Ohan', 'Ohan Dai', //
  'Oyadomari No Passai', 'Pachu', 'Paiku', 'Papuren', 'Passai', 'Pinan Shodan', 'Pinan Nidan', 'Pinan Sandan', //
  'Pinan Yondan', 'Pinan Godan', 'Rohai', 'Saifa', 'Sanchin', 'Sansai', 'Sanseiru', 'Sanseru', 'Seichin', //
  'Seienchin (Seiyunchin)', 'Seipai', 'Seiryu', 'Seishan', 'Seisan (Sesan)', 'Shiho Kousoukun', 'Shinpa', //
  'Shinsei', 'Shisochin', 'Sochin', 'Suparinpei', 'Tekki Shodan', 'Tekki Nidan', 'Tekki Sandan', 'Tensho', //
  'Tomari Bassai', 'Unshu', 'Unsu', 'Useishi', 'Wankan', 'Wanshu',
];

/// "099 Unsu": the list number and the name, as kata are reported and shown.
String wkfKataLabel(int index) => '${(index + 1).toString().padLeft(3, '0')} ${kWkfKata[index]}';

/// The list labels ("001 Anan" … "102 Wanshu").
final List<String> kWkfKataLabels = [for (var i = 0; i < kWkfKata.length; i++) wkfKataLabel(i)];

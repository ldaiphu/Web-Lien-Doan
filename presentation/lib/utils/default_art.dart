/// Built-in pictures the site ships (request of 2026-12-22: "tạo thêm 1 số ảnh mặc định nền, ảnh bìa
/// giải đấu và nền thẻ A6"). The first of each list is the one used before, so a missing or unknown
/// key shows what the site always showed. The new ones are drawn by `tool/default_art/`.
class DefaultArt {
  /// Stored key (`tournaments.card_layout` cover / background, `federation_info.gate_bg`).
  final String key;
  final String label;
  final String asset;

  const DefaultArt(this.key, this.label, this.asset);
}

/// Covers of a tournament's card (landscape, 1400 × 640).
const List<DefaultArt> kCoverArt = [
  DefaultArt('kumite', 'Đối kháng', 'assets/images/tournament_cover.jpg'),
  DefaultArt('kata', 'Quyền', 'assets/images/defaults/cover_kata.jpg'),
  DefaultArt('team-kata', 'Quyền đồng đội', 'assets/images/defaults/cover_team_kata.jpg'),
  DefaultArt('podium', 'Bục trao giải', 'assets/images/defaults/cover_podium.jpg'),
];

/// Backgrounds of the A6 cards without a template (portrait, 105 × 148 mm).
const List<DefaultArt> kCardArt = [
  DefaultArt('lake', 'Hồ và rừng thông', 'assets/images/card_bg_a6.png'),
  DefaultArt('red', 'Đỏ – xanh đậm', 'assets/images/defaults/card_red.png'),
  DefaultArt('mountain', 'Núi rừng', 'assets/images/defaults/card_mountain.png'),
  DefaultArt('gold', 'Vàng – xanh đậm', 'assets/images/defaults/card_gold.png'),
];

/// Pictures behind the sign-in panel (blurred there).
const List<DefaultArt> kGateArt = [
  DefaultArt('congress', 'Ảnh đại hội', 'assets/images/gate_bg.jpg'),
  DefaultArt('pines', 'Rừng thông', 'assets/images/defaults/gate_pines.jpg'),
  DefaultArt('dojo', 'Võ đường', 'assets/images/defaults/gate_dojo.jpg'),
  DefaultArt('mat', 'Thảm thi đấu', 'assets/images/defaults/gate_mat.jpg'),
];

/// The picture of [all] stored as [key]; the first when the key is empty or unknown.
DefaultArt pickArt(List<DefaultArt> all, String? key) => all.firstWhere((a) => a.key == key, orElse: () => all.first);

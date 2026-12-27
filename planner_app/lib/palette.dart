/// 카테고리 색 (라이트, 다크). 색각 이상에서도 이웃한 색이 구분되도록
/// 검증된 순서이므로 순서를 바꾸지 말 것.
const categoryColors = [
  (0xFF257DE0, 0xFF338CED), // 파랑
  (0xFFF47230, 0xFFE76624), // 주황
  (0xFF00B894, 0xFF00A888), // 청록
  (0xFFF2A600, 0xFFD28E05), // 노랑
  (0xFFEE7FAC, 0xFFE24D8B), // 분홍
  (0xFF008A17, 0xFF0AAC23), // 초록
  (0xFF6A4CE2, 0xFF9887EF), // 보라
  (0xFFEC4647, 0xFFEB6263), // 빨강
];

/// 1.0.0에서 저장된 카테고리 색 -> 새 팔레트 위치.
const _legacy = {
  0xFF3F6FB5: 0,
  0xFFC27A2C: 1,
  0xFF2F8C94: 2,
  0xFF5F6B76: 3,
  0xFF9B4F7E: 4,
  0xFF3B8F5A: 5,
  0xFF7A5BB0: 6,
  0xFFB5483F: 7,
};

/// 저장된 색 값의 팔레트 위치. 팔레트에 없는 색이면 null.
int? paletteSlot(int stored) {
  final i = categoryColors.indexWhere((c) => c.$1 == stored);
  return i >= 0 ? i : _legacy[stored];
}

/// 아직 쓰지 않은 첫 번째 색. 모두 쓰였으면 처음부터 다시.
int nextCategoryColor(Iterable<int> used) {
  final taken = used.map(paletteSlot).toSet();
  for (var i = 0; i < categoryColors.length; i++) {
    if (!taken.contains(i)) return categoryColors[i].$1;
  }
  return categoryColors[taken.length % categoryColors.length].$1;
}

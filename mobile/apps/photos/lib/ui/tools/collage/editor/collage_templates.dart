import "dart:ui";

final collageTemplates = <int, Map<String, List<Rect>>>{
  2: {
    "2-side": _cols([1, 1]),
    "2-stack": _rows([1, 1]),
    "2-big-left": _grid(3, 1, [(0, 0, 2, 1), (2, 0, 1, 1)]),
    "2-big-right": _grid(3, 1, [(0, 0, 1, 1), (1, 0, 2, 1)]),
    "2-big-top": _grid(1, 3, [(0, 0, 1, 2), (0, 2, 1, 1)]),
    "2-big-bottom": _grid(1, 3, [(0, 0, 1, 1), (0, 1, 1, 2)]),
  },
  3: {
    "3-top": _rows([1, 2]),
    "3-left": _cols([1, 2]),
    "3-stack": _rows([1, 1, 1]),
    "3-big-left": _grid(3, 2, [(0, 0, 2, 2), (2, 0, 1, 1), (2, 1, 1, 1)]),
    "3-strip": _grid(3, 2, [(0, 0, 3, 1), (0, 1, 1, 1), (1, 1, 2, 1)]),
    "3-bottom": _rows([2, 1]),
    "3-right": _cols([2, 1]),
    "3-side": _cols([1, 1, 1]),
  },
  4: {
    "4-grid": _rows([2, 2]),
    "4-middle": _rows([1, 2, 1]),
    "4-big": _grid(3, 3, [
      (0, 0, 2, 2),
      (2, 0, 1, 1),
      (2, 1, 1, 1),
      (0, 2, 3, 1),
    ]),
    "4-top": _rows([1, 3]),
    "4-left": _cols([1, 3]),
    "4-bottom": _rows([3, 1]),
    "4-side": _cols([1, 1, 1, 1]),
    "4-stack": _rows([1, 1, 1, 1]),
  },
  5: {
    "5-two-three": _cols([2, 3]),
    "5-middle": _rows([2, 1, 2]),
    "5-two-over-three": _rows([2, 3]),
    "5-three-over-two": _rows([3, 2]),
    "5-big": _grid(6, 3, [
      (0, 0, 4, 2),
      (4, 0, 2, 1),
      (4, 1, 2, 1),
      (0, 2, 3, 1),
      (3, 2, 3, 1),
    ]),
    "5-three-two": _cols([3, 2]),
    "5-top": _rows([1, 2, 2]),
  },
  6: {
    "6-big": _grid(3, 3, [
      (0, 0, 2, 2),
      (2, 0, 1, 1),
      (2, 1, 1, 1),
      (0, 2, 1, 1),
      (1, 2, 1, 1),
      (2, 2, 1, 1),
    ]),
    "6-two-wide": _rows([2, 2, 2]),
    "6-three-wide": _rows([3, 3]),
    "6-steps": _rows([1, 2, 3]),
    "6-steps-up": _rows([3, 2, 1]),
    "6-columns": _cols([1, 2, 3]),
  },
  7: {
    "7-middle": _rows([2, 3, 2]),
    "7-big": _grid(3, 4, [
      (0, 0, 2, 2),
      (2, 0, 1, 1),
      (2, 1, 1, 1),
      (0, 2, 1, 1),
      (1, 2, 1, 1),
      (2, 2, 1, 1),
      (0, 3, 3, 1),
    ]),
    "7-one-middle": _rows([3, 1, 3]),
    "7-top": _rows([1, 3, 3]),
    "7-three-four": _rows([3, 4]),
    "7-two-two-three": _rows([2, 2, 3]),
  },
  8: {
    "8-middle": _rows([3, 2, 3]),
    "8-big": _grid(4, 3, [
      (0, 0, 2, 2),
      (2, 0, 2, 1),
      (2, 1, 1, 1),
      (3, 1, 1, 1),
      (0, 2, 1, 1),
      (1, 2, 1, 1),
      (2, 2, 1, 1),
      (3, 2, 1, 1),
    ]),
    "8-two-wide": _rows([2, 2, 2, 2]),
    "8-four-wide": _rows([4, 4]),
    "8-two-three-three": _rows([2, 3, 3]),
    "8-three-three-two": _rows([3, 3, 2]),
  },
  9: {
    "9-grid": _rows([3, 3, 3]),
    "9-big": _grid(3, 4, [
      (0, 0, 2, 2),
      (2, 0, 1, 1),
      (2, 1, 1, 1),
      (0, 2, 1, 1),
      (1, 2, 1, 1),
      (2, 2, 1, 1),
      (0, 3, 1, 1),
      (1, 3, 1, 1),
      (2, 3, 1, 1),
    ]),
    "9-steps": _rows([2, 3, 4]),
    "9-one-middle": _rows([4, 1, 4]),
    "9-two-three-two-two": _rows([2, 3, 2, 2]),
    "9-three-two-four": _rows([3, 2, 4]),
  },
};

List<Rect> _rows(List<int> counts) => [
  for (final (row, count) in counts.indexed)
    for (var column = 0; column < count; column++)
      Rect.fromLTWH(
        column / count,
        row / counts.length,
        1 / count,
        1 / counts.length,
      ),
];

List<Rect> _cols(List<int> counts) => [
  for (final rect in _rows(counts))
    Rect.fromLTRB(rect.top, rect.left, rect.bottom, rect.right),
];

List<Rect> _grid(int columns, int rows, List<(int, int, int, int)> tiles) => [
  for (final (left, top, width, height) in tiles)
    Rect.fromLTWH(left / columns, top / rows, width / columns, height / rows),
];

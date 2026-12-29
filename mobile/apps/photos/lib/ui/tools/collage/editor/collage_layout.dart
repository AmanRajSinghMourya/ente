import "dart:math" as math;
import "dart:ui";

import "package:photos/ui/tools/collage/editor/collage_templates.dart";

const int collageMinPhotos = 2;
const int collageMaxPhotos = 9;
const int _maxStripPhotos = 6;
const int _maxChoices = 8;
const double _gap = 0.016;
const double _epsilon = 1e-9;
const double _minSide = 60 / 358;
const double _maxStretch = 3;

enum CollageShape {
  square(1, "1:1"),
  portrait45(4 / 5, "4:5"),
  story(9 / 16, "9:16");

  const CollageShape(this.ratio, this.label);

  final double ratio;
  final String label;
}

class CollageLayout {
  CollageLayout._(this.id, List<Rect> cells, [this._smart])
    : cells = List.unmodifiable(cells);

  static CollageLayout initial(int count, CollageShape shape) =>
      _fixedLayouts(count, shape.ratio).first;

  final String id;
  final List<Rect> cells;
  final ({_Flow flow, List<int> counts})? _smart;

  bool get isStrip => id == "strip:h" || id == "strip:v";
  bool get isSmart => _smart != null;

  double ratio(CollageShape shape) {
    if (!isStrip) return shape.ratio;
    final length = 1 + (cells.length - 1) * (1 - _gap);
    return id == "strip:h" ? length : 1 / length;
  }

  List<Rect> rects(Size size) {
    final gap = size.shortestSide * _gap;
    final width = size.width - gap;
    final height = size.height - gap;
    return [
      for (final cell in cells)
        Rect.fromLTRB(
          gap + cell.left * width,
          gap + cell.top * height,
          cell.right * width,
          cell.bottom * height,
        ),
    ];
  }

  CollageLayout adapted(CollageShape shape, List<double> aspects) {
    final count = aspects.length;
    if (isStrip && count <= _maxStripPhotos) {
      return count == cells.length ? this : _strip(id, count);
    }
    final fixed = _fixedLayouts(count, shape.ratio);
    final smart = _smart;
    if (smart == null) {
      return fixed.any((layout) => layout.id == id) ? this : fixed.first;
    }
    if (count == cells.length) {
      final layout = _fitPhotos(smart.flow, smart.counts, aspects, shape.ratio);
      if (layout != null) return layout;
    }
    return _bestFit(smart.flow, aspects, shape.ratio) ?? fixed.first;
  }

  List<CollageLayout> choices(CollageShape shape, List<double> aspects) {
    final count = aspects.length;
    final fixed = _fixedLayouts(count, shape.ratio);
    final layouts = [fixed.first];
    void addDistinct(CollageLayout layout) {
      if (!layouts.any(layout._resembles)) layouts.add(layout);
    }

    for (final flow in _Flow.values) {
      if (_smart?.flow == flow && count == cells.length) {
        layouts.add(this);
      } else {
        final fit = _bestFit(flow, aspects, shape.ratio);
        if (fit != null) addDistinct(fit);
      }
    }

    final strips = count <= _maxStripPhotos
        ? [_strip("strip:h", count), _strip("strip:v", count)]
        : const <CollageLayout>[];
    for (final layout in fixed.skip(1)) {
      if (layouts.length + strips.length >= _maxChoices) break;
      addDistinct(layout);
    }
    if (!layouts.any((l) => l.id == id) && fixed.any((l) => l.id == id)) {
      layouts.add(this);
    }
    return [
      for (final layout in [...layouts, ...strips])
        layout.id == id && count == cells.length ? this : layout,
    ];
  }

  static CollageLayout _strip(String id, int count) => CollageLayout._(id, [
    for (var i = 0; i < count; i++)
      if (id == "strip:h")
        Rect.fromLTRB(i / count, 0, (i + 1) / count, 1)
      else
        Rect.fromLTRB(0, i / count, 1, (i + 1) / count),
  ]);

  bool _resembles(CollageLayout other) {
    final unmatched = [...other.cells];
    for (final cell in cells) {
      double distance(Rect rect) => math.max(
        math.max((cell.left - rect.left).abs(), (cell.top - rect.top).abs()),
        math.max(
          (cell.right - rect.right).abs(),
          (cell.bottom - rect.bottom).abs(),
        ),
      );
      final closest = unmatched.reduce(
        (a, b) => distance(a) <= distance(b) ? a : b,
      );
      if (distance(closest) > 0.14) return false;
      unmatched.remove(closest);
    }
    return true;
  }
}

List<CollageLayout> _fixedLayouts(int count, double ratio) {
  final templates = collageTemplates[count]!;
  final scores = <({CollageLayout layout, double excess, double balance})>[];
  for (final MapEntry(:key, :value) in templates.entries) {
    var excess = 0.0;
    var balance = 0.0;
    for (final cell in value) {
      final stretch = _stretch(cell.width * ratio / cell.height);
      final side = math.min(cell.width, cell.height / ratio);
      excess = math.max(
        excess,
        math.max(stretch / _maxStretch, _minSide / side),
      );
      balance += stretch * _stretch(cell.width * cell.height * count);
    }
    scores.add((
      layout: CollageLayout._(key, value),
      excess: excess,
      balance: balance / count,
    ));
  }
  final ranked = [for (var i = 0; i < scores.length; i++) i]
    ..sort((a, b) {
      final fit = scores[a].excess.compareTo(scores[b].excess);
      return fit == 0 ? a.compareTo(b) : fit;
    });
  final fits = [
    for (final (index, score) in scores.indexed)
      if (score.excess <= 1 + _epsilon || ranked.take(2).contains(index)) score,
  ];
  final best = fits.reduce((a, b) => b.balance < a.balance - _epsilon ? b : a);
  return [
    best.layout,
    for (final fit in fits)
      if (fit.layout != best.layout) fit.layout,
  ];
}

double _stretch(double ratio) => math.max(ratio, 1 / ratio);

enum _Flow { cols, rows }

CollageLayout? _bestFit(_Flow flow, List<double> aspects, double ratio) {
  final count = aspects.length;
  final maxRuns = flow == _Flow.cols ? math.min(count, 4) : count;
  final candidates = <({CollageLayout layout, double visible})>[];
  for (var runs = 1; runs <= maxRuns; runs++) {
    for (final counts in _partitions(count, runs)) {
      final layout = _fitPhotos(flow, counts, aspects, ratio);
      if (layout == null) continue;
      final visible = [
        for (final (i, cell) in layout.cells.indexed)
          _visibleFraction(cell.width / cell.height * ratio, aspects[i]),
      ];
      if (visible.reduce(math.min) < 0.5) continue;
      final areas = [for (final cell in layout.cells) cell.width * cell.height];
      if (areas.reduce(math.max) > 6 * areas.reduce(math.min) + _epsilon) {
        continue;
      }
      candidates.add((layout: layout, visible: _sum(visible) / count));
    }
  }
  if (candidates.isEmpty) return null;
  final best = candidates.map((c) => c.visible).reduce(math.max);
  return candidates.firstWhere((c) => c.visible >= best - _epsilon).layout;
}

double _visibleFraction(double cell, double photo) =>
    math.min(cell / photo, photo / cell);

Iterable<List<int>> _partitions(int count, int runs) sync* {
  if (runs == 1) {
    yield [count];
    return;
  }
  for (var first = 1; first <= count - runs + 1; first++) {
    for (final rest in _partitions(count - first, runs - 1)) {
      yield [first, ...rest];
    }
  }
}

CollageLayout? _fitPhotos(
  _Flow flow,
  List<int> counts,
  List<double> aspects,
  double ratio,
) {
  if (aspects.any((a) => a <= 0 || !a.isFinite)) return null;
  final columns = flow == _Flow.cols;
  final lines = <List<double>>[];
  final widths = <double>[];
  var start = 0;
  for (final count in counts) {
    final weights = [
      for (final aspect in aspects.getRange(start, start + count))
        columns ? 1 / aspect : aspect,
    ];
    lines.add(_cuts(weights));
    widths.add(columns ? 1 : 1 / _sum(weights));
    start += count;
  }
  final edges = _cuts(widths);
  _alignCuts(lines);
  final cells = <Rect>[];
  for (final (i, line) in lines.indexed) {
    for (var j = 1; j < line.length; j++) {
      final cell = columns
          ? Rect.fromLTRB(edges[i], line[j - 1], edges[i + 1], line[j])
          : Rect.fromLTRB(line[j - 1], edges[i], line[j], edges[i + 1]);
      final stretch = _stretch(cell.width / cell.height * ratio);
      final side = math.min(cell.width, cell.height / ratio);
      if (!cell.isFinite ||
          stretch > _maxStretch + _epsilon ||
          side < _minSide - _epsilon) {
        return null;
      }
      cells.add(cell);
    }
  }
  return CollageLayout._("${flow.name}:${counts.join(",")}", cells, (
    flow: flow,
    counts: counts,
  ));
}

double _sum(List<double> values) => values.fold(0, (sum, value) => sum + value);

List<double> _cuts(List<double> weights) {
  final total = _sum(weights);
  final cuts = <double>[0];
  var sum = 0.0;
  for (final weight in weights.take(weights.length - 1)) {
    sum += weight;
    cuts.add(sum / total);
  }
  return cuts..add(1);
}

typedef _Cut = ({int line, int index, double position});

void _alignCuts(List<List<double>> lines) {
  final cuts =
      <_Cut>[
        for (final (i, line) in lines.indexed)
          for (var j = 1; j < line.length - 1; j++)
            (line: i, index: j, position: line[j]),
      ]..sort((a, b) {
        final order = a.position.compareTo(b.position);
        if (order != 0) return order;
        return a.line == b.line ? a.index - b.index : a.line - b.line;
      });
  final group = <_Cut>[];
  void align() {
    if (group.length > 1) {
      final base = group.first.position;
      final total = group.fold(0.0, (sum, c) => sum + (c.position - base));
      for (final cut in group) {
        lines[cut.line][cut.index] = base + total / group.length;
      }
    }
    group.clear();
  }

  for (final cut in cuts) {
    if (group.isNotEmpty &&
        (cut.position - group.last.position >= 0.05 ||
            group.any((c) => c.line == cut.line))) {
      align();
    }
    group.add(cut);
  }
  align();
}

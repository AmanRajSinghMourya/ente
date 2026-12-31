mod frame;
mod style;
mod style_templates;
mod templates;

pub use frame::{Frame, FrameGeometry, FramedCell};
pub use style::{Grain, Magnet, Mat, Style, StyleGeometry, StyledCell};

const MAX_STRIP_PHOTOS: usize = 6;
const MAX_CHOICES: usize = 8;
const FIXED_LAYOUT_FALLBACKS: usize = 2;
const MAX_SMART_COLUMNS: usize = 4;
const MIN_VISIBLE_FRACTION: f64 = 0.5;
const MAX_CELL_AREA_RATIO: f64 = 6.0;
const SIMILAR_LAYOUT_EDGE_TOLERANCE: f64 = 0.14;
const CUT_ALIGNMENT_THRESHOLD: f64 = 0.05;
const EPSILON: f64 = 1e-9;
const MIN_CELL_SIDE_FRACTION: f64 = 60.0 / 358.0;
const MAX_STRETCH: f64 = 3.0;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Cell {
    pub left: f64,
    pub top: f64,
    pub right: f64,
    pub bottom: f64,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Layout {
    pub id: String,
    pub kind: LayoutKind,
    pub cells: Vec<Cell>,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum LayoutKind {
    Fixed,
    Smart,
    HorizontalStrip,
    VerticalStrip,
}

pub fn resolve(aspects: &[f64], ratio: f64, selected: Option<&str>) -> Option<Layout> {
    let count = aspects.len();
    let mut fixed = fixed_layouts(count, ratio);
    if fixed.is_empty() {
        return None;
    }
    if let Some(id) = selected {
        if count <= MAX_STRIP_PHOTOS && matches!(id, "strip:h" | "strip:v") {
            return Some(strip(id, count));
        }
        if let Some(index) = fixed.iter().position(|layout| layout.id == id) {
            return Some(fixed.swap_remove(index));
        }
        if let Some(flow) = Flow::of(id)
            && let Some(layout) = flow
                .refit(id, aspects, ratio)
                .or_else(|| flow.best(aspects, ratio))
        {
            return Some(layout);
        }
    }
    fixed.into_iter().next()
}

pub fn choices(aspects: &[f64], ratio: f64, selected: &Layout) -> Vec<Layout> {
    let count = aspects.len();
    let mut fixed = fixed_layouts(count, ratio).into_iter();
    let Some(first) = fixed.next() else {
        return Vec::new();
    };
    let mut layouts = vec![first];
    let selected_flow = Flow::of(&selected.id);
    for flow in [Flow::Columns, Flow::Rows] {
        if selected_flow == Some(flow) && selected.cells.len() == count {
            layouts.push(selected.clone());
        } else if let Some(layout) = flow.best(aspects, ratio)
            && !layouts.iter().any(|other| layout.resembles(other))
        {
            layouts.push(layout);
        }
    }
    let strips = count <= MAX_STRIP_PHOTOS;
    let limit = if strips { MAX_CHOICES - 2 } else { MAX_CHOICES };
    let mut pinned = None;
    for layout in fixed {
        if layouts.len() < limit && !layouts.iter().any(|other| layout.resembles(other)) {
            layouts.push(layout);
        } else if layout.id == selected.id {
            pinned = Some(layout);
        }
    }
    layouts.extend(pinned);
    if strips {
        layouts.push(strip("strip:h", count));
        layouts.push(strip("strip:v", count));
    }
    layouts
}

impl Layout {
    fn fixed(id: &str, cells: Vec<Cell>) -> Self {
        Self {
            id: id.into(),
            kind: LayoutKind::Fixed,
            cells,
        }
    }

    fn resembles(&self, other: &Self) -> bool {
        let mut remaining = other.cells.clone();
        for cell in &self.cells {
            let Some((index, distance)) = remaining
                .iter()
                .enumerate()
                .map(|(i, other)| (i, cell.distance(other)))
                .min_by(|a, b| a.1.total_cmp(&b.1))
            else {
                return false;
            };
            if distance > SIMILAR_LAYOUT_EDGE_TOLERANCE {
                return false;
            }
            remaining.remove(index);
        }
        true
    }
}

impl Cell {
    fn from_size(left: f64, top: f64, width: f64, height: f64) -> Self {
        Self {
            left,
            top,
            right: left + width,
            bottom: top + height,
        }
    }

    fn transpose(self) -> Self {
        Self {
            left: self.top,
            top: self.left,
            right: self.bottom,
            bottom: self.right,
        }
    }

    fn width(self) -> f64 {
        self.right - self.left
    }

    fn height(self) -> f64 {
        self.bottom - self.top
    }

    fn area(self) -> f64 {
        self.width() * self.height()
    }

    fn aspect(self, ratio: f64) -> f64 {
        self.width() * ratio / self.height()
    }

    fn distance(&self, other: &Self) -> f64 {
        (self.left - other.left)
            .abs()
            .max((self.top - other.top).abs())
            .max((self.right - other.right).abs())
            .max((self.bottom - other.bottom).abs())
    }
}

fn strip(id: &str, count: usize) -> Layout {
    let cells = (0..count)
        .map(|i| {
            let cell = Cell {
                left: i as f64 / count as f64,
                top: 0.0,
                right: (i + 1) as f64 / count as f64,
                bottom: 1.0,
            };
            if id == "strip:h" {
                cell
            } else {
                cell.transpose()
            }
        })
        .collect();
    Layout {
        id: id.into(),
        kind: if id == "strip:h" {
            LayoutKind::HorizontalStrip
        } else {
            LayoutKind::VerticalStrip
        },
        cells,
    }
}

fn stretch(ratio: f64) -> f64 {
    ratio.max(1.0 / ratio)
}

fn fixed_layouts(count: usize, ratio: f64) -> Vec<Layout> {
    if !ratio.is_finite() || ratio <= 0.0 {
        return Vec::new();
    }
    let mut scored = Vec::new();
    for layout in templates::templates(count) {
        let mut excess = 0.0_f64;
        let mut balance = 0.0;
        for cell in &layout.cells {
            let shape = stretch(cell.aspect(ratio));
            let side = cell.width().min(cell.height() / ratio);
            excess = excess
                .max(shape / MAX_STRETCH)
                .max(MIN_CELL_SIDE_FRACTION / side);
            balance += shape * stretch(cell.area() * count as f64);
        }
        scored.push((layout, excess, balance / count as f64));
    }
    let mut ranked: Vec<_> = (0..scored.len()).collect();
    ranked.sort_by(|&a, &b| scored[a].1.total_cmp(&scored[b].1));
    ranked.truncate(FIXED_LAYOUT_FALLBACKS);
    let mut fits = Vec::new();
    let mut best = 0;
    let mut best_score = f64::INFINITY;
    for (i, (layout, excess, balance)) in scored.into_iter().enumerate() {
        if excess > 1.0 + EPSILON && !ranked.contains(&i) {
            continue;
        }
        if balance < best_score - EPSILON {
            best_score = balance;
            best = fits.len();
        }
        fits.push(layout);
    }
    if best > 0 {
        fits[..=best].rotate_right(1);
    }
    fits
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum Flow {
    Columns,
    Rows,
}

impl Flow {
    fn of(id: &str) -> Option<Self> {
        [Self::Columns, Self::Rows]
            .into_iter()
            .find(|flow| id.starts_with(flow.prefix()))
    }

    fn prefix(self) -> &'static str {
        match self {
            Self::Columns => "cols:",
            Self::Rows => "rows:",
        }
    }

    fn refit(self, id: &str, aspects: &[f64], ratio: f64) -> Option<Layout> {
        let key = id.strip_prefix(self.prefix())?;
        if key.len() > 2 * aspects.len() - 1 {
            return None;
        }
        let counts = key
            .split(',')
            .map(|n| {
                n.parse::<usize>()
                    .ok()
                    .filter(|n| (1..=aspects.len()).contains(n))
            })
            .collect::<Option<Vec<_>>>()?;
        if counts.iter().sum::<usize>() != aspects.len() {
            return None;
        }
        self.fit(&counts, aspects, ratio)
    }

    fn best(self, aspects: &[f64], ratio: f64) -> Option<Layout> {
        let count = aspects.len();
        let runs = if self == Self::Columns {
            count.min(MAX_SMART_COLUMNS)
        } else {
            count
        };
        let mut best = 0.0_f64;
        let mut candidates = Vec::new();
        for n in 1..=runs {
            partitions(count, n, &mut Vec::new(), &mut |counts| {
                let Some(layout) = self.fit(counts, aspects, ratio) else {
                    return;
                };
                let mut visible = 0.0;
                let mut smallest = f64::INFINITY;
                let mut largest = 0.0_f64;
                for (cell, &aspect) in layout.cells.iter().zip(aspects) {
                    let cell_aspect = cell.width() / cell.height() * ratio;
                    let fraction = (cell_aspect / aspect).min(aspect / cell_aspect);
                    if fraction < MIN_VISIBLE_FRACTION {
                        return;
                    }
                    visible += fraction;
                    smallest = smallest.min(cell.area());
                    largest = largest.max(cell.area());
                }
                if largest > MAX_CELL_AREA_RATIO * smallest + EPSILON {
                    return;
                }
                let score = visible / count as f64;
                best = best.max(score);
                candidates.push((score, layout));
            });
        }
        candidates
            .into_iter()
            .find(|(score, _)| *score >= best - EPSILON)
            .map(|(_, layout)| layout)
    }

    fn fit(self, counts: &[usize], aspects: &[f64], ratio: f64) -> Option<Layout> {
        if aspects.iter().any(|a| !a.is_finite() || *a <= 0.0) {
            return None;
        }
        let columns = self == Self::Columns;
        let mut lines = Vec::new();
        let mut widths = Vec::new();
        let mut start = 0;
        for &count in counts {
            let weights: Vec<_> = aspects[start..start + count]
                .iter()
                .map(|&aspect| if columns { 1.0 / aspect } else { aspect })
                .collect();
            lines.push(cuts(&weights));
            widths.push(if columns {
                1.0
            } else {
                1.0 / weights.iter().sum::<f64>()
            });
            start += count;
        }
        let edges = cuts(&widths);
        align_cuts(&mut lines);
        let mut cells = Vec::with_capacity(aspects.len());
        for (i, line) in lines.iter().enumerate() {
            for span in line.windows(2) {
                let cell = Cell {
                    left: edges[i],
                    top: span[0],
                    right: edges[i + 1],
                    bottom: span[1],
                };
                let cell = if columns { cell } else { cell.transpose() };
                let shape = stretch(cell.width() / cell.height() * ratio);
                let side = cell.width().min(cell.height() / ratio);
                if !shape.is_finite()
                    || shape > MAX_STRETCH + EPSILON
                    || side < MIN_CELL_SIDE_FRACTION - EPSILON
                {
                    return None;
                }
                cells.push(cell);
            }
        }
        let key = counts
            .iter()
            .map(usize::to_string)
            .collect::<Vec<_>>()
            .join(",");
        Some(Layout {
            id: format!("{}{key}", self.prefix()),
            kind: LayoutKind::Smart,
            cells,
        })
    }
}

fn partitions(
    count: usize,
    runs: usize,
    counts: &mut Vec<usize>,
    visit: &mut impl FnMut(&[usize]),
) {
    if runs == 1 {
        counts.push(count);
        visit(counts);
        counts.pop();
        return;
    }
    for first in 1..=count - runs + 1 {
        counts.push(first);
        partitions(count - first, runs - 1, counts, visit);
        counts.pop();
    }
}

fn cuts(weights: &[f64]) -> Vec<f64> {
    let total = weights.iter().sum::<f64>();
    let mut result = vec![0.0];
    let mut sum = 0.0;
    for weight in &weights[..weights.len() - 1] {
        sum += weight;
        result.push(sum / total);
    }
    result.push(1.0);
    result
}

fn align_cuts(lines: &mut [Vec<f64>]) {
    let mut all = Vec::new();
    for (line, points) in lines.iter().enumerate() {
        for (i, &point) in points.iter().enumerate().take(points.len() - 1).skip(1) {
            all.push((point, line, i));
        }
    }
    all.sort_by(|a, b| a.0.total_cmp(&b.0));
    let mut remaining = all.as_slice();
    while let Some(&(base, _, _)) = remaining.first() {
        let mut n = 1;
        while n < remaining.len() {
            let (position, line, _) = remaining[n];
            if position - remaining[n - 1].0 >= CUT_ALIGNMENT_THRESHOLD
                || remaining[..n].iter().any(|c| c.1 == line)
            {
                break;
            }
            n += 1;
        }
        let (group, rest) = remaining.split_at(n);
        let mean = base + group.iter().map(|c| c.0 - base).sum::<f64>() / n as f64;
        for &(_, line, i) in group {
            lines[line][i] = mean;
        }
        remaining = rest;
    }
}

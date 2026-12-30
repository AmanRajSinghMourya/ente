use super::{Cell, Frame, style_templates};

const DESIGN_WIDTH: f64 = 1080.0;
const SQUARE_HEIGHT_RATIO: f64 = 1.1;
const TALL_HEIGHT_RATIO: f64 = 1.5;
const FLIP_HORIZONTAL: u8 = 1;
const FLIP_VERTICAL: u8 = 2;
const FLIP_BOTH: u8 = FLIP_HORIZONTAL | FLIP_VERTICAL;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Style {
    Torn,
    Stamps,
    Magnets,
    Grain,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Mat {
    None,
    Wide,
    Tall,
    Square,
    Round,
    Stamp,
}

#[derive(Default)]
pub struct StyleGeometry {
    pub cells: Vec<StyledCell>,
    pub magnets: Vec<Magnet>,
    pub grain: Option<Grain>,
    pub postmark: Option<Cell>,
}

pub struct StyledCell {
    pub bounds: Cell,
    pub angle: f64,
    pub radius: f64,
    pub mat: Mat,
    pub pad: f64,
}

pub struct Magnet {
    pub bounds: Cell,
    pub color: u32,
    pub dome: u8,
}

pub struct Grain {
    pub bars: Cell,
    pub upper: Cell,
    pub lower: Cell,
    pub ball: Cell,
    pub slice: Cell,
}

const TORN_FRAME: Frame = Frame {
    outer: 38,
    inner: 0,
    corners: 0,
};

impl Style {
    pub fn geometry(
        self,
        count: usize,
        width: f64,
        height: f64,
        flip: u8,
        frame: Frame,
    ) -> StyleGeometry {
        if !(2..=9).contains(&count)
            || !width.is_finite()
            || !height.is_finite()
            || width <= 0.0
            || height <= 0.0
        {
            return StyleGeometry::default();
        }
        let mut geometry = match self {
            Self::Torn => torn(count, width, height, frame),
            Self::Stamps => stamps(count, width, height),
            Self::Magnets => magnets(count, width, height),
            Self::Grain => return grain(count, width, height, flip),
        };
        if self == Self::Torn && count == 2 {
            return geometry;
        }
        let reverse_tilt = matches!(flip & FLIP_BOTH, FLIP_HORIZONTAL | FLIP_VERTICAL);
        for cell in &mut geometry.cells {
            cell.bounds.reflect(width, height, flip);
            if reverse_tilt {
                cell.angle = -cell.angle;
            }
        }
        for magnet in &mut geometry.magnets {
            magnet.bounds.reflect(width, height, flip);
        }
        if let Some(postmark) = &mut geometry.postmark {
            postmark.reflect(width, height, flip);
        }
        geometry
    }

    pub fn flips(self, count: usize, ratio: f64) -> Vec<u8> {
        if !(2..=9).contains(&count) || !ratio.is_finite() || ratio <= 0.0 {
            Vec::new()
        } else if self == Self::Torn && count == 2 {
            vec![0]
        } else {
            vec![0, FLIP_HORIZONTAL, FLIP_VERTICAL, FLIP_BOTH]
        }
    }

    pub fn photo_order(self, aspects: &[f64], ratio: f64) -> Vec<u8> {
        const MISMATCH_EXPONENT: f64 = 1.5;
        const MIN_SWAP_IMPROVEMENT: f64 = 1e-6;

        let scene = self.geometry(aspects.len(), 1.0, 1.0 / ratio, 0, TORN_FRAME);
        let mut order: Vec<_> = (0..scene.cells.len() as u8).collect();
        let cost = |photo: u8, slot: usize| {
            let shape = scene.cells[slot].bounds.aspect(1.0);
            (aspects[usize::from(photo)] / shape)
                .ln()
                .abs()
                .powf(MISMATCH_EXPONENT)
        };
        let first = usize::from(self == Self::Torn);
        loop {
            let mut changed = false;
            for a in first..order.len() {
                for b in a + 1..order.len() {
                    let swapped = cost(order[a], b) + cost(order[b], a);
                    let current = cost(order[a], a) + cost(order[b], b);
                    if swapped < current - MIN_SWAP_IMPROVEMENT {
                        order.swap(a, b);
                        changed = true;
                    }
                }
            }
            if !changed {
                return order;
            }
        }
    }
}

impl Cell {
    fn reflect(&mut self, width: f64, height: f64, flip: u8) {
        if flip & FLIP_HORIZONTAL != 0 {
            (self.left, self.right) = (width - self.right, width - self.left);
        }
        if flip & FLIP_VERTICAL != 0 {
            (self.top, self.bottom) = (height - self.bottom, height - self.top);
        }
    }
}

impl StyledCell {
    fn new(bounds: Cell) -> Self {
        Self {
            bounds,
            angle: 0.0,
            radius: 0.0,
            mat: Mat::None,
            pad: 0.0,
        }
    }
}

fn stamps(count: usize, width: f64, height: f64) -> StyleGeometry {
    const TALL_SHEET_HEIGHT_RATIO: f64 = 1.3;
    const COLUMNS: f64 = 36.0;
    const GRID_STEP: f64 = 27.4;
    const TILT_SCALE: f64 = 475.0;
    const MAX_TILT_DEGREES: f64 = 1.1;

    let u = width / DESIGN_WIDTH;
    let page = if height < width * SQUARE_HEIGHT_RATIO {
        0
    } else if height < width * TALL_SHEET_HEIGHT_RATIO {
        1
    } else {
        2
    };
    let ((mark_x, mark_y), stamps) = style_templates::STAMPS[count - 2][page];
    let rows = [36.0, 46.0, 67.0][page];
    let dx = GRID_STEP * u;
    let dy = ((height - 84.0 * u) / rows).clamp(0.0, dx);
    let left = (width - COLUMNS * dx) / 2.0;
    let top = (height - rows * dy) / 2.0;
    let inset = 26.0 * u;
    let inset_x = inset + dx / 2.0;
    let inset_y = inset + dy / 2.0;
    let cells = stamps
        .iter()
        .map(|&(column, row, across, high, lean)| {
            let bounds = Cell::from_size(
                left + f64::from(column) * dx + inset_x,
                top + f64::from(row) * dy + inset_y,
                (f64::from(across) * dx - 2.0 * inset_x).max(0.0),
                (f64::from(high) * dy - 2.0 * inset_y).max(0.0),
            );
            let long_side = f64::from(across.max(high)) * GRID_STEP;
            let tilt = (TILT_SCALE / long_side).min(MAX_TILT_DEGREES);
            StyledCell {
                bounds,
                angle: f64::from(lean) * tilt,
                mat: Mat::Stamp,
                pad: 25.0 * u,
                radius: 0.0,
            }
        })
        .collect();
    let ring = 66.0 * u;
    let postmark = Cell::from_size(
        left + mark_x * dx - ring,
        top + mark_y * dy - ring,
        ring * 2.0,
        ring * 2.0,
    );
    StyleGeometry {
        cells,
        postmark: Some(postmark),
        ..Default::default()
    }
}

fn grain(count: usize, width: f64, height: f64, flip: u8) -> StyleGeometry {
    let u = width / 100.0;
    let gap = 1.3 * u;
    let bar_height = 18.2 * u;
    let fits_three_columns = height <= width * TALL_HEIGHT_RATIO;
    let columns: &[(usize, f64)] = match count {
        7 if fits_three_columns => &[(2, 27.0), (2, 26.0), (3, 27.0)],
        8 if fits_three_columns => &[(2, 27.0), (3, 26.0), (3, 27.0)],
        9 if fits_three_columns => &[(4, 27.0), (3, 26.0), (2, 27.0)],
        _ => &[(count.div_ceil(2), 41.0), (count / 2, 41.0)],
    };
    let total = columns.iter().map(|(_, w)| w).sum::<f64>() * u + (columns.len() - 1) as f64 * gap;
    let mut x = (width - total) / 2.0;
    let mut scene = StyleGeometry::default();
    for (col, &(n, w)) in columns.iter().enumerate() {
        let first = col == 0;
        let last = col == columns.len() - 1;
        let mut y = height * 0.1 + if first { 5.0 * u } else { 0.0 };
        let end = height * 0.9
            - if last {
                bar_height + gap + 4.0 * u
            } else if first {
                0.0
            } else {
                3.0 * u
            };
        let weights = if first {
            [1.08, 0.94, 1.0]
        } else {
            [0.92, 1.05, 0.95]
        };
        let total: f64 = weights.iter().cycle().take(n).sum();
        let space = end - y - gap * (n - 1) as f64;
        let column_width = w * u;
        for i in 0..n {
            let width_fraction = if first {
                [1.0, 0.87, 0.95, 0.85, 1.0][i]
            } else if last {
                [0.76, 1.0, 0.86, 0.95][i]
            } else {
                1.0
            };
            let w = column_width * width_fraction;
            let h = space * weights[i % weights.len()] / total;
            let left = if first { x + column_width - w } else { x };
            let mut bounds = Cell::from_size(left, y, w, h);
            bounds.reflect(width, height, flip);
            scene.cells.push(StyledCell::new(bounds));
            y += h + gap;
        }
        if last {
            let mut bars = Cell::from_size(x, end + gap, column_width * 0.86, bar_height);
            bars.reflect(width, height, flip);
            let first_column = columns[0].0;
            let (upper, lower) = match flip & FLIP_BOTH {
                0 | FLIP_HORIZONTAL => (count - n, first_column - 1),
                FLIP_BOTH if columns.len() == 3 => (count - 1, first_column),
                _ => (count - 1, 0),
            };
            scene.grain = Some(Grain::new(
                bars,
                scene.cells[upper].bounds,
                scene.cells[lower].bounds,
                u,
            ));
        }
        x += column_width + gap;
    }
    scene
}

impl Grain {
    fn new(bars: Cell, upper: Cell, lower: Cell, u: f64) -> Self {
        let ball_x = if bars.left > 40.0 * u {
            upper.right + 7.0 * u
        } else {
            upper.left - 7.0 * u
        };
        let ball_y = upper.top + (upper.height() * 0.5).min(17.0 * u);
        let slice_x = if lower.left < 50.0 * u {
            lower.left + 1.5 * u
        } else {
            lower.right - 1.5 * u
        };
        let sticker = |x: f64, y: f64, width: f64, aspect: f64| {
            let w = width * u;
            let h = w / aspect;
            Cell::from_size(x - w * 0.5, y - h * 0.5, w, h)
        };
        Self {
            bars,
            upper,
            lower,
            ball: sticker(ball_x.clamp(8.0 * u, 92.0 * u), ball_y, 12.5, 298.0 / 300.0),
            slice: sticker(slice_x, lower.bottom - 4.0 * u, 16.0, 299.0 / 300.0),
        }
    }
}

fn magnets(count: usize, width: f64, height: f64) -> StyleGeometry {
    const TARGET_SEAM_PERCENT: f64 = 52.0;
    const MAX_TILT_SPAN: f64 = 14.0;

    let u = width / DESIGN_WIDTH;
    let page = if height < width * SQUARE_HEIGHT_RATIO {
        0
    } else if height <= width * TALL_HEIGHT_RATIO {
        1
    } else {
        2
    };
    let margin = 58.0 * u;
    let gap = 12.0 * u;
    let wall = style_templates::WALL[count - 2][usize::from(page == 2)];
    let leans: [f64; 9] = [-1.3, 1.5, 1.2, -1.1, 1.3, -1.2, 1.1, -1.4, 1.2];
    let edge = |length: f64, percent: f64, inset: f64| {
        margin
            + (length - 2.0 * margin) * percent / 100.0
            + if percent > 0.0 && percent < 100.0 {
                inset
            } else {
                0.0
            }
    };
    let mut scene = StyleGeometry::default();
    for (&[x0, y0, x1, y1], lean) in wall.iter().zip(leans) {
        let bounds = Cell {
            left: edge(width, x0, gap),
            top: edge(height, y0, gap),
            right: edge(width, x1, -gap),
            bottom: edge(height, y1, -gap),
        };
        let limit = (MAX_TILT_SPAN * u / bounds.width().max(bounds.height()))
            .min(1.0)
            .asin()
            .to_degrees();
        let angle = (lean.clamp(-limit, limit) * 100.0 + 0.5).floor() / 100.0;
        let radius = (30.0 * u).min(bounds.width().min(bounds.height()) * 0.1);
        scene.cells.push(StyledCell {
            angle,
            radius,
            ..StyledCell::new(bounds)
        });
    }
    let mut place = |dome, color, size: f64, x, y| {
        let d = size * u;
        scene.magnets.push(Magnet {
            dome,
            color,
            bounds: Cell::from_size(x - d / 2.0, y - d / 2.0, d, d),
        });
    };
    let style_templates::Pins { blue, red, pair } = style_templates::pins(count, page);
    if count > 2 {
        let (x, height_fraction, y_offset, diameter) = blue;
        place(
            2,
            0xff1f57b8,
            diameter,
            x * u,
            margin + height_fraction * (height - 2.0 * margin) + y_offset * u,
        );
    }
    let first = scene.cells[0].bounds;
    let (x, y) = if count == 2 || (count == 3 && page == 2) {
        (first.right - red * u * 0.2, first.top + red * u * 0.2)
    } else {
        (first.right + gap, scene.cells[1].bounds.top - 4.0 * u)
    };
    place(1, 0xffe2261f, red, x, y);

    let (x, y) = if count == 2 {
        (
            width - margin - pair * u * 0.19,
            height - margin - pair * u * 0.5,
        )
    } else {
        let distance = |y: f64| (y - TARGET_SEAM_PERCENT).abs();
        let seam = wall
            .iter()
            .filter(|p| p[2] == 100.0)
            .map(|p| p[3])
            .min_by(|a, b| distance(*a).total_cmp(&distance(*b)))
            .unwrap_or(50.0);
        (width - margin - 8.0 * u, edge(height, seam, -6.0 * u))
    };
    place(3, 0xfff27f8f, pair, x, y);
    let low = scene
        .cells
        .iter()
        .rev()
        .map(|c| c.bounds)
        .find(|c| c.left == margin)
        .unwrap_or(first);
    let print_scale = (low.width().min(low.height()) / (440.0 * u)).clamp(0.0, 1.0);
    let inset_fraction = 0.2 + 0.357 * print_scale;
    place(
        4,
        0xfffff4e2,
        pair,
        low.left + pair * u * inset_fraction,
        (low.bottom - pair * u * 0.19).min(height - margin - pair * u * 0.5),
    );
    scene
}

fn torn(count: usize, width: f64, height: f64, frame: Frame) -> StyleGeometry {
    const REFERENCE_THICKNESS: f64 = 50.0;
    const WIDE_MAT_ASPECT: f64 = 1.18;
    const TALL_MAT_ASPECT: f64 = 0.86;
    const TILTS: [f64; 5] = [-1.2, 1.4, -0.9, 1.1, -1.5];

    let prints = count - 1;
    let tall = height > TALL_HEIGHT_RATIO * width;
    let square = height < SQUARE_HEIGHT_RATIO * width;
    let rows: &[usize] = match prints {
        1 => &[1],
        2 => &[1, 1],
        3 if tall => &[1, 1, 1],
        3 => &[1, 2],
        4 if tall => &[1, 2, 1],
        4 => &[2, 2],
        5 if square => &[2, 3],
        5 => &[2, 1, 2],
        6 if square => &[3, 3],
        6 => &[2, 2, 2],
        7 if tall => &[2, 1, 2, 2],
        7 => &[2, 3, 2],
        _ if tall => &[2, 2, 2, 2],
        _ => &[3, 2, 3],
    };
    let paper = width * 0.031;
    let thickness = f64::from(frame.outer.min(100)) / REFERENCE_THICKNESS;
    let border = paper * thickness;
    let gap = paper
        * (1.75 * thickness
            + 0.35 * (1.0 - thickness).max(0.0)
            + 3.0 * f64::from(frame.inner.min(100)) / 100.0);
    let corner_radius =
        width * 0.003 + width.min(height) * f64::from(frame.corners.min(100)) * 0.002;
    let left = width * 0.1 - paper + border;
    let mut y = height * if tall { 0.1 } else { 0.085 } - paper + border;
    let region_width = width - left * 2.0;
    let available = height - y * 2.0 - gap * (rows.len() - 1) as f64;
    let weights = [1.06, 1.0, 0.94, 1.06];
    let weight_sum: f64 = weights[..rows.len()].iter().sum();
    let circle_row = rows.iter().rposition(|&n| n == 2);
    let mats = (frame.outer != 0
        && (frame.outer != TORN_FRAME.outer || frame.inner != TORN_FRAME.inner))
        .then(|| torn(count, width, height, TORN_FRAME).cells);
    let mut scene = StyleGeometry::default();
    scene
        .cells
        .push(StyledCell::new(Cell::from_size(0.0, 0.0, width, height)));
    for (row, &columns) in rows.iter().enumerate() {
        let height = available * weights[row] / weight_sum;
        let parts: &[f64] = match columns {
            1 => &[1.0],
            2 => &[[0.62, 0.38], [0.32, 0.68], [0.66, 0.34], [0.4, 0.6]][row],
            _ => &[[0.3, 0.42, 0.28], [0.4, 0.27, 0.33], [0.27, 0.33, 0.4]][row],
        };
        let mut x = left;
        for (column, &part) in parts.iter().enumerate() {
            let width = (region_width - gap * (columns - 1) as f64) * part;
            let index = scene.cells.len();
            let mut angle = TILTS[(index - 1) % TILTS.len()];
            let mut radius = corner_radius;
            let circle = Some(row) == circle_row && part < 0.5;
            let bounds = if columns == 1 {
                let w = (region_width * if prints == 1 { 0.94 } else { 0.78 }).min(height * 1.55);
                let h = height.min(w * 1.25);
                let offset = if prints == 1 {
                    0.5
                } else if row % 2 == usize::from(prints == 2 || prints == 3) {
                    0.0
                } else {
                    1.0
                };
                Cell::from_size(x + (width - w) * offset, y + (height - h) / 2.0, w, h)
            } else if circle {
                let d = (width * 1.06).min(height);
                angle = 0.0;
                radius = d;
                Cell::from_size(x + (width - d) / 2.0, y + (height - d) * 0.42, d, d)
            } else {
                let w = width.min(height * 1.6);
                let h = height.min(width * 1.4);
                let dx = if column > 0 { width - w } else { 0.0 };
                let dy = (height - h) * if column % 2 == 1 { 0.78 } else { 0.22 };
                Cell::from_size(x + dx, y + dy, w, h)
            };
            let mat = if border == 0.0 {
                Mat::None
            } else if circle {
                Mat::Round
            } else if let Some(mats) = &mats {
                mats[index].mat
            } else if bounds.aspect(1.0) > WIDE_MAT_ASPECT {
                Mat::Wide
            } else if bounds.aspect(1.0) < TALL_MAT_ASPECT {
                Mat::Tall
            } else {
                Mat::Square
            };
            let pad = border.min(bounds.width().min(bounds.height()) * 0.1 * thickness.max(1.0));
            scene.cells.push(StyledCell {
                bounds,
                angle,
                radius,
                mat,
                pad,
            });
            x += width + gap;
        }
        y += height + gap;
    }
    scene
}

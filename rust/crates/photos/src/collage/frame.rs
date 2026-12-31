use super::{Cell, Layout, LayoutKind};

const MAX_SPACING_FRACTION: f64 = 0.08;
const MAX_RADIUS_FRACTION: f64 = 0.2;
const EDGE_TOLERANCE: f64 = 0.002;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct Frame {
    pub outer: u8,
    pub inner: u8,
    pub corners: u8,
}

pub struct FrameGeometry {
    pub page_radius: f64,
    pub cells: Vec<FramedCell>,
}

pub struct FramedCell {
    pub bounds: Cell,
    pub top_left: f64,
    pub top_right: f64,
    pub bottom_left: f64,
    pub bottom_right: f64,
}

impl Layout {
    pub fn ratio(&self, ratio: f64, frame: Frame) -> f64 {
        let length =
            1.0 + (self.cells.len() as f64 - 1.0) * (1.0 - 2.0 * frame.margin() + frame.gap());
        match self.kind {
            LayoutKind::HorizontalStrip => length,
            LayoutKind::VerticalStrip => 1.0 / length,
            LayoutKind::Fixed | LayoutKind::Smart => ratio,
        }
    }

    pub fn geometry(&self, frame: Frame, width: f64, height: f64) -> FrameGeometry {
        let side = width.min(height);
        let margin = side * frame.margin();
        let gap = side * frame.gap();
        let radius = side * (f64::from(frame.corners) * MAX_RADIUS_FRACTION / 100.0);
        let width = width - 2.0 * margin + gap;
        let height = height - 2.0 * margin + gap;
        let corner = |outer| if gap > 0.0 || outer { radius } else { 0.0 };
        let cells = self
            .cells
            .iter()
            .map(|cell| {
                let left = cell.left < EDGE_TOLERANCE;
                let top = cell.top < EDGE_TOLERANCE;
                let right = cell.right > 1.0 - EDGE_TOLERANCE;
                let bottom = cell.bottom > 1.0 - EDGE_TOLERANCE;
                FramedCell {
                    bounds: Cell {
                        left: margin + cell.left * width,
                        top: margin + cell.top * height,
                        right: margin - gap + cell.right * width,
                        bottom: margin - gap + cell.bottom * height,
                    },
                    top_left: corner(left && top),
                    top_right: corner(right && top),
                    bottom_left: corner(left && bottom),
                    bottom_right: corner(right && bottom),
                }
            })
            .collect();
        FrameGeometry {
            page_radius: if radius > 0.0 { radius + margin } else { 0.0 },
            cells,
        }
    }
}

impl Frame {
    fn margin(self) -> f64 {
        f64::from(self.outer) * MAX_SPACING_FRACTION / 100.0
    }

    fn gap(self) -> f64 {
        f64::from(self.inner) * MAX_SPACING_FRACTION / 100.0
    }
}

use ente_photos::collage;
pub use ente_photos::collage::{Cell, Frame, FrameGeometry, FramedCell, Layout, LayoutKind};
use flutter_rust_bridge::frb;

#[frb(mirror(LayoutKind))]
pub enum _LayoutKind {
    Fixed,
    Smart,
    HorizontalStrip,
    VerticalStrip,
}

#[frb(mirror(Cell))]
pub struct _Cell {
    pub left: f64,
    pub top: f64,
    pub right: f64,
    pub bottom: f64,
}

#[frb(mirror(Layout))]
pub struct _Layout {
    pub id: String,
    pub kind: LayoutKind,
    pub cells: Vec<Cell>,
}

#[frb(mirror(Frame))]
pub struct _Frame {
    pub outer: u8,
    pub inner: u8,
    pub corners: u8,
}

#[frb(mirror(FrameGeometry))]
pub struct _FrameGeometry {
    pub page_radius: f64,
    pub cells: Vec<FramedCell>,
}

#[frb(mirror(FramedCell))]
pub struct _FramedCell {
    pub bounds: Cell,
    pub top_left: f64,
    pub top_right: f64,
    pub bottom_left: f64,
    pub bottom_right: f64,
}

#[frb(sync)]
pub fn resolve_collage_layout(
    aspects: Vec<f64>,
    ratio: f64,
    selected: Option<String>,
) -> Option<Layout> {
    collage::resolve(&aspects, ratio, selected.as_deref())
}

#[frb(sync)]
pub fn collage_layouts(aspects: Vec<f64>, ratio: f64, selected: Layout) -> Vec<Layout> {
    collage::choices(&aspects, ratio, &selected)
}

#[frb(sync)]
pub fn collage_ratio(layout: Layout, ratio: f64, frame: Frame) -> f64 {
    layout.ratio(ratio, frame)
}

#[frb(sync)]
pub fn collage_geometry(layout: Layout, frame: Frame, width: f64, height: f64) -> FrameGeometry {
    layout.geometry(frame, width, height)
}

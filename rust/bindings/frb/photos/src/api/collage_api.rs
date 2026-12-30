use ente_photos::collage;
pub use ente_photos::collage::{
    Cell, Frame, FrameGeometry, FramedCell, Grain, Layout, LayoutKind, Magnet, Mat, Style,
    StyleGeometry, StyledCell,
};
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

#[frb(mirror(Style))]
pub enum _Style {
    Torn,
    Stamps,
    Magnets,
    Grain,
}

#[frb(mirror(Mat))]
pub enum _Mat {
    None,
    Wide,
    Tall,
    Square,
    Round,
    Stamp,
}

#[frb(mirror(StyledCell))]
pub struct _StyledCell {
    pub bounds: Cell,
    pub angle: f64,
    pub radius: f64,
    pub mat: Mat,
    pub pad: f64,
}

#[frb(mirror(Magnet))]
pub struct _Magnet {
    pub bounds: Cell,
    pub color: u32,
    pub dome: u8,
}

#[frb(mirror(Grain))]
pub struct _Grain {
    pub bars: Cell,
    pub upper: Cell,
    pub lower: Cell,
    pub ball: Cell,
    pub slice: Cell,
}

#[frb(mirror(StyleGeometry))]
pub struct _StyleGeometry {
    pub cells: Vec<StyledCell>,
    pub magnets: Vec<Magnet>,
    pub grain: Option<Grain>,
    pub postmark: Option<Cell>,
}

#[frb(sync)]
pub fn collage_style_geometry(
    style: Style,
    count: u8,
    width: f64,
    height: f64,
    flip: u8,
    frame: Frame,
) -> StyleGeometry {
    style.geometry(count.into(), width, height, flip, frame)
}

#[frb(sync)]
pub fn collage_flips(style: Style, count: u8, ratio: f64) -> Vec<u8> {
    style.flips(count.into(), ratio)
}

#[frb(sync)]
pub fn collage_photo_order(style: Style, aspects: Vec<f64>, ratio: f64) -> Vec<u8> {
    style.photo_order(&aspects, ratio)
}

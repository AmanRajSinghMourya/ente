use super::{Cell, Layout};

pub(super) fn templates(count: usize) -> Vec<Layout> {
    match count {
        2 => vec![
            Layout::fixed("2-side", cols(&[1, 1])),
            Layout::fixed("2-stack", rows(&[1, 1])),
            Layout::fixed("2-big-left", grid(3, 1, &[(0, 0, 2, 1), (2, 0, 1, 1)])),
            Layout::fixed("2-big-right", grid(3, 1, &[(0, 0, 1, 1), (1, 0, 2, 1)])),
            Layout::fixed("2-big-top", grid(1, 3, &[(0, 0, 1, 2), (0, 2, 1, 1)])),
            Layout::fixed("2-big-bottom", grid(1, 3, &[(0, 0, 1, 1), (0, 1, 1, 2)])),
        ],
        3 => vec![
            Layout::fixed("3-top", rows(&[1, 2])),
            Layout::fixed("3-left", cols(&[1, 2])),
            Layout::fixed("3-stack", rows(&[1, 1, 1])),
            Layout::fixed(
                "3-big-left",
                grid(3, 2, &[(0, 0, 2, 2), (2, 0, 1, 1), (2, 1, 1, 1)]),
            ),
            Layout::fixed(
                "3-strip",
                grid(3, 2, &[(0, 0, 3, 1), (0, 1, 1, 1), (1, 1, 2, 1)]),
            ),
            Layout::fixed("3-bottom", rows(&[2, 1])),
            Layout::fixed("3-right", cols(&[2, 1])),
            Layout::fixed("3-side", cols(&[1, 1, 1])),
        ],
        4 => vec![
            Layout::fixed("4-grid", rows(&[2, 2])),
            Layout::fixed("4-middle", rows(&[1, 2, 1])),
            Layout::fixed(
                "4-big",
                grid(
                    3,
                    3,
                    &[(0, 0, 2, 2), (2, 0, 1, 1), (2, 1, 1, 1), (0, 2, 3, 1)],
                ),
            ),
            Layout::fixed("4-top", rows(&[1, 3])),
            Layout::fixed("4-left", cols(&[1, 3])),
            Layout::fixed("4-bottom", rows(&[3, 1])),
            Layout::fixed("4-side", cols(&[1, 1, 1, 1])),
            Layout::fixed("4-stack", rows(&[1, 1, 1, 1])),
        ],
        5 => vec![
            Layout::fixed("5-two-three", cols(&[2, 3])),
            Layout::fixed("5-middle", rows(&[2, 1, 2])),
            Layout::fixed("5-two-over-three", rows(&[2, 3])),
            Layout::fixed("5-three-over-two", rows(&[3, 2])),
            Layout::fixed(
                "5-big",
                grid(
                    6,
                    3,
                    &[
                        (0, 0, 4, 2),
                        (4, 0, 2, 1),
                        (4, 1, 2, 1),
                        (0, 2, 3, 1),
                        (3, 2, 3, 1),
                    ],
                ),
            ),
            Layout::fixed("5-three-two", cols(&[3, 2])),
            Layout::fixed("5-top", rows(&[1, 2, 2])),
        ],
        6 => vec![
            Layout::fixed(
                "6-big",
                grid(
                    3,
                    3,
                    &[
                        (0, 0, 2, 2),
                        (2, 0, 1, 1),
                        (2, 1, 1, 1),
                        (0, 2, 1, 1),
                        (1, 2, 1, 1),
                        (2, 2, 1, 1),
                    ],
                ),
            ),
            Layout::fixed("6-two-wide", rows(&[2, 2, 2])),
            Layout::fixed("6-three-wide", rows(&[3, 3])),
            Layout::fixed("6-steps", rows(&[1, 2, 3])),
            Layout::fixed("6-steps-up", rows(&[3, 2, 1])),
            Layout::fixed("6-columns", cols(&[1, 2, 3])),
        ],
        7 => vec![
            Layout::fixed("7-middle", rows(&[2, 3, 2])),
            Layout::fixed(
                "7-big",
                grid(
                    3,
                    4,
                    &[
                        (0, 0, 2, 2),
                        (2, 0, 1, 1),
                        (2, 1, 1, 1),
                        (0, 2, 1, 1),
                        (1, 2, 1, 1),
                        (2, 2, 1, 1),
                        (0, 3, 3, 1),
                    ],
                ),
            ),
            Layout::fixed("7-one-middle", rows(&[3, 1, 3])),
            Layout::fixed("7-top", rows(&[1, 3, 3])),
            Layout::fixed("7-three-four", rows(&[3, 4])),
            Layout::fixed("7-two-two-three", rows(&[2, 2, 3])),
        ],
        8 => vec![
            Layout::fixed("8-middle", rows(&[3, 2, 3])),
            Layout::fixed(
                "8-big",
                grid(
                    4,
                    3,
                    &[
                        (0, 0, 2, 2),
                        (2, 0, 2, 1),
                        (2, 1, 1, 1),
                        (3, 1, 1, 1),
                        (0, 2, 1, 1),
                        (1, 2, 1, 1),
                        (2, 2, 1, 1),
                        (3, 2, 1, 1),
                    ],
                ),
            ),
            Layout::fixed("8-two-wide", rows(&[2, 2, 2, 2])),
            Layout::fixed("8-four-wide", rows(&[4, 4])),
            Layout::fixed("8-two-three-three", rows(&[2, 3, 3])),
            Layout::fixed("8-three-three-two", rows(&[3, 3, 2])),
        ],
        9 => vec![
            Layout::fixed("9-grid", rows(&[3, 3, 3])),
            Layout::fixed(
                "9-big",
                grid(
                    3,
                    4,
                    &[
                        (0, 0, 2, 2),
                        (2, 0, 1, 1),
                        (2, 1, 1, 1),
                        (0, 2, 1, 1),
                        (1, 2, 1, 1),
                        (2, 2, 1, 1),
                        (0, 3, 1, 1),
                        (1, 3, 1, 1),
                        (2, 3, 1, 1),
                    ],
                ),
            ),
            Layout::fixed("9-steps", rows(&[2, 3, 4])),
            Layout::fixed("9-one-middle", rows(&[4, 1, 4])),
            Layout::fixed("9-two-three-two-two", rows(&[2, 3, 2, 2])),
            Layout::fixed("9-three-two-four", rows(&[3, 2, 4])),
        ],
        _ => Vec::new(),
    }
}

fn rows(counts: &[usize]) -> Vec<Cell> {
    let height = 1.0 / counts.len() as f64;
    counts
        .iter()
        .enumerate()
        .flat_map(|(row, &count)| {
            (0..count).map(move |column| {
                Cell::from_size(
                    column as f64 / count as f64,
                    row as f64 / counts.len() as f64,
                    1.0 / count as f64,
                    height,
                )
            })
        })
        .collect()
}

fn cols(counts: &[usize]) -> Vec<Cell> {
    rows(counts).into_iter().map(Cell::transpose).collect()
}

fn grid(columns: u8, rows: u8, tiles: &[(u8, u8, u8, u8)]) -> Vec<Cell> {
    let x = |n| f64::from(n) / f64::from(columns);
    let y = |n| f64::from(n) / f64::from(rows);
    tiles
        .iter()
        .map(|&(left, top, width, height)| Cell::from_size(x(left), y(top), x(width), y(height)))
        .collect()
}

use ente_photos::collage::{Frame, LayoutKind, Mat, Style, choices, resolve};

#[test]
fn layout_browser_matches_all_182_reference_choices() -> Result<(), &'static str> {
    let wide = 1800.0 / 895.0;
    let photos = [1.0, 960.0 / 1931.0, 1.0, wide, 1.0, 1.0, 1.0, wide, wide];
    let ratios = [1.0, 4.0 / 5.0, 9.0 / 16.0];
    let frame = Frame {
        outer: 100,
        inner: 100,
        corners: 100,
    };
    let cases = [
        (
            2,
            [
                "2-side 2-stack 2-big-left 2-big-right 2-big-top 2-big-bottom strip:h strip:v",
                "2-stack 2-side 2-big-top 2-big-bottom strip:h strip:v",
                "2-stack cols:2 2-big-top strip:h strip:v",
            ],
        ),
        (
            3,
            [
                "3-top cols:1,2 rows:1,2 3-left 3-stack 3-big-left strip:h strip:v",
                "3-top rows:1,2 3-left 3-stack 3-big-left 3-bottom strip:h strip:v",
                "3-stack rows:1,2 3-top 3-big-left 3-bottom strip:h strip:v",
            ],
        ),
        (
            4,
            [
                "4-grid cols:2,2 rows:2,2 4-middle 4-big 4-top strip:h strip:v",
                "4-grid cols:2,2 rows:2,2 4-middle 4-big 4-top strip:h strip:v",
                "4-grid rows:1,2,1 4-middle 4-big 4-top 4-bottom strip:h strip:v",
            ],
        ),
        (
            5,
            [
                "5-two-three cols:2,3 rows:3,2 5-middle 5-two-over-three 5-three-over-two strip:h strip:v",
                "5-two-three cols:2,3 5-middle 5-two-over-three 5-three-over-two 5-big strip:h strip:v",
                "5-middle cols:2,3 5-two-three 5-two-over-three 5-three-over-two 5-big strip:h strip:v",
            ],
        ),
        (
            6,
            [
                "6-two-wide 6-big 6-three-wide 6-steps 6-steps-up 6-columns strip:h strip:v",
                "6-two-wide rows:2,2,2 6-big 6-three-wide 6-steps 6-steps-up strip:h strip:v",
                "6-two-wide cols:2,4 rows:2,2,2 6-big 6-three-wide 6-steps strip:h strip:v",
            ],
        ),
        (
            7,
            [
                "7-middle cols:2,3,2 rows:3,2,2 7-one-middle 7-top 7-three-four 7-two-two-three",
                "7-middle cols:3,4 rows:3,2,2 7-one-middle 7-top 7-three-four 7-two-two-three",
                "7-middle cols:3,4 rows:2,2,3 7-big 7-one-middle 7-top 7-two-two-three",
            ],
        ),
        (
            8,
            [
                "8-middle cols:2,3,3 rows:3,2,3 8-big 8-two-wide 8-four-wide 8-two-three-three 8-three-three-two",
                "8-middle cols:2,3,3 rows:3,2,3 8-big 8-two-wide 8-four-wide 8-two-three-three 8-three-three-two",
                "8-two-wide cols:3,5 rows:2,2,3,1 8-middle 8-big 8-two-three-three 8-three-three-two",
            ],
        ),
        (
            9,
            [
                "9-grid cols:3,3,3 rows:3,3,3 9-big 9-steps 9-one-middle 9-two-three-two-two 9-three-two-four",
                "9-grid cols:2,3,4 rows:3,2,2,2 9-big 9-steps 9-one-middle 9-two-three-two-two 9-three-two-four",
                "9-two-three-two-two cols:4,5 rows:2,2,3,2 9-grid 9-big 9-steps 9-one-middle 9-three-two-four",
            ],
        ),
    ];
    let mut total = 0;
    for (count, orders) in cases {
        let aspects = &photos[..count];
        let initial = resolve(aspects, 1.0, None).ok_or("missing initial layout")?;
        for (ratio, order) in ratios.into_iter().zip(orders) {
            let adapted =
                resolve(aspects, ratio, Some(&initial.id)).ok_or("missing adapted layout")?;
            let offered = choices(aspects, ratio, &adapted);
            let ids: Vec<_> = offered.iter().map(|layout| layout.id.as_str()).collect();
            let expected: Vec<_> = order.split_whitespace().collect();
            assert_eq!(ids, expected, "{count} photos, ratio {ratio}");
            assert!(offered.contains(&adapted));
            for layout in &offered {
                assert_eq!(choices(aspects, ratio, layout), offered);
                let width = 1000.0 * layout.ratio(ratio, frame);
                let geometry = layout.geometry(frame, width, 1000.0);
                assert_eq!(geometry.cells.len(), count);
                for cell in geometry.cells {
                    let bounds = cell.bounds;
                    assert!(bounds.left < bounds.right && bounds.top < bounds.bottom);
                    assert!(bounds.left >= 0.0 && bounds.right <= width);
                    assert!(bounds.top >= 0.0 && bounds.bottom <= 1000.0);
                }
                total += 1;
            }
        }
    }
    assert_eq!(total, 182);
    Ok(())
}

#[test]
fn unsupported_sizes_return_no_layouts() {
    for count in [0, 1, 10] {
        assert_eq!(resolve(&vec![1.0; count], 1.0, None), None);
    }
    assert_eq!(resolve(&[1.0, 1.0], 0.0, None), None);
}

#[test]
fn missing_dimensions_fall_back_to_fixed_layouts() -> Result<(), &'static str> {
    for aspect in [0.0, f64::NAN, f64::INFINITY] {
        let photos = [1.0, aspect];
        let initial = resolve(&photos, 1.0, None).ok_or("missing default")?;
        let adapted = resolve(&photos, 1.0, Some("cols:2")).ok_or("missing fallback")?;
        assert_eq!(adapted, initial);
        assert!(
            choices(&photos, 1.0, &adapted)
                .iter()
                .all(|layout| layout.kind != LayoutKind::Smart)
        );
    }
    Ok(())
}

const STYLES: [Style; 4] = [Style::Torn, Style::Stamps, Style::Magnets, Style::Grain];
const TORN_FRAME: Frame = Frame {
    outer: 38,
    inner: 0,
    corners: 0,
};

#[test]
fn styles_offer_all_375_reference_variants() {
    let mut variants = 0;
    for style in STYLES {
        for count in 2..=9 {
            for height in [1080.0, 1350.0, 1920.0] {
                let ratio = 1080.0 / height;
                let flips = style.flips(count, ratio);
                if style == Style::Torn && count == 2 {
                    assert_eq!(flips, [0]);
                } else {
                    assert_eq!(flips, [0, 1, 2, 3]);
                }
                for flip in flips {
                    let scene = style.geometry(count, 1080.0, height, flip, TORN_FRAME);
                    assert_eq!(scene.cells.len(), count);
                    for cell in &scene.cells {
                        let bounds = cell.bounds;
                        assert!(bounds.left < bounds.right && bounds.top < bounds.bottom);
                        assert!(bounds.left >= 0.0 && bounds.right <= 1080.0);
                        assert!(bounds.top >= 0.0 && bounds.bottom <= height);
                    }
                    assert_eq!(scene.postmark.is_some(), style == Style::Stamps);
                    assert_eq!(scene.grain.is_some(), style == Style::Grain);
                    assert_eq!(!scene.magnets.is_empty(), style == Style::Magnets);
                    variants += 1;
                }
            }
        }
    }
    assert_eq!(variants, 375);
}

#[test]
fn two_photo_torn_uses_its_only_layout_even_after_a_flip() {
    let layout = |flip| Style::Torn.geometry(2, 1080.0, 1350.0, flip, TORN_FRAME);
    let original = layout(0);
    for flip in [1, 2, 3] {
        let scene = layout(flip);
        assert_eq!(scene.cells[1].angle, original.cells[1].angle);
    }
}

#[test]
fn stamp_insets_and_paper_thickness_match_the_square_artboards() {
    let stamps = Style::Stamps.geometry(2, 1080.0, 1080.0, 0, TORN_FRAME);
    let stamp = &stamps.cells[0];
    assert!((stamp.bounds.left - 634.5).abs() < 1e-6);
    assert!((stamp.bounds.top - 250.9).abs() < 1e-6);
    assert!((stamp.bounds.right - 993.5).abs() < 1e-6);
    assert!((stamp.bounds.bottom - 993.5).abs() < 1e-6);
    assert!((stamp.angle - 0.577859).abs() < 1e-6);

    let torn = Style::Torn.geometry(2, 1080.0, 1080.0, 0, TORN_FRAME);
    assert!((torn.cells[1].pad - 25.4448).abs() < 1e-6);
}

#[test]
fn matching_photo_shapes_preserves_the_torn_background() {
    let aspects = [1.0, 960.0 / 1931.0, 1.0, 1800.0 / 895.0, 1.0, 1.0];
    let cases = [
        (Style::Torn, [0, 2, 1, 4, 3, 5]),
        (Style::Stamps, [4, 0, 2, 3, 1, 5]),
        (Style::Magnets, [0, 3, 2, 4, 1, 5]),
        (Style::Grain, [0, 1, 2, 4, 3, 5]),
    ];
    for (style, order) in cases {
        assert_eq!(style.photo_order(&aspects, 0.8), order);
    }
}

#[test]
fn torn_spacing_keeps_the_same_cutouts_until_the_border_is_removed() {
    let paper = |outer| {
        Style::Torn.geometry(
            6,
            1080.0,
            1350.0,
            0,
            Frame {
                outer,
                inner: 100,
                corners: 100,
            },
        )
    };
    let scene = paper(100);
    let mats: Vec<_> = scene.cells.iter().map(|c| c.mat).collect();
    assert_eq!(
        mats,
        [
            Mat::None,
            Mat::Wide,
            Mat::Tall,
            Mat::Wide,
            Mat::Wide,
            Mat::Round
        ]
    );
    assert!(
        paper(0)
            .cells
            .iter()
            .all(|c| c.mat == Mat::None && c.pad == 0.0)
    );
}

#[test]
fn unsupported_sizes_return_no_styles() {
    for style in STYLES {
        for count in [0, 1, 10] {
            assert!(style.flips(count, 1.0).is_empty());
            assert!(style.photo_order(&vec![1.0; count], 1.0).is_empty());
            assert!(
                style
                    .geometry(count, 1080.0, 1080.0, 0, TORN_FRAME)
                    .cells
                    .is_empty()
            );
        }
    }
}

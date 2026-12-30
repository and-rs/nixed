mod readings;

use std::{cell::RefCell, sync::Arc, thread};

use amane::{
    Button, Center, Color, Column, End, Full, Horizontal, Key, Keyboard, Layer, LayerWindow,
    Margin, Monitor, Parent, Rectangle, Row, Service, Size, Stack, Start, Text, Widget, Zone,
    children,
};

use crate::{
    components::{Button as UiButton, Variant, reveal::Reveals, scroll_area::scroll_area_faded},
    design::{self, padding, spacing, system_info as layout, typography},
    theme::{Theme, ThemeState},
};
use readings::{Cpu, Meter, Snapshot, Tone};

#[derive(Clone)]
struct Open {
    monitor: String,
    id: u64,
    snapshot: Arc<Snapshot>,
}

#[derive(Default)]
struct SystemInfo {
    open: Option<Open>,
    pending: Option<(String, u64)>,
    next_id: u64,
}

impl Service for SystemInfo {
    fn new() -> Self {
        Self::default()
    }

    fn listen() {}
}

thread_local! {
    static REVEAL: RefCell<Reveals<Open>> = RefCell::default();
}

impl SystemInfo {
    fn is_active(&self, monitor: &str) -> bool {
        self.open
            .as_ref()
            .is_some_and(|open| open.monitor == monitor)
            || self
                .pending
                .as_ref()
                .is_some_and(|(pending, _)| pending == monitor)
    }

    fn close(&mut self) {
        self.open = None;
        self.pending = None;
    }

    fn begin_toggle(&mut self, monitor: &str) -> Option<u64> {
        if self.is_active(monitor) {
            self.close();
            return None;
        }
        self.open = None;
        self.next_id += 1;
        let id = self.next_id;
        self.pending = Some((monitor.into(), id));
        Some(id)
    }

    fn finish_load(&mut self, id: u64, snapshot: Arc<Snapshot>) {
        if let Some((monitor, pending_id)) = self.pending.as_ref()
            && *pending_id == id
        {
            let monitor = monitor.clone();
            self.pending = None;
            self.open = Some(Open {
                monitor,
                id,
                snapshot,
            });
        }
    }

    fn toggle(monitor: &str) {
        let Some(id) = Self::write().begin_toggle(monitor) else {
            return;
        };
        thread::spawn(move || {
            let snapshot = Arc::new(Snapshot::read());
            Self::write().finish_load(id, snapshot);
        });
    }
}

pub fn button(monitor: &str, theme: &Theme) -> Rectangle {
    let selected = SystemInfo::read().is_active(monitor);
    let monitor = monitor.to_owned();
    UiButton::icon_only(format!("system_info:{monitor}"), '\u{e2ae}', theme)
        .variant(Variant::Borderless)
        .selected(selected)
        .on_click(move |button| {
            if button == Button::Left {
                SystemInfo::toggle(&monitor);
            }
        })
        .build()
}

pub fn backdrop(monitor: &Monitor) -> LayerWindow {
    let visible = SystemInfo::read()
        .open
        .as_ref()
        .is_some_and(|open| open.monitor == monitor.name);
    LayerWindow::new()
        .width(Full)
        .height(Full)
        .space(Zone::Ignore)
        .layer(Layer::Top)
        .namespace("amane_system_info_backdrop")
        .visible(visible)
        .child(
            Rectangle::new()
                .width(Parent)
                .height(Parent)
                .on_click(|_| SystemInfo::write().close()),
        )
}

pub fn view(monitor: &Monitor) -> LayerWindow {
    let width = layout::WIDTH.min(monitor.width as f32).max(0.0);
    let window = LayerWindow::new()
        .width(width)
        .height(Full)
        .anchor_horizontal(Horizontal::Left)
        .margin(Margin {
            top: design::BAR_HEIGHT as i32,
            ..Margin::default()
        })
        .layer(Layer::Overlay)
        .space(Zone::Ignore)
        .keyboard(Keyboard::Exclusive)
        .namespace("amane_system_info");
    let open = SystemInfo::read()
        .open
        .as_ref()
        .filter(|open| open.monitor == monitor.name)
        .cloned();
    let theme = &ThemeState::read().theme;
    let Some(frame) = REVEAL
        .with_borrow_mut(|reveal| reveal.frame(&monitor.name, open, theme.transition_duration()))
    else {
        return window.visible(false);
    };
    let _input = frame.with_input();
    frame
        .window(window)
        .on_key(|key| {
            if key == Key::Escape {
                SystemInfo::write().close();
            }
        })
        .child(frame.surface(theme, panel(monitor, width, &frame.content, theme)))
}

fn fixed_width(widget: &impl Widget) -> f32 {
    match widget.width() {
        Size::Fixed(width) => width,
        Size::Parent => unreachable!("system info widget must have intrinsic width"),
    }
}

fn fixed_height(widget: &impl Widget) -> f32 {
    match widget.height() {
        Size::Fixed(height) => height,
        Size::Parent => unreachable!("system info widget must have intrinsic height"),
    }
}

fn headline(theme: &Theme, value: impl Into<String>) -> Text {
    theme
        .text(value)
        .size(typography::HEADLINE_SIZE)
        .weight(typography::HEADLINE_WEIGHT)
}

fn supporting(theme: &Theme, value: impl Into<String>) -> Text {
    theme
        .text(value)
        .weight(typography::SUPPORTING_WEIGHT)
        .color(theme.surface4)
}

fn wrapped_box(text: Text, width: f32) -> Rectangle {
    let text = text.wrap();
    let height = text.height_in(width);
    Rectangle::new().width(width).height(height).child(text)
}

fn hairline(theme: &Theme, width: f32) -> Rectangle {
    Rectangle::new()
        .width(width)
        .height(1.0)
        .fill(theme.surface2)
}

fn tile(content: impl Widget + 'static, theme: &Theme, width: f32) -> Rectangle {
    let height = fixed_height(&content) + padding::NORMAL * 2.0;
    Rectangle::new()
        .width(width)
        .height(height)
        .padding(padding::NORMAL)
        .fill(theme.bg)
        .radius(theme.radius.small)
        .child(content)
}

fn panel(monitor: &Monitor, width: f32, open: &Open, theme: &Theme) -> Rectangle {
    let body_width = (width - padding::NORMAL * 2.0).max(0.0);
    let body_height = (monitor.height as f32 - design::BAR_HEIGHT - padding::NORMAL * 2.0).max(0.0);
    let content = panel_content(&open.snapshot, theme, body_width);
    Rectangle::new()
        .width(Parent)
        .height(Parent)
        .child(Stack::new(children![
            Rectangle::new()
                .width(Parent)
                .height(Parent)
                .fill(theme.surface1)
                .padding(padding::NORMAL)
                .align_child(Start, Start)
                .child(scroll_area_faded(
                    "system_info",
                    open.id.to_string(),
                    content,
                    body_width,
                    body_height,
                    theme.surface1,
                )),
            Rectangle::new()
                .width(Parent)
                .height(Parent)
                .align_child(End, Start)
                .child(
                    Rectangle::new()
                        .width(design::BORDER_WIDTH)
                        .height(Parent)
                        .fill(theme.surface4),
                ),
        ]))
}

fn panel_content(snapshot: &Snapshot, theme: &Theme, width: f32) -> Column {
    let mut blocks: Vec<Box<dyn Widget>> = children![hero_tile(snapshot, theme, width)];
    if let Some(vitals) = vitals_row(snapshot, theme, width) {
        blocks.push(Box::new(vitals));
    }
    if !snapshot.meters.is_empty() {
        let inner = (width - padding::NORMAL * 2.0).max(0.0);
        let label_column = meter_label_width(&snapshot.meters, theme, inner);
        for meter in &snapshot.meters {
            blocks.push(Box::new(meter_tile(meter, theme, width, label_column)));
        }
    }
    if let Some(specs) = spec_table(snapshot, theme, width) {
        blocks.push(Box::new(specs));
    }
    blocks.push(Box::new(palette_bar(theme, width)));
    Column::new(blocks).width(width).gap(spacing::SMALL)
}

fn hero_tile(snapshot: &Snapshot, theme: &Theme, width: f32) -> Rectangle {
    let inner = (width - padding::NORMAL * 2.0).max(0.0);
    let mut parts: Vec<Box<dyn Widget>> = Vec::new();
    if let Some(spider) = &snapshot.spider {
        let mono = theme.mono_font.as_deref().unwrap_or("monospace");
        let art = Column::new(
            spider
                .lines()
                .map(|line| {
                    Box::new(theme.text(line.trim_end()).font(mono).color(theme.accent))
                        as Box<dyn Widget>
                })
                .collect(),
        );
        parts.push(Box::new(
            Rectangle::new()
                .width(inner)
                .height(fixed_height(&art))
                .clip()
                .align_child(Center, Center)
                .child(art),
        ));
        parts.push(Box::new(hairline(theme, inner)));
    }

    let user = snapshot.user.as_deref().unwrap_or("System");
    let user_text = headline(theme, user).elide().max_lines(1);
    let mut identity: Vec<Box<dyn Widget>> = children![
        Rectangle::new()
            .width(inner)
            .height(user_text.height_in(inner))
            .child(user_text),
    ];
    if let Some(machine) = &snapshot.machine {
        identity.push(Box::new(wrapped_box(supporting(theme, machine), inner)));
    }
    parts.push(Box::new(
        Column::new(identity).width(inner).gap(spacing::TINY),
    ));

    tile(
        Column::new(parts).width(inner).gap(spacing::SMALL),
        theme,
        width,
    )
}

fn vitals_row(snapshot: &Snapshot, theme: &Theme, width: f32) -> Option<Row> {
    let mut items: Vec<(&'static str, String, Color)> = Vec::new();
    if let Some(uptime) = &snapshot.uptime {
        items.push(("Uptime", uptime.clone(), theme.fg));
    }
    if let Some(temp) = snapshot.cpu.as_ref().and_then(|cpu| cpu.temperature_c) {
        let color = if temp >= 85 {
            theme.destructive
        } else {
            theme.fg
        };
        items.push(("CPU Temp", format!("{temp}°C"), color));
    }
    if items.is_empty() {
        return None;
    }

    let count = items.len();
    let gap = spacing::SMALL;
    let total_gap = gap * count.saturating_sub(1) as f32;
    let tile_width = ((width - total_gap) / count as f32).floor().max(0.0);
    let tiles: Vec<Box<dyn Widget>> = items
        .into_iter()
        .enumerate()
        .map(|(index, (label, value, color))| {
            let w = if index + 1 == count {
                (width - total_gap - tile_width * index as f32).max(0.0)
            } else {
                tile_width
            };
            Box::new(figure_tile(label, &value, color, theme, w)) as Box<dyn Widget>
        })
        .collect();
    Some(Row::new(tiles).width(width).gap(gap))
}

fn figure_tile(label: &str, value: &str, color: Color, theme: &Theme, width: f32) -> Rectangle {
    let inner = (width - padding::NORMAL * 2.0).max(0.0);
    let label_text = supporting(theme, label).elide().max_lines(1);
    let value_text = headline(theme, value).color(color).elide().max_lines(1);
    let content = Column::new(children![
        Rectangle::new()
            .width(inner)
            .height(label_text.height_in(inner))
            .child(label_text),
        Rectangle::new()
            .width(inner)
            .height(value_text.height_in(inner))
            .child(value_text),
    ])
    .width(inner)
    .gap(spacing::TINY);
    tile(content, theme, width)
}

fn meter_label_width(meters: &[Meter], theme: &Theme, inner: f32) -> f32 {
    let natural = meters
        .iter()
        .map(|meter| {
            let label = fixed_width(&supporting(theme, &meter.label));
            let percent = fixed_width(&headline(theme, format!("{:.0}%", meter.fraction * 100.0)));
            label.max(percent)
        })
        .fold(0.0_f32, f32::max);
    let max_width = (inner - spacing::MEDIUM).max(0.0) * 0.38;
    natural.ceil().min(max_width)
}

fn meter_tile(meter: &Meter, theme: &Theme, width: f32, left_width: f32) -> Rectangle {
    let inner = (width - padding::NORMAL * 2.0).max(0.0);
    let gap = spacing::MEDIUM.min((inner - left_width).max(0.0));
    let right_width = (inner - left_width - gap).max(0.0);
    let tone_color = match meter.tone {
        Tone::Normal => theme.accent,
        Tone::Positive => theme.success,
        Tone::Warning => theme.destructive,
    };
    let figure_color = if meter.tone == Tone::Warning {
        theme.destructive
    } else {
        theme.fg
    };

    let label = supporting(theme, &meter.label).elide().max_lines(1);
    let percent = headline(theme, format!("{:.0}%", meter.fraction * 100.0))
        .color(figure_color)
        .elide()
        .max_lines(1);
    let left = Column::new(children![
        Rectangle::new()
            .width(left_width)
            .height(label.height_in(left_width))
            .child(label),
        Rectangle::new()
            .width(left_width)
            .height(percent.height_in(left_width))
            .child(percent),
    ])
    .width(left_width)
    .gap(spacing::TINY);

    let mut right_parts: Vec<Box<dyn Widget>> = Vec::new();
    if let Some(subtitle) = &meter.subtitle {
        let subtitle_text = supporting(theme, subtitle).elide().max_lines(1);
        right_parts.push(Box::new(
            Rectangle::new()
                .width(right_width)
                .height(subtitle_text.height_in(right_width))
                .align_child(End, Center)
                .child(subtitle_text),
        ));
    }
    right_parts.push(Box::new(tick_meter(
        meter.fraction,
        tone_color,
        theme,
        right_width,
    )));
    let right = Column::new(right_parts)
        .width(right_width)
        .gap(spacing::EXTRA_SMALL);

    tile(
        Row::new(children![left, right])
            .width(inner)
            .align(Center)
            .gap(gap),
        theme,
        width,
    )
}

fn tick_meter(fraction: f32, active: Color, theme: &Theme, width: f32) -> Rectangle {
    let step = layout::TICK_WIDTH + layout::TICK_GAP;
    let count = ((width + layout::TICK_GAP) / step).floor().max(0.0) as usize;
    let filled = if fraction > 0.0 && count > 0 {
        ((fraction * count as f32).round() as usize).clamp(1, count)
    } else {
        0
    };
    let ticks: Vec<Box<dyn Widget>> = (0..count)
        .map(|index| {
            let color = if index < filled {
                active
            } else {
                theme.surface2
            };
            Box::new(
                Rectangle::new()
                    .width(layout::TICK_WIDTH)
                    .height(layout::TICK_HEIGHT)
                    .fill(color)
                    .radius(theme.radius.small),
            ) as Box<dyn Widget>
        })
        .collect();
    Rectangle::new()
        .width(width)
        .height(layout::TICK_HEIGHT)
        .align_child(End, Center)
        .child(Row::new(ticks).gap(layout::TICK_GAP))
}

fn spec_table(snapshot: &Snapshot, theme: &Theme, width: f32) -> Option<Rectangle> {
    let inner = (width - padding::NORMAL * 2.0).max(0.0);
    let gap = spacing::SMALL.min(inner);

    let cpu_has_spec = snapshot
        .cpu
        .as_ref()
        .is_some_and(|cpu| cpu.model.is_some() || cpu.details.is_some());
    let labels = [
        snapshot.os.as_ref().map(|_| "OS"),
        snapshot.kernel.as_ref().map(|_| "Kernel"),
        snapshot.session.as_ref().map(|_| "Session"),
        Some("Font"),
        snapshot.local_ip.as_ref().map(|_| "Local IP"),
        cpu_has_spec.then_some("CPU"),
        (!snapshot.gpus.is_empty()).then_some("GPU"),
        (!snapshot.displays.is_empty()).then_some("Display"),
    ];
    let label_width = labels
        .into_iter()
        .flatten()
        .map(|label| fixed_width(&supporting(theme, label)))
        .fold(0.0_f32, f32::max)
        .ceil()
        .min((inner - gap) * 0.35);
    let value_width = (inner - gap - label_width).max(0.0);

    let mut rows: Vec<Box<dyn Widget>> = Vec::new();
    let mut push = |label: &str, value: Box<dyn Widget>| {
        if !rows.is_empty() {
            rows.push(Box::new(hairline(theme, inner)));
        }
        rows.push(Box::new(spec_row(
            label,
            value,
            theme,
            label_width,
            value_width,
            gap,
        )));
    };

    for (label, value) in [
        ("OS", snapshot.os.as_deref()),
        ("Kernel", snapshot.kernel.as_deref()),
        ("Session", snapshot.session.as_deref()),
        ("Font", Some(theme.font.as_str())),
        ("Local IP", snapshot.local_ip.as_deref()),
    ] {
        if let Some(value) = value {
            push(
                label,
                Box::new(wrapped_box(theme.body_text(value), value_width)),
            );
        }
    }
    if let Some(cpu) = &snapshot.cpu
        && cpu_has_spec
    {
        push("CPU", Box::new(cpu_block(cpu, theme, value_width)));
    }
    if !snapshot.gpus.is_empty() {
        push(
            "GPU",
            Box::new(wrapped_list(&snapshot.gpus, theme, value_width)),
        );
    }
    if !snapshot.displays.is_empty() {
        push(
            "Display",
            Box::new(wrapped_list(&snapshot.displays, theme, value_width)),
        );
    }

    (!rows.is_empty()).then(|| {
        tile(
            Column::new(rows).width(inner).gap(spacing::SMALL),
            theme,
            width,
        )
    })
}

fn spec_row(
    label: &str,
    value: Box<dyn Widget>,
    theme: &Theme,
    label_width: f32,
    value_width: f32,
    gap: f32,
) -> Row {
    let label_text = supporting(theme, label).elide().max_lines(1);
    let value_height = match value.height() {
        Size::Fixed(height) => height,
        Size::Parent => unreachable!("spec value must have intrinsic height"),
    };
    let height = value_height.max(label_text.height_in(label_width));
    Row::new(vec![
        Box::new(
            Rectangle::new()
                .width(label_width)
                .height(height)
                .child(label_text),
        ),
        value,
    ])
    .width(label_width + gap + value_width)
    .gap(gap)
    .align(Start)
}

fn wrapped_list(items: &[String], theme: &Theme, width: f32) -> Column {
    let lines = items
        .iter()
        .map(|item| Box::new(wrapped_box(theme.body_text(item), width)) as Box<dyn Widget>)
        .collect();
    Column::new(lines).width(width).gap(spacing::TINY)
}

fn cpu_block(cpu: &Cpu, theme: &Theme, width: f32) -> Column {
    let mut parts: Vec<Box<dyn Widget>> = Vec::new();
    if let Some(model) = &cpu.model {
        parts.push(Box::new(wrapped_box(theme.body_text(model), width)));
    }
    if let Some(details) = &cpu.details {
        parts.push(Box::new(wrapped_box(supporting(theme, details), width)));
    }
    Column::new(parts).width(width).gap(spacing::TINY)
}

fn palette_bar(theme: &Theme, width: f32) -> Rectangle {
    let colors = [
        theme.bg,
        theme.surface1,
        theme.surface2,
        theme.surface3,
        theme.surface4,
        theme.fg,
        theme.accent,
        theme.success,
        theme.destructive,
    ];
    let step = (width / colors.len() as f32).floor();
    let swatches: Vec<Box<dyn Widget>> = colors
        .into_iter()
        .enumerate()
        .map(|(index, color)| {
            let swatch_width = if index + 1 == colors.len() {
                (width - step * index as f32).max(0.0)
            } else {
                step
            };
            Box::new(
                Rectangle::new()
                    .width(swatch_width)
                    .height(layout::SWATCH_HEIGHT)
                    .fill(color),
            ) as Box<dyn Widget>
        })
        .collect();
    Rectangle::new()
        .width(width)
        .height(layout::SWATCH_HEIGHT)
        .radius(theme.radius.small)
        .clip()
        .child(Row::new(swatches).width(width))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::theme::test_theme;

    fn sample_snapshot() -> Snapshot {
        Snapshot {
            user: Some("and-rs".into()),
            machine: Some("ROG Zephyrus M16".into()),
            spider: Some("  /\\_/\\\n ( o.o )".into()),
            uptime: Some("2h 23m".into()),
            meters: vec![
                Meter {
                    label: "RAM".into(),
                    subtitle: Some("4.7 / 15.3 GiB".into()),
                    fraction: 0.31,
                    tone: Tone::Normal,
                },
                Meter {
                    label: "/".into(),
                    subtitle: Some("btrfs · 232.2 / 927.9 GiB".into()),
                    fraction: 0.25,
                    tone: Tone::Normal,
                },
                Meter {
                    label: "Battery".into(),
                    subtitle: Some("Charging · 1h until full".into()),
                    fraction: 0.80,
                    tone: Tone::Positive,
                },
            ],
            cpu: Some(Cpu {
                model: Some("12th Gen Intel(R) Core(TM) i9-12900H".into()),
                details: Some("14 cores / 20 threads · 5.00 GHz".into()),
                temperature_c: Some(60),
            }),
            os: Some("NixOS 27.05 (Axolotl)".into()),
            kernel: Some("7.4.0-cachyos".into()),
            session: Some("niri · wayland".into()),
            local_ip: Some("192.168.1.10".into()),
            gpus: vec![
                "GeForce RTX 3070 Ti Mobile".into(),
                "Iris Xe Graphics".into(),
            ],
            displays: vec!["eDP-1 · 2560×1600 @ 165 Hz".into()],
        }
    }

    #[test]
    fn toggle_defers_open_until_snapshot_and_ignores_stale_loads() {
        let mut state = SystemInfo::default();
        let first = state.begin_toggle("eDP-1").unwrap();
        assert!(state.is_active("eDP-1"));
        assert!(state.open.is_none());

        // Closing cancels an in-flight load.
        assert_eq!(state.begin_toggle("eDP-1"), None);
        assert!(!state.is_active("eDP-1"));
        state.finish_load(first, Arc::new(Snapshot::default()));
        assert!(state.open.is_none());

        // Switching monitors supersedes an older load.
        let second = state.begin_toggle("eDP-1").unwrap();
        let third = state.begin_toggle("DP-1").unwrap();
        state.finish_load(second, Arc::new(Snapshot::default()));
        assert!(state.open.is_none());
        state.finish_load(third, Arc::new(Snapshot::default()));
        assert_eq!(
            state.open.as_ref().map(|open| open.monitor.as_str()),
            Some("DP-1")
        );
    }

    #[test]
    fn panel_content_measures_cleanly_at_control_center_and_narrow_widths() {
        let mut theme = test_theme();
        theme.mono_font = Some("Rec Mono Linear".into());
        let full = sample_snapshot();
        let standard_body = layout::WIDTH - padding::NORMAL * 2.0;
        for snapshot in [Snapshot::default(), full] {
            for width in [standard_body, 220.0] {
                let content = panel_content(&snapshot, &theme, width);
                assert_eq!(Widget::width(&content), Size::Fixed(width));
                assert!(fixed_height(&content) > 0.0);
            }
        }
    }
}

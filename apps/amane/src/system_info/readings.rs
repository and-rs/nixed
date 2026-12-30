use std::{
    collections::HashSet,
    env, fs,
    net::Ipv4Addr,
    path::{Path, PathBuf},
    process::Command,
};

use serde::Deserialize;

use crate::{control_center, niri};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) enum Tone {
    Normal,
    Positive,
    Warning,
}

#[derive(Debug, PartialEq)]
pub(super) struct Meter {
    pub label: String,
    pub subtitle: Option<String>,
    pub fraction: f32,
    pub tone: Tone,
}

#[derive(Debug, PartialEq, Eq)]
pub(super) struct Cpu {
    pub model: Option<String>,
    pub details: Option<String>,
    pub temperature_c: Option<i32>,
}

#[derive(Debug, Default)]
pub(super) struct Snapshot {
    pub user: Option<String>,
    pub machine: Option<String>,
    pub spider: Option<String>,
    pub uptime: Option<String>,
    pub meters: Vec<Meter>,
    pub cpu: Option<Cpu>,
    pub os: Option<String>,
    pub kernel: Option<String>,
    pub session: Option<String>,
    pub local_ip: Option<String>,
    pub gpus: Vec<String>,
    pub displays: Vec<String>,
}

impl Snapshot {
    pub fn read() -> Self {
        let mut meters = Vec::new();
        if let Some(ram) = text("/proc/meminfo").and_then(|info| memory(&info)) {
            meters.push(ram);
        }
        meters.extend(storage());
        if let Some(battery) = control_center::battery_summary() {
            let tone = if battery.level < 0.2 && !battery.charging {
                Tone::Warning
            } else if battery.charging {
                Tone::Positive
            } else {
                Tone::Normal
            };
            meters.push(Meter {
                label: "Battery".into(),
                subtitle: Some(battery.status),
                fraction: battery.level.clamp(0.0, 1.0),
                tone,
            });
        }

        Self {
            user: env_text("USER"),
            machine: text("/sys/class/dmi/id/product_name")
                .or_else(|| text("/proc/sys/kernel/hostname")),
            spider: spider(),
            uptime: text("/proc/uptime").and_then(|value| uptime(&value)),
            meters,
            cpu: cpu(),
            os: os_name(),
            kernel: text("/proc/sys/kernel/osrelease"),
            session: session(),
            local_ip: local_ip(),
            gpus: gpus(),
            displays: displays(),
        }
    }
}

fn non_empty(value: &str) -> Option<String> {
    let trimmed = value.trim();
    (!trimmed.is_empty()).then(|| trimmed.to_owned())
}

fn env_text(key: &str) -> Option<String> {
    non_empty(&env::var(key).ok()?)
}

fn text(path: impl AsRef<Path>) -> Option<String> {
    non_empty(&fs::read_to_string(path).ok()?)
}

fn entries(path: impl AsRef<Path>) -> impl Iterator<Item = PathBuf> {
    fs::read_dir(path)
        .into_iter()
        .flatten()
        .filter_map(Result::ok)
        .map(|entry| entry.path())
}

fn field<'a>(data: &'a str, key: &str) -> Option<&'a str> {
    data.lines()
        .filter_map(|line| line.split_once(':'))
        .find_map(|(name, value)| (name.trim() == key).then_some(value.trim()))
}

fn os_name() -> Option<String> {
    let release = text("/etc/os-release")?;
    release.lines().find_map(|line| {
        let value = line.strip_prefix("PRETTY_NAME=")?;
        non_empty(value.trim_matches(['"', '\'']))
    })
}

fn session() -> Option<String> {
    match (
        env_text("XDG_CURRENT_DESKTOP"),
        env_text("XDG_SESSION_TYPE"),
    ) {
        (Some(desktop), Some(kind)) => Some(format!("{desktop} · {kind}")),
        (desktop, kind) => desktop.or(kind),
    }
}

fn spider() -> Option<String> {
    let config = env::var_os("XDG_CONFIG_HOME")
        .filter(|path| !path.is_empty())
        .map(PathBuf::from)
        .or_else(|| env::var_os("HOME").map(|home| PathBuf::from(home).join(".config")))?;
    let art = fs::read_to_string(config.join("fastfetch/spider2.txt")).ok()?;
    let trimmed = art.trim_end_matches(['\r', '\n']);
    (!trimmed.trim().is_empty()).then(|| trimmed.to_owned())
}

fn uptime(data: &str) -> Option<String> {
    let seconds: u64 = data
        .split_whitespace()
        .next()?
        .split('.')
        .next()?
        .parse()
        .ok()?;
    let days = seconds / 86_400;
    let hours = seconds / 3_600 % 24;
    let minutes = seconds / 60 % 60;
    Some(match (days, hours, minutes) {
        (0, 0, 0) => "<1m".into(),
        (0, 0, _) => format!("{minutes}m"),
        (0, _, _) => format!("{hours}h {minutes}m"),
        _ => format!("{days}d {hours}h {minutes}m"),
    })
}

fn memory(data: &str) -> Option<Meter> {
    let kib = |key| {
        let (amount, unit) = field(data, key)?.split_once(' ')?;
        (unit.trim() == "kB").then_some(())?;
        amount.parse::<u64>().ok()?.checked_mul(1024)
    };
    let total = kib("MemTotal")?;
    let used = total.checked_sub(kib("MemAvailable")?)?;
    usage_meter("RAM".into(), None, used, total)
}

fn usage_meter(label: String, prefix: Option<&str>, used: u64, total: u64) -> Option<Meter> {
    const GIB: f64 = (1024 * 1024 * 1024) as f64;
    if total == 0 {
        return None;
    }
    let fraction = (used as f64 / total as f64).clamp(0.0, 1.0) as f32;
    let tone = if fraction >= 0.85 {
        Tone::Warning
    } else {
        Tone::Normal
    };
    let capacity = format!("{:.1} / {:.1} GiB", used as f64 / GIB, total as f64 / GIB);
    let subtitle = match prefix {
        Some(prefix) => format!("{prefix} · {capacity}"),
        None => capacity,
    };
    Some(Meter {
        label,
        subtitle: Some(subtitle),
        fraction,
        tone,
    })
}

fn cpu() -> Option<Cpu> {
    let info = text("/proc/cpuinfo").unwrap_or_default();
    let model = field(&info, "model name").and_then(non_empty);
    let processors: Vec<_> = info
        .split("\n\n")
        .filter(|entry| field(entry, "processor").is_some())
        .collect();
    let cores: HashSet<_> = processors
        .iter()
        .filter_map(|entry| Some((field(entry, "physical id")?, field(entry, "core id")?)))
        .collect();
    let mut details = Vec::new();
    if !processors.is_empty() {
        if cores.is_empty() {
            details.push(format!("{} threads", processors.len()));
        } else {
            details.push(format!(
                "{} cores / {} threads",
                cores.len(),
                processors.len()
            ));
        }
    }
    if let Some(khz) = entries("/sys/devices/system/cpu/cpufreq")
        .filter_map(|path| text(path.join("cpuinfo_max_freq"))?.parse::<u64>().ok())
        .filter(|&freq| freq > 0)
        .max()
    {
        details.push(format!("{:.2} GHz", khz as f64 / 1_000_000.0));
    }
    let details = (!details.is_empty()).then(|| details.join(" · "));
    let temperature_c = cpu_temperature().map(|millidegrees| (millidegrees + 500) / 1000);
    (model.is_some() || details.is_some() || temperature_c.is_some()).then_some(Cpu {
        model,
        details,
        temperature_c,
    })
}

fn cpu_temperature() -> Option<i32> {
    entries("/sys/class/hwmon")
        .filter(|path| {
            matches!(
                text(path.join("name")).as_deref(),
                Some("coretemp" | "k10temp" | "zenpower" | "cpu_thermal")
            )
        })
        .flat_map(entries)
        .filter(|path| {
            path.file_name()
                .and_then(|name| name.to_str())
                .is_some_and(|name| name.starts_with("temp") && name.ends_with("_input"))
        })
        .filter_map(|path| text(path)?.parse::<i32>().ok())
        .filter(|temp| (-40_000..=150_000).contains(temp))
        .max()
}

fn gpus() -> Vec<String> {
    let database = text(option_env!("AMANE_PCI_IDS").unwrap_or("/usr/share/hwdata/pci.ids"));
    let mut cards: Vec<_> = entries("/sys/class/drm")
        .filter(|path| {
            path.file_name()
                .and_then(|name| name.to_str())
                .and_then(|name| name.strip_prefix("card"))
                .is_some_and(|index| index.parse::<u32>().is_ok())
        })
        .collect();
    cards.sort();
    cards
        .into_iter()
        .filter_map(|card| {
            let vendor = text(card.join("device/vendor"))?;
            let device = text(card.join("device/device"))?;
            let vendor = vendor.strip_prefix("0x")?;
            let device = device.strip_prefix("0x")?;
            let name = database
                .as_deref()
                .and_then(|ids| pci_device(ids, vendor, device));
            Some(name.map_or_else(|| format!("PCI {vendor}:{device}"), str::to_owned))
        })
        .collect()
}

fn pci_device<'a>(database: &'a str, vendor: &str, device: &str) -> Option<&'a str> {
    database
        .lines()
        .skip_while(|line| {
            line.split_whitespace().next() != Some(vendor) || line.starts_with(char::is_whitespace)
        })
        .skip(1)
        .take_while(|line| line.starts_with('\t') || line.starts_with('#') || line.is_empty())
        .filter_map(|line| line.strip_prefix('\t'))
        .filter(|line| !line.starts_with('\t'))
        .find_map(|line| {
            let (id, name) = line.split_once(char::is_whitespace)?;
            (id == device && !name.trim().is_empty()).then_some(name.trim())
        })
}

fn displays() -> Vec<String> {
    let Ok(mut outputs) = niri::outputs() else {
        return Vec::new();
    };
    outputs.sort_by(|a, b| a.name.cmp(&b.name));
    outputs
        .iter()
        .filter_map(|output| {
            let mode = output.modes.get(output.current_mode?)?;
            Some(format!(
                "{} · {}×{} @ {:.0} Hz",
                output.name,
                mode.width,
                mode.height,
                f64::from(mode.refresh_rate) / 1000.0
            ))
        })
        .collect()
}

#[derive(Deserialize)]
struct Interface {
    #[serde(default)]
    addr_info: Vec<Address>,
}

#[derive(Deserialize)]
struct Address {
    local: Ipv4Addr,
}

fn local_ip() -> Option<String> {
    let output = Command::new("ip")
        .args(["-j", "-4", "address", "show", "up", "scope", "global"])
        .output()
        .ok()?;
    if !output.status.success() {
        return None;
    }
    let interfaces: Vec<Interface> = serde_json::from_slice(&output.stdout).ok()?;
    let addresses: Vec<_> = interfaces
        .iter()
        .flat_map(|interface| &interface.addr_info)
        .map(|address| address.local.to_string())
        .collect();
    (!addresses.is_empty()).then(|| addresses.join(", "))
}

fn storage() -> Vec<Meter> {
    let info = text("/proc/self/mountinfo").unwrap_or_default();
    let mut mounts: Vec<_> = info.lines().filter_map(mount).collect();
    mounts.sort_by_key(|(_, target, _)| (target.matches('/').count(), *target));
    let mut devices = HashSet::new();
    mounts
        .into_iter()
        .filter_map(|(device, target, fs_type)| {
            let target = target
                .replace("\\040", " ")
                .replace("\\011", "\t")
                .replace("\\012", "\n")
                .replace("\\134", "\\");
            if devices.contains(device) {
                return None;
            }
            let stat = rustix::fs::statvfs(target.as_str()).ok()?;
            let total = stat.f_blocks.checked_mul(stat.f_frsize)?;
            let used = stat
                .f_blocks
                .checked_sub(stat.f_bfree)?
                .checked_mul(stat.f_frsize)?;
            let meter = usage_meter(target, Some(fs_type), used, total)?;
            devices.insert(device);
            Some(meter)
        })
        .collect()
}

fn mount(line: &str) -> Option<(&str, &str, &str)> {
    let (metadata, filesystem) = line.split_once(" - ")?;
    let target = metadata.split_whitespace().nth(4)?;
    let mut fields = filesystem.split_whitespace();
    let fs_type = fields.next()?;
    let device = fields.next()?;
    (target == "/" || device.starts_with("/dev/")).then_some((device, target, fs_type))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn memory_uses_available_and_handles_invalid_readings() {
        let meter = memory("MemTotal: 2097152 kB\nMemAvailable: 1048576 kB").unwrap();
        assert_eq!(meter.label, "RAM");
        assert_eq!(meter.subtitle.as_deref(), Some("1.0 / 2.0 GiB"));
        assert!((meter.fraction - 0.5).abs() < 1e-6);
        assert_eq!(meter.tone, Tone::Normal);

        let full = memory("MemTotal: 1000000 kB\nMemAvailable: 100000 kB").unwrap();
        assert_eq!(full.tone, Tone::Warning);

        assert_eq!(memory("MemTotal: 1024 kB\nMemAvailable: 2048 kB"), None);
        assert_eq!(memory("MemTotal: invalid\nMemFree: 511 kB"), None);
    }

    #[test]
    fn uptime_formats_days_and_rejects_invalid_readings() {
        assert_eq!(uptime("90061.40 820.0").as_deref(), Some("1d 1h 1m"));
        assert_eq!(uptime("no data"), None);
    }

    #[test]
    fn pci_lookup_respects_vendor_and_skips_subsystem_entries() {
        let ids = "1234  Vendor\n\t0001  Device\n\t\t1111 2222  Subsystem\n5678  Other\n\t0002  Other device";
        assert_eq!(pci_device(ids, "1234", "0001"), Some("Device"));
        assert_eq!(pci_device(ids, "1234", "0002"), None);
        assert_eq!(pci_device(ids, "1234", "1111"), None);
    }

    #[test]
    fn mount_parser_keeps_local_volumes_and_ignores_pseudofs() {
        assert_eq!(
            mount("22 1 8:0 / /a\\040b rw shared:1 - ext4 /dev/sda rw"),
            Some(("/dev/sda", "/a\\040b", "ext4"))
        );
        assert_eq!(mount("27 1 0:2 / /proc rw - proc proc rw"), None);
        assert_eq!(mount("missing separator"), None);
    }
}

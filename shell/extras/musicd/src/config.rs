//! Where things are kept: ~/.config/caelestia/music/
//!
//!   settings.json   { "server"?: url, "focus"?: player_id,
//!                     "speaker": { "enabled": bool, "name"?: str, "volume", "muted" } }
//!   token           the Music Assistant token (0600)
//!   sendspin.key    this computer's Sendspin identity, an X25519 private key (0600)
//!
//! The Home Assistant instances are the shell's (../home-assistant.json): the
//! first one's host is where Music Assistant is looked for first.

use std::fs;
use std::io::Write;
use std::os::unix::fs::{OpenOptionsExt, PermissionsExt};
use std::path::PathBuf;

use serde_json::{Value, json};

pub fn config_dir() -> PathBuf {
    let base = std::env::var_os("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| home().join(".config"));
    base.join("caelestia")
}

pub fn dir() -> PathBuf {
    config_dir().join("music")
}

pub fn runtime_dir() -> PathBuf {
    std::env::var_os("XDG_RUNTIME_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from(format!("/run/user/{}", unsafe { libc::getuid() })))
        .join("caelestia")
}

pub fn socket_path() -> PathBuf {
    runtime_dir().join("music.sock")
}

fn home() -> PathBuf {
    std::env::var_os("HOME")
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from("/"))
}

pub fn hostname() -> String {
    fs::read_to_string("/etc/hostname")
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "this computer".into())
}

pub fn load_settings() -> Value {
    fs::read_to_string(dir().join("settings.json"))
        .ok()
        .and_then(|s| serde_json::from_str(&s).ok())
        .filter(Value::is_object)
        .unwrap_or_else(|| json!({}))
}

pub fn save_settings(v: &Value) {
    let _ = fs::create_dir_all(dir());
    let path = dir().join("settings.json");
    let tmp = path.with_extension("json.tmp");
    if fs::write(&tmp, serde_json::to_string_pretty(v).unwrap_or_default()).is_ok() {
        let _ = fs::rename(tmp, path);
    }
}

/// A secret file: written 0600, through a temporary file so it's never half there
pub fn write_secret(name: &str, data: &[u8]) -> std::io::Result<()> {
    fs::create_dir_all(dir())?;
    let _ = fs::set_permissions(dir(), fs::Permissions::from_mode(0o700));
    let path = dir().join(name);
    let tmp = dir().join(format!(".{name}.tmp"));
    let mut f = fs::OpenOptions::new()
        .write(true)
        .create(true)
        .truncate(true)
        .mode(0o600)
        .open(&tmp)?;
    f.write_all(data)?;
    f.sync_all()?;
    fs::rename(tmp, path)
}

pub fn read_secret(name: &str) -> Option<Vec<u8>> {
    fs::read(dir().join(name)).ok().filter(|d| !d.is_empty())
}

pub fn remove_secret(name: &str) {
    let _ = fs::remove_file(dir().join(name));
}

pub fn token() -> Option<String> {
    read_secret("token")
        .and_then(|d| String::from_utf8(d).ok())
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
}

/// The host of the shell's first Home Assistant instance, if there is one
pub fn ha_host() -> Option<String> {
    let text = fs::read_to_string(config_dir().join("home-assistant.json")).ok()?;
    let v: Value = serde_json::from_str(&text).ok()?;
    let url = v["instances"].as_array()?.first()?["url"]
        .as_str()?
        .to_string();
    host_of(&url)
}

/// "http://10.0.0.2:8123/x" -> "10.0.0.2"
pub fn host_of(url: &str) -> Option<String> {
    let rest = url.split("://").nth(1).unwrap_or(url);
    let hostport = rest.split('/').next()?;
    let host = if let Some(stripped) = hostport.strip_prefix('[') {
        stripped.split(']').next()?.to_string()
    } else {
        hostport
            .rsplit_once(':')
            .map(|(h, _)| h)
            .unwrap_or(hostport)
            .to_string()
    };
    (!host.is_empty()).then_some(host)
}

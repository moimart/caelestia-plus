//! The chosen Music Assistant player over MPRIS
//! (org.mpris.MediaPlayer2.caelestia_music), so the shell's media widgets,
//! media keys and lock screen show it and control it.
//!
//! The player is the one picked in the window ("focus"); without one, this
//! computer's speaker when it's playing, or else whichever player is playing.
//! The name is only on the bus while that player has something to play.

use std::collections::HashMap;
use std::sync::{Arc, Mutex};

use serde_json::{Value, json};
use zbus::object_server::SignalEmitter;
use zbus::zvariant::{ObjectPath, OwnedValue, Value as ZValue};
use zbus::{connection, interface};

use crate::hub::Hub;
use crate::ma::Ma;

const NAME: &str = "org.mpris.MediaPlayer2.caelestia_music";
const PATH: &str = "/org/mpris/MediaPlayer2";

#[derive(Clone, Default, PartialEq)]
struct View {
    player: String,
    status: String,
    title: String,
    artist: String,
    album: String,
    art: String,
    uri: String,
    length: i64,
    /// Position (µs) at `at` (seconds since the epoch); moves on while playing
    position: i64,
    at: f64,
    volume: f64,
}

type Shared = Arc<Mutex<View>>;

fn now() -> f64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs_f64())
        .unwrap_or(0.0)
}

pub fn start(hub: Arc<Hub>, ma: Ma) {
    tokio::spawn(async move {
        if let Err(e) = run(hub, ma).await {
            eprintln!("caelestia-musicd: MPRIS: {e}");
        }
    });
}

/// The player MPRIS shows, and what it's playing
fn view(hub: &Hub) -> Option<View> {
    let s = hub.lock();
    let focus = s.settings["focus"].as_str().unwrap_or("");
    let sendspin = s.speaker["playerId"].as_str().unwrap_or("");
    // Music Assistant shows the Sendspin player through another that plays on it
    let speaker = s
        .players
        .values()
        .find(|p| {
            p["hide_in_ui"].as_bool() != Some(true)
                && p["output_protocols"]
                    .as_array()
                    .is_some_and(|o| o.iter().any(|o| o["output_protocol_id"] == sendspin))
        })
        .and_then(|p| p["player_id"].as_str())
        .unwrap_or(sendspin);
    let has_media =
        |p: &&Value| p["current_media"].is_object() && p["available"].as_bool() != Some(false);
    let playing = |p: &&Value| p["playback_state"] == "playing";
    let player = s
        .players
        .get(focus)
        .filter(has_media)
        .or_else(|| s.players.get(speaker).filter(has_media).filter(playing))
        .or_else(|| {
            s.players
                .values()
                .filter(|p| p["hide_in_ui"].as_bool() != Some(true))
                .find(|p| has_media(p) && playing(p))
        })?;
    let m = &player["current_media"];
    let status = match player["playback_state"].as_str() {
        Some("playing") => "Playing",
        Some("paused") => "Paused",
        _ => "Stopped",
    };
    let image = m["image_url"].as_str().unwrap_or("");
    let art = if image.starts_with('/') {
        let base = s.status["server"]["url"].as_str().unwrap_or("");
        format!("{base}{image}")
    } else {
        image.to_string()
    };
    Some(View {
        player: player["player_id"].as_str().unwrap_or("").into(),
        status: status.into(),
        title: m["title"].as_str().unwrap_or("").into(),
        artist: m["artist"].as_str().unwrap_or("").into(),
        album: m["album"].as_str().unwrap_or("").into(),
        art,
        uri: m["uri"].as_str().unwrap_or("").into(),
        length: (m["duration"].as_f64().unwrap_or(0.0) * 1e6) as i64,
        position: (m["elapsed_time"].as_f64().unwrap_or(0.0) * 1e6) as i64,
        at: m["elapsed_time_last_updated"].as_f64().unwrap_or_else(now),
        volume: player["volume_level"].as_f64().unwrap_or(0.0) / 100.0,
    })
}

async fn run(hub: Arc<Hub>, ma: Ma) -> zbus::Result<()> {
    let shared: Shared = Arc::new(Mutex::new(View::default()));
    let conn = connection::Builder::session()?
        .serve_at(PATH, Root)?
        .serve_at(
            PATH,
            Player {
                view: shared.clone(),
                ma,
            },
        )?
        .build()
        .await?;
    let iface = conn.object_server().interface::<_, Player>(PATH).await?;

    let mut changed = hub.changed.subscribe();
    let mut owned = false;
    loop {
        let next = view(&hub);
        let differs = {
            let mut cur = shared.lock().unwrap_or_else(|e| e.into_inner());
            let new = next.clone().unwrap_or_default();
            let differs = *cur != new;
            *cur = new;
            differs
        };
        match (next.is_some(), owned) {
            (true, false) => owned = conn.request_name(NAME).await.is_ok(),
            (false, true) => {
                let _ = conn.release_name(NAME).await;
                owned = false;
            }
            _ => {}
        }
        if differs && owned {
            let p = iface.get().await;
            let e = iface.signal_emitter();
            let _ = p.playback_status_changed(e).await;
            let _ = p.metadata_changed(e).await;
            let _ = p.volume_changed(e).await;
            let _ = p.can_play_changed(e).await;
            let _ = p.can_go_next_changed(e).await;
            let _ = p.can_seek_changed(e).await;
            let _ = Player::seeked(e, Player::pos(&p.get())).await;
        }
        if changed.changed().await.is_err() {
            return Ok(());
        }
    }
}

struct Root;

#[interface(name = "org.mpris.MediaPlayer2")]
impl Root {
    fn raise(&self) {
        let _ = std::process::Command::new("caelestia-music").spawn();
    }
    fn quit(&self) {}
    #[zbus(property)]
    fn can_quit(&self) -> bool {
        false
    }
    #[zbus(property)]
    fn can_raise(&self) -> bool {
        true
    }
    #[zbus(property)]
    fn has_track_list(&self) -> bool {
        false
    }
    #[zbus(property)]
    fn identity(&self) -> &str {
        "Music Assistant"
    }
    #[zbus(property)]
    fn desktop_entry(&self) -> &str {
        "caelestia-music"
    }
    #[zbus(property)]
    fn supported_uri_schemes(&self) -> Vec<String> {
        vec![]
    }
    #[zbus(property)]
    fn supported_mime_types(&self) -> Vec<String> {
        vec![]
    }
}

struct Player {
    view: Shared,
    ma: Ma,
}

impl Player {
    fn get(&self) -> View {
        self.view.lock().unwrap_or_else(|e| e.into_inner()).clone()
    }

    async fn cmd(&self, cmd: &str, extra: Value) {
        let v = self.get();
        if v.player.is_empty() {
            return;
        }
        let mut args = json!({ "player_id": v.player });
        if let (Some(a), Some(e)) = (args.as_object_mut(), extra.as_object()) {
            a.extend(e.clone());
        }
        let _ = self.ma.request(&format!("players/cmd/{cmd}"), args).await;
    }

    fn pos(v: &View) -> i64 {
        let mut p = v.position;
        if v.status == "Playing" {
            p += ((now() - v.at) * 1e6) as i64;
        }
        if v.length > 0 {
            p.clamp(0, v.length)
        } else {
            p.max(0)
        }
    }
}

#[interface(name = "org.mpris.MediaPlayer2.Player")]
impl Player {
    async fn play(&self) {
        self.cmd("play", json!({})).await
    }
    async fn pause(&self) {
        self.cmd("pause", json!({})).await
    }
    async fn play_pause(&self) {
        self.cmd("play_pause", json!({})).await
    }
    async fn stop(&self) {
        self.cmd("stop", json!({})).await
    }
    async fn next(&self) {
        self.cmd("next", json!({})).await
    }
    async fn previous(&self) {
        self.cmd("previous", json!({})).await
    }
    async fn seek(&self, offset: i64) {
        let p = (Self::pos(&self.get()) + offset).max(0);
        self.cmd("seek", json!({ "position": p / 1_000_000 })).await
    }
    async fn set_position(&self, _track: ObjectPath<'_>, position: i64) {
        self.cmd("seek", json!({ "position": position.max(0) / 1_000_000 }))
            .await
    }
    fn open_uri(&self, _uri: &str) {}

    #[zbus(signal)]
    async fn seeked(emitter: &SignalEmitter<'_>, position: i64) -> zbus::Result<()>;

    #[zbus(property)]
    fn playback_status(&self) -> String {
        let s = self.get().status;
        if s.is_empty() { "Stopped".into() } else { s }
    }
    #[zbus(property)]
    fn rate(&self) -> f64 {
        1.0
    }
    #[zbus(property)]
    fn minimum_rate(&self) -> f64 {
        1.0
    }
    #[zbus(property)]
    fn maximum_rate(&self) -> f64 {
        1.0
    }
    #[zbus(property)]
    fn metadata(&self) -> HashMap<String, OwnedValue> {
        let v = self.get();
        let mut m = HashMap::new();
        let put = |m: &mut HashMap<String, OwnedValue>, k: &str, val: ZValue<'_>| {
            if let Ok(o) = OwnedValue::try_from(val) {
                m.insert(k.into(), o);
            }
        };
        // A D-Bus path can only hold [A-Za-z0-9_]: the URI's hash stands for it
        let id = if v.uri.is_empty() {
            "/org/mpris/MediaPlayer2/TrackList/NoTrack".to_string()
        } else {
            use std::hash::{Hash, Hasher};
            let mut h = std::collections::hash_map::DefaultHasher::new();
            v.uri.hash(&mut h);
            format!("/org/caelestia/music/track/t{:x}", h.finish())
        };
        if let Ok(p) = ObjectPath::try_from(id.as_str()) {
            put(&mut m, "mpris:trackid", ZValue::ObjectPath(p));
        }
        put(&mut m, "xesam:title", ZValue::from(v.title.as_str()));
        if !v.artist.is_empty() {
            put(
                &mut m,
                "xesam:artist",
                ZValue::from(vec![v.artist.as_str()]),
            );
        }
        if !v.album.is_empty() {
            put(&mut m, "xesam:album", ZValue::from(v.album.as_str()));
        }
        if !v.art.is_empty() {
            put(&mut m, "mpris:artUrl", ZValue::from(v.art.as_str()));
        }
        if v.length > 0 {
            put(&mut m, "mpris:length", ZValue::from(v.length));
        }
        m
    }
    #[zbus(property)]
    fn volume(&self) -> f64 {
        self.get().volume
    }
    #[zbus(property)]
    async fn set_volume(&self, volume: f64) {
        let level = (volume.clamp(0.0, 1.0) * 100.0).round() as i64;
        self.cmd("volume_set", json!({ "volume_level": level }))
            .await
    }
    #[zbus(property(emits_changed_signal = "false"))]
    fn position(&self) -> i64 {
        Self::pos(&self.get())
    }
    #[zbus(property)]
    fn can_go_next(&self) -> bool {
        !self.get().player.is_empty()
    }
    #[zbus(property)]
    fn can_go_previous(&self) -> bool {
        !self.get().player.is_empty()
    }
    #[zbus(property)]
    fn can_play(&self) -> bool {
        !self.get().player.is_empty()
    }
    #[zbus(property)]
    fn can_pause(&self) -> bool {
        !self.get().player.is_empty()
    }
    #[zbus(property)]
    fn can_seek(&self) -> bool {
        self.get().length > 0
    }
    #[zbus(property)]
    fn can_control(&self) -> bool {
        true
    }
}

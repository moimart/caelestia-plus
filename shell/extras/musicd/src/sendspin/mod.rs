//! This computer as a Music Assistant speaker, over Sendspin
//! (https://github.com/Sendspin/spec).
//!
//! It dials the server's Sendspin endpoint and does the encrypted handshake
//! (Noise KKpsk2, this computer the responder). Without a pairing it keys the
//! session with the spec's public Sentinel PSK and offers unpaired access:
//! Music Assistant approves a device that does on its own, as a guest that
//! can only play. Then it takes the player role: clock sync, and timestamped
//! PCM played through PipeWire (audio.rs) on the server's timeline.

mod audio;
mod clock;
mod noise;

use std::sync::{Arc, Mutex};
use std::time::Duration;

use anyhow::{Result, anyhow, bail};
use futures_util::{SinkExt, StreamExt};
use serde_json::{Value, json};
use tokio::sync::Mutex as AsyncMutex;
use tokio_tungstenite::tungstenite::Message;

use crate::discovery::{self, Server};
use crate::hub::Hub;
use audio::Shared;
use clock::now_us;

static STOP: AsyncMutex<Option<tokio::sync::oneshot::Sender<()>>> = AsyncMutex::const_new(None);

pub fn start(hub: Arc<Hub>) {
    tokio::spawn(supervise(hub));
}

/// Says goodbye to the server before the daemon exits
pub async fn stop() {
    if let Some(tx) = STOP.lock().await.take() {
        let _ = tx.send(());
        tokio::time::sleep(Duration::from_millis(200)).await;
    }
}

fn settings(hub: &Hub) -> (bool, String, u8, bool, i64) {
    let s = hub.setting("speaker");
    let name = s["name"]
        .as_str()
        .filter(|n| !n.is_empty())
        .map(String::from)
        .unwrap_or_else(|| default_name());
    (
        s["enabled"].as_bool().unwrap_or(true),
        name,
        s["volume"].as_u64().unwrap_or(100).min(100) as u8,
        s["muted"].as_bool().unwrap_or(false),
        s["outputDelay"].as_i64().unwrap_or(0).clamp(0, 5000),
    )
}

fn default_name() -> String {
    let host = crate::config::hostname();
    let mut c = host.chars();
    match c.next() {
        Some(f) => f.to_uppercase().collect::<String>() + c.as_str(),
        None => "Caelestia".into(),
    }
}

async fn supervise(hub: Arc<Hub>) {
    let mut pause = 2u64;
    loop {
        let (enabled, name, ..) = settings(&hub);
        hub.update_speaker(|s| {
            s.insert("enabled".into(), json!(enabled));
            s.insert("name".into(), json!(name));
        });
        if !enabled {
            hub.update_speaker(|s| {
                s.insert("state".into(), json!("off"));
                s.remove("error");
            });
            hub.speaker_changed.notified().await;
            continue;
        }
        let server = hub.lock().status["server"].clone();
        let Some(url) = server["url"].as_str().map(String::from) else {
            hub.update_speaker(|s| {
                s.insert("state".into(), json!("waiting"));
            });
            tokio::select! {
                _ = tokio::time::sleep(Duration::from_secs(3)) => {}
                _ = hub.speaker_changed.notified() => {}
            }
            continue;
        };
        let ws_url = discovery::sendspin_url(&Server { url, info: server }).await;
        hub.update_speaker(|s| {
            s.insert("state".into(), json!("connecting"));
        });

        let (stop_tx, stop_rx) = tokio::sync::oneshot::channel();
        *STOP.lock().await = Some(stop_tx);
        let result = session(&hub, &ws_url, stop_rx).await;
        match result {
            Ok(()) => pause = 2,
            Err(e) => {
                hub.update_speaker(|s| {
                    s.insert("state".into(), json!("error"));
                    s.insert("error".into(), json!(e.to_string()));
                });
                tokio::select! {
                    _ = tokio::time::sleep(Duration::from_secs(pause)) => {}
                    _ = hub.speaker_changed.notified() => {}
                }
                pause = (pause * 2).min(60);
            }
        }
    }
}

type Ws =
    tokio_tungstenite::WebSocketStream<tokio_tungstenite::MaybeTlsStream<tokio::net::TcpStream>>;

struct Conn {
    ws: Ws,
    noise: noise::Transport,
}

impl Conn {
    async fn send(&mut self, v: Value) -> Result<()> {
        let mut plain = vec![0u8];
        plain.extend_from_slice(v.to_string().as_bytes());
        for frame in self.noise.encrypt(&plain)? {
            self.ws.send(Message::binary(frame)).await?;
        }
        Ok(())
    }
}

/// Time sync: bursts of 8 round trips, a burst every few seconds
struct Sync {
    left: u32,
    waiting: Option<i64>,
    best: Option<(i64, i64, i64)>,
    next_burst: tokio::time::Instant,
}

async fn session(
    hub: &Arc<Hub>,
    url: &str,
    mut stop: tokio::sync::oneshot::Receiver<()>,
) -> Result<()> {
    let (ws, _) = tokio::time::timeout(
        Duration::from_secs(10),
        tokio_tungstenite::connect_async(url),
    )
    .await
    .map_err(|_| anyhow!("timed out connecting to {url}"))??;
    let identity = noise::Identity::load()?;
    let (ws, transport) = noise::handshake(ws, &identity).await?;
    let mut conn = Conn {
        ws,
        noise: transport,
    };
    let client_id = identity.peer_id();

    let shared = Arc::new(Mutex::new(Shared::new()));
    let (_, name, mut volume, mut muted, mut delay) = settings(hub);
    let set_gain = |shared: &Mutex<Shared>, volume: u8, muted: bool, delay: i64| {
        let mut s = shared.lock().unwrap_or_else(|e| e.into_inner());
        s.gain = if muted {
            0.0
        } else {
            (volume as f32 / 100.0).powf(1.5)
        };
        s.output_delay = delay * 1000;
    };
    set_gain(&shared, volume, muted, delay);

    let mut output: Option<audio::Output> = None;
    let mut ending = false;
    let mut active = false;
    let mut state_sent = false;
    let mut sync = Sync {
        left: 0,
        waiting: None,
        best: None,
        next_burst: tokio::time::Instant::now(),
    };
    let mut tick = tokio::time::interval(Duration::from_millis(250));
    let mut reasm: Option<(u8, Vec<u8>)> = None;

    hub.update_speaker(|s| {
        s.insert("state".into(), json!("ready"));
        s.insert("playerId".into(), json!(client_id));
        s.insert("volume".into(), json!(volume));
        s.insert("muted".into(), json!(muted));
        s.remove("error");
    });

    let player_state = |volume: u8, muted: bool, delay: i64| {
        json!({ "type": "client/state", "payload": {
            "available": true,
            "player": {
                "volume": volume, "muted": muted,
                "output_delay_ms": delay,
                "required_lead_time_ms": 150,
                "min_buffer_ms": 100,
                "supported_commands": ["volume", "mute", "set_output_delay"],
            }
        }})
    };

    loop {
        tokio::select! {
            _ = &mut stop => {
                let _ = conn.send(json!({ "type": "client/goodbye", "payload": { "reason": "shutdown" } })).await;
                let _ = conn.ws.close(None).await;
                return Ok(());
            }
            _ = hub.speaker_changed.notified() => {
                let (enabled, new_name, ..) = settings(hub);
                if !enabled || new_name != name {
                    let reason = if enabled { "restart" } else { "user_request" };
                    let _ = conn.send(json!({ "type": "client/goodbye", "payload": { "reason": reason } })).await;
                    let _ = conn.ws.close(None).await;
                    return Ok(());
                }
            }
            _ = tick.tick() => {
                // A burst of time requests, one after another
                let now = tokio::time::Instant::now();
                if active && sync.left == 0 && sync.waiting.is_none() && now >= sync.next_burst {
                    sync.left = 8;
                    sync.best = None;
                }
                if let Some(sent) = sync.waiting {
                    if now_us() - sent > 500_000 {
                        sync.waiting = None;
                    }
                }
                if sync.left > 0 && sync.waiting.is_none() {
                    let t = now_us();
                    sync.waiting = Some(t);
                    conn.send(json!({ "type": "client/time", "payload": { "client_transmitted": t } })).await?;
                }
                if ending && shared.lock().unwrap_or_else(|e| e.into_inner()).is_empty() {
                    output = None;
                    ending = false;
                }
                let playing = output.is_some() && shared.lock().unwrap_or_else(|e| e.into_inner()).playing;
                let state = if playing { "playing" } else { "ready" };
                if hub.lock().speaker["state"].as_str() != Some(state) {
                    hub.update_speaker(|s| { s.insert("state".into(), json!(state)); });
                }
            }
            msg = conn.ws.next() => {
                let data = match msg {
                    Some(Ok(Message::Binary(b))) => b,
                    Some(Ok(Message::Close(_))) | None => bail!("the server closed the connection"),
                    Some(Ok(_)) => continue,
                    Some(Err(e)) => return Err(e.into()),
                };
                let received = now_us();
                let plain = conn.noise.decrypt(&data)?;
                let Some((kind, body)) = noise::defragment(&mut reasm, plain)? else { continue };
                match kind {
                    0 => {
                        let msg: Value = serde_json::from_slice(&body)?;
                        if debug() && msg["type"] != "server/time" {
                            eprintln!("sendspin <- {msg}");
                        }
                        let payload = &msg["payload"];
                        match msg["type"].as_str().unwrap_or("") {
                            "server/hello" => {
                                conn.send(hello(&name)).await?;
                            }
                            "server/activate" => {
                                let roles = payload["active_roles"].as_array().cloned().unwrap_or_default();
                                active = roles.iter().any(|r| r == "player@v1");
                                if !active {
                                    hub.update_speaker(|s| { s.insert("state".into(), json!("waiting")); });
                                }
                                state_sent = false;
                                sync.next_burst = tokio::time::Instant::now();
                            }
                            "server/time" => {
                                let t1 = payload["client_transmitted"].as_i64().unwrap_or(0);
                                if sync.waiting == Some(t1) {
                                    sync.waiting = None;
                                    sync.left = sync.left.saturating_sub(1);
                                    let t2 = payload["server_received"].as_i64().unwrap_or(0);
                                    let t3 = payload["server_transmitted"].as_i64().unwrap_or(0);
                                    let (m, e) = clock::measure(t1, t2, t3, received);
                                    if e > 0 && sync.best.is_none_or(|b| e < b.1) {
                                        sync.best = Some((m, e, received));
                                    }
                                    if sync.left == 0 {
                                        if let Some((m, e, t)) = sync.best {
                                            shared.lock().unwrap_or_else(|e| e.into_inner()).clock.update(m, e, t);
                                        }
                                        let count = shared.lock().unwrap_or_else(|e| e.into_inner()).clock.count;
                                        // Quickly at first, then every few seconds
                                        let gap = if count < 5 { 1 } else { 5 };
                                        sync.next_burst = tokio::time::Instant::now() + Duration::from_secs(gap);
                                        if active && !state_sent && count >= 1 {
                                            conn.send(player_state(volume, muted, delay)).await?;
                                            state_sent = true;
                                        }
                                    }
                                }
                            }
                            "server/command" => {
                                let p = &payload["player"];
                                match p["command"].as_str().unwrap_or("") {
                                    "volume" => volume = p["volume"].as_u64().unwrap_or(volume as u64).min(100) as u8,
                                    "mute" => muted = p["mute"].as_bool().unwrap_or(muted),
                                    "set_output_delay" => delay = p["output_delay_ms"].as_i64().unwrap_or(delay).clamp(0, 5000),
                                    _ => continue,
                                }
                                set_gain(&shared, volume, muted, delay);
                                let mut speaker = hub.setting("speaker");
                                if !speaker.is_object() { speaker = json!({}); }
                                speaker["volume"] = json!(volume);
                                speaker["muted"] = json!(muted);
                                speaker["outputDelay"] = json!(delay);
                                hub.set_setting("speaker", speaker);
                                hub.update_speaker(|s| {
                                    s.insert("volume".into(), json!(volume));
                                    s.insert("muted".into(), json!(muted));
                                });
                                if state_sent {
                                    conn.send(player_state(volume, muted, delay)).await?;
                                }
                            }
                            "stream/start" if payload.get("player").is_some() => {
                                let p = &payload["player"];
                                let codec = p["codec"].as_str().unwrap_or("");
                                if codec != "pcm" || p["sample_rate"] != audio::RATE || p["channels"] != audio::CHANNELS {
                                    bail!("the server sent a format this player didn't ask for ({p})");
                                }
                                FORMAT.store(p["bit_depth"].as_u64().unwrap_or(16) as u8, std::sync::atomic::Ordering::Relaxed);
                                ending = false;
                                if output.is_none() {
                                    shared.lock().unwrap_or_else(|e| e.into_inner()).clear(None);
                                    output = Some(audio::start(shared.clone(), name.clone())?);
                                }
                            }
                            "stream/clear" => {
                                let from = payload["from_timestamp"].as_i64();
                                shared.lock().unwrap_or_else(|e| e.into_inner()).clear(from);
                            }
                            "stream/end" => {
                                // Let what's buffered finish
                                ending = true;
                            }
                            _ => {}
                        }
                    }
                    4 if body.len() >= 12 => {
                        if output.is_none() { continue; }
                        let ts = i64::from_be_bytes(body[0..8].try_into().unwrap());
                        let samples = decode_pcm(&body[12..], FORMAT.load(std::sync::atomic::Ordering::Relaxed));
                        shared.lock().unwrap_or_else(|e| e.into_inner()).push(ts, samples);
                    }
                    4 => bail!("short audio message"),
                    _ => {}
                }
            }
        }
    }
}

fn debug() -> bool {
    std::env::var_os("MUSICD_DEBUG").is_some()
}

static FORMAT: std::sync::atomic::AtomicU8 = std::sync::atomic::AtomicU8::new(16);

fn decode_pcm(data: &[u8], bits: u8) -> Vec<f32> {
    match bits {
        24 => data
            .chunks_exact(3)
            .map(|b| (i32::from_le_bytes([0, b[0], b[1], b[2]]) >> 8) as f32 / 8_388_608.0)
            .collect(),
        32 => data
            .chunks_exact(4)
            .map(|b| i32::from_le_bytes([b[0], b[1], b[2], b[3]]) as f32 / 2_147_483_648.0)
            .collect(),
        _ => data
            .chunks_exact(2)
            .map(|b| i16::from_le_bytes([b[0], b[1]]) as f32 / 32_768.0)
            .collect(),
    }
}

fn hello(name: &str) -> Value {
    let name: String = name.chars().take(60).collect();
    json!({ "type": "client/hello", "payload": {
        "name": name,
        "device_info": {
            "product_name": "Caelestia Plus",
            "manufacturer": "Caelestia",
            "software_version": env!("CARGO_PKG_VERSION"),
        },
        "supported_roles": ["player@v1"],
        "player@v1_support": {
            "supported_formats": [
                { "codec": "pcm", "channels": audio::CHANNELS, "sample_rate": audio::RATE, "bit_depth": 24 },
                { "codec": "pcm", "channels": audio::CHANNELS, "sample_rate": audio::RATE, "bit_depth": 16 },
            ],
            "buffer_capacity": 4_000_000,
        },
        "supported_pair_methods": { "pairing_psk": {} },
        "unpaired_access": { "enabled": true },
    }})
}

//! What the daemon knows, shared by its parts, and the messages it sends the
//! windows connected to it.

use std::collections::BTreeMap;
use std::sync::{Arc, Mutex};

use serde_json::{Value, json};
use tokio::sync::{Notify, broadcast, watch};

#[derive(Default)]
pub struct State {
    /// { connected, authenticated, needsLogin, error?, server?: { url, name, version, schema } }
    pub status: Value,
    pub players: BTreeMap<String, Value>,
    pub queues: BTreeMap<String, Value>,
    /// This computer as a speaker: { enabled, name, state, playerId?, error?, volume, muted }
    pub speaker: Value,
    pub settings: Value,
}

pub struct Hub {
    pub state: Mutex<State>,
    /// Lines for the windows
    out: broadcast::Sender<String>,
    /// Bumped whenever players or queues change (MPRIS follows it)
    pub changed: watch::Sender<u64>,
    /// Reconnect to Music Assistant (signed in, server changed)
    pub reconnect: Notify,
    /// The speaker's settings changed
    pub speaker_changed: Notify,
}

impl Hub {
    pub fn new(settings: Value) -> Arc<Self> {
        let (out, _) = broadcast::channel(1024);
        let (changed, _) = watch::channel(0);
        Arc::new(Self {
            state: Mutex::new(State {
                status: json!({ "connected": false, "authenticated": false, "needsLogin": false }),
                speaker: json!({ "enabled": false, "state": "off" }),
                settings,
                ..Default::default()
            }),
            out,
            changed,
            reconnect: Notify::new(),
            speaker_changed: Notify::new(),
        })
    }

    pub fn lock(&self) -> std::sync::MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(|e| e.into_inner())
    }

    pub fn subscribe(&self) -> broadcast::Receiver<String> {
        self.out.subscribe()
    }

    pub fn send(&self, v: Value) {
        let _ = self.out.send(v.to_string());
    }

    pub fn bump(&self) {
        self.changed.send_modify(|n| *n += 1);
    }

    pub fn snapshot(&self) -> Value {
        let s = self.lock();
        json!({
            "type": "snapshot",
            "status": s.status,
            "players": s.players.values().collect::<Vec<_>>(),
            "queues": s.queues.values().collect::<Vec<_>>(),
            "speaker": s.speaker,
            "focus": s.settings.get("focus").cloned().unwrap_or(Value::Null),
        })
    }

    pub fn set_status(&self, status: Value) {
        self.lock().status = status.clone();
        self.send(json!({ "type": "status", "status": status }));
    }

    pub fn update_speaker(&self, f: impl FnOnce(&mut serde_json::Map<String, Value>)) {
        let speaker = {
            let mut s = self.lock();
            if !s.speaker.is_object() {
                s.speaker = json!({});
            }
            f(s.speaker.as_object_mut().unwrap());
            s.speaker.clone()
        };
        self.send(json!({ "type": "speaker", "speaker": speaker }));
    }

    pub fn setting(&self, key: &str) -> Value {
        self.lock()
            .settings
            .get(key)
            .cloned()
            .unwrap_or(Value::Null)
    }

    pub fn set_setting(&self, key: &str, value: Value) {
        let settings = {
            let mut s = self.lock();
            if !s.settings.is_object() {
                s.settings = json!({});
            }
            s.settings[key] = value;
            s.settings.clone()
        };
        crate::config::save_settings(&settings);
    }
}

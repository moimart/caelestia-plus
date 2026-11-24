//! The windows' way in: a Unix socket ($XDG_RUNTIME_DIR/caelestia/music.sock),
//! JSON lines both ways.
//!
//! In:
//!   {"op": "ma", "id", "command", "args"}   a Music Assistant command
//!   {"op": "login", "id"}                   sign in: replies {url} to open
//!   {"op": "logout"}
//!   {"op": "server", "url"}                 use this server ("" to find one)
//!   {"op": "focus", "player"}               the player MPRIS shows
//!   {"op": "speaker", "enabled"?, "name"?}  this computer as a speaker
//!   {"op": "snapshot"}
//! Out:
//!   {"type": "snapshot", status, players, queues, speaker, focus}  on connecting
//!   {"type": "status" | "speaker" | "focus", ...}
//!   {"type": "event", event, object_id, data}     Music Assistant's events
//!   {"type": "result", id, ok, result? | error?}
//!   {"type": "login", ok, error?}                 a sign-in finished

use std::sync::Arc;

use anyhow::{Result, bail};
use serde_json::{Value, json};
use tokio::io::{AsyncBufReadExt, AsyncWriteExt, BufReader};
use tokio::net::{UnixListener, UnixStream};
use tokio::sync::mpsc;

use crate::config;
use crate::hub::Hub;
use crate::login;
use crate::ma::Ma;

pub async fn bind() -> Result<UnixListener> {
    let path = config::socket_path();
    std::fs::create_dir_all(path.parent().unwrap())?;
    if UnixStream::connect(&path).await.is_ok() {
        bail!("already running ({})", path.display());
    }
    let _ = std::fs::remove_file(&path);
    Ok(UnixListener::bind(&path)?)
}

pub async fn serve(listener: UnixListener, hub: Arc<Hub>, ma: Ma) {
    loop {
        let Ok((sock, _)) = listener.accept().await else {
            continue;
        };
        tokio::spawn(client(sock, hub.clone(), ma.clone()));
    }
}

async fn client(sock: UnixStream, hub: Arc<Hub>, ma: Ma) {
    let (read, mut write) = sock.into_split();
    let mut lines = BufReader::new(read).lines();
    let mut events = hub.subscribe();
    // Replies come back out of order, from tasks of their own
    let (tx, mut rx) = mpsc::unbounded_channel::<String>();

    if write
        .write_all(format!("{}\n", hub.snapshot()).as_bytes())
        .await
        .is_err()
    {
        return;
    }
    loop {
        tokio::select! {
            line = lines.next_line() => {
                let Ok(Some(line)) = line else { return };
                let Ok(msg) = serde_json::from_str::<Value>(&line) else { continue };
                handle(msg, &hub, &ma, &tx);
            }
            ev = events.recv() => {
                let line = match ev {
                    Ok(l) => l,
                    // Fell behind: start again from what's known now
                    Err(tokio::sync::broadcast::error::RecvError::Lagged(_)) => hub.snapshot().to_string(),
                    Err(_) => return,
                };
                if write.write_all(format!("{line}\n").as_bytes()).await.is_err() { return }
            }
            Some(line) = rx.recv() => {
                if write.write_all(format!("{line}\n").as_bytes()).await.is_err() { return }
            }
        }
    }
}

fn handle(msg: Value, hub: &Arc<Hub>, ma: &Ma, tx: &mpsc::UnboundedSender<String>) {
    let id = msg["id"].clone();
    let reply = {
        let tx = tx.clone();
        move |r: Result<Value, String>| {
            let v = match r {
                Ok(result) => json!({ "type": "result", "id": id, "ok": true, "result": result }),
                Err(error) => json!({ "type": "result", "id": id, "ok": false, "error": error }),
            };
            let _ = tx.send(v.to_string());
        }
    };
    match msg["op"].as_str().unwrap_or("") {
        "ma" => {
            let ma = ma.clone();
            let command = msg["command"].as_str().unwrap_or("").to_string();
            let args = msg["args"].clone();
            tokio::spawn(async move { reply(ma.request(&command, args).await) });
        }
        "login" => {
            let hub = hub.clone();
            tokio::spawn(async move {
                reply(
                    login::start(hub)
                        .await
                        .map(|url| json!({ "url": url }))
                        .map_err(|e| e.to_string()),
                )
            });
        }
        "logout" => {
            login::logout(hub);
            reply(Ok(Value::Null));
        }
        "server" => {
            let url = msg["url"].as_str().unwrap_or("").trim().to_string();
            hub.set_setting(
                "server",
                if url.is_empty() {
                    Value::Null
                } else {
                    json!(url)
                },
            );
            hub.reconnect.notify_one();
            reply(Ok(Value::Null));
        }
        "focus" => {
            hub.set_setting("focus", msg["player"].clone());
            hub.send(json!({ "type": "focus", "focus": msg["player"] }));
            hub.bump();
            reply(Ok(Value::Null));
        }
        "speaker" => {
            let mut speaker = hub.setting("speaker");
            if !speaker.is_object() {
                speaker = json!({});
            }
            if let Some(e) = msg["enabled"].as_bool() {
                speaker["enabled"] = json!(e);
            }
            if let Some(n) = msg["name"].as_str() {
                speaker["name"] = json!(n.trim());
            }
            hub.set_setting("speaker", speaker);
            hub.speaker_changed.notify_one();
            reply(Ok(Value::Null));
        }
        "snapshot" => {
            let _ = tx.send(hub.snapshot().to_string());
        }
        _ => reply(Err("unknown op".into())),
    }
}

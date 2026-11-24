//! The connection to Music Assistant: one WebSocket (`/ws`), signed in with
//! the saved token. Commands go through it for the windows; the players and
//! queues are kept here from its events, for MPRIS and for windows that open
//! later. It reconnects on its own, with a growing pause.

use std::collections::HashMap;
use std::sync::Arc;
use std::time::Duration;

use anyhow::{Result, anyhow, bail};
use futures_util::{SinkExt, StreamExt};
use serde_json::{Value, json};
use tokio::sync::{mpsc, oneshot};
use tokio_tungstenite::tungstenite::Message;

use crate::config;
use crate::discovery::{self, Server};
use crate::hub::Hub;

type Reply = oneshot::Sender<Result<Value, String>>;

struct Request {
    command: String,
    args: Value,
    reply: Reply,
}

#[derive(Clone)]
pub struct Ma {
    tx: mpsc::UnboundedSender<Request>,
}

impl Ma {
    pub fn start(hub: Arc<Hub>) -> Self {
        let (tx, rx) = mpsc::unbounded_channel();
        tokio::spawn(run(hub, rx));
        Self { tx }
    }

    pub async fn request(&self, command: &str, args: Value) -> Result<Value, String> {
        let (reply, rx) = oneshot::channel();
        self.tx
            .send(Request {
                command: command.into(),
                args,
                reply,
            })
            .map_err(|_| "stopped".to_string())?;
        rx.await.map_err(|_| "no reply".to_string())?
    }
}

async fn run(hub: Arc<Hub>, mut rx: mpsc::UnboundedReceiver<Request>) {
    let mut pause = 1u64;
    loop {
        let result = session(&hub, &mut rx).await;
        let (wait, error) = match result {
            Ok(Ended::Reconnect) => (0, None),
            Ok(Ended::NeedsLogin(server)) => {
                hub.set_status(json!({
                    "connected": true, "authenticated": false, "needsLogin": true,
                    "server": server_json(&server),
                }));
                (u64::MAX, None)
            }
            Err(e) => (pause, Some(e.to_string())),
        };
        if let Some(error) = error {
            let server = hub.lock().status.get("server").cloned();
            hub.set_status(json!({
                "connected": false, "authenticated": false, "needsLogin": false,
                "error": error, "server": server,
            }));
            pause = (pause * 2).min(60);
        } else {
            pause = 1;
        }
        clear_players(&hub);
        // Wait to retry, answering commands meanwhile: there's nothing to send them to
        let sleep = tokio::time::sleep(Duration::from_secs(wait.min(3600)));
        tokio::pin!(sleep);
        loop {
            tokio::select! {
                _ = &mut sleep, if wait != u64::MAX => break,
                _ = hub.reconnect.notified() => break,
                req = rx.recv() => match req {
                    Some(r) => { let _ = r.reply.send(Err(not_connected(&hub))); }
                    None => return,
                },
            }
        }
    }
}

fn not_connected(hub: &Hub) -> String {
    if hub.lock().status["needsLogin"].as_bool() == Some(true) {
        "Not signed in to Music Assistant".into()
    } else {
        "Not connected to Music Assistant".into()
    }
}

fn clear_players(hub: &Hub) {
    let had = {
        let mut s = hub.lock();
        let had = !s.players.is_empty() || !s.queues.is_empty();
        s.players.clear();
        s.queues.clear();
        had
    };
    if had {
        hub.send(hub.snapshot());
        hub.bump();
    }
}

fn server_json(server: &Server) -> Value {
    json!({
        "url": server.url,
        "id": server.info["server_id"],
        "name": server.info["name"],
        "version": server.info["server_version"],
        "schema": server.info["schema_version"],
        "addon": server.info["homeassistant_addon"],
    })
}

enum Ended {
    Reconnect,
    NeedsLogin(Server),
}

type Ws =
    tokio_tungstenite::WebSocketStream<tokio_tungstenite::MaybeTlsStream<tokio::net::TcpStream>>;

/// Opens the WebSocket and reads the server info it starts with
pub async fn open(server_url: &str) -> Result<(Ws, Value)> {
    let ws_url = format!(
        "ws{}/ws",
        server_url.strip_prefix("http").unwrap_or(server_url)
    );
    let (mut ws, _) = tokio::time::timeout(
        Duration::from_secs(10),
        tokio_tungstenite::connect_async(&ws_url),
    )
    .await
    .map_err(|_| anyhow!("timed out connecting to {ws_url}"))??;
    let info = loop {
        match tokio::time::timeout(Duration::from_secs(10), ws.next()).await {
            Ok(Some(Ok(Message::Text(t)))) => break serde_json::from_str::<Value>(&t)?,
            Ok(Some(Ok(_))) => continue,
            Ok(Some(Err(e))) => return Err(e.into()),
            Ok(None) => bail!("closed"),
            Err(_) => bail!("no server info"),
        }
    };
    if let Some(code) = info.get("error_code") {
        bail!("{} ({code})", info["details"].as_str().unwrap_or("error"));
    }
    Ok((ws, info))
}

/// One command on a socket of its own, before or without the main connection
pub async fn call(ws: &mut Ws, id: &str, command: &str, args: Value) -> Result<Value> {
    ws.send(Message::text(
        json!({ "message_id": id, "command": command, "args": args }).to_string(),
    ))
    .await?;
    let mut acc: Option<Vec<Value>> = None;
    loop {
        let msg = match tokio::time::timeout(Duration::from_secs(20), ws.next()).await {
            Ok(Some(Ok(Message::Text(t)))) => serde_json::from_str::<Value>(&t)?,
            Ok(Some(Ok(_))) => continue,
            Ok(Some(Err(e))) => return Err(e.into()),
            Ok(None) => bail!("closed"),
            Err(_) => bail!("timed out"),
        };
        if msg["message_id"].as_str() != Some(id) {
            continue;
        }
        if let Some(code) = msg.get("error_code") {
            bail!("{} ({code})", msg["details"].as_str().unwrap_or("error"));
        }
        if msg["partial"].as_bool() == Some(true) {
            acc.get_or_insert_default()
                .extend(msg["result"].as_array().cloned().unwrap_or_default());
            continue;
        }
        return Ok(match acc {
            Some(mut a) => {
                a.extend(msg["result"].as_array().cloned().unwrap_or_default());
                Value::Array(a)
            }
            None => msg["result"].clone(),
        });
    }
}

async fn session(hub: &Arc<Hub>, rx: &mut mpsc::UnboundedReceiver<Request>) -> Result<Ended> {
    let configured = hub.setting("server").as_str().map(String::from);
    let server = discovery::find(configured).await?;
    let (mut ws, info) = open(&server.url).await?;
    let server = Server {
        url: server.url,
        info,
    };

    let Some(token) = config::token() else {
        return Ok(Ended::NeedsLogin(server));
    };
    match call(&mut ws, "auth", "auth", json!({ "token": token })).await {
        Ok(r) if r["authenticated"].as_bool() != Some(false) => {}
        Ok(_) => return Ok(Ended::NeedsLogin(server)),
        Err(e) => {
            let s = e.to_string();
            if s.contains("(20)") || s.contains("(21)") || s.contains("(23)") {
                return Ok(Ended::NeedsLogin(server));
            }
            return Err(e);
        }
    }

    // Everything a window shows first
    let players = call(&mut ws, "players", "players/all", json!({})).await?;
    let queues = call(&mut ws, "queues", "player_queues/all", json!({})).await?;
    {
        let mut s = hub.lock();
        s.players = index(&players, "player_id");
        s.queues = index(&queues, "queue_id");
    }
    hub.set_status(json!({
        "connected": true, "authenticated": true, "needsLogin": false,
        "server": server_json(&server),
    }));
    hub.send(hub.snapshot());
    hub.bump();

    let mut next = 0u64;
    let mut pending: HashMap<String, (Reply, Option<Vec<Value>>)> = HashMap::new();
    let mut ping = tokio::time::interval(Duration::from_secs(30));
    loop {
        tokio::select! {
            msg = ws.next() => {
                let text = match msg {
                    Some(Ok(Message::Text(t))) => t,
                    Some(Ok(Message::Close(_))) | None => bail!("Music Assistant closed the connection"),
                    Some(Ok(_)) => continue,
                    Some(Err(e)) => return Err(e.into()),
                };
                let Ok(msg) = serde_json::from_str::<Value>(&text) else { continue };
                if let Some(event) = msg["event"].as_str() {
                    on_event(hub, event, &msg);
                } else if let Some(id) = msg["message_id"].as_str() {
                    let Some((reply, mut acc)) = pending.remove(id) else { continue };
                    if let Some(code) = msg.get("error_code") {
                        let details = msg["details"].as_str().unwrap_or("Music Assistant error");
                        let _ = reply.send(Err(format!("{details} ({code})")));
                    } else if msg["partial"].as_bool() == Some(true) {
                        acc.get_or_insert_default().extend(msg["result"].as_array().cloned().unwrap_or_default());
                        pending.insert(id.to_string(), (reply, acc));
                    } else {
                        let result = match acc {
                            Some(mut a) => { a.extend(msg["result"].as_array().cloned().unwrap_or_default()); Value::Array(a) }
                            None => msg["result"].clone(),
                        };
                        let _ = reply.send(Ok(result));
                    }
                }
            }
            req = rx.recv() => {
                let Some(req) = req else { return Ok(Ended::Reconnect) };
                next += 1;
                let id = next.to_string();
                let mut body = json!({ "message_id": id, "command": req.command });
                if !req.args.is_null() {
                    body["args"] = req.args;
                }
                ws.send(Message::text(body.to_string())).await?;
                pending.insert(id, (req.reply, None));
            }
            _ = ping.tick() => {
                ws.send(Message::Ping(Default::default())).await?;
            }
            _ = hub.reconnect.notified() => {
                let _ = ws.close(None).await;
                return Ok(Ended::Reconnect);
            }
        }
    }
}

fn index(list: &Value, key: &str) -> std::collections::BTreeMap<String, Value> {
    list.as_array()
        .map(|a| {
            a.iter()
                .filter_map(|v| v[key].as_str().map(|k| (k.to_string(), v.clone())))
                .collect()
        })
        .unwrap_or_default()
}

fn now() -> f64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs_f64())
        .unwrap_or(0.0)
}

fn on_event(hub: &Hub, event: &str, msg: &Value) {
    let id = msg["object_id"].as_str().unwrap_or("").to_string();
    let data = &msg["data"];
    let mut changed = true;
    {
        let mut s = hub.lock();
        match event {
            "player_added" | "player_updated" if data.is_object() => {
                s.players.insert(id.clone(), data.clone());
            }
            "player_removed" => {
                s.players.remove(&id);
            }
            "queue_added" | "queue_updated" | "queue_items_updated" if data.is_object() => {
                s.queues.insert(id.clone(), data.clone());
            }
            "queue_time_updated" => {
                if let Some(q) = s.queues.get_mut(&id) {
                    q["elapsed_time"] = data.clone();
                    q["elapsed_time_last_updated"] = json!(now());
                }
            }
            _ => changed = false,
        }
    }
    hub.send(json!({ "type": "event", "event": event, "object_id": id, "data": data }));
    if changed {
        hub.bump();
    }
}

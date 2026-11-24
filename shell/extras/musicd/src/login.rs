//! Signing in to Music Assistant, the way Home Assistant does it: open the
//! server's own login page (where "Log in with Home Assistant" is offered when
//! the server has it) with a return address on this computer; the server sends
//! the browser back there with a token. That becomes a long-lived token, saved.

use std::sync::Arc;
use std::time::Duration;

use anyhow::{Result, anyhow, bail};
use serde_json::{Value, json};
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpListener;
use tokio::sync::Mutex;

use crate::config;
use crate::hub::Hub;
use crate::ma;

static RUNNING: Mutex<Option<tokio::task::JoinHandle<()>>> = Mutex::const_new(None);

/// Starts a sign-in: returns the page to open. The token arrives on its own.
pub async fn start(hub: Arc<Hub>) -> Result<String> {
    let server = hub.lock().status["server"]["url"]
        .as_str()
        .map(String::from);
    let Some(server) = server else {
        bail!("no Music Assistant server found yet")
    };

    let listener = TcpListener::bind("127.0.0.1:0").await?;
    let port = listener.local_addr()?.port();
    let return_url = format!("http://127.0.0.1:{port}/callback");
    let device = format!("Caelestia on {}", config::hostname());
    let url = format!(
        "{server}/login?return_url={}&device_name={}",
        encode(&return_url),
        encode(&device)
    );

    let mut running = RUNNING.lock().await;
    if let Some(old) = running.take() {
        old.abort();
    }
    *running = Some(tokio::spawn(async move {
        let result =
            tokio::time::timeout(Duration::from_secs(600), wait(listener, &server, &device)).await;
        let error = match result {
            Ok(Ok(())) => None,
            Ok(Err(e)) => Some(e.to_string()),
            Err(_) => Some("Sign-in timed out".into()),
        };
        hub.send(json!({ "type": "login", "ok": error.is_none(), "error": error }));
        if error.is_none() {
            hub.reconnect.notify_one();
        }
    }));
    Ok(url)
}

async fn wait(listener: TcpListener, server: &str, device: &str) -> Result<()> {
    loop {
        let (mut sock, _) = listener.accept().await?;
        let mut buf = vec![0u8; 8192];
        let n = tokio::time::timeout(Duration::from_secs(5), sock.read(&mut buf)).await??;
        let req = String::from_utf8_lossy(&buf[..n]).to_string();
        let target = req.split_whitespace().nth(1).unwrap_or("/").to_string();
        let Some(code) = query(&target, "code") else {
            respond(&mut sock, 404, "Not here").await;
            continue;
        };
        let result = exchange(server, &code, device).await;
        match &result {
            Ok(()) => {
                respond(
                    &mut sock,
                    200,
                    "Signed in to Music Assistant. You can close this tab.",
                )
                .await
            }
            Err(e) => respond(&mut sock, 500, &format!("Couldn't sign in: {e}")).await,
        }
        return result;
    }
}

/// The token from the login page signs in once; it makes a long-lived one
async fn exchange(server: &str, code: &str, device: &str) -> Result<()> {
    let (mut ws, _) = ma::open(server).await?;
    ma::call(&mut ws, "auth", "auth", json!({ "token": code })).await?;
    let token = match ma::call(
        &mut ws,
        "token",
        "auth/token/create",
        json!({ "name": device }),
    )
    .await
    {
        Ok(Value::String(t)) => t,
        Ok(v) => v["token"]
            .as_str()
            .map(String::from)
            .ok_or_else(|| anyhow!("no token"))?,
        // Guests can't make long-lived tokens: keep the session's, which renews with use
        Err(_) => code.to_string(),
    };
    let _ = ws.close(None).await;
    config::write_secret("token", token.as_bytes())?;
    Ok(())
}

async fn respond(sock: &mut tokio::net::TcpStream, code: u16, text: &str) {
    let body = format!(
        "<!doctype html><meta charset=utf-8><title>Caelestia</title>\
         <body style=\"font-family:sans-serif;display:grid;place-items:center;height:90vh\">\
         <p>{}</p></body>",
        text.replace('<', "&lt;")
    );
    let reason = if code == 200 { "OK" } else { "Error" };
    let head = format!(
        "HTTP/1.1 {code} {reason}\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
        body.len()
    );
    let _ = sock.write_all(head.as_bytes()).await;
    let _ = sock.write_all(body.as_bytes()).await;
}

fn query(target: &str, key: &str) -> Option<String> {
    let q = target.split_once('?')?.1;
    q.split('&').find_map(|kv| {
        let (k, v) = kv.split_once('=')?;
        (k == key).then(|| decode(v))
    })
}

fn encode(s: &str) -> String {
    s.bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => {
                (b as char).to_string()
            }
            _ => format!("%{b:02X}"),
        })
        .collect()
}

fn decode(s: &str) -> String {
    let b = s.as_bytes();
    let mut out = Vec::with_capacity(b.len());
    let mut i = 0;
    while i < b.len() {
        match b[i] {
            b'%' if i + 2 < b.len() => {
                if let Ok(v) = u8::from_str_radix(&s[i + 1..i + 3], 16) {
                    out.push(v);
                    i += 3;
                    continue;
                }
                out.push(b'%');
            }
            b'+' => out.push(b' '),
            c => out.push(c),
        }
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

pub fn logout(hub: &Hub) {
    config::remove_secret("token");
    hub.reconnect.notify_one();
}

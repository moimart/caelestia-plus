//! Finding the Music Assistant server, and its Sendspin endpoint.
//!
//! In order: the server set in settings; the one announced on the network
//! (`_mass._tcp`) on the host of the shell's Home Assistant (Music Assistant
//! is usually its add-on); any announced one; port 8095 on the Home Assistant
//! host, in case multicast doesn't get through.

use std::time::{Duration, Instant};

use anyhow::{Context, Result, anyhow, bail};
use mdns_sd::{ServiceDaemon, ServiceEvent};
use serde_json::Value;
use tokio::io::{AsyncReadExt, AsyncWriteExt};
use tokio::net::TcpStream;

use crate::config;

#[derive(Clone, Debug)]
pub struct Server {
    /// http://host:port, no trailing slash
    pub url: String,
    pub info: Value,
}

pub async fn find(configured: Option<String>) -> Result<Server> {
    if let Some(url) = configured.filter(|u| !u.is_empty()) {
        let url = url.trim_end_matches('/').to_string();
        let info = info(&url)
            .await
            .with_context(|| format!("no Music Assistant at {url}"))?;
        return Ok(Server { url, info });
    }

    let ha = config::ha_host();
    let found = tokio::task::spawn_blocking(|| browse("_mass._tcp.local.", Duration::from_secs(3)))
        .await
        .unwrap_or_default();
    let urls: Vec<String> = found
        .iter()
        .filter_map(|(host, port, txt)| {
            txt.iter()
                .find(|(k, _)| k == "base_url" || k == "internal_url")
                .map(|(_, v)| v.clone())
                .filter(|v| v.starts_with("http"))
                .or_else(|| Some(format!("http://{host}:{port}")))
        })
        .collect();
    let mut ordered: Vec<String> = Vec::new();
    if let Some(ha) = &ha {
        ordered.extend(
            urls.iter()
                .filter(|u| config::host_of(u).as_deref() == Some(ha.as_str()))
                .cloned(),
        );
    }
    ordered.extend(urls.iter().cloned());
    if let Some(ha) = &ha {
        ordered.push(format!("http://{ha}:8095"));
    }
    ordered.dedup();

    for url in ordered {
        let url = url.trim_end_matches('/').to_string();
        if let Ok(info) = info(&url).await {
            return Ok(Server { url, info });
        }
    }
    bail!("no Music Assistant server found on the network")
}

/// The server's Sendspin endpoint: the announced one on the same host, or its default port
pub async fn sendspin_url(server: &Server) -> String {
    let host = config::host_of(&server.url).unwrap_or_default();
    let found = tokio::task::spawn_blocking(|| {
        browse("_sendspin-server._tcp.local.", Duration::from_secs(2))
    })
    .await
    .unwrap_or_default();
    for (h, port, txt) in &found {
        if *h == host {
            let path = txt
                .iter()
                .find(|(k, _)| k == "path")
                .map(|(_, v)| v.as_str())
                .unwrap_or("/sendspin");
            return format!("ws://{h}:{port}{path}");
        }
    }
    format!("ws://{host}:8927/sendspin")
}

/// Services of a type on the network: (IPv4 address, port, TXT records)
fn browse(kind: &str, wait: Duration) -> Vec<(String, u16, Vec<(String, String)>)> {
    let mut out = Vec::new();
    let Ok(daemon) = ServiceDaemon::new() else {
        return out;
    };
    let Ok(rx) = daemon.browse(kind) else {
        return out;
    };
    let end = Instant::now() + wait;
    while let Some(left) = end.checked_duration_since(Instant::now()) {
        match rx.recv_timeout(left) {
            Ok(ServiceEvent::ServiceResolved(info)) => {
                let Some(addr) = info
                    .get_addresses_v4()
                    .into_iter()
                    .next()
                    .map(|a| a.to_string())
                else {
                    continue;
                };
                let txt = info
                    .get_properties()
                    .iter()
                    .map(|p| (p.key().to_string(), p.val_str().to_string()))
                    .collect();
                out.push((addr, info.get_port(), txt));
            }
            Ok(_) => {}
            Err(_) => break,
        }
    }
    let _ = daemon.shutdown();
    out
}

/// GET {url}/info: the server's name, version and schema, without signing in
pub async fn info(url: &str) -> Result<Value> {
    let body = http_get(&format!("{url}/info")).await?;
    let v: Value = serde_json::from_slice(&body)?;
    if v.get("server_id").is_none() {
        bail!("not a Music Assistant server");
    }
    Ok(v)
}

/// A plain-HTTP GET, enough for a server on the local network
pub async fn http_get(url: &str) -> Result<Vec<u8>> {
    let rest = url
        .strip_prefix("http://")
        .ok_or_else(|| anyhow!("only http:// is supported"))?;
    let (hostport, path) = match rest.find('/') {
        Some(i) => (&rest[..i], &rest[i..]),
        None => (rest, "/"),
    };
    let addr = if hostport.contains(':') {
        hostport.to_string()
    } else {
        format!("{hostport}:80")
    };
    let fut = async {
        let mut s = TcpStream::connect(&addr).await?;
        s.write_all(
            format!(
                "GET {path} HTTP/1.0\r\nHost: {hostport}\r\nUser-Agent: caelestia-musicd\r\n\r\n"
            )
            .as_bytes(),
        )
        .await?;
        let mut buf = Vec::new();
        s.read_to_end(&mut buf).await?;
        anyhow::Ok(buf)
    };
    let buf = tokio::time::timeout(Duration::from_secs(4), fut).await??;
    let split = buf
        .windows(4)
        .position(|w| w == b"\r\n\r\n")
        .ok_or_else(|| anyhow!("bad HTTP reply"))?;
    let head = String::from_utf8_lossy(&buf[..split]);
    if !head
        .split_whitespace()
        .nth(1)
        .is_some_and(|c| c.starts_with('2'))
    {
        bail!("HTTP {}", head.lines().next().unwrap_or(""));
    }
    Ok(buf[split + 4..].to_vec())
}

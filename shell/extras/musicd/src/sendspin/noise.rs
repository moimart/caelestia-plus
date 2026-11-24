//! Sendspin's encryption: the cleartext init, the Noise KKpsk2 handshake with
//! this computer as the responder, and the transport framing after it
//! (connection.md and messaging.md in the spec).

use anyhow::{Context, Result, anyhow, bail};
use base64::Engine;
use base64::engine::general_purpose::URL_SAFE_NO_PAD;
use futures_util::{SinkExt, StreamExt};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use tokio_tungstenite::tungstenite::Message;

use crate::config;

const PATTERN: &str = "Noise_KKpsk2_25519_ChaChaPoly_SHA256";
const SUITE: &str = "25519_ChaChaPoly_SHA256";
/// Noise's limit less the 16-byte tag
const MAX_PLAINTEXT: usize = 65535 - 16;

type Ws =
    tokio_tungstenite::WebSocketStream<tokio_tungstenite::MaybeTlsStream<tokio::net::TcpStream>>;

/// The published PSK for sessions without a pairing: it authenticates nothing
fn sentinel_psk() -> [u8; 32] {
    Sha256::digest(b"sendspin-sentinel-psk-v1").into()
}

/// This computer's long-term X25519 key, which is its Sendspin client id
pub struct Identity {
    private: [u8; 32],
    public: [u8; 32],
}

impl Identity {
    pub fn load() -> Result<Self> {
        if let Some(data) = config::read_secret("sendspin.key") {
            if data.len() == 64 {
                return Ok(Self {
                    private: data[..32].try_into()?,
                    public: data[32..].try_into()?,
                });
            }
        }
        let kp = snow::Builder::new(PATTERN.parse()?).generate_keypair()?;
        let id = Self {
            private: kp.private.as_slice().try_into()?,
            public: kp.public.as_slice().try_into()?,
        };
        let mut data = id.private.to_vec();
        data.extend_from_slice(&id.public);
        config::write_secret("sendspin.key", &data).context("saving the Sendspin identity")?;
        Ok(id)
    }

    pub fn peer_id(&self) -> String {
        URL_SAFE_NO_PAD.encode(self.public)
    }
}

pub struct Transport {
    state: snow::TransportState,
    buf: Vec<u8>,
}

impl Transport {
    /// Encrypts one message, split into fragments when it's too big for one frame
    pub fn encrypt(&mut self, plain: &[u8]) -> Result<Vec<Vec<u8>>> {
        let mut frames = Vec::new();
        if plain.len() <= MAX_PLAINTEXT {
            frames.push(self.seal(plain)?);
            return Ok(frames);
        }
        let (kind, data) = (plain[0], &plain[1..]);
        let first = MAX_PLAINTEXT - 3;
        let rest = MAX_PLAINTEXT - 2;
        let mut off = 0;
        while off < data.len() {
            let is_first = off == 0;
            let take = (data.len() - off).min(if is_first { first } else { rest });
            let last = off + take >= data.len();
            let mut f = vec![
                1u8,
                (if is_first { 2 } else { 0 }) | (if last { 1 } else { 0 }),
            ];
            if is_first {
                f.push(kind);
            }
            f.extend_from_slice(&data[off..off + take]);
            frames.push(self.seal(&f)?);
            off += take;
        }
        Ok(frames)
    }

    fn seal(&mut self, plain: &[u8]) -> Result<Vec<u8>> {
        self.buf.resize(plain.len() + 16, 0);
        let n = self
            .state
            .write_message(plain, &mut self.buf)
            .map_err(|e| anyhow!("encrypt: {e}"))?;
        Ok(self.buf[..n].to_vec())
    }

    pub fn decrypt(&mut self, data: &[u8]) -> Result<Vec<u8>> {
        self.buf.resize(data.len(), 0);
        let n = self
            .state
            .read_message(data, &mut self.buf)
            .map_err(|_| anyhow!("a message failed authentication"))?;
        if n == 0 {
            bail!("empty message");
        }
        Ok(self.buf[..n].to_vec())
    }
}

/// One decrypted frame in; a whole message (type, body) out once it's all there
pub fn defragment(
    reasm: &mut Option<(u8, Vec<u8>)>,
    plain: Vec<u8>,
) -> Result<Option<(u8, Vec<u8>)>> {
    if plain[0] != 1 {
        if reasm.is_some() {
            bail!("a message arrived in the middle of a fragmented one");
        }
        return Ok(Some((plain[0], plain[1..].to_vec())));
    }
    let flags = *plain
        .get(1)
        .ok_or_else(|| anyhow!("fragment without flags"))?;
    let data = if flags & 2 != 0 {
        if reasm.is_some() {
            bail!("a new fragmented message before the last ended");
        }
        let kind = *plain
            .get(2)
            .ok_or_else(|| anyhow!("fragment without type"))?;
        *reasm = Some((kind, Vec::new()));
        &plain[3..]
    } else {
        &plain[2..]
    };
    let Some((_, buf)) = reasm.as_mut() else {
        bail!("a fragment out of nowhere")
    };
    buf.extend_from_slice(data);
    if buf.len() > 64 << 20 {
        bail!("fragmented message too big");
    }
    if flags & 1 != 0 {
        Ok(reasm.take())
    } else {
        Ok(None)
    }
}

async fn text(ws: &mut Ws, what: &str) -> Result<String> {
    loop {
        match tokio::time::timeout(std::time::Duration::from_secs(10), ws.next()).await {
            Ok(Some(Ok(Message::Text(t)))) => return Ok(t.to_string()),
            Ok(Some(Ok(Message::Close(f)))) => {
                bail!(
                    "the server closed the connection waiting for {what}{}",
                    f.map(|f| format!(": {}", f.reason)).unwrap_or_default()
                )
            }
            Ok(Some(Ok(_))) => continue,
            Ok(Some(Err(e))) => return Err(e.into()),
            Ok(None) => bail!("closed waiting for {what}"),
            Err(_) => bail!("timed out waiting for {what}"),
        }
    }
}

pub async fn handshake(mut ws: Ws, id: &Identity) -> Result<(Ws, Transport)> {
    let init = json!({ "type": "client/init", "payload": {
        "client_id": id.peer_id(), "version": 1, "suite": SUITE,
    }})
    .to_string();
    ws.send(Message::text(init.clone())).await?;

    let server_init = text(&mut ws, "server/init").await?;
    let v: Value = serde_json::from_str(&server_init)?;
    match v["type"].as_str() {
        Some("server/init") => {}
        Some("server/error") => bail!("the server refused: {}", v["payload"]["reason"]),
        _ => bail!("expected server/init"),
    }
    if v["payload"]["version"] != 1 {
        bail!("unsupported Sendspin version {}", v["payload"]["version"]);
    }
    let server_id = v["payload"]["server_id"].as_str().unwrap_or("");
    let server_pub = URL_SAFE_NO_PAD.decode(server_id).context("bad server_id")?;
    if server_pub.len() != 32 {
        bail!("bad server_id");
    }

    let mut prologue = init.into_bytes();
    prologue.extend_from_slice(server_init.as_bytes());
    let placeholder = [0u8; 32];
    let mut hs = snow::Builder::new(PATTERN.parse()?)
        .local_private_key(&id.private)?
        .remote_public_key(&server_pub)?
        .prologue(&prologue)?
        .psk(2, &placeholder)?
        .build_responder()?;

    // Message 1 says which PSK the server keyed it with; we have only the Sentinel
    let m1 = text(&mut ws, "noise/handshake").await?;
    let m1: Value = serde_json::from_str(&m1)?;
    if m1["type"] != "noise/handshake" {
        bail!("expected noise/handshake, got {}", m1["type"]);
    }
    let ct = URL_SAFE_NO_PAD
        .decode(m1["payload"]["data"].as_str().unwrap_or(""))
        .context("bad handshake data")?;
    let mut buf = vec![0u8; 65535];
    let n = hs
        .read_message(&ct, &mut buf)
        .map_err(|e| anyhow!("handshake message 1: {e}"))?;
    let _payload: Value = serde_json::from_slice(&buf[..n]).unwrap_or(Value::Null);
    hs.set_psk(2, &sentinel_psk())
        .map_err(|e| anyhow!("psk: {e}"))?;

    let n = hs
        .write_message(b"{}", &mut buf)
        .map_err(|e| anyhow!("handshake message 2: {e}"))?;
    let m2 = json!({ "type": "noise/handshake", "payload": { "data": URL_SAFE_NO_PAD.encode(&buf[..n]) } });
    ws.send(Message::text(m2.to_string())).await?;

    let state = hs
        .into_transport_mode()
        .map_err(|e| anyhow!("handshake: {e}"))?;
    Ok((
        ws,
        Transport {
            state,
            buf: Vec::new(),
        },
    ))
}

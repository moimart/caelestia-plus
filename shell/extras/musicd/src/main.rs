//! caelestia-musicd: Music Assistant for the Caelestia shell.
//!
//! Keeps the connection to the Music Assistant server (found on the network,
//! next to the shell's Home Assistant), signs in to it, plays on this computer
//! as a Music Assistant speaker (Sendspin, into PipeWire), and shows the
//! chosen player over MPRIS, so the shell's media controls follow it. The
//! music window (shell/music.qml) talks to it over a Unix socket: see ipc.rs.
//!
//! It runs as a user service (caelestia-musicd.service), so music keeps
//! playing with the window closed.

mod config;
mod discovery;
mod hub;
mod ipc;
mod login;
mod ma;
mod mpris;
mod sendspin;

use anyhow::Result;

#[tokio::main]
async fn main() -> Result<()> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if args.iter().any(|a| a == "--help" || a == "-h") {
        println!(
            "caelestia-musicd: Music Assistant for the Caelestia shell\n\nRuns the daemon; the window is `caelestia-music`."
        );
        return Ok(());
    }

    let listener = match ipc::bind().await {
        Ok(l) => l,
        Err(e) => {
            eprintln!("caelestia-musicd: {e}");
            std::process::exit(1);
        }
    };

    let hub = hub::Hub::new(config::load_settings());
    let ma = ma::Ma::start(hub.clone());
    sendspin::start(hub.clone());
    mpris::start(hub.clone(), ma.clone());
    tokio::spawn(ipc::serve(listener, hub.clone(), ma));

    let mut term = tokio::signal::unix::signal(tokio::signal::unix::SignalKind::terminate())?;
    tokio::select! {
        _ = tokio::signal::ctrl_c() => {}
        _ = term.recv() => {}
    }
    sendspin::stop().await;
    let _ = std::fs::remove_file(config::socket_path());
    Ok(())
}

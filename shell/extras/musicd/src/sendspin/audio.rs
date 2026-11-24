//! Playing the stream: a PipeWire playback stream ("Music Assistant" in the
//! mixer) in a thread of its own, fed from timestamped chunks. Each sample is
//! played when the server said, on our clock: the first chunk is lined up by
//! dropping or waiting, and after that a frame is dropped or repeated now and
//! then to stay within a millisecond. Further off than that, it lines up again.

use std::collections::VecDeque;
use std::sync::{Arc, Mutex};

use pipewire as pw;
use pw::{properties::properties, spa};
use spa::pod::Pod;

use super::clock::{Filter, now_us};

pub const RATE: u32 = 48_000;
pub const CHANNELS: u32 = 2;

/// Lined up again past this (µs)
const RESYNC: i64 = 40_000;
/// Nudged a frame at a time past this (µs)
const NUDGE: i64 = 1_000;

struct Chunk {
    /// Server time of its first frame (µs)
    ts: i64,
    samples: Vec<f32>,
    /// Frames already played
    pos: usize,
}

impl Chunk {
    fn frames(&self) -> usize {
        self.samples.len() / CHANNELS as usize
    }
    fn end(&self) -> i64 {
        self.ts + frames_us(self.frames())
    }
}

fn frames_us(frames: usize) -> i64 {
    frames as i64 * 1_000_000 / RATE as i64
}

fn us_frames(us: i64) -> i64 {
    us * RATE as i64 / 1_000_000
}

pub struct Shared {
    chunks: VecDeque<Chunk>,
    pub clock: Filter,
    /// Linear gain (volume and mute)
    pub gain: f32,
    /// Extra delay after the audio leaves this computer (µs)
    pub output_delay: i64,
    /// Server time of the next frame to play, once lined up
    cursor: Option<i64>,
    pub playing: bool,
}

impl Shared {
    pub fn new() -> Self {
        Self {
            chunks: VecDeque::new(),
            clock: Filter::default(),
            gain: 1.0,
            output_delay: 0,
            cursor: None,
            playing: false,
        }
    }

    pub fn push(&mut self, ts: i64, samples: Vec<f32>) {
        if !samples.is_empty() {
            self.chunks.push_back(Chunk {
                ts,
                samples,
                pos: 0,
            });
        }
    }

    pub fn clear(&mut self, from: Option<i64>) {
        match from {
            Some(t) => self.chunks.retain(|c| c.ts < t),
            None => {
                self.chunks.clear();
                self.cursor = None;
            }
        }
    }

    pub fn is_empty(&self) -> bool {
        self.chunks.is_empty()
    }

    /// Fills `out` (interleaved stereo) for frames that leave the speakers at local time `at`
    fn fill(&mut self, out: &mut [f32], at: i64) {
        out.fill(0.0);
        let ch = CHANNELS as usize;
        let n = out.len() / ch;
        if self.clock.count == 0 {
            self.playing = false;
            return;
        }
        let target = self.clock.server_time(at + self.output_delay);
        let mut written = 0usize;

        if let Some(cursor) = self.cursor {
            let err = cursor - target;
            if err.abs() > RESYNC {
                self.cursor = None;
            } else if err > NUDGE {
                // Ahead: hold the next frame one frame longer
                written = 1;
            } else if err < -NUDGE {
                // Behind: skip a frame
                self.skip(1);
            }
        }
        if self.cursor.is_none() {
            // Line up: drop what's late, wait for what's early
            while self.chunks.front().is_some_and(|c| c.end() <= target) {
                self.chunks.pop_front();
            }
            let Some(front) = self.chunks.front_mut() else {
                self.playing = false;
                return;
            };
            if front.ts > target {
                let wait = us_frames(front.ts - target) as usize;
                if wait >= n {
                    self.playing = false;
                    return;
                }
                written = wait;
                front.pos = 0;
            } else {
                front.pos = (us_frames(target - front.ts) as usize).min(front.frames());
            }
            self.cursor = Some(target + frames_us(written));
        }

        let gain = self.gain;
        let mut played = 0usize;
        // The held frame, when ahead: repeat what's next
        let hold = written == 1 && self.cursor.is_some_and(|c| c - target > NUDGE);
        if hold {
            if let Some(c) = self.chunks.front() {
                let p = c.pos.min(c.frames().saturating_sub(1)) * ch;
                for k in 0..ch {
                    out[k] = c.samples.get(p + k).copied().unwrap_or(0.0) * gain;
                }
            }
        }
        while written < n {
            let Some(c) = self.chunks.front_mut() else {
                break;
            };
            let take = (c.frames() - c.pos).min(n - written);
            let src = &c.samples[c.pos * ch..(c.pos + take) * ch];
            for (o, s) in out[written * ch..(written + take) * ch].iter_mut().zip(src) {
                *o = s * gain;
            }
            c.pos += take;
            written += take;
            played += take;
            if c.pos >= c.frames() {
                self.chunks.pop_front();
            }
        }
        if let Some(cursor) = &mut self.cursor {
            *cursor += frames_us(played);
        }
        self.playing = played > 0;
        if written < n {
            // Ran out: line up again when more comes
            self.cursor = None;
        }
    }

    fn skip(&mut self, frames: usize) {
        if let Some(c) = self.chunks.front_mut() {
            c.pos = (c.pos + frames).min(c.frames());
            if c.pos >= c.frames() {
                self.chunks.pop_front();
            }
        }
        if let Some(cursor) = &mut self.cursor {
            *cursor += frames_us(frames);
        }
    }
}

/// A running PipeWire stream; stops when dropped
pub struct Output {
    quit: pw::channel::Sender<()>,
    thread: Option<std::thread::JoinHandle<()>>,
}

impl Drop for Output {
    fn drop(&mut self) {
        let _ = self.quit.send(());
        if let Some(t) = self.thread.take() {
            let _ = t.join();
        }
    }
}

pub fn start(shared: Arc<Mutex<Shared>>, name: String) -> anyhow::Result<Output> {
    let (quit, quit_rx) = pw::channel::channel::<()>();
    let (ready_tx, ready_rx) = std::sync::mpsc::channel::<Result<(), String>>();
    let thread = std::thread::Builder::new()
        .name("sendspin-audio".into())
        .spawn(move || {
            if let Err(e) = run(shared, name, quit_rx, &ready_tx) {
                let _ = ready_tx.send(Err(e.to_string()));
            }
        })?;
    match ready_rx.recv() {
        Ok(Ok(())) => Ok(Output {
            quit,
            thread: Some(thread),
        }),
        Ok(Err(e)) => Err(anyhow::anyhow!("PipeWire: {e}")),
        Err(_) => Err(anyhow::anyhow!("PipeWire thread ended")),
    }
}

fn run(
    shared: Arc<Mutex<Shared>>,
    name: String,
    quit: pw::channel::Receiver<()>,
    ready: &std::sync::mpsc::Sender<Result<(), String>>,
) -> anyhow::Result<()> {
    pw::init();
    let mainloop = pw::main_loop::MainLoopRc::new(None)?;
    let context = pw::context::ContextRc::new(&mainloop, None)?;
    let core = context.connect_rc(None)?;

    let stream = pw::stream::StreamBox::new(
        &core,
        "Music Assistant",
        properties! {
            *pw::keys::MEDIA_TYPE => "Audio",
            *pw::keys::MEDIA_ROLE => "Music",
            *pw::keys::MEDIA_CATEGORY => "Playback",
            *pw::keys::AUDIO_CHANNELS => "2",
            *pw::keys::APP_NAME => "Music Assistant",
            *pw::keys::APP_ICON_NAME => "multimedia-audio-player",
            *pw::keys::MEDIA_NAME => name.as_str(),
            *pw::keys::NODE_LATENCY => "1024/48000",
        },
    )?;

    let _listener = stream
        .add_local_listener_with_user_data(shared)
        .process(|stream, shared| {
            let delay_us = stream
                .time()
                .ok()
                .map(|t| {
                    let raw = t.as_raw();
                    let rate = raw.rate;
                    if rate.denom == 0 {
                        0
                    } else {
                        raw.delay * 1_000_000 * rate.num as i64 / rate.denom as i64
                    }
                })
                .unwrap_or(0)
                .max(0);
            let Some(mut buffer) = stream.dequeue_buffer() else {
                return;
            };
            let requested = buffer.requested() as usize;
            let datas = buffer.datas_mut();
            let data = &mut datas[0];
            let stride = 4 * CHANNELS as usize;
            let mut frames = 0;
            if let Some(slice) = data.data() {
                frames = slice.len() / stride;
                if requested > 0 {
                    frames = frames.min(requested);
                }
                let out: &mut [f32] = unsafe {
                    std::slice::from_raw_parts_mut(
                        slice.as_mut_ptr() as *mut f32,
                        frames * CHANNELS as usize,
                    )
                };
                let at = now_us() + delay_us;
                shared
                    .lock()
                    .unwrap_or_else(|e| e.into_inner())
                    .fill(out, at);
            }
            let chunk = data.chunk_mut();
            *chunk.offset_mut() = 0;
            *chunk.stride_mut() = stride as _;
            *chunk.size_mut() = (stride * frames) as _;
        })
        .register()?;

    let mut info = spa::param::audio::AudioInfoRaw::new();
    info.set_format(spa::param::audio::AudioFormat::F32LE);
    info.set_rate(RATE);
    info.set_channels(CHANNELS);
    let mut position = [0; spa::param::audio::MAX_CHANNELS];
    position[0] = spa::sys::SPA_AUDIO_CHANNEL_FL;
    position[1] = spa::sys::SPA_AUDIO_CHANNEL_FR;
    info.set_position(position);
    let values: Vec<u8> = spa::pod::serialize::PodSerializer::serialize(
        std::io::Cursor::new(Vec::new()),
        &spa::pod::Value::Object(spa::pod::Object {
            type_: spa::sys::SPA_TYPE_OBJECT_Format,
            id: spa::sys::SPA_PARAM_EnumFormat,
            properties: info.into(),
        }),
    )?
    .0
    .into_inner();
    let mut params = [Pod::from_bytes(&values).ok_or_else(|| anyhow::anyhow!("bad format pod"))?];
    stream.connect(
        spa::utils::Direction::Output,
        None,
        pw::stream::StreamFlags::AUTOCONNECT
            | pw::stream::StreamFlags::MAP_BUFFERS
            | pw::stream::StreamFlags::RT_PROCESS,
        &mut params,
    )?;

    let ml = mainloop.clone();
    let _quit = quit.attach(mainloop.loop_(), move |_| ml.quit());
    let _ = ready.send(Ok(()));
    mainloop.run();
    Ok(())
}

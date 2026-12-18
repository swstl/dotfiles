// screenrec <output> <file>   (container from the extension: .mkv, .mp4, ...)
//
// Records one Wayland output (monitor) to a video file until SIGINT or SIGTERM.
// Frames come from wlr-screencopy into one shared-memory buffer and are piped raw
// to ffmpeg, which encodes H.264 on the AMD iGPU through VAAPI. NVENC would need a
// CUDA context, which costs about 220 MB; this path costs about 55 MB.

use std::io::Write;
use std::os::fd::{AsFd, AsRawFd, FromRawFd, OwnedFd};
use std::os::unix::process::CommandExt;
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

use wayland_client::globals::{GlobalListContents, registry_queue_init};
use wayland_client::protocol::{wl_buffer, wl_output, wl_registry, wl_shm, wl_shm_pool};
use wayland_client::{Connection, Dispatch, EventQueue, QueueHandle, WEnum, delegate_noop};
use wayland_protocols_wlr::screencopy::v1::client::zwlr_screencopy_frame_v1::{
    self, ZwlrScreencopyFrameV1,
};
use wayland_protocols_wlr::screencopy::v1::client::zwlr_screencopy_manager_v1::ZwlrScreencopyManagerV1;

const FPS: u32 = 60;
// AMD iGPU render node. The by-path name stays the same across boots; renderD12x can swap.
const VAAPI_DEVICE: &str = "/dev/dri/by-path/pci-0000:0c:00.0-render";

static STOP: AtomicBool = AtomicBool::new(false);

extern "C" fn on_signal(_: libc::c_int) {
    STOP.store(true, Ordering::Relaxed);
}

type Error = Box<dyn std::error::Error>;

#[derive(Default)]
struct State {
    outputs: Vec<(wl_output::WlOutput, Option<String>)>,
    shm_buffer: Option<(WEnum<wl_shm::Format>, u32, u32, u32)>, // format, width, height, stride
    buffer_done: bool,
    y_invert: bool,
    ready: bool,
    failed: bool,
}

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if args.len() != 3 {
        eprintln!("usage: screenrec <output> <file.mkv|.mp4>");
        std::process::exit(2);
    }
    if let Err(e) = run(&args[1], &args[2]) {
        eprintln!("screenrec: {e}");
        std::process::exit(1);
    }
}

fn run(output_name: &str, file: &str) -> Result<(), Error> {
    unsafe {
        libc::signal(libc::SIGINT, on_signal as extern "C" fn(libc::c_int) as libc::sighandler_t);
        libc::signal(libc::SIGTERM, on_signal as extern "C" fn(libc::c_int) as libc::sighandler_t);
    }

    let conn = Connection::connect_to_env()?;
    let (globals, mut queue) = registry_queue_init::<State>(&conn)?;
    let qh = queue.handle();
    let mut state = State::default();

    let shm: wl_shm::WlShm = globals.bind(&qh, 1..=1, ())?;
    let manager: ZwlrScreencopyManagerV1 = globals.bind(&qh, 3..=3, ())?;
    for g in globals.contents().clone_list() {
        if g.interface == "wl_output" && g.version >= 4 {
            let idx = state.outputs.len();
            let output = globals.registry().bind(g.name, 4, &qh, idx);
            state.outputs.push((output, None));
        }
    }
    queue.roundtrip(&mut state)?;
    let output = state
        .outputs
        .iter()
        .find(|(_, name)| name.as_deref() == Some(output_name))
        .map(|(o, _)| o.clone())
        .ok_or(format!("no output named {output_name}"))?;

    // Ask for one frame only to learn the buffer the compositor wants.
    let probe = manager.capture_output(1, &output, &qh, ());
    while !state.buffer_done && !state.failed {
        queue.blocking_dispatch(&mut state)?;
    }
    probe.destroy();
    let (format, width, height, stride) = state.shm_buffer.ok_or("compositor offered no shm buffer")?;
    let (WEnum::Value(format), Some(pix_fmt)) = (format, ffmpeg_pix_fmt(format)) else {
        return Err(format!("unsupported shm format {format:?}").into());
    };

    let size = (stride * height) as usize;
    let fd = unsafe { libc::memfd_create(c"screenrec".as_ptr(), libc::MFD_CLOEXEC) };
    if fd < 0 {
        return Err(std::io::Error::last_os_error().into());
    }
    let fd = unsafe { OwnedFd::from_raw_fd(fd) };
    if unsafe { libc::ftruncate(fd.as_raw_fd(), size as libc::off_t) } < 0 {
        return Err(std::io::Error::last_os_error().into());
    }
    let ptr = unsafe {
        libc::mmap(std::ptr::null_mut(), size, libc::PROT_READ, libc::MAP_SHARED, fd.as_raw_fd(), 0)
    };
    if ptr == libc::MAP_FAILED {
        return Err(std::io::Error::last_os_error().into());
    }
    // The compositor writes this memory only between a copy request and its ready event.
    let pixels = unsafe { std::slice::from_raw_parts(ptr as *const u8, size) };
    let pool = shm.create_pool(fd.as_fd(), size as i32, &qh, ());
    let buffer = pool.create_buffer(0, width as i32, height as i32, stride as i32, format, &qh, ());

    if !grab(&mut queue, &mut state, &manager, &output, &buffer)? {
        return Err("first capture failed".into());
    }

    // Raw rows can be padded past the visible width; the crop drops the padding.
    let vf = format!(
        "crop={width}:{height}:0:0{},format=nv12,hwupload",
        if state.y_invert { ",vflip" } else { "" }
    );
    let mut ffmpeg = Command::new("ffmpeg")
        .args(["-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", pix_fmt])
        .args(["-s", &format!("{}x{height}", stride / 4), "-framerate", &FPS.to_string(), "-i", "-"])
        .args(["-vaapi_device", VAAPI_DEVICE, "-vf", &vf, "-filter_threads", "1", "-threads", "1"])
        // keyframe every 0.5 s and no B-frames: an editor seeking into the file decodes few frames
        .args(["-c:v", "h264_vaapi", "-async_depth", "1", "-g", "30", "-bf", "0", file])
        .stdin(Stdio::piped())
        .process_group(0) // Ctrl+C in a terminal reaches only screenrec, which then closes the pipe
        .spawn()?;
    let mut pipe = ffmpeg.stdin.take().unwrap();

    // Constant frame rate: frame k shows the screen at start + k/FPS. When a capture
    // takes longer than one frame, the last frame is repeated so the timing stays right.
    let period = Duration::from_secs(1) / FPS;
    let start = Instant::now();
    let mut written: u64 = 0;
    let result = loop {
        let due = (start.elapsed().as_nanos() / period.as_nanos()) as u64 + 1;
        let target = due.max(written + 1);
        let mut write_err = None;
        while written < target && !STOP.load(Ordering::Relaxed) {
            if let Err(e) = pipe.write_all(pixels) {
                write_err = Some(e);
                break;
            }
            written += 1;
        }
        if let Some(e) = write_err {
            break Err(format!("writing to ffmpeg: {e}"));
        }
        if STOP.load(Ordering::Relaxed) {
            break Ok(());
        }
        if let Some(wait) = (start + period * written as u32).checked_duration_since(Instant::now()) {
            std::thread::sleep(wait);
        }
        match grab(&mut queue, &mut state, &manager, &output, &buffer) {
            Ok(true) => {}
            Ok(false) => break Ok(()), // output gone: keep what we have
            Err(_) if STOP.load(Ordering::Relaxed) => break Ok(()),
            Err(e) => break Err(e.to_string()),
        }
    };

    drop(pipe); // end of input makes ffmpeg finish the file
    let status = ffmpeg.wait()?;
    result?;
    if !status.success() {
        return Err(format!("ffmpeg exited with {status}").into());
    }
    Ok(())
}

// Copies the current screen into `buffer`. Returns false if the compositor refused.
fn grab(
    queue: &mut EventQueue<State>,
    state: &mut State,
    manager: &ZwlrScreencopyManagerV1,
    output: &wl_output::WlOutput,
    buffer: &wl_buffer::WlBuffer,
) -> Result<bool, Error> {
    state.buffer_done = false;
    state.ready = false;
    state.failed = false;
    let frame = manager.capture_output(1, output, &queue.handle(), ());
    while !state.buffer_done && !state.failed {
        queue.blocking_dispatch(state)?;
    }
    if !state.failed {
        frame.copy(buffer);
        while !state.ready && !state.failed {
            queue.blocking_dispatch(state)?;
        }
    }
    frame.destroy();
    Ok(!state.failed)
}

// wl_shm formats are little-endian: XRGB8888 is stored as bytes B, G, R, X.
fn ffmpeg_pix_fmt(format: WEnum<wl_shm::Format>) -> Option<&'static str> {
    match format {
        WEnum::Value(wl_shm::Format::Xrgb8888) => Some("bgr0"),
        WEnum::Value(wl_shm::Format::Argb8888) => Some("bgra"),
        WEnum::Value(wl_shm::Format::Xbgr8888) => Some("rgb0"),
        WEnum::Value(wl_shm::Format::Abgr8888) => Some("rgba"),
        _ => None,
    }
}

impl Dispatch<ZwlrScreencopyFrameV1, ()> for State {
    fn event(
        state: &mut Self,
        _: &ZwlrScreencopyFrameV1,
        event: zwlr_screencopy_frame_v1::Event,
        _: &(),
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        use zwlr_screencopy_frame_v1::Event;
        match event {
            Event::Buffer { format, width, height, stride } => {
                state.shm_buffer = Some((format, width, height, stride))
            }
            Event::BufferDone => state.buffer_done = true,
            Event::Flags { flags } => {
                state.y_invert = matches!(flags, WEnum::Value(f) if f.contains(zwlr_screencopy_frame_v1::Flags::YInvert))
            }
            Event::Ready { .. } => state.ready = true,
            Event::Failed => state.failed = true,
            _ => {}
        }
    }
}

impl Dispatch<wl_output::WlOutput, usize> for State {
    fn event(
        state: &mut Self,
        _: &wl_output::WlOutput,
        event: wl_output::Event,
        idx: &usize,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
        if let wl_output::Event::Name { name } = event {
            state.outputs[*idx].1 = Some(name);
        }
    }
}

impl Dispatch<wl_registry::WlRegistry, GlobalListContents> for State {
    fn event(
        _: &mut Self,
        _: &wl_registry::WlRegistry,
        _: wl_registry::Event,
        _: &GlobalListContents,
        _: &Connection,
        _: &QueueHandle<Self>,
    ) {
    }
}

delegate_noop!(State: ignore wl_shm::WlShm);
delegate_noop!(State: wl_shm_pool::WlShmPool);
delegate_noop!(State: ignore wl_buffer::WlBuffer);
delegate_noop!(State: ZwlrScreencopyManagerV1);

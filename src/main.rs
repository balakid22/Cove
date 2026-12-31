#[macro_use]
mod native;
mod app;
mod bench;
mod board;
mod check;
mod images;
mod lab;
mod media;
mod model;
mod motion;
mod net;
mod planner;
mod replay;
mod settings;
mod shelf;
mod signal;
mod tap;
mod ui;
mod updates;
use native::*;
fn main() {
    let args: Vec<_> = std::env::args_os()
        .map(|a| a.to_string_lossy().into_owned())
        .collect();
    // The distributed bundle never exposes the developer fixture commands.
    let cmd = if cfg!(feature = "diagnostics") {
        args.get(1).map(String::as_str)
    } else {
        None
    };
    match cmd {
        Some("compute") => replay::compute(),
        Some("vectors") if args.len() == 3 => replay::vectors(&args[2]),
        _ => {
            let _pool = Pool::new();
            let a = m!(cls("NSApplication"), "sharedApplication");
            m!(a,"setActivationPolicy:",1isize=>isize;bool);
            v!(a, "finishLaunching");
            match cmd {
                Some("ui")
                    if args
                        .last()
                        .and_then(|s| s.parse::<u32>().ok())
                        .is_some_and(|v| v <= 500) =>
                {
                    bench::run(&args)
                }
                Some("--self-check") => check::run(&args),
                _ => lab::run(a),
            }
        }
    }
}

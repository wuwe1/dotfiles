//! What every test file uses: the flake's test home, and running commands in it.
#![allow(dead_code)] // each test file is its own crate and uses only some of these
use std::path::Path;
use std::process::{Command, Stdio};
use std::sync::mpsc::{self, RecvTimeoutError};
use std::thread;
use std::time::Duration;

/// 仓库根目录：Cargo.toml 就放在仓库根
pub const ROOT: &str = env!("CARGO_MANIFEST_DIR");

/// The home of no one in particular that flake.nix builds from the modules, for this machine
pub fn home() -> String {
    let system = match (std::env::consts::ARCH, std::env::consts::OS) {
        ("aarch64", "macos") => "aarch64-darwin",
        ("x86_64", "linux") => "x86_64-linux",
        other => panic!("flake.nix builds no test home for {other:?}"),
    };
    format!("{ROOT}#homeConfigurations.test-{system}.config")
}

/// 运行命令并返回 stdout；退出码非零时连同 stderr 一起报失败
pub fn out(cmd: &mut Command) -> String {
    cmd.stdin(Stdio::null());
    let o = cmd.output().unwrap_or_else(|e| panic!("{cmd:?}: {e}"));
    assert!(
        o.status.success(),
        "{cmd:?}: {}\n{}",
        o.status,
        String::from_utf8_lossy(&o.stderr)
    );
    String::from_utf8(o.stdout).expect("stdout is UTF-8")
}

pub fn nix(args: &[&str]) -> String {
    out(Command::new("nix").args(args))
}

/// 在 git hook 里跑测试时，外层会带着这些变量；临时仓库里的 git 若继承了它们，
/// 就会去改本仓库
pub const GIT_ENV: [&str; 3] = ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE"];

pub fn git(repo: &Path, args: &[&str]) {
    let mut cmd = Command::new("git");
    cmd.args(args).current_dir(repo);
    for var in GIT_ENV {
        cmd.env_remove(var);
    }
    out(&mut cmd);
}

/// 对应 node:test 的 `timeout: 120_000`：nvim 或 yazi 卡住时，只让这一个测试失败，
/// 不拖住整个测试集
pub fn within<T: Send + 'static>(limit: Duration, f: impl FnOnce() -> T + Send + 'static) -> T {
    let (tx, rx) = mpsc::channel();
    let worker = thread::spawn(move || {
        let _ = tx.send(f());
    });
    match rx.recv_timeout(limit) {
        Ok(value) => value,
        // 发送端还没发送就被丢弃，说明 f panic 了：把它的 panic 原样抛出
        Err(RecvTimeoutError::Disconnected) => match worker.join() {
            Err(panic) => std::panic::resume_unwind(panic),
            Ok(()) => unreachable!("the worker sent nothing yet returned"),
        },
        Err(RecvTimeoutError::Timeout) => panic!("timed out after {limit:?}"),
    }
}

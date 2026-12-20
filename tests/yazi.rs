//! yazi as home-manager deploys it (yazi.nix), drawn by a tmux of its own in a scratch repository.
use regex::Regex;
use serde_json::{Value, json};
use std::{
    fs,
    os::unix::fs::symlink,
    process::Command,
    thread,
    time::{Duration, Instant},
};

mod common;
use common::*;

mod yazi {
    use super::*;

    /// 判断终端是否把 `name` 画成 faint：从屏幕顶部重放 SGR escape，直到 name 的第一个字符，
    /// 因为先前设置的属性会一直生效到被重置。38;2;r;g;b 里的 2 表示 RGB 颜色，不是 faint。
    /// name 不在屏幕上时返回 None
    fn faint(screen: &str, name: &str) -> Option<bool> {
        // 原版用的是 lookbehind `(?<=\s|m)`，regex crate 不支持，改为捕获 name 本身
        let at = Regex::new(&format!(r"(?:\s|m)({})\s", regex::escape(name)))
            .unwrap()
            .captures(screen)?
            .get(1)?
            .start();
        let mut on = false;
        for caps in Regex::new(r"\x1b\[([0-9;]*)m")
            .unwrap()
            .captures_iter(&screen[..at])
        {
            let p: Vec<&str> = caps[1].split(';').collect();
            let mut i = 0;
            while i < p.len() {
                match p[i] {
                    "38" | "48" | "58" => i += if p.get(i + 1) == Some(&"5") { 2 } else { 4 },
                    "" | "0" | "22" => on = false,
                    "2" => on = true,
                    _ => {}
                }
                i += 1;
            }
        }
        Some(on)
    }

    #[test]
    fn faint_replays_sgr_up_to_the_name() {
        assert_eq!(faint("\x1b[2mbuild.log \x1b[0m", "build.log"), Some(true));
        // 38;2;r;g;b 里的 2 是 RGB，不是 faint
        assert_eq!(
            faint("\x1b[38;2;2;2;2mREADME.md ", "README.md"),
            Some(false)
        );
        assert_eq!(faint("\x1b[2m x\x1b[22m src ", "src"), Some(false));
        assert_eq!(faint("\x1b[2m x\x1b[38;5;2m src ", "src"), Some(true));
        // name 里的 '.' 只匹配字面的点
        assert_eq!(faint(" buildxlog ", "build.log"), None);
    }

    /// 测试专用的 tmux server：Drop 时 kill-server，在删除临时目录之前执行
    #[cfg(unix)]
    struct Tmux {
        exe: String,
        sock: std::path::PathBuf,
        cwd: std::path::PathBuf,
    }

    #[cfg(unix)]
    impl Tmux {
        fn cmd(&self, args: &[&str]) -> Command {
            let mut cmd = Command::new(&self.exe);
            cmd.arg("-S")
                .arg(&self.sock)
                .args(["-f", "/dev/null"])
                .args(args)
                .current_dir(&self.cwd);
            // server 从启动它的这个命令继承环境，yazi 的 git 插件又从 server 继承：
            // 不能让外层的 GIT_DIR 等变量传到临时仓库
            for var in GIT_ENV {
                cmd.env_remove(var);
            }
            cmd
        }

        fn run(&self, args: &[&str]) -> String {
            out(&mut self.cmd(args))
        }
    }

    #[cfg(unix)]
    impl Drop for Tmux {
        fn drop(&mut self) {
            let _ = self.cmd(&["kill-server"]).output();
        }
    }

    /// 用单引号包起来交给 sh，带空格的路径也能用
    #[cfg(unix)]
    fn sq(s: impl std::fmt::Display) -> String {
        format!("'{}'", s.to_string().replace('\'', r"'\''"))
    }

    #[cfg(unix)]
    #[test]
    fn yazi_dims_the_names_gitignore_leaves_out_and_only_those() {
        within(Duration::from_secs(120), || {
            let home = home();
            let yazi = format!("{home}.programs.yazi");
            let files = format!("{home}.xdg.configFile");
            let config = [
                "yazi.toml",
                "keymap.toml",
                "theme.toml",
                "init.lua",
                "plugins/git.yazi",
            ];

            // 只用 faint，不带颜色：终端主题能把具名颜色变成任何颜色（Ghostty 的 Claude 主题
            // 把 darkgray 变成了橙色），而自带的 RGB 颜色在 light 和 dark 里总有一边不协调
            let ignored: Value = serde_json::from_str(&nix(&[
                "eval",
                "--json",
                &format!("{yazi}.theme.git.ignored"),
            ]))
            .unwrap();
            assert_eq!(
                ignored,
                json!({ "dim": true }),
                "theme.git.ignored: faint, with no color"
            );

            let mut attrs = vec![format!("{yazi}.finalPackage")];
            attrs.extend(
                config
                    .iter()
                    .map(|f| format!(r#"{files}."yazi/{f}".source"#)),
            );
            let mut args = vec!["build", "--no-link", "--print-out-paths"];
            args.extend(attrs.iter().map(String::as_str));
            let paths: Vec<String> = nix(&args).lines().map(str::to_owned).collect();
            let [bin, sources @ ..] = paths.as_slice() else {
                panic!("nix build printed {paths:?}");
            };

            // the tmux of the nixpkgs flake.lock pins
            let tmux = nix(&[
                "build",
                "--no-link",
                "--print-out-paths",
                "--inputs-from",
                ROOT,
                "nixpkgs#tmux^out",
            ]);
            let tmux = tmux.trim();
            let tmp = tempfile::Builder::new().prefix("yazi-").tempdir().unwrap();
            let dir = tmp.path();
            let tmux = Tmux {
                exe: format!("{tmux}/bin/tmux"),
                sock: dir.join("tmux"),
                cwd: dir.to_owned(),
            };

            let cfg = dir.join("cfg");
            fs::create_dir_all(cfg.join("plugins")).unwrap();
            for (f, source) in config.iter().zip(sources) {
                symlink(source, cfg.join(f)).unwrap();
            }

            let repo = dir.join("repo");
            fs::create_dir_all(repo.join("src")).unwrap();
            fs::create_dir(repo.join("target")).unwrap();
            fs::write(repo.join(".gitignore"), "target/\n*.log\n").unwrap();
            fs::write(repo.join("src/main.rs"), "fn main() {}\n").unwrap();
            fs::write(repo.join("build.log"), "x\n").unwrap();
            fs::write(repo.join("README.md"), "r\n").unwrap();
            git(&repo, &["init", "-q"]);

            let command = format!(
                "env {} {} {} {} {}",
                sq(format!("HOME={}", dir.display())),
                sq(format!("YAZI_CONFIG_HOME={}", cfg.display())),
                sq(format!(
                    "PATH={}",
                    std::env::var("PATH").unwrap_or_default()
                )),
                sq(format!("{bin}/bin/yazi")),
                sq(repo.display()),
            );
            tmux.run(&["new-session", "-d", "-x", "100", "-y", "12", &command]);
            // git 状态在第一次绘制之后才到
            let until = Instant::now() + Duration::from_secs(30);
            let mut screen = String::new();
            while Instant::now() < until && faint(&screen, "build.log") != Some(true) {
                thread::sleep(Duration::from_millis(300));
                screen = tmux.run(&["capture-pane", "-p", "-e"]);
            }
            let fix =
                "init.lua reads git.yazi state; check its CODES and st.dirs/st.repos in main.lua";
            for name in ["build.log", "target"] {
                assert_eq!(
                    faint(&screen, name),
                    Some(true),
                    "{name} is not faint: {fix}\n{screen}"
                );
            }
            for name in ["src", "README.md"] {
                assert_eq!(
                    faint(&screen, name),
                    Some(false),
                    "{name} is faint, or not on the screen:\n{screen}"
                );
            }
        });
    }
}

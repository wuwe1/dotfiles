//! The editor as home-manager deploys it (nvim.nix), run headless in a scratch repository.
use std::path::Path;
use std::process::{Command, Stdio};

use serde_json::Value;
#[cfg(unix)]
use {
    serde_json::json,
    std::{
        fs,
        os::unix::fs::{PermissionsExt, symlink},
        sync::{
            OnceLock,
            mpsc::{self, RecvTimeoutError},
        },
        thread,
        time::Duration,
    },
};

/// 仓库根目录：Cargo.toml 就放在仓库根
const ROOT: &str = env!("CARGO_MANIFEST_DIR");

/// The home of no one in particular that flake.nix builds from the modules, for this machine
fn home() -> String {
    let system = match (std::env::consts::ARCH, std::env::consts::OS) {
        ("aarch64", "macos") => "aarch64-darwin",
        ("x86_64", "linux") => "x86_64-linux",
        other => panic!("flake.nix builds no test home for {other:?}"),
    };
    format!("{ROOT}#homeConfigurations.test-{system}.config")
}

/// 运行命令并返回 stdout；退出码非零时连同 stderr 一起报失败
fn out(cmd: &mut Command) -> String {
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

fn nix(args: &[&str]) -> String {
    out(Command::new("nix").args(args))
}

/// 在 git hook 里跑测试时，外层会带着这些变量；临时仓库里的 git 若继承了它们，
/// 就会去改本仓库
#[cfg(unix)]
const GIT_ENV: [&str; 3] = ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE"];

#[cfg(unix)]
fn git(repo: &Path, args: &[&str]) {
    let mut cmd = Command::new("git");
    cmd.args(args).current_dir(repo);
    for var in GIT_ENV {
        cmd.env_remove(var);
    }
    out(&mut cmd);
}

/// 对应 node:test 的 `timeout: 120_000`：nvim 或 yazi 卡住时，只让这一个测试失败，
/// 不拖住整个测试集
#[cfg(unix)]
fn within<T: Send + 'static>(limit: Duration, f: impl FnOnce() -> T + Send + 'static) -> T {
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

mod nvim {
    use super::*;
    use std::cmp::Ordering;
    use std::iter::Peekable;
    use std::str::Chars;

    /// 按 JS `localeCompare(b, undefined, { numeric: true })` 的方式比较版本号：
    /// 数字段按数值比较
    fn natural_cmp(a: &str, b: &str) -> Ordering {
        fn digits(s: &mut Peekable<Chars<'_>>) -> String {
            let mut d = String::new();
            while let Some(c) = s.next_if(char::is_ascii_digit) {
                d.push(c);
            }
            d
        }
        let (mut a, mut b) = (a.chars().peekable(), b.chars().peekable());
        loop {
            let order = match (a.peek().copied(), b.peek().copied()) {
                (None, None) => return Ordering::Equal,
                (None, Some(_)) => return Ordering::Less,
                (Some(_), None) => return Ordering::Greater,
                (Some(x), Some(y)) if x.is_ascii_digit() && y.is_ascii_digit() => {
                    let (x, y) = (digits(&mut a), digits(&mut b));
                    let (x, y) = (x.trim_start_matches('0'), y.trim_start_matches('0'));
                    x.len().cmp(&y.len()).then_with(|| x.cmp(y))
                }
                (Some(x), Some(y)) => {
                    a.next();
                    b.next();
                    x.cmp(&y)
                }
            };
            if order.is_ne() {
                return order;
            }
        }
    }

    #[test]
    fn versions_compare_number_by_number() {
        assert_eq!(natural_cmp("0.12.0", "0.11.5"), Ordering::Greater);
        assert_eq!(natural_cmp("0.10.0", "0.9.5"), Ordering::Greater);
        assert_eq!(natural_cmp("0.11.5", "0.11.5"), Ordering::Equal);
        assert_eq!(natural_cmp("0.11", "0.11.1"), Ordering::Less);
    }

    // package.nix 构建的 Neovim 比 nixpkgs 里的新；等 nixpkgs 追上来，它就只是同一件事的第二种写法了
    #[test]
    fn package_nix_is_newer_than_nixpkgs_neovim() {
        let expr = format!(
            r#"let
          flake = builtins.getFlake "git+file://{ROOT}";
          pkgs = flake.inputs.nixpkgs.legacyPackages.${{builtins.currentSystem}};
        in [ (import {ROOT}/nvim/package.nix pkgs).version pkgs.neovim-unwrapped.version ]"#
        );
        let (ours, nixpkgs): (String, String) =
            serde_json::from_str(&nix(&["eval", "--json", "--impure", "--expr", &expr])).unwrap();
        assert!(
            natural_cmp(&ours, &nixpkgs).is_gt(),
            "nixpkgs has Neovim {nixpkgs} now: delete nvim/package.nix and its line in nvim.nix, and this test"
        );
    }

    /// 测试用的 nvim，和部署出去的一致：用 home-manager 部署的 nvim、配置和插件，
    /// 在一个装有指定文件的仓库里以 headless 方式运行。data 和 state 目录都是空的，
    /// 这样早先手动装的东西（~/.local/share/nvim/site）就顶替不了仓库声明的内容
    #[cfg(unix)]
    #[derive(Default)]
    struct Run<'a> {
        /// 路径到内容：先提交，再把 changed 里列出的文件改成对应内容
        files: &'a [(&'a str, &'a str)],
        changed: &'a [(&'a str, &'a str)],
        /// 传给 nvim 的参数，要打开的文件也在其中
        args: &'a [&'a str],
        /// 文件打开后运行的 Lua；它写到 stdout 的内容就是结果
        lua: String,
        /// 追加到环境变量中；bin 往一个放在 PATH 最前面的目录里放程序
        env: &'a [(&'a str, &'a str)],
        bin: Option<&'a dyn Fn(&Path)>,
        /// 像 :trust 那样标为可信的文件（exrc 只运行这些）
        trust: &'a [&'a str],
    }

    #[cfg(unix)]
    fn nvim(run: Run) -> String {
        use sha2::{Digest, Sha256};

        static BUILT: OnceLock<(String, String)> = OnceLock::new();
        let (exe, home_files) = BUILT.get_or_init(|| {
            let home = home();
            let paths = nix(&[
                "build",
                "--no-link",
                "--print-out-paths",
                &format!("{home}.programs.neovim.finalPackage"),
                &format!("{home}.home-files"),
            ]);
            let mut lines = paths.lines().map(str::to_owned);
            (
                lines.next().expect("nvim"),
                lines.next().expect("home-files"),
            )
        });
        let tmp = tempfile::Builder::new().prefix("nvim-").tempdir().unwrap();
        let dir = tmp.path();
        let repo = dir.join("repo");
        let write = |texts: &[(&str, &str)]| {
            for (name, text) in texts {
                let file = repo.join(name);
                fs::create_dir_all(file.parent().unwrap()).unwrap();
                fs::write(file, text).unwrap();
            }
        };
        write(run.files);
        git(&repo, &["init", "-q"]);
        git(&repo, &["add", "-A"]);
        git(
            &repo,
            &[
                "-c",
                "user.name=t",
                "-c",
                "user.email=t@t",
                "commit",
                "-q",
                "-m",
                "files",
            ],
        );
        write(run.changed);
        let pack = dir.join("data/nvim/site/pack");
        fs::create_dir_all(&pack).unwrap();
        symlink(
            format!("{home_files}/.local/share/nvim/site/pack/hm"),
            pack.join("hm"),
        )
        .unwrap();
        // vim.secure 的信任列表：每行是文件的 sha256 和它的真实路径
        let trusted: String = run
            .trust
            .iter()
            .map(|name| {
                let file = fs::canonicalize(repo.join(name)).unwrap();
                let sum = hex::encode(Sha256::digest(fs::read(&file).unwrap()));
                format!("{sum} {}\n", file.display())
            })
            .collect();
        fs::create_dir_all(dir.join("state/nvim")).unwrap();
        fs::write(dir.join("state/nvim/trust"), trusted).unwrap();
        let bin = dir.join("bin");
        fs::create_dir(&bin).unwrap();
        if let Some(fill) = run.bin {
            fill(&bin);
        }
        let mut cmd = Command::new(format!("{exe}/bin/nvim"));
        cmd.arg("--headless")
            .args(run.args)
            .arg("-c")
            .arg(format!("lua {}", run.lua))
            .args(["-c", "qa!"])
            .current_dir(&repo)
            // 环境里只有下面这些：PATH 上没有 language server，和在项目 devShell 之外一样；
            // 外层的 GIT_DIR 等变量也因此传不进 gitsigns 调用的 git
            .env_clear()
            .env("HOME", dir)
            .env("PATH", format!("{}:/usr/bin:/bin", bin.display()))
            .env("XDG_CONFIG_HOME", format!("{home_files}/.config"))
            .env("XDG_DATA_HOME", dir.join("data"))
            .env("XDG_STATE_HOME", dir.join("state"))
            .env("XDG_CACHE_HOME", dir.join("cache"))
            .envs(run.env.iter().copied());
        out(&mut cmd)
    }

    // 颜色只在一处设定：终端的主题。每个程序都只用终端的 16 色绘制，所以看起来一致，
    // 换主题时也跟着变。这里检查 nvim
    mod colors {
        use super::*;

        const FIX: &str = "draw with one of the 16 terminal colors (ctermfg/ctermbg 0-15), never a color of its own: the Ghostty theme picks the colors";

        /// 在 light 或 dark 背景下加载主题后（之后可能再切换一次背景），
        /// 取出每个 highlight group 沿 link 解析后的结果
        #[cfg(unix)]
        fn highlights(background: &str, then: Option<&str>) -> Value {
            static NVIM: OnceLock<String> = OnceLock::new();
            let exe = NVIM.get_or_init(|| {
                nix(&[
                    "build",
                    "--no-link",
                    "--print-out-paths",
                    &format!("{}.programs.neovim.finalPackage", home()),
                ])
                .trim()
                .to_owned()
            });
            let then = then
                .map(|t| format!("vim.o.background = '{t}'"))
                .unwrap_or_default();
            let lua = format!(
                r#"
    vim.o.background = '{background}'
    vim.cmd.colorscheme('terminal')
    {then}
    local all = {{}}
    for name in pairs(vim.api.nvim_get_hl(0, {{}})) do
      all[name] = vim.api.nvim_get_hl(0, {{ name = name, link = false }})
    end
    io.stdout:write(vim.json.encode({{ termguicolors = vim.o.termguicolors, groups = all }}))"#
            );
            let rtp = Path::new(ROOT).join("nvim");
            let json = out(Command::new(format!("{exe}/bin/nvim"))
                .args(["--clean", "--headless", "--cmd"])
                .arg(format!("set rtp^={}", rtp.display()))
                .arg("-c")
                .arg(format!("lua {lua}"))
                .args(["-c", "qa!"]));
            serde_json::from_str(&json).unwrap()
        }

        #[cfg(unix)]
        fn draws_only_with_its_16_colors_and_colors_the_code(background: &str) {
            let hl = highlights(background, None);
            assert_eq!(
                hl["termguicolors"], false,
                "nvim on 24-bit color draws its own colors: {FIX}"
            );
            let groups = hl["groups"].as_object().expect("groups");
            for (name, group) in groups {
                for key in ["ctermfg", "ctermbg"] {
                    let c = &group[key];
                    assert!(
                        c.is_null() || c.as_u64().is_some_and(|c| c <= 15),
                        "{name} uses color {c}: {FIX}"
                    );
                }
            }
            // tree-sitter 在代码里标出的这些角色都要有颜色，否则 nvim 看起来就像没加载主题
            for role in [
                "@comment",
                "@string",
                "@function",
                "@keyword",
                "@type",
                "@constant",
                "@number",
            ] {
                assert!(
                    groups.get(role).is_some_and(|g| !g["ctermfg"].is_null()),
                    "{role} has no color: give it one of the 16"
                );
            }
        }

        #[cfg(unix)]
        #[test]
        fn nvim_on_a_light_terminal_draws_only_with_its_16_colors_and_colors_the_code() {
            draws_only_with_its_16_colors_and_colors_the_code("light");
        }

        #[cfg(unix)]
        #[test]
        fn nvim_on_a_dark_terminal_draws_only_with_its_16_colors_and_colors_the_code() {
            draws_only_with_its_16_colors_and_colors_the_code("dark");
        }

        #[cfg(unix)]
        #[test]
        fn nvim_takes_the_new_background_when_the_terminal_turns_light_or_dark() {
            assert_eq!(
                highlights("light", Some("dark"))["groups"]["Visual"],
                highlights("dark", None)["groups"]["Visual"]
            );
            assert_eq!(
                highlights("dark", Some("light"))["groups"]["Visual"],
                highlights("light", None)["groups"]["Visual"]
            );
        }
    }

    // 用部署出去的 nvim 打开日常会碰到的文件：每个都有高亮，屏幕上除了文件内容什么都没有
    #[cfg(unix)]
    mod files {
        use super::*;

        const SAMPLES: [(&str, &str); 10] = [
            ("a.ts", "export const a: number = 1\n"),
            ("a.nix", "{ a = 1; }\n"),
            ("a.lua", "local a = 1\n"),
            ("a.py", "a = 1\n"),
            ("a.md", "# A\n\n```sh\necho a\n```\n"),
            ("a.yaml", "a: 1\n"),
            ("a.sh", "echo a\n"),
            ("a.fish", "echo a\n"),
            ("a.json", "{ \"a\": 1 }\n"),
            ("a.toml", "a = 1\n"),
        ];

        #[test]
        fn nvim_highlights_the_everyday_files_and_shows_no_error() {
            within(Duration::from_secs(120), || {
                let args: Vec<&str> = SAMPLES.iter().map(|(name, _)| *name).collect();
                let out = nvim(Run {
                    files: &SAMPLES,
                    args: &args,
                    lua: r#"
      local seen = {}
      for _, name in ipairs(vim.fn.argv()) do
        vim.cmd.edit(name)
        seen[name] = vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil
      end
      vim.wait(1000)
      local messages = vim.api.nvim_exec2('messages', { output = true }).output
      io.stdout:write(vim.json.encode({ highlighted = seen, messages = messages, errmsg = vim.v.errmsg }))"#
                        .into(),
                    ..Default::default()
                });
                let r: Value = serde_json::from_str(&out).unwrap();
                for (name, _) in SAMPLES {
                    assert!(
                        r["highlighted"][name] == true,
                        "{name} is not highlighted: add its parser to nvim-treesitter.withPlugins in nvim.nix"
                    );
                }
                assert_eq!(r["errmsg"], "", "nvim showed an error");
                assert_eq!(
                    r["messages"].as_str().map(str::trim),
                    Some(""),
                    "nvim showed messages on opening files"
                );
            });
        }
    }

    // 项目可以在根目录的 .nvim.lua 里（exrc）往共享的 baseline 上加东西，前提是它已被标为可信（:trust）；
    // 没人标过可信的不会运行
    #[cfg(unix)]
    mod project {
        use super::*;

        const FILES: [(&str, &str); 2] = [
            (
                ".nvim.lua",
                "vim.o.shiftwidth = 4\nvim.g.project = 'loaded'\n",
            ),
            ("src/a.ts", "export const a = 1\n"),
        ];
        const LUA: &str = "io.stdout:write(vim.json.encode({ sw = vim.bo.shiftwidth, et = vim.bo.expandtab, project = vim.g.project or vim.NIL }))";

        fn run(trust: &'static [&'static str]) -> Value {
            let out = nvim(Run {
                files: &FILES,
                args: &["src/a.ts"],
                lua: LUA.into(),
                trust,
                ..Default::default()
            });
            serde_json::from_str(&out).unwrap()
        }

        #[test]
        fn a_trusted_projects_nvim_lua_runs_on_top_of_the_baseline() {
            within(Duration::from_secs(120), || {
                // shiftwidth 取项目的设置，expandtab 仍是 baseline 的
                assert_eq!(
                    run(&[".nvim.lua"]),
                    json!({ "sw": 4, "et": true, "project": "loaded" })
                );
            });
        }

        #[test]
        fn an_untrusted_nvim_lua_does_not_run() {
            within(Duration::from_secs(120), || {
                assert_eq!(run(&[]), json!({ "sw": 2, "et": true, "project": null }));
            });
        }
    }

    // 用 nvim 审阅 agent 写的代码：把某几行指给 agent，stage 一处改动就算接受它，
    // 并列出还没接受的改动
    #[cfg(unix)]
    mod review {
        use super::*;

        fn lines(n: u32, f: impl Fn(u32) -> String) -> String {
            (1..=n).map(f).collect::<Vec<_>>().join("\n") + "\n"
        }

        fn original() -> String {
            lines(12, |i| format!("const a{i} = {i}"))
        }

        fn keys(k: &str) -> String {
            format!("vim.api.nvim_feedkeys(vim.keycode('{k}'), 'xt', false)")
        }

        #[test]
        fn a_change_staged_is_accepted_and_only_the_rest_are_listed() {
            within(Duration::from_secs(120), || {
                let original = original();
                let changed =
                    original
                        .replacen("a2 = 2", "a2 = 20", 1)
                        .replacen("a10 = 10", "a10 = 100", 1);
                let lua = format!(
                    r#"
      local function hunks() return #(require('gitsigns').get_hunks() or {{}}) end
      assert(vim.wait(5000, function() return hunks() == 2 end), 'gitsigns saw no changes')
      {stage}
      assert(vim.wait(5000, function() return hunks() == 1 end), 'the change was not staged')
      {list}
      assert(vim.wait(5000, function() return #vim.fn.getqflist() > 0 end), 'no list')
      io.stdout:write(vim.json.encode(vim.tbl_map(function(e) return e.lnum end, vim.fn.getqflist())))"#,
                    stage = keys("2G<Space>hs"),
                    list = keys("<Space>hl"),
                );
                let out = nvim(Run {
                    files: &[("src/a.ts", original.as_str())],
                    changed: &[("src/a.ts", changed.as_str())],
                    args: &["src/a.ts"],
                    lua,
                    ..Default::default()
                });
                let listed: Vec<u64> = serde_json::from_str(&out).unwrap();
                assert_eq!(listed, [10], "the list holds the change at line 10 only");
            });
        }

        // 一个假的 herdr，带三个 agent：一个在仓库里，一个在仓库的上一级，一个在别处；
        // 收到的其他请求都记到 asked 文件里
        const FAKE_HERDR: &str = r#"#!/bin/sh
if [ "$1 $2" = "agent list" ]; then
  printf '{"result":{"agents":[%s,%s,%s]}}' \
    '{"agent":"claude","pane_id":"w0:p9","cwd":"/elsewhere"}' \
    "{\"agent\":\"pi\",\"pane_id\":\"w2:p1\",\"cwd\":\"$(cd .. && pwd -P)\"}" \
    "{\"agent\":\"claude\",\"pane_id\":\"w1:p2\",\"cwd\":\"$(pwd -P)\"}"
else
  printf '%s|' "$@" >> "{dir}/asked"; echo >> "{dir}/asked"
fi
"#;

        #[test]
        fn leader_a_asks_which_agent_once_then_sends_there_leader_shift_a_asks_again() {
            within(Duration::from_secs(120), || {
                let fake = |dir: &Path| {
                    let herdr = dir.join("herdr");
                    fs::write(
                        &herdr,
                        FAKE_HERDR.replace("{dir}", &dir.display().to_string()),
                    )
                    .unwrap();
                    fs::set_permissions(&herdr, fs::Permissions::from_mode(0o755)).unwrap();
                };
                let original = original();
                // vim.ui.select 第一次选列出的第一个 agent，第二次选第二个
                let lua = format!(
                    r#"
      local picks, shown = 0, {{}}
      vim.ui.select = function(items, _, done)
        picks = picks + 1
        shown[#shown + 1] = table.concat(vim.tbl_map(function(a) return a.pane_id end, items), ' ')
        done(items[picks])
      end
      {range}
      {line}
      {again}
      local asked = vim.fs.dirname(vim.fn.exepath('herdr')) .. '/asked'
      io.stdout:write(vim.json.encode({{ shown = shown, asked = vim.fn.readfile(asked) }}))"#,
                    range = keys("2GVj<Space>a"),
                    line = keys("4G<Space>a"),
                    again = keys("5G<Space>A"),
                );
                let out = nvim(Run {
                    files: &[("src/a.ts", original.as_str())],
                    args: &["src/a.ts"],
                    env: &[("HERDR_PANE_ID", "w9:p1")],
                    bin: Some(&fake as &dyn Fn(&Path)),
                    lua,
                    ..Default::default()
                });
                assert_eq!(
                    serde_json::from_str::<Value>(&out).unwrap(),
                    json!({
                        // 只问了两次，不是三次；文件所在目录的 agent 排在最前
                        "shown": ["w1:p2 w2:p1 w0:p9", "w1:p2 w2:p1 w0:p9"],
                        "asked": [
                            "pane|send-text|w1:p2|src/a.ts:2-3 |",
                            "agent|focus|w1:p2|",
                            "pane|send-text|w1:p2|src/a.ts:4 |",
                            "agent|focus|w1:p2|",
                            "pane|send-text|w2:p1|repo/src/a.ts:5 |",
                            "agent|focus|w2:p1|",
                        ],
                    })
                );
            });
        }
    }
}

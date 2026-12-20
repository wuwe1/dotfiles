//! Every module together, in the home of no one in particular that flake.nix builds.
use std::process::{Command, Stdio};

const ROOT: &str = env!("CARGO_MANIFEST_DIR");

fn system() -> &'static str {
    match (std::env::consts::ARCH, std::env::consts::OS) {
        ("aarch64", "macos") => "aarch64-darwin",
        ("x86_64", "linux") => "x86_64-linux",
        other => panic!("flake.nix builds no test home for {other:?}"),
    }
}

// 每个模块都能和其他模块一起构建出一个 home：选项名写错、两个模块设了冲突的值，这里就会失败
#[test]
fn the_modules_build_a_home_together() {
    let o = Command::new("nix")
        .args(["build", "--no-link"])
        .arg(format!(
            "{ROOT}#homeConfigurations.test-{}.activationPackage",
            system()
        ))
        .stdin(Stdio::null())
        .output()
        .unwrap();
    assert!(o.status.success(), "{}", String::from_utf8_lossy(&o.stderr));
}

// 一个要公开的仓库里不写谁来提交：git.nix 只管怎么用 git，身份由引用它的配置给
#[test]
fn git_names_no_one() {
    let o = Command::new("nix")
        .args(["eval", "--json"])
        .arg(format!(
            "{ROOT}#homeConfigurations.test-{}.config.programs.git.settings.user",
            system()
        ))
        .stdin(Stdio::null())
        .output()
        .unwrap();
    let user = String::from_utf8_lossy(&o.stdout);
    assert!(
        !o.status.success() || user.trim() == "{}" || user.trim() == "null",
        "git.nix sets {user}: leave user.name and user.email to the flake that uses it"
    );
}

// 测试只在一种机器上跑，构建的也只是这台机器的 home；另一个平台的至少要能求值（Linux 上
// Ghostty 的 systemd 服务曾在这里出错而没人发现）
#[test]
fn the_home_of_every_platform_evaluates() {
    for system in ["aarch64-darwin", "x86_64-linux"] {
        let o = Command::new("nix")
            .args(["eval", "--raw"])
            .arg(format!(
                "{ROOT}#homeConfigurations.test-{system}.activationPackage.drvPath"
            ))
            .stdin(Stdio::null())
            .output()
            .unwrap();
        assert!(
            o.status.success(),
            "{system}: {}",
            String::from_utf8_lossy(&o.stderr)
        );
    }
}

// 颜色只在一处设定：终端的主题。herdr 只用终端的 16 色绘制，不带自己的颜色
#[test]
fn herdr_draws_with_the_terminals_colors() {
    let o = Command::new("nix")
        .args(["eval", "--json"])
        .arg(format!(
            "{ROOT}#homeConfigurations.test-{}.config.dotfiles.herdr.settings.theme",
            system()
        ))
        .stdin(Stdio::null())
        .output()
        .unwrap();
    assert_eq!(
        String::from_utf8_lossy(&o.stdout).trim(),
        r#"{"name":"terminal"}"#,
        "herdr's [theme] is name = \"terminal\" and nothing else: draw with one of the 16 terminal colors, never a color of its own"
    );
}

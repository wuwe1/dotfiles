//! windows/: what only a Windows PC would find out, found here. pwsh is in the devShell.
mod common;

use common::{ROOT, out};
use regex::Regex;
use serde_json::Value;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

fn windows() -> PathBuf {
    Path::new(ROOT).join("windows")
}

fn scripts() -> Vec<PathBuf> {
    let mut found = Vec::new();
    let mut dirs = vec![windows()];
    while let Some(dir) = dirs.pop() {
        for e in fs::read_dir(dir).unwrap() {
            let p = e.unwrap().path();
            if p.is_dir() {
                dirs.push(p);
            } else if p.extension().is_some_and(|x| x == "ps1") {
                found.push(p);
            }
        }
    }
    assert!(found.len() >= 3, "only {found:?}");
    found
}

#[test]
fn every_powershell_script_parses() {
    let files: Vec<String> = scripts()
        .iter()
        .map(|p| format!("'{}'", p.display().to_string().replace('\'', "''")))
        .collect();
    let script = format!(
        r#"foreach ($f in {}) {{
  $e = $null
  [void][System.Management.Automation.Language.Parser]::ParseFile($f, [ref]$null, [ref]$e)
  foreach ($x in $e) {{ "${{f}}:$($x.Extent.StartLineNumber): $($x.Message)" }}
}}"#,
        files.join(", ")
    );
    let errors =
        out(Command::new("pwsh").args(["-NoProfile", "-NonInteractive", "-Command", &script]));
    assert_eq!(errors.trim(), "", "these do not parse");
}

// Windows PowerShell 5.1, which runs setup.ps1 first, reads a file without a BOM in the local code
// page (GBK on a Chinese Windows): a ✓ becomes three characters and can end a string
#[test]
fn a_script_with_more_than_ascii_starts_with_a_utf8_bom() {
    for p in scripts() {
        let bytes = fs::read(&p).unwrap();
        if bytes.iter().any(|b| !b.is_ascii()) {
            assert!(
                bytes.starts_with(b"\xEF\xBB\xBF"),
                "{}: save it as UTF-8 with a BOM",
                p.display()
            );
        }
    }
}

#[test]
fn every_file_setup_ps1_takes_from_beside_it_is_there() {
    let text = fs::read_to_string(windows().join("setup.ps1")).unwrap();
    let re = Regex::new(r"\$PSScriptRoot((?:\\[\w.-]+)+)").unwrap();
    let named: Vec<&str> = re
        .captures_iter(&text)
        .map(|c| c.get(1).unwrap().as_str())
        .collect();
    assert!(named.len() > 5, "setup.ps1 names only {named:?}");
    for rel in named {
        let path = rel
            .split('\\')
            .filter(|p| !p.is_empty())
            .fold(windows(), |p, s| p.join(s));
        assert!(
            path.exists(),
            "setup.ps1 reads {rel}, which is not in windows/"
        );
    }
}

// reg import takes a REGEDIT5 file in ASCII as well as in UTF-16; each value is under a key it can
// write from an administrator's session, and its comment says what it is for
#[test]
fn settings_reg_is_a_regedit5_file_of_commented_values() {
    let bytes = fs::read(windows().join("settings.reg")).unwrap();
    assert!(
        bytes.is_ascii(),
        "settings.reg: ASCII only, or save it as UTF-16 LE"
    );
    let text = String::from_utf8(bytes).unwrap();
    assert!(
        !text.replace("\r\n", "").contains('\n'),
        "settings.reg: CRLF line ends"
    );
    let lines: Vec<&str> = text.split("\r\n").collect();
    assert_eq!(lines[0], "Windows Registry Editor Version 5.00");
    let key = Regex::new(r"^\[HKEY_(CURRENT_USER|LOCAL_MACHINE)\\[^\]]+\]$").unwrap();
    // @ is the key's default value; "" would be read as a name
    let value = Regex::new(r#"^(@|"[^"]+")=(dword:[0-9a-f]{8}|"[^"]*")$"#).unwrap();
    let mut values = 0;
    for (i, l) in lines.iter().enumerate() {
        if l.starts_with('[') {
            assert!(key.is_match(l), "line {}: {l}", i + 1);
            assert!(
                lines[i - 1].starts_with("; "),
                "line {}: say above {l} what it is for",
                i + 1
            );
            assert!(
                value.is_match(lines[i + 1]),
                "line {}: {}",
                i + 2,
                lines[i + 1]
            );
            values += 1;
        }
    }
    assert!(values > 30, "only {values} values");
}

#[test]
fn packages_json_is_what_winget_import_reads_each_package_once() {
    let json: Value =
        serde_json::from_str(&fs::read_to_string(windows().join("packages.json")).unwrap())
            .unwrap();
    assert_eq!(
        json["$schema"],
        "https://aka.ms/winget-packages.schema.2.0.json"
    );
    let mut ids: Vec<&str> = json["Sources"]
        .as_array()
        .unwrap()
        .iter()
        .flat_map(|s| s["Packages"].as_array().unwrap())
        .map(|p| p["PackageIdentifier"].as_str().unwrap())
        .collect();
    let n = ids.len();
    ids.sort();
    ids.dedup();
    assert_eq!(ids.len(), n, "a package is listed twice");
}

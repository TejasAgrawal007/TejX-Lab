#![allow(dead_code)]

use std::{
    path::{Path, PathBuf},
    process::{Command, ExitCode},
};

use clap::Parser;
use serde_json::json;

const START: &str = "=== start of the output ===";
const ARGUMENTS: &str = "ENVIRONMENT_ALIAS_ARGUMENTS";

#[derive(Parser)]
#[command(disable_help_flag = true)]
struct Pixi {
    #[command(subcommand)]
    command: pixi_cli::Command,

    #[command(flatten)]
    options: pixi_cli::GlobalOptions,
}

pub fn run_when_asked() {
    if let Ok(arguments) = std::env::var(ARGUMENTS) {
        run_arguments(&arguments);
    }
}

fn run_arguments(arguments: &str) -> ! {
    let arguments: Vec<String> = serde_json::from_str(arguments).unwrap();
    let run = move || {
        ::std::println!("\n{START}");
        let pixi = Pixi::try_parse_from(arguments).unwrap_or_else(|error| error.exit());
        let runtime = tokio::runtime::Runtime::new().unwrap();
        let command = Box::pin(pixi_cli::execute_command(pixi.command, &pixi.options));
        match runtime.block_on(command) {
            Ok(code) => code == ExitCode::SUCCESS,
            Err(error) => {
                error.chain().for_each(|e| ::std::eprintln!("{e}"));
                if let Some(help) = error.help() {
                    ::std::eprintln!("{help}");
                }
                false
            }
        }
    };
    let thread = std::thread::Builder::new().stack_size(16 << 20);
    let success = thread.spawn(run).unwrap().join().unwrap_or(false);
    std::process::exit(if success { 0 } else { 1 })
}

pub struct Outcome {
    pub success: bool,
    pub stdout: String,
    pub stderr: String,
}

pub struct Folder(tempfile::TempDir);

impl Folder {
    pub fn new(manifest: &str) -> Self {
        let folder = Self(tempfile::tempdir().unwrap());
        for name in ["home", "work/scripts", "channel/linux-64"] {
            fs_err::create_dir_all(folder.0.path().join(name)).unwrap();
        }
        folder.publish(&["1.0.0", "2.0.0"]);
        folder.write(manifest);
        folder
    }

    pub fn work(&self) -> PathBuf {
        self.0.path().join("work")
    }

    fn channel(&self) -> String {
        ::std::format!("file://{}/channel", self.0.path().display())
    }

    pub fn publish(&self, versions: &[&str]) {
        for subdir in ["noarch", "linux-64"] {
            let mut packages = serde_json::Map::new();
            for name in ["numpy", "zlib"] {
                for version in versions.iter().filter(|_| subdir == "noarch") {
                    let package = json!({
                        "build": "0", "build_number": 0, "depends": [], "name": name,
                        "noarch": "generic", "size": 1, "subdir": subdir, "version": version,
                        "md5": "0".repeat(32), "sha256": "0".repeat(64),
                    });
                    packages.insert(::std::format!("{name}-{version}-0.conda"), package);
                }
            }
            let repodata = json!({
                "info": { "subdir": subdir }, "packages": {}, "packages.conda": packages,
                "repodata_version": 1,
            });
            let folder = self.0.path().join("channel").join(subdir);
            fs_err::create_dir_all(&folder).unwrap();
            fs_err::write(folder.join("repodata.json"), repodata.to_string()).unwrap();
        }
    }

    pub fn write(&self, manifest: &str) {
        let manifest = manifest.replace("CHANNEL", &self.channel());
        fs_err::write(self.work().join("pixi.toml"), manifest).unwrap();
    }

    pub fn root(&self) -> String {
        self.0.path().to_string_lossy().into_owned()
    }

    pub fn read(&self, name: &str) -> String {
        let text = fs_err::read_to_string(self.work().join(name)).unwrap();
        text.replace(&self.root(), "FOLDER")
    }

    pub fn manifest(&self) -> String {
        self.read("pixi.toml")
            .replace("file://FOLDER/channel", "CHANNEL")
    }

    pub fn locked(&self) -> Vec<String> {
        let lock = self.read("pixi.lock");
        let environments = lock.lines().skip_while(|line| *line != "environments:");
        environments
            .skip(1)
            .take_while(|line| line.starts_with(' '))
            .filter_map(|line| line.strip_prefix("  ")?.strip_suffix(':'))
            .filter(|name| !name.starts_with(' '))
            .map(str::to_string)
            .collect()
    }

    pub fn locked_packages(&self, environment: &str) -> Vec<String> {
        let lock = self.read("pixi.lock");
        let header = ::std::format!("  {environment}:");
        let lines = lock.lines().skip_while(|line| *line != header).skip(1);
        let lines = lines.take_while(|line| line.starts_with("   "));
        let packages = lines.filter_map(|line| line.trim().strip_prefix("- conda: "));
        let mut packages: Vec<_> = packages
            .map(|path| path.rsplit('/').next().unwrap().replace("-0.conda", ""))
            .collect();
        packages.sort();
        packages
    }

    pub fn pixi_with(&self, line: &str, variables: &[(&str, &str)]) -> Outcome {
        let home = self.0.path().join("home");
        let mut command = Command::new(std::env::current_exe().unwrap());
        for (name, _) in std::env::vars_os() {
            let text = name.to_string_lossy().to_ascii_uppercase();
            let ours = ["PIXI", "CONDA", "RATTLER"];
            if ours.iter().any(|prefix| text.starts_with(prefix)) {
                command.env_remove(&name);
            }
        }
        let mut arguments = ::std::vec!["pixi"];
        for (index, part) in line.split('\'').enumerate() {
            match index % 2 {
                0 => arguments.extend(part.split_whitespace()),
                _ => arguments.push(part),
            }
        }
        let output = command
            .args(["--exact", crate::RUNNER, "--nocapture"])
            .current_dir(self.work())
            .env(ARGUMENTS, serde_json::to_string(&arguments).unwrap())
            .env("HOME", &home)
            .env("PIXI_HOME", &home)
            .env("PIXI_CACHE_DIR", home.join("cache"))
            .env("NO_COLOR", "1")
            .envs(variables.iter().copied())
            .stdin(std::process::Stdio::null())
            .output()
            .unwrap();
        let text = |bytes: &[u8]| {
            let text = String::from_utf8_lossy(bytes);
            text.replace(&self.root(), "FOLDER")
        };
        let stdout = text(&output.stdout);
        let (_, stdout) = stdout.split_once(START).unwrap_or(("", &stdout));
        Outcome {
            success: output.status.success(),
            stdout: stdout.trim().to_string(),
            stderr: text(&output.stderr),
        }
    }

    pub fn pixi(&self, line: &str) -> Outcome {
        self.pixi_with(line, &[])
    }

    pub fn ok(&self, line: &str) -> Outcome {
        let outcome = self.pixi(line);
        let (out, err) = (&outcome.stdout, &outcome.stderr);
        ::std::assert!(outcome.success, "pixi {line}\n{out}\n{err}");
        outcome
    }

    pub fn refused(&self, line: &str) -> String {
        let before = self.manifest();
        let outcome = self.pixi(line);
        ::std::assert!(!outcome.success, "pixi {line}: should be refused");
        ::std::assert_eq!(self.manifest(), before, "pixi {line}: changed the file");
        self.ok("workspace environment list");
        outcome.stderr
    }
}

/// The files in a folder that a command may have written.
pub fn names(folder: &Path) -> Vec<String> {
    if !folder.exists() {
        return Vec::new();
    }
    let entries = fs_err::read_dir(folder).unwrap();
    let mut names: Vec<_> = entries
        .map(|entry| entry.unwrap().file_name().to_string_lossy().into_owned())
        .collect();
    names.sort();
    names
}

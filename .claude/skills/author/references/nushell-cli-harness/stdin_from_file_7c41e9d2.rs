#![cfg(unix)]

use ::std::{
    env,
    fs::{self, File},
    os::unix::{fs::symlink, process::CommandExt},
    path::{Path, PathBuf},
    process::{self, Command, Output, Stdio},
    thread,
    time::{Duration, Instant},
};

const INPUT: &[u8] = b"first\0line\r\n\xff\xfe\nlast line without newline";

struct Sandbox(PathBuf);

impl Drop for Sandbox {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

impl Sandbox {
    fn new(name: &str) -> Self {
        let dir = env::temp_dir().join(::std::format!("stdin_from_file_{name}_{}", process::id()));
        fs::create_dir_all(dir.join("bin")).expect("sandbox");
        symlink(
            ::std::env!("CARGO_BIN_EXE_reader_7c41e9d2"),
            dir.join("bin/reader"),
        )
        .expect("sandbox");
        fs::write(dir.join("typed.txt"), "typed").expect("sandbox");
        fs::write(dir.join("input.bin"), INPUT).expect("sandbox");
        Sandbox(dir)
    }

    fn nu(&self, args: &[&str]) -> Output {
        let _ = fs::remove_file(self.0.join("reader.log"));
        let nu = Path::new(::std::env!("CARGO_BIN_EXE_reader_7c41e9d2")).with_file_name("nu");
        let mut child = Command::new(nu)
            .arg("--no-config-file")
            .args(args)
            .current_dir(&self.0)
            .env("PATH", self.0.join("bin"))
            .env("HOME", &self.0)
            .env("READER_LOG", self.0.join("reader.log"))
            .env_remove("FOO")
            .stdin(File::open(self.0.join("typed.txt")).expect("sandbox"))
            .stdout(Stdio::piped())
            .stderr(Stdio::piped())
            .process_group(0)
            .spawn()
            .expect("sandbox");
        // a run that hangs is stopped together with every command it started, and fails its checks
        let deadline = Instant::now() + Duration::from_secs(30);
        while child.try_wait().expect("sandbox").is_none() && Instant::now() < deadline {
            thread::sleep(Duration::from_millis(5));
        }
        let stop = ::std::format!("kill -s KILL -- -{} 2>/dev/null", child.id());
        let _ = Command::new("/bin/sh").args(["-c", &stop]).status();
        child.wait_with_output().expect("sandbox")
    }

    fn started_with(&self) -> Option<String> {
        fs::read_to_string(self.0.join("reader.log")).ok()
    }

    #[track_caller]
    fn check(&self, args: &[&str], stdout: &[u8], started_with: &str) {
        let output = self.nu(args);
        ::std::assert!(output.status.success(), "{args:?}: {output:?}");
        ::std::assert_eq!(
            output.stdout.escape_ascii().to_string(),
            stdout.escape_ascii().to_string(),
            "{args:?}"
        );
        ::std::assert_eq!(
            self.started_with().as_deref(),
            Some(started_with),
            "{args:?}"
        );
    }

    #[track_caller]
    fn check_not_started(&self, code: &str) {
        let output = self.nu(&["-c", code]);
        ::std::assert_eq!(self.started_with(), None, "{code}");
        ::std::assert!(!output.status.success(), "{code}: {output:?}");
    }
}

fn copies_a_file_with(operator: &str, name: &str) {
    let sandbox = Sandbox::new(name);
    let every_byte: Vec<u8> = (0..=255).cycle().take(100_000).collect();
    fs::write(sandbox.0.join("input data.bin"), &every_byte).expect("sandbox");
    let code = ::std::format!("^reader --mode copy {operator} \"input data.bin\" out> result.bin");
    sandbox.check(&["-c", &code], b"", "[\"--mode\", \"copy\"] None\n");
    ::std::assert!(fs::read(sandbox.0.join("result.bin")).expect("sandbox") == every_byte);
}

#[test]
fn long_spelling_passes_exact_bytes() {
    copies_a_file_with("<in", "long");
}

#[test]
fn short_spelling_passes_exact_bytes() {
    copies_a_file_with("<i", "short");
}

#[test]
fn file_and_output_files_come_in_any_order() {
    let sandbox = Sandbox::new("order");
    for code in [
        "^reader --mode copy out> result.bin <in input.bin",
        "^reader --mode copy out> result.bin err> errors.txt <i input.bin",
        "^reader --mode copy <in input.bin out> result.bin err> errors.txt",
    ] {
        fs::write(sandbox.0.join("result.bin"), "from last time").unwrap();
        sandbox.check(&["-c", code], b"", "[\"--mode\", \"copy\"] None\n");
        ::std::assert_eq!(fs::read(sandbox.0.join("result.bin")).unwrap(), INPUT);
    }
}

#[test]
fn empty_file_is_end_of_input() {
    let sandbox = Sandbox::new("empty");
    fs::write(sandbox.0.join("empty.bin"), "").unwrap();
    for code in ["^reader <in empty.bin", "^reader <in /dev/null"] {
        sandbox.check(&["-c", code], b"", "[] None\n");
    }
}

#[test]
fn unreadable_file_stops_the_command_and_keeps_the_output_file() {
    let sandbox = Sandbox::new("unreadable");
    let result = sandbox.0.join("result.bin");
    for code in [
        "^reader <in FILE out> result.bin",
        "^reader out> result.bin <i FILE",
        "^reader <in FILE out+err> result.bin",
        "FOO=bar reader <in FILE err> result.bin",
        "'x' | ^reader $in <in FILE out> result.bin",
    ] {
        fs::write(&result, "from last time").unwrap();
        for file in ["missing.bin", "bin"] {
            sandbox.check_not_started(&code.replace("FILE", file));
            ::std::assert_eq!(fs::read(&result).unwrap(), b"from last time", "{code}");
        }
        let output = sandbox.nu(&["-c", &code.replace("FILE", "input.bin")]);
        ::std::assert!(output.status.success(), "{code}: {output:?}");
        ::std::assert_ne!(fs::read(&result).unwrap(), b"from last time", "{code}");
    }
}

#[test]
fn works_for_a_bare_or_computed_name() {
    let sandbox = Sandbox::new("name");
    for code in [
        "reader -x <in input.bin",
        "let name = 'reader'; ^$name -x <in input.bin",
    ] {
        sandbox.check(&["-c", code], INPUT, "[\"-x\"] None\n");
    }
}

#[test]
fn works_through_an_alias() {
    let sandbox = Sandbox::new("alias");
    for code in [
        "alias copy = ^reader --mode copy; copy more <in input.bin",
        "extern reader [...rest: string]; alias copy = reader --mode copy; copy more <in input.bin",
    ] {
        let started_with = "[\"--mode\", \"copy\", \"more\"] None\n";
        sandbox.check(&["-c", code], INPUT, started_with);
    }
}

#[test]
fn alias_definition_is_rejected_or_reads_the_file() {
    let sandbox = Sandbox::new("alias_definition");
    for operator in ["<in", "<i"] {
        let code = ::std::format!("alias copy = ^reader -x {operator} input.bin; copy");
        if sandbox.nu(&["-c", &code]).status.success() {
            sandbox.check(&["-c", &code], INPUT, "[\"-x\"] None\n");
        } else {
            sandbox.check_not_started(&code);
        }
    }
}

#[test]
fn works_for_a_declared_extern() {
    let sandbox = Sandbox::new("extern");
    for code in [
        "extern reader [--mode: string]; reader --mode copy <in input.bin",
        "extern reader [--mode: string]: string -> any; reader --mode copy <in input.bin",
        "module tools { export extern reader [--mode: string] }; use tools *; reader --mode copy <in input.bin",
    ] {
        sandbox.check(&["-c", code], INPUT, "[\"--mode\", \"copy\"] None\n");
    }
    for code in [
        "extern reader [-x]: string -> any; 1 | reader -x <in input.bin",
        "extern reader [-x]: nothing -> any; 'x' | reader -x <in input.bin",
    ] {
        sandbox.check(&["-c", code], INPUT, "[\"-x\"] None\n");
    }
    let code = "extern 'reader copy' [-x]; reader copy -x <in input.bin";
    sandbox.check(&["-c", code], INPUT, "[\"copy\", \"-x\"] None\n");
}

#[test]
fn works_with_an_environment_variable_in_front() {
    let sandbox = Sandbox::new("env");
    for code in [
        "FOO=bar ^reader -x <in input.bin",
        "extern reader [-x]; FOO=bar reader -x <in input.bin",
        "alias copy = ^reader -x; FOO=bar copy <in input.bin",
        "'input.bin' | FOO=bar ^reader -x <in $in",
    ] {
        sandbox.check(&["-c", code], INPUT, "[\"-x\"] Some(\"bar\")\n");
    }
}

#[test]
fn works_inside_larger_code() {
    let sandbox = Sandbox::new("larger");
    let code = "if 1 < 2 { let text = ^reader <in typed.txt | str upcase; $'($text)!' | ^reader }";
    sandbox.check(&["-c", code], b"TYPED!", "[] None\n[] None\n");
    let code = "^reader <in input.bin out+err>| ^reader";
    sandbox.check(&["-c", code], INPUT, "[] None\n[] None\n");
    for code in [
        "(^reader\n  -x\n  <in typed.txt\n)",
        "$env.TEXT = ^reader -x <in typed.txt; print -n $env.TEXT",
        "mut text = ''; $text = ^reader -x <in typed.txt; print -n $text",
        "['-x'] | each { ^reader $in <in typed.txt } | print -n $in.0",
    ] {
        sandbox.check(&["-c", code], b"typed", "[\"-x\"] None\n");
    }
}

#[test]
fn other_commands_reject_it_before_anything_runs() {
    let sandbox = Sandbox::new("other");
    for command in [
        "print <in input.bin",
        "def show [...rest] { print $rest }; show <in input.bin",
        "do { ^reader } <in input.bin",
        "(^reader) <in input.bin",
        "if true { ^reader } <in input.bin",
        "[1] | where $it == 1 <in input.bin",
        "alias show = print; show <in input.bin",
        "FOO=bar print <in input.bin",
        "with-env {FOO: bar} { ^reader } <in input.bin",
        "export-env { } <in input.bin",
        "'x' | print <i input.bin",
        "def show [] { } <in input.bin",
        "module tools { export def show [] { } <in input.bin }",
        "match 1 { _ if <i == '<i' => 3 }",
        "match 1 { _ => <in }",
        "@search-terms <in input.bin\ndef show [] { }",
        "<in input.bin",
        "let show = <i input.bin",
        "^reader | <in input.bin",
        "run-external reader <in input.bin",
        "exec reader <in input.bin",
        "let show = 1 <in input.bin",
        "[1] <in input.bin",
        "for show in [1] { } <in input.bin",
        "module tools { export-env { } <in input.bin }",
        "match 1 { _ if '<in' == <in => 3 }",
        "let show <in input.bin = 1",
        "const show = 1 <in input.bin",
        "type show <in input.bin = int",
        "extern show [] <in input.bin",
        "export def show [] { } <in input.bin",
        "def show [] { }; hide show <in input.bin",
        "module tools { } <in input.bin",
        "module tools { }; use tools <in input.bin",
        "source /dev/null <in input.bin",
        "overlay new tools <in input.bin",
        "alias layer = overlay new; layer tools <in input.bin",
        "[1] | do { where true <in input.bin }",
    ] {
        sandbox.check_not_started(&::std::format!("^reader; {command}"));
    }
}

#[test]
fn needs_exactly_one_file() {
    let sandbox = Sandbox::new("one");
    for command in [
        "^reader <in",
        "^reader <in; print done",
        "^reader <i | print",
        "^reader <in out> result.bin",
        "^reader <in input.bin <in typed.txt",
        "^reader <i input.bin out> result.bin <in typed.txt",
        "^reader <in <in input.bin",
        "^reader out> <in input.bin",
    ] {
        sandbox.check_not_started(&::std::format!("^reader; {command}"));
    }
}

#[test]
fn only_the_command_it_is_written_on_reads_the_file() {
    let sandbox = Sandbox::new("only");
    for (code, stdout, started_with) in [
        (
            "^reader (^reader) <in input.bin",
            INPUT.to_vec(),
            "[] None\n[\"typed\"] None\n",
        ),
        (
            "FOO=bar ^reader (^reader) <in input.bin",
            INPUT.to_vec(),
            "[] Some(\"bar\")\n[\"typed\"] Some(\"bar\")\n",
        ),
        (
            "^reader <in input.bin; ^reader",
            [INPUT, b"typed"].concat(),
            "[] None\n[] None\n",
        ),
        (
            "try { ^reader <in input.bin out> bin }; ^reader",
            b"typed".to_vec(),
            "[] None\n",
        ),
    ] {
        sandbox.check(&["-c", code], &stdout, started_with);
    }
}

#[test]
fn file_replaces_the_pipeline_input() {
    let sandbox = Sandbox::new("replaces");
    for code in [
        "'piped' | ^reader <in input.bin",
        "'piped' | do { ^reader <in input.bin }",
        "def show [] { reader <in input.bin }; 'piped' | show",
    ] {
        sandbox.check(&["-c", code], INPUT, "[] None\n");
    }
    fs::write(sandbox.0.join("empty.bin"), "").unwrap();
    let code = "^reader <in empty.bin | ^reader <in input.bin";
    sandbox.check(&["-c", code], INPUT, "[] None\n[] None\n");
}

#[test]
fn piped_input_without_an_end_is_not_waited_for() {
    let sandbox = Sandbox::new("endless");
    let endless = "^/bin/sh -c 'while echo x; do /bin/sleep 0.01; done'";
    for code in [
        ::std::format!("{endless} | ^reader <in input.bin"),
        ::std::format!("{endless} | do {{ reader <in input.bin }}"),
        "1.. | each {|n| sleep 10ms; $n } | ^reader <in input.bin".into(),
    ] {
        sandbox.check(&["-c", &code], INPUT, "[] None\n");
    }
    sandbox.check_not_started(&::std::format!("{endless} | ^reader <in missing.bin"));
}

#[test]
fn failure_of_the_piped_command_still_counts() {
    let sandbox = Sandbox::new("upstream_failure");
    fs::write(sandbox.0.join("empty.bin"), "").unwrap();
    for code in [
        "^reader --fail <in empty.bin | ^reader <in input.bin; print after",
        "^reader --fail <in empty.bin | do { reader <in input.bin }; print after",
    ] {
        let output = sandbox.nu(&["-c", code]);
        ::std::assert_eq!(output.stdout, INPUT, "{code}");
        ::std::assert_eq!(output.status.code(), Some(3), "{code}: {output:?}");
    }
}

#[test]
fn in_variable_of_the_file_name_is_the_piped_value() {
    let sandbox = Sandbox::new("in_variable");
    for code in [
        "'input' | ^reader $in <in $'($in).bin'",
        "'input' | do { let end = '.bin'; ^reader $in <in ($in + $end) }",
    ] {
        sandbox.check(&["-c", code], INPUT, "[\"input\"] None\n");
    }
}

#[test]
fn statement_with_the_file_name_gets_the_block_input() {
    let sandbox = Sandbox::new("block_input");
    for (code, first) in [
        ("'input.bin' | do { ^reader; ^reader <in $in }", "typed"),
        (
            "def feed [] { ^reader; ^reader <in $in }; 'input.bin' | feed",
            "typed",
        ),
        (
            "'input.bin' | do { $in | ^reader; ^reader <in $in }",
            "input.bin",
        ),
    ] {
        let stdout = [first.as_bytes(), INPUT].concat();
        sandbox.check(&["-c", code], &stdout, "[] None\n[] None\n");
    }
}

#[test]
fn file_name_can_be_an_expression() {
    let sandbox = Sandbox::new("expression");
    fs::create_dir(sandbox.0.join("deep")).unwrap();
    for code in [
        "def make [] { let name = 'input.bin'; {|| ^reader <in $name } }; do (make)",
        "^reader <in ('input' + '.bin')",
        "cd deep; ^reader <in ../input.bin",
        "^reader <in ~/input.bin",
        "^reader <in '~/input.bin'",
        "def open [...rest] { 'shadowed' }; ^reader <in input.bin",
    ] {
        sandbox.check(&["-c", code], INPUT, "[] None\n");
    }
}

#[test]
fn quoted_words_stay_arguments() {
    let sandbox = Sandbox::new("quoted");
    let code = "^reader '<in' \"<i\" <in input.bin";
    sandbox.check(&["-c", code], INPUT, "[\"<in\", \"<i\"] None\n");
}

#[test]
fn similar_words_stay_arguments() {
    let sandbox = Sandbox::new("similar");
    let code = "^reader <input> <info <in> x<in <IN < <in input.bin";
    let started_with = "[\"<input>\", \"<info\", \"<in>\", \"x<in\", \"<IN\", \"<\"] None\n";
    sandbox.check(&["-c", code], INPUT, started_with);
}

#[test]
fn script_receives_the_words_as_arguments() {
    let sandbox = Sandbox::new("script");
    let script = "def main [...words] { ^reader ...$words <in input.bin }";
    fs::write(sandbox.0.join("show.nu"), script).unwrap();
    let started_with = "[\"<in\", \"typed.txt\", \"<i\"] None\n";
    sandbox.check(&["show.nu", "<in", "typed.txt", "<i"], INPUT, started_with);
}

#[test]
fn plain_data_stays_data() {
    let sandbox = Sandbox::new("data");
    for (words, received) in [
        ("[<in <i]", "[\"<in\", \"<i\"]"),
        (
            "({<in: <i} | transpose key value | first | values)",
            "[\"<in\", \"<i\"]",
        ),
        ("([[<in]; [<i]] | get '<in')", "[\"<i\"]"),
        (
            "('[<in, {a: <i}]' | from nuon | [$in.0 $in.1.a])",
            "[\"<in\", \"<i\"]",
        ),
        ("(match [<in ok] { [<in $rest] => [$rest] })", "[\"ok\"]"),
        ("(match {k: '<in'} { {k: <in} => [ok] })", "[\"ok\"]"),
        ("(match '<i' { <in => [no], <i => [ok] })", "[\"ok\"]"),
        ("(match '<i' { <in | <i => [ok] })", "[\"ok\"]"),
    ] {
        let code = ::std::format!("let words = {words}; ^reader ...$words <in input.bin");
        sandbox.check(&["-c", &code], INPUT, &::std::format!("{received} None\n"));
    }
}

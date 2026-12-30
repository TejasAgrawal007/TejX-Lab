use ::std::{env, fs::OpenOptions, io, io::Write, process};

fn main() -> io::Result<()> {
    let args: Vec<String> = env::args().skip(1).collect();
    if let Some(path) = env::var_os("READER_LOG") {
        let mut log = OpenOptions::new().create(true).append(true).open(path)?;
        let line = ::std::format!("{args:?} {:?}\n", env::var("FOO").ok());
        log.write_all(line.as_bytes())?;
    }
    io::copy(&mut io::stdin().lock(), &mut io::stdout().lock())?;
    if args.iter().any(|arg| arg == "--fail") {
        process::exit(3);
    }
    Ok(())
}

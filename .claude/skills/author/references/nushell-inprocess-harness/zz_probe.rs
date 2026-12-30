use nu_protocol::Value;
use nu_test_support::prelude::*;

#[test]
fn probe() {
    if std::env::var("NU_REORDER_OFF").is_ok() {
        unsafe { nu_experimental::REORDER_CELL_PATHS.set(false) };
    }
    let path = std::env::var("NU_PROBE").unwrap();
    for code in std::fs::read_to_string(path).unwrap().lines() {
        if code.trim().is_empty() {
            continue;
        }
        let ran: std::result::Result<Value, _> = test().run(code);
        let shown = match ran {
            Ok(value) => {
                let text: std::result::Result<String, _> =
                    test().run_with_data("to nuon --serialize", value.clone());
                text.unwrap_or_else(|_| format!("{value:?}").chars().take(300).collect())
            }
            Err(error) => {
                let text = format!("{error:?}").replace('\n', " ");
                format!("ERR {}", text.chars().take(420).collect::<String>())
            }
        };
        println!("{code}\n    => {shown}");
    }
}

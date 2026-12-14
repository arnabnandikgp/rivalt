use serde_json::Value;
use std::{env, fs, path::PathBuf};

// Only owner operations with fixed accounts. Clearing validates the financial PDAs.
fn main() {
    let path = "../../../idl/clearing-unified.json";
    println!("cargo:rerun-if-changed={path}");
    let idl: Value = serde_json::from_slice(&fs::read(path).unwrap()).unwrap();
    let mut out = String::from(
        "fn privileges(disc: &[u8]) -> Option<&'static [(bool,bool)]> {match disc {\n",
    );
    for name in [
        "create_margin",
        "create_isolated_position",
        "attach_cross_market",
        "deposit",
        "move_isolated_cash",
        "set_delegate",
        "withdraw",
    ] {
        let ix = idl["instructions"]
            .as_array()
            .unwrap()
            .iter()
            .find(|i| i["name"] == name)
            .unwrap();
        let accounts = ix["accounts"].as_array().unwrap();
        assert_eq!(accounts[0]["name"], "owner");
        let flags: Vec<_> = accounts
            .iter()
            .map(|a| (a["writable"] == true, a["signer"] == true))
            .collect();
        assert!(flags[0].1 && flags[1..].iter().all(|f| !f.1));
        out += &format!("{} => Some(&{:?}),\n", ix["discriminator"], flags);
    }
    out += "_ => None }}";
    fs::write(
        PathBuf::from(env::var("OUT_DIR").unwrap()).join("privileges.rs"),
        out,
    )
    .unwrap();
}

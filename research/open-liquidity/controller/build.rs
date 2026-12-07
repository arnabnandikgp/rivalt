// The research owner only forwards these instructions, with the exact inner account
// privileges from the pinned IDL. Never promote arbitrary outer transaction signers.
use serde_json::Value;
use std::{env, fs, path::PathBuf};

fn main() {
    let scope = [
        "domain",
        "market",
        "mint",
        "wallet",
        "margin",
        "registration",
        "lane",
        "position",
        "book",
        "price",
        "publication",
        "producer",
    ];
    let allow = [
        "deposit",
        "withdraw",
        "register_maker",
        "open_maker_lane",
        "manage_maker_lane",
        "retire_maker_lane",
        "retire_maker",
        "set_delegate",
        "create_book",
        "publish",
        "enroll_binding",
        "publish_binding",
        "reprice_binding",
        "revoke_binding",
    ];
    let mut out = String::from("fn specification(maker: bool, disc: &[u8]) -> Option<&'static [(u8,bool,bool)]> { match (maker,disc) {\n");
    let mut count = 0;
    for file in ["clearing-unified", "maker"] {
        let path = format!("../../../idl/{file}.json");
        println!("cargo:rerun-if-changed={path}");
        let idl: Value = serde_json::from_slice(&fs::read(path).unwrap()).unwrap();
        for ix in idl["instructions"].as_array().unwrap() {
            let name = ix["name"].as_str().unwrap();
            if !allow.contains(&name) {
                continue;
            }
            let mut metas = Vec::new();
            for account in ix["accounts"].as_array().unwrap() {
                let name = account["name"].as_str().unwrap();
                let key = match name {
                    "owner" | "signer" | "actor" => 250,
                    _ => scope
                        .iter()
                        .position(|n| *n == name)
                        .map_or(255, |k| k as u8),
                };
                metas.push((key, account["writable"] == true, account["signer"] == true));
            }
            out += &format!(
                "({}, {}) => Some(&{:?}), // {name}\n",
                file == "maker",
                ix["discriminator"],
                metas
            );
            if name == "retire_maker_lane" {
                // The research instruction uses the exact RetireLane account context.
                out += &format!(
                    "(false, [235, 73, 155, 155, 116, 172, 186, 236]) => Some(&{:?}),\n",
                    metas
                );
            }
            count += 1;
        }
    }
    assert_eq!(count, allow.len());
    out += "_ => None } }\n";
    fs::write(
        PathBuf::from(env::var("OUT_DIR").unwrap()).join("ops.rs"),
        out,
    )
    .unwrap();
}

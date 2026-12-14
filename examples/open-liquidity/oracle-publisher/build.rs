// Field offsets are generated from the actual pinned IDLs. Stop at the first variable-width field.
use serde_json::Value;
use std::{env, fs, path::PathBuf};

fn main() {
    let mut out = String::new();
    for (file, ty) in [
        ("maker", "Book"),
        ("maker", "Price"),
        ("clearing-unified", "MarketState"),
        ("clearing-unified", "MarketRiskEntry"),
    ] {
        let path = format!("../../../idl/{file}.json");
        println!("cargo:rerun-if-changed={path}");
        let idl: Value = serde_json::from_slice(&fs::read(path).unwrap()).unwrap();
        let find = |field: &str| {
            idl[field]
                .as_array()
                .unwrap()
                .iter()
                .find(|x| x["name"] == ty)
                .unwrap()
        };
        out += &format!(
            "#[allow(dead_code)] mod {} {{pub const DISC:[u8;8]={};\n",
            ty.to_lowercase(),
            find("accounts")["discriminator"]
        );
        let mut offset = 8;
        for field in find("types")["type"]["fields"].as_array().unwrap() {
            let width = match field["type"].as_str() {
                Some("u8" | "bool") => 1,
                Some("u16") => 2,
                Some("u32") => 4,
                Some("u64" | "i64") => 8,
                Some("u128" | "i128") => 16,
                Some("pubkey") => 32,
                _ => break,
            };
            out += &format!(
                "pub const {}:usize={offset};\n",
                field["name"].as_str().unwrap().to_uppercase()
            );
            offset += width;
        }
        out += "}\n";
        if ty == "Book" {
            let d = idl["instructions"]
                .as_array()
                .unwrap()
                .iter()
                .find(|x| x["name"] == "publish")
                .unwrap();
            out += &format!("const PUBLISH:[u8;8]={};\n", d["discriminator"]);
        }
    }
    fs::write(
        PathBuf::from(env::var("OUT_DIR").unwrap()).join("layout.rs"),
        out,
    )
    .unwrap();
}

// Generate offsets from the pinned schema, including nested fixed-size fields.
// Variable length margin.slots is decoded only for an isolated root with zero rows.
use serde_json::Value;
use std::{env, fs, path::PathBuf};
fn width(ty: &Value, types: &[Value]) -> Option<usize> {
    if let Some(name) = ty.as_str() {
        return match name {
            "bool" | "u8" => Some(1),
            "u16" => Some(2),
            "u32" => Some(4),
            "u64" | "i64" => Some(8),
            "u128" | "i128" => Some(16),
            "pubkey" => Some(32),
            _ => None,
        };
    }
    let name = ty.get("defined")?.get("name")?.as_str()?;
    let body = types.iter().find(|t| t["name"] == name)?;
    body["type"]["fields"]
        .as_array()?
        .iter()
        .map(|f| width(&f["type"], types))
        .sum()
}
fn main() {
    let mut out = String::new();
    let path = "../../../idl/clearing-unified.json";
    println!("cargo:rerun-if-changed={path}");
    let idl: Value = serde_json::from_slice(&fs::read(path).unwrap()).unwrap();
    let types = idl["types"].as_array().unwrap();
    for name in [
        "Margin",
        "Isolated",
        "Slot",
        "MarketRiskEntry",
        "ExposureBudget",
        "MarketState",
        "MakerLane",
        "TraderResidualBalance",
        "Domain",
    ] {
        let disc = idl["accounts"]
            .as_array()
            .unwrap()
            .iter()
            .find(|x| x["name"] == name);
        out += &format!("#[allow(dead_code)] pub mod {} {{\n", name.to_lowercase());
        let mut offset = 0;
        if let Some(a) = disc {
            out += &format!("pub const DISC:[u8;8]={};\n", a["discriminator"]);
            offset = 8;
        }
        for f in types.iter().find(|x| x["name"] == name).unwrap()["type"]["fields"]
            .as_array()
            .unwrap()
        {
            out += &format!(
                "pub const {}:usize={offset};\n",
                f["name"].as_str().unwrap().to_uppercase()
            );
            let Some(w) = width(&f["type"], types) else {
                break;
            };
            offset += w;
        }
        out += "}\n";
    }
    for (file, names) in [
        (
            "clearing-unified",
            &[
                "deposit",
                "withdraw",
                "register_maker",
                "open_maker_lane",
                "retire_maker_lane",
                "release_flat_maker_capital",
                "adjust_maker_capital",
                "create_margin",
                "create_isolated_position",
                "move_isolated_cash",
                "release_position_cash",
                "execute_route",
                "execute_best",
                "execute_best_of_menu",
                "unwind_maker",
                "retire_maker",
                "set_delegate",
            ][..],
        ),
        ("maker", &["create_book"][..]),
    ] {
        let path = format!("../../../idl/{file}.json");
        println!("cargo:rerun-if-changed={path}");
        let idl: Value = serde_json::from_slice(&fs::read(path).unwrap()).unwrap();
        for name in names {
            let ix = idl["instructions"]
                .as_array()
                .unwrap()
                .iter()
                .find(|x| x["name"] == *name)
                .unwrap();
            let metas = ix["accounts"]
                .as_array()
                .unwrap()
                .iter()
                .map(|a| (a["writable"] == true, a["signer"] == true))
                .collect::<Vec<_>>();
            out += &format!(
                "pub const {}:[u8;8]={}; pub const {}_FLAGS:&[(bool,bool)]=&{:?};\n",
                name.to_uppercase(),
                ix["discriminator"],
                name.to_uppercase(),
                metas
            );
        }
    }
    fs::write(
        PathBuf::from(env::var("OUT_DIR").unwrap()).join("layout.rs"),
        out,
    )
    .unwrap();
}

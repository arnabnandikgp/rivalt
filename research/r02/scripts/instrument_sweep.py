"""Add diagnostic prints to an expendable copy of the pinned source. No budget changes."""
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
def instrument(path, replacements):
    file = root / path
    source = file.read_text()
    for before, after in replacements:
        if source.count(before) != 1:
            raise ValueError((file, before))
        source = source.replace(before, after)
    file.write_text(source)

instrument("programs/clearing/tests/route_quality.rs", [
    ("let mut best: Option<u64>", 'println!("CASE {N} {seed} {buy} {quantity}");\n                let mut best: Option<u64>'),
    ("let exact = core::array", 'println!("OUT fill");\n                        let exact = core::array'),
    ("assert_eq!(best, None);", 'println!("OUT nofill"); assert_eq!(best, None);'),
    ("exhausted += 1;", 'println!("OUT limit"); exhausted += 1;'),
])
instrument("crates/maker-interface/src/routing.rs", [
    ("if !order.within_limit(candidate.all_in)", 'println!("CONSIDER {:?}", candidate.lots);\n        if !order.within_limit(candidate.all_in)'),
    ("SearchWork::spend(admissions)?;", 'println!("ADMIT {} {:?}", *admissions, candidate.lots);\n            SearchWork::spend(admissions)?;'),
    ("if admit(&candidate)? {", 'if admit(&candidate)? {\n                println!("PASS {:?}", candidate.lots);'),
    ("let mut lots = [0; 3];\n                    let mut amounts", 'println!("PRICE {} {} {}", first, second, quantity);\n                    let mut lots = [0; 3];\n                    let mut amounts'),
])

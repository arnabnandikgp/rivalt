"""Publish the historical v0.3 compatibility profiles without schema-6-only entry points."""
import json
import sys
from pathlib import Path

# Anchor emits the full instruction surface even when a financial feature rejects
# at runtime. Earlier v0.3 clients were published before the order family existed.
ORDER_FAMILY = {
    "instructions": {"initialize_resting_order", "place_resting_order", "execute_resting_order", "cancel_resting_order"},
    "accounts": {"RestingOrder"},
    "events": {"AdlOrdersReleased", "RestingOrderChanged"},
    "types": {"RestingOrder", "RestingOrderChanged", "AdlOrdersReleased", "RestingTerms", "CancelledAdlOrder"},
}

UNIFIED_FAMILY = {
    "instructions": {"initialize_order_page", "close_order_page", "place_packed_order", "cancel_packed_order", "execute_packed_order", "initialize_fee_counter", "enroll_binding", "publish_binding", "reprice_binding", "revoke_binding", "execute_best_of_menu", "unwind_maker", "release_flat_maker_capital", "adjust_maker_capital"},
    "accounts": {"OrderPage", "BindingPublication", "FeeCounter"},
    "events": {"FeeCountersFolded", "ExecutionAuthorization"},
    "types": {"OrderPage", "BindingPublication", "FeeCounter", "FeeCountersFolded", "ExecutionAuthorization", "BindingTerms", "FirmRegion", "FirmPublication", "AllocationMenu", "ExecutionSource"},
}

for filename in sys.argv[1:]:
    path = Path(filename)
    if path.stem not in {"clearing", "clearing-exact", "clearing-cross","clearing-orders"}:
        raise ValueError("Expected an earlier v0.3 clearing profile")
    contract = json.loads(path.read_bytes())
    for section, unified in UNIFIED_FAMILY.items():
        names = unified | (ORDER_FAMILY[section] if path.stem != "clearing-orders" else set())

        present = {row["name"] for row in contract[section]}
        if not (names-unified) <= present:
            raise ValueError(f"Unexpected order family in {path.name} {section}")
        contract[section] = [row for row in contract[section] if row["name"] not in names]
    path.write_text(json.dumps(contract, indent=2, ensure_ascii=False))

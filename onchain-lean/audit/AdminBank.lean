import Lean.Data.Json
import Venue.Rent

/-! Signed fixture adapter. Reconstruct the PDA lookup by seed list. Executable
accounts supply identity and privileges only. The writer never sees Rust output. -/
open Lean Venue Venue.CashAccounts Venue.CashWire Venue.Governance Venue.Wire

local instance : FromJson UInt8 := ⟨fun j => do
  let n ← j.getNat?
  unless n < 256 do throw "byte out of range"
  return UInt8.ofNat n⟩
local instance : ToJson UInt8 := ⟨fun n => toJson n.toNat⟩

structure Image where
  address : Bytes
  program : Bytes
  writable : Bool
  signer : Bool
  executable : Bool
  data : Bytes
  deriving FromJson

structure Witness where
  seeds : List Bytes
  address : Bytes
  bump : UInt8
  deriving FromJson

structure Bank where
  ix : Bytes
  clearing : Bytes
  token : Bytes
  accounts : List Image
  pdas : List Witness
  oracle : Bytes
  mark : Witness
  hashInput : Bytes
  digest : Bytes
  slot : Nat
  unixTime : Int
  funds : List UInt64
  base : Nat
  rate : Nat
  deriving FromJson

def asKey (b : Bytes) := BitVec.ofNat 256 (decode b)
def ofImage (a : Image) : Raw :=
  ⟨⟨asKey a.address, asKey a.program, a.writable⟩, a.signer, a.executable, a.data⟩

def fixture (b : Bank) : Except String Json := do
  unless b.accounts.all (fun a => a.address.length == 32 && a.program.length == 32) &&
    b.pdas.all (fun a => a.address.length == 32) && b.clearing.length == 32 && b.token.length == 32 do
    throw "invalid key size"
  let r : Runtime := ⟨asKey b.clearing, asKey b.token, fun _ _ => none⟩
  let lookup : Derive := fun seeds =>
    (b.pdas.find? (fun w => w.seeds == seeds)).map (fun w => (asKey w.address,w.bump))
  let e : Env := ⟨r,lookup,⟨b.slot,b.unixTime⟩⟩
  let xs := b.accounts.map ofImage
  let hash : Registry.Digest := fun s =>
    if s == b.hashInput && b.digest.length == 2 then some (UInt16.ofNat (decode b.digest)) else none
  let feed : Derive := fun seeds =>
    if b.mark.seeds == seeds then some (asKey b.mark.address,b.mark.bump) else none
  let some op := Engine.lookup b.ix | throw "unknown engine selector"
  if op.family = .owner ∨ op.family = .cash then throw "unexpected family for admin fixture"
  let input : Engine.Inputs := ⟨e,fun _ _ => none,fun _ _ => ⟨none,none⟩,asKey b.oracle,feed,hash⟩
  let rent : Rent.Schedule := ⟨b.base,b.rate⟩
  let funds := b.funds.map (·.toNat)
  let report := Engine.dispatch input b.ix xs
  -- A truncated declared setup context refuses before any creation.
  -- Preserve the actual decision and balances so a mistaken acceptance
  -- would still fail the comparison.
  let shortSetup := (op.name = "initialize_local_risk" ∧ xs.length < 7) ∨
    (op.name = "initialize_funding" ∧ xs.length < 9)
  -- Registry arguments decode before allocation. Surplus accounts are
  -- rejected later, after the declared System call has been attempted.
  let registryCount := if op.name = "prepare_position_record" then 6
    else if op.name = "prepare_trader_residual" then 5 else 4
  let shortRegistry := op.family = .registry ∧
    (xs.length < registryCount ∨ b.ix.length < Registry.width b.ix)
  -- Only fields consumed by the account context precede the first call.
  let (count,seedWidth,_) := Creation.shape b.ix
  let shortCreation := op.family = .creation ∧
    (xs.length < count ∨ b.ix.length < seedWidth)
  let receipt : Rent.Result ←
    if shortCreation ∨ shortSetup ∨ shortRegistry ∨ ((op.family = .governance ∨ op.family = .activation ∨ op.family = .observation ∨
        op.family = .epoch ∨ op.family = .release) ∧
        xs.isEmpty ∧ funds.isEmpty) then
      pure ⟨report,funds,[],[]⟩
    else do
      let some plan := Rent.steps rent r op xs funds | throw "unsupported account context"
      let some projected := Rent.finalize rent r xs funds plan report | throw "rent projection failed"
      pure projected
  let out := receipt.report
  let post := out.post
  let effects (calls : List Rent.Invocation) := calls.map fun c =>
    Json.mkObj [("program",toJson (asBytes c.program)),("accounts",toJson (c.accounts.map asBytes)),
      ("data",toJson c.data)]
  return Json.mkObj [("funds",toJson (receipt.balances.map toString)),
    ("calls",toJson (effects receipt.committed)), ("attempts",toJson (effects receipt.attempted)),
    ("accepted",toJson out.accepted), ("post", toJson (post.map (·.data))),
    ("owners",toJson (post.map (fun a => asBytes a.account.program))), ("events",toJson out.events)]

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    match Json.parse line >>= fromJson? >>= fixture with
    | .ok out => IO.println out.compress
    | .error e => throw (IO.userError e)

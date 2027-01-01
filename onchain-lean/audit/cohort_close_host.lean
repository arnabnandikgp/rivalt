import Lean.Data.Json
import CohortCloseTrace

/-! Inputs contain the signed instruction, account images and runtime services.
No transaction outcome or label is available to the prediction. -/
open Lean Venue Venue.CashAccounts Venue.CashWire Venue.Governance Venue.Wire
open Program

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
  lamports : String
  deriving FromJson

structure Witness where
  seeds : List Bytes
  address : Bytes
  deriving FromJson

structure Bank where
  ix : Bytes
  program : Bytes
  accounts : List Image
  pdas : List Witness
  rate : Nat
  base : Nat
  slot : String
  now : String
  deriving FromJson

def asKey (b : Bytes) := BitVec.ofNat 256 (decode b)
def ofImage (a : Image) : Raw :=
  ⟨⟨asKey a.address,asKey a.program,a.writable⟩,a.signer,a.executable,a.data⟩

def fixture (b : Bank) : Except String Json := do
  unless b.accounts.all (fun a => a.address.length == 32 && a.program.length == 32) &&
    b.pdas.all (fun a => a.address.length == 32) && b.program.length == 32 do
    throw "invalid key size"
  let derive (seeds : List Bytes) := (b.pdas.find? (·.seeds == seeds)).map (fun x => asKey x.address)
  let e : OrderRule.Env := ⟨asKey b.program,derive,1⟩
  let orig ← b.accounts.mapM fun a => do
    let some n := a.lamports.toNat? | throw "expected balance"
    unless n < 2^64 do throw "invalid lamport balance"
    pure ({raw := ofImage a,funds := UInt64.ofNat n} : OrderRule.Row)
  let some slot := b.slot.toNat? | throw "expected slot"
  unless slot < 2^64 do throw "invalid slot"
  let find (seeds : List Bytes) := do
    let a ← b.pdas.find? fun p => p.seeds.dropLast == seeds
    let [bump] ← a.seeds.getLast? | none
    return (asKey a.address,bump)
  let some now := b.now.toInt? | throw "expected timestamp"
  unless b.rate > 0 && b.base == 128*b.rate do throw "unsupported rent"
  let rt : StartRule.Runtime := ⟨e,find,now,b.rate⟩
  let res := CohortCloseDecision.attempt rt (UInt64.ofNat slot) b.ix orig
  let (attempts,events) := CohortCloseTrace.trace rt (UInt64.ofNat slot) b.ix orig
  let calls := attempts.map fun call =>
    Json.mkObj [("program",toJson (Governance.asBytes call.program)),
      ("accounts",toJson (call.accounts.map Governance.asBytes)),("data",toJson call.data)]
  let post := (res.map Prod.fst).getD orig
  return Json.mkObj [("accepted",toJson res.isSome),("post",toJson (post.map (·.raw.data))),
    ("funds",toJson (post.map (·.funds.toNat))),
    ("owners",toJson (post.map fun r => Governance.asBytes r.raw.account.program)),
    ("events",toJson events),("calls",toJson calls)]

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    match Json.parse line >>= fromJson? >>= fixture with
    | .ok out => IO.println out.compress
    | .error e => throw (IO.userError e)

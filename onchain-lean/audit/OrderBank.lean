import Lean.Data.Json
import PackedPlan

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
  height : Nat
  rate : Nat
  base : Nat
  time : String
  deriving FromJson

def asKey (b : Bytes) := BitVec.ofNat 256 (decode b)
def ofImage (a : Image) : Raw :=
  ⟨⟨asKey a.address,asKey a.program,a.writable⟩,a.signer,a.executable,a.data⟩

def fixture (b : Bank) : Except String Json := do
  unless b.accounts.all (fun a => a.address.length == 32 && a.program.length == 32) &&
    b.pdas.all (fun a => a.address.length == 32) && b.program.length == 32 do
    throw "invalid key size"
  unless b.height > 0 && b.height < 2^64 do throw "invalid invocation height"
  let derive (seeds : List Bytes) := (b.pdas.find? (·.seeds == seeds)).map (fun x => asKey x.address)
  let e : OrderRule.Env := ⟨asKey b.program,derive,UInt64.ofNat b.height⟩
  let orig ← b.accounts.mapM fun a => do
    let some n := a.lamports.toNat? | throw "expected balance"
    unless n < 2^64 do throw "invalid lamport balance"
    pure ({raw := ofImage a,funds := UInt64.ofNat n} : OrderRule.Row)
  let some now := b.time.toInt? | throw "expected time"
  unless -(2^63) ≤ now && now < 2^63 && b.rate > 0 && b.base == 128*b.rate do
    throw "unsupported clock or rent"
  let find (seeds : List Bytes) := do
    let hit ← b.pdas.find? (fun x => x.seeds.dropLast == seeds)
    let some [bump] := hit.seeds.getLast? | none
    return (asKey hit.address,bump)
  let rt : StartRule.Runtime := ⟨e,find,now,b.rate⟩
  let creating := b.ix.take 8 == StartRule.selector
  let packing := b.ix.take 8 == PackedPlan.selector
  let res := if packing then PackedPlan.commit rt b.ix orig
    else if creating then StartRule.commit rt b.ix orig else OrderRule.close e b.ix orig
  let called := if packing then PackedPlan.called rt b.ix orig
    else creating && StartRule.called rt b.ix orig
  let post := res.getD orig
  return Json.mkObj [("accepted",toJson res.isSome),("post",toJson (post.map (·.raw.data))),
    ("funds",toJson (post.map (·.funds.toNat))),
    ("owners",toJson (post.map fun r => Governance.asBytes r.raw.account.program)),
    ("called",toJson called),("events",toJson ([] : List Bytes))]

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    match Json.parse line >>= fromJson? >>= fixture with
    | .ok out => IO.println out.compress
    | .error e => throw (IO.userError e)

import Lean.Data.Json
import MakerRule

/-! Isolated maker fixtures. Read only the signed account projection, clock
and the address responses. No execution result is an input to this rule. -/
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
  slot : String
  time : String
  deriving FromJson

def asKey (b : Bytes) := BitVec.ofNat 256 (decode b)
def ofImage (a : Image) : Raw :=
  ⟨⟨asKey a.address,asKey a.program,a.writable⟩,a.signer,a.executable,a.data⟩

def fixture (b : Bank) : Except String Json := do
  unless b.accounts.all (fun a => a.address.length == 32 && a.program.length == 32) &&
    b.pdas.all (fun a => a.address.length == 32) && b.program.length == 32 do
    throw "invalid key size"
  let some slot := b.slot.toNat? | throw "expected slot"
  let some time := b.time.toInt? | throw "expected signed time"
  unless slot < 2^64 && -(2^63) ≤ time && time < 2^63 do throw "invalid clock"
  let service (seeds : List Bytes) := (b.pdas.find? (·.seeds == seeds)).map (fun x => asKey x.address)
  let e : MakerRule.Env := ⟨asKey b.program,service,UInt64.ofNat slot,time⟩
  let orig := b.accounts.map ofImage
  let action := MakerRule.publish e b.ix orig
  let (post,logs) := action.getD (orig,[])
  return Json.mkObj [("accepted",toJson action.isSome),("post",toJson (post.map (·.data))),
    ("events",toJson logs)]

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    match Json.parse line >>= fromJson? >>= fixture with
    | .ok out => IO.println out.compress
    | .error e => throw (IO.userError e)

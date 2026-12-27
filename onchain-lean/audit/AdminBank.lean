import Lean.Data.Json
import Venue.Activation
import Venue.Release
import Venue.FundingWire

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
  let e : Env := ⟨r,lookup,⟨b.slot,b.slot⟩⟩
  let xs := b.accounts.map ofImage
  let hash : Registry.Digest := fun s =>
    if s == b.hashInput && b.digest.length == 2 then some (UInt16.ofNat (decode b.digest)) else none
  let feed : Derive := fun seeds =>
    if b.mark.seeds == seeds then some (asKey b.mark.address,b.mark.bump) else none
  let out := Release.dispatch e b.ix xs <|>
    FundingWire.dispatch e b.ix xs <|>
    Activation.dispatch e b.ix xs <|>
    Observation.dispatch e (asKey b.oracle) feed b.ix xs <|>
    Registry.dispatch e hash b.ix xs <|> (Creation.dispatch e b.ix xs).map (fun post => (post,[])) <|>
    Governance.dispatch e b.ix xs
  let (post,events) := out.getD (xs,[])
  return Json.mkObj [("accepted",toJson out.isSome), ("post", toJson (post.map (·.data))),
    ("owners",toJson (post.map (fun a => asBytes a.account.program))), ("events",toJson events)]

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    match Json.parse line >>= fromJson? >>= fixture with
    | .ok out => IO.println out.compress
    | .error e => throw (IO.userError e)

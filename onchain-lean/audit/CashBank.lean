import Lean.Data.Json
import Venue.OwnerEnvelope

/-! Host adapter. Keys and PDA witnesses come from the signed fixture builder.
A bank contains only initialized, unfrozen, ordinary classic token accounts. -/
open Lean Venue Venue.CashAccounts Venue.CashEntry Venue.CashWire Venue.Wire

def bounded (width : Nat) (j : Json) : Except String Nat := do
  let n ← j.getNat?
  unless n < 2^width do throw "out of range"
  return n

local instance : FromJson UInt8 := ⟨fun j => UInt8.ofNat <$> bounded 8 j⟩
local instance : FromJson UInt16 := ⟨fun j => UInt16.ofNat <$> bounded 16 j⟩
local instance : FromJson UInt32 := ⟨fun j => UInt32.ofNat <$> bounded 32 j⟩
local instance : ToJson UInt8 := ⟨fun n => toJson n.toNat⟩

structure Image where
  address : List UInt8
  program : List UInt8
  writable : Bool
  signer : Bool
  executable : Bool
  data : List UInt8
  deriving FromJson

structure Bank where
  ix : List UInt8
  clearing : List UInt8
  spl : List UInt8
  accounts : List Image
  domainId : UInt16
  marginId : UInt32
  owner : List UInt8
  mint : List UInt8
  pdas : List (UInt8 × List UInt8)
  slot : UInt64
  target : UInt32
  markets : List (UInt32 × List (List UInt8))
  deriving FromJson

def asKey (bytes : Bytes) : Key := BitVec.ofNat 256 (decode bytes)
def asBytes (k : Key) : Bytes := encode 32 k.toNat

def ofImage (a : Image) : Raw :=
  ⟨⟨asKey a.address, asKey a.program, a.writable⟩, a.signer, a.executable, a.data⟩

def fixture (b : Bank) : Except String Json := do
  let some (_, ma) := b.pdas[1]? | throw "missing margin PDA"
  let seeds : List Seed :=
    [.domain b.domainId, .margin (asKey b.owner) b.marginId, .cash b.domainId 0,
     .vaultAuth b.domainId 0, .vault b.domainId 0 (asKey b.mint),
     .margin (asKey b.owner) (b.marginId + 1), .isolated (asKey ma) 3 1, .market b.target]
  unless b.pdas.length == seeds.length && b.accounts.length ≥ 2 &&
      b.accounts.all (fun a => a.address.length == 32 && a.program.length == 32) &&
      b.pdas.all (fun p => p.2.length == 32) &&
      [b.clearing,b.spl,b.owner,b.mint].all (fun a => a.length == 32) do
    throw "bad fixture metadata"
  let table := seeds.zip b.pdas
  let r : Runtime := ⟨asKey b.clearing, asKey b.spl, fun seed bump =>
    (table.find? (fun e => decide (e.1 = seed) && e.2.1 == bump)).map (fun e => asKey e.2.2)⟩
  let accounts := b.accounts.map ofImage
  let some op := Engine.lookup b.ix | throw "unknown engine selector"
  let now : RiskWire.Clock := ⟨b.slot.toNat,b.slot.toNat⟩
  let mut reason := Json.null
  match op.family with
  | .owner =>
    reason := match OwnerFault.first (OwnerFault.checks r now (OwnerEnvelope.arguments accounts b.ix) accounts) with
      | none => Json.null
      | some .framework => toJson "framework"
      | some (.custom n) => toJson n
  | .cash =>
    let [_,_,_,_,_,_,v,w,_] := accounts.take 9 | throw "bad fixture layout"
    unless [v,w].all (fun a => byte a 108 == 1 && read a.data 109 4 == 0) do
      throw "requires ordinary initialized token accounts"
  | _ => throw "unexpected family for cash fixture"
  let host := fun (s : Balances) (call : Call) =>
    (⟨token s call.amount call.signer.isSome, some b.slot⟩ : Response)
  let directory : RiskWire.Directory := fun domain market => do
    guard (domain == b.domainId)
    let some (_, [a,d,e,f]) := b.markets.find? (·.1 == market) | none
    guard ([a,d,e,f].all (·.length == 32))
    return ⟨asKey a, asKey d, asKey e, asKey f⟩
  let input : Engine.Inputs := ⟨⟨r,fun _ => none,now⟩,directory,host,0,fun _ => none,fun _ => none⟩
  let report := OwnerEnvelope.dispatch input b.ix accounts
  let calls := report.transfer.toList.map fun c =>
    Json.mkObj [("program", toJson (asBytes c.program)),
      ("accounts", toJson ([c.source,c.mint,c.destination,c.authority].map asBytes)),
      ("data", toJson (transferData c))]
  return Json.mkObj [("error",reason), ("accepted",toJson report.accepted),
    ("post", toJson (report.post.map (·.data))),
    ("calls", toJson calls), ("events", toJson report.events)]

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    match Json.parse line >>= fromJson? >>= fixture with
    | .ok out => IO.println out.compress
    | .error e => throw (IO.userError e)

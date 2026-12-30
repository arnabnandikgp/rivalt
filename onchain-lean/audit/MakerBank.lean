import Lean.Data.Json
import MakerInitPlan
import MakerQuoteRule
import FirmRule
import MakerManageRule
import FirmWriteRule
import LaneEndHost
import ProducerAliases
import LaneStartHost
import LaneControlRule
import LaneCashConservation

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
  lamports : String
  deriving FromJson

structure Witness where
  program : Option Bytes := none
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
  rate : Nat
  base : Nat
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
  let some funds := b.accounts.mapM (fun a => a.lamports.toNat?) | throw "expected balances"
  let owners := b.accounts.map (·.program)
  let find (seeds : List Bytes) := do
    let hit ← b.pdas.find? (fun x => x.seeds.dropLast == seeds)
    let some [bump] := hit.seeds.getLast? | none
    return (asKey hit.address,bump)
  let rt : FirmRule.Env := ⟨asKey b.program,service,UInt64.ofNat slot,UInt64.ofNat (BitVec.ofInt 64 time).toNat⟩
  if b.ix.take 8 == LaneStartWire.selector || b.ix.take 8 == LaneControlWire.selector then
    unless b.rate > 0 && b.base == 128*b.rate do throw "unsupported local rent"
    unless b.pdas.all (fun a => (a.program.getD []).length == 32) do throw "missing PDA program"
    let locate : LaneStartWire.Find := fun pid seeds => do
      let hit ← b.pdas.find? (fun x => x.program == some (Governance.asBytes pid) &&
        x.seeds.dropLast == seeds)
      let some [bump] := hit.seeds.getLast? | none
      return (asKey hit.address,bump)
    let clearing := fun seeds =>
      (b.pdas.find? (fun x => x.program == some b.program && x.seeds == seeds)).map
        (fun x => asKey x.address)
    let ctx : FirmWriteRule.Runtime := ⟨{rt with address := clearing},locate rt.clearing,b.rate⟩
    if b.ix.take 8 == LaneControlWire.selector then
      let lookup := fun pid seeds =>
        (b.pdas.find? (fun x => x.program == some (Governance.asBytes pid) && x.seeds == seeds)).map
          (fun x => asKey x.address)
      let result := LaneControlRule.attempt ⟨ctx,lookup,time⟩ b.ix orig
      let address := fun i : Nat => (b.accounts[i]?.map Image.address).getD []
      let calls := if result.called then
        [Json.mkObj [("program",toJson (address 4)),("accounts",toJson ([0,3,6].map address)),
          ("data",toJson (LaneControlWire.payload b.ix))]] else []
      return Json.mkObj [("accepted",toJson result.success),("post",toJson (result.rows.map (·.data))),
        ("events",toJson result.events),("committedEvents",toJson (LaneControlRule.committed result)),
        ("funds",toJson funds),("calls",toJson calls),
        ("owners",toJson (result.rows.map (Governance.asBytes ·.account.program)))]
    let candidate := LaneStartHost.attempt ctx locate b.ix orig funds
    let act := LaneStartHost.commit ctx candidate
    let out := (act.map LaneStartHost.Receipt.rows).getD orig
    let balances := (act.map LaneStartHost.Receipt.balances).getD funds
    let calls := (LaneStartHost.calls ctx b.ix orig funds).map fun (dst,space) =>
      Json.mkObj [("program",toJson (List.replicate 32 (0 : UInt8))),
        ("accounts",toJson ([1,dst].map fun i : Nat => (b.accounts[i]?.map Image.address).getD [])),
        ("data",toJson (Wire.encode 4 0 ++ Wire.encode 8 (ProducerRegistration.rent ctx space) ++
          Wire.encode 8 space ++ b.program))]
    return Json.mkObj [("accepted",toJson act.isSome),("post",toJson (out.map (·.data))),
      ("events",toJson (LaneStartHost.attempted candidate)),
      ("committedEvents",toJson (LaneStartHost.attempted act)),
      ("funds",toJson balances),("calls",toJson calls),
      ("owners",toJson (out.map (Governance.asBytes ·.account.program)))]
  if b.ix.take 8 == ProducerRegistration.selector then
    unless b.rate > 0 && b.base == 128*b.rate do throw "unsupported local rent"
    let ctx : FirmWriteRule.Runtime := ⟨rt,find,b.rate⟩
    let act := ProducerAliases.result ctx b.ix orig funds
    let (out,balances) := act.getD (orig,funds)
    let calls := (ProducerAliases.calls ctx b.ix orig funds).map fun (dst,space) =>
      Json.mkObj [("program",toJson (List.replicate 32 (0 : UInt8))),
        ("accounts",toJson ([1,dst].map fun i : Nat => (b.accounts[i]?.map Image.address).getD [])),
        ("data",toJson (Wire.encode 4 0 ++ Wire.encode 8 (ProducerRegistration.rent ctx space) ++
          Wire.encode 8 space ++ b.program))]
    return Json.mkObj [("accepted",toJson act.isSome),("post",toJson (out.map (·.data))),
      ("events",toJson ([] : List Bytes)),("funds",toJson balances),("calls",toJson calls),
      ("owners",toJson (out.map (Governance.asBytes ·.account.program)))]
  if b.ix.take 8 == LaneCashWire.selector then
    let env : Governance.Env := ⟨⟨rt.clearing,0,fun _ _ => none⟩,find,⟨slot,time⟩⟩
    let result := LaneCashHost.execute ⟨env,service⟩ b.ix orig
    return Json.mkObj [("accepted",toJson result.committed),("post",toJson (result.rows.map (·.data))),
      ("events",toJson result.events),("committedEvents",toJson (LaneCashHost.logs result)),
      ("funds",toJson funds),("owners",toJson (result.rows.map (Governance.asBytes ·.account.program)))]
  if b.ix.take 8 == LaneEndWire.selector true || b.ix.take 8 == LaneEndWire.selector false then
    let resolve := fun seeds => (find seeds).map Prod.fst
    let act := LaneEndHost.run rt resolve b.ix orig
    let (post,committed) := act.getD (orig,[])
    let logs := LaneEndHost.attempted rt resolve b.ix orig
    return Json.mkObj [("accepted",toJson act.isSome),("post",toJson (post.map (·.data))),
      ("events",toJson logs),("committedEvents",toJson committed),
      ("funds",toJson funds),("owners",toJson owners)]
  if b.ix.take 8 == FirmWriteRule.publishTag then
    let act := FirmWriteRule.publish rt b.ix orig
    return Json.mkObj [("accepted",toJson act.isSome),("post",toJson ((act.getD orig).map (·.data))),
      ("events",toJson ([] : List Bytes)),("funds",toJson funds),("owners",toJson owners)]
  if b.ix.take 8 == FirmWriteRule.enrollTag then
    unless b.rate > 0 && b.base == 128*b.rate do throw "unsupported local rent"
    let context : FirmWriteRule.Runtime := ⟨rt,find,b.rate⟩
    let act := FirmWriteRule.enroll context b.ix orig funds
    let (out,balances) := act.getD (orig,funds)
    let calls := if (FirmWriteRule.prepare context orig funds).isSome then
      [Json.mkObj [("program",toJson (List.replicate 32 (0 : UInt8))),
        ("accounts",toJson ([1,5].map fun i => (b.accounts[i]?.map (·.address)).getD [])),
        ("data",toJson (Wire.encode 4 0 ++ Wire.encode 8 (FirmWriteRule.rent context) ++
          Wire.encode 8 1750 ++ b.program))]]
      else []
    return Json.mkObj [("accepted",toJson act.isSome),("post",toJson (out.map (·.data))),
      ("events",toJson ([] : List Bytes)),("funds",toJson balances),("calls",toJson calls),
      ("owners",toJson (out.map (Governance.asBytes ·.account.program)))]
  let move := b.ix.take 8 == FirmRule.selector true
  if move || b.ix.take 8 == FirmRule.selector false then
    let act := FirmRule.execute rt b.ix orig move
    let post := (act.getD orig).map (·.data)
    return Json.mkObj [("accepted",toJson act.isSome),("post",toJson post),
      ("events",toJson ([] : List Bytes)),("funds",toJson funds),("owners",toJson owners)]
  if b.ix.take 8 == MakerExitRule.selector then
    let act := MakerExitRequest.execute ⟨asKey b.program,service⟩ b.ix orig
    let post := (act.getD orig).map (·.data)
    return Json.mkObj [("accepted",toJson act.isSome),("post",toJson post),
      ("events",toJson ([] : List Bytes)),("funds",toJson funds),("owners",toJson owners)]
  if b.ix.take 8 == MakerInitRule.selector then
    unless b.rate > 0 && b.base == 128*b.rate do throw "unsupported local rent"
    let rt : MakerInitRule.Runtime := ⟨asKey b.program,find,slot,b.rate⟩
    let action := MakerInitRule.create rt b.ix orig funds
    let (post,balances,committed) := action.getD (orig.map (·.data),funds,[])
    let logs := MakerInitPlan.logs rt b.ix orig funds
    let programs := if action.isSome then (owners.set 1 b.program).set 2 b.program else owners
    return Json.mkObj [("accepted",toJson action.isSome),("post",toJson post),
      ("events",toJson logs),("committedEvents",toJson committed),
      ("funds",toJson balances),("owners",toJson programs)]
  if b.ix.take 8 == MakerManageRule.selector then
    let action := MakerManageRule.execute e b.ix orig
    let (post,logs) := action.getD (orig,[])
    return Json.mkObj [("accepted",toJson action.isSome),("post",toJson (post.map (·.data))),
      ("events",toJson logs),("funds",toJson funds),("owners",toJson owners)]
  if b.ix.take 8 == MakerQuoteRule.selector then
    let reply := MakerQuoteRule.quote e b.ix orig
    return Json.mkObj [("accepted",toJson reply.isSome),("post",toJson (orig.map (·.data))),
      ("events",toJson ([] : List Bytes)),("funds",toJson funds),("owners",toJson owners),
      ("reply",toJson (reply.getD []))]
  let action := MakerRule.publish e b.ix orig
  let (post,logs) := action.getD (orig,[])
  return Json.mkObj [("accepted",toJson action.isSome),("post",toJson (post.map (·.data))),
    ("events",toJson logs),("funds",toJson funds),("owners",toJson owners)]

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    match Json.parse line >>= fromJson? >>= fixture with
    | .ok out => IO.println out.compress
    | .error e => throw (IO.userError e)

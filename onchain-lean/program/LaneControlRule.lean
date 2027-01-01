import LaneControlBook
import LaneStartHost

namespace Program.LaneControlRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FirmWriteRule (Runtime records registered)
open LaneControlWire (selector payload)
open LaneControlDepth (advance)
open Governance (field)

structure Env where
  clearing : FirmWriteRule.Runtime
  producerAddress : Key → List Bytes → Option Key
  unix : Int

def seeds (lane : Raw) := [[109,97,107,101,114,95,99,116,114,108],field lane 46 32]

/-- Address resolution is scoped to the program that owns each seed family.
The maker uses a two-seed controller search and a four-seed book check. -/
def producer (e : Env) (id : Key) : MakerRule.Env :=
  ⟨id,fun args => if args.length = 2 then (e.clearing.find args).map Prod.fst
                 else e.producerAddress id args,e.clearing.env.slot,e.unix⟩

def signer (a : Raw) := {a with signer := true,account := {a.account with writable := false}}
def target (a : Raw) := {a with signer := false}

def roles (o r l c p d b : Raw) := [o,r,l,c,p,d,b]

def bound (e : Env) (o r l c p d b : Raw) (msg : Bytes) :=
  msg.take 8 == selector && 493 ≤ msg.length &&
  decide ((roles o r l c p d b).map (·.account.key)).Nodup &&
  o.signer && l.account.writable && b.account.writable &&
  records e.clearing.env r l && registered e.clearing.env o r l &&
  key r 110 == p.account.key && key r 142 == d.account.key && key l 78 == b.account.key &&
  (e.clearing.find (seeds l)).map Prod.fst == some c.account.key &&
  (ProducerRule.check p d (key r 174)).isNone &&
  decide (LaneControlDepth.clear l msg)

def invoke (e : Env) (o c p b : Raw) (msg : Bytes) :=
  MakerManageRule.execute (producer e p.account.key) (payload msg) [signer o,signer c,target b]

structure Receipt where
  rows : List Raw
  called : Bool
  events : List Bytes
  success : Bool

def reject (a : List Raw) (called : Bool) (events : List Bytes) : Receipt :=
  ⟨a,called,events,false⟩

def check (r l b : Raw) (msg : Bytes) : Bool :=
  b.account.key == key l 78 && b.account.program == key r 110 &&
  !b.executable && b.account.writable && b.data.length == 619 &&
  b.data.take 8 == MakerRule.bookTag && byte b 8 == 1 &&
  key b 10 == key r 46 && key b 106 == key l 46 &&
  read b.data 138 4 == read r.data 10 4 && key b 42 == key r 14 &&
  MakerInitRule.part b.data 190 429 == MakerInitRule.part msg 24 429 &&
  read msg 8 8 + 1 < 2^64 && read b.data 182 8 == read msg 8 8 + 1 &&
  MakerInitRule.part b.data 142 40 == MakerInitRule.part msg 453 40

def attempt (e : Env) (msg : Bytes) (a : List Raw) : Receipt :=
  match a with
  | [o,r,l,c,p,d,b] =>
    if bound e o r l c p d b msg then
      match invoke e o c p b msg with
      | some ([_,_,out],events) =>
        if check r l out msg && decide (LaneControlDepth.room l) then
          ⟨roles o r (advance l) c p d {b with data := out.data},true,events,true⟩
        else reject a true events
      | _ => reject a true []
    else reject a false []
  | _ => reject a false []

def committed (result : Receipt) := if result.success then result.events else []

end Program.LaneControlRule

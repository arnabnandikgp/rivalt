import BackstopRegister
import BackstopExitRule
import BudgetChangeRule
import MarketReservesRule
import LaneStartWire

namespace Program.BackstopRegisterRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open Governance (asBytes field)
open MarketReservesRule (price vacant created)
open BudgetOpenRule (record tied)
open Creation (zeros)

structure Fixed where
  g : Row
  o : Row
  cfg : Row
  dom : Row
  m : Row
  b : Row
  src : Row
  root : Row
  pos : Row
  cap : Row
  sys : Row

def Fixed.list (f : Fixed) (tail : List Row := []) :=
  f.g::f.o::f.cfg::f.dom::f.m::f.b::f.src::f.root::f.pos::f.cap::f.sys::tail

structure Bumps where
  root : UInt8
  pos : UInt8
  cap : UInt8

def selector : Bytes := [92,71,161,36,15,222,19,249]
abbrev selected (msg : Bytes) := 12 ≤ msg.length ∧ msg.take 8 = selector

def distinct (f : Fixed) := (List.range 11).all fun i =>
  (List.range i).all fun j => OrderInput.name (f.list []) j != OrderInput.name (f.list []) i

abbrev signers (rt : Runtime) (f : Fixed) :=
  f.g.raw.signer = true ∧ f.o.raw.signer = true ∧ f.o.raw.account.writable = true ∧
  record rt f.cfg 42 [45,39,101,43,115,72,131,40] ∧
  record rt f.dom 82 [167,191,231,63,146,41,115,27] ∧
  record rt f.m 83 [219,190,213,55,0,227,198,154]

abbrev records (rt : Runtime) (f : Fixed) :=
  record rt f.b 76 [40,78,157,206,244,6,41,70] ∧ f.b.raw.account.writable = true ∧
  record rt f.src 162 [152,17,142,195,80,196,161,48] ∧
  162 + 96 * Wire.read f.src.raw.data 150 4 ≤ f.src.raw.data.length ∧
  f.src.raw.account.writable = true

abbrev header (rt : Runtime) (f : Fixed) :=
  signers rt f ∧ records rt f ∧ f.sys.raw.account.key = 0 ∧ f.sys.raw.executable = true

def rootSeeds (f : Fixed) (msg : Bytes) :=
  [BackstopExitRule.root, asBytes f.o.raw.account.key, (msg.drop 8).take 4]
def positionSeeds (f : Fixed) := LaneStartWire.positionSeeds f.root.raw f.m.raw
def capSeeds (f : Fixed) :=
  [BackstopExitRule.cap, asBytes f.root.raw.account.key, field f.m.raw 42 4]

abbrev authorities (rt : Runtime) (f : Fixed) :=
  (rt.env.derive (BudgetOpenRule.config f.cfg.raw) = some f.cfg.raw.account.key ∧ tied f.cfg f.g) ∧
  (rt.env.derive [Creation.seed "domain",field f.dom.raw 10 2,[byte f.dom.raw 9]] =
    some f.dom.raw.account.key ∧ byte f.dom.raw 8 = 7) ∧
  (rt.env.derive (BudgetOpenRule.market f.m.raw) = some f.m.raw.account.key ∧ tied f.m f.dom) ∧
  (rt.env.derive (BudgetChangeRule.seeds f.m f.b) = some f.b.raw.account.key ∧ tied f.b f.m)

abbrev source (f : Fixed) :=
  key f.src.raw 42 = f.o.raw.account.key ∧ key f.src.raw 10 = f.dom.raw.account.key ∧
  byte f.src.raw 8 = 7 ∧ Wire.read f.src.raw.data 78 4 = 0 ∧ byte f.src.raw 82 = 0 ∧
  Venue.Owner.clear f.src.raw = true

abbrev parents (rt : Runtime) (f : Fixed) :=
  authorities rt f ∧ rt.env.derive (BackstopExitRule.seeds BackstopExitRule.root
    f.o.raw.account.key f.src.raw) = some f.src.raw.account.key ∧ source f

def total (rt : Runtime) (f : Fixed) :=
  price rt f.root 1698 + price rt f.pos 157 + price rt f.cap 127

abbrev payable (rt : Runtime) (f : Fixed) :=
  vacant f.root ∧ vacant f.pos ∧ vacant f.cap ∧ total rt f ≤ f.o.funds.toNat

def bumps (rt : Runtime) (msg : Bytes) (f : Fixed) : Option Bumps := do
  let r ← rt.find (rootSeeds f msg)
  let p ← rt.find (positionSeeds f)
  let c ← rt.find (capSeeds f)
  guard (r.1 = f.root.raw.account.key ∧ p.1 = f.pos.raw.account.key ∧ c.1 = f.cap.raw.account.key)
  return ⟨r.2,p.2,c.2⟩

abbrev amount (msg : Bytes) := Wire.read msg 12 8
abbrev lots (msg : Bytes) := Wire.read msg 20 8
abbrev stress (msg : Bytes) := Wire.read msg 28 8
abbrev delay (msg : Bytes) := Wire.read msg 36 8
abbrev assigned (f : Fixed) := Wire.read f.b.raw.data 60 8
abbrev ceiling (f : Fixed) := Wire.read f.b.raw.data 42 8
abbrev bseq (f : Fixed) := Wire.read f.b.raw.data 68 8
abbrev cash (f : Fixed) := Wire.read f.src.raw.data 83 8
abbrev seq (f : Fixed) := Wire.read f.src.raw.data 101 8

abbrev terms (msg : Bytes) :=
  0 < amount msg ∧ stress msg ≤ amount msg ∧ 0 < delay msg ∧ delay msg < 2^63 ∧
  0 < lots msg ∧ lots msg ≤ 100000000

abbrev allowed (msg : Bytes) (f : Fixed) :=
  terms msg ∧ assigned f + lots msg ≤ ceiling f ∧ bseq f + 1 < 2^64 ∧
  amount msg ≤ cash f ∧ cash f ≤ 10^15 ∧ seq f + 1 < 2^64

def budget (msg : Bytes) (f : Fixed) :=
  put (put f.b.raw.data 68 (encode 8 (bseq f+1))) 60 (encode 8 (assigned f+lots msg))

def debited (msg : Bytes) (f : Fixed) :=
  put (put f.src.raw.data 83 (encode 8 (cash f-amount msg))) 101 (encode 8 (seq f+1))

def margin (msg : Bytes) (f : Fixed) (rb : UInt8) :=
  [152,17,142,195,80,196,161,48,7,rb] ++ asBytes f.dom.raw.account.key ++
    asBytes f.o.raw.account.key ++ (msg.drop 8).take 4 ++ [0,2] ++ zeros 19 ++
    encode 2 1 ++ encode 8 1 ++ zeros 1589

def position (msg : Bytes) (f : Fixed) (pb : UInt8) :=
  LaneStartWire.positionData f.root.raw f.m.raw pb (amount msg)

def capacity (msg : Bytes) (f : Fixed) (cb : UInt8) :=
  [205,245,246,16,39,28,222,18,7,cb] ++ asBytes f.root.raw.account.key ++
    asBytes f.pos.raw.account.key ++ field f.m.raw 42 4 ++ (msg.drop 20).take 8 ++
    zeros 8 ++ (msg.drop 28).take 16 ++ zeros 8 ++ [1] ++ encode 8 1

def result (rt : Runtime) (msg : Bytes) (f : Fixed) (k : Bumps) : Fixed :=
  {f with
    o := {f.o with funds := UInt64.ofNat (f.o.funds.toNat-total rt f)}
    b := {f.b with raw := {f.b.raw with data := budget msg f}}
    src := {f.src with raw := {f.src.raw with data := debited msg f}}
    root := created rt f.root rt.env.program 1698 (margin msg f k.root)
    pos := created rt f.pos rt.env.program 157 (position msg f k.pos)
    cap := created rt f.cap rt.env.program 127 (capacity msg f k.cap)}

def payment (slot : Ptr) (msg : Bytes) (f : Fixed) : CashEntry.Movement :=
  ⟨7,key f.src.raw 10,slot,UInt64.ofNat (seq f+1),2,key f.src.raw 42,f.src.raw.account.key,
    f.pos.raw.account.key,UInt64.ofNat (amount msg),UInt64.ofNat (cash f-amount msg),
    UInt64.ofNat (amount msg)⟩

def logs (slot : Ptr) (msg : Bytes) (f : Fixed) (k : Bumps) :=
  [movement (payment slot msg f),BackstopExitRule.event (margin msg f k.root)
    (capacity msg f k.cap) (asBytes f.cap.raw.account.key)]

abbrev approved (rt : Runtime) (msg : Bytes) (f : Fixed) :=
  selected msg ∧ distinct f = true ∧ header rt f ∧ payable rt f ∧ parents rt f ∧
    44 ≤ msg.length ∧ allowed msg f

set_option synthInstance.maxSize 512 in
def attempt (rt : Runtime) (slot : Ptr) (msg : Bytes) (input : List Row) :
    Option (List Row × List Bytes) := do
  let [g,o,c,d,m,b,a,r,p,k,y] := input | none
  let f : Fixed := ⟨g,o,c,d,m,b,a,r,p,k,y⟩
  guard (approved rt msg f)
  let offsets ← bumps rt msg f
  return ((result rt msg f offsets).list [],logs slot msg f offsets)

def commit (rt : Runtime) (slot : Ptr) (msg : Bytes) (input : List Row) : Option (List Row) := do
  let (out,_) ← attempt rt slot msg input
  let _::old::_ := input | none
  let _::owner::_ := out | none
  guard (owner.funds = old.funds ∨ owner.funds = 0 ∨ 128 * rt.rate ≤ owner.funds.toNat)
  return out

end Program.BackstopRegisterRule

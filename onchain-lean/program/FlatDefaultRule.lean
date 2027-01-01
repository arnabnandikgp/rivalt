import FlatDefault
import SweepFeesRule
import AdlPermitRule

namespace Program.FlatDefaultRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open Governance (asBytes field)
open MarketReservesRule (typed)
open AdlPermitRule (pda linked current address)
open SweepFeesRule (withData)

structure Bundle where
  d : Row
  m : Row
  st : Row
  risk : Row
  ma : Row
  ip : Row
  layout : Row
  r : Row
  i : Row
  mint : Row
  a : Row
  v : Row
  l : Row
  x : Row
  w : Row
  pool : Row
  j : Row
  e : Row
  tok : Row

def Bundle.list (b : Bundle) :=
  [b.d,b.m,b.st,b.risk,b.ma,b.ip,b.layout,b.r,b.i,b.mint,b.a,b.v,b.l,b.x,b.w,b.pool,b.j,b.e,b.tok]

def Bundle.ins (b : Bundle) : TopUpInsuranceRule.Bundle :=
  ⟨b.x,b.d,b.m,b.i,b.mint,b.a,b.v,b.w,b.tok⟩

/-- These projections reuse the cash and risk contracts only at their
shared fields. The unused fee lane, counters, role and permit do not take
part in this instruction. -/
def Bundle.cash (b : Bundle) : SweepFeesRule.Bundle :=
  ⟨b.d,b.m,b.i,b.mint,b.a,b.v,b.l,b.x,b.w,b.j,b.tok,b.st,b.ma,b.ip,b.r⟩

def Bundle.adl (b : Bundle) : AdlPermitRule.Bundle :=
  ⟨b.x,b.d,b.m,b.st,b.i,b.risk,b.e,b.ma,b.ip,b.layout,b.r,b.j,b.tok⟩

def selector : Bytes := [115,192,56,184,200,76,124,93]
abbrev selected (msg : Bytes) := 32 ≤ msg.length ∧ msg.take 8 = selector

def distinct (b : Bundle) := (List.range 19).all fun i =>
  (List.range i).all fun j => OrderInput.name b.list j != OrderInput.name b.list i

abbrev riskRecords (rt : Runtime) (b : Bundle) :=
  typed rt b.st 51 (encode 8 0xc2a4605fd77b7d00) ∧
  typed rt b.risk 243 (encode 8 0x0daa795200b17e82) ∧ byte b.risk.raw 242 ≤ 1 ∧
  b.ma.raw.account.writable = true ∧ b.ip.raw.account.writable = true ∧ b.r.raw.account.writable = true

abbrev ledgers (rt : Runtime) (b : Bundle) :=
  typed rt b.l 76 [127,58,92,88,165,5,130,155] ∧ b.l.raw.account.writable = true ∧
  typed rt b.pool 88 (encode 8 0x51b763cb3a2c481a) ∧ b.pool.raw.account.writable = true ∧
  typed rt b.j 204 (encode 8 0x94bbb0cb5d3e1bf2) ∧ b.j.raw.account.writable = true

abbrev header (rt : Runtime) (b : Bundle) :=
  TopUpInsuranceRule.typed rt b.ins ∧ riskRecords rt b ∧ AdlPermitRule.privateRows rt b.adl ∧
  TopUpInsuranceRule.assets b.ins ∧ ledgers rt b

def mid (b : Bundle) := field b.m.raw 42 4

abbrev state (rt : Runtime) (b : Bundle) :=
  pda rt b.st [Creation.seed "mstate",mid b] ∧ linked b.st b.m 10 ∧ current b.st ∧
    2 ≤ byte b.st.raw 50

abbrev snapshot (rt : Runtime) (b : Bundle) :=
  pda rt b.risk [Creation.seed "risk_snap",field b.d.raw 10 2,mid b] ∧
  linked b.risk b.d 11 ∧ linked b.risk b.m 43 ∧ current b.risk ∧ field b.risk.raw 75 4 = mid b

abbrev position (rt : Runtime) (b : Bundle) :=
  (rt.env.derive (StartRule.marginSeeds b.ma.raw) = some b.ma.raw.account.key ∧
    linked b.ma b.d 10 ∧ current b.ma ∧ byte b.ma.raw 78 = 0 ∧ byte b.ma.raw 82 = 0 ∧
    Wire.read b.ma.raw.data 80 2 = 0) ∧
  (pda rt b.ip [Creation.seed "iso",address b.ma,mid b,field b.ip.raw 42 2] ∧
    linked b.ip b.ma 10 ∧ current b.ip ∧ byte b.ip.raw 44 = 0 ∧ field b.ip.raw 53 4 = mid b)

abbrev settlement (rt : Runtime) (b : Bundle) :=
  pda rt b.pool [Creation.seed "settle",mid b,Creation.zeros 2] ∧ linked b.pool b.d 10 ∧
    current b.pool ∧ field b.pool.raw 42 4 = mid b ∧ Wire.read b.pool.raw.data 46 2 = 0

abbrev journal (rt : Runtime) (b : Bundle) :=
  pda rt b.j [Creation.seed "ins_journal",address b.d,mid b,Creation.zeros 2] ∧ linked b.j b.d 10 ∧
    linked b.j b.m 42 ∧ linked b.j b.i 74 ∧ current b.j ∧ Wire.read b.j.raw.data 106 2 = 0

abbrev revision (b : Bundle) :=
  (byte b.risk.raw 213 = 1 ∧ word b.e.raw 54 = word b.risk.raw 214) ∨
  (byte b.risk.raw 213 = 2 ∧ (word b.e.raw 54).toNat+1 = (word b.risk.raw 214).toNat)

abbrev evidence (rt : Runtime) (msg : Bytes) (b : Bundle) :=
  pda rt b.e [Creation.seed "default_case",address b.d,mid b,(msg.drop 8).take 8] ∧
    linked b.e b.d 10 ∧ current b.e ∧ field b.e.raw 42 4 = mid b ∧
    (word b.e.raw 46).toNat = Wire.read msg 8 8 ∧ revision b

abbrev parents (rt : Runtime) (b : Bundle) :=
  TopUpInsuranceRule.parents rt b.ins ∧ state rt b ∧ snapshot rt b ∧ position rt b ∧
    AdlPermitRule.index rt b.adl

abbrev reserves (rt : Runtime) (b : Bundle) :=
  TopUpInsuranceRule.reserve rt b.ins ∧ SweepFeesRule.ledger rt b.cash ∧
    SweepFeesRule.vault rt b.cash ∧ TopUpInsuranceRule.accounts b.ins

abbrev linkedRows (rt : Runtime) (msg : Bytes) (b : Bundle) :=
  parents rt b ∧ reserves rt b ∧ settlement rt b ∧ journal rt b ∧ evidence rt msg b

abbrev identity (msg : Bytes) (b : Bundle) :=
  (word b.risk.raw 222).toNat = Wire.read msg 8 8 ∧
  (word b.ip.raw 129).toNat = Wire.read msg 16 8 ∧ (word b.r.raw 108).toNat = Wire.read msg 24 8

abbrev empty (b : Bundle) :=
  word b.ip.raw 57 = 0 ∧ word b.ip.raw 45 = 0 ∧ word b.ip.raw 149 = 0 ∧ word b.ip.raw 137 = 0 ∧
  Wire.read b.ip.raw.data 65 16 = 0 ∧ Wire.read b.ip.raw.data 81 16 = 0

abbrev trading (b : Bundle) := RiskWire.signed b.ip.raw.data 97 16
abbrev funding (b : Bundle) := RiskWire.signed b.ip.raw.data 113 16
abbrev valid (b : Bundle) := -(10^32) ≤ trading b ∧ trading b ≤ 10^32 ∧
  -(10^32) ≤ funding b ∧ funding b ≤ 10^32

abbrev member (b : Bundle) :=
  Wire.read b.r.raw.data 79 2 < Wire.read b.layout.raw.data 54 2 ∧
  (byte b.r.raw 81 = 0 ∨ (byte b.r.raw 81 = 2 ∧ word b.r.raw 92 = 0 ∧ word b.r.raw 100 = 0))

abbrev flat (rt : Runtime) (slot : Ptr) (msg : Bytes) (b : Bundle) :=
  identity msg b ∧ empty b ∧ valid b ∧ member b ∧
    TradeDecision.outcome b.st.raw b.risk.raw slot.toNat rt.now = none

abbrev cap : Nat := 10^15
abbrev scale : Nat := 10^12
abbrev allocated (b : Bundle) := SweepFeesRule.allocated b.cash
abbrev settled (b : Bundle) := Wire.read b.l.raw.data 60 8
abbrev funded (b : Bundle) := Wire.read b.i.raw.data 76 8
abbrev source (b : Bundle) := Wire.read b.v.raw.data 64 8
abbrev custody (b : Bundle) := Wire.read b.w.raw.data 64 8
abbrev available (b : Bundle) := Wire.read b.pool.raw.data 48 16
abbrev prior (b : Bundle) := Wire.read b.j.raw.data 132 16
abbrev epoch (b : Bundle) := Wire.read b.risk.raw.data 197 8
abbrev period (b : Bundle) := Wire.read b.j.raw.data 116 8
abbrev limit (b : Bundle) := Wire.read b.j.raw.data 108 8
abbrev old (b : Bundle) := Wire.read b.j.raw.data 124 8
abbrev face (b : Bundle) := (-(trading b + funding b)).toNat
abbrev draw (b : Bundle) := (face b + (scale-1)) / scale
abbrev gross (b : Bundle) := (if period b = epoch b then old b else 0) + draw b
abbrev owed (b : Bundle) := prior b + draw b * scale - face b
abbrev refund (b : Bundle) := owed b / scale
abbrev pending (b : Bundle) := owed b % scale
abbrev net (b : Bundle) := draw b - refund b
abbrev backing (b : Bundle) :=
  available b < 2^127 ∧ prior b < 2^127 ∧ allocated b ≤ cap ∧ allocated b ≤ custody b
abbrev budget (b : Bundle) :=
  draw b ≤ funded b ∧ funded b ≤ cap ∧ funded b ≤ source b ∧
    limit b ≤ cap ∧ old b ≤ limit b ∧ period b ≤ epoch b ∧ gross b ≤ limit b
abbrev capacity (b : Bundle) :=
  prior b < scale ∧ available b + prior b ≤ custody b * scale ∧
    available b + prior b + draw b * scale ≤ cap * scale ∧ custody b + draw b < 2^64

abbrev accounting (b : Bundle) := 0 < face b ∧ backing b ∧ face b ≤ cap*scale ∧ budget b ∧ capacity b

abbrev token (b : Bundle) := SweepFeesRule.token b.cash
abbrev advances (r : Row) (off : Nat) := Wire.read r.raw.data off 8 + 1 < 2^64
abbrev room (b : Bundle) :=
  advances b.i 84 ∧ advances b.j 196 ∧ Wire.read b.j.raw.data 148 16 + draw b < 2^128 ∧
    Wire.read b.j.raw.data 164 16 + refund b < 2^128 ∧ Wire.read b.j.raw.data 180 16 + face b < 2^128

abbrev counters (b : Bundle) :=
  allocated b + net b ≤ cap ∧ advances b.r 108 ∧ advances b.ma 101 ∧ advances b.pool 80 ∧
    advances b.l 68

abbrev proposed (rt : Runtime) (slot : Ptr) (msg : Bytes) (b : Bundle) :=
  selected msg ∧ distinct b = true ∧ header rt b ∧ linkedRows rt msg b ∧
  flat rt slot msg b ∧ accounting b

abbrev admit (rt : Runtime) (slot : Ptr) (msg : Bytes) (b : Bundle) :=
  proposed rt slot msg b ∧ token b ∧ room b ∧ counters b

def advance (r : Row) (off : Nat) := encode 8 (Wire.read r.raw.data off 8 + 1)

def charged (b : Bundle) :=
  put (put (put b.j.raw.data 116 (encode 8 (epoch b))) 124 (encode 8 (gross b)))
    132 (encode 16 (pending b))

def accumulated (b : Bundle) :=
  put (put (put (put (charged b) 148 (encode 16 (Wire.read b.j.raw.data 148 16 + draw b)))
    164 (encode 16 (Wire.read b.j.raw.data 164 16 + refund b)))
    180 (encode 16 (Wire.read b.j.raw.data 180 16 + face b))) 196 (advance b.j 196)

def result (b : Bundle) : Bundle :=
  {b with
    ma := withData b.ma (put b.ma.raw.data 101 (advance b.ma 101))
    ip := withData b.ip (put b.ip.raw.data 97 (encode 32 0))
    r := withData b.r (put b.r.raw.data 108 (advance b.r 108))
    i := withData b.i (put (put b.i.raw.data 76 (encode 8 (funded b - net b))) 84 (advance b.i 84))
    v := withData b.v (put b.v.raw.data 64 (encode 8 (source b - net b)))
    l := withData b.l (put (put b.l.raw.data 60 (encode 8 (settled b + net b))) 68 (advance b.l 68))
    w := withData b.w (put b.w.raw.data 64 (encode 8 (custody b + net b)))
    pool := withData b.pool (put (put b.pool.raw.data 48 (encode 16 (available b + face b)))
      80 (advance b.pool 80))
    j := withData b.j (accumulated b)}

def event (b : Bundle) :=
  encode 8 0xc3ec148f4c42569a ++ [7] ++ address b.d ++ mid b ++ field b.risk.raw 222 8 ++
    field b.ip.raw 129 8 ++ address b.ip ++ advance b.r 108 ++ encode 8 (epoch b) ++
    address b.v ++ address b.w ++ encode 8 (draw b) ++ encode 8 (refund b) ++ encode 16 (face b) ++
    encode 16 (pending b) ++ encode 16 (available b+face b) ++ encode 8 (source b-net b) ++
    encode 8 (custody b+net b) ++ encode 8 (funded b-net b) ++ encode 8 (gross b) ++ advance b.j 196

/-- CashEntry.Call describes the instruction bytes and metas. The insurance
signer uses its own seed table, separate from the vault authority. -/
def pay (b : Bundle) : CashEntry.Call :=
  ⟨b.tok.raw.account.key,b.v.raw.account.key,b.mint.raw.account.key,b.w.raw.account.key,
    b.a.raw.account.key,none,UInt64.ofNat (draw b),6⟩

def repay (b : Bundle) : CashEntry.Call :=
  ⟨b.tok.raw.account.key,b.w.raw.account.key,b.mint.raw.account.key,b.v.raw.account.key,
    b.x.raw.account.key,some (.vaultAuth (UInt16.ofNat (Wire.read b.d.raw.data 10 2)) 0,
      byte b.d.raw 77),UInt64.ofNat (refund b),6⟩

def attempted (b : Bundle) := pay b :: (if token b ∧ 0 < refund b then [repay b] else [])

def unpack : List Row → Option Bundle
  | [d,m,st,risk,ma,ip,layout,r,i,mint,a,v,l,x,w,pool,j,e,tok] => some ⟨d,m,st,risk,ma,ip,layout,r,i,mint,a,v,l,x,w,pool,j,e,tok⟩
  | _ => none

set_option synthInstance.maxSize 8192 in
instance (rt : Runtime) (b : Bundle) : Decidable (header rt b) := by
  unfold header
  infer_instance

set_option synthInstance.maxSize 8192 in
instance (rt : Runtime) (msg : Bytes) (b : Bundle) : Decidable (linkedRows rt msg b) := by
  unfold linkedRows
  infer_instance

def called (rt : Runtime) (slot : Ptr) (msg : Bytes) (input : List Row) : List CashEntry.Call :=
  match unpack input with
  | none => []
  | some b => if proposed rt slot msg b then attempted b else []

def attempt (rt : Runtime) (slot : Ptr) (msg : Bytes) (input : List Row) :
    Option (List Row × List Bytes) := do
  let b ← unpack input
  guard (admit rt slot msg b)
  return ((result b).list,[event b])

end Program.FlatDefaultRule

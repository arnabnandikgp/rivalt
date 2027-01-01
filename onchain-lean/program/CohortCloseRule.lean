import CohortClose
import ReceiptFinalRule
import CohortCloseCreatePair

namespace Program.CohortCloseRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open Governance (field asBytes)
open SweepFeesRule (environment withData)
open MarketReservesRule (typed)
open AdlPermitRule (linked pda current address)
open ReceiptFinalHistorical (atoms amount scale cap)
open FlatDefaultRule (advances advance)
open CohortCloseCreateRule (Permit receiptSeeds progressSeeds)

structure Bundle where
  payer : Row
  d : Row
  m : Row
  i : Row
  mint : Row
  a : Row
  v : Row
  l : Row
  x : Row
  w : Row
  pool : Row
  j : Row
  tok : Row
  st : Row
  risk : Row
  ly : Row
  ma : Row
  ip : Row
  ex : Row
  c : Row
  r : Row
  g : Row
  sys : Row

def Bundle.list (b : Bundle) (tail : List Row) :=
  [b.payer,b.d,b.m,b.i,b.mint,b.a,b.v,b.l,b.x,b.w,b.pool,b.j,b.tok,b.st,b.risk,b.ly,b.ma,b.ip,b.ex,b.c,b.r,b.g,b.sys] ++ tail

def Bundle.cash (b : Bundle) : FlatDefaultRule.Bundle :=
  ⟨b.d,b.m,b.st,b.risk,b.ma,b.ip,b.ly,b.ex,b.i,b.mint,b.a,b.v,b.l,b.x,b.w,b.pool,b.j,b.c,b.tok⟩

def Bundle.posts (b : Bundle) : CohortCloseCreateRule.Roles := ⟨b.payer,b.d,b.r,b.g,b.sys⟩
def Bundle.market (b : Bundle) := field b.m.raw 42 4
def Bundle.key (b : Bundle) := address b.d ++ b.market

def parse : List Row → Option (Bundle × List Row)
  | payer::d::m::i::mint::a::v::l::x::w::pool::j::tok::st::risk::ly::ma::ip::ex::c::r::g::sys::tail =>
      some (⟨payer,d,m,i,mint,a,v,l,x,w,pool,j,tok,st,risk,ly,ma,ip,ex,c,r,g,sys⟩,tail)
  | _ => none

def selector : Bytes := [138,29,49,214,35,210,196,241]
abbrev selected (msg : Bytes) := msg.take 8 = selector ∧ 68 ≤ msg.length

def distinct (rows : List Row) :=
  (List.range rows.length).all fun i =>
    (List.range i).all fun j => OrderInput.name rows j != OrderInput.name rows i

abbrev privateRows (rt : Runtime) (b : Bundle) :=
  typed rt b.ma 162 (encode 8 0x30a1c450c38e1198) ∧
  162 + Wire.read b.ma.raw.data 150 4 * 96 ≤ b.ma.raw.data.length ∧
  typed rt b.ip 157 (encode 8 0x3e53b672c047a967) ∧
  typed rt b.ly 64 (encode 8 0xd6f0d82b7c842afb) ∧
  typed rt b.ex 124 (encode 8 0xa82d6fe0ceb6c985) ∧
  typed rt b.c 127 (encode 8 0x12de1c2710f6f5cd)

abbrev header (rt : Runtime) (b : Bundle) :=
  MarketReservesPay.Valid b.payer b.sys ∧ TopUpInsuranceRule.typed rt b.cash.ins ∧
  TopUpInsuranceRule.assets b.cash.ins ∧ FlatDefaultRule.ledgers rt b.cash ∧
  FlatDefaultRule.riskRecords rt b.cash ∧ privateRows rt b

abbrev parents (rt : Runtime) (b : Bundle) :=
  TopUpInsuranceRule.parents rt b.cash.ins ∧ FlatDefaultRule.reserves rt b.cash ∧
  FlatDefaultRule.settlement rt b.cash ∧ FlatDefaultRule.journal rt b.cash

abbrev receiver (rt : Runtime) (b : Bundle) :=
  FlatDefaultRule.state rt b.cash ∧ byte b.st.raw 50 ≤ 3 ∧ FlatDefaultRule.snapshot rt b.cash ∧
  FlatDefaultRule.position rt b.cash ∧ byte b.ma.raw 79 = 2 ∧ AdlPermitRule.index rt b.cash.adl ∧
  pda rt b.c [Creation.seed "backstop_cap",address b.ma,b.market] ∧
  linked b.c b.ma 10 ∧ linked b.c b.ip 42 ∧ current b.c ∧
  byte b.c.raw 118 = 1 ∧ field b.c.raw 74 4 = b.market

def origin (msg : Bytes) : Venue.Tick.Location :=
  ⟨msg[42]?.getD 0,RiskWire.signed msg 43 8,Wire.read msg 51 1⟩

abbrev layout (msg : Bytes) (b : Bundle) :=
  byte b.risk.raw 213 = 0 ∧ atoms b.risk 214 = Wire.read msg 68 8 ∧
  atoms b.ex 108 = Wire.read msg 76 8 ∧ Wire.read msg 52 8 = 1 ∧
  (origin msg).offset < 64 ∧ (origin msg).side ≤ 1 ∧
  Wire.read msg 40 2 < Wire.read b.ly.raw.data 54 2

abbrev permitted (rt : Runtime) (slot : Ptr) (b : Bundle) :=
  0 ≤ rt.now ∧ (atoms b.c 110 = 0 ∨ rt.now < RiskWire.signed b.c.raw.data 110 8) ∧
  TradeDecision.outcome b.st.raw b.risk.raw slot.toNat rt.now = none

abbrev fresh (msg : Bytes) (b : Bundle) (cell : Venue.Tick.Cell) :=
  0 < cell.count ∧ cell.generation = Wire.read msg 60 8 ∧
  ¬ (byte b.ex.raw 81 = 1 ∧ field b.ex.raw 79 2 ++ field b.ex.raw 82 26 = (msg.drop 40).take 28)

set_option synthInstance.maxSize 8192 in
instance (rt : Runtime) (b : Bundle) : Decidable (header rt b) := by
  unfold header
  infer_instance

end Program.CohortCloseRule

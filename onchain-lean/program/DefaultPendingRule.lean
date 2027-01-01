import DefaultPendingWitnessed
import AdlPermitRule

namespace Program.DefaultPendingRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open MarketReservesRule (typed vacant created price)
open AdlPermitExposure (equity)

structure Bundle where
  g : Row
  d : Row
  m : Row
  st : Row
  risk : Row
  ma : Row
  ip : Row
  l : Row
  r : Row
  dst : Row
  sys : Row

def rows (b : Bundle) (rest : List Row) :=
  b.g::b.d::b.m::b.st::b.risk::b.ma::b.ip::b.l::b.r::b.dst::b.sys::rest

def selector : Bytes := [203,73,230,99,149,22,16,72]
abbrev selected (msg : Bytes) := 16 ≤ msg.length ∧ msg.take 8 = selector

abbrev distinct (b : Bundle) := ((rows b []).map (·.raw.account.key)).Nodup

abbrev publicRows (rt : Runtime) (b : Bundle) :=
  b.g.raw.signer = true ∧ b.g.raw.account.writable = true ∧
  typed rt b.d 82 [167,191,231,63,146,41,115,27] ∧
  typed rt b.m 83 [219,190,213,55,0,227,198,154] ∧
  typed rt b.st 51 (encode 8 0xc2a4605fd77b7d00) ∧
  typed rt b.risk 243 (encode 8 0x0daa795200b17e82) ∧ byte b.risk.raw 242 ≤ 1 ∧
  b.risk.raw.account.writable = true

abbrev privateRows (rt : Runtime) (b : Bundle) :=
  typed rt b.ma 162 (encode 8 0x30a1c450c38e1198) ∧
  162 + Wire.read b.ma.raw.data 150 4 * 96 ≤ b.ma.raw.data.length ∧
  typed rt b.ip 157 (encode 8 0x3e53b672c047a967) ∧
  typed rt b.l 64 (encode 8 0xd6f0d82b7c842afb) ∧
  typed rt b.r 124 (encode 8 0xa82d6fe0ceb6c985)

abbrev header (rt : Runtime) (b : Bundle) :=
  publicRows rt b ∧ privateRows rt b ∧ b.sys.raw.account.key = 0 ∧ b.sys.raw.executable = true

def did (b : Bundle) := field b.d.raw 10 2
def mid (b : Bundle) := field b.m.raw 42 4
def address (r : Row) := asBytes r.raw.account.key
def seeds (b : Bundle) (msg : Bytes) :=
  [Creation.seed "default_case",address b.d,mid b,(msg.drop 8).take 8]

abbrev pda (rt : Runtime) (r : Row) (ls : List Bytes) :=
  rt.env.derive (ls ++ [[byte r.raw 9]]) = some r.raw.account.key

abbrev linked (a b : Row) (off : Nat) := key a.raw off = b.raw.account.key
abbrev current (r : Row) := byte r.raw 8 = 7

abbrev listing (rt : Runtime) (b : Bundle) :=
  (pda rt b.d [Creation.seed "domain",did b] ∧ current b.d) ∧
  (pda rt b.m [Creation.seed "market",mid b] ∧ linked b.m b.d 10 ∧ current b.m) ∧
  (pda rt b.st [Creation.seed "mstate",mid b] ∧ linked b.st b.m 10 ∧ current b.st ∧
    byte b.st.raw 50 ≥ 2)

abbrev snapshot (rt : Runtime) (b : Bundle) :=
  pda rt b.risk [Creation.seed "risk_snap",did b,mid b] ∧ linked b.risk b.d 11 ∧
    linked b.risk b.m 43 ∧ current b.risk ∧ field b.risk.raw 75 4 = mid b

abbrev source (rt : Runtime) (b : Bundle) :=
  (rt.env.derive (StartRule.marginSeeds b.ma.raw) = some b.ma.raw.account.key ∧
    linked b.ma b.d 10 ∧ current b.ma ∧ byte b.ma.raw 78 = 0 ∧ byte b.ma.raw 82 = 0 ∧
    Wire.read b.ma.raw.data 80 2 = 0) ∧
  (pda rt b.ip [Creation.seed "iso",address b.ma,mid b,field b.ip.raw 42 2] ∧
    linked b.ip b.ma 10 ∧ current b.ip ∧ byte b.ip.raw 44 = 0 ∧ field b.ip.raw 53 4 = mid b)

abbrev index (rt : Runtime) (b : Bundle) :=
  (pda rt b.l [Creation.seed "risk_layout",mid b] ∧ linked b.l b.d 10 ∧
    current b.l ∧ field b.l.raw 42 4 = mid b) ∧
  (pda rt b.r [Creation.seed "exec",address b.ip] ∧ linked b.r b.d 42 ∧ linked b.r b.ip 10 ∧
    current b.r ∧ byte b.r.raw 74 = 0 ∧ field b.r.raw 75 4 = mid b)

abbrev parents (rt : Runtime) (b : Bundle) :=
  listing rt b ∧ snapshot rt b ∧ source rt b ∧ index rt b


abbrev eligible (rt : Runtime) (slot : UInt64) (st risk ip l r : Raw) (rest : List Row) :=
  TradeDecision.outcome st risk slot.toNat rt.now = none ∧ Portfolio.validLeg (Venue.Release.leg ip) = true ∧
  TickMemberFunds.test (word ip 45) (word ip 149) = true ∧ AdlPermitExposure.aligned r l ∧
  DefaultPendingWitnessed.prior rt ip l r rest = true ∧ equity ip risk < 0

abbrev proposed (rt : Runtime) (msg : Bytes) (b : Bundle) (k : UInt8) :=
  rt.find (seeds b msg) = some (b.dst.raw.account.key,k) ∧ vacant b.dst ∧
    price rt b.dst 198 ≤ b.g.funds.toNat

def advance (risk : Raw) (i : Nat) :=
  (word risk i).toNat + if byte risk 213 = 0 then 1 else 0

abbrev preview (msg : Bytes) (risk : Raw) :=
  (word risk 222).toNat + 1 < 2^64 ∧ (word risk 214).toNat + 1 < 2^64 ∧
  byte risk 213 ≤ 1 ∧ advance risk 222 = Wire.read msg 8 8 ∧ (word risk 230).toNat + 1 < 2^64

abbrev approved (rt : Runtime) (slot : UInt64) (msg : Bytes) (b : Bundle) (rest : List Row) :=
  parents rt b ∧ byte b.risk.raw 242 = 0 ∧
  ((rows b rest).map (·.raw.account.key)).Nodup ∧
  eligible rt slot b.st.raw b.risk.raw b.ip.raw b.l.raw b.r.raw rest ∧
  preview msg b.risk.raw

def incident (risk : Raw) :=
  encode 8 (advance risk 222) ++ encode 8 (advance risk 214)

def amount (b : Bundle) := encode 16 (-equity b.ip.raw b.risk.raw).toNat

def mark (risk : Raw) := encode 16 (RiskWire.signed risk.data 135 16 * Portfolio.quantum).toNat

def evidence (slot : UInt64) (b : Bundle) (k : UInt8) : Bytes :=
  encode 8 0x1a9593cbca88e89e ++ [7,k] ++ address b.d ++ mid b ++ incident b.risk.raw ++
    address b.ip ++ field b.ip.raw 129 8 ++ field b.r.raw 108 8 ++ field b.risk.raw 111 8 ++
    field b.risk.raw 197 8 ++ encode 8 slot.toNat ++ mark b.risk.raw ++
    field b.risk.raw 181 16 ++ field b.ip.raw 57 8 ++ field b.ip.raw 45 8 ++ amount b

def sequence (risk : Raw) := encode 8 ((word risk 230).toNat + 1)

def event (b : Bundle) : Bytes :=
  encode 8 0x2bf900fc66c607c2 ++ [7] ++ address b.d ++ mid b ++ address b.dst ++
    address b.ip ++ incident b.risk.raw ++ sequence b.risk.raw ++ amount b

def updated (risk : Raw) :=
  risk.data.take 213 ++ [1] ++ encode 8 (advance risk 214) ++ encode 8 (advance risk 222) ++
    sequence risk ++ field risk 238 4 ++ [1] ++ risk.data.drop 243

def recorded (risk : Row) : Row := {risk with raw := {risk.raw with data := updated risk.raw}}

def output (rt : Runtime) (slot : UInt64) (b : Bundle) (k : UInt8) : Bundle :=
  {b with
    g := {b.g with funds := UInt64.ofNat (b.g.funds.toNat - price rt b.dst 198)}
    risk := recorded b.risk
    dst := created rt b.dst rt.env.program 198 (evidence slot b k)}

set_option synthInstance.maxSize 2048 in
def attempt (rt : Runtime) (slot : UInt64) (msg : Bytes) (input : List Row) :
    Option (List Row × Bytes) := do
  let g::d::m::st::risk::ma::ip::l::r::dst::sys::rest := input | none
  let b : Bundle := ⟨g,d,m,st,risk,ma,ip,l,r,dst,sys⟩
  guard (selected msg ∧ distinct b ∧ header rt b)
  let (_,k) ← rt.find (seeds b msg)
  guard (proposed rt msg b k)
  guard (approved rt slot msg b rest)
  return (rows (output rt slot b k) rest,event b)

def settle (rt : Runtime) (input out : List Row) : Option (List Row) := do
  let payer::_ := input | none
  let after::_ := out | none
  guard (after.funds = payer.funds ∨ after.funds = 0 ∨ 128 * rt.rate ≤ after.funds.toNat)
  return out

end Program.DefaultPendingRule

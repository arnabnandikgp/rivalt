import AdlPermitExposure

namespace Program.AdlPermitRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open MarketReservesRule (typed vacant created price)
open AdlPermitExposure (eligible equity)

structure Bundle where
  g : Row
  d : Row
  m : Row
  st : Row
  role : Row
  risk : Row
  e : Row
  ma : Row
  ip : Row
  l : Row
  r : Row
  dst : Row
  sys : Row

def rows (b : Bundle) (rest : List Row) :=
  b.g::b.d::b.m::b.st::b.role::b.risk::b.e::b.ma::b.ip::b.l::b.r::b.dst::b.sys::rest

def selector : Bytes := [147,189,159,96,102,137,13,31]
abbrev selected (msg : Bytes) := 16 ≤ msg.length ∧ msg.take 8 = selector

abbrev distinct (b : Bundle) := ((rows b []).map (·.raw.account.key)).Nodup

abbrev publicRows (rt : Runtime) (b : Bundle) :=
  b.g.raw.signer = true ∧ b.g.raw.account.writable = true ∧
  typed rt b.d 82 [167,191,231,63,146,41,115,27] ∧
  typed rt b.m 83 [219,190,213,55,0,227,198,154] ∧
  typed rt b.st 51 (encode 8 0xc2a4605fd77b7d00) ∧
  typed rt b.role 88 (encode 8 0x9afdf9e918c5db2e) ∧
  typed rt b.risk 243 (encode 8 0x0daa795200b17e82) ∧ byte b.risk.raw 242 ≤ 1

abbrev privateRows (rt : Runtime) (b : Bundle) :=
  typed rt b.e 198 (encode 8 0x1a9593cbca88e89e) ∧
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
  [Creation.seed "adl_auth",address b.e,address b.role,(msg.drop 8).take 8]

abbrev pda (rt : Runtime) (r : Row) (ls : List Bytes) :=
  rt.env.derive (ls ++ [[byte r.raw 9]]) = some r.raw.account.key

abbrev linked (a b : Row) (off : Nat) := key a.raw off = b.raw.account.key
abbrev current (r : Row) := byte r.raw 8 = 7

abbrev listing (rt : Runtime) (b : Bundle) :=
  (pda rt b.d [Creation.seed "domain",did b] ∧ current b.d) ∧
  (pda rt b.m [Creation.seed "market",mid b] ∧ linked b.m b.d 10 ∧ current b.m) ∧
  (pda rt b.st [Creation.seed "mstate",mid b] ∧ linked b.st b.m 10 ∧ current b.st ∧
    (byte b.st.raw 50 = 2 ∨ byte b.st.raw 50 = 3))

abbrev guardian (rt : Runtime) (b : Bundle) :=
  pda rt b.role [Creation.seed "role",did b,mid b,[2],address b.g] ∧
  linked b.role b.d 10 ∧ linked b.role b.g 42 ∧ current b.role ∧
  byte b.role.raw 78 = 2 ∧ field b.role.raw 74 4 = mid b ∧ byte b.role.raw 87 = 1

abbrev detected (rt : Runtime) (b : Bundle) :=
  (pda rt b.risk [Creation.seed "risk_snap",did b,mid b] ∧ linked b.risk b.d 11 ∧
    linked b.risk b.m 43 ∧ current b.risk ∧ field b.risk.raw 75 4 = mid b ∧ byte b.risk.raw 213 = 1) ∧
  (pda rt b.e [Creation.seed "default_case",address b.d,mid b,field b.risk.raw 222 8] ∧
    linked b.e b.d 10 ∧ current b.e ∧ field b.e.raw 42 4 = mid b ∧
    word b.e.raw 46 = word b.risk.raw 222 ∧ word b.e.raw 54 = word b.risk.raw 214)

abbrev source (rt : Runtime) (b : Bundle) :=
  (rt.env.derive (StartRule.marginSeeds b.ma.raw) = some b.ma.raw.account.key ∧
    linked b.ma b.d 10 ∧ current b.ma ∧ byte b.ma.raw 78 = 0 ∧ byte b.ma.raw 82 = 0 ∧
    Wire.read b.ma.raw.data 80 2 = 0) ∧
  (pda rt b.ip [Creation.seed "iso",address b.ma,mid b,field b.ip.raw 42 2] ∧
    linked b.ip b.ma 10 ∧ current b.ip ∧ byte b.ip.raw 44 = 0 ∧ field b.ip.raw 53 4 = mid b) ∧
  linked b.e b.ip 62

abbrev index (rt : Runtime) (b : Bundle) :=
  (pda rt b.l [Creation.seed "risk_layout",mid b] ∧ linked b.l b.d 10 ∧
    current b.l ∧ field b.l.raw 42 4 = mid b) ∧
  (pda rt b.r [Creation.seed "exec",address b.ip] ∧ linked b.r b.d 42 ∧ linked b.r b.ip 10 ∧
    current b.r ∧ byte b.r.raw 74 = 0 ∧ field b.r.raw 75 4 = mid b)

abbrev parents (rt : Runtime) (b : Bundle) :=
  listing rt b ∧ guardian rt b ∧ detected rt b ∧ source rt b ∧ index rt b

def named (msg : Bytes) : Bool := msg[88]? == some 1

abbrev form (msg : Bytes) :=
  89 ≤ msg.length ∧ (msg[88]? = some 0 ∨ (msg[88]? = some 1 ∧ 121 ≤ msg.length))

abbrev scope (rt : Runtime) (msg : Bytes) (b : Bundle) :=
  Wire.read msg 16 32 ≠ 0 ∧ Wire.read msg 56 32 ≠ 0 ∧
  rt.now < RiskWire.signed msg 48 8 ∧ RiskWire.signed msg 48 8 ≤ RiskWire.signed b.role.raw.data 79 8 ∧
  word b.e.raw 166 ≠ 0 ∧ 0 < RiskWire.signed b.e.raw.data 182 16 ∧
  word b.ip.raw 129 = word b.e.raw 94 ∧ word b.ip.raw 57 ≠ 0

abbrev proposed (rt : Runtime) (msg : Bytes) (b : Bundle) (k : UInt8) :=
  rt.find (seeds b msg) = some (b.dst.raw.account.key,k) ∧ vacant b.dst ∧
    price rt b.dst 208 ≤ b.g.funds.toNat

abbrev approved (rt : Runtime) (slot : UInt64) (msg : Bytes) (b : Bundle) (rest : List Row) :=
  parents rt b ∧ form msg ∧ scope rt msg b ∧
  ((rows b rest).map (·.raw.account.key)).Nodup ∧
  eligible rt slot b.st.raw b.risk.raw b.ip.raw b.l.raw b.r.raw rest

def optionBytes (msg : Bytes) :=
  if named msg then (msg.drop 88).take 33 else [0]

def permit (msg : Bytes) (b : Bundle) (k : UInt8) : Bytes :=
  encode 8 0x234f8202b80cb908 ++ [7,k] ++ address b.d ++ mid b ++ address b.e ++
  address b.role ++ optionBytes msg ++ (msg.drop 16).take 32 ++ (msg.drop 8).take 8 ++
  (msg.drop 48).take 8 ++ field b.ip.raw 129 8 ++ field b.risk.raw 214 8 ++ [0] ++
  (if named msg then [] else Creation.zeros 32)

def event (msg : Bytes) (b : Bundle) : Bytes :=
  encode 8 0x1a167af73e64a262 ++ [7] ++ address b.d ++ mid b ++ field b.e.raw 46 8 ++
    address b.e ++ address b.dst ++ address b.g ++ (msg.drop 16).take 72 ++ optionBytes msg ++
    encode 16 (-equity b.ip.raw b.risk.raw).toNat

def output (rt : Runtime) (msg : Bytes) (b : Bundle) (k : UInt8) : Bundle :=
  {b with
    g := {b.g with funds := UInt64.ofNat (b.g.funds.toNat - price rt b.dst 208)}
    dst := created rt b.dst rt.env.program 208 (permit msg b k)}

set_option synthInstance.maxSize 2048 in
def attempt (rt : Runtime) (slot : UInt64) (msg : Bytes) (input : List Row) :
    Option (List Row × Bytes) := do
  let g::d::m::st::role::risk::e::ma::ip::l::r::dst::sys::rest := input | none
  let b : Bundle := ⟨g,d,m,st,role,risk,e,ma,ip,l,r,dst,sys⟩
  guard (selected msg ∧ distinct b ∧ header rt b)
  let (_,k) ← rt.find (seeds b msg)
  guard (proposed rt msg b k)
  guard (approved rt slot msg b rest)
  return (rows (output rt msg b k) rest,event msg b)

def settle (rt : Runtime) (input out : List Row) : Option (List Row) := do
  let payer::_ := input | none
  let after::_ := out | none
  guard (after.funds = payer.funds ∨ after.funds = 0 ∨ 128 * rt.rate ≤ after.funds.toNat)
  return out

end Program.AdlPermitRule

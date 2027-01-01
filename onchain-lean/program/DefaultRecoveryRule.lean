import DefaultPendingRule

namespace Program.DefaultRecoveryRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open MarketReservesRule (typed)
open AdlPermitRule (address mid)
open AdlPermitExposure (equity)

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

def rows (b : Bundle) (rest : List Row) :=
  b.g::b.d::b.m::b.st::b.role::b.risk::b.e::b.ma::b.ip::b.l::b.r::rest

def selector : Bytes := [1,114,252,88,108,237,245,80]
abbrev selected (msg : Bytes) := 8 ≤ msg.length ∧ msg.take 8 = selector

abbrev distinct (b : Bundle) := ((rows b []).map (·.raw.account.key)).Nodup

abbrev publicRows (rt : Runtime) (b : Bundle) :=
  b.g.raw.signer = true ∧
  typed rt b.d 82 [167,191,231,63,146,41,115,27] ∧
  typed rt b.m 83 [219,190,213,55,0,227,198,154] ∧
  typed rt b.st 51 (encode 8 0xc2a4605fd77b7d00) ∧
  typed rt b.role 88 (encode 8 0x9afdf9e918c5db2e) ∧
  typed rt b.risk 243 (encode 8 0x0daa795200b17e82) ∧ byte b.risk.raw 242 ≤ 1 ∧
  b.risk.raw.account.writable = true

/-- Reuse the common static reads. Neither final placeholder is
consulted in this instruction, which creates no account. -/
def common (b : Bundle) : AdlPermitRule.Bundle :=
  ⟨b.g,b.d,b.m,b.st,b.role,b.risk,b.e,b.ma,b.ip,b.l,b.r,b.g,b.g⟩

abbrev header (rt : Runtime) (b : Bundle) :=
  publicRows rt b ∧ AdlPermitRule.privateRows rt (common b)

abbrev authorized (rt : Runtime) (b : Bundle) :=
  rt.now < RiskWire.signed b.role.raw.data 79 8 ∧
    word b.ip.raw 129 = word b.e.raw 94 ∧ 0 < RiskWire.signed b.e.raw.data 182 16

abbrev room (risk : Raw) :=
  (word risk 214).toNat+1 < 2^64 ∧ (word risk 230).toNat+1 < 2^64

abbrev approved (rt : Runtime) (slot : UInt64) (b : Bundle) (rest : List Row) :=
  AdlPermitRule.parents rt (common b) ∧ authorized rt b ∧
  ((rows b rest).map (·.raw.account.key)).Nodup ∧
  DefaultPendingRule.eligible rt slot b.st.raw b.risk.raw b.ip.raw b.l.raw b.r.raw rest ∧
  room b.risk.raw

def amount (b : Bundle) := encode 16 (-equity b.ip.raw b.risk.raw).toNat
def revision (risk : Raw) := encode 8 ((word risk 214).toNat+1)
def sequence (risk : Raw) := encode 8 ((word risk 230).toNat+1)

def updated (risk : Raw) :=
  risk.data.take 213 ++ [2] ++ revision risk ++ field risk 222 8 ++ sequence risk ++ risk.data.drop 238

def event (b : Bundle) : Bytes :=
  encode 8 0xe3067d552a257027 ++ [7] ++ address b.d ++ mid (common b) ++ field b.risk.raw 222 8 ++
    address b.e ++ address b.ip ++ address b.g ++ amount b ++ sequence b.risk.raw ++ revision b.risk.raw

def output (b : Bundle) :=
  {b with risk := {b.risk with raw := {b.risk.raw with data := updated b.risk.raw}}}

set_option synthInstance.maxSize 2048 in
def attempt (rt : Runtime) (slot : UInt64) (msg : Bytes) (input : List Row) :
    Option (List Row × Bytes) := do
  let g::d::m::st::role::risk::e::ma::ip::l::r::rest := input | none
  let b : Bundle := ⟨g,d,m,st,role,risk,e,ma,ip,l,r⟩
  guard (selected msg ∧ distinct b ∧ header rt b ∧ approved rt slot b rest)
  return (rows (output b) rest,event b)

end Program.DefaultRecoveryRule

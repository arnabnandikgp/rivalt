import MarketReservesRule
import Venue.CashEntry

namespace Program.TopUpInsuranceRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
structure Bundle where
  g : Row
  domain : Row
  market : Row
  ins : Row
  mint : Row
  auth : Row
  vault : Row
  source : Row
  token : Row

def rows (b : Bundle) :=
  [b.g,b.domain,b.market,b.ins,b.mint,b.auth,b.vault,b.source,b.token]

def selector : Bytes := [165,190,109,199,163,71,49,110]
abbrev selected (msg : Bytes) := 16 ≤ msg.length ∧ msg.take 8 = selector
def amount (msg : Bytes) : UInt64 := UInt64.ofNat (Wire.read msg 8 8)
def mid (b : Bundle) := field b.market.raw 42 4

/-- The unchecked authority may refer back to a read-only parent.
It must still match the actual authority derivation. -/
def fixed (b : Bundle) := [b.g,b.domain,b.market,b.ins,b.mint,b.vault,b.source,b.token]
abbrev distinct (b : Bundle) :=
  ((fixed b).map (·.raw.account.key)).Nodup ∧
    b.auth.raw.account.key ∉ [b.g.raw.account.key,b.ins.raw.account.key,
      b.vault.raw.account.key,b.source.raw.account.key,b.token.raw.account.key]

abbrev typed (rt : StartRule.Runtime) (b : Bundle) :=
  MarketReservesRule.typed rt b.domain 82 [167,191,231,63,146,41,115,27] ∧
  MarketReservesRule.typed rt b.market 83 [219,190,213,55,0,227,198,154] ∧
  MarketReservesRule.typed rt b.ins 92 [136,154,147,167,3,11,151,225] ∧
  b.ins.raw.account.writable = true

abbrev asset (r : Row) :=
  r.raw.account.writable = true ∧ r.raw.account.program = CreateDomainToken.classic ∧
  r.raw.data.length = 165 ∧ byte r.raw 108 ≠ 0

abbrev assets (b : Bundle) :=
  b.token.raw.account.key = CreateDomainToken.classic ∧ b.token.raw.executable = true ∧
  b.mint.raw.account.program = CreateDomainToken.classic ∧ b.mint.raw.data.length = 82 ∧
  asset b.vault ∧ asset b.source

abbrev header (rt : StartRule.Runtime) (b : Bundle) :=
  b.g.raw.signer = true ∧ typed rt b ∧ assets b

abbrev parents (rt : StartRule.Runtime) (b : Bundle) :=
  rt.env.derive [Creation.seed "domain",field b.domain.raw 10 2,[byte b.domain.raw 9]] =
    some b.domain.raw.account.key ∧ byte b.domain.raw 8 = 7 ∧
  rt.env.derive [Creation.seed "market",mid b,[byte b.market.raw 9]] = some b.market.raw.account.key ∧
  key b.market.raw 10 = b.domain.raw.account.key ∧ byte b.market.raw 8 = 7 ∧
  key b.domain.raw 12 = b.mint.raw.account.key

abbrev reserve (rt : StartRule.Runtime) (b : Bundle) :=
  rt.env.derive [Creation.seed "ins",mid b,[byte b.ins.raw 9]] = some b.ins.raw.account.key ∧
  key b.ins.raw 10 = b.market.raw.account.key ∧ byte b.ins.raw 8 = 7 ∧
  rt.env.derive [Creation.seed "ins_auth",mid b,[byte b.ins.raw 75]] = some b.auth.raw.account.key ∧
  rt.env.derive [Creation.seed "ins_vault",mid b,asBytes b.mint.raw.account.key,[byte b.ins.raw 74]] =
    some b.vault.raw.account.key ∧ key b.ins.raw 42 = b.vault.raw.account.key

abbrev accounts (b : Bundle) :=
  key b.vault.raw 0 = b.mint.raw.account.key ∧ key b.vault.raw 32 = b.auth.raw.account.key ∧
  key b.source.raw 0 = b.mint.raw.account.key ∧ key b.source.raw 32 = b.g.raw.account.key

def wallet (b : Bundle) := word b.source.raw 64
def physical (b : Bundle) := word b.vault.raw 64
def funded (b : Bundle) := word b.ins.raw 76
def sequence (b : Bundle) := word b.ins.raw 84

abbrev limits (b : Bundle) (n : UInt64) :=
  0 < n.toNat ∧ (funded b).toNat ≤ (physical b).toNat ∧
  (funded b).toNat+n.toNat ≤ 1000000000000000 ∧ (physical b).toNat+n.toNat < 2^64

/-- Ordinary classic Token accounts at the external bank boundary.
A frozen account, insufficient source or wrong decimals fails inside Token. -/
abbrev pays (b : Bundle) (n : UInt64) :=
  byte b.vault.raw 108 = 1 ∧ byte b.source.raw 108 = 1 ∧
  n.toNat ≤ (wallet b).toNat ∧ byte b.mint.raw 44 = 6

abbrev advances (b : Bundle) := (sequence b).toNat + 1 < 2^64

def request (b : Bundle) (n : UInt64) : CashEntry.Call :=
  ⟨b.token.raw.account.key,b.source.raw.account.key,b.mint.raw.account.key,
    b.vault.raw.account.key,b.g.raw.account.key,none,n,6⟩

def insurance (b : Bundle) (n : UInt64) :=
  write64 (write64 b.ins.raw.data 76 (funded b+n)) 84 (sequence b+1)

def result (b : Bundle) (n : UInt64) : Bundle :=
  { b with
    ins := {b.ins with raw := {b.ins.raw with data := insurance b n}}
    vault := {b.vault with raw := {b.vault.raw with data := write64 b.vault.raw.data 64 (physical b+n)}}
    source := {b.source with raw := {b.source.raw with data := write64 b.source.raw.data 64 (wallet b-n)}} }

def event (slot : UInt64) (b : Bundle) (n : UInt64) : Bytes :=
  encode 8 0xce21388a5017489e ++ [7] ++ encode 8 slot.toNat ++ mid b ++
    asBytes b.g.raw.account.key ++ asBytes b.vault.raw.account.key ++ encode 8 n.toNat ++
    encode 8 (funded b+n).toNat ++ encode 8 (sequence b+1).toNat

abbrev proposed (rt : StartRule.Runtime) (msg : Bytes) (b : Bundle) :=
  selected msg ∧ distinct b ∧ header rt b ∧ parents rt b ∧ reserve rt b ∧ accounts b ∧
  limits b (amount msg)

abbrev approved (rt : StartRule.Runtime) (msg : Bytes) (b : Bundle) :=
  proposed rt msg b ∧ pays b (amount msg) ∧ advances b

def called (rt : StartRule.Runtime) (msg : Bytes) (input : List Row) : Option CashEntry.Call := do
  let [g,d,m,i,y,a,v,w,t] := input | none
  let b : Bundle := ⟨g,d,m,i,y,a,v,w,t⟩
  guard (proposed rt msg b)
  return request b (amount msg)

set_option synthInstance.maxSize 512 in
def attempt (rt : StartRule.Runtime) (slot : UInt64) (msg : Bytes) (input : List Row) :
    Option (List Row × Bytes) := do
  let [g,d,m,i,y,a,v,w,t] := input | none
  let b : Bundle := ⟨g,d,m,i,y,a,v,w,t⟩
  guard (approved rt msg b)
  return (rows (result b (amount msg)),event slot b (amount msg))

theorem attempted {rt : StartRule.Runtime} {slot : UInt64} {msg ev : Bytes} {out : List Row} {b : Bundle} :
    attempt rt slot msg (rows b) = some (out,ev) ↔
    approved rt msg b ∧ out = rows (result b (amount msg)) ∧ ev = event slot b (amount msg) := by
  cases b
  simp only [attempt,rows,Bind.bind,Option.bind_eq_some_iff,guard]
  split
  · rename_i ok
    rw [and_iff_right ok]
    simp [eq_comm]
  · rename_i no
    simp only [no,false_and,reduceCtorEq,exists_const]

end Program.TopUpInsuranceRule

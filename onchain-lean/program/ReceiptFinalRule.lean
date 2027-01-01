import ReceiptFinalHistorical

namespace Program.ReceiptFinalRule
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open Governance (field asBytes)
open AdlPermitRule (address)
open SweepFeesRule (withData)
open FlatDefaultRule (advances advance)
open ReceiptFinalHistorical (atoms amount scale cap due draw claims earmarked paid debt remaining)

structure Bundle where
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
  r : Row
  g : Row

def Bundle.list (b : Bundle) := [b.d,b.m,b.i,b.mint,b.a,b.v,b.l,b.x,b.w,b.pool,b.j,b.tok,b.r,b.g]

/-- Shared projection of clearing, vault and reserve rows. Unused
FlatDefault slots do not occur in the resource predicates. -/
def Bundle.cash (b : Bundle) : FlatDefaultRule.Bundle :=
  ⟨b.d,b.m,b.r,b.r,b.r,b.r,b.r,b.r,b.i,b.mint,b.a,b.v,b.l,b.x,b.w,b.pool,b.j,b.g,b.tok⟩

def selector : Bytes := [41,43,175,190,232,64,155,172]
abbrev selected (msg : Bytes) := msg.take 8 = selector
def distinct (b : Bundle) := (List.range 14).all fun i =>
  (List.range i).all fun j => OrderInput.name b.list j != OrderInput.name b.list i

abbrev header (rt : Runtime) (b : Bundle) :=
  TopUpInsuranceRule.typed rt b.cash.ins ∧ TopUpInsuranceRule.assets b.cash.ins ∧
  FlatDefaultRule.ledgers rt b.cash ∧ ReceiptFinalHistorical.records rt b.r b.g

abbrev linked (rt : Runtime) (b : Bundle) :=
  TopUpInsuranceRule.parents rt b.cash.ins ∧ FlatDefaultRule.reserves rt b.cash ∧
  FlatDefaultRule.settlement rt b.cash ∧ FlatDefaultRule.journal rt b.cash ∧
  ReceiptFinalHistorical.receipt rt b.r ∧ ReceiptFinalHistorical.progress rt b.r b.g ∧
  ReceiptFinalHistorical.link b.d b.m b.r b.g

abbrev available (b : Bundle) := amount b.pool 48
abbrev prior (b : Bundle) := amount b.j 132
abbrev funded (b : Bundle) := atoms b.i 76
abbrev source (b : Bundle) := atoms b.v 64
abbrev custody (b : Bundle) := atoms b.w 64
abbrev settled (b : Bundle) := atoms b.l 60
abbrev allocated (b : Bundle) := FlatDefaultRule.allocated b.cash
abbrev refund (b : Bundle) := (prior b + due b.r b.g) / scale
abbrev carry (b : Bundle) := (prior b + due b.r b.g) % scale
abbrev released (b : Bundle) :=
  claims b.r - paid b.g + (earmarked b.r - due b.r b.g)
abbrev eligible (b : Bundle) := ReceiptFinalHistorical.active b.r b.g ∧
  prior b < scale ∧ remaining b.g = 0 ∧ due b.r b.g ≤ earmarked b.r
abbrev enough (b : Bundle) :=
  allocated b ≤ cap ∧ allocated b ≤ custody b
abbrev trusted (b : Bundle) :=
  available b < 2^127 ∧ funded b + refund b ≤ cap ∧ refund b ≤ custody b
abbrev backing (b : Bundle) := enough b ∧ (0 < draw b.r → trusted b)
abbrev token (b : Bundle) := FlatDefaultRule.token b.cash ∧ source b + refund b < 2^64
abbrev fits (b : Bundle) :=
  advances b.i 84 ∧ advances b.j 196 ∧ amount b.j 164 + refund b < 2^128 ∧
    amount b.j 180 + debt b.g < 2^128
abbrev room (b : Bundle) :=
  refund b ≤ settled b ∧ available b + released b ≤ cap*scale ∧
    advances b.l 68 ∧ advances b.pool 80 ∧ advances b.g 95
abbrev canPost (b : Bundle) :=
  (0 < draw b.r → (0 < refund b → token b) ∧ fits b)
abbrev planned (rt : Runtime) (msg : Bytes) (b : Bundle) :=
  selected msg ∧ distinct b = true ∧ header rt b ∧ linked rt b ∧ eligible b ∧ backing b
abbrev admit (rt : Runtime) (msg : Bytes) (b : Bundle) := planned rt msg b ∧ canPost b ∧ room b

def journal (b : Bundle) :=
  put (put (put (put b.j.raw.data 132 (encode 16 (carry b))) 164
    (encode 16 (amount b.j 164 + refund b))) 180 (encode 16 (amount b.j 180 + debt b.g))) 196
    (advance b.j 196)

def returned (b : Bundle) : Bundle :=
  {b with
    i := withData b.i (put (put b.i.raw.data 76 (encode 8 (funded b + refund b))) 84 (advance b.i 84))
    v := if 0 < refund b then withData b.v (put b.v.raw.data 64 (encode 8 (source b + refund b))) else b.v
    w := if 0 < refund b then withData b.w (put b.w.raw.data 64 (encode 8 (custody b - refund b))) else b.w
    j := withData b.j (journal b)}

def staged (b : Bundle) := if 0 < draw b.r then returned b else b

def result (b : Bundle) : Bundle :=
  {staged b with
    l := withData b.l (put (put b.l.raw.data 60 (encode 8 (settled b - refund b))) 68 (advance b.l 68))
    pool := withData b.pool (put (put b.pool.raw.data 48 (encode 16 (available b + released b))) 80
      (advance b.pool 80))
    g := withData b.g (put (put b.g.raw.data 94 [1]) 95 (advance b.g 95))}

def event (b : Bundle) :=
  let delta := encode 16 ((2^128 - refund b * scale)%2^128)
  encode 8 0x09d005c69e196f4e ++ [7] ++ address b.d ++ field b.m.raw 42 4 ++ address b.r ++
    address b.v ++ field b.g.raw 62 32 ++ encode 16 (released b) ++ encode 8 (refund b) ++
    encode 16 (carry b) ++ advance b.g 95 ++ encode 16 0 ++ delta ++ delta

def payment (b : Bundle) : CashEntry.Call :=
  {FlatDefaultRule.repay b.cash with amount := UInt64.ofNat (refund b)}

def unpack : List Row → Option Bundle
  | [d,m,i,mint,a,v,l,x,w,pool,j,tok,r,g] => some ⟨d,m,i,mint,a,v,l,x,w,pool,j,tok,r,g⟩
  | _ => none

set_option synthInstance.maxSize 8192 in
instance (rt : Runtime) (b : Bundle) : Decidable (linked rt b) := by
  unfold linked
  infer_instance

set_option synthInstance.maxSize 8192 in
instance (rt : Runtime) (msg : Bytes) (b : Bundle) : Decidable (planned rt msg b) := by
  unfold planned
  infer_instance

def called (rt : Runtime) (msg : Bytes) (input : List Row) : List CashEntry.Call :=
  match unpack input with
  | none => []
  | some b => if planned rt msg b ∧ 0 < draw b.r ∧ 0 < refund b then [payment b] else []

def attempt (rt : Runtime) (msg : Bytes) (input : List Row) :
    Option (List Row × List Bytes) := do
  let b ← unpack input
  guard (admit rt msg b)
  return ((result b).list,[event b])

end Program.ReceiptFinalRule

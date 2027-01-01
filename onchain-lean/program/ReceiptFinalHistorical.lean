import ReceiptFinal
import FlatDefaultRule

namespace Program.ReceiptFinalHistorical
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open Governance (field asBytes)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)

abbrev cap : Nat := 10^15
abbrev scale : Nat := 10^12
abbrev maxPrice : Int := 10^21
abbrev amount (a : Row) (off : Nat) := Wire.read a.raw.data off 16
abbrev atoms (a : Row) (off : Nat) := Wire.read a.raw.data off 8
abbrev signed (a : Row) (off : Nat) := RiskWire.signed a.raw.data off 16

abbrev records (rt : Runtime) (r g : Row) :=
  typed rt r 370 (encode 8 0xce0df12a564da44a) ∧
  typed rt g 103 (encode 8 0x261d9ad26fda9fd7) ∧ byte g.raw 94 ≤ 1 ∧
  g.raw.account.writable = true

def seeds (r : Row) := [Creation.seed "receipt",field r.raw 10 32,field r.raw 46 32,
  field r.raw 89 1,field r.raw 90 8,field r.raw 98 8]

abbrev receipt (rt : Runtime) (r : Row) := pda rt r (seeds r) ∧ current r
abbrev progress (rt : Runtime) (r g : Row) :=
  pda rt g [Creation.seed "receipt_settle",address r] ∧ linked g r 10 ∧ current g
abbrev link (d m r g : Row) :=
  linked r d 10 ∧ field r.raw 42 4 = field m.raw 42 4 ∧ byte g.raw 94 = 0

abbrev width (r : Row) := (amount r 138 : Int)
abbrev page (r : Row) := RiskWire.signed r.raw.data 81 8
abbrev tick (r : Row) := page r * 64 + (byte r.raw 89).toNat
abbrev lower (r : Row) := tick r * width r
abbrev upper (r : Row) := lower r + width r
abbrev price (r : Row) := (amount r 154 : Int)
abbrev index (r : Row) := signed r 170
abbrev initial (r : Row) := Wire.read r.raw.data 186 2
abbrev maintenance (r : Row) := Wire.read r.raw.data 188 2
abbrev mark (r : Row) := price r - index r
abbrev members (r : Row) := Wire.read r.raw.data 214 4
abbrev qty (r : Row) := signed r 226
abbrev weight (r : Row) := signed r 242
abbrev cash (r : Row) := amount r 258
abbrev pool (r : Row) := amount r 282
abbrev draw (r : Row) := atoms r 298
abbrev claims (r : Row) := amount r 306
abbrev earmarked (r : Row) := amount r 322
abbrev equity (r : Row) := signed r 338
abbrev deficit (r : Row) := amount r 354
abbrev remaining (g : Row) := Wire.read g.raw.data 42 4
abbrev net (g : Row) := signed g 46
abbrev paid (g : Row) := amount g 62
abbrev debt (g : Row) := amount g 78
abbrev due (r g : Row) := draw r * scale - debt g

abbrev snapshot (r : Row) :=
  0 < price r ∧ price r ≤ maxPrice ∧ (index r).natAbs ≤ maxPrice.toNat ∧
  maintenance r < 10000 ∧ maintenance r ≤ initial r ∧ initial r ≤ 10000 ∧
  amount r 154 % 1000000 = 0
abbrev cell (r : Row) := 0 < members r ∧ atoms r 218 ≠ 0 ∧
  members r ≤ (qty r).natAbs ∧ (qty r).natAbs ≤ 100000000

abbrev endpoints (r : Row) := 0 < width r ∧ width r ≤ maxPrice ∧ (lower r).natAbs ≤ 10^30

abbrev breach (r : Row) := endpoints r ∧
  (if qty r < 0 then upper r - mark r else mark r - lower r)*10000 ≤ price r * maintenance r
abbrev interval (r : Row) :=
  if qty r < 0 then qty r * upper r < weight r ∧ weight r ≤ qty r * lower r
  else qty r * lower r ≤ weight r ∧ weight r < qty r * upper r
abbrev bottom (r : Row) := qty r * mark r - qty r * (if qty r < 0 then lower r else upper r)
abbrev top (r : Row) := qty r * mark r - qty r * (if qty r < 0 then upper r else lower r)
abbrev exactDeficit (r : Row) := 0 ≤ bottom r ∨ top r ≤ 0
abbrev bounds (r : Row) :=
  if 0 ≤ bottom r then deficit r = 0 ∧ (claims r : Int) = equity r
  else if top r ≤ 0 then claims r = 0 ∧ (deficit r : Int) = -equity r
  else (deficit r : Int) = -bottom r ∧ (claims r : Int) = min (top r) (equity r + deficit r)
abbrev reserve (r : Row) :=
  (earmarked r : Int) = (draw r : Int)*scale - (if exactDeficit r then (deficit r : Int) else 0)
abbrev amounts (r : Row) :=
  interval r ∧ equity r = qty r * mark r - weight r ∧ claims r ≤ cap*scale ∧
  deficit r ≤ cap*scale ∧ bounds r ∧ reserve r
abbrev total (r : Row) := cash r + pool r + draw r * scale
abbrev backed (r : Row) :=
  cash r ≤ cap*scale ∧ pool r ≤ cap*scale ∧ draw r = (deficit r + (scale-1))/scale ∧
  total r ≤ cap*scale ∧ claims r + earmarked r ≤ total r
abbrev resumed (r g : Row) :=
  paid g ≤ claims r ∧ debt g ≤ deficit r ∧ remaining g ≤ members r ∧
    (remaining g ≠ members r ∨ (paid g = 0 ∧ debt g = 0)) ∧ (remaining g ≠ 0 ∨ net g = 0) ∧
    equity r - (paid g : Int) + debt g = net g

abbrev committed (r : Row) := snapshot r ∧ cell r ∧ breach r ∧ amounts r ∧ backed r
abbrev active (r g : Row) := committed r ∧ resumed r g

set_option synthInstance.maxSize 8192 in
instance (r g : Row) : Decidable (active r g) := by
  unfold active
  infer_instance

end Program.ReceiptFinalHistorical

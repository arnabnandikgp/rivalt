import MakerInitRule
import MakerQuote

namespace Program.MakerQuoteRule
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerShape (region start)
open MakerInitRule (part)

def selector : Bytes := [149,42,109,247,134,146,213,123]

def identity (ix : Bytes) (b : Raw) :=
  Wire.read ix 8 1 == 1 && part ix 9 100 == part b.data 42 100

def live (e : MakerRule.Env) (ix : Bytes) (b a : Raw) :=
  let epoch := Wire.read b.data 182 8
  let slot := Wire.read a.data 66 8
  let time := RiskWire.signed a.data 74 8
  Wire.read a.data 50 8 != 0 && Wire.read ix 109 8 == epoch && Wire.read a.data 42 8 == epoch &&
    slot ≤ e.slot.toNat && e.slot.toNat ≤ slot + Wire.read b.data 191 2 &&
    time ≤ e.unix && e.unix ≤ time + 120

structure Order where
  side : Nat
  lots : Nat
  inventory : Int
  consumed : Nat
  anchor : Nat

def order (ix : Bytes) (a : Raw) : Order :=
  ⟨Wire.read ix 117 1,Wire.read ix 118 8,RiskWire.signed ix 126 8,Wire.read ix 134 8,
    Wire.read a.data 58 8⟩

def base (o : Order) := if o.side = 0 then 427 else 235

def capacity (book : Bytes) (o : Order) : Nat :=
  let count := Wire.read book (if o.side = 0 then 234 else 233) 1
  let depth := if count = 0 then 0 else (region book (base o) (count-1)).stop
  let sideRoom := if o.side = 0 then o.inventory + (Wire.read book 225 8 : Int)
    else (Wire.read book 217 8 : Int) - o.inventory
  let reduce := if o.side = 0 then o.inventory else -o.inventory
  let room := if Wire.read book 190 1 = 3 then min sideRoom reduce else sideRoom
  min (depth-o.consumed) room.toNat

def area (book : Bytes) (base quantity i : Nat) : Nat :=
  let r := region book base i
  let n := min quantity r.stop - start book base i
  n*r.offset + r.slope*n*(n-1)/2

def offsets (book : Bytes) (base quantity : Nat) :=
  ((List.range 8).map (area book base quantity)).sum

def potential (book : Bytes) (inventory : Int) : Int :=
  let d := (inventory-RiskWire.signed book 193 8).natAbs
  let step := Wire.read book 201 8
  let q := d/step
  let n := step*q*(q-1)/2 + q*(d%step)
  (Wire.read book 209 8 : Int) * n

def inventory (o : Order) (lots : Nat) :=
  if o.side = 0 then o.inventory - (lots : Int) else o.inventory + lots

def cost (book : Bytes) (o : Order) (lots : Nat) : Int :=
  let offset := (offsets book (base o) (o.consumed+lots) : Int) - offsets book (base o) o.consumed
  let skew := potential book (inventory o lots) - potential book o.inventory
  let face := (o.anchor : Int) * lots
  if o.side = 0 then face + (offset+skew) else face - (offset+skew)

def marginal (book : Bytes) (o : Order) (j : Nat) :=
  cost book o (j+1) - cost book o j

def priced (x : Int) := 1 ≤ x && x ≤ 1000000

def valid (book : Bytes) (o : Order) :=
  MakerShapeCheck.shape book 190 && Wire.read book 190 1 != 0 && o.side ≤ 1 &&
    1 ≤ o.anchor && o.anchor ≤ 1000000 && o.inventory.natAbs ≤ 100000000 &&
    o.consumed ≤ 100000000 && 0 < o.lots && o.lots ≤ capacity book o &&
    priced (marginal book o 0) && priced (marginal book o (o.lots-1))

def response (ix : Bytes) (b a : Raw) :=
  let o := order ix a
  part ix 8 134 ++ encode 8 (Wire.read a.data 50 8) ++ encode 8 (cost b.data o o.lots).toNat ++
    encode 8 (capacity b.data o - o.lots) ++ encode 8 o.anchor

def quote (e : MakerRule.Env) (ix : Bytes) (xs : List Raw) : Option Bytes := do
  let [b,a] := xs | none
  guard (ix.take 8 == selector && 142 ≤ ix.length && bound e b 619 bookTag (bookSeeds b) &&
    bound e a 82 priceTag (priceSeeds b a) && key a 10 == b.account.key &&
    identity ix b && live e ix b a && valid b.data (order ix a))
  return response ix b a

end Program.MakerQuoteRule

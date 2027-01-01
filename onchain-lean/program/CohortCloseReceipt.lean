import CohortCloseSafety

namespace Program.CohortCloseReceipt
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
open CohortCloseRule
variable {rt : Runtime} {b : Bundle} {msg : Bytes} {slot : Ptr} {rows : List Row}
open Venue.Tick (Member Cell Location)
open Rivalt.Risk (Leg claim)
open Portfolio (quantum)
open Cross (enc)
open CohortClosePlan

open CohortCloseDecision
open CohortCloseSettlement
open CohortCloseLane
variable {tail post out : List Row} {ev : List Bytes} {p : Plan} {gen : Nat}
open CohortCloseConsent
open FlatDefaultRule (allocated settled funded source custody available prior epoch period limit old)
open ReceiptFinalHistorical (active committed)
variable {k : Quote} {cell : Cell} {z : Bundle}
open CohortCloseSafety (Width Range guaranteed widths bounds)

open ReceiptFinalHistorical (cash pool draw claims earmarked deficit backed total)
variable {rb : UInt8} {r : Row}

def prefixBytes (b : Bundle) (msg : Bytes) (slot : Ptr) (cell : Cell) (rb : UInt8) :=
  let x := portfolio b
  encode 8 0xce0df12a564da44a ++ [7,rb] ++ b.key ++ (msg.drop 8).take 60 ++ address b.ip ++
  encode 16 (width b * 1000000) ++ enc 16 x.price ++ enc 16 x.index ++ field b.risk.raw 177 4 ++
  field b.risk.raw 197 8 ++ field b.risk.raw 214 8 ++ encode 8 slot.toNat ++
  encode 4 cell.count ++ encode 8 cell.generation ++ enc 16 cell.q ++ enc 16 cell.weight

def suffixBytes (b : Bundle) (cell : Cell) (k : Quote) :=
  enc 16 cell.cash ++ (enc 8 cell.whole ++ (field b.pool.raw 48 16 ++
  (encode 8 k.draw ++ (encode 16 k.claims ++ (encode 16 k.refund ++
  (enc 16 k.equity ++ encode 16 k.loss))))))

theorem length (w : Width b) (n : 84 ≤ msg.length) :
    (prefixBytes b msg slot cell rb).length = 258 := by
  have m := w.m
  have risk := w.risk
  simp only [prefixBytes,Bundle.key,Bundle.market,address,asBytes,enc,field,
    List.length_append,Wire.width,List.length_cons,List.length_nil,List.length_take,List.length_drop]
  omega

private theorem assoc (a b c d e f g h i : Bytes) :
    a ++ b ++ c ++ d ++ e ++ f ++ g ++ h ++ i =
      a ++ (b ++ (c ++ (d ++ (e ++ (f ++ (g ++ (h ++ i))))))) := by
  simp only [List.append_assoc]

theorem split :
    receiptBytes b msg slot cell rb =
    prefixBytes b msg slot cell rb ++ suffixBytes b cell (quote b msg cell) := by
  let k := quote b msg cell
  exact assoc (prefixBytes b msg slot cell rb) (enc 16 cell.cash) (enc 8 cell.whole)
    (field b.pool.raw 48 16) (encode 8 k.draw) (encode 16 k.claims) (encode 16 k.refund)
    (enc 16 k.equity) (encode 16 k.loss)

theorem drop {α : Type} {a x y : List α} {i n : Nat} (eq : a.drop i = x ++ y)
    (len : x.length = n) :
    (a.drop i).take n = x ∧ a.drop (i+n) = y :=
  ⟨by rw [eq,List.take_left' len],by rw [← List.drop_drop,eq,List.drop_left' len]⟩

structure Receipt (b : Bundle) (cell : Cell) (k : Quote) (r : Row) : Prop where
  cashAmount : cash r = cell.cash.toNat
  original : pool r = available b.cash
  covered : draw r = k.draw
  profits : claims r = k.claims
  held : earmarked r = k.refund
  insured : deficit r = k.loss

theorem read (w : Width b) (n : 84 ≤ msg.length) (fit : Range b cell k)
    (eq : r.raw.data = prefixBytes b msg slot cell rb ++ suffixBytes b cell k) :
    Receipt b cell k r := by
  have tail : r.raw.data.drop 258 = suffixBytes b cell k := by rw [eq,List.drop_left' (length w n)]
  have plen : (field b.pool.raw 48 16).length = 16 := by
    have sz := w.pool
    simp only [field,List.length_take,List.length_drop]
    omega
  unfold suffixBytes at tail
  obtain ⟨c,h⟩ := drop tail (Wire.width 16 _)
  obtain ⟨_,h⟩ := drop h (Wire.width 8 _)
  obtain ⟨a,h⟩ := drop h plen
  obtain ⟨d,h⟩ := drop h (Wire.width 8 _)
  obtain ⟨f,h⟩ := drop h (Wire.width 16 _)
  obtain ⟨g,h⟩ := drop h (Wire.width 16 _)
  obtain ⟨_,l⟩ := drop h (Wire.width 16 _)
  obtain ⟨pos,hi,claimsFit,lossFit,drawFit,limitFit,refundFit⟩ := fit
  unfold cap scale at *
  constructor
  · unfold enc at c
    rw [Int.emod_eq_of_lt pos (by omega)] at c
    exact (congrArg Wire.decode c).trans (Wire.roundTrip _ _ (by omega))
  · exact congrArg Wire.decode a
  · exact (congrArg Wire.decode d).trans (Wire.roundTrip _ _ (by omega))
  · exact (congrArg Wire.decode f).trans (Wire.roundTrip _ _ (by omega))
  · exact (congrArg Wire.decode g).trans (Wire.roundTrip _ _ (by omega))
  · have val := congrArg (List.take 16) l
    rw [List.take_of_length_le (show (encode 16 k.loss).length ≤ 16 by simp only [Wire.width,Nat.le_refl])] at val
    exact (congrArg Wire.decode val).trans (Wire.roundTrip _ _ (by omega))

theorem saved (h : Ready rt slot msg b tail p) :
    Receipt b p.cell (quote b msg p.cell) (start rt b msg slot p.cell p.rb p.gb).r :=
  read (widths h.initial.2.2.1) h.checked.2.1 (bounds h) (split (slot:=slot) (rb:=p.rb))

theorem reserved (h : Ready rt slot msg b tail p) :
    let k := quote b msg p.cell
    liquid b p.cell k + k.claims + k.refund = available b.cash + p.cell.cash.toNat + k.draw*scale ∧
    available b.cash + p.cell.cash.toNat + k.draw*scale ≤ cap*scale := by
  have valid := (guaranteed h).1.1.2.2.2.2
  obtain ⟨cash,prior,draw,claims,refund,_⟩ := saved h
  obtain ⟨_,_,_,totalFit,covered⟩ := valid
  unfold total at totalFit covered
  rw [cash,prior,draw] at totalFit covered
  rw [claims,refund] at covered
  simp only [liquid]
  omega

end Program.CohortCloseReceipt

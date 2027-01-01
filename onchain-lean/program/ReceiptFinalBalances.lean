import ReceiptFinalData
import ReceiptFinalReserve
import FlatDefaultRead

namespace Program.ReceiptFinalBalances
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptFinalWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptFinalHistorical (draw debt scale atoms amount cap)
open ReceiptFinalData (Width)
open ReceiptFinalReserve (claimsChecked)
open FlatDefaultRead (block)

structure Balances (b z : Bundle) : Prop where
  source : ReceiptFinalRule.source z = ReceiptFinalRule.source b + refund b
  custody : ReceiptFinalRule.custody z = ReceiptFinalRule.custody b - refund b
  funded : ReceiptFinalRule.funded z = ReceiptFinalRule.funded b + refund b
  settlement : settled z = settled b - refund b
  allocation : allocated z + refund b = allocated b
  pool : available z = available b + released b

theorem tokens (w : Width b) (a : eligible b) (post : canPost b) :
    source (result b) = source b + refund b ∧
    custody (result b) = custody b - refund b := by
  by_cases pos : 0 < refund b
  · have yes := Nat.lt_of_lt_of_le pos (claimsChecked a).limit
    have vault := (post yes).1 pos
    have vr := w.v
    have cr := w.w
    have funded : custody b < 2^64 := OwnerDelegate.readBound _ _ _
    have x := block b.v.raw.data 64 8 _ (by omega) vault.2
    have y := block b.w.raw.data 64 8 (custody b - refund b) (by omega)
      (Nat.lt_of_le_of_lt (Nat.sub_le ..) funded)
    simp only [result,staged,yes,ite_true,returned,pos]
    exact ⟨x.here,y.here⟩
  · have n : refund b = 0 := by omega
    by_cases yes : 0 < draw b.r <;>
      simp only [result,staged,yes,ite_true,ite_false,returned,n,Nat.add_zero,Nat.sub_zero]
    <;> simp [source,custody,atoms]

theorem credit (w : Width b) (a : eligible b) (back : backing b) (post : canPost b) :
    funded (result b) = funded b + refund b := by
  by_cases yes : 0 < draw b.r
  · have sz := w.i
    have fit := Nat.lt_of_le_of_lt (back.2 yes).2.1 (by decide : cap < 2^64)
    have x := block b.i.raw.data 76 8 _ (by omega) fit
    have y := x.next 84 8 _ sz (post yes).2.1
    rw [result,staged,ite_eq_left yes]
    exact (y.before 76 8).trans x.here
  · have unused := ((claimsChecked a).zero (by omega)).2.1
    rw [result,staged,ite_eq_right yes,unused,Nat.add_zero]

theorem remaining (w : Width b) (ok : room b) :
    settled (result b) = settled b - refund b ∧ allocated (result b) + refund b = allocated b ∧
    available (result b) = available b + released b := by
  have sz := w.l
  have fit : settled b < 2^64 := OwnerDelegate.readBound _ _ _
  have x := block b.l.raw.data 60 8 (settled b-refund b) (by omega)
    (Nat.lt_of_le_of_lt (Nat.sub_le ..) fit)
  have y := x.next 68 8 _ sz ok.2.2.1
  have locked : atoms (result b).l 44 = atoms b.l 44 := (y.before 44 8).trans (x.before 44 8)
  have posted : atoms (result b).l 52 = atoms b.l 52 := (y.before 52 8).trans (x.before 52 8)
  have settle : settled (result b) = settled b - refund b := (y.before 60 8).trans x.here
  have p := w.pool
  have r := block b.pool.raw.data 48 16 _ (by omega)
    (Nat.lt_of_le_of_lt ok.2.1 (by decide : cap*scale < 2^128))
  have z := r.next 80 8 _ p ok.2.2.2.1
  refine ⟨settle,?_,(z.before 48 16).trans r.here⟩
  change atoms (result b).l 44 + atoms (result b).l 52 + settled (result b) + refund b =
    atoms b.l 44 + atoms b.l 52 + settled b
  rw [locked,posted,settle,Nat.add_assoc,Nat.sub_add_cancel ok.1]

theorem balances (w : Width b) (a : eligible b) (back : backing b)
    (post : canPost b) (ok : room b) : Balances b (result b) :=
  ⟨(tokens w a post).1,(tokens w a post).2,credit w a back post,
    (remaining w ok).1,(remaining w ok).2.1,(remaining w ok).2.2⟩

end Program.ReceiptFinalBalances

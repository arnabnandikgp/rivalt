import ReceiptFinalBalances
import ReceiptFinalEventInput

namespace Program.ReceiptFinalRights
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
open ReceiptFinalHistorical
open ReceiptFinalData (Data Width)
open ReceiptFinalWords (Pair)
open ReceiptFinalMath (val)
open ReceiptFinalFields (Field piece)
open ReceiptFinalReserve (funds claimsChecked)
open SweepFeesEligible (load requireStep)
open LaneEndSigns (wordNat)

open ReceiptFinalBalances (Balances)
open FlatDefaultRead (block)

structure Journal (b z : Bundle) : Prop where
  epoch : atoms z.j 116 = atoms b.j 116
  gross : atoms z.j 124 = atoms b.j 124
  total : amount z.j 148 = amount b.j 148
  pending : prior z = carry b
  repayments : amount z.j 164 = amount b.j 164 + refund b
  written : amount z.j 180 = amount b.j 180 + debt b.g
  sequence : atoms z.j 196 = atoms b.j 196 + if 0 < draw b.r then 1 else 0

theorem posted (w : Width b) (a : eligible b) (post : canPost b) :
    Journal b (result b) := by
  by_cases yes : 0 < draw b.r
  · have ok := (post yes).2
    have sz := w.j
    have sub := Nat.lt_trans (claimsChecked a).subatom (by decide : scale < 2^128)
    have x := block b.j.raw.data 132 16 _ (by omega) sub
    have y := x.next 164 16 _ (by omega) ok.2.2.1
    have z := y.next 180 16 _ (by rw [x.length];omega) ok.2.2.2
    have k := z.next 196 8 _ (by rw [y.length,x.length];omega) ok.2.1
    rw [result,staged,ite_eq_left yes]
    refine ⟨(k.before 116 8).trans ((z.before 116 8).trans ((y.before 116 8).trans (x.before 116 8))),
      (k.before 124 8).trans ((z.before 124 8).trans ((y.before 124 8).trans (x.before 124 8))),
      (k.before 148 16).trans ((z.before 148 16).trans ((y.before 148 16).trans (x.after 148 16))),
      (k.before 132 16).trans ((z.before 132 16).trans ((y.before 132 16).trans x.here)),
      (k.before 164 16).trans ((z.before 164 16).trans y.here),
      (k.before 180 16).trans z.here,?_⟩
    rw [ite_eq_left yes]
    exact k.here
  · obtain ⟨d,r,c⟩ := (claimsChecked a).zero (by omega)
    rw [result,staged,ite_eq_right yes]
    exact ⟨rfl,rfl,rfl,c.symm,by rw [r,Nat.add_zero],by rw [d,Nat.add_zero],
      by rw [ite_eq_right yes,Nat.add_zero]⟩

structure Conserved (b z : Bundle) : Prop where
  money : Balances b z
  journals : Journal b z
  release : available z + prior z + refund b*scale =
    available b + (claims b.r - paid b.g) + earmarked b.r + prior b
  tokens : custody z + source z = custody b + source b
  attribution : settled z + funded z = settled b + funded b
  backing : allocated z ≤ custody z
  sourceBacking : funded b ≤ source b → funded z ≤ source z
  progress : ReceiptFinalEventInput.Progress b
  member : equity b.r = (paid b.g:Int) - debt b.g
  precise : exactDeficit b.r → debt b.g = deficit b.r
  unchanged : z.r = b.r
  terminal : ¬ ReceiptFinalHistorical.link z.d z.m z.r z.g

theorem conserved (w : Width b) (a : eligible b) (back : backing b)
    (post : canPost b) (ok : room b) : Conserved b (result b) := by
  have m := ReceiptFinalBalances.balances w a back post ok
  have j := posted w a post
  have g := ReceiptFinalEventInput.progress w ok
  have refund : refund b ≤ custody b := by
    by_cases active : 0 < draw b.r
    · exact (back.2 active).2.2
    · rw [((claimsChecked a).zero (by omega)).2.1];exact Nat.zero_le _
  refine ⟨m,j,?_,?_,?_,?_,?_,g,ReceiptFinalReserve.recognized a,
    ReceiptFinalReserve.exactDebt a,?_,?_⟩
  · rw [m.pool,j.pending]
    exact ReceiptFinalReserve.conserved a
  · rw [m.custody,m.source];omega
  · rw [m.settlement,m.funded];have := ok.1;omega
  · rw [m.custody];have := back.1.2;have := m.allocation;omega
  · rw [m.source,m.funded];omega
  · unfold result staged;split <;> rfl
  · intro again
    have same := again.2.2
    change byte (result b).g.raw 94 = 0 at same
    rw [byte,g.finalized] at same
    contradiction

end Program.ReceiptFinalRights

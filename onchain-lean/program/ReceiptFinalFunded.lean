import ReceiptFinalFields

namespace Program.ReceiptFinalFunded
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptFinalWords (Pair)
open ReceiptFinalMath
open ReceiptFinalHistorical
open ReceiptFinalFields
open SweepFeesEligible (load readByte requireStep)
open FlatDefaultEligibility (readHalf)
open CollectSequence (bind)
variable {r g : Row} {s t u : SvmState} {p z : Ptr} {x y : Pair}

abbrev requested (r : Row) := draw r = (deficit r + (scale-1))/scale
abbrev gross (r : Row) := draw r*scale

theorem rounds (c : requested r) (small : deficit r ≤ cap*scale) :
    deficit r ≤ gross r ∧ gross r ≤ cap*scale ∧ gross r < deficit r + scale := by
  unfold requested scale at c
  unfold cap scale at small
  unfold gross cap scale
  omega

theorem reserveBound (post : reserve r) : earmarked r ≤ gross r := by
  unfold reserve at post
  unfold gross scale
  unfold scale at post
  split at post <;> omega

theorem rounded {y : Nat} (v : val x = y) (small : y ≤ cap*scale) :
    x.ceiling.toNat = (y + (scale-1))/scale := by
  rw [←v]
  exact FlatDefaultScale.draw (Nat.le_trans (Nat.le_of_eq v) small)

def post (cash pool claim bond : Pair) (n : Ptr) :=
  let total := (cash.add pool).add (Pair.units n)
  total.limited = true ∧ (!total.lt (claim.add bond)) = true

abbrev afterTest (s : SvmState) (p : Ptr) := post (piece s p 258) (piece s p 282) (piece s p 306)
  (piece s p 322) (s.readU64 (p+298))

theorem gate (x y d : Pair) (n : Ptr) (a : val x = cash r) (b : val y = pool r)
    (c : val d = deficit r) (f : n.toNat = draw r) (small : deficit r ≤ cap*scale) :
    (x.limited = true ∧ y.limited = true) ∧ n = d.ceiling ↔
    cash r ≤ cap*scale ∧ pool r ≤ cap*scale ∧ requested r := by
  rw [capped,capped,a,b,←UInt64.toNat_inj,rounded c small,f,and_assoc]

theorem initial (h : Field s p r 370) (small : deficit r ≤ cap*scale) :
    ReceiptFinalInterval.reserves p s = .ok () t ↔
      (cash r ≤ cap*scale ∧ pool r ≤ cap*scale ∧ requested r) ∧ afterTest s p ∧ t = s := by
  have v258 : val (piece s p 258) = amount r 258 := h.value 258
  have v282 : val (piece s p 282) = amount r 282 := h.value 282
  have v354 : val (piece s p 354) = amount r 354 := h.value 354
  have w298 : (s.readU64 (p+298)).toNat = atoms r 298 := h.eight 298
  rw [ReceiptFinalInterval.reserves,ReceiptFinalFields.read,ReceiptFinalFields.read,load,
    ReceiptFinalFields.read,requireStep,Bool.and_eq_true,Bool.and_eq_true,beq_iff_eq,
    gate _ _ _ _ v258 v282 v354 w298 small]
  apply and_congr_right
  intro _
  rw [ReceiptFinalFields.read,ReceiptFinalFields.read,require_ok_iff,Bool.and_eq_true]
  rfl

theorem combine (x y c b : Pair) (n : Ptr)
    (first : val x ≤ cap*scale) (second : val y ≤ cap*scale)
    (third : n.toNat*scale ≤ cap*scale) (cc : val c ≤ cap*scale)
    (bb : val b ≤ cap*scale) :
    post x y c b n ↔
    (val x + val y + n.toNat*scale ≤ cap*scale ∧ val c + val b ≤ val x + val y + n.toNat*scale) := by
  unfold cap scale at first second third cc bb
  have pool := addNat (x:=x) (y:=y) (by omega)
  have valid : val (x.add y) + val (Pair.units n) < 2^128 := by rw [pool,units];omega
  simp only [post]
  rw [capped,notLess,addNat valid,addNat (x:=c) (y:=b) (by omega),pool,units]

theorem checked (h : Field s p r 370) (ok : amounts r) :
    ReceiptFinalInterval.reserves p s = .ok () t ↔ backed r ∧ t = s := by
  obtain ⟨_,_,c,d,_,e⟩ := ok
  have v306 : val (piece s p 306) = amount r 306 := h.value 306
  have v322 : val (piece s p 322) = amount r 322 := h.value 322
  have v258 : val (piece s p 258) = amount r 258 := h.value 258
  have v282 : val (piece s p 282) = amount r 282 := h.value 282
  have w298 : (s.readU64 (p+298)).toNat = atoms r 298 := h.eight 298
  have plan (a : cash r ≤ cap*scale ∧ pool r ≤ cap*scale ∧ requested r) :
      afterTest s p ↔ total r ≤ cap*scale ∧ claims r + earmarked r ≤ total r := by
    have gr := (rounds a.2.2 d).2.1
    have er := reserveBound e
    rw [afterTest,combine _ _ _ _ _ (by rw [v258];exact a.1) (by rw [v282];exact a.2.1)
      (by rw [w298];exact gr) (by rw [v306];exact c) (by rw [v322];exact Nat.le_trans er gr)]
    rw [v258,v282,v306,v322,w298]
  rw [initial h d]
  constructor
  · rintro ⟨a,b,rfl⟩
    exact ⟨⟨a.1,a.2.1,a.2.2,(plan a).mp b⟩,rfl⟩
  · rintro ⟨⟨i,j,k,b⟩,rfl⟩
    exact ⟨⟨i,j,k⟩,(plan ⟨i,j,k⟩).mpr b,rfl⟩

end Program.ReceiptFinalFunded

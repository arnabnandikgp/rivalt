import PlacementDraftTrade

namespace Program.PlacementDraftFund
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Frame Layout)
open PlacementClaim (Fields)
open PlacementDraftSize (checkpoint)
open PlacementDraftTrade (input)
open Portfolio (Row pending)
open WideMemory (value Fits Stored)
open WideDivide (pack)
open CollectSequence (bind)
variable {s t : SvmState} {p slot a q : Ptr} {x : Row}

structure Result (s t : SvmState) (p : Ptr) (x : Row) (next : Int) : Prop where
  frame : Frame s t p
  new : value t (p+32) = pack (next * x.index)
  fund : value t (p+64) = pack (pending x)
  cost : value t (p+16) = value s (p+16)
  gain : value t (p+48) = value s (p+48)

theorem run (h : Space p) (layout : Layout p slot a) (f : Fields s slot a x)
    (old : q.toBitVec.toInt = x.leg.q) (next : Ptr) :
    ∃ t, PlacementDraft.funding p slot a q next s = .ok () t ∧
      Result s t p x next.toBitVec.toInt := by
  obtain ⟨u,op,w⟩ := checkpoint (h.fit 2) f.index q
  rw [old] at w
  have fr := h.step 2 w
  have pair := (input (fr.fields layout f)).2.2
  obtain ⟨v,op2,add⟩ := WideOperation.add u (h.fit 4) (slot+60) (slot+28)
  rw [pair.1,pair.2,FundSigned.sum] at add
  have index := (add.other (h.fit 2) (h.sep 4 2)).trans w.eq
  obtain ⟨y,op3,sub⟩ := WideOperation.sub v (h.fit 4) (p+64) (p+32)
  erw [add.eq,index,CollectAmounts.difference] at sub
  have change := add.append sub
  have used := fr.thenDo (h.step 4 change)
  obtain ⟨out,op4,stored⟩ := checkpoint (h.fit 2) (used.fields layout f).index next
  have keep (j : Nat) (bound : j < 6) (a : j ≠ 2) (b : j ≠ 4) :=
    (stored.other (h.fit j bound) (h.sep 2 j (by decide) bound (Ne.symm a))).trans
      ((change.other (h.fit j bound) (h.sep 4 j (by decide) bound (Ne.symm b))).trans
        (w.other (h.fit j bound) (h.sep 2 j (by decide) bound (Ne.symm a))))
  erw [PlacementDraft.funding,bind op,bind op2,bind op3]
  exact ⟨out,op4,used.thenDo (h.step 2 stored),stored.eq,
    (stored.other (h.fit 4) (h.sep 2 4)).trans sub.eq,
    keep 1 (by decide) (by decide) (by decide),keep 3 (by decide) (by decide) (by decide)⟩

end Program.PlacementDraftFund

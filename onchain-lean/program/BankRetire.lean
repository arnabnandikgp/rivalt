import BankReadback
import Venue.OwnerFrame

namespace Program.BankRetire
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

/-! Retirement is independent of time. The only two writable fields
are the closed flag and revision. Read both from the resulting bank. -/
open OwnerRetire
variable (h : Invocation s p a d 8 r)
    (tag : message s p [a,d] 8 = closeTag)
include h tag

theorem linked :
    OwnerPair.Linked s p [a,d] r (first s p a d) (second s p a d) 8 closeTag :=
  tag ▸ (inputs h).1

theorem decision :
    GovernProof.Success (Owner.entry p s) ↔
    ∃ res, OwnerContract.Retired r (first s p a d) (second s p a d) res := by
  let clock : RiskWire.Clock := ⟨0,0⟩
  rw [(OwnerPairSpec.retirement (linked h tag) clock).1]
  exact exists_congr (fun z => (OwnerContract.dispatch_iff ..).symm.trans
    (OwnerContract.retire_iff _ _ _ _ z))

theorem committed (clock : RiskWire.Clock) (op : Owner.entry p s = .ok () t) :
    let owner := first s p a d
    let margin := second s p a d
    a.isSigner ≠ 0 ∧ d.isWritable ≠ 0 ∧
    ∃ out, OwnerContract.Retired r owner margin ([owner,out],[]) ∧
      Venue.Owner.closeMargin margin = some out ∧
      OwnerOutput.Effects s t (OwnerEntry.parent p [a,d]) out ∧
      OwnerBook.Preserved [owner,margin] [owner,out] ∧ OwnerEvents.traceOf t = OwnerEvents.traceOf s := by
  have link := linked h tag
  obtain ⟨out,rule,effect,book⟩ := (OwnerPairSpec.retirement link clock).2 t op
  have retired := (OwnerContract.retire_iff ..).mp ((OwnerContract.dispatch_iff ..).mpr rule)
  obtain ⟨active,kind,clear,cash,children,k,inc,eq⟩ := retired
  have full := OwnerRetire.agrees link (OwnerPairSpec.initialized link op) clock
  rw [op] at full
  exact ⟨BankPair.flags.mp active.1,BankPair.writable.mp active.2.1,out,
    ⟨active,kind,clear,cash,children,k,inc,eq⟩,
    Venue.Owner.retireMargin.mpr ⟨kind,(OwnerContract.clear_iff _).mpr clear,cash,children,k,inc,
    (List.cons.inj (List.cons.inj (Prod.mk.inj eq).1).2).1⟩,effect,book,full.1⟩

theorem closed (op : Owner.entry p s = .ok () t) :
    let original := second s p a d
    let out := second t p a d
    BankPreserve.Preserved s t p a d 8 ∧
    OwnerContract.Retired r (first s p a d) original ([first t p a d,out],[]) ∧
    byte out 82 = 1 ∧ (word out 101).toNat = (word original 101).toNat+1 ∧
    word out 83 = 0 ∧ (∀ rt owner, Venue.Owner.margin rt owner out = false) ∧
    (∀ j n, (j+n ≤ 82 ∨ 83 ≤ j) → (j+n ≤ 101 ∨ 109 ≤ j) →
      read out.data j n = read original.data j n) ∧
    OwnerBook.Preserved [first s p a d,original] [first t p a d,out] ∧
    OwnerEvents.traceOf t = OwnerEvents.traceOf s := by
  obtain ⟨_,_,out,retired,ok,eff,book,trace⟩ := committed h tag ⟨0,0⟩ op
  have size := (linked h tag).size
  obtain ⟨flag,_,sz,rev,cash,dead,frame⟩ := OwnerFrame.closedMargin size ok
  obtain ⟨_,_,_,_,_,_,eq⟩ := Venue.Owner.retireMargin.mp ok
  have margin := BankReadback.secondData (sz.trans size.symm) ⟨_,eq⟩ eff
  have post := BankPreserve.pair h eff
  dsimp only
  rw [post.owner,margin]
  exact ⟨post,retired,flag,rev,cash,dead,frame,book,trace⟩

end Program.BankRetire

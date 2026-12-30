import MakerInitWrite

namespace Program.MakerInitFinish
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerRule
open MakerInitRule GovernInput
variable {s t u w : SvmState} {owner book price ix buf : Ptr} {rt : MakerInitRule.Runtime}
    {who b a : Raw} {msg : Bytes} {bb pb : UInt8}

open MakerInitWrite (Input Result)
open MakerClock (stamp)
open MakerDynamic (name data)
open MakerInitClock (Ready)

variable (h : Ready s ix rt msg) (im : Input s owner book price ix who b msg)

include h im in
theorem inputs (high : s.stackSp.toNat ≤ (name owner).toNat) :
    Input (stamp s) owner book price ix who b msg := by
  have fr := (MakerInitClock.read h).2.1
  have low := GovernInput.below fr
  have level := fr.level
  have room := h.room
  have above := im.above
  have key := im.keyBefore
  have apart := im.apart
  refine ⟨OwnerScratch.keepInput im.ownerKey high low,OwnerScratch.keepInput im.bookKey above low,
    OwnerScratch.keepInput im.zero (by omega) low,OwnerScratch.keepInput h.image h.above low,
    h.width,by omega,by omega,im.before,key,apart,im.after⟩

include h in
theorem success (good : MakerInitRule.terms rt msg = true) (high : s.stackSp.toNat ≤ (name owner).toNat)
    (bb pb : UInt8) (initial : Input s owner book price ix who b msg) :
    ∃ t, MakerInit.configure owner book price ix bb pb s = .ok () t ∧
      Result s t book price who b msg bb pb ∧ MakerShape.Valid (bookData who msg bb) 190 := by
  have valid := good
  simp only [MakerInitRule.terms,Bool.and_eq_true,beq_iff_eq] at valid
  have yes := (MakerConfigure.valid (rt := rt) h.width valid.1.1.1.1.1.1).mpr good
  obtain ⟨t,op,out⟩ := MakerInitWrite.committed (inputs h initial high) bb pb
  have fr := (MakerInitClock.read h).2.1
  have level := fr.level
  refine ⟨t,?_,⟨out.image,out.priceImage,out.eventLog.trans (OwnerEmit.loggedTrace _ fr.trace),?_⟩,
    MakerInitImage.accepted good⟩
  · rw [MakerConfigure.complete h,yes]
    exact op
  · intro j hi noBook noPrice
    exact (out.frame j (by omega) noBook noPrice).trans (fr.keep j hi)

include h in
theorem refused (tag : msg.take 8 = MakerInitRule.selector) (bad : MakerInitRule.terms rt msg ≠ true)
    (owner book price : Ptr) (bb pb : UInt8) :
    ∃ code t, MakerInit.configure owner book price ix bb pb s = .err code t ∧
      MakerConfigure.fault rt msg = some code ∧ traceOf t = traceOf s ∧
      (∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → t.mem j = s.mem j) ∧
      OwnerReceipt.visible s (.err code t) = s := by
  have no := mt (MakerConfigure.valid (rt := rt) h.width tag).mp bad
  obtain ⟨code,error⟩ := Option.ne_none_iff_exists'.mp no
  simp only [MakerConfigure.complete h,error]
  have fr := (MakerInitClock.read h).2.1
  split
  · exact ⟨_,_,rfl,rfl,fr.trace,fr.keep,rfl⟩
  · exact ⟨_,_,rfl,rfl,rfl,fun _ _ => rfl,rfl⟩

end Program.MakerInitFinish

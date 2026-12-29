import BankWireMany

namespace Program.BankWireThree
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankTriple BankWireSupport
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a b d : SerializedAccSpec} (wire : ValidSerializedInput s p xs len)
    (size : 8 ≤ len)
open BankWireMany

theorem selector {m q width : Ptr} (ok : OwnerPair.select m q width s = .ok () t) :
    BankExtra.two (s.readU64 q) := by
  unfold OwnerPair.select at ok
  split at ok
  · right
    simp only [Owner.check,bind_ok_iff,OwnerContext.one,require_ok_iff,beq_iff_eq,
      loadU64,rawLoadU64,UInt64.add_zero] at ok
    grind
  left
  simp only [Owner.check,bind_ok_iff,OwnerContext.one,require_ok_iff,beq_iff_eq,
    loadU64,rawLoadU64,UInt64.add_zero] at ok
  grind

theorem pair (h : BankCalls.Context s p a d len r) (size : 8 ≤ len)
    (tag : triple ((message s p [a,d] len).take 8)) : Refused s p := by
  obtain ⟨w,path⟩ := BankWireReentry.decode h.wire
  have no : ¬ GovernProof.Success (OwnerWire.entry p s) := by
    rintro ⟨t,ok⟩
    rw [path] at ok
    obtain ⟨inv,init⟩ := BankWirePrepared.required h ok
    obtain ⟨u,ready,step⟩ := BankWirePrepared.prepared inv init w
    rw [step] at ok
    split at ok
    · split at ok
      · have image := (BankPair.inputs inv).1
        have keep := OwnerScratch.keepInput image.ix image.aboveIx ready.above
        have bound : 8 ≤ (message s p [a,d] len).length := by
          rw [message,length]
          exact UInt64.le_iff_toNat_le.mp size
        rcases selector ok with retire|grant
        · rw [(AccountImage.tagEq keep bound _).mp retire] at tag
          exact (by unfold triple;decide : ¬ triple OwnerRetire.closeTag) tag
        rw [(AccountImage.tagEq keep bound _).mp grant] at tag
        exact (by unfold triple;decide : ¬ triple OwnerGrant.tag) tag
      contradiction
    contradiction
  obtain ⟨code,u,err,visible⟩ := BankShape.rollback (s := s) no
  have trace : observed (OwnerWire.entry p s) = traceOf s := by
    rw [path]
    exact BankWireHeader.pair _ _ _ _ _ s
  rw [err] at trace
  exact ⟨code,u,err,trace,visible⟩

theorem denied (env : BankOwner.Environment s p xs len r)
    (size : 8 ≤ len) (tag : triple ((message s p xs len).take 8)) (wrong : xs.length ≠ 3) :
    Refused s p := by
  by_cases small : xs.length < 2
  · unfold Refused
    rw [BankWirePair.other env.wire small]
    exact ⟨_,_,rfl,rfl,rfl⟩
  by_cases n : xs.length = 2
  · obtain ⟨a,d,rfl⟩ := BankOwner.two n
    exact pair (env.runtime a d rfl) size tag
  unfold Refused
  rw [forwarded env.wire size tag (by omega),BankCount.other env.wire n wrong]
  exact ⟨_,_,rfl,rfl,rfl⟩

end Program.BankWireThree

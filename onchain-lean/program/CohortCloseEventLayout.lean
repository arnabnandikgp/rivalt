import CohortCloseEventMovementStart

namespace Program.CohortCloseEventLayout
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CollectSequence (bind)
variable {s t : SvmState} {ctx ex p q : Ptr} {e : OrderRule.Row} {xs old dest : Bytes}
open CohortCloseEventInput

open CohortCloseEventMovementStart (total)
open CohortCloseEventDetail (flag)
open CollectLogLevel (Stable)

theorem prior (p q : Ptr) : Stable (CohortCloseEmit.detail p q) := by
  unfold CohortCloseEmit.detail
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro k
  split
  · exact CollectLogLevel.copy _ _ _
  · intro s x t h;cases h;rfl

theorem current (p q ex : Ptr) : Stable (CohortCloseEmit.arrival p q ex) := by
  unfold CohortCloseEmit.arrival
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
  intro k
  split
  · refine CollectLogLevel.bind (CollectLogLevel.copy _ _ _) ?_
    intro _
    refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
    intro _
    refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) ?_
    intro _
    exact CollectLogLevel.copy _ _ _
  · intro s x t h;cases h;rfl

theorem width (src : Contribution s q xs) :
    (if s.readU8 (q+0) == 1 then (75:Ptr) else 1) = UInt64.ofNat (size xs) := by
  rw [flag src,size]
  split <;> rfl

theorem parts (src : Movement s ctx ex e old dest) :
    CohortCloseEmit.movement ctx ex s = (do
      let p ← FundBuffer.header 256 (total old dest) 0x69ba7d4503072022
      CohortCloseEventMovementStart.copy ex p
      CohortCloseEmit.detail (p+16+87) (ctx+240)
      CohortCloseEmit.arrival (p+16+87+UInt64.ofNat (size old)) (ctx+328) ex
      sysLogData p 1 : SolanaM Unit) s := by
  let t := {s with stackSp := s.stackSp-256}
  have alloc : stackAlloc 256 s = .ok (s.stackSp-256) t :=
    (stackAlloc_ok_iff ..).mpr ⟨by rfl,rfl⟩
  have load (q : Ptr) : loadU8 q 0 t = .ok (s.readU8 (q+0)) t := rfl
  rw [CohortCloseEmit.movement,bind alloc,bind (load _),bind (load _),
    width src.prior,width src.current]
  simp only [FundBuffer.header,Owner.seed,UInt64.zero_add,GovernRole.assoc,
    CreateInvoke.pureBind,bind alloc,total,UInt64.ofNat_add,CohortCloseEventMovementStart.copy,
    CohortCloseEventHistory.bump]
  <;> rfl

end Program.CohortCloseEventLayout

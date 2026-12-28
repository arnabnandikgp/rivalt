import CashStage

namespace Program.CashSPL
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CashPlan CashReload CashRoute CashReturn CashEffects CashPacket CpiInvokeAuto CashStage

/-! External bank premise. An ordinary, unfrozen classic Token transfer
either refuses or updates the two amounts according to token arithmetic.
Only quantify over the state produced by the real account and packet
builders, after checking the independent description of the call. -/
def Arrives (u : SvmState) (p : Slots) (y : Rows) (n b : Ptr) :=
  CashCall.Matches (cpiCallOf u.mem u.mem ((layout (deposit p) b 0 0).call.inv u)) (terms y n)

def Moves (y : Rows) (n : Ptr) := CashEntry.token (balances y) n false

structure Bank (s : SvmState) (p : Slots) (y : Rows) (n : Ptr) : Prop where
  answer : ∀ t u b, inspect p s = .ok () t → Ready (balances y) n false →
    Staged t u (deposit p) n 0 0 b → Arrives u p y n b →
    ((∃ z, sysInvokeSignedC b (b+104) 4 0 0 u = .ok 0 z) ↔ (Moves y n).isSome = true) ∧
    ∀ z, sysInvokeSignedC b (b+104) 4 0 0 u = .ok 0 z →
      ∃ wallet vault, Moves y n = some (wallet,vault) ∧ Paid s z p y wallet vault

variable {s t u z : SvmState} {p : Slots} {y : Rows} {r : Runtime} {n b wallet vault : Ptr}

theorem returned (im : Images s p r y) (space : Space s p)
    (fr : Frame s t 424) (packet : Packet t u (deposit p) n 0 0 b)
    (ok : invoke b 0 0 u = .ok () z) (paid : Paid s z p y wallet vault) :
    Return s z p y n false wallet vault := by
  obtain ⟨calls,trace,logs,sp,clock⟩ := CashCall.trace (deposit p) ok
  have same := packet.trace.trans fr.trace
  simp only [traceOf,Prod.mk.injEq] at same
  rw [same.2.2.2.2.1] at calls
  rw [same.2.2.2.1] at trace
  rw [packet.frame.sp] at sp
  have level := fr.level
  have size := packet.size
  have align := space.aligned
  have room := space.room
  have low := Nat.le_trans space.below (by decide : STACK_MEM_HI.toNat ≤ ACC_MEM_LO.toNat)
  have hit := CashCall.decoded packet (addresses im fr n) rfl z
  refine ⟨paid,⟨?_,?_,?_⟩,?_,clock.trans same.2.1,logs.trans same.2.2.1,_,_,trace,calls,hit⟩
  all_goals rw [sp];omega

theorem transferRule (im : Images s p r y) (space : Space s p)
    (fr : Frame s t 424) (op : inspect p s = .ok () t) (ready : Ready (balances y) n false)
    (bank : Bank s p y n) :
    FundSpec.Spec t (transfer p n false) ((Moves y n).isSome = true)
      (fun z => ∃ wallet vault, Moves y n = some (wallet,vault) ∧
        Return s z p y n false wallet vault) := by
  obtain ⟨b,u,send,packet,staged⟩ := issue fr space n
  have hit : Arrives u p y n b := CashCall.decoded packet (addresses im fr n) rfl u
  obtain ⟨valid,accept⟩ := bank.answer t u b op ready staged hit
  constructor
  · intro pay
    obtain ⟨z,call⟩ := valid.mpr pay
    refine ⟨z,?_⟩
    rw [send]
    simp only [invoke,Bind.bind,SolanaM.bind,call]
    rfl
  · intro z ok
    rw [send] at ok
    have run := CashCall.syscall ok
    obtain ⟨w,v,moved,effect⟩ := accept _ run
    exact ⟨valid.mp ⟨_,run⟩,w,v,moved,returned im space fr packet ok effect⟩

end Program.CashSPL

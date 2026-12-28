import CashPay
import CashScalar

namespace Program.CashPayout
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CashPlan CashReload CashRoute CashReturn CashEffects CashPacket CpiInvokeAuto CashScalar

/-! Use a conditional classic token contract for the vault transfer.
The serialized path must establish the signer and decoded request
before this contract is available. -/
def Moves (y : Rows) (n : Ptr) := CashEntry.token (balances y) n true

structure Space (s : SvmState) (p : Slots) : Prop where
  room : 1104 < s.stackSp.toNat
  below : s.stackSp.toNat ≤ STACK_MEM_HI.toNat
  aligned : s.stackSp.toNat % 8 = 0
  live : ∀ a ∈ views (CashSigner.signed p), AccWindow a

structure Bank (s : SvmState) (p : Slots) (y : Rows) (n : Ptr) : Prop where
  answer : ∀ t u b, inspect p s = .ok () t → Ready (balances y) n true →
    CashPay.Sent t u p y n b →
    ((∃ z, sysInvokeSignedC b (b+104) 4 (CashSigner.group t) 1 u = .ok 0 z) ↔
      (Moves y n).isSome = true) ∧
    ∀ z, sysInvokeSignedC b (b+104) 4 (CashSigner.group t) 1 u = .ok 0 z →
      ∃ wallet vault, Moves y n = some (wallet,vault) ∧ Paid s z p y wallet vault

variable {s t u z : SvmState} {p : Slots} {y : Rows} {r : Runtime} {n b wallet vault : Ptr}

theorem returned {k : Nat} (space : CashPay.Space t p) (fr : Frame s t k)
    (sent : CashPay.Sent t u p y n b)
    (ok : invoke b (CashSigner.group t) 1 u = .ok () z) (paid : Paid s z p y wallet vault) :
    Return s z p y n true wallet vault := by
  obtain ⟨calls,trace,logs,sp,clock⟩ := CashCall.trace (CashSigner.signed p) ok
  have level := fr.level
  have room := space.room
  have stage : Frame t (CashPay.beginAt t p) 96 := CashSigner.frame (by omega) _
  have off := stage.level
  have same := sent.packet.trace.trans (stage.trace.trans fr.trace)
  simp only [traceOf,Prod.mk.injEq] at same
  rw [same.2.2.2.2.1] at calls
  rw [same.2.2.2.1] at trace
  rw [sent.packet.frame.sp] at sp
  have size := sent.packet.size
  have align := space.aligned
  have low := Nat.le_trans space.below (by decide : STACK_MEM_HI.toNat ≤ ACC_MEM_LO.toNat)
  refine ⟨paid,⟨?_,?_,?_⟩,?_,clock.trans same.2.1,logs.trans same.2.2.1,_,_,trace,calls,sent.matchCall z⟩
  all_goals rw [sp];omega

def ResponseAt (s t : SvmState) (p : Slots) (y : Rows) (n : Ptr) :=
  ∀ u b, Ready (balances y) n true → CashPay.Sent t u p y n b →
    ((∃ z, sysInvokeSignedC b (b+104) 4 (CashSigner.group t) 1 u = .ok 0 z) ↔
      (Moves y n).isSome = true) ∧
    ∀ z, sysInvokeSignedC b (b+104) 4 (CashSigner.group t) 1 u = .ok 0 z →
      ∃ wallet vault, Moves y n = some (wallet,vault) ∧ Paid s z p y wallet vault

theorem transferAt {k : Nat} (im : Images s p r y) (sp : CashPay.Space t p)
    (fr : Frame s t k) (bank : ResponseAt s t p y n) :
    Rule s t p y n true := by
  intro ready
  obtain ⟨b,u,sent⟩ := CashPay.send sp (CashPay.keys im fr) n
  obtain ⟨valid,accept⟩ := bank u b ready sent
  constructor
  · intro pay
    obtain ⟨z,call⟩ := valid.mpr pay
    refine ⟨z,?_⟩
    rw [sent.op]
    simp only [invoke,Bind.bind,SolanaM.bind,call]
    rfl
  · intro z ok
    rw [sent.op] at ok
    have run := CashCall.syscall ok
    obtain ⟨w,v,moved,effect⟩ := accept _ run
    exact ⟨valid.mp ⟨_,run⟩,w,v,moved,returned sp fr sent ok effect⟩

theorem transferRule (im : Images s p r y) (space : Space s p)
    (fr : Frame s t 424) (op : inspect p s = .ok () t) (bank : Bank s p y n) :
    Rule s t p y n true := by
  have level := fr.level
  have sp : CashPay.Space t p :=
    ⟨by have := space.room;omega,by have := space.below;omega,by have := space.aligned;omega,space.live⟩
  exact transferAt im sp fr (fun u b => bank.answer t u b op)

end Program.CashPayout

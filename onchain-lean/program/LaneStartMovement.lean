import LaneStartFields

namespace Program.LaneStartMovement
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectLogLevel
variable {s t : SvmState} {m p q v : Ptr}
theorem keys (q m p : Ptr) : Stable (OwnerEmit.identities q m m p 2) := by
  unfold OwnerEmit.identities
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) fun _ => ?_
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) fun _ => ?_
  refine CollectLogLevel.bind (by intro s x t h;cases h;rfl) fun _ => ?_
  exact CollectLogLevel.bind (CollectLogLevel.copy _ _ _) fun _ =>
    CollectLogLevel.bind (CollectLogLevel.copy _ _ _) fun _ => CollectLogLevel.copy _ _ _

theorem amounts (q m p n : Ptr) : Stable (OwnerEmit.amounts q m m p n 2) := by
  unfold OwnerEmit.amounts
  repeat' first
    | (intro s x t h; cases h; rfl)
    | (apply CollectLogLevel.bind; · intro s x t h; cases h; rfl)
    | intro _

theorem movement (h : Owner.emit m m p v 2 s = .ok () t) : t.stackSp = s.stackSp-240 := by
  rw [OwnerEmit.parts] at h
  obtain ⟨a,w,alloc,k⟩ := (bind_ok_iff ..).mp h
  obtain ⟨_,_,start,k⟩ := (bind_ok_iff ..).mp k
  obtain ⟨_,_,ids,last⟩ := (bind_ok_iff ..).mp k
  rw [amounts _ _ _ _ _ _ _ last,keys _ _ _ _ _ _ ids,LaneEndLevel.beginLevel start]
  cases alloc
  change s.stackSp-200-40 = _
  simp only [UInt64.sub_eq_add_neg,UInt64.add_assoc]
  rw [show -(200:UInt64) + -40 = -240 by decide]


open LaneStartWire
open LaneStartFields
open LaneEndBudgetFields
open LaneEndMovementFields (identity word)
open LaneEndWire (writeBudget writeMargin)
open Governance (asBytes)
open FundBuffer
open AccountView (dataPtr keyPtr)
open LaneEndRule (State)
open LaneStartRule (allocate)
open ProducerRegistration (allocated)

def record (slot : Ptr) (ma pos : Raw) (y : State) : CashEntry.Movement :=
  ⟨7,key ma 10,slot,UInt64.ofNat y.marginSeq,2,key ma 42,ma.account.key,pos.account.key,
    UInt64.ofNat y.money.lane,UInt64.ofNat y.money.root,UInt64.ofNat y.money.lane⟩

structure Ready (s : SvmState) (m p : Ptr) (ma pos k : Raw) (pb : UInt8) (y : State) : Prop where
  room : 464 < s.stackSp.toNat
  under : s.stackSp.toNat ≤ ACC_MEM_LO.toNat
  aligned : s.stackSp.toNat % 8 = 0
  distinct : m ≠ p
  ms : ma.data.length = 1698
  ks : k.data.length = 83
  actor : Source s (keyPtr m) (asBytes ma.account.key)
  position : Source s (keyPtr p) (asBytes pos.account.key)
  margin : Source s (dataPtr m) (writeMargin ma y).data
  account : Source s (dataPtr p) (positionData ma k pb y.money.lane)

variable {ma pos k : Raw} {pb : UInt8} {y : State}
    {x : LaneStartRule.Capital} {terms : LaneStartRule.Terms}
    {session shard prior seq : Nat} {ledger : LaneEndCredit.Ledger}
    (ok : allocate x terms session shard prior seq ledger = some y)
    (h : Ready s m p ma pos k pb y)
include h ok

theorem inputs : OwnerEmit.Inputs s m m p 2 (record s.slot ma pos y) := by
  have room := h.room
  obtain ⟨sz,rev,cash,_⟩ := margin ok h.ms
  have widthPos : (positionData ma k pb y.money.lane).length = 157 :=
    (LaneStartEffect.lengths h.ks ma ma pos ma ma pb pb y.money.lane 0).1
  have paid := cashField (k:=k) ma pb y.money.lane
    (Nat.lt_of_le_of_lt (LaneStartRule.cash ok).2.2.2.1 (by decide))
  have unchanged (i : Nat) (endAt : i+32 ≤ 83) :
      Address.Stored s (dataPtr m+UInt64.ofNat i) (key ma i) := by
    have keyEq : key (writeMargin ma y) i = key ma i := by rw [key,key,marginPrefix h.ms y endAt]
    rw [← keyEq]
    exact identity h.margin (by omega)
  refine ⟨⟨by omega,h.under,h.aligned⟩,rfl,rfl,rfl,unchanged 10 (by decide),unchanged 42 (by decide),
    ⟨h.actor.above,h.actor.image⟩,⟨h.position.above,h.position.image⟩,
    word (i:=101) h.margin (by omega) rev,?_,?_⟩
  · have atMargin : OwnerEmit.cashAt m m 2 = dataPtr m+83 := by simp [OwnerEmit.cashAt]
    rw [atMargin]
    exact word (i:=83) h.margin (by omega) cash
  · have atPos : OwnerEmit.cashAt m p 2 = dataPtr p+45 := by
      simp [OwnerEmit.cashAt,h.distinct]
    rw [atPos]
    exact word (i:=45) (a:={pos with data := positionData ma k pb y.money.lane}) h.account
      (show 45+8 ≤ (positionData ma k pb y.money.lane).length by omega) paid

end Program.LaneStartMovement

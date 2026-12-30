import CreateSignStore
import CreateLayoutGuard
import GovernRenew

namespace Program.CreateGrantClock
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerClock

/-! Grants check the full signed timestamp after creating the account.
The invalid branch still has an attempted System call and a clock read. -/

abbrev eligible (tag : UInt8) (key : Key) (expiry : UInt64) (now : Int) :=
  1 ≤ tag ∧ tag ≤ 3 ∧ key ≠ 0 ∧ now < expiry.toBitVec.toInt

structure Input (w : SvmState) (msg : Ptr) (tag : UInt8) (key : Key) (expiry : UInt64)
    (now : Int) : Prop where
  role : BytesAt w (msg+8) [tag]
  holder : BytesAt w (msg+9) (asBytes key)
  expiryBytes : BytesAt w (msg+41) (encode 8 expiry.toNat)
  above : w.stackSp.toNat ≤ (msg+9).toNat
  room : 40 < w.stackSp.toNat
  below : w.stackSp.toNat + 104 ≤ ACC_MEM_LO.toNat
  aligned : w.stackSp.toNat % 8 = 0
  time : w.unixTimestamp.toBitVec.toInt = now

def validate (msg : Ptr) : SolanaM (UInt8 × UInt64) := do
  let tag ← loadU8 msg 8
  let expiry ← loadU64 msg 41
  let clock ← stackAlloc 40
  Owner.check ((← getClock clock) == 0)
  let now ← loadU64 clock 32
  SolanaM.require (tag >= 1 && tag <= 3 && (← Create.nonzero (msg+9)) &&
    (expiry ^^^ 0x8000000000000000) > (now ^^^ 0x8000000000000000)) 6001
  return (tag,expiry)

theorem step {w : SvmState} {msg : Ptr} {tag : UInt8} {key : Key} {expiry : UInt64} {now : Int}
    (h : Input w msg tag key expiry now) :
    Below w (stamp w) (buffer w) ∧
    validate msg w = if eligible tag key expiry now then .ok (tag,expiry) (stamp w)
      else .err 6001 (stamp w) := by
  have below := h.below
  have room := h.room
  have align := h.aligned
  have := ACC_MEM_LO.toNat_lt
  let outer := {w with stackSp := w.stackSp+104}
  have off : outer.stackSp.toNat = w.stackSp.toNat+104 :=
    u64_add_ofNat_toNat_noWrap (k := 104) (by omega)
  have ok : Aligned outer := ⟨by omega,by omega,by omega⟩
  obtain ⟨call,frame,_,time⟩ := timestamp ok off.symm
  have nz := CreateSignStore.nonzero (k := key) (keepInput h.holder h.above frame).data
  have role := h.role.data 0 (by simp)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at role
  have word := read64 h.expiryBytes 0 (by rw [width];decide)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Wire.read,List.drop_zero,
    List.take_of_length_le (by rw [width];decide),roundTrip _ _ expiry.toNat_lt] at word
  have order := OwnerDelegate.signedOrder expiry w.unixTimestamp
  rw [h.time] at order
  have alloc : stackAlloc 40 w = .ok (buffer w) {w with stackSp := buffer w} := rfl
  refine ⟨frame,?_⟩
  have readTag : w.readU8 (msg+8) = tag := role
  have checked : Owner.check true (stamp w) = .ok () (stamp w) := rfl
  simp only [validate,loadU8,loadU64,rawLoadU8,rawLoadU64,Bind.bind,SolanaM.bind,readTag,
    UInt64.toNat_inj.mp word,alloc,call,beq_self_eq_true,checked,time,nz]
  simp only [SolanaM.require,Bool.and_eq_true,decide_eq_true_eq,order,and_assoc,eligible,ge_iff_le]
  by_cases valid : 1 ≤ tag ∧ tag ≤ 3 ∧ key ≠ 0 ∧ now < expiry.toBitVec.toInt
  · rw [ite_eq_left valid,ite_eq_left valid];rfl
  · rw [ite_eq_right valid,ite_eq_right valid];rfl

theorem balance {s t : SvmState} {p buf : Ptr} (frame : Below s t buf)
    (above : s.stackSp.toNat ≤ (p+ABI.accLamportsOffset).toNat)
    (room : (p+ABI.accLamportsOffset).toNat+8 ≤ 2^64) :
    CreateBank.funds t p = CreateBank.funds s p := by
  let a := p+ABI.accLamportsOffset
  have im : BytesAt s a (encode 8 (s.readU64 a).toNat) :=
    ⟨by rw [width]; exact room,Output.word64 rfl⟩
  have read := read64 (keepInput im above frame) 0 (by rw [width];decide)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,Wire.read,List.drop_zero,
    List.take_of_length_le (by rw [width];decide),roundTrip _ _ (UInt64.toNat_lt _)] at read
  exact read

end Program.CreateGrantClock

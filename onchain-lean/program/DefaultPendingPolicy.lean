import DefaultPendingFields

namespace Program.DefaultPendingPolicy
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultPendingRule
open DefaultPendingWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultPendingFields (Data Width)
open CollectSequence (bind)

theorem room (v : Ptr) : v ≠ 0xffffffffffffffff ↔ v.toNat + 1 < 2^64 := by
  have := v.toNat_lt
  rw [ne_eq,← UInt64.toNat_inj,show (0xffffffffffffffff:Ptr).toNat = 2^64-1 by rfl]
  omega

theorem next (risk : Raw) (i : Nat) (cap : (word risk i).toNat+1 < 2^64) :
    (DefaultPending.next (byte risk 213) (word risk i)).toNat = advance risk i := by
  simp only [DefaultPending.next,advance,beq_iff_eq]
  split
  · rw [UInt64.toNat_add,UInt64.toNat_one,Nat.mod_eq_of_lt cap]
  · simp

theorem checked (im : Data s q b) (w : Width b)
    (ix : BytesAt s q.ix msg) (len : 16 ≤ msg.length) :
    DefaultPending.policy (dataPtr q.risk) q.ix s = .ok () t ↔ preview msg b.risk.raw ∧ t = s := by
  have := w.risk
  have ep : s.readU64 (dataPtr q.risk+222) = word b.risk.raw 222 := OwnerRead.wordAt im.risk.bytes 222 (by omega)
  have rev : s.readU64 (dataPtr q.risk+214) = word b.risk.raw 214 := OwnerRead.wordAt im.risk.bytes 214 (by omega)
  have seq : s.readU64 (dataPtr q.risk+230) = word b.risk.raw 230 := OwnerRead.wordAt im.risk.bytes 230 (by omega)
  have status : s.readU8 (dataPtr q.risk+213) = byte b.risk.raw 213 :=
    AccountImage.asByte im.risk.bytes 213 (by omega)
  have epoch : (s.readU64 (q.ix+8)).toNat = Wire.read msg 8 8 := read64 ix 8 (by omega)
  rw [DefaultPending.policy,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),ep,rev,
    bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,Bool.and_eq_true,bne_iff_ne,room,and_assoc,exists_and_left,exists_eq_left]
  rw [bind (RouteRule.byteLoad ..),bind (RouteRule.wordLoad ..),status,bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,
    and_assoc,exists_and_left,exists_eq_left]
  rw [bind (RouteRule.wordLoad ..),seq,require_ok_iff,bne_iff_ne,room]
  refine and_congr_right fun cap => ?_
  rw [← UInt64.toNat_inj,epoch,next _ _ cap]

theorem epoch (ok : preview msg b.risk.raw) (len : 16 ≤ msg.length) :
    (msg.drop 8).take 8 = encode 8 (advance b.risk.raw 222) := by
  rw [ok.2.2.2.1]
  have recov := (Output.recover ((msg.drop 8).take 8)).2
  rw [show ((msg.drop 8).take 8).length = 8 by simp;omega] at recov
  exact recov.symm

end Program.DefaultPendingPolicy

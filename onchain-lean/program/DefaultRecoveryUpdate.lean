import DefaultPendingUpdate
import DefaultRecoveryPlan

namespace Program.DefaultRecoveryUpdate
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open DefaultRecoveryRule
open DefaultRecoveryWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open DefaultRecoveryWire (ptrs)
open AdlPermitFields (Data Width)
open CollectSequence (bind)
variable {slot : UInt64} {d : Ptr}
open FundChunk (Chunk)
open DefaultPendingUpdate (same)
variable {a : Raw} {ys : Bytes}

theorem replace (im : BytesAt s p a.data) (wide : 238 ≤ a.data.length)
    (c : Chunk s t p 238 ys) :
    Chunk s t p a.data.length (ys ++ a.data.drop 238) := by
  by_cases exact : a.data.length = 238
  · rw [exact,List.drop_eq_nil_of_le (by omega),List.append_nil]
    exact c
  have := im.fits
  have pos : 0 < a.data.length-238 := by omega
  have tail := FundChunk.part im 238 (a.data.length-238) (by omega) pos
  rw [List.take_of_length_le (by simp)] at tail
  have off : (p+UInt64.ofNat 238).toNat = p.toNat+238 := u64_add_ofNat_toNat_noWrap (by omega)
  have last := same (c.keep tail (.inl (by omega))) (List.length_drop ..)
  simpa only [Nat.add_sub_of_le wide] using c.join last rfl (by omega)

theorem update (im : BytesAt s p a.data) (wide : 243 ≤ a.data.length) (ok : room a) :
    ∃ t, DefaultRecovery.update p s = .ok () t ∧ Chunk s t p a.data.length (updated a) := by
  have := im.fits
  have rev : s.readU64 (p+214) = word a 214 := OwnerRead.wordAt im 214 (by omega)
  have seq : s.readU64 (p+230) = word a 230 := OwnerRead.wordAt im 230 (by omega)
  have atByte (n : Nat) (lt : n ≤ 242) :
      (p+UInt64.ofNat n).toNat = p.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)
  have ar : (p+214).toNat = p.toNat+214 := atByte 214 (by decide)
  have ae : (p+UInt64.ofNat 222).toNat = p.toNat+222 := atByte 222 (by decide)
  have asq : (p+230).toNat = p.toNat+230 := atByte 230 (by decide)
  let v := s.writeU8 (p+213) 2
  let u := v.writeU64 (p+214) (word a 214+1)
  have h := FundChunk.part im 0 213 (by omega)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,List.drop_zero] at h
  have c0 := same h (show (a.data.take 213).length = 213 by simp;omega)
  have c1 := c0.join (FundChunk.byte s (p+213) 2) rfl (by omega)
  have c2 := c1.join (FundChunk.word v (p+214) (word a 214+1) (by omega)) rfl (by omega)
  have orig := c2.keep (FundChunk.part im 222 8 (by omega)) (.inl (by omega))
  have epoch := same orig (show ((a.data.drop 222).take 8).length = 8 by simp;omega)
  have c3 := c2.join epoch rfl (by omega)
  have c4 := c3.join (FundChunk.word u (p+230) (word a 230+1) (by omega)) rfl (by omega)
  have revOk : (word a 214 + 1).toNat = (word a 214).toNat+1 := by
    rw [UInt64.toNat_add,UInt64.toNat_one,Nat.mod_eq_of_lt ok.1]
  have seqOk : (word a 230 + 1).toNat = (word a 230).toNat+1 := by
    rw [UInt64.toNat_add,UInt64.toNat_one,Nat.mod_eq_of_lt ok.2]
  refine ⟨u.writeU64 (p+230) (word a 230+1),?_,replace im (by omega) ?_⟩
  · rw [DefaultRecovery.update,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),rev,seq]
    rfl
  · rw [seqOk,revOk] at c4
    exact c4

end Program.DefaultRecoveryUpdate

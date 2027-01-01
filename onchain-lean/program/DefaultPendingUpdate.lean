import DefaultPendingPolicy
import DefaultPendingPlan
import FundChunk

namespace Program.DefaultPendingUpdate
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
open DefaultPendingPlan (admitCase)
open FundChunk (Chunk)
open CollectSequence (bind)
variable {slot : UInt64} {k : UInt8} {d : Ptr}
variable {a : Raw} {i : Nat} {ys : Bytes}

theorem same (im : BytesAt s p ys) (len : ys.length = i) : Chunk s s p i ys :=
  ⟨len,⟨im,fun _ _ => rfl,rfl⟩,rfl⟩

theorem replace (im : BytesAt s p a.data) (wide : 243 ≤ a.data.length)
    (c : Chunk s t p 243 ys) :
    Chunk s t p a.data.length (ys ++ a.data.drop 243) := by
  by_cases exact : a.data.length = 243
  · rw [exact,List.drop_eq_nil_of_le (by omega),List.append_nil]
    exact c
  have := im.fits
  have pos : 0 < a.data.length-243 := by omega
  have tail := FundChunk.part im 243 (a.data.length-243) (by omega) pos
  rw [List.take_of_length_le (by simp)] at tail
  have off : (p+UInt64.ofNat 243).toNat = p.toNat+243 := u64_add_ofNat_toNat_noWrap (by omega)
  have last := same (c.keep tail (.inl (by omega))) (List.length_drop ..)
  simpa only [Nat.add_sub_of_le wide] using c.join last rfl (by omega)

theorem update (im : BytesAt s p a.data) (wide : 243 ≤ a.data.length)
    (ix : BytesAt s d msg) (len : 16 ≤ msg.length) (high : p.toNat+a.data.length ≤ d.toNat)
    (ok : preview msg a) :
    ∃ t, DefaultPending.update p d s = .ok () t ∧ Chunk s t p a.data.length (updated a) := by
  have := im.fits
  have status : s.readU8 (p+213) = byte a 213 := AccountImage.asByte im 213 (by omega)
  have rev : s.readU64 (p+214) = word a 214 := OwnerRead.wordAt im 214 (by omega)
  have seq : s.readU64 (p+230) = word a 230 := OwnerRead.wordAt im 230 (by omega)
  have atByte (n : Nat) (lt : n ≤ 242) :
      (p+UInt64.ofNat n).toNat = p.toNat+n := u64_add_ofNat_toNat_noWrap (by omega)
  have ar : (p+214).toNat = p.toNat+214 := atByte 214 (by decide)
  have ae : (p+222).toNat = p.toNat+222 := atByte 222 (by decide)
  have asq : (p+230).toNat = p.toNat+230 := atByte 230 (by decide)
  have holds : (p+UInt64.ofNat 238).toNat = p.toNat+238 := atByte 238 (by decide)
  let r := DefaultPending.next (byte a 213) (word a 214)
  let v := s.writeU8 (p+213) 1
  let u := v.writeU64 (p+214) r
  let z := u.writeU64 (p+222) (u.readU64 (d+8))
  let w := z.writeU64 (p+230) (word a 230+1)
  have h := FundChunk.part im 0 213 (by omega)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,List.drop_zero] at h
  have c0 := same h (show (a.data.take 213).length = 213 by simp;omega)
  have c1 := c0.join (FundChunk.byte s (p+213) 1) rfl (by omega)
  have c2 := c1.join (FundChunk.word v (p+214) r (by omega)) rfl (by omega)
  have epoch : (u.readU64 (d+8)).toNat = advance a 222 :=
    (read64 (c2.keep ix (.inl (by omega))) 8 (by omega)).trans ok.2.2.2.1.symm
  have c3 := c2.join (FundChunk.word u (p+222) (u.readU64 (d+8)) (by omega)) rfl (by omega)
  have c4 := c3.join (FundChunk.word z (p+230) (word a 230+1) (by omega)) rfl (by omega)
  have orig := c4.keep (FundChunk.part im 238 4 (by omega)) (.inl (by omega))
  have hold := same orig (show ((a.data.drop 238).take 4).length = 4 by simp;omega)
  have c5 := c4.join hold rfl (by omega)
  have c6 := c5.join (FundChunk.byte w (p+242) 1) rfl (by omega)
  have seqOk : (word a 230 + 1).toNat = (word a 230).toNat+1 := by
    rw [UInt64.toNat_add,UInt64.toNat_one,Nat.mod_eq_of_lt ok.2.2.2.2]
  have revOk : r.toNat = advance a 214 := DefaultPendingPolicy.next _ _ ok.2.1
  refine ⟨w.writeU8 (p+242) 1,?_,replace im wide ?_⟩
  · rw [DefaultPending.update,bind (RouteRule.byteLoad ..),bind (RouteRule.wordLoad ..),
      bind (RouteRule.wordLoad ..),status,rev,seq]
    rfl
  · rw [epoch,seqOk,revOk] at c6
    exact c6

end Program.DefaultPendingUpdate

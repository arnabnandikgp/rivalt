import CrossDeficitPolicy
import CrossDeficitPlan
import DefaultPendingUpdate

namespace Program.CrossDeficitChange
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open CrossDeficitPlan (advance changed holds status seq)
open CrossDeficitPolicy (bump allowed change write)
open CollectSequence (bind)
open FundChunk (Chunk)
open DefaultPendingUpdate (same)
variable {a : Raw} {s t : SvmState} {p : Ptr} {n : UInt32}

abbrev room (a : Raw) :=
  holds a < 2^32 ∧ advance a 222 < 2^64 ∧ advance a 214 < 2^64 ∧ seq a < 2^64

theorem small (v : UInt32) : v ≠ 0xffffffff ↔ v.toNat + 1 < 2^32 := by
  have := v.toNat_lt
  rw [ne_eq,← UInt32.toNat_inj,show (0xffffffff:UInt32).toNat = 2^32-1 by rfl]
  omega

theorem checked (hn : n.toNat = Wire.read a.data 238 4) :
    allowed (byte a 213) (word a 214) (word a 222) (word a 230) n = true ↔ room a := by
  have := (word a 214).toNat_lt
  have := (word a 222).toNat_lt
  simp only [allowed,Bool.and_eq_true,Bool.or_eq_true,bne_iff_ne,small,DefaultPendingPolicy.room,
    room,seq,holds,advance,hn]
  by_cases yes : byte a 213 = 0 <;> simp [yes] <;> omega

theorem value (a : Raw) (i : Nat) (lt : advance a i < 2^64) :
    (bump (byte a 213) (word a i)).toNat = advance a i := by
  rw [bump]
  split
  · rename_i eq
    rw [beq_iff_eq] at eq
    simp only [advance,eq,ite_true] at lt ⊢
    rw [UInt64.toNat_add,UInt64.toNat_one,Nat.mod_eq_of_lt lt]
  · rename_i ne
    simp only [beq_iff_eq] at ne
    simp [advance,ne]

theorem applied (im : BytesAt s p a.data) (len : a.data.length = 243)
    (hn : n.toNat = Wire.read a.data 238 4) (ok : room a) :
    ∃ t, write p (byte a 213) (word a 214) (word a 222) (word a 230) n s = .ok () t ∧
      Chunk s t p 243 (changed a) := by
  have := im.fits
  have atByte (k : Nat) (lt : k ≤ 242) :
      (p+UInt64.ofNat k).toNat = p.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
  have ar : (p+214).toNat = p.toNat+214 := atByte 214 (by decide)
  have ae : (p+222).toNat = p.toNat+222 := atByte 222 (by decide)
  have asq : (p+230).toNat = p.toNat+230 := atByte 230 (by decide)
  have ah : (p+238).toNat = p.toNat+238 := atByte 238 (by decide)
  have last := atByte 242 (by decide)
  let r := bump (byte a 213) (word a 214)
  let e := bump (byte a 213) (word a 222)
  let v := s.writeU8 (p+213) (status a)
  let u := v.writeU64 (p+214) r
  let z := u.writeU64 (p+222) e
  let w := z.writeU64 (p+230) (word a 230+1)
  have h := FundChunk.part im 0 213 (by omega)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero,List.drop_zero] at h
  have c0 := same h (show (a.data.take 213).length = 213 by simp [len])
  have c1 := c0.join (FundChunk.byte s (p+213) (status a)) rfl (by omega)
  have c2 := c1.join (FundChunk.word v (p+214) r (by omega)) rfl (by omega)
  have c3 := c2.join (FundChunk.word u (p+222) e (by omega)) rfl (by omega)
  have c4 := c3.join (FundChunk.word z (p+230) (word a 230+1) (by omega)) rfl (by omega)
  have c5 := c4.join (FundChunk.small w (p+238) (n+1) (by omega)) rfl (by omega)
  have tail := c5.keep (FundChunk.part im 242 1 (by omega)) (.inl (by omega))
  rw [List.take_of_length_le (by simp [len])] at tail
  have c6 := c5.join (same tail (show (a.data.drop 242).length = 1 by simp [len])) rfl (by omega)
  have hold : (n+1).toNat = holds a := by
    rw [UInt32.toNat_add,UInt32.toNat_one,hn]
    exact Nat.mod_eq_of_lt ok.1
  have step : (word a 230+1).toNat = seq a := by
    rw [UInt64.toNat_add,UInt64.toNat_one]
    exact Nat.mod_eq_of_lt ok.2.2.2
  have rev : r.toNat = advance a 214 := value _ _ ok.2.2.1
  have epoch : e.toNat = advance a 222 := value _ _ ok.2.1
  refine ⟨w.writeU32 (p+238) (n+1),?_,?_⟩
  · have eq : (if byte a 213 == 0 then (1 : UInt8) else byte a 213) = status a := by
      simp only [status,beq_iff_eq]
    rw [write,eq]
    rfl
  · rw [rev,epoch,step,hold] at c6
    exact c6

theorem effect (im : BytesAt s p a.data) (len : a.data.length = 243) :
    ((∃ t, change p s = .ok () t) ↔ room a) ∧
    (∀ t, change p s = .ok () t → Chunk s t p 243 (changed a)) := by
  have hs : s.readU8 (p+213) = byte a 213 := AccountImage.asByte im 213 (by omega)
  have hr : s.readU64 (p+214) = word a 214 := OwnerRead.wordAt im 214 (by omega)
  have he : s.readU64 (p+222) = word a 222 := OwnerRead.wordAt im 222 (by omega)
  have hq : s.readU64 (p+230) = word a 230 := OwnerRead.wordAt im 230 (by omega)
  have hn : (s.readU32 (p+238)).toNat = Wire.read a.data 238 4 := read32 im 238 (by omega)
  have call (t : SvmState) : change p s = .ok () t ↔ room a ∧
      write p (byte a 213) (word a 214) (word a 222) (word a 230) (s.readU32 (p+238)) s = .ok () t := by
    rw [change,bind (RouteRule.byteLoad ..),bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),
      bind (RouteRule.wordLoad ..),bind (RouteRule.intLoad ..),hs,hr,he,hq,bind_ok_iff,OwnerContext.one]
    simp only [require_ok_iff,checked hn,and_assoc,exists_and_left,exists_eq_left]
  refine ⟨⟨fun ⟨_,op⟩ => ((call _).mp op).1,fun ok => ?_⟩,fun t op => ?_⟩
  · obtain ⟨u,step,_⟩ := applied im len hn ok
    exact ⟨u,(call u).mpr ⟨ok,step⟩⟩
  · obtain ⟨ok,step⟩ := (call t).mp op
    obtain ⟨u,write,out⟩ := applied im len hn ok
    rw [write] at step
    cases step
    exact out

end Program.CrossDeficitChange

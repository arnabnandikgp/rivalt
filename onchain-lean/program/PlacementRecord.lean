import PlacementFirst
import PlaceClear

namespace Program.PlacementRecord
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open FundChunk (Chunk)
open CollectSequence (bind)
variable {s : SvmState} {r p : Ptr}

def flag (s : SvmState) (p : Ptr) : UInt8 :=
  if s.readU32 (p+92) == 0 then 0 else 2

theorem erase (p n : Ptr) (s : SvmState) (nz : p ≠ 0) (fit : p.toNat+n.toNat ≤ 2^64) :
    ∃ t, memset p 0 n s = .ok () t ∧ Chunk s t p n.toNat (List.replicate n.toNat 0) := by
  let t := {s with mem := memFillBytes s.mem p 0 n.toNat}
  refine ⟨t,?_,List.length_replicate,⟨⟨by rw [List.length_replicate];exact fit,?_⟩,?_,rfl⟩,rfl⟩
  · rw [memset,sysMemset,beq_eq_false_iff_ne.mpr nz];rfl
  · intro i hi
    rw [List.length_replicate] at hi
    rw [List.getElem_replicate]
    have yes : (p+UInt64.ofNat i-p).toNat < n.toNat := by
      rw [UInt64.add_comm,UInt64.add_sub_cancel,UInt64.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
      exact hi
    exact ite_eq_left yes
  · intro z no
    rw [List.length_replicate] at no
    unfold inSpanNat at no
    have b := p.toNat_lt
    have d := z.toNat_lt
    have miss : ¬ (z-p).toNat < n.toNat := by
      rw [UInt64.toNat_sub]
      by_cases lt : z.toNat < p.toNat
      · rw [Nat.mod_eq_of_lt (by omega)];omega
      · rw [Nat.mod_eq_sub_mod (by omega),Nat.mod_eq_of_lt (by omega)];omega
    exact ite_eq_right miss

theorem clear (p : Ptr) (s : SvmState) (nz : p ≠ 0) (fit : p.toNat+26 ≤ 2^64) :
    ∃ t, memset p 0 26 s = .ok () t ∧ Chunk s t p 26 (List.replicate 26 0) :=
  erase p 26 s nz fit

/-- The no-tick record preserves the financial identity, market, shard,
sequence and nonce. The flag follows the actual committed count. -/
theorem result (fit : r.toNat+124 ≤ 2^64) :
    ∃ t, PlacementPosting.record r p s = .ok () t ∧
      Chunk s t (r+81) 27 (flag s p :: List.replicate 26 0) := by
  have a : (r+81).toNat = r.toNat+81 := u64_add_ofNat_toNat_noWrap (k := 81) (by omega)
  have b : (r+82).toNat = r.toNat+82 := u64_add_ofNat_toNat_noWrap (k := 82) (by omega)
  let x := s.writeU8 (r+81) (flag s p)
  obtain ⟨t,h,c⟩ := clear (r+82) x (by intro z;rw [z,show (0:UInt64).toNat = 0 by rfl] at b;omega) (by omega)
  have eq : r+82 = r+81+UInt64.ofNat 1 := by rw [UInt64.add_assoc];rfl
  refine ⟨t,?_,(FundChunk.byte s (r+81) (flag s p)).join c eq (by omega)⟩
  rw [PlacementPosting.record,bind (RouteRule.intLoad ..)]
  exact h

end Program.PlacementRecord

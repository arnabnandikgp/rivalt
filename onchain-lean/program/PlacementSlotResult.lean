import PlacementSlot
import PlacementFinish

namespace Program.PlacementSlotResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open RestingSlot (bit)
open CollectSequence (bind)
variable {s t : SvmState} {p previous held total : Ptr} {isolated opening : Bool}

def store (s : SvmState) (p reserved count : Ptr) :=
  (s.writeU64 (p+84) reserved).writeU32 (p+92) count.toUInt32

def Success (s : SvmState) (p previous held total : Ptr) (isolated opening : Bool)
    (amount count : Ptr) :=
  let n := (s.readU32 (p+92)).toNat
  let before := (s.readU64 (p+84)).toNat
  (isolated = true → opening = true → n < 32) ∧
    previous.toNat ≤ before ∧ amount.toNat + previous.toNat = before + held.toNat ∧
    count.toNat = n + bit opening ∧ count.toNat < 2^32 ∧
    (isolated = true → amount = total)

theorem capacity {n : UInt32} :
    RestingCalc.capacity isolated opening n s = .ok () t ↔
      (isolated = true → opening = true → n.toNat < 32) ∧ t = s := by
  rw [RestingCalc.capacity,require_ok_iff]
  cases isolated <;> cases opening <;> simp [UInt32.lt_iff_toNat_lt]

theorem result :
    PlacementSlot.change p previous held total isolated opening s = .ok () t ↔
      ∃ amount count, Success s p previous held total isolated opening amount count ∧
        t = store s p amount count := by
  rw [PlacementSlot.change,bind (RouteRule.intLoad ..),bind_ok_iff,OwnerContext.one]
  simp only [capacity]
  constructor
  · rintro ⟨u,⟨cap,h⟩,op⟩
    subst u
    rw [bind (RouteRule.wordLoad ..),bind_ok_iff] at op
    obtain ⟨amount,v,step,last⟩ := op
    obtain ⟨le,bal,h⟩ := RestingSlot.change.mp step
    subst v
    rw [bind_ok_iff] at last
    obtain ⟨count,w,inc,save⟩ := last
    obtain ⟨_,eq,fit,h⟩ := RestingSlot.adjusted.mp inc
    subst w
    have same : count.toNat = (s.readU32 (p+92)).toNat + bit opening := eq
    refine ⟨amount,count,?_⟩
    cases isolated
    · exact ⟨⟨cap,le,bal,same,fit,by simp⟩,by cases save;rfl⟩
    · rw [ite_eq_left (show true = true by rfl),bind_ok_iff,OwnerContext.one] at save
      simp only [require_ok_iff,beq_iff_eq] at save
      obtain ⟨_,⟨ok,rfl⟩,tail⟩ := save
      exact ⟨⟨cap,le,bal,same,fit,fun _ => ok⟩,by cases tail;rfl⟩
  · rintro ⟨amount,count,⟨cap,le,bal,eq,fit,same⟩,rfl⟩
    refine ⟨s,⟨cap,rfl⟩,?_⟩
    rw [bind (RouteRule.wordLoad ..),bind_ok_iff]
    refine ⟨amount,s,RestingSlot.change.mpr ⟨le,bal,rfl⟩,?_⟩
    rw [bind_ok_iff]
    refine ⟨count,s,RestingSlot.adjusted.mpr ⟨Nat.zero_le _,eq,fit,rfl⟩,?_⟩
    cases isolated
    · rfl
    · rw [same rfl,ite_eq_left (show true = true by rfl),beq_self_eq_true];rfl

/-- Exactly the 12-byte suffix may change. In particular the generation
and all financial coefficients remain byte-identical. -/
theorem stored (room : p.toNat+96 ≤ 2^64)
    (ok : PlacementSlot.change p previous held total isolated opening s = .ok () t) :
    (t.readU64 (p+84)).toNat + previous.toNat = (s.readU64 (p+84)).toNat + held.toNat ∧
    (t.readU32 (p+92)).toNat = (s.readU32 (p+92)).toNat + bit opening ∧
    (isolated = true → t.readU64 (p+84) = total) ∧
    traceOf t = traceOf s ∧
    ∀ z : Ptr, z.toNat < p.toNat+84 ∨ p.toNat+96 ≤ z.toNat → t.mem z = s.mem z := by
  obtain ⟨amount,count,⟨_,_,sum,add,fit,same⟩,rfl⟩ := result.mp ok
  have a : (p+84).toNat = p.toNat+84 := u64_add_ofNat_toNat_noWrap (k := 84) (by omega)
  have b : (p+92).toNat = p.toNat+92 := u64_add_ofNat_toNat_noWrap (k := 92) (by omega)
  let first := s.writeU64 (p+84) amount
  have value : (store s p amount count).readU64 (p+84) = amount := by
    have keep : (store s p amount count).readU64 (p+84) = first.readU64 (p+84) := by
      apply MemBytes.readU64_of_mem_eq (by omega)
      intro z lo hi
      exact MemBytes.writeU32_mem_outside first (p+92) z count.toUInt32 (by omega) (by omega)
    exact keep.trans (SvmState.readU64_writeU64_same ..)
  rw [value]
  refine ⟨sum,?_,same,rfl,?_⟩
  · rw [store,MemBytes.readU32_writeU32_self,UInt64.toNat_toUInt32,Nat.mod_eq_of_lt fit,add]
  · intro z out
    exact (MemBytes.writeU32_mem_outside first (p+92) z count.toUInt32 (by omega) (by omega)).trans
      (MemBytes.writeU64_mem_outside s (p+84) z amount (by omega) (by omega))

end Program.PlacementSlotResult

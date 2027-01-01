import CancelSlot
import PlacementSlotResult

namespace Program.CancelSlotResult
open LeanSVM LeanSVM.Verify Venue Wire OwnerImage OwnerEvents
open CollectSequence (bind refused)
open PlacementSlotResult (store)
variable {s t : SvmState} {p held code before : Ptr} {n : UInt32}

def allowed (s : SvmState) (p held : Ptr) :=
  held.toNat ≤ (s.readU64 (p+84)).toNat ∧ 0 < (s.readU32 (p+92)).toNat

def written (s : SvmState) (p held : Ptr) :=
  store s p (s.readU64 (p+84)-held) ((s.readU32 (p+92)).toUInt64-1)

theorem decrement (pos : 0 < n.toNat) :
    (n.toUInt64-1).toNat+1 = n.toNat ∧ (n.toUInt64-1).toNat < 2^32 := by
  have bound := n.toNat_lt
  have fit : (1:Ptr).toNat ≤ n.toUInt64.toNat := by rw [UInt32.toNat_toUInt64];exact pos
  rw [u64_sub_toNat_noWrap fit,UInt64.toNat_one,UInt32.toNat_toUInt64]
  omega

theorem count (pos : 0 < n.toNat) :
    RestingCalc.count n false true s = .ok (n.toUInt64-1) s := by
  obtain ⟨eq,small⟩ := decrement pos
  exact RestingSlot.adjusted.mpr ⟨pos,eq,small,rfl⟩

theorem release (le : held.toNat ≤ before.toNat) :
    RestingCalc.move before held 0 6013 s = .ok (before-held) s := by
  refine RestingSlot.change.mpr ⟨le,?_,rfl⟩
  rw [u64_sub_toNat_noWrap le,UInt64.toNat_zero,Nat.add_zero,Nat.sub_add_cancel le]

/-- The count check cannot mask an insufficient reservation. Releasing
zero still closes exactly one entry, even at the maximum count. -/
theorem run (s : SvmState) (p held : Ptr) :
    CancelSlot.change p held s =
      if held.toNat ≤ (s.readU64 (p+84)).toNat then
        if 0 < (s.readU32 (p+92)).toNat then .ok () (written s p held) else .err 6010 s
      else .err 6013 s := by
  rw [CancelSlot.change,bind (RouteRule.wordLoad ..)]
  split
  · next yes =>
    rw [bind (release yes),bind (RouteRule.intLoad ..)]
    split
    · next pos => rw [bind (count pos)];rfl
    · next no =>
      have zero : s.readU32 (p+92) = 0 := UInt32.toNat_inj.mp (by rw [UInt32.toNat_zero];omega)
      rw [zero,refused (show RestingCalc.count 0 false true s = .err 6010 s by rfl)]
  · next no =>
    have bad : ¬held ≤ s.readU64 (p+84) := mt UInt64.le_iff_toNat_le.mp no
    rw [refused (show RestingCalc.move (s.readU64 (p+84)) held 0 6013 s = .err 6013 s by
      rw [RestingCalc.move,decide_eq_false bad];rfl)]

theorem result :
    CancelSlot.change p held s = .ok () t ↔ allowed s p held ∧ t = written s p held := by
  rw [run,allowed]
  split
  · split <;> grind
  · grind

theorem refusal :
    CancelSlot.change p held s = .err code t ↔
      ((held.toNat > (s.readU64 (p+84)).toNat ∧ code = 6013) ∨
       (held.toNat ≤ (s.readU64 (p+84)).toNat ∧ (s.readU32 (p+92)).toNat = 0 ∧ code = 6010)) ∧
      t = s := by
  rw [run]
  split
  · split <;> grind
  · grind

theorem admitted :
    (∃ t, CancelSlot.change p held s = .ok () t) ↔ allowed s p held := by
  simp [result]

structure Effect (s t : SvmState) (p held : Ptr) : Prop where
  released : (t.readU64 (p+84)).toNat + held.toNat = (s.readU64 (p+84)).toNat
  count : (t.readU32 (p+92)).toNat + 1 = (s.readU32 (p+92)).toNat
  generation : t.readU64 (p+76) = s.readU64 (p+76)
  trace : traceOf t = traceOf s
  level : t.stackSp = s.stackSp
  keep : ∀ z : Ptr, z.toNat < p.toNat+84 ∨ p.toNat+96 ≤ z.toNat → t.mem z = s.mem z

theorem stored (room : p.toNat+96 ≤ 2^64) (ok : CancelSlot.change p held s = .ok () t) :
    Effect s t p held := by
  obtain ⟨⟨le,pos⟩,rfl⟩ := result.mp ok
  have a : (p+84).toNat = p.toNat+84 := u64_add_ofNat_toNat_noWrap (k:=84) (by omega)
  have b : (p+92).toNat = p.toNat+92 := u64_add_ofNat_toNat_noWrap (k:=92) (by omega)
  have c : (p+76).toNat = p.toNat+76 := u64_add_ofNat_toNat_noWrap (k:=76) (by omega)
  obtain ⟨eq,small⟩ := decrement pos
  have same (z : Ptr) (away : z.toNat < p.toNat+84 ∨ p.toNat+96 ≤ z.toNat) :
      (written s p held).mem z = s.mem z := by
    rw [written,store,MemBytes.writeU32_mem_outside _ _ _ _ (by omega) (by omega),
      MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)]
  refine ⟨?_,?_,MemBytes.readU64_of_mem_eq (by omega) (fun z ge lt => same z (by omega)),rfl,rfl,same⟩
  · rw [written,store,MemBytes.readU64_writeU32_disj _ _ _ _ (by omega) (by omega) (by omega),
      MemBytes.readU64_writeU64_self,u64_sub_toNat_noWrap le,Nat.sub_add_cancel le]
  · rw [written,store,MemBytes.readU32_writeU32_self,UInt64.toNat_toUInt32,Nat.mod_eq_of_lt small,eq]

end Program.CancelSlotResult

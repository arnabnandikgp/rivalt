import CollectSearch

namespace Program.CollectMask
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch

/-! The last check considers all remaining accounts, including an
empty list and the full 64-account case where the shift would wrap. -/
def mask (n : UInt64) : UInt64 :=
  if n == 64 then 0xffffffffffffffff else (1 <<< n) - 1

theorem value (n : UInt64) (cap : n.toNat ≤ 64) :
    (mask n).toNat = 2^n.toNat - 1 := by
  by_cases hi : n = 64
  · subst n;decide
  · have small : n.toNat < 64 := by
      rw [← UInt64.toNat_inj,show (64:UInt64).toNat = 64 by rfl] at hi
      omega
    have power : 2^n.toNat < 2^64 := Nat.pow_lt_pow_right (by decide) small
    have positive : 0 < 2^n.toNat := Nat.pow_pos (by decide)
    have shifted : ((1:UInt64) <<< n).toNat = 2^n.toNat := by
      rw [UInt64.toNat_shiftLeft,Nat.mod_eq_of_lt small,Nat.shiftLeft_eq,
        show (1:UInt64).toNat = 1 by rfl,Nat.one_mul,Nat.mod_eq_of_lt power]
    simp only [mask,beq_iff_eq,ite_eq_right hi]
    rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr
      (by rw [shifted,show (1:UInt64).toNat = 1 by rfl];omega)),shifted]
    rfl

theorem allBits (n used : UInt64) (cap : n.toNat ≤ 64) :
    used = mask n ↔ ∀ j, used.toNat.testBit j = true ↔ j < n.toNat := by
  rw [← UInt64.toNat_inj,value n cap]
  constructor
  · intro eq j;rw [eq,Nat.testBit_two_pow_sub_one];simp
  · intro bits
    apply Nat.eq_of_testBit_eq
    intro j
    rw [Bool.eq_iff_iff,Nat.testBit_two_pow_sub_one,bits]
    simp

theorem checked (s : SvmState) (ctx : Ptr) (cap : (s.readU64 (ctx+24)).toNat ≤ 64)
    (t : SvmState) :
    Collect.finish ctx s = .ok () t ↔
      (∀ j, (s.readU64 (ctx+32)).toNat.testBit j = true ↔ j < (s.readU64 (ctx+24)).toNat) ∧ t = s := by
  rw [← allBits _ _ cap]
  simp [Collect.finish,mask,bind_ok_iff,require_ok_iff]
  grind

def Tracked (bits : Ptr) (xs : List Raw) (used : List Key) : Prop :=
  ∀ j, bits.toNat.testBit j = true ↔ ∃ x, xs[j]? = some x ∧ x.account.key ∈ used

theorem complete {s : SvmState} {ctx : Ptr} {xs : List Raw} {used : List Key}
    (size : (s.readU64 (ctx+24)).toNat = xs.length) (cap : xs.length ≤ 64)
    (unique : (xs.map (·.account.key)).Nodup)
    (known : ∀ k ∈ used, ∃ a ∈ xs, a.account.key = k)
    (tracked : Tracked (s.readU64 (ctx+32)) xs used) (t : SvmState) :
    Collect.finish ctx s = .ok () t ↔ Cross.accountSet xs used = true ∧ t = s := by
  rw [checked _ _ (by omega),size,Cross.exactSet]
  suffices h : (∀ j, (s.readU64 (ctx+32)).toNat.testBit j = true ↔ j < xs.length) ↔
      ∀ k, k ∈ used ↔ ∃ a ∈ xs, a.account.key = k by
    rw [h,and_iff_right unique]
  constructor
  · intro cover k
    refine ⟨known k,?_⟩
    rintro ⟨a,mem,rfl⟩
    obtain ⟨i,lt,rfl⟩ := List.mem_iff_getElem.mp mem
    obtain ⟨x,atIndex,usedKey⟩ := (tracked i).mp ((cover i).mpr lt)
    rw [List.getElem?_eq_getElem lt] at atIndex
    exact (Option.some.inj atIndex).symm ▸ usedKey
  · intro cover i
    rw [tracked]
    constructor
    · rintro ⟨x,atIndex,_⟩
      exact (List.getElem?_eq_some_iff.mp atIndex).choose
    · intro lt
      exact ⟨xs[i],List.getElem?_eq_getElem lt,
        (cover _).mpr ⟨_,List.getElem_mem lt,rfl⟩⟩

end Program.CollectMask

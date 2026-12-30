import PlaceIndex

namespace Program.PlaceVector
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlaceIndex (Last count start)
open CollectSequence (bind)
variable {s t : SvmState} {ma : Raw} {p target i : Ptr} {packed : Bool}

def Selected (ma : Raw) (wanted i : Nat) :=
  count ma ≤ 16 ∧ Last ma wanted (count ma) i ∧ (i < 16 ∨ count ma < 16)

def Ready (ma : Raw) (packed : Bool) :=
  byte ma 78 = (if packed then 0 else 1) ∧ count ma ≤ 16 ∧
    word ma (start (count ma)) = 0

theorem selection {wanted j : Nat} (ok : Selected ma wanted j) :
    (j = 16 ∧ count ma < 16 ∧ ∀ k, k < count ma → PlaceIndex.market ma k ≠ wanted) ∨
    (j < count ma ∧ PlaceIndex.market ma j = wanted) := by
  obtain ⟨_,(⟨same,all⟩|⟨lt,hit,_⟩),cap⟩ := ok
  · exact .inl ⟨same,by omega,all⟩
  · exact .inr ⟨lt,hit⟩

variable (im : BytesAt s p ma.data) (len : ma.data.length = 1698)
include im len

theorem countAt : (s.readU32 (p+150)).toUInt64.toNat = count ma := by
  rw [UInt32.toNat_toUInt64]
  exact read32 im 150 (by omega)

theorem locate : PlacePosition.locate p target s = .ok i t ↔
    Selected ma target.toNat i.toNat ∧ t = s := by
  rw [PlacePosition.locate,bind (RouteRule.intLoad ..)]
  have countEq := countAt im len
  simp only [bind_ok_iff,OwnerContext.one,require_ok_iff,decide_eq_true_eq,
    Bool.or_eq_true,UInt64.le_iff_toNat_le,UInt64.lt_iff_toNat_lt,
    show (16:Ptr).toNat = 16 by rfl,countEq,pure_ok_iff]
  constructor
  · rintro ⟨u,⟨cap,same⟩,idx,v,find,w,⟨ok,h⟩,eq,endAt⟩
    subst u idx
    obtain ⟨last,b⟩ := (PlaceIndex.search im len (by omega)).mp find
    rw [countEq] at last
    exact ⟨⟨cap,last,ok⟩,endAt.trans (h.trans b)⟩
  · rintro ⟨⟨cap,last,ok⟩,same⟩
    refine ⟨s,⟨cap,rfl⟩,i,s,?_,s,⟨ok,rfl⟩,rfl,same⟩
    exact (PlaceIndex.search im len (by omega)).mpr ⟨by rw [countEq];exact last,rfl⟩

theorem session (n : Ptr) (equal : n.toNat = count ma) (small : count ma ≤ 16) :
    loadU64 (p+154+n*96) 0 s = .ok (word ma (start (count ma))) s := by
  rw [PlaceIndex.address,equal]
  have value : s.readU64 (PackedBytes.atOffset p (start (count ma))) =
      word ma (start (count ma)) := OwnerRead.wordAt im _ (by unfold start;omega)
  rw [loadU64_ok_iff,UInt64.add_zero,value]
  exact ⟨rfl,rfl⟩

theorem ready : PlacePosition.ready p packed s = .ok () t ↔ Ready ma packed ∧ t = s := by
  have mode : loadU8 p 78 s = .ok (byte ma 78) s := by
    have eq : s.readU8 (p+78) = byte ma 78 := AccountImage.asByte im 78 (by omega)
    rw [← eq];rfl
  have decoded := countAt im len
  rw [PlacePosition.ready,bind mode,bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,beq_iff_eq]
  constructor
  · rintro ⟨u,⟨yes,same⟩,op⟩
    subst u
    rw [bind (RouteRule.intLoad ..),bind_ok_iff,OwnerContext.one] at op
    simp only [Owner.check,require_ok_iff,decide_eq_true_eq,UInt64.le_iff_toNat_le,decoded,
      show (16:Ptr).toNat = 16 by rfl] at op
    obtain ⟨v,⟨cap,b⟩,tail⟩ := op
    subst v
    rw [bind (session im len _ decoded cap),require_ok_iff,beq_iff_eq] at tail
    exact ⟨⟨yes,cap,tail.1⟩,tail.2⟩
  · rintro ⟨⟨yes,cap,free⟩,same⟩
    refine ⟨s,⟨yes,rfl⟩,?_⟩
    rw [bind (RouteRule.intLoad ..),bind_ok_iff,OwnerContext.one]
    refine ⟨s,?_,?_⟩
    · rw [Owner.check,require_ok_iff,decide_eq_true_eq,UInt64.le_iff_toNat_le,decoded]
      exact ⟨cap,rfl⟩
    rw [bind (session im len _ decoded cap),require_ok_iff,beq_iff_eq]
    exact ⟨free,same⟩

end Program.PlaceVector

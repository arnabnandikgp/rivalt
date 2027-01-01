import PackedBlank

namespace Program.PackedChoice
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PackedBytes (atOffset)
open PackedRule (offset codec terms orderId belongs)
variable {s t : SvmState} {p i id out : Ptr} {live create : Bool} {page : Raw} {j : Nat}

def status (page : Raw) (j : Nat) := byte page (terms page j+56)

def Current (page : Raw) (j : Nat) (live : Bool) :=
  1 ≤ status page j ∧ status page j ≤ 4 ∧ (status page j == 1) = live

def Permitted (page : Raw) (j : Nat) (id : Ptr) (create : Bool) :=
  if create then status page j ≠ 1 ∧ (orderId page j).toNat < id.toNat
  else orderId page j = id

def result (p : Ptr) (page : Raw) (j : Nat) (create : Bool) :=
  if create then (0:Ptr) else atOffset p (terms page j)

theorem choose (im : BytesAt s p page.data) (len : page.data.length = 6349)
    (idx : j < 16) (readable : codec page j) :
    PackedPick.choose (atOffset p (offset j)) (atOffset p (terms page j)) id live create s =
      .ok out t ↔ Current page j live ∧ Permitted page j id create ∧
        out = result p page j create ∧ t = s := by
  have hi : offset j+390 ≤ page.data.length := by unfold offset;omega
  have wide : terms page j+57 ≤ page.data.length := by
    have count := readable.2.2.2.2.2
    unfold terms;omega
  have st : loadU8 (atOffset p (terms page j)) 56 s = .ok (status page j) s := by
    have eq : s.readU8 (atOffset p (terms page j)+56) = status page j :=
      PackedBytes.one im _ 56 wide
    rw [← eq];rfl
  have prior : loadU64 (atOffset p (offset j)) 42 s = .ok (orderId page j) s := by
    have eq : s.readU64 (atOffset p (offset j)+42) = orderId page j :=
      PackedBytes.eight im _ 42 (by change offset j+42+8 ≤ _;omega)
    rw [← eq];rfl
  rw [PackedPick.choose,bind st,bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,Current,and_assoc]
  constructor
  · rintro ⟨u,a,b,c,hu,rest⟩
    subst u
    rw [bind prior] at rest
    refine ⟨a,b,c,?_⟩
    cases create <;>
      simp only [Permitted,result,Bool.false_eq_true,ite_true,ite_false,bind_ok_iff,
        OwnerContext.one,require_ok_iff,bne_iff_ne,beq_iff_eq,decide_eq_true_eq,
        UInt64.lt_iff_toNat_lt,pure_ok_iff] at rest ⊢ <;> grind
  · rintro ⟨a,b,c,other⟩
    refine ⟨s,a,b,c,rfl,?_⟩
    rw [bind prior]
    cases create <;>
      simp only [Permitted,result,Bool.false_eq_true,ite_true,ite_false,bind_ok_iff,
        OwnerContext.one,require_ok_iff,bne_iff_ne,beq_iff_eq,decide_eq_true_eq,
        UInt64.lt_iff_toNat_lt,pure_ok_iff] at other ⊢ <;> grind

end Program.PackedChoice

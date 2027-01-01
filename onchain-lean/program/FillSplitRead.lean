import FillIntentPrice
import FillSplit

namespace Program.FillSplitRead
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open CollectSequence (bind)
open PackedBytes (atOffset)
variable {s t : SvmState} {p n a b c x y z : Ptr} {msg : Bytes}
variable {explicit : Bool}

open FillIntentRows (count Shape)

def lots (msg : Bytes) (i : Nat) (explicit : Bool) (q : Ptr) :=
  RestingRows.lots msg i = (if explicit then q.toNat else 0)

def matchesAt (msg : Bytes) (explicit : Bool) (a b c : Ptr) :=
  (count msg = 1 ∧ lots msg 116 explicit a ∧ b = 0 ∧ c = 0) ∨
  (count msg = 2 ∧ lots msg 116 explicit a ∧ lots msg 160 explicit b ∧ c = 0) ∨
  (count msg = 3 ∧ lots msg 116 explicit a ∧ lots msg 160 explicit b ∧ lots msg 204 explicit c)

theorem field (im : BytesAt s p msg) (i : Nat) (ok : i+44 ≤ msg.length) (q : Ptr)
    (explicit : Bool) :
    FillCandidate.signed (atOffset p i) explicit q s =
      .ok (s.readU64 (atOffset p i+36) == (if explicit then q else 0)) s ∧
    ((s.readU64 (atOffset p i+36) == (if explicit then q else 0)) = true ↔
       lots msg i explicit q) := by
  have read : (s.readU64 (atOffset p i+36)).toNat = RestingRows.lots msg i :=
    RestingFields.word im i 36 (by change i+36+8 ≤ _;omega)
  exact ⟨rfl,by cases explicit <;> simp [lots,← UInt64.toNat_inj,read]⟩

theorem checked (im : BytesAt s p msg) (fmt : Shape msg) (num : n.toNat = count msg) :
    FillSplit.bound p n explicit a b c s = .ok true t ↔ matchesAt msg explicit a b c ∧ t = s := by
  have hi := fmt.1
  have one : n = 1 ↔ count msg = 1 := by rw [← UInt64.toNat_inj,num];rfl
  have two : n = 2 ↔ count msg = 2 := by rw [← UInt64.toNat_inj,num];rfl
  have three : n = 3 ↔ count msg = 3 := by rw [← UInt64.toNat_inj,num];rfl
  unfold FillSplit.bound matchesAt
  rw [show p+116 = atOffset p 116 by rfl,show p+160 = atOffset p 160 by rfl,
    show p+204 = atOffset p 204 by rfl]
  have first (fit : 1 ≤ count msg) := field im 116 (by omega) a explicit
  have second (fit : 2 ≤ count msg) := field im 160 (by omega) b explicit
  have third (fit : 3 ≤ count msg) := field im 204 (by omega) c explicit
  by_cases x : n = 1
  · have amount := one.mp x
    have h := first (by omega)
    rw [beq_iff_eq.mpr x,ite_eq_left rfl,bind h.1,pure_ok_iff,eq_comm (a:=true)]
    simp only [Bool.and_eq_true,h.2,beq_iff_eq,one.mp x,and_assoc]
    simp [and_assoc]
  rw [beq_eq_false_iff_ne.mpr x,ite_eq_right (by decide)]
  by_cases y : n = 2
  · have amount := two.mp y
    have h := first (by omega)
    have k := second (by omega)
    rw [beq_iff_eq.mpr y,ite_eq_left rfl,bind h.1,bind k.1,pure_ok_iff,eq_comm (a:=true)]
    simp only [Bool.and_eq_true,h.2,k.2,beq_iff_eq,two.mp y,and_assoc]
    simp [and_assoc]
  rw [beq_eq_false_iff_ne.mpr y,ite_eq_right (by decide)]
  by_cases z : n = 3
  · have amount := three.mp z
    have h := first (by omega)
    have k := second (by omega)
    have l := third (by omega)
    rw [beq_iff_eq.mpr z,ite_eq_left rfl,bind h.1,bind k.1,bind l.1,pure_ok_iff,eq_comm (a:=true)]
    simp only [Bool.and_eq_true,h.2,k.2,l.2,three.mp z,and_assoc]
    simp [and_assoc]
  rw [beq_eq_false_iff_ne.mpr z,ite_eq_right (by decide)]
  simp [pure_ok_iff,mt one.mpr x,mt two.mpr y,mt three.mpr z]

end Program.FillSplitRead

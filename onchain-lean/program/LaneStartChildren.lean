import LaneStartDebit

namespace Program.LaneStartChildren
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneStartDebit
open LaneEndWire
open LaneEndCounter (fits next)
variable {s t u : SvmState} {m p n : Ptr} {ma pos : Raw}

/-- After the funded transfer, the child counter advances before the
margin revision. The latter can still fail after both provisional writes. -/
def count (a : Raw) := read a.data 99 2
def parent (a : Raw) := set a 99 2 (count a+1)

def finish (m : Ptr) : SolanaM Unit := do
  let children ← loadU16 m 99
  SolanaM.require (children < 65535) 6011
  storeU16 m 99 (children+1)
  Owner.bump m 101

theorem raw :
    finish m t = if (t.readU16 (m+99)).toNat < 65535 then
      Owner.bump m 101 (t.writeU16 (m+99) (t.readU16 (m+99)+1))
    else .err 6011 t := by
  simp only [finish,Bind.bind,SolanaM.bind,loadU16,rawLoadU16,SolanaM.require,
    decide_eq_true_eq,UInt16.lt_iff_toNat_lt,show (65535 : UInt16).toNat = 65535 by rfl]
  by_cases ok : (t.readU16 (m+99)).toNat < 65535 <;> simp only [ok,ite_true,ite_false] <;> rfl

theorem leveled (ms : ma.data.length = 1698) : (parent ma).data.length = 1698 :=
  (LaneEndField.len (by omega)).trans ms

theorem revision (ms : ma.data.length = 1698) :
    read (parent ma).data 101 8 = read ma.data 101 8 :=
  LaneEndField.same (by omega) (.inr (by decide))

def staged (t : SvmState) (m : Ptr) := t.writeU16 (m+99) (t.readU16 (m+99)+1)

variable (im : OwnerDual.Both s t m p ma.data pos.data) (ms : ma.data.length = 1698)
include im ms

theorem written (enough : count ma+1 < 2^16) :
    OwnerDual.Both s (staged t m) m p (parent ma).data pos.data := by
  have v : (t.readU16 (m+99)).toNat = count ma := OwnerRead.read16 im.left 99 (by omega)
  have val : (t.readU16 (m+99)+1).toNat = count ma+1 := by
    rw [UInt16.toNat_add,v,UInt16.toNat_one,Nat.mod_eq_of_lt enough]
  have put := OwnerDual.half im.left 99 (t.readU16 (m+99)+1) (by omega)
  rw [val] at put
  exact OwnerDual.leftStep im put ((leveled ms).trans ms.symm)

theorem receipt :
    (count ma+1 < 2^16 ∧ fits ma 101 ∧ ∃ u, finish m t = .ok () u ∧
      OwnerDual.Both s u m p (next (parent ma) 101).data pos.data) ∨
    (2^16 ≤ count ma+1 ∧ finish m t = .err 6011 t) ∨
    (count ma+1 < 2^16 ∧ ¬fits ma 101 ∧ finish m t = .err 6010 (staged t m) ∧
      OwnerDual.Both s (staged t m) m p (parent ma).data pos.data) := by
  have v : (t.readU16 (m+99)).toNat = count ma := OwnerRead.read16 im.left 99 (by omega)
  rw [raw,v]
  by_cases enough : count ma < 65535
  · rw [ite_eq_left enough]
    have wr := written im ms (by omega)
    have atParent : LaneEndFrame.At (staged t m) m 1698 (parent ma) := ⟨wr.left,leveled ms⟩
    have same : fits (parent ma) 101 ↔ fits ma 101 := by rw [fits,revision ms,fits]
    rcases LaneEndCounter.bump (i:=101) atParent (by decide) with
      ⟨room,u,hit,update⟩ | ⟨full,no⟩
    · exact .inl ⟨by omega,same.mp room,u,hit,OwnerDual.leftStep wr update
        ((LaneEndCounter.size atParent (by decide)).trans (leveled ms).symm)⟩
    · exact .inr (.inr ⟨by omega,mt same.mpr full,no,wr⟩)
  · exact .inr (.inl ⟨by omega,ite_eq_right enough⟩)

end Program.LaneStartChildren

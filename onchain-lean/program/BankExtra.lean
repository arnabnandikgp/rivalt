import BankChildTrace

namespace Program.BankExtra
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankPair BankWire
variable {s t : SvmState} {p len : Ptr} {a d : SerializedAccSpec}
    {r : Runtime} {now : RiskWire.Clock} {m o : Raw}

open BankTrace OwnerEvents

def Denied (program : SolanaM Unit) :=
  ∀ state, ∃ code u, program state = .err code u ∧ traceOf u = traceOf state

theorem thenDenied {α : Type} {op : SolanaM α} {rest : α → SolanaM Unit}
    (before : Silent op) (after : ∀ x, Denied (rest x)) : Denied (op >>= rest) := by
  intro state
  have quiet := before state
  simp only [Bind.bind,SolanaM.bind]
  cases h : op state with
  | err code u =>
    rw [h] at quiet
    exact ⟨code,u,rfl,quiet⟩
  | ok x t =>
    rw [h] at quiet
    obtain ⟨code,u,step,eq⟩ := after x t
    exact ⟨code,u,step,eq.trans quiet⟩

def two (tag : Ptr) := tag = 0x65c98451b3bd65eb ∨ tag = 0xb580eb6c4c2e1ef2

theorem child (ma other ix pid tag n : Ptr) (pair : two tag) :
    Denied (OwnerRoutes.child ma other ix pid tag n) := by
  have bad : tag ≠ 0xaa4ea730f1878f3b ∧ tag ≠ 0xbbe8ba5283778020 := by
    rcases pair with rfl | rfl <;> decide
  unfold OwnerRoutes.child
  apply thenDenied (BankChildTrace.position _ _ _)
  intro
  apply thenDenied (BankChildTrace.arguments _ _ _)
  intro
  apply thenDenied (BankChildTrace.leg _)
  intro
  intro state
  simp only [beq_iff_eq, bad.1,ite_false,show (tag == 0xbbe8ba5283778020) = false from
    beq_eq_false_iff_ne.mpr bad.2,Bool.and_false]
  exact ⟨_,state,rfl,rfl⟩

theorem route (o ma other ix pid tag n : Ptr) (pair : two tag) :
    Denied (OwnerRoutes.select o ma other ix pid tag n) := by
  have bad : tag ≠ 0x286f73997f1625a5 ∧ tag ≠ 0x5a17523f48bfdf74 := by
    rcases pair with rfl | rfl <;> decide
  simp only [OwnerRoutes.select,beq_iff_eq,bad.1,bad.2,ite_false]
  apply thenDenied (BankChecks.margin _ _ _ _)
  exact fun _ => child _ _ _ _ _ _ pair

end Program.BankExtra

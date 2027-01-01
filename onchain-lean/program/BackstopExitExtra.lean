import BackstopExitRoute

namespace Program.BackstopExitExtra
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open BackstopExitRule
variable {f : Fixed}
open BackstopExitHeader (Slots slots Images)
open StartInput (Input)
variable {q : Slots}
open BackstopExitRoute (finish)
variable {n : Ptr}

theorem none (p n : Ptr) (s : SvmState) :
    BackstopExit.extra p n s ≠ .ok () t := by
  intro ok
  rw [BackstopExit.extra] at ok
  split at ok
  · cases ok
  · obtain ⟨q,u,_,rest⟩ := (bind_ok_iff ..).mp ok
    obtain ⟨_,v,_,rest⟩ := (bind_ok_iff ..).mp rest
    obtain ⟨_,w,_,last⟩ := (bind_ok_iff ..).mp rest
    exact none q (n-1) w last
termination_by n.toNat
decreasing_by
  have h : n ≠ 0 := by assumption
  have nz : n.toNat ≠ 0 := fun e => h (UInt64.toNat_inj.mp (by rw [e];rfl))
  have one : (1 : UInt64).toNat = 1 := rfl
  rw [UInt64.toNat_sub_of_le,one]
  · omega
  · exact UInt64.le_iff_toNat_le.mpr (by rw [one];omega)

theorem exactCount : finish q n s = .ok () t ↔
    n = 3 ∧ BackstopExit.request q.m q.c s = .ok () t := by
  by_cases eq : n = 3
  · simp only [finish,beq_iff_eq,ite_eq_left eq,and_iff_right eq]
  · simp only [finish,beq_iff_eq,ite_eq_right eq]
    simp only [eq,false_and,iff_false,bind_ok_iff]
    rintro ⟨_,u,_,ok⟩
    exact none _ _ _ ok

end Program.BackstopExitExtra

import BankActiveChecks

namespace Program.BankActiveLane
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open Governance OwnerEvents BankWire BankAuthority BankTable BankActivePost
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {keys : Nat → Key} {i j n : Nat}
open BankActiveInput GovernInput GovernCheck
variable {used : Nat} {w : SvmState}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m code : Ptr}
open ActivateLaneKey

theorem inspection {budget : Bool} (ok : ActivateLane.inspect p pid (buf s) budget (start s) = .ok () t) :
    Checked s p pid (if budget then 76 else 69) ∧ t = named s budget := by
  cases budget <;> simp only [ActivateLane.inspect,Bool.false_eq_true,ite_false,ite_true,
    bind_ok_iff,OwnerContext.one] at ok
  · obtain ⟨z,header,last⟩ := ok
    obtain ⟨checked,eq⟩ := BankObserved.header header
    subst z
    cases last
    exact ⟨⟨checked.marker,checked.owner,checked.size⟩,rfl⟩
  · obtain ⟨z,header,u,first,last⟩ := ok
    obtain ⟨checked,eq⟩ := BankObserved.header header
    subst z
    cases first
    cases last
    exact ⟨⟨checked.marker,checked.owner,checked.size⟩,rfl⟩

theorem lane {budget : Bool} (room : 112 ≤ s.stackSp.toNat)
    (ok : Activate.lane m p pid budget s = .ok () t) :
    Checked s p pid (if budget then 76 else 69) ∧ Frame s t 112 := by
  have alloc : stackAlloc 112 s = .ok (buf s) (start s) := rfl
  rw [ActivateLane.parts] at ok
  simp only [bind_ok_iff,OwnerContext.one,alloc,requireKeyEq_ok_iff,SvmStep.ok.injEq] at ok
  obtain ⟨_,_,⟨rfl,rfl⟩,u,pre,v,⟨_,eq⟩,w,call,last⟩ := ok
  obtain ⟨header,same⟩ := inspection pre
  subst v u
  have stop : t = w := by
    cases budget <;> simp [ActivateLane.limit,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,
      loadU16,rawLoadU16,require_ok_iff] at last <;> grind
  subst t
  have quiet : traceOf (args s m p budget) = traceOf s := by cases budget <;> rfl
  exact ⟨header,BankScratch.finish (q := p) (pid := pid) (count := 4) (off := 80)
    (written room m p budget) (level room) (by decide) quiet call⟩

end Program.BankActiveLane

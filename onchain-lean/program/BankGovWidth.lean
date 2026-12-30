import BankRisk
import BankTripleReceipt

namespace Program.BankGovWidth
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority
open BankWidth GovernContract
variable {g c d m a u x y z : Raw} {ix event : Bytes}

/-! These width and metadata results follow from the output contract
for a successful call. No post-state framing is assumed. -/
theorem four (rule : Contract e ix [g,c,d,a] ([g,c,d,x],[])) : Fixed a x := by
  obtain ⟨_,_,_,recA,_,_,_,eq⟩ := rule
  have size := recA.2.2.1
  cases eq
  exact ⟨(overwrite _ _ 79 (by simp [width,size])).1,_,rfl⟩

theorem five (rule : Contract e ix [g,c,d,m,u] ([g,c,d,x,y],[])) : Fixed m x ∧ Fixed u y := by
  obtain ⟨_,pair,change⟩ := rule
  have ms := pair.2.2.2.2.1.2.2.1
  have us := pair.2.2.2.2.2.2.2.1
  rcases change with ⟨_,_,_,_,_,_,eq⟩ | ⟨_,_,_,_,_,_,_,_,_,_,eq⟩
  · cases eq
    exact ⟨⟨rfl,_,rfl⟩,⟨(overwrite _ _ 42 (by simp [width,us])).1,_,rfl⟩⟩
  · cases eq
    exact ⟨⟨(overwrite _ _ 47 (by simp [asBytes,width,ms])).1,_,rfl⟩,
      ⟨length64 _ 42 _ (by omega),_,rfl⟩⟩

theorem six (rule : Contract e ix [g,c,d,m,u,a] ([g,c,d,x,y,z],[event])) :
    Fixed m x ∧ Fixed u y ∧ Fixed a z := by
  obtain ⟨_,pair,_,_,recA,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,l,_,_,_,eq⟩ := rule
  have ms := pair.2.2.2.2.1.2.2.1
  have us := pair.2.2.2.2.2.2.2.1
  have asz := recA.2.2.1
  cases eq
  have first := length64 a.data 169 l (by omega)
  refine ⟨⟨(overwrite _ _ 81 (by simp [width,ms])).1,_,rfl⟩,
    ⟨length64 _ 42 _ (by omega),_,rfl⟩,⟨?_,_,rfl⟩⟩
  rw [length64 _ 230 _ (by rw [(overwrite _ _ 179 (by rw [first,width];omega)).1,first];omega),
    (overwrite _ _ 179 (by rw [first,width];omega)).1,first]

end Program.BankGovWidth

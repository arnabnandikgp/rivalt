import BankGovernPost

namespace Program.BankRevisionRule
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority
open BankRetain BankRegion BankWidth OwnerEvents
variable {x y z : Raw} {event : Bytes} {writes : Nat → Prop}
open BankGovern

theorem change {g c d m u a : Raw} {ix : Bytes} {logs : List Bytes}
    (rule : GovernContract.Contract e ix [g,c,d,m,u,a] ([g,c,d,x,y,z],logs)) :
    ∃ ev, logs = [ev] ∧ revise e.clock.slot m u a (OwnerMove.amount ix) (read ix 16 2) =
      some ⟨x,y,z,ev⟩ := by
  obtain ⟨_,_,_,_,_,_,_,_,_,_,l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,n,q,hn,hq,eq⟩ := rule
  cases eq
  exact ⟨_,rfl,maintenance.mpr ⟨l1,l2,l3,l4,l5,l6,l7,l8,l9,l10,n,q,hn,hq,rfl⟩⟩

end Program.BankRevisionRule

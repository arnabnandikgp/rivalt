import BankBody

namespace Program.BankAdminBody
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open GovernInput BankTable
variable {u v : SvmState} {q pid width tag code : Ptr} {used : Nat} {e : Governance.Env}
open BankObserved
open OwnerScratch OwnerEvents GovernLookup
open BankParents
open BankBody BankAdminCount

theorem risk {d m : Ptr} (ok : Govern.risk d m q pid s = .ok () t) :
    Checked s q pid 243 := by
  rw [GovernRisk.parts,bind_ok_iff] at ok
  obtain ⟨⟨⟩,_,inspect,_⟩ := ok
  rw [GovernRisk.inspect,bind_ok_iff] at inspect
  obtain ⟨⟨⟩,_,first,_⟩ := inspect
  exact (BankObserved.header first).1

variable (h : BankObserved.Input s p xs len)
include h

theorem role (count : xs.length = 4) (ok : Govern.entry p s = .ok () t) :
    Body xs (receiver s p xs len) := by
  by_cases form : roleForm s p xs len
  case neg => rw [badRole h.wire count form] at ok;contradiction
  obtain ⟨wide,tag⟩ := form
  rw [roleEntry h.wire wide count tag] at ok
  cases auth : root p xs len s with
  | err => rw [auth] at ok;contradiction
  | ok val u =>
    cases val
    rw [auth] at ok
    simp only [GovernRole.splitRole,GovernAccess.parts,bind_ok_iff,OwnerContext.one] at ok
    obtain ⟨_,⟨_,first,_⟩,_⟩ := ok
    obtain ⟨root,f⟩ := authority h (by omega) auth
    exact ⟨root,.inl ⟨count,BankDescriptor.passed h (by omega) f (BankObserved.owned first).1⟩⟩

theorem maintenance (count : xs.length = 6) (ok : Govern.entry p s = .ok () t) :
    Body xs (receiver s p xs len) := by
  by_cases form : revisionForm s p xs len
  case neg => rw [badRevision h.wire count form] at ok;contradiction
  obtain ⟨wide,tag⟩ := form
  rw [revisionEntry h.wire wide count tag] at ok
  simp only [GovernRoute.six,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,auth,v,terms,_,active,_,snap,_⟩ := ok
  have same : ∀ z, Govern.live (data p xs 4) v = .ok () z → z = v := by
    intro z pass
    simp [Govern.live,bind_ok_iff,require_ok_iff] at pass
    exact pass.2
  obtain rfl := same _ active
  obtain ⟨root,f⟩ := authority h (by omega) auth
  obtain ⟨pair,g⟩ := market h (by omega) f terms
  exact ⟨root,.inr ⟨pair,.inr ⟨count,BankDescriptor.passed h (by omega) g (risk snap)⟩⟩⟩

theorem required (ok : Govern.entry p s = .ok () t) : Body xs (receiver s p xs len) := by
  by_cases a : xs.length = 4
  · exact role h a ok
  by_cases b : xs.length = 5
  · exact BankBody.five h b ok
  by_cases c : xs.length = 6
  · exact maintenance h c ok
  rw [other h.wire a b c] at ok
  contradiction

end Program.BankAdminBody

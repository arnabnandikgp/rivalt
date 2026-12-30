import BankRetain
import BankGovWidth

namespace Program.BankWindows
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority
open BankRetain BankRegion BankWidth OwnerEvents
variable {x y z : Raw} {event : Bytes} {writes : Nat → Prop}

abbrev targets (count i : Nat) := 3 ≤ i ∧ i < count

theorem avoid {k : Ptr} (hi : i < xs.length) (hit : writes i)
    (fixed : Fixed (row s p xs i) x)
    (away : ∀ j, j < xs.length → writes j →
      ¬inSpanNat (data p xs j) (descriptor xs j).dataLen.toNat k) :
    ¬inSpanNat (data p xs i) x.data.length k := by
  rw [fixed.1.trans BankTable.size]
  exact away i hi hit

theorem one (tab : Table s p xs len) (count : xs.length = 4)
    (fixed : Fixed (row s p xs 3) x)
    (eff : GovernRenew.Effects s t (data p xs 3) x) :
    Preserved s t p xs len (targets 4) ∧ row t p xs 3 = x := by
  refine ⟨preserve tab ?_,BankTripleReceipt.rawAfter fixed eff.image⟩
  intro k hk away
  exact eff.frame k hk (avoid (by omega) (by decide) fixed away)

theorem two (tab : Table s p xs len) (count : xs.length = 5)
    (m : Fixed (row s p xs 3) x) (u : Fixed (row s p xs 4) y)
    (eff : OwnerTriple.Effects s t (data p xs 3) (data p xs 4) x y []) :
    Preserved s t p xs len (targets 5) ∧ row t p xs 3 = x ∧ row t p xs 4 = y := by
  refine ⟨preserve tab ?_,BankTripleReceipt.rawAfter m eff.first,
    BankTripleReceipt.rawAfter u eff.second⟩
  intro k hk away
  exact eff.frame k hk (avoid (by omega) (by decide) m away) (avoid (by omega) (by decide) u away)

theorem three (tab : Table s p xs len) (count : xs.length = 6)
    (m : Fixed (row s p xs 3) x) (u : Fixed (row s p xs 4) y)
    (a : Fixed (row s p xs 5) z)
    (eff : GovernCommit.Effects s t (data p xs 3) (data p xs 4) (data p xs 5)
      x.data y.data z.data event) :
    Preserved s t p xs len (targets 6) ∧ row t p xs 3 = x ∧ row t p xs 4 = y ∧ row t p xs 5 = z := by
  refine ⟨preserve tab ?_,BankTripleReceipt.rawAfter m eff.market,
    BankTripleReceipt.rawAfter u eff.state,BankTripleReceipt.rawAfter a eff.risk⟩
  intro k hk away
  exact eff.frame k hk (avoid (by omega) (by decide) m away)
    (avoid (by omega) (by decide) u away) (avoid (by omega) (by decide) a away)

end Program.BankWindows

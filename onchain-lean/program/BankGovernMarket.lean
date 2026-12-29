import BankGovernRole

namespace Program.BankGovernMarket
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankTable Governance GovernCheck
variable {e : Governance.Env}
open BankAuthority
open BankRetain BankRegion BankWidth OwnerEvents
variable {x y z : Raw} {event : Bytes} {writes : Nat → Prop}
open BankGovern

theorem fromPair (h : BankGate.Market s p xs len e) (count : xs.length = 5) {allowed : Bool}
    (agree : GovernFive.Agrees s p xs e (row s p xs 0) (row s p xs 1) (row s p xs 2)
      (row s p xs 3) (row s p xs 4) (GovernArgs.arguments (message s p xs len)) allowed (Govern.entry p s)) :
    Result s p xs len e (Govern.entry p s) := by
  cases step : Govern.entry p s with
  | err code t =>
    rw [step] at agree
    refine ⟨?_,agree.2.1⟩
    rw [five count]
    exact refused agree.1
  | ok v t =>
    rw [step] at agree
    obtain ⟨left,right,rule,eff⟩ := agree
    obtain ⟨ms,us⟩ := BankGovWidth.five rule
    obtain ⟨keep,m,u⟩ := BankWindows.two h.core.table count ms us eff
    rw [← count] at keep
    obtain ⟨g,c,d⟩ := inputs keep (by rw [count];decide)
    refine ⟨keep,[],?_,eff.trace⟩
    rw [five count,five count,g,c,d,m,u]
    exact (GovernContract.all ..).mpr rule

theorem status (h : BankGate.Market s p xs len e) (wide : 17 ≤ len) (count : xs.length = 5)
    (tag : (message s p xs len).take 8 = [101,175,83,107,200,141,155,182]) :
    Result s p xs len e (Govern.entry p s) := by
  have payload : GovernArgs.arguments (message s p xs len) = (message s p xs len).take 17 := by
    unfold GovernArgs.arguments
    rw [tag]
    rfl
  have agree := GovernFive.status (GovernGate.trim (BankGate.gate h) 17) count
    (by rw [List.length_take,message,length,Nat.min_eq_left (show 17 ≤ len.toNat from UInt64.le_iff_toNat_le.mp wide)]) (by rw [List.take_take];exact tag)
  rw [← payload] at agree
  exact fromPair h count agree

theorem configure (h : BankGate.Market s p xs len e) (wide : 52 ≤ len) (count : xs.length = 5)
    (tag : (message s p xs len).take 8 = [235,252,189,200,118,201,5,252]) :
    Result s p xs len e (Govern.entry p s) := by
  have payload : GovernArgs.arguments (message s p xs len) = (message s p xs len).take 52 := by
    unfold GovernArgs.arguments
    rw [tag]
    rfl
  have agree := GovernFive.configure (GovernGate.trim (BankGate.gate h) 52) count
    (by rw [List.length_take,message,length,Nat.min_eq_left (show 52 ≤ len.toNat from UInt64.le_iff_toNat_le.mp wide)]) (by rw [List.take_take];exact tag)
  rw [← payload] at agree
  exact fromPair h count agree

end Program.BankGovernMarket

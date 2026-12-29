import BankSignedTerms

namespace Program.BankTermsOrigin
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents FundingWire BankActivationResult
variable {s t u v : SvmState} {p q len code mp ap fp xp old stop now k cap ev : Ptr}
    {m a f x : Raw} {c : RiskWire.Clock} {y : Int × Nat}
open BankFundOutcome

open BankSetupState ObserveFundBank BankWire BankAuthority
variable {n : Ptr} {ix : Bytes} {e : Env} {xs : List SerializedAccSpec} {z : Slots}
    {o protocol d st prev sys : Raw}
    (link : ObserveFundEntry.Linked s p xs z n e o protocol d m st a f prev sys ix)
    (ok : ObserveSetup.entry p s = .ok () t)
open BankSetupOutput BankSignedTerms

include link in
theorem instruction : message s p xs (33+4*n) = ix := by
  have len := link.form.size
  have limit := (OwnerDelegate.readBound ix 29 4)
  have count : Wire.read ix 29 4 = n.toNat := link.form.length
  have eq : (33+4*n).toNat = ix.length := by
    rw [UInt64.toNat_add,UInt64.toNat_mul,
      show (33:Ptr).toNat = 33 by rfl,show (4:Ptr).toNat = 4 by rfl,
      Nat.mod_eq_of_lt (by omega),Nat.mod_eq_of_lt (by omega)]
    exact len.symm
  rw [message,eq]
  exact BankWire.readback _ _ _ link.bytes

include link ok in
theorem originated :
    Terms (message s p xs (33+4*n)) n (image t z.f f 283) := by
  rw [instruction link]
  obtain ⟨_,_,_,_,_,_,_,_,_,_,_,r,g,u,host,_,_,saved⟩ :=
    ObserveFundEntry.committed link 0 e.derive ok
  obtain ⟨_,_,writes⟩ := saved.writes
  have h := BankSetupState.initial link.form host
  have initial := BankSetupOutput.initialized link ok
  obtain ⟨b,_,_,_,term,_⟩ := (ObserveFundHost.host link.form e 0 e.derive ..).mp host
  have data := BankSetupOutput.read f h.fundSize writes.right
  rw [term] at data
  exact fromImage (m := m) (b := b) link.form initial data

end Program.BankTermsOrigin

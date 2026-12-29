import BankRetireLedger

namespace Program.BankRetireReuse
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankPair BankWire BankCalls
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {addr dst : SerializedAccSpec} {sender margin result : Raw}
    (env : BankOwner.Environment s p xs len r) (serial : BankAlias.Canonical xs keys)
    (size : 8 ≤ len) (tag : (message s p xs len).take 8 = OwnerRetire.closeTag)
open BankOwnerNames

/- The next owner call can have a different signer, time, revision,
address response and instruction. Only the closed margin is carried. -/
def Dead (margin : Raw) :=
  (∀ r signer, Venue.Owner.margin r signer margin = false) ∧
  (∀ who time rev height, BankUse.route margin who time rev = false ∧
    BankUse.openOrder margin who time = false ∧
    BankUse.requestProfit margin who time height = false) ∧
  (∀ r now ix owner third, Membership.dispatch r now ix [owner,margin] = none ∧
    Membership.dispatch r now ix [owner,margin,third] = none) ∧
  (∀ s p a d len r, Context s p a d len r → second s p a d = margin →
    BankCount.Refused s p)

theorem disabled (flag : byte margin 82 = 1)
    (dead : ∀ r signer, Venue.Owner.margin r signer margin = false) : Dead margin := by
  refine ⟨dead,fun _ _ _ height => BankUse.closed flag height,
    fun _ _ _ _ _ => BankNoUse.owner flag,?_⟩
  intro s p a d len r h same
  apply (BankAttempt.refused h).mp
  rintro ⟨_,_,_,active,_⟩
  have live := (BankUse.owner active).2.1
  rw [same,flag] at live
  contradiction

theorem stale (h : BankExit.Retired margin result) :
    word margin 101 ≠ word result 101 ∧ ∀ who time bit,
      ¬ BankScope.current result (word margin 101) who time bit := by
  have ne : word margin 101 ≠ word result 101 := by
    have advance := h.2.1
    intro eq
    rw [eq] at advance
    omega
  exact ⟨ne,fun _ _ _ replay => ne replay.1⟩

end Program.BankRetireReuse

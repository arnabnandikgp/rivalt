import BankCurrent
import WithdrawEntry
import Venue.Release

namespace Program.BankOwnerUse
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankPair BankCalls BankMandate
variable {a d : SerializedAccSpec} {r : Runtime} {m o out : Raw} {who : Key}
    {time : Int} {bit : UInt8} {seq : UInt64}

open OwnerContract

/-! Owner-only consumers. Evidence of delegation cannot replace the
owner signature in these contracts, even with every flag set. -/
def Required (o m : Raw) :=
  o.signer = true ∧ byte m 82 = 0 ∧ key m 42 = o.account.key

theorem pair {ix : Bytes} {now : RiskWire.Clock} {z : OwnerContract.Result}
    (rule : Contract r now ix [o,m] z) : Required o m := by
  rcases rule with ⟨_,retire⟩|⟨_,_,grant⟩
  · exact BankUse.owner retire.1
  · exact BankUse.owner grant.1

theorem triple {ix : Bytes} {now : RiskWire.Clock} {z : OwnerContract.Result} {x : Raw}
    (rule : Contract r now ix [o,m,x] z) : Required o m := by
  rcases rule with ⟨_,attach⟩|⟨_,close⟩|⟨_,_,send⟩|⟨_,_,_,move⟩
  · exact BankUse.owner attach.1.1
  · exact BankUse.owner close.1.1
  · exact BankUse.owner send.1
  · exact BankUse.owner move.1.1

theorem destination {now : RiskWire.Clock} {z : OwnerContract.Result} {amount : UInt64}
    (send : Sent r now o m out amount z) : Required o out := BankUse.owner send.2.1

theorem release {e : Governance.Env} {domain child layout record ledger : Raw}
    (adm : Venue.Release.authorized e o domain m child layout record ledger = true) :
    Required o m := by
  simp only [Venue.Release.authorized,Registry.user,Bool.and_eq_true,beq_iff_eq,and_assoc] at adm
  exact ⟨adm.1,adm.2.2.2.1,adm.2.2.2.2.2.2.2.1⟩

open CashAccountsRead
variable {slots : Slots} {y : Rows} {ix : Bytes} {w : Bool}

theorem cash (adm : Allowed r y) : Required y.o y.m := BankUse.owner adm.2.2.1

theorem direct (link : CashDirect.Linked s p xs slots r y ix w)
    (ok : Cash.entry p s = .ok () t) : Required y.o y.m := by
  obtain ⟨pre,admit,_⟩ := (CashDirect.route link t).mp ok
  exact cash ((CashDirect.admission link).iff.mp ⟨pre,admit⟩)

theorem occupied {layout : CollectPoolLocator.Layout} {b : CollectRows.Book}
    (link : WithdrawEntry.Linked layout s p xs slots b y ix)
    (ok : Cash.entry p s = .ok () t) : Required y.o y.m := by
  obtain ⟨pre,_,admit,_⟩ := (WithdrawEntry.route link t).mp ok
  exact cash ((CashAdmission.checked link.im link.addr link.room).iff.mp ⟨pre,admit⟩)

end Program.BankOwnerUse

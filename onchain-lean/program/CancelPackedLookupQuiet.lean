import CancelPackedLookupSilent
import CancelPackedLookupDecision

namespace Program.CancelPackedLookupQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open IndividualRead (Codec terms)
open PackedBytes (atOffset)
open AccountImage (KeyAt asKey asByte keyEq)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height q m r a out id : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {market ma rec page : Raw} {k : Key} {bump : UInt8}

open CancelLookupLink (Linked)
open CancelPickRule (Selected)

open CancelGateInput (slots rows)
open PlacementOrderAccount (Valid)
open PlacementBranchStart (buffer prepared)
open CancelPackedLookupHeader (Location Tagged Identity)
variable {used : Nat}

open CancelPackedLookupInput (first Prepared address tail record signed)

open CancelPackedLookupFind (answer derive finish call)

open CancelPackedLookupDecision (Ready)

open BankTrace (Silent)

theorem search (target pid m pos num : Ptr) :
    Silent (PlacementAddresses.page target pid m pos num) := by
  unfold PlacementAddresses.page
  iterate 7
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankActiveQuiet.search _ _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ _ => rfl

theorem identity (dst margin financial account derived : Ptr) (bump : UInt8) :
    Silent (CancelPackedLookup.identity dst margin financial account derived bump) := by
  unfold CancelPackedLookup.identity
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  iterate 2
    apply BankTrace.bind (BankTrace.key _ _ _)
    intro
  exact BankTrace.key _ _ _

theorem tag (dst : Ptr) : Silent (CancelPackedLookup.tag dst) := by
  unfold CancelPackedLookup.tag
  apply BankTrace.bind (fun _ => rfl)
  exact fun _ => BankTrace.require _ _

theorem quiet (order market ma rec pid ix : Ptr) :
    Silent (CancelPackedLookup.read order market ma rec pid ix) := by
  unfold CancelPackedLookup.read
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (PlacementOrderAccount.quiet _ _ _)
  intro
  apply BankTrace.bind (tag _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (search _ _ _ _ _)
  intro
  apply BankTrace.bind (identity _ _ _ _ _ _)
  intro
  apply BankTrace.bind (CancelPackedLookupSilent.pick _ _)
  intro
  apply BankTrace.bind (CancelLookupQuiet.link _ _ _)
  exact fun _ _ => rfl

theorem rejected (h : CancelGateInput.Input s p xs len e) (fr : Frame s t used)
    (fmt : CancelShape.Format (BankWire.message s p xs len) true)
    (space : 120 ≤ t.stackSp.toNat) (bad : ¬ Ready s t p xs len e) :
    ∃ code v, CancelPackedLookupInput.run p len xs t = .err code v ∧ traceOf v = traceOf s := by
  let x := slots p xs len
  have unchanged := quiet x.order x.market x.ma x.exec x.pid (OwnerPair.message p xs) t
  change observed (CancelPackedLookupInput.run p len xs t) = traceOf t at unchanged
  cases op : CancelPackedLookupInput.run p len xs t with
  | err code v =>
    rw [op] at unchanged
    exact ⟨code,v,rfl,Eq.trans unchanged fr.trace⟩
  | ok q v => exact (bad (CancelPackedLookupDecision.accepted h fr fmt space op).1).elim

end Program.CancelPackedLookupQuiet

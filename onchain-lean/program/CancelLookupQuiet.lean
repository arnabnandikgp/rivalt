import CancelLookupDecision

namespace Program.CancelLookupQuiet
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open IndividualRead (Codec terms)
open PackedBytes (atOffset)
open AccountImage (KeyAt asKey asByte keyEq)
open CollectSequence (bind refused)
variable {s t u v : SvmState} {p len height q m r a out : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {market ma rec row : Raw} {k : Key} {bump : UInt8}

open CancelGateInput (slots rows)
open PlacementOrderAccount (Valid)
open PlacementBranchStart (buffer prepared)
open CancelLookupLink (Identity Linked)
variable {used : Nat}

open CancelLookupInput (first Prepared tail)

open BankTrace (Silent)

theorem fields (q : Ptr) : Silent (Individual.fields q) := by
  unfold Individual.fields
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  iterate 4
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ _ => rfl

theorem legacy (target pid margin id : Ptr) :
    Silent (PlacementAddresses.legacy target pid margin id) := by
  unfold PlacementAddresses.legacy
  iterate 5
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankActiveQuiet.search _ _ _ _ _)
  intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ _ => rfl

theorem identity (row margin account derived : Ptr) (bump : UInt8) :
    Silent (CancelLookup.identity row margin account derived bump) := by
  unfold CancelLookup.identity
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  exact fun _ => BankTrace.key _ _ _

theorem link (row rec market : Ptr) : Silent (CancelLookup.link row rec market) := by
  unfold CancelLookup.link
  apply BankTrace.bind (BankTrace.key _ _ _)
  intro
  iterate 2
    apply BankTrace.bind (fun _ => rfl)
    intro
  exact BankTrace.require _ _

theorem quiet (order market ma rec pid : Ptr) :
    Silent (CancelLookup.read order market ma rec pid) := by
  unfold CancelLookup.read
  apply BankTrace.bind (PlacementOrderAccount.quiet _ _ _)
  intro
  apply BankTrace.bind (fields _)
  intro
  apply BankTrace.bind (fun _ => rfl)
  intro
  apply BankTrace.bind (legacy _ _ _ _)
  intro
  apply BankTrace.bind (identity _ _ _ _ _)
  intro
  apply BankTrace.bind (link _ _ _)
  exact fun _ _ => rfl

theorem rejected (h : CancelGateInput.Input s p xs len e) (fr : Frame s t used)
    (space : 96 ≤ t.stackSp.toNat) (bad : ¬ CancelLookupDecision.Ready s t p xs len e) :
    ∃ code v, CancelLookupInput.run p len xs t = .err code v ∧ traceOf v = traceOf s := by
  let x := slots p xs len
  have unchanged := quiet x.order x.market x.ma x.exec x.pid t
  change observed (CancelLookupInput.run p len xs t) = traceOf t at unchanged
  cases op : CancelLookupInput.run p len xs t with
  | err code v =>
    rw [op] at unchanged
    exact ⟨code,v,rfl,Eq.trans unchanged fr.trace⟩
  | ok q v => exact (bad (CancelLookupDecision.accepted h fr space op).1).elim

end Program.CancelLookupQuiet

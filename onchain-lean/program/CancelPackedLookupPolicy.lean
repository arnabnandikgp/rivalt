import CancelPackedLookupDecision
import PackedIdentity

namespace Program.CancelPackedLookupPolicy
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

open Governance (field asBytes)
variable {rt : StartRule.Runtime} {ip : Raw}

def seeds (page : Raw) : List Bytes :=
  [[111,114,100,101,114,115,95,118,49],field page 10 32,field page 42 32,[byte page 106]]

/-- The only service premise concerns the actual query when reached.
In particular the header need not match the fixed accounts yet. -/
def Agrees (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr)
    (e : Governance.Env) (rt : StartRule.Runtime) :=
  let y := rows s p xs
  Prepared e y (signed s p len xs) → answer t p len xs = rt.find (seeds y.order)

def Accepted (e : Governance.Env) (rt : StartRule.Runtime) (y : CancelGateBank.Rows) (id : Ptr) :=
  Prepared e y id ∧ byte y.order 8 = 1 ∧ byte y.order 106 < 2 ∧
    key y.order 10 = y.ma.account.key ∧ key y.order 42 = key y.exec 10 ∧
    rt.find (seeds y.order) = some (y.order.account.key,byte y.order 9) ∧
    Selected y.order id ∧ Linked (CancelPickRow.record y.order id) y.exec y.market

theorem policy (agreement : Agrees s t p xs len e rt) :
    Ready s t p xs len e ↔ Accepted e rt (rows s p xs) (signed s p len xs) := by
  constructor
  · intro ok
    exact ⟨ok.prepared,ok.format,ok.number,ok.margin,ok.financial,
      (agreement ok.prepared).symm.trans ok.address,ok.selected,ok.linked⟩
  · rintro ⟨pre,ver,num,margin,financial,found,selected,link⟩
    exact ⟨pre,ver,num,margin,financial,(agreement pre).trans found,selected,link⟩

theorem asField (i : Nat) (fit : i+32 ≤ page.data.length) :
    field page i 32 = asBytes (key page i) := by
  have size : (field page i 32).length = 32 := by
    simp only [field,List.length_take,List.length_drop];omega
  obtain ⟨bound,eq⟩ := Output.recover (field page i 32)
  rw [size] at bound eq
  rw [asBytes,key,BitVec.toNat_ofNat,Nat.mod_eq_of_lt (by exact bound)]
  exact eq.symm

/-- As soon as the position key is identified, the stored-field seeds
are the same seeds used by the existing packed-page identity policy. -/
theorem bound {y : CancelGateBank.Rows} (ok : Accepted e rt y id)
    (position : ip.account.key = key y.exec 10) : PackedIdentity.Bound rt y.order y.ma ip := by
  obtain ⟨pre,ver,num,margin,financial,found,_⟩ := ok
  have fit : y.order.data.length = 6349 := pre.2.1.2.2.2
  have eq : seeds y.order = PackedRule.pageSeeds y.ma ip (byte y.order 106) := by
    rw [seeds,asField _ (by omega),asField _ (by omega),margin,financial,← position]
    rfl
  rw [eq] at found
  exact ⟨pre.2.2,ver,num,margin,financial.trans position.symm,found⟩

end Program.CancelPackedLookupPolicy

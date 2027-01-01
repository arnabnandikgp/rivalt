import PlacementIndividualApproval
import PlacementBankTail
import PlacementBranchStart
import BankRegion
import CashDecoded

namespace Program.PlacementIndividualBank
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail rest count)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankClock (Read)
open MakerClock (ptr stamp)
open CollectSequence (bind refused)
open CollectRows (Book)
open AccountImage (KeyAt)
open PlacementIndividualFrame (Layout)
open PlacementIndividualLink (Environment)
open PlacementIndividualCallback (Input)
variable {s t u v w z : SvmState} {p len height ctx prior : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {rt : StartRule.Runtime}
    {keys : Nat → Key} {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {k : Key} {bump : UInt8} {n : Nat}

/-- The cross loader reads the domain identity and domain id. No ledger
or token account is used by this instruction. -/
def book (s : SvmState) (p len ctx : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) : Book :=
  let x := slots p xs len
  let y := rows s p xs
  let c := CashDecoded.context ⟨y.actor,y.dom,y.ma,y.dom,y.dom,y.dom,y.dom,y.dom,y.dom⟩
  ⟨ctx,dataPtr x.ma,e,c,y.ma,rest s p xs,dir,map⟩

def Located (s : SvmState) (p len ctx : Ptr) (xs : List SerializedAccSpec) (e : Governance.Env)
    (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) :=
  let x := slots p xs len
  let y := rows s p xs
  Layout (book s p len ctx xs e dir map) (OwnerPair.message p xs)
    (dataPtr x.sig) (dataPtr x.market) (keyPtr x.actor) (dataPtr x.exec) (dataPtr x.risk)
    (dataPtr x.order) y.sig y.market y.risk

variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false) (tail : Tail xs keys)
include h ready tail

theorem table : BankTable.Table s p xs len :=
  ⟨h.bank.wire,h.bank.low,(PlacementBankTail.witness ready tail).original⟩

theorem layout (ctx : Ptr) (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) :
    Located s p len ctx xs e dir map := by
  have many := ready.1.1
  have input := PlacementRawEntry.input h ready.1
  have tab := table h ready tail
  have md := (BankTable.bound tab input.ma.index).data
  have early (i : Nat) (lt : i < 7) :
      0x400000000 ≤ (dataPtr (accPtr p xs i)).toNat ∧
      (dataPtr (accPtr p xs i)).toNat + (BankTable.record s p xs i).data.length ≤
        (dataPtr (accPtr p xs 7)).toNat := by
    have hi : i < xs.length := by omega
    have bound := BankRegion.ends tab hi lt (by omega)
    rw [BankTable.size]
    exact ⟨(BankTable.slot tab hi).high,Nat.le_trans bound (by omega)⟩
  have later (i : Nat) (lt : 7 < i) (hi : i < xs.length) :
      (dataPtr (accPtr p xs 7)).toNat+1698 ≤ (dataPtr (accPtr p xs i)).toNat := by
    have bound := BankRegion.ends tab input.ma.index lt (by omega)
    rw [input.ma.width] at bound
    exact Nat.le_trans bound (by rw [(BankTable.bound tab hi).data];omega)
  refine ⟨?_,early 2 (by decide),early 3 (by decide),early 5 (by decide),
    later 8 (by decide) (by omega),later 9 (by decide) (by omega),BankTable.tail tab input.ma⟩
  have first := BankTable.bound tab (i:=0) (by omega)
  have ge : 0x400000000 ≤ (accPtr p xs 0).toNat := first.base
  have left := (early 0 (by decide)).2
  change 0x400000000 ≤ (keyPtr (accPtr p xs 0)).toNat ∧
    (keyPtr (accPtr p xs 0)).toNat+32 ≤ (dataPtr (accPtr p xs 7)).toNat
  rw [first.key]
  rw [first.data] at left
  omega

end Program.PlacementIndividualBank

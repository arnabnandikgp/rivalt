import PlacementSiblingOther

namespace Program.PlacementSiblingResult
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open PlacementBankInput (rows slots)
open PlacementBankStep (Ready)
open PlacementBankTail (Tail)
open PlacementRequestTerms (Valid)
open PlacementPackedTrailer (ident rev)
open PlacementPostingSlot (number opening)
open PlacementPostingPrice (fee Amounts)
open PlacementOutputResult (Output)
open PlacementOutputLayout (page)
open PlacementOutputSaved (image)
open PlacementDestination (row)
open PlaceBinding (generation)
open OrderRights (Claim reserved)
open OrderRule (Active)
open PackedRule (offset claim claims explains)
variable {s w : SvmState} {p len height mask i retained cost total : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : Governance.Env}
    {ip src dst : Raw} {msg : Bytes} {book : PlacementBank.Rows} {j : Nat}

open PlacementSiblingBasis (index prior posted)
variable {pre post extra : List Claim}

open PlacementSiblingRow (bytes count decoded)
open PlacementOutputLayout (layout)
open PlacementDepartureSpan (span selected)
open AccountView (dataPtr)
open PlacementTickPass (position)
open MakerInitRule (part)

open PlacementDepartureInput (record)
open PlacementSiblingFunds (Initial Reconciled)
open PlacementSiblingSplit (siblings)
open PlacementOutputEntry (Context)
variable {rt : StartRule.Runtime}

/-- The complete initial book includes other accounts that are absent
from this placement. Their claims enter both totals unchanged. -/
def Consistent (src ip : Raw) (extra : List Claim) :=
  Initial ip (claims src ++ extra) ∧
    ∀ k, k < 16 → (Active src).testBit k = true → PackedRule.candidates src k ≤ 3

def Accounted (s w : SvmState) (p len : Ptr) (xs : List SerializedAccSpec) (i retained : Ptr)
    (ip : Raw) (extra : List Claim) :=
  let orders := claims (rows w p xs).order ++ extra
  let old := (rows s p xs).order
  let j := index (BankWire.message s p xs len)
  let a := position p xs i+53
  reserved (siblings old j extra) = retained.toNat ∧
  reserved orders = (w.readU64 (a+84)).toNat ∧
  reserved orders ≤ (word ip 45).toNat ∧
  orders.length = (w.readU32 (a+92)).toNat ∧
  0 < orders.length ∧ orders.length ≤ 32 ∧
  BytesAt w (record p len xs+81) (2 :: List.replicate 26 0) ∧
  ∀ k, k < 16 → j ≠ k → bytes (rows w p xs).order k = bytes old k

theorem accounted (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e true) (tail : Tail xs keys)
    (out : Output s w p len xs e ip mask i retained cost total)
    (initial : Consistent (rows s p xs).order ip extra) :
    Accounted s w p len xs i retained ip extra := by
  have live : (Active (rows w p xs).order).testBit (index (BankWire.message s p xs len)) = true := by
    rw [PlacementSiblingPage.bits h ready tail out (PlacementSiblingBasis.bounded _),ite_eq_left rfl]
  obtain ⟨other,amount,size,positive,cap,flag,funded⟩ :=
    PlacementSiblingSplit.reconcile out.checks.2.2.2.2.1 out.funds initial.1
      (PlacementSiblingOther.same h ready tail out initial.2) live
      (PlacementSiblingPage.selectedClaim h ready tail out)
  have reset := out.counters.reset
  rw [flag] at reset
  exact ⟨other,amount.trans (congrArg UInt64.toNat out.booked.1.symm),
    Nat.le_trans (Nat.le_of_eq amount) (UInt64.le_iff_toNat_le.mp funded),
    size.trans out.booked.2.symm,positive,cap,reset,fun _ => PlacementSiblingOther.other h ready tail out⟩

theorem committed (c : Context s p len height xs e rt keys)
    (ok : PlacementEntry.run p height s = .ok () w) :
    ∃ ip mask i retained cost total, Output s w p len xs e ip mask i retained cost total ∧
      ∀ extra, Consistent (rows s p xs).order ip extra → Accounted s w p len xs i retained ip extra := by
  obtain ⟨yes,ip,mask,i,retained,cost,total,out⟩ := PlacementOutputResult.committed c ok
  exact ⟨ip,mask,i,retained,cost,total,out,
    fun _ => accounted c.h yes.1 (c.tail yes.1) out⟩

end Program.PlacementSiblingResult

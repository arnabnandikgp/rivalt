import PlacementOutputResult
import RestingBook

namespace Program.PlacementSiblingBasis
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

def index (msg : Bytes) := (ident msg%16).toNat
def prior (msg : Bytes) (src : Raw) : Option Claim :=
  if opening msg then none else some (claim src (index msg))
def posted (msg : Bytes) (cost : Ptr) : Claim :=
  ⟨ident msg,cost.toNat+(fee msg).toNat⟩

theorem mod (msg : Bytes) : index msg = (ident msg).toNat % 16 := by
  rw [index,UInt64.toNat_mod];rfl

theorem bounded (msg : Bytes) : index msg < 16 := by rw [mod];omega

variable (ok : Valid e msg book ip retained)
include ok

theorem previous : PackedPrior.Prior book.order ip (ident msg) (rev msg)
    (generation msg) retained.toNat := ok.2.2.2.2.2.2.2.2.2

/-- Creation always occupies a previously inactive slot. Replacement needs
a live slot even if its remaining cash contribution happens to be zero. -/
theorem activity : (Active book.order).testBit (index msg) = !(opening msg) := by
  have target := ok.2.2.2.1
  have prev := previous ok
  change PackedTarget.Accepted book.order (ident msg%16) (ident msg) (opening msg) at target
  unfold PackedTarget.Accepted at target
  dsimp only at target
  split at target
  · rw [target.2.2]
    exact target.1
  · obtain ⟨_,_,current,allowed⟩ := target
    rw [← show _ = (Active book.order).testBit (index msg) from current.2.2]
    by_cases newOrder : rev msg = 0
    · have yes : opening msg = true := beq_iff_eq.mpr newOrder
      rw [yes] at allowed ⊢
      have closed : PackedChoice.status book.order (index msg) ≠ 1 := allowed.1
      exact beq_eq_false_iff_ne.mpr closed
    · rw [PackedPrior.Prior,ite_eq_right newOrder] at prev
      have yes : PackedChoice.status book.order (index msg) = 1 := prev.1.2.2.1.1
      rw [show opening msg = false from beq_eq_false_iff_ne.mpr newOrder]
      exact beq_iff_eq.mpr yes

theorem retainedExact :
    retained.toNat + RestingBook.value (prior msg book.order) = (word ip 137).toNat := by
  have prev := previous ok
  by_cases create : rev msg = 0
  · rw [PackedPrior.Prior,ite_eq_left create] at prev
    rw [prior,ite_eq_left (show opening msg = true from beq_iff_eq.mpr create)]
    exact prev.2
  · rw [PackedPrior.Prior,ite_eq_right create] at prev
    rw [prior,ite_eq_right (show ¬ opening msg = true from fun yes => create (beq_iff_eq.mp yes))]
    simpa only [index,RestingBook.value,Option.toList_some,reserved,List.map_cons,List.map_nil,List.sum_cons,
      List.sum_nil,Nat.add_zero] using prev.2

end Program.PlacementSiblingBasis

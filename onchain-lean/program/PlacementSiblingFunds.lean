import PlacementSiblingBasis

namespace Program.PlacementSiblingFunds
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

/-- This is a premise on the complete initial book, including claims
outside the supplied page. The instruction need not read those accounts. -/
def Initial (ip : Raw) (orders : List Claim) :=
  explains ip orders ∧ orders.length ≤ 32

def Reconciled (msg : Bytes) (ip : Raw) (retained total : Ptr) (orders siblings : List Claim) :=
  reserved siblings = retained.toNat ∧
  reserved orders = total.toNat ∧
  orders.length = number msg ip ∧
  0 < orders.length ∧ orders.length ≤ 32 ∧
  PlacementDepartureClear.flag msg ip = 2 ∧ total ≤ word ip 45

theorem reconcile (ok : Valid e msg book ip retained)
    (funds : Amounts msg ip retained cost total)
    (start : Initial ip (RestingBook.book pre (prior msg book.order) post)) :
    Reconciled msg ip retained total (RestingBook.book pre (some (posted msg cost)) post)
      (pre ++ post) := by
  obtain ⟨⟨count,amount⟩,bound⟩ := start
  have old := PlacementSiblingBasis.retainedExact ok
  rw [RestingBook.sum] at amount
  have balance : reserved (pre ++ post) = retained.toNat := by
    have append : reserved (pre ++ post) = reserved pre + reserved post := by
      rw [reserved,List.map_append,List.sum_append];rfl
    omega
  have len := RestingBook.countEq pre post (prior msg book.order) (some (posted msg cost))
  have eq : RestingBook.added (prior msg book.order) (some (posted msg cost)) = opening msg := by
    cases h : opening msg <;> simp [RestingBook.added,prior,h]
  have no : RestingBook.removed (prior msg book.order) (some (posted msg cost)) = false := by
    simp [RestingBook.removed]
  rw [eq,count,no] at len
  have size : (RestingBook.book pre (some (posted msg cost)) post).length = number msg ip := by
    exact len.symm
  have live : 0 < (RestingBook.book pre (some (posted msg cost)) post).length := by
    simp only [RestingBook.book,List.length_append,Option.toList_some,List.length_cons,List.length_nil]
    omega
  have nz : number msg ip ≠ 0 := by omega
  refine ⟨balance,?_,size,live,?_,?_,funds.backed⟩
  · rw [RestingBook.sum]
    have newHold : RestingBook.value (some (posted msg cost)) = cost.toNat+(fee msg).toNat := by
      simp [RestingBook.value,posted,reserved]
    have paid := funds.holds
    omega
  · rw [size,number]
    by_cases create : rev msg = 0
    · have prev := PlacementSiblingBasis.previous ok
      rw [PackedPrior.Prior,ite_eq_left create] at prev
      have cap := prev.1
      rw [opening,beq_iff_eq.mpr create]
      change _ + 1 ≤ 32
      omega
    · rw [opening,beq_eq_false_iff_ne.mpr create]
      exact count ▸ bound
  · rw [PlacementDepartureClear.flag,ite_eq_right nz]

end Program.PlacementSiblingFunds

import PlacementSiblingFunds

namespace Program.PlacementSiblingSplit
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

open PlacementSiblingFunds (Initial Reconciled)

def part (a : Raw) (ids : List Nat) := (ids.filter (Active a).testBit).map (claim a)

def later (j : Nat) := (List.range (16-(j+1))).map (fun n => j+1+n)

def siblings (src : Raw) (j : Nat) (extra : List Claim) :=
  part src (List.range j) ++ (part src (later j) ++ extra)

def Same (src dst : Raw) (j : Nat) :=
  ∀ k, k < 16 → j ≠ k → (Active dst).testBit k = (Active src).testBit k ∧
    ((Active src).testBit k = true → claim dst k = claim src k)

theorem split (a : Raw) (bound : j < 16) (extra : List Claim) :
    claims a ++ extra = RestingBook.book (part a (List.range j))
      (if (Active a).testBit j then some (claim a j) else none) (part a (later j) ++ extra) := by
  have range : List.range 16 = List.range j ++ [j] ++ later j := by
    have eq := List.range_add (n:=j+1) (m:=16-(j+1))
    rw [show j+1+(16-(j+1)) = 16 by omega,List.range_succ (n:=j)] at eq
    exact eq
  rw [PackedRule.claims,PackedRule.indices,range]
  cases eq : (Active a).testBit j <;>
    simp [List.filter_append,eq,RestingBook.book,part,List.append_assoc]

theorem unchanged (same : Same src dst j) (ids : List Nat)
    (other : ∀ k ∈ ids, k < 16 ∧ j ≠ k) : part dst ids = part src ids := by
  have move := List.filter_congr (l:=ids)
    (fun k hk => (same k (other k hk).1 (other k hk).2).1)
  rw [part,move,part]
  apply List.map_congr_left
  intro k hk
  obtain ⟨member,live⟩ := List.mem_filter.mp hk
  exact (same k (other k member).1 (other k member).2).2 live

theorem reconcile (ok : Valid e msg book ip retained)
    (funds : Amounts msg ip retained cost total)
    (start : Initial ip (claims book.order ++ extra))
    (same : Same book.order dst (index msg))
    (live : (Active dst).testBit (index msg) = true)
    (written : claim dst (index msg) = posted msg cost) :
    Reconciled msg ip retained total (claims dst ++ extra) (siblings book.order (index msg) extra) := by
  have bound := PlacementSiblingBasis.bounded msg
  rw [split book.order bound,PlacementSiblingBasis.activity ok] at start
  have priorEq : (if !(opening msg) then some (claim book.order (index msg)) else none) =
      prior msg book.order := by cases h : opening msg <;> simp [prior,h]
  rw [priorEq] at start
  have left := unchanged same (List.range (index msg)) (by
    intro k hk
    have := List.mem_range.mp hk
    omega)
  have right := unchanged same (later (index msg)) (by
    intro k hk
    obtain ⟨a,ha,rfl⟩ := List.mem_map.mp hk
    have := List.mem_range.mp ha
    omega)
  rw [split dst bound,live,ite_eq_left rfl,written,left,right]
  exact PlacementSiblingFunds.reconcile ok funds start

end Program.PlacementSiblingSplit

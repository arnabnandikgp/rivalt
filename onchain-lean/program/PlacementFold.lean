import PlacementSelected

namespace Program.PlacementFold
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open PlacementArea (Space Frame)
open PlacementAppend (Balance)
open PlacementExposure (Reads)
open PlacementBudgetModel (Terms)
open PlacementCostModel (signed)
open PlacementPreview (sound)
open Portfolio (Row quantum)
open CollectSequence (bind)
variable {s : SvmState} {p slot a cash frac prior fee q l : Ptr}
    {x : Row} {xs pre post : List Row} {refs : List (Ptr × Ptr)}
    {qty limit gen : Int} {buy reduce : Bool}

/-- Host schedule for a validated table of sibling addresses. Address
lookup, membership and row validation precede this pricing step. -/
def scan (p : Ptr) : List (Ptr × Ptr) → SolanaM Unit
  | [] => PlacementTotals.start p
  | (slot,a)::rest => do
    scan p rest
    PlacementPortfolio.sibling p slot a

inductive Table (s : SvmState) (p : Ptr) : List (Ptr × Ptr) → List Row → Prop where
  | empty : Table s p [] []
  | cons {slot a : Ptr} {rest : List (Ptr × Ptr)} {x : Row} {xs : List Row} :
    Reads s p slot a x → Table s p rest xs → Table s p ((slot,a)::rest) (x::xs)

theorem fold (h : Space p) (layout : Table s p refs xs)
    (ok : ∀ y ∈ xs, sound y = true) (len : xs.length ≤ 15) :
    ∃ t, scan p refs s = .ok () t ∧ Frame s t p ∧ Balance t p xs := by
  induction layout with
  | empty => exact PlacementAppend.reset s h
  | cons data _ ih =>
    rw [List.length_cons] at len
    obtain ⟨u,first,fr,balance⟩ := ih (fun y mem => ok y (by simp [mem])) (by omega)
    obtain ⟨t,second,fr2,out⟩ := PlacementExposure.other h (data.move fr) balance ok (by rw [List.length_cons];omega)
    rw [scan,bind first]
    exact ⟨t,second,fr.thenDo fr2,out⟩

def price (refs : List (Ptr × Ptr)) (p slot a cash frac prior fee q l : Ptr)
    (buy restricted reduce : Bool) : SolanaM Ptr := do
  scan p refs
  PlacementPortfolio.quote p slot a cash frac prior fee q l buy restricted reduce

/-- The full mark, both initial margins and both loss ceilings are
computed from raw signed account fields. Prevalidation does not assume
either the fee test or funding decision. The execution preserves every
byte outside 96 scratch bytes, the stack level and the observable trace. -/
theorem run (h : Space p) (layout : Table s p refs (pre ++ post))
    (data : Reads s p slot a x)
    (ok : Terms cash.toNat prior.toNat frac.toNat pre post x qty limit gen reduce)
    (lots : signed q.toNat buy = qty) (atLimit : (l.toNat : Int)*quantum = limit)
    (fee : Ptr) (restricted : Bool) :
    ∃ t, Frame s t p ∧ price refs p slot a cash frac prior fee q l buy restricted reduce s =
      PlacementBudgetRead.output t (PlacementPreview.reserve cash.toNat frac.toNat prior.toNat
        pre post x qty limit fee.toNat gen restricted reduce) := by
  obtain ⟨len,old,_⟩ := PlacementWeights.lists ok.scope ok.valid
  have good : ∀ y ∈ pre ++ post, sound y = true :=
    fun y mem => PlacementSelected.reorder old y (by simp [mem])
  have count : (pre ++ post).length ≤ 15 := by
    simp only [List.length_append,List.length_cons] at len ⊢
    omega
  obtain ⟨u,op,fr,balance⟩ := fold h layout good count
  obtain ⟨t,fr2,done⟩ := PlacementSelected.run h balance (data.move fr) ok lots atLimit fee restricted
  rw [price,bind op]
  exact ⟨t,fr.thenDo fr2,done⟩

end Program.PlacementFold

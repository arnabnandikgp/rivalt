import CollectBits

namespace Program.CollectWitness
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView CollectBits

/-! The host grows its key list as it pays. The program starts
with *all* state and risk keys already marked. Relate them as sets,
including repeated visits and pools with updated balances. -/
structure Seen (s : SvmState) (ctx : Ptr) (xs : List Raw) (used : List Key) : Prop where
  size : (s.readU64 (ctx+24)).toNat = xs.length
  tracked : Tracked (s.readU64 (ctx+32)) xs used
  known : ∀ k ∈ used, ∃ a ∈ xs, a.account.key = k

variable {s t : SvmState} {ctx : Ptr} {xs ys : List Raw} {old used : List Key}

theorem seen (v : View s ctx xs used) : Seen s ctx xs used := ⟨v.size,v.tracked,v.known⟩

theorem names (a : Seen s ctx xs used) (k : Key) :
    k ∈ used ↔ ∃ i x, xs[i]? = some x ∧ x.account.key = k ∧
      (s.readU64 (ctx+32)).toNat.testBit i = true := by
  constructor
  · intro mem
    obtain ⟨x,hx,rfl⟩ := a.known k mem
    obtain ⟨i,lt,rfl⟩ := List.mem_iff_getElem.mp hx
    have eq := List.getElem?_eq_getElem lt
    exact ⟨i,_,eq,rfl,(a.tracked i).mpr ⟨_,eq,mem⟩⟩
  · rintro ⟨i,x,hx,rfl,bit⟩
    obtain ⟨y,hy,mem⟩ := (a.tracked i).mp bit
    rw [hx] at hy
    cases hy
    exact mem

theorem sameList (a : Seen s ctx xs old) (eq : ∀ k, k ∈ old ↔ k ∈ used) :
    Seen s ctx xs used := by
  refine ⟨a.size,?_,fun k mem => a.known k ((eq k).mpr mem)⟩
  intro j
  rw [a.tracked]
  simp only [eq]

theorem sameBits (a : Seen s ctx xs used) (h : Same s t ctx) : Seen t ctx xs used :=
  ⟨by rw [h.1,a.size],by rw [h.2];exact a.tracked,a.known⟩

theorem sameKeys (a : Seen s ctx xs used) (eq : xs.map (·.account.key) = ys.map (·.account.key)) :
    Seen s ctx ys used := by
  have len := congrArg List.length eq
  simp only [List.length_map] at len
  refine ⟨a.size.trans len,CollectBits.keys eq a.tracked,?_⟩
  intro k mem
  have hk : k ∈ xs.map (·.account.key) := List.mem_map.mpr (a.known k mem)
  rw [eq] at hk
  exact List.mem_map.mp hk

def future (dir : RiskWire.Directory) (c : Context) : List Row → List Key
  | [] => []
  | x :: xs => match dir c.domainId x.market with
    | none => future dir c xs
    | some k => k.risk :: k.state :: future dir c xs

structure Register (s : SvmState) (ctx : Ptr) (xs : List Raw) (st : Cross.Stage)
    (dir : RiskWire.Directory) (c : Context) (rows : List Row) : Prop where
  same : xs.map (·.account.key) = st.remaining.map (·.account.key)
  mask : Seen s ctx xs (st.used ++ future dir c rows)

end Program.CollectWitness

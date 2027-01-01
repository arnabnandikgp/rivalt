import CrossDeficitAdmission

namespace Program.CrossDeficitAliases
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open Governance (field asBytes)
open AccountView (keyPtr dataPtr)
open StartRule (Runtime)
open OrderRule (Row)
open AdlPermitRule (pda linked current address)
open MarketReservesRule (typed)
open CrossDeficitRule
variable {rt : Runtime} {slot : UInt64} {b : Bundle} {ix : Bytes} {rest : List Row}
    {xs ys : List Item} {x : Item}

open BankWithdrawalCursor (marker)
open CrossDeficitRemaining (permitted)
open BankTable (descriptor)
open OrderInput (name)
variable {ds : List SerializedAccSpec} {keys : Nat → Key} {i k : Nat} {seen : Ptr}

/-- Only the encoded duplicate target is a runtime assumption. Whether
that target is admissible is checked by the source. -/
structure Targets (ds : List SerializedAccSpec) (keys : Nat → Key) : Prop where
  canonical : BankAlias.Canonical ds keys
  alias : ∀ j, j < ds.length → (descriptor ds j).isDup = true →
    (descriptor ds j).dupIdx.toNat < j ∧ keys (descriptor ds j).dupIdx.toNat = keys j

def Fresh (keys : Nat → Key) (i : Nat) :=
  ∀ j, 1 ≤ j → j < i → keys j ≠ keys i

def Unseen (keys : Nat → Key) (i : Nat) (seen : Ptr) :=
  seen = 0 ↔ ∀ j, 1 ≤ j → j < i → keys j ≠ keys 0

def permit (ds : List SerializedAccSpec) (i : Nat) (seen : Ptr) :=
  (marker ds i = 0 ∧ seen = 0) ∨ marker ds i = ABI.nonDupMarker

theorem head (h : Targets ds keys) (_lo : 0 < i) (hi : i < ds.length)
    (cap : ds.length ≤ 67) (prior : Unseen keys i seen) :
    permit ds i seen ↔ Fresh keys i := by
  cases dup : (descriptor ds i).isDup with
  | false =>
    have valid : permit ds i seen := .inr (by rw [marker,dup];rfl)
    refine ⟨fun _ => ?_,fun _ => valid⟩
    intro j _ lt eq
    have bad := (h.canonical.repeated i hi).mpr ⟨j,lt,eq⟩
    rw [dup] at bad
    contradiction
  | true =>
    obtain ⟨lt,key⟩ := h.alias i hi dup
    have notMarker : (descriptor ds i).dupIdx ≠ ABI.nonDupMarker := by
      rw [ne_eq,← UInt8.toNat_inj,show ABI.nonDupMarker.toNat = 255 by rfl]
      omega
    rw [permit,marker,ite_eq_left dup,or_iff_left notMarker,← UInt8.toNat_inj,UInt8.toNat_zero]
    constructor
    · rintro ⟨z,zero⟩ j start last
      rw [z] at key
      rw [← key]
      exact prior.mp zero j start last
    · intro distinct
      have z : (descriptor ds i).dupIdx.toNat = 0 := by
        apply Classical.byContradiction
        intro hz
        exact distinct _ (by omega) lt key
      rw [z] at key
      refine ⟨z,prior.mpr ?_⟩
      intro j start last
      rw [key]
      exact distinct _ start last

theorem advance (h : Targets ds keys) (lo : 0 < i) (hi : i < ds.length)
    (cap : ds.length ≤ 67) (prior : Unseen keys i seen) (ok : permit ds i seen) :
    Unseen keys (i+1) (if marker ds i == 0 then 1 else seen) := by
  by_cases alias : marker ds i = 0
  · have same : keys 0 = keys i := by
      have dup : (descriptor ds i).isDup = true := by
        cases eq : (descriptor ds i).isDup
        · rw [marker,eq] at alias
          exact ((by decide : ABI.nonDupMarker ≠ 0) alias).elim
        · rfl
      have target := (h.alias i hi dup).2
      rw [marker,ite_eq_left dup] at alias
      rw [alias] at target
      exact target
    rw [Unseen,ite_eq_left (beq_iff_eq.mpr alias)]
    exact iff_of_false (by decide) (fun no => no i lo (by omega) same.symm)
  · have new := ok.resolve_left (fun hit => alias hit.1)
    have diff : keys i ≠ keys 0 := by
      intro same
      have dup := (h.canonical.repeated i hi).mpr ⟨0,lo,same.symm⟩
      have target := h.alias i hi dup
      rw [marker,ite_eq_left dup] at new
      have := target.1
      rw [new,show ABI.nonDupMarker.toNat = 255 by rfl] at this
      omega
    unfold Unseen at prior
    rw [Unseen,ite_eq_right (mt beq_iff_eq.mp alias),prior]
    constructor
    · intro old j start lt
      by_cases last : j = i
      · rwa [last]
      · exact old j start (by omega)
    · exact fun all j beg lt => all j beg (by omega)

theorem permittedRows (h : Targets ds keys) (lo : 0 < i) (hi : i+k ≤ ds.length)
    (cap : ds.length ≤ 67) (prior : Unseen keys i seen) :
    permitted ds i seen k ↔ ∀ j, i ≤ j → j < i+k → Fresh keys j := by
  induction k generalizing i seen with
  | zero =>
    refine ⟨fun _ j _ _ => ?_,fun _ => trivial⟩
    omega
  | succ k ih =>
    have checked := head h lo (by omega) cap prior
    constructor
    · rintro ⟨ok,more⟩ j ge lt
      by_cases first : j = i
      · rw [first]
        exact checked.mp ok
      exact (ih (i:=i+1) (by omega) (by omega)
        (advance h lo (by omega) cap prior ok)).mp more j (by omega) (by omega)
    · intro fresh
      have ok := checked.mpr (fresh i (by omega) (by omega))
      exact ⟨ok,(ih (i:=i+1) (by omega) (by omega)
        (advance h lo (by omega) cap prior ok)).mpr (fun j a b => fresh j (by omega) (by omega))⟩

theorem list (d : Row) (rs : List Row) :
    (rs.map (·.raw.account.key)).Nodup ↔
      ∀ j, 1 ≤ j → j < 1+rs.length → Fresh (name (d::rs)) j := by
  rw [List.Nodup,List.pairwise_map,List.pairwise_iff_getElem]
  constructor
  · intro pairs j beginJ endJ i beginI lt
    obtain ⟨i,rfl⟩ := Nat.exists_eq_succ_of_ne_zero (by omega : i ≠ 0)
    obtain ⟨j,rfl⟩ := Nat.exists_eq_succ_of_ne_zero (by omega : j ≠ 0)
    have hi : i < rs.length := by omega
    have hj : j < rs.length := by omega
    simpa only [name,List.getElem?_cons_succ,List.getElem?_eq_getElem hi,List.getElem?_eq_getElem hj,
      Option.map_some,Option.getD_some] using pairs i j hi hj (by omega)
  · intro pair i j hi hj lt
    have step := pair (j+1) (by omega) (by omega) (i+1) (by omega) (by omega)
    simpa only [name,List.getElem?_cons_succ,List.getElem?_eq_getElem hi,List.getElem?_eq_getElem hj,
      Option.map_some,Option.getD_some] using step

theorem allowed (h : Targets ds (name (rows b rest))) (sz : 3+rest.length = ds.length)
    (cap : rest.length ≤ 64) (early : CrossDeficitInput.separate b) :
    CrossDeficitRemaining.allowed ds 3 rest.length ↔ distinct b rest := by
  have first : Unseen (name (rows b rest)) 3 0 := by
    refine iff_of_true rfl ?_
    intro i lo lt
    rcases show i = 1 ∨ i = 2 by omega with rfl|rfl <;>
      simp [CrossDeficitInput.separate,name,rows] at early ⊢ <;> grind
  rw [CrossDeficitRemaining.allowed,permittedRows h (by decide) (by omega) (by omega) first,
    distinct,and_iff_right early,list b.d]
  simp only [rows,List.length_cons]
  constructor
  · intro fresh j lo hi
    by_cases late : 3 ≤ j
    · exact fresh j late (by omega)
    intro i beginI lt
    have one : i = 1 := by omega
    have two : j = 2 := by omega
    subst i j
    simp [CrossDeficitInput.separate,name] at early ⊢
    exact early.2
  · exact fun ok j ge lt => ok j (by omega) (by omega)

end Program.CrossDeficitAliases

import BankReleaseTail

namespace Program.BankReleaseKeys
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankWire
open SetupDispatch (advance)
variable {a : ReleaseRoute.Slots} {count n extra : Ptr} {m : Nat}

open BankWithdrawalCursor
open scoped Classical
variable {seen : Ptr} {q : UInt8}

open BankReleaseWire BankReleaseTail BankReleaseMarkers
open BankCashAliases (First)
open BankWitnessKeys (earliest referenced)

def writes (i : Nat) := i = 2 ∨ i = 3 ∨ i = 5 ∨ i = 6

def Prefix (xs : List SerializedAccSpec) := ∀ j, j < 7 → (descriptor xs j).isDup = false

def NoWriter (keys : Nat → Key) (n : Nat) :=
  ∀ i, 7 ≤ i → i < n → ∀ j, writes j → keys i ≠ keys j

def Distinct (keys : Nat → Key) (n : Nat) :=
  ∀ i, i < n → ∀ j, 7 ≤ j → j < i → keys j ≠ keys i

theorem slot (j : Nat) (fit : j < 255) : Blocked (UInt8.ofNat j) ↔ writes j := by
  have eq : (UInt8.ofNat j).toNat = j := by
    rw [UInt8.toNat_ofNat',Nat.mod_eq_of_lt (by omega)]
  unfold Blocked writes
  simp only [← UInt8.toNat_inj,eq]
  rfl

variable (first : First xs keys) (canon : BankAlias.Canonical xs keys) (fit : Fits xs)
include first canon fit

theorem writers (pre : Prefix xs) : Clean xs ↔ NoWriter keys xs.length := by
  obtain ⟨lo,hi⟩ := fit
  constructor
  · intro free i ge idx j wr same
    have low : j < 7 := by unfold writes at wr;omega
    have prior (k : Nat) (lt : k < j) (eq : keys k = keys i) : False := by
      have rep := (canon.repeated j (by omega)).mpr ⟨k,lt,eq.trans same⟩
      rw [pre j low] at rep
      contradiction
    apply free i (by omega) (by omega)
    rw [first i idx j (by omega) same.symm prior]
    exact (slot j (by omega)).mpr wr
  · intro clean i ge idx bad
    have rep : marker xs i ≠ 255 := fun eq => by rw [eq] at bad;exact (show ¬ Blocked 255 by unfold Blocked;decide) bad
    obtain ⟨lt,eq⟩ := referenced first canon (i := i) (by omega) hi rep
    exact clean _ (by omega) (by omega) _ ((slot _ (by omega)).mp
      (by rw [UInt8.ofNat_toNat];exact bad)) eq.symm

theorem keysMatch : Fresh xs ↔ Distinct keys xs.length := by
  obtain ⟨lo,fit⟩ := fit
  constructor
  · intro fresh i hi j lower lt eq
    obtain ⟨k,_,old,prior,digit,dup⟩ := earliest first hi fit ⟨j,lt,eq⟩
    have small := fresh.2 i (by omega) (by omega) dup
    have early := UInt8.lt_iff_toNat_lt.mp small
    rw [show (7:UInt8).toNat = 7 by rfl] at early
    have same := first j (by omega) k (by omega) (old.trans eq.symm)
      (fun a ha h => prior a ha (h.trans eq))
    apply (fresh.1 i (by omega) (by omega) dup).2.2 j (by omega) lt
    rw [same,← digit,UInt8.ofNat_toNat]
  · intro unique
    have low (i : Nat) (ge : 6 < i) (hi : i ≤ 6+(xs.length-7)) (dup : marker xs i ≠ 255) :
        marker xs i < 7 := by
      obtain ⟨lt,eq⟩ := referenced first canon (i := i) (by omega) fit dup
      apply UInt8.lt_iff_toNat_lt.mpr
      change (marker xs i).toNat < 7
      by_cases early : (marker xs i).toNat < 7
      · exact early
      exact (unique _ (by omega) _ (by omega) lt eq).elim
    refine ⟨?_,low⟩
    intro i ge hi dup
    refine ⟨BankReleaseFresh.weaken (low i ge hi dup),by simp,?_⟩
    intro j lower before same
    have hit := (referenced first canon (i := j) (by omega) fit (by rw [same];exact dup)).2
    rw [same] at hit
    exact unique i (by omega) j (by omega) before
      (hit.symm.trans (referenced first canon (i := i) (by omega) fit dup).2)

theorem original (pre : Prefix xs) : Full xs ↔ BankAlias.Distinct keys xs.length := by
  obtain ⟨lo,hi⟩ := fit
  constructor
  · intro full i idx j lt eq
    by_cases small : i < 7
    · have dup := (canon.repeated i idx).mpr ⟨j,lt,eq⟩
      rw [pre i small] at dup
      contradiction
    obtain ⟨_,_,_,_,_,dup⟩ := earliest first idx hi ⟨j,lt,eq⟩
    exact dup (full i (by omega) (by omega))
  · intro ok j low idx
    have orig := (BankAlias.distinct canon).mpr ok
    simp [marker,orig j (by omega)]

end Program.BankReleaseKeys

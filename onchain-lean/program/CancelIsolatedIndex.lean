import CancelIsolated
import PlacementSeekWindow

namespace Program.CancelIsolatedIndex
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open AccountView (dataPtr)
open BankTable (record descriptor)
open BankWithdrawalTable (segment)
open GovernInput (Frame)
open CollectSequence (bind)
variable {s t u : SvmState} {p len i r : Ptr} {xs : List SerializedAccSpec}
    {k : Key} {used j m : Nat}

def count (xs : List SerializedAccSpec) := UInt64.ofNat xs.length-7
def rest (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) :=
  segment s p xs 7 (xs.length-7)
def cursor (p : Ptr) (xs : List SerializedAccSpec) (i : Ptr) := accPtr p xs (7+i.toNat)
def find (p : Ptr) (xs : List SerializedAccSpec) (r : Ptr) :=
  CancelIsolated.index (accPtr p xs 7) (count xs) r

def Original (xs : List SerializedAccSpec) :=
  ∀ j, 7 ≤ j → j < xs.length → (descriptor xs j).isDup = false

def First (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (k : Key) (i : Ptr) :=
  7+i.toNat < xs.length ∧ (descriptor xs (7+i.toNat)).isDup = false ∧
  (record s p xs (7+i.toNat)).account.key = k ∧
  ∀ j, 7 ≤ j → j < 7+i.toNat → (descriptor xs j).isDup = false → (record s p xs j).account.key ≠ k

theorem length : (rest s p xs).length = xs.length-7 := by simp [rest,segment]

variable (h : BankObserved.Input s p xs len)
include h

theorem size (many : 7 ≤ xs.length) : (count xs).toNat = xs.length-7 := by
  have eq := MakerRoute.countEq h.wire
  rw [count,UInt64.toNat_sub_of_le _ _ (by rw [UInt64.le_iff_toNat_le,eq];exact many),eq]
  rfl

variable (fr : Frame s t used)
include fr

theorem entries (orig : Original xs) (lo : 7 ≤ j) (hi : j+m ≤ xs.length) :
    CollectSearch.Entries t (accPtr p xs j) (segment s p xs j m) := by
  induction m generalizing j with
  | zero => trivial
  | succ m ih =>
    have idx : j < xs.length := by omega
    have fresh := orig _ lo idx
    rw [segment,List.range'_succ,List.map_cons,CollectSearch.Entries,
      BankWithdrawalSlot.following h idx fresh fr]
    exact ⟨BankWithdrawalSlot.entry h idx fresh fr,ih (by omega) (by omega)⟩

variable (many : 7 ≤ xs.length) (target : AccountImage.KeyAt t (r+10) k)
include many target

/-- Success always selects an original account at the first matching
original slot. No assumption on duplicate markers is needed here. -/
theorem selected (ok : find p xs r t = .ok i u) :
    First s p xs k i ∧ u = t := by
  simp only [find,CancelIsolated.index,bind_ok_iff,OwnerContext.one,require_ok_iff,
    Bool.and_eq_true,bne_iff_ne,pure_ok_iff] at ok
  obtain ⟨left,v,seek,w,⟨⟨nz,_⟩,rfl⟩,rfl,rfl⟩ := ok
  have width := size h many
  obtain ⟨same,pos,le,a,atIndex,fresh,eq,prior⟩ :=
    PlacementSeekFound.found h fr target width (by omega) nz seek
  have loc : 7+(count xs-left).toNat = a := by
    rw [UInt64.toNat_sub_of_le _ _ (UInt64.le_iff_toNat_le.mpr (by omega))]
    omega
  rw [First,loc]
  exact ⟨⟨by omega,fresh,eq,prior⟩,same⟩

/-- The full lookup comparison is over an original account tail.
Neither ownership nor the executable bit of any witness is assumed. -/
theorem lookup (orig : Original xs) :
    match RiskWire.lookup (rest s p xs) k with
    | none => find p xs r t = .err 6023 t
    | some ip => ∃ i : Ptr, find p xs r t = .ok i t ∧
        (rest s p xs)[i.toNat]? = some ip := by
  have all : CollectSearch.Entries t (accPtr p xs 7) (rest s p xs) :=
    entries h fr orig (by decide) (by omega)
  have n : (count xs).toNat = (rest s p xs).length := (size h many).trans length.symm
  obtain ⟨left,seek,le,post⟩ := CollectSearch.search _ target all n
  rw [find,CancelIsolated.index,bind seek]
  cases matchKey : RiskWire.lookup (rest s p xs) k with
  | none =>
    rw [matchKey] at post
    have zero : left = 0 := post
    rw [zero];rfl
  | some ip =>
    rw [matchKey] at post
    obtain ⟨nz,item,_⟩ := post
    have pass : (left != 0 && left <= count xs) = true := by
      rw [Bool.and_eq_true,bne_iff_ne,decide_eq_true_eq]
      exact ⟨by rw [ne_eq,← UInt64.toNat_inj,UInt64.toNat_zero];omega,
        UInt64.le_iff_toNat_le.mpr le⟩
    exact ⟨_,by rw [pass];rfl,item⟩

end Program.CancelIsolatedIndex

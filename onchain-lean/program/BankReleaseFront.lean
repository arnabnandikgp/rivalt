import BankReleaseRun

namespace Program.BankReleaseFront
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

open BankReleaseWire BankReleaseTail BankReleaseKeys

open BankReleaseRun
variable (h : BankObserved.Input s p xs len) (sel : Selector s p xs len)
    (room : 600 ≤ s.stackSp.toNat) (first : BankCashAliases.First xs keys)
    (canon : BankAlias.Canonical xs keys)

include h sel room first canon

theorem accepted (ok : ReleaseSigned.entry p s = .ok () post) :
    (7 ≤ xs.length ∧ xs.length ≤ 71) ∧ 16 ≤ len.toNat ∧
    BankAlias.Distinct keys xs.length ∧ BankReleaseShape.Shape xs (receiver s p xs len) ∧
    ReleaseRoute.execute (layout p xs len) (units s p xs len) (UInt64.ofNat xs.length) s =
      .ok () post := by
  have fit := fits h ok
  obtain ⟨wide,_,pre⟩ := passed h sel ok
  obtain ⟨sh,f⟩ := BankReleaseShape.checked h room fit.1 pre
  rw [routeAfter h sel fit wide f pre] at ok
  split at ok
  · split at ok
    · split at ok
      · have norm := cleanRun ok
        have all := (original first canon fit (BankReleaseShape.originals sh)).mp (normal.mp norm)
        refine ⟨⟨fit.1,by assumption⟩,wide,all,sh,?_⟩
        rw [norm] at ok
        rw [direct,CollectSequence.bind pre]
        exact ok
      · contradiction
    · contradiction
  · contradiction

theorem resolved (cnt : 7 ≤ xs.length ∧ xs.length ≤ 71) (wide : 16 ≤ len.toNat)
    (unique : BankAlias.Distinct keys xs.length) :
    ReleaseSigned.entry p s =
      ReleaseRoute.execute (layout p xs len) (units s p xs len) (UInt64.ofNat xs.length) s := by
  have fit : Fits xs := ⟨cnt.1,by omega⟩
  rw [direct]
  cases pre : ReleaseRoute.inspect (layout p xs len) s with
  | err code state =>
    rw [route h sel fit,body]
    simp only [Bind.bind,SolanaM.bind,pre]
  | ok value state =>
    cases value
    obtain ⟨sh,f⟩ := BankReleaseShape.checked h room cnt.1 pre
    have fixed := BankReleaseShape.originals sh
    have clean : Clean xs := (writers first canon fit fixed).mpr (by
      intro i ge hi j wr same
      unfold writes at wr
      exact unique _ hi _ (by omega) same.symm)
    have fresh : Fresh xs := (keysMatch first canon fit).mpr
      (fun i hi j _ lt => unique _ hi _ lt)
    have zero := normal.mpr ((original first canon fit fixed).mpr unique)
    rw [routeAfter h sel fit wide f pre,dite_eq_left clean,dite_eq_left cnt.2,dite_eq_left fresh,
      zero,CollectSequence.bind pre]

theorem decision :
    ReleaseSigned.entry p s = .ok () post ↔
      (7 ≤ xs.length ∧ xs.length ≤ 71) ∧ 16 ≤ len.toNat ∧ BankAlias.Distinct keys xs.length ∧
      ReleaseRoute.execute (layout p xs len) (units s p xs len) (UInt64.ofNat xs.length) s =
        .ok () post := by
  constructor
  · intro ok
    obtain ⟨cnt,wide,distinct,_,rest⟩ := accepted h sel room first canon ok
    exact ⟨cnt,wide,distinct,rest⟩
  · rintro ⟨cnt,wide,distinct,rest⟩
    rw [resolved h sel room first canon cnt wide distinct]
    exact rest

theorem refused (bad : xs.length < 7 ∨ 71 < xs.length ∨ len.toNat < 16 ∨
    ¬ BankAlias.Distinct keys xs.length ∨ ¬BankReleaseShape.Shape xs (receiver s p xs len)) :
    (∃ code t, ReleaseSigned.entry p s = .err code t) ∧
      OwnerReceipt.visible s (ReleaseSigned.entry p s) = s := by
  cases op : ReleaseSigned.entry p s with
  | err => exact ⟨⟨_,_,rfl⟩,rfl⟩
  | ok value state =>
    cases value
    obtain ⟨cnt,wide,unique,shape,_⟩ := accepted h sel room first canon op
    rcases bad with h|h|h|h|h
    · omega
    · omega
    · omega
    · exact (h unique).elim
    · exact (h shape).elim

end Program.BankReleaseFront

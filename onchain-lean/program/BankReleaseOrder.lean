import BankReleasePreserved

namespace Program.BankReleaseOrder
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseWitness
open BankReleaseSigned (Service Receipt)
open Portfolio (due)
open scoped Classical
variable {left right : Ptr} {e : Governance.Env} {addr : RiskWire.Keys} {v : Portfolio.Row}
    {mode : ReleaseBranch.Mode} {change : Venue.Tick.Change} {out : Cross.Stage}
    {seq rev : Ptr} {cashOut raw : Raw}

open BankWithdrawalTable (segment)
variable {risk : Raw} {tail items : List Raw} {m : Nat} {a₁ a₂ : Venue.Tick.Member}

def namesOf (xs : List Raw) := xs.map (·.account.key)

theorem replace (xs : List Raw) (r : Raw) :
    namesOf (Venue.Tick.replace xs r) = namesOf xs := by
  rw [namesOf,Venue.Tick.replace,List.map_map]
  apply List.map_congr_left
  intro q _
  simp only [Function.comp_apply]
  split
  · rename_i eq
    exact (beq_iff_eq.mp eq).symm
  · rfl

theorem migration {orders : Bool}
    (ok : Venue.Tick.migrate e risk raw tail a₁ a₂ orders = some change) :
    namesOf change.pages = namesOf tail ∧ change.location.length = 27 := by
  unfold Venue.Tick.migrate at ok
  simp only [Option.bind_eq_bind,Option.bind_eq_some_iff,Option.pure_def] at ok
  obtain ⟨_,_,ok⟩ := ok
  split at ok
  · simp only [Option.bind_eq_some_iff] at ok
    obtain ⟨_,_,eq⟩ := ok
    cases eq
    exact ⟨rfl,rfl⟩
  split at ok
  · simp only [Option.bind_eq_some_iff] at ok
    obtain ⟨_,_,eq⟩ := ok
    cases eq
    exact ⟨rfl,rfl⟩
  simp only [Option.bind_eq_some_iff] at ok
  obtain ⟨_,_,_,_,⟨a,c⟩,_,left,_,ok⟩ := ok
  split at ok
  · simp only [Option.bind_eq_some_iff] at ok
    obtain ⟨updated,_,eq⟩ := ok
    cases eq
    exact ⟨replace _ _,TickRecord.widthLocation _ _⟩
  simp only [Option.bind_eq_some_iff] at ok
  obtain ⟨_,_,⟨b,other⟩,_,_,_,updated,_,eq⟩ := ok
  cases eq
  exact ⟨(replace _ _).trans (replace _ _),TickRecord.widthLocation _ _⟩

theorem ordering (eff : Receipt s post p xs len e keys addr v left right mode change out seq rev cashOut) :
    namesOf out.remaining = namesOf (witnesses s p xs) ∧ change.location.length = 27 := by
  have yes := eff.decision.2.2
  obtain ⟨order,sz⟩ := migration yes.1
  have credited := (BankWithdrawalMeta.credit _ _ _ _ _ yes.2.1.1).2
  have eq := congrArg namesOf credited
  simp only [namesOf,List.map_map] at eq
  exact ⟨eq.symm.trans order,sz⟩

theorem present (distinct : (namesOf tail).Nodup) (mem : raw ∈ tail) :
    RiskWire.lookup tail raw.account.key = some raw := by
  induction tail with
  | nil => simp at mem
  | cons a rest ih =>
    rw [namesOf,List.map_cons,List.nodup_cons] at distinct
    rcases List.mem_cons.mp mem with rfl|inside
    · simp [RiskWire.lookup]
    · have ne : a.account.key ≠ raw.account.key := by
        intro eq
        exact distinct.1 (List.mem_map.mpr ⟨raw,inside,eq.symm⟩)
      simpa [RiskWire.lookup,ne] using ih distinct.2 inside

theorem read (names : namesOf items = namesOf (segment s p xs i m))
    (distinct : (namesOf tail).Nodup) (sub : ∀ a ∈ items, a ∈ tail)
    (readAt : ∀ j, i ≤ j → j < i+m →
      RiskWire.lookup tail (BankTable.record s p xs j).account.key = some (BankTable.record post p xs j)) :
    segment post p xs i m = items := by
  induction m generalizing i items with
  | zero =>
    simp [namesOf,segment] at names
    simp [segment,names]
  | succ m ih =>
    have step (z : SvmState) :
        segment z p xs i (m+1) = BankTable.record z p xs i :: segment z p xs (i+1) m := by
      rw [segment,List.range'_succ,List.map_cons];rfl
    rw [step] at names ⊢
    cases items with
    | nil => simp [namesOf] at names
    | cons a rest =>
      simp only [namesOf,List.map_cons,List.cons.injEq] at names
      have hit := present distinct (sub a (by simp))
      rw [names.1,readAt i (Nat.le_refl _) (by omega)] at hit
      rw [Option.some.inj hit,ih names.2 (fun r mem => sub _ (List.mem_cons_of_mem a mem))
        (fun j lo hi => readAt j (by omega) (by omega))]

end Program.BankReleaseOrder

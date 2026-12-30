import BankReleaseHalt

namespace Program.BankReleaseFailure
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseRun
open BankReleaseTail (Clean Fresh flag)
open scoped Classical
variable {ctx count n extra left right : Ptr} {b : ReleaseRoute.Slots} {e : Governance.Env}
    {addr : RiskWire.Keys} {fin dst z : SvmState}

open BankReleaseHalt (Halt)

def Failure (s post : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len code : Ptr) :=
  (xs.length < 7 ∧ code = Err.notEnoughAccountKeys ∧ post = s) ∨
  (255 < xs.length ∧ code = 6011 ∧ post = s) ∨
  (Fits xs ∧ (ReleaseRoute.inspect (layout p xs len) s = .err code post ∨
    ∃ t, ReleaseRoute.inspect (layout p xs len) s = .ok () t ∧
      ((len.toNat < 16 ∧ code = Err.invalidInstructionData ∧ post = t) ∨
        (16 ≤ len.toNat ∧
          ((¬ Clean xs ∧ code = 2040 ∧ post = t) ∨
            (Clean xs ∧ 71 < xs.length ∧ code = 6011 ∧ post = t) ∨
            (Clean xs ∧ xs.length ≤ 71 ∧ ¬ Fresh xs ∧ code = 6008 ∧ post = t) ∨
            (Clean xs ∧ xs.length ≤ 71 ∧ Fresh xs ∧ Halt s post (layout p xs len)
              (units s p xs len) (UInt64.ofNat xs.length) (flag xs) code))))))

theorem failed (h : Profile s p xs len e keys) (err : ReleaseSigned.entry p s = .err code post) :
    Failure s post p xs len code := by
  obtain ⟨few,many⟩ := limits h.wire.wire
  by_cases lo : xs.length < 7
  · rw [few lo] at err
    cases err
    exact .inl ⟨lo,rfl,rfl⟩
  by_cases hi : 255 < xs.length
  · rw [many hi] at err
    cases err
    exact .inr (.inl ⟨hi,rfl,rfl⟩)
  have fit : Fits xs := ⟨by omega,by omega⟩
  refine .inr (.inr ⟨fit,?_⟩)
  cases pre : ReleaseRoute.inspect (layout p xs len) s with
  | err c t =>
    rw [BankReleaseWire.route h.wire h.selector fit,body,CollectSequence.refused pre] at err
    exact .inl err
  | ok value t =>
    cases value
    refine .inr ⟨t,rfl,?_⟩
    by_cases wide : 16 ≤ len.toNat
    · refine .inr ⟨wide,?_⟩
      have frame := (BankReleaseShape.checked h.wire h.room fit.1 pre).2
      rw [routeAfter h.wire h.selector fit wide frame pre] at err
      split at err
      · rename_i clean
        split at err
        · rename_i count
          split at err
          · rename_i fresh
            refine .inr (.inr (.inr ⟨clean,count,fresh,BankReleaseHalt.stopped ?_⟩))
            rw [BankReleaseHalt.route,CollectSequence.bind pre]
            exact err
          · rename_i stale
            cases err
            exact .inr (.inr (.inl ⟨clean,count,stale,rfl,rfl⟩))
        · cases err
          exact .inr (.inl ⟨clean,by omega,rfl,rfl⟩)
      · rename_i dirty
        cases err
        exact .inl ⟨dirty,rfl,rfl⟩
    · have short : SolanaM.require (len >= 16) Err.invalidInstructionData t =
          .err Err.invalidInstructionData t := by
        simp [SolanaM.require,UInt64.le_iff_toNat_le,wide];rfl
      rw [BankReleaseWire.route h.wire h.selector fit,body,CollectSequence.bind pre,
        CollectSequence.refused short] at err
      cases err
      exact .inl ⟨by omega,rfl,rfl⟩

end Program.BankReleaseFailure

import BankSetupFresh

namespace Program.BankSetupRisk
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable ObserveRiskRoute
abbrev cap (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len : Ptr) :=
  BankSetupForm.confidence (Observation.arguments (message s p xs len))

structure Layout (xs : List SerializedAccSpec) (id : Pubkey) (len : Ptr) : Prop where
  count : xs.length = 7
  wide : 10 ≤ len
  parents : Prefix xs id
  dst : (descriptor xs 5).isDup = false
  sys : (descriptor xs 6).isDup = false
  empty : (descriptor xs 5).lamports = 0

theorem unique {id : Pubkey} (h : Layout xs id len) : BankOriginal.Unique xs := by
  intro i inside
  have := h.count
  have cases : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 := by omega
  rcases cases with rfl|rfl|rfl|rfl|rfl|rfl|rfl
  · exact h.parents.1.first
  · exact h.parents.1.config.original
  · exact h.parents.1.domain.original
  · exact h.parents.2.market.original
  · exact h.parents.2.state.original
  · exact h.dst
  · exact h.sys

variable (h : BankObserved.Input s p xs len) (tag : (message s p xs len).take 8 = riskTag)
include h tag

theorem input (wide : 10 ≤ len) :
    Observation.arguments (message s p xs len) = ObserveRisk.ix (cap s p xs len) ∧
    BytesAt s (OwnerPair.message p xs) (ObserveRisk.ix (cap s p xs len)) := by
  have enough : 10 ≤ len.toNat := UInt64.le_iff_toNat_le.mp wide
  have width : (message s p xs len).length = len.toNat := BankWire.length ..
  have cut : Observation.arguments (message s p xs len) = (message s p xs len).take 10 := by
    rw [Observation.arguments,ite_eq_left tag]
  have same : (message s p xs len).take 10 = ObserveRisk.ix (cap s p xs len) := by
    rw [cap,cut]
    apply BankSetupForm.risk (len := 10)
    · rw [List.length_take,Nat.min_eq_left (by omega)]
      rfl
    exact ⟨rfl,by rw [List.take_take];exact tag⟩
  exact ⟨cut.trans same,by rw [← same];exact BankWirePair.take (BankLayout.instruction h.wire h.low).2.1 10⟩

theorem required (room : 336 ≤ s.stackSp.toNat) (ok : ObserveSetup.entry p s = .ok () t) :
    Layout xs (receiver s p xs len) len ∧
    CreateFresh.Ready (row s p xs 0) (row s p xs 5) (row s p xs 6) 0 := by
  obtain ⟨count,wide,_⟩ := BankSetupGuard.riskPrefix h tag ok
  rw [route h.wire wide count _ (input h tag wide).2, execute,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨u,auth,call⟩ := ok
  obtain ⟨pre,f⟩ := checked (code := 6004) h (by omega) room auth
  simp only [bind_ok_iff,loadU16,rawLoadU16,SvmStep.ok.injEq,parts,OwnerContext.one] at call
  obtain ⟨_,_,⟨_,rfl⟩,_,fresh,_⟩ := call
  obtain ⟨_,dst,sys,zero,ready,_⟩ :=
    BankSetupFresh.required (i := 5) (j := 6) h f (by omega) (by omega) (by omega) fresh
  exact ⟨⟨count,wide,pre,dst,sys,zero⟩,ready⟩

theorem alias (room : 336 ≤ s.stackSp.toNat) {keys : Nat → Key}
    (canonical : BankAlias.Canonical xs keys)
    (inside : i < xs.length) (prior : j < i) (same : keys j = keys i) :
    ∃ code v, ObserveSetup.entry p s = .err code v ∧ OwnerReceipt.visible s (ObserveSetup.entry p s) = s := by
  apply BankShape.rollback
  rintro ⟨_,ok⟩
  have orig := unique (required h tag room ok).1 i inside
  have dup := (canonical.repeated i inside).mpr ⟨j,prior,same⟩
  rw [orig] at dup
  contradiction

end Program.BankSetupRisk

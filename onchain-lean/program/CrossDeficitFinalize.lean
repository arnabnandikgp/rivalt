import CrossDeficitClose

namespace Program.CrossDeficitFinalize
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

open CollectSequence (bind refused)
open CrossDeficitPlan (Track finish fits signal)
open CrossDeficitPublish (publish Published)
open CrossDeficitSteps (close)
open CrossDeficitCounters (room)
variable {s t u : SvmState} {ctx ma session prev n : Ptr} {a : Track}

open CrossDeficitClose (Inputs precheck covered fit grow rejected finishFit)
variable (h : Inputs s ctx ma session prev b rest xs a)
include h

theorem late (yes : finish b rest xs a) :
    ∃ t, Published s t ctx ma (dataPtr session) b xs a ∧
      close ctx ma session prev s =
        if fits b a then .ok () t else .err Err.invalidAccountData t := by
  have ok : covered b rest xs a := ⟨yes.1,yes.2.1⟩
  obtain ⟨t,done,posted⟩ := CrossDeficitPublish.committed h.report yes.2.2
  refine ⟨t,posted,?_⟩
  rw [CrossDeficitClose.parts,bind (RouteRule.wordLoad ..),bind ((grow h).mpr ok),bind done]
  exact finishFit h posted

theorem early (no : ¬finish b rest xs a) :
    ∃ code, close ctx ma session prev s = .err code s := by
  rw [CrossDeficitClose.parts,bind (RouteRule.wordLoad ..)]
  by_cases test : covered b rest xs a
  · rw [bind ((grow h).mpr test),publish,GovernRole.assoc]
    have lacks : ¬room b := fun ok => no ⟨test.1,test.2,ok⟩
    obtain ⟨_,fields⟩ := h.report.image
    have sid := fields.counter
    have rev : s.readU64 (ma+101) = word b.ma.raw 101 := OwnerRead.wordAt fields.margin 101
      (by have := fields.wide;omega)
    have guard : (word b.s.raw 90 != 0xffffffffffffffff && word b.ma.raw 101 != 0xffffffffffffffff) ≠ true := by
      rw [ne_eq,Bool.and_eq_true,bne_iff_ne,bne_iff_ne,DefaultPendingPolicy.room,DefaultPendingPolicy.room]
      exact lacks
    have fail : CrossDeficit.advance (dataPtr session) ma s = .err 6010 s := by
      rw [CrossDeficit.advance,bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),sid,rev,
        SolanaM.require,ite_eq_right guard]
      rfl
    exact ⟨_,refused fail _⟩
  · obtain ⟨code,fail⟩ := rejected h test
    exact ⟨code,refused fail _⟩

theorem accepted :
    ((∃ t, close ctx ma session prev s = .ok () t) ↔ finish b rest xs a ∧ fits b a) ∧
      (∀ t, close ctx ma session prev s = .ok () t → Published s t ctx ma (dataPtr session) b xs a) := by
  by_cases ok : finish b rest xs a
  · obtain ⟨t,receipt,run⟩ := late h ok
    rw [run]
    by_cases space : fits b a
    · rw [ite_eq_left space]
      exact ⟨⟨fun _ => ⟨ok,space⟩,fun _ => ⟨t,rfl⟩⟩,by intro v op;cases op;exact receipt⟩
    · rw [ite_eq_right space]
      refine ⟨⟨?_,fun good => (space good.2).elim⟩,?_⟩
      · rintro ⟨_,op⟩
        cases op
      · intro v op
        cases op
  · obtain ⟨code,run⟩ := early h ok
    simp [run,ok]

end Program.CrossDeficitFinalize

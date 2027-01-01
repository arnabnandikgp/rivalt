import CohortCloseDrawRun

namespace Program.CohortCloseDraw
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open CohortCloseRule (header)
open CohortCloseSettlement (budget drawOK)
open FlatDefaultRule (cap)
open CollectSequence (bind)
open FundSpec (Spec)
variable {q : CohortCloseWire.Slots} {b : CohortCloseRule.Bundle} {k : CohortClosePlan.Quote}
variable {s : SvmState} {rt : StartRule.Runtime}
open CohortCloseDrawInput (Input Space)
open CohortCloseDrawRoom (unchanged)
open CohortCloseDrawCall (Service sent)
open CohortCloseDrawWrite (written)
open CohortCloseDrawEffect (Written effect)
open CohortCloseDrawRun (run start balances)

variable (im : Input s q b) (hd : header rt b) (sp : Space q b)
    (sz : k.draw ≤ cap) (nz : k.draw ≠ 0)
    (depth : 416 < s.stackSp.toNat) (hi : s.stackSp.toNat ≤ STACK_MEM_HI.toNat)
    (service : Service s q b k)
include im hd sp sz nz depth hi service

/-- Positive cohort insurance draw. The budget is tested before Token.
The 128-bit journal and sequence limits are checked after Token. -/
theorem receipt :
    Spec s (run q k) (budget b k ∧ drawOK b k) (fun t => Written s t q b k) := by
  have pay := sent im hd sp depth hi service
  constructor
  · rintro ⟨ok,allow⟩
    obtain ⟨tok,pass⟩ := allow.resolve_left nz
    obtain ⟨u,run⟩ := pay.complete tok
    have mv := (pay.committed run).2
    obtain ⟨v,post,_⟩ := written im hd sp sz ok mv pass
    refine ⟨v,(start im hd sz).mpr ⟨ok,u,run,?_⟩⟩
    have test := (CohortCloseDrawRoom.test (t:=u) (unchanged im.i sp.i mv.1)
      (unchanged im.j sp.j mv.1) hd sz).mpr ⟨pass,rfl⟩
    rw [bind (balances mv hd sz ok),bind test]
    exact post
  · intro t op
    obtain ⟨ok,u,run,rest⟩ := (start im hd sz).mp op
    obtain ⟨tok,mv⟩ := pay.committed run
    rw [bind (balances mv hd sz ok),bind_ok_iff,OwnerContext.one] at rest
    obtain ⟨v,test,posted⟩ := rest
    obtain ⟨pass,rfl⟩ := (CohortCloseDrawRoom.test (unchanged im.i sp.i mv.1)
      (unchanged im.j sp.j mv.1) hd sz).mp test
    obtain ⟨z,hit,steps⟩ := written im hd sp sz ok mv pass
    rw [hit] at posted
    cases posted
    exact ⟨⟨ok,.inr ⟨tok,pass⟩⟩,effect sp hd nz mv steps⟩

theorem complete : (∃ t, run q k s = .ok () t) ↔ budget b k ∧ drawOK b k := by
  have proof := receipt im hd sp sz nz depth hi service
  exact ⟨fun ⟨_,hit⟩ => (proof.committed hit).1,proof.complete⟩

theorem refused (initial : SvmState) (deny : ¬(budget b k ∧ drawOK b k)) :
    ∃ code t, run q k s = .err code t ∧ OwnerReceipt.visible initial (run q k s) = initial := by
  cases op : run q k s with
  | ok a t => exact (deny ((complete im hd sp sz nz depth hi service).mp ⟨t,op⟩)).elim
  | err code t => exact ⟨code,t,rfl,rfl⟩

end Program.CohortCloseDraw

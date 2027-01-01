import PlacementExecutionRecord

namespace Program.PlacementFinancial
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
variable {s t : SvmState} {d p m r pid : Ptr} {e : Env} {dom a terms : Raw}

theorem parts : PlacementHeaders.financial d m r pid =
    (PlacementMargin.check d m pid >>= fun _ => PlacementExecutionRecord.check d m r pid) := by
  simp only [PlacementMargin.check,PlacementMargin.first,PlacementMargin.last,
    PlacementExecutionRecord.check,PlacementExecutionRecord.first,PlacementExecutionRecord.last,
    PlacementSeed.check,GovernRole.assoc]
  rfl

def Rule (e : Env) (dom terms a : Raw) :=
  PlacementMargin.Rule e dom terms ∧ PlacementExecutionRecord.Rule e dom terms a

theorem checked (h : PlacementMargin.Input s d m pid e dom terms)
    (im : Image s r a) (size : a.data.length = 124) (room : 192 ≤ s.stackSp.toNat)
    (service : ∀ u, PlacementMargin.check d m pid s = .ok () u → Derives e a (PlacementExecutionRecord.seeds a)
      (PlacementSeed.result u 0x63657865 (dataPtr r+10) r pid)) :
    Spec s (PlacementHeaders.financial d m r pid s) 192 (Rule e dom terms a) := by
  rw [parts]
  refine combine (b:=88) (g:=PlacementExecutionRecord.check d m r pid)
    (Q:=PlacementExecutionRecord.Rule e dom terms a) (PlacementMargin.checked h) (fun u ok fr => ?_)
  exact PlacementExecutionRecord.checked ⟨keyAfter h.domainKey fr,after h.image fr,
    after im fr,keyAfter h.program fr,size,h.width,by have := fr.level;omega,service u ok⟩

end Program.PlacementFinancial

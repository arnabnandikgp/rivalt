import PlacementBankOrder

namespace Program.PlacementBankStep
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open MakerClock (ptr start stamp)
open PlacementBankInput (slots rows)
open PlacementRoute (headers commit)
variable {s t u : SvmState} {p len height : Ptr} {xs : List SerializedAccSpec}
    {e : Governance.Env} {b : Bool}
open PlacementBankClock
open PlacementBankOrder (branch)
open PlacementBankEntry (Admit)
open PlacementRawEntry (Required)
open PlacementRefusal (Rejected)

def Ready (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (len height : Ptr)
    (e : Governance.Env) (b : Bool) :=
  Required s p xs len ∧ Admit e s p xs len height b ∧
  PlacementOrderAccount.Valid (rows s p xs).order e.runtime.clearing b

variable (h : PlacementRawEntry.Runtime s p xs len e)
include h

theorem rejected (bad : ∀ b, ¬ Ready s p xs len height e b) :
    Rejected s p height := by
  by_cases entered : Required s p xs len ∧ ∃ b, Admit e s p xs len height b
  · obtain ⟨req,b,gate⟩ := entered
    have i := PlacementRawEntry.input h req
    obtain ⟨v,ok⟩ := (PlacementBankInput.fixed i).iff.mpr gate.2.1
    have fr := (PlacementBankInput.fixed i).frame v ok
    have images := PlacementBankInput.images i
    have d := PlacementAccess.checked i.wire i.low i.many gate.1 ok
      (after images.ma fr).bytes images.maSize height
    have yes := (PlacementAccess.policy ..).mpr gate.2.2
    rw [yes] at d
    obtain ⟨code,w,err,same⟩ := PlacementBankOrder.refuse i fr (b:=b)
      (fun got => bad b ⟨req,gate,got⟩)
    exact ⟨code,w,d.trans err,same⟩
  · exact PlacementRawEntry.rejected h entered

variable (clock : Runtime s e)
include clock

theorem accepted : PlacementEntry.run p height s = .ok () u ↔
    ∃ b, Ready s p xs len height e b ∧ ∀ t, headers p len xs s = .ok () t →
      Read s t e ∧ branch p len xs b (ptr t) (stamp t) = .ok () u := by
  rw [PlacementRawEntry.accepted h]
  constructor
  · rintro ⟨req,b,gate,next⟩
    have i := PlacementRawEntry.input h req
    obtain ⟨v,ok⟩ := (PlacementBankInput.fixed i).iff.mpr gate.2.1
    obtain ⟨fr,step⟩ := next v ok
    have rd := read clock i.low fr
    obtain ⟨valid,run⟩ := (PlacementBankOrder.accepted i fr rd).mp step
    refine ⟨b,⟨req,gate,valid⟩,?_⟩
    intro w done
    rw [ok] at done
    cases done
    exact ⟨rd,run⟩
  · rintro ⟨b,⟨req,gate,valid⟩,next⟩
    have i := PlacementRawEntry.input h req
    refine ⟨req,b,gate,?_⟩
    intro v ok
    have fr := (PlacementBankInput.fixed i).frame v ok
    obtain ⟨rd,run⟩ := next v ok
    exact ⟨fr,(PlacementBankOrder.accepted i fr rd).mpr ⟨valid,run⟩⟩

end Program.PlacementBankStep

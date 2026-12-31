import PlacementBankListing

namespace Program.PlacementBankCheck
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
open PlacementBank
variable {s t : SvmState} {p : Slots} {y : Rows} {e : Env}
open PlacementBankListing

def Priced (e : Env) (y : Rows) :=
  Listed e y ∧ PlacementRisk.Rule e y.dom y.market y.risk

def Mapped (e : Env) (y : Rows) :=
  Priced e y ∧ Registry.layoutOK e y.layout ∧ PlacementLayout.Fields y.dom y.market y.layout

def Funded (e : Env) (y : Rows) :=
  Mapped e y ∧ PlacementFinancial.Rule e y.dom y.ma y.exec

def Rule (e : Env) (y : Rows) :=
  Funded e y ∧ y.order.account.writable = true

variable (h : Images s p e y) (a : Responses s p e y)
include h a

theorem snapshot : Spec s (priced p s) 464 (Priced e y) := by
  have step (u : SvmState) (ok : listed p s = .ok () u) (fr : Frame s u 352) :
      Spec u (PlacementHeaders.snapshot p.dom p.market p.risk p.pid u) 112
        (PlacementRisk.Rule e y.dom y.market y.risk) :=
    PlacementRisk.checked ⟨keyAfter h.dom.info.address fr,after h.market fr,after h.risk fr,
      keyAfter h.program fr,h.riskSize,h.marketSize,by have := fr.level;have := h.room;omega,
      a.risk u ok⟩
  exact combine (listing h a) step

theorem layout : Spec s (mapped p s) 560 (Mapped e y) := by
  have step (u : SvmState) (ok : priced p s = .ok () u) (fr : Frame s u 464) :
      Spec u (PlacementHeaders.layout p.dom p.market p.layout p.pid u) 96
        (Registry.layoutOK e y.layout ∧ PlacementLayout.Fields y.dom y.market y.layout) :=
    PlacementLayout.checked ⟨after h.layout fr,keyAfter h.program fr,h.layoutSize,
      by have := fr.level;have := h.room;omega,a.layout u ok⟩
      (keyAfter h.dom.info.address fr) (after h.market fr) h.marketSize
  exact combine (snapshot h a) step

theorem accounts : Spec s (funded p s) 752 (Funded e y) := by
  have step (u : SvmState) (ok : mapped p s = .ok () u) (fr : Frame s u 560) :
      Spec u (PlacementHeaders.financial p.dom p.ma p.exec p.pid u) 192
        (PlacementFinancial.Rule e y.dom y.ma y.exec) := by
    have level := fr.level
    have room := h.room
    exact PlacementFinancial.checked ⟨keyAfter h.dom.info.address fr,after h.ma fr,
      keyAfter h.program fr,h.maSize,by omega,a.margin u ok⟩ (after h.exec fr) h.execSize
      (by omega) (a.execution u ok)
  exact combine (layout h a) step

theorem checked : Spec s (fixed p s) 752 (Rule e y) := by
  rw [parts]
  exact combine (accounts h a) (fun _ _ fr => asSpec (last h fr))

end Program.PlacementBankCheck

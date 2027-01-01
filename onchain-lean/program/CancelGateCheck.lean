import CancelGateBank

namespace Program.CancelGateCheck
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
open CancelGateBank
variable {s t : SvmState} {p : Slots} {y : Rows} {e : Env}

theorem first (h : Images s p e y) (t : SvmState) :
    start p s = .ok () t ↔ y.actor.signer = true ∧ t = s := by
  simp only [start,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireSigner_ok_iff]
  constructor
  · rintro ⟨_,⟨_,rfl⟩,sig,eq⟩
    exact ⟨h.signer.mp sig,eq⟩
  · rintro ⟨sig,rfl⟩
    exact ⟨_,⟨h.marker,rfl⟩,h.signer.mpr sig,rfl⟩

theorem last (h : Images s p e y) (fr : Frame s t 464) (u : SvmState) :
    finish p t = .ok () u ↔ y.order.account.writable = true ∧ u = t := by
  have marker := (fr.keep p.order h.order.above).trans h.order.marker
  have w : t.readU8 (p.order+ABI.accIsWritableOffset) ≠ 0 ↔ y.order.account.writable = true := by
    rw [SvmState.readU8,fr.keep _ h.high]
    exact h.writable
  simp only [finish,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireWritable_ok_iff]
  constructor
  · rintro ⟨_,⟨_,rfl⟩,write,eq⟩
    exact ⟨w.mp write,eq⟩
  · rintro ⟨write,rfl⟩
    exact ⟨_,⟨marker,rfl⟩,w.mpr write,rfl⟩

def Listed (e : Env) (y : Rows) :=
  (y.actor.signer = true ∧ Governance.domain e y.dom = true) ∧
    Governance.market e y.dom y.market = true

def Mapped (e : Env) (y : Rows) :=
  Listed e y ∧ Registry.layoutOK e y.layout ∧ PlacementLayout.Fields y.dom y.market y.layout

def Funded (e : Env) (y : Rows) :=
  Mapped e y ∧ PlacementFinancial.Rule e y.dom y.ma y.exec

def Rule (e : Env) (y : Rows) :=
  Funded e y ∧ y.order.account.writable = true

variable (h : Images s p e y) (a : Responses s p e y)
include h a

theorem identity : Spec s (CancelGateBank.domain p s) 88
    (y.actor.signer = true ∧ Governance.domain e y.dom = true) :=
  before (first h) (CreateMargin.checked ⟨h.dom,h.domSize,h.program,by have := h.room;omega,a.domainKey⟩)

theorem listing : Spec s (listed p s) 176 (Listed e y) := by
  have step (u : SvmState) (ok : CancelGateBank.domain p s = .ok () u) (fr : Frame s u 88) :
      Spec u (CancelGate.listing p.dom p.market p.pid u) 88 (Governance.market e y.dom y.market = true) := by
    have market : CreateLayoutGuard.Market u p.market p.pid e y.market :=
      ⟨after h.market fr,keyAfter h.program fr,h.marketSize,
        by have := fr.level;have := h.room;omega,a.market u ok⟩
    have link (v : SvmState) (_ : Create.marketRecord p.market p.pid u = .ok () v)
        (frame : Frame u v 88) :
        Spec v (requireKeyEq (dataPtr p.market+10) (keyPtr p.dom) 2001 v) 0
          (key y.market 10 = y.dom.account.key) := by
      apply asSpec
      intro w
      rw [requireKeyEq_ok_iff]
      exact and_congr (GovernInput.linked (after market.info frame)
        (keyAfter h.dom.info.address (compose fr frame)) 10 (by rw [h.marketSize];decide)) Iff.rfl
    apply GovernCheck.change (combine (CreateLayoutGuard.listed market) link)
    simp only [Governance.market,Bool.and_eq_true,beq_iff_eq]
    rfl
  exact combine (identity h a) step

theorem layout : Spec s (mapped p s) 272 (Mapped e y) := by
  have step (u : SvmState) (ok : listed p s = .ok () u) (fr : Frame s u 176) :
      Spec u (PlacementHeaders.layout p.dom p.market p.layout p.pid u) 96
        (Registry.layoutOK e y.layout ∧ PlacementLayout.Fields y.dom y.market y.layout) :=
    PlacementLayout.checked ⟨after h.layout fr,keyAfter h.program fr,h.layoutSize,
      by have := fr.level;have := h.room;omega,a.layout u ok⟩
      (keyAfter h.dom.info.address fr) (after h.market fr) h.marketSize
  exact combine (listing h a) step

theorem accounts : Spec s (funded p s) 464 (Funded e y) := by
  have step (u : SvmState) (ok : mapped p s = .ok () u) (fr : Frame s u 272) :
      Spec u (PlacementHeaders.financial p.dom p.ma p.exec p.pid u) 192
        (PlacementFinancial.Rule e y.dom y.ma y.exec) := by
    have level := fr.level
    have room := h.room
    exact PlacementFinancial.checked ⟨keyAfter h.dom.info.address fr,after h.ma fr,
      keyAfter h.program fr,h.maSize,by omega,a.margin u ok⟩ (after h.exec fr) h.execSize
      (by omega) (a.execution u ok)
  exact combine (layout h a) step

theorem checked : Spec s (fixed p s) 464 (Rule e y) := by
  rw [parts]
  exact combine (accounts h a) (fun _ _ fr => asSpec (last h fr))

end Program.CancelGateCheck

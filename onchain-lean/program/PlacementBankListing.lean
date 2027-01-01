import PlacementBank

namespace Program.PlacementBankListing
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
open PlacementBank
variable {s t : SvmState} {p : Slots} {y : Rows} {e : Env}

theorem first (h : Images s p e y) (t : SvmState) :
    start p s = .ok () t ↔ y.actor.signer = true ∧ t = s := by
  simp only [start,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,requireSigner_ok_iff]
  constructor
  · rintro ⟨_,⟨_,rfl⟩,sig,eq⟩
    exact ⟨h.signer.mp sig,eq⟩
  · rintro ⟨sig,rfl⟩
    exact ⟨_,⟨h.marker,rfl⟩,h.signer.mpr sig,rfl⟩

theorem last (h : Images s p e y) (fr : Frame s t 752) (u : SvmState) :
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

def Signed (e : Env) (y : Rows) :=
  (y.actor.signer = true ∧ Governance.domain e y.dom = true) ∧ PlacementSigning.Rule e y.dom y.sig

def Listed (e : Env) (y : Rows) :=
  Signed e y ∧ PlacementListing.Rule e y.dom y.market y.status

variable (h : Images s p e y) (a : Responses s p e y)
include h a

theorem identity : Spec s (PlacementBank.domain p s) 88
    (y.actor.signer = true ∧ Governance.domain e y.dom = true) :=
  before (first h) (CreateMargin.checked ⟨h.dom,h.domSize,h.program,by have := h.room;omega,a.domainKey⟩)

theorem signature : Spec s (signed p s) 176 (Signed e y) := by
  have step (u : SvmState) (ok : PlacementBank.domain p s = .ok () u) (fr : Frame s u 88) :
      Spec u (PlacementHeaders.signing p.dom p.sig p.pid u) 88 (PlacementSigning.Rule e y.dom y.sig) :=
    PlacementSigning.checked ⟨keyAfter h.dom.info.address fr,after h.sig fr,keyAfter h.program fr,
      h.sigSize,by have := fr.level;have := h.room;omega,a.signing u ok⟩
  exact combine (identity h a) step

theorem listing : Spec s (listed p s) 352 (Listed e y) := by
  have step (u : SvmState) (ok : signed p s = .ok () u) (fr : Frame s u 176) :
      Spec u (PlacementHeaders.listing p.dom p.market p.status p.pid u) 176
        (PlacementListing.Rule e y.dom y.market y.status) := by
    have room := h.room
    have level := fr.level
    exact PlacementListing.checked ⟨⟨after h.market fr,keyAfter h.program fr,h.marketSize,
      by omega,a.market u ok⟩,keyAfter h.dom.info.address fr,after h.status fr,h.statusSize,
      by omega,a.state u ok⟩
  exact combine (signature h a) step

end Program.PlacementBankListing

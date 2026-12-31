import PlacementSigning
import ObserveMarket

namespace Program.PlacementListing
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck
open AccountView (keyPtr dataPtr)
variable {s t : SvmState} {d p m r pid : Ptr} {e : Env} {dom a terms : Raw}
open ObserveMarket (stateKey)

def links (d m p pid : Ptr) : SolanaM Unit := do
  requireKeyEq (dataPtr m+10) (keyPtr d) 2001
  Govern.record p pid 51 0xc2a4605fd77b7d00 6007

def active (m p : Ptr) : SolanaM Unit := do
  requireKeyEq (dataPtr p+10) (keyPtr m) 2001
  SolanaM.require ((← loadU8 (dataPtr p) 50) == 2) 6007

def Rule (e : Env) (dom terms a : Raw) :=
  Governance.market e dom terms ∧ Governance.state e terms a ∧ byte a 50 = 2

theorem last (addr : Address.Stored s (keyPtr m) terms.account.key) (im : Image s p a)
    (size : a.data.length = 51) :
    active m p s = .ok () t ↔ (key a 10 = terms.account.key ∧ byte a 50 = 2) ∧ t = s := by
  have y := GovernInput.linked im addr 10 (by omega)
  have read : loadU8 (dataPtr p) 50 s = .ok (byte a 50) s := by
    have eq : s.readU8 (dataPtr p+50) = byte a 50 := AccountImage.asByte im.bytes 50 (by omega)
    rw [← eq];rfl
  rw [active,bind_ok_iff,OwnerContext.one]
  simp only [requireKeyEq_ok_iff]
  constructor
  · rintro ⟨u,⟨yes,eq⟩,tail⟩
    subst u
    rw [CollectSequence.bind read,require_ok_iff,beq_iff_eq] at tail
    exact ⟨⟨y.mp yes,tail.1⟩,tail.2⟩
  · rintro ⟨⟨yes,ok⟩,eq⟩
    refine ⟨s,⟨y.mpr yes,rfl⟩,?_⟩
    rw [CollectSequence.bind read,require_ok_iff,beq_iff_eq]
    exact ⟨ok,eq⟩

theorem parts (d m p pid : Ptr) :
    PlacementHeaders.listing d m p pid = (do
      Create.marketRecord m pid
      links d m p pid
      stateKey m p pid
      active m p : SolanaM Unit) := by
  simp only [links,stateKey,GovernRole.assoc]
  rfl

theorem checked (h : ObserveMarket.View s d m p pid e dom terms a) :
    Spec s (PlacementHeaders.listing d m p pid s) 176 (Rule e dom terms a) := by
  have guard (u : SvmState) (ok : Create.marketRecord m pid s = .ok () u) (fr : Frame s u 88) :
      Spec u ((links d m p pid >>= fun _ => stateKey m p pid >>= fun _ => active m p) u) 88
        (key terms 10 = dom.account.key ∧ Governance.state e terms a ∧ byte a 50 = 2) := by
    have market := after h.market.info fr
    have st := after h.status fr
    have x := GovernInput.linked market (keyAfter h.domain fr) 10 (by rw [h.market.size];decide)
    have front (v : SvmState) : links d m p pid u = .ok () v ↔
        (key terms 10 = dom.account.key ∧ Header e a 51 0xc2a4605fd77b7d00) ∧ v = u := by
      have cfg := GovernInput.record (e:=e) (t:=v) st (keyAfter h.market.id fr) 51
        0xc2a4605fd77b7d00 h.size (by rw [h.size];decide) 6007
      rw [links,bind_ok_iff,OwnerContext.one]
      simp only [requireKeyEq_ok_iff]
      constructor
      · rintro ⟨w,⟨pre,eq⟩,step⟩
        subst w
        exact ⟨⟨x.mp pre,(cfg.mp step).1⟩,(cfg.mp step).2⟩
      · rintro ⟨⟨pre,head⟩,same⟩
        exact ⟨u,⟨x.mpr pre,rfl⟩,cfg.mpr ⟨head,same⟩⟩
    have room := h.room
    have lev := fr.level
    have addr := ObserveMarket.state m terms st (by omega) (h.lookup u ok)
    have endStep (v : SvmState) (_ : stateKey m p pid u = .ok () v) (f : Frame u v 88) :
        Spec v (active m p v) 0 (key a 10 = terms.account.key ∧ byte a 50 = 2) :=
      asSpec (fun _ => last (terms:=terms) (keyAfter market.info.address f) (after st f) h.size)
    apply GovernCheck.change (before front (combine addr endStep))
    simp only [Header,Governance.state,Bool.and_eq_true,beq_iff_eq,GovernContract.record_iff,
      GovernContract.Record,and_assoc]
    rfl
  rw [parts]
  apply GovernCheck.change (combine (CreateLayoutGuard.listed h.market) guard)
  simp only [Rule,Governance.market,Bool.and_eq_true,beq_iff_eq,and_assoc]
  rfl

end Program.PlacementListing

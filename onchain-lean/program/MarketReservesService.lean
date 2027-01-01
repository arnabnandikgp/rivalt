import MarketReservesFinish

namespace Program.MarketReservesService
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps)
open MarketReservesWire (Slots slots)
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (asBytes)
variable {s t u v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row} {q : Slots} {k : Bumps}
open MarketReservesHeader (Images)
open MarketReservesSpace (Layout)
open MarketReservesRule (header parents authSeeds)
open MarketReservesWire (resolve)
open MarketReservesAuthority (Response Located args)
open MarketReservesFunds (Trace Paid)
open MarketReservesParents (Responses run)
open MarketReservesFind (Lookup)
open GovernInput (Frame)
variable {i f : SvmState} {vb ib fb pb : UInt8}

/-- External System and classic Token behavior is limited to reached
calls. Search and derivation use the supplied runtime's address tables.
The 408 bytes are required after the last allocation, before the three
parent checks and the insurance authority search. -/
structure Service (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) : Prop where
  bank : MarketReservesFunds.Bank s q (resolve s q) rt b
  rate : rt.rate = s.rent.lamportsPerByteYear.toNat
  queries : ∀ v i f t vb ib fb pb, Trace s v i f t q (resolve s q) vb ib fb pb →
    408 ≤ t.stackSp.toNat ∧ Responses t q rt b ∧
    ∀ u, run q t = .ok () u → Response u q rt b

structure Ready (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) : Prop where
  contract : Service s q rt b
  images : Images s q rt b
  layout : Layout q b
  head : header rt b
  auth : Located q (resolve s q)

variable (h : Ready s q rt b)
include h

theorem payer : MarketReservesPay.Valid b.g b.sys :=
  ⟨h.head.1,h.head.2.1,h.head.2.2.2.2.2.2.2.1,h.head.2.2.2.2.2.2.2.2.1⟩

theorem balance : CreateBank.funds s q.g = b.g.funds.toNat :=
  congrArg UInt64.toNat h.images.g.balance

theorem prepared (trace : Trace s v i f t q (resolve s q) vb ib fb pb)
    (paid : Paid s v i f t q rt b) :
    GovernCheck.Spec t (run q t) 248 (parents rt b) ∧
    ∀ u, run q t = .ok () u →
      Lookup u (args u q) (resolve s q) q.pid 2 rt b.auth (authSeeds b) := by
  obtain ⟨room,responses,later⟩ := h.contract.queries _ _ _ _ _ _ _ _ trace
  have im := MarketReservesAccount.inputs h.layout h.images paid
  have spec := MarketReservesParents.checked im h.head responses (by omega)
  refine ⟨spec,?_⟩
  intro u ok
  have fr := spec.frame u ok
  have lev := fr.level
  have w := MarketReservesAccount.before h.layout h.images paid
  have post : Address.Stored t (keyPtr (resolve s q)) b.auth.raw.account.key := by
    have low := MarketReservesAccount.stack h.images paid
    have g := h.layout.low
    have coin := h.layout.coin
    have left := h.auth.1
    exact ⟨by omega,w.bytesAt h.images.auth.bytes left (by rw [width];exact h.auth.2)⟩
  exact ⟨MarketReservesAuthority.scratch (by omega) _,by decide,GovernInput.keyAfter post fr,later _ ok⟩

theorem ready (paid : Paid s v i f t q rt b) (fr : Frame t u 408) (k : Bumps) :
    ∃ w, MarketReservesFinish.write q k u = .ok () w ∧ MarketReservesFinish.Saved u w q b k := by
  have im := MarketReservesAccount.inputs h.layout h.images paid
  have a := MarketReservesAccount.allocations h.layout h.images paid
  have low := MarketReservesAccount.stack h.images paid
  exact MarketReservesFinish.written h.head h.layout (im.later fr)
    (MarketReservesFinish.later a low h.layout fr) k

end Program.MarketReservesService

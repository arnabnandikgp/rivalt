import AdlPermitLive

namespace Program.AdlPermitAudit
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitFields (Data Width)
open AdlPermitLive (Active Clock live)
open AdlPermitGuard (Approved)
open AdlPermitWitnessed (Ready Exact)
open GovernInput (Frame below compose)
open GovernCheck (Spec)
variable {slot : UInt64}

structure Check (s : SvmState) (step : SvmStep Unit) (limit : Nat) (P : Prop) : Prop where
  iff : GovernProof.Success step ↔ P
  frame : ∀ t, step = .ok () t → ∃ n, n ≤ limit ∧ Frame s t n

theorem budget {step : SvmStep Unit} {P : Prop} {n cap : Nat}
    (h : Spec s step n P) (le : n ≤ cap) : Check s step cap P :=
  ⟨h.iff,fun t op => ⟨n,le,h.frame t op⟩⟩

theorem seq {f g : SolanaM Unit} {i j : Nat} {P Q : Prop}
    (first : Check s (f s) i P)
    (next : ∀ t n, f s = .ok () t → n ≤ i → Frame s t n → P → Check t (g t) j Q) :
    Check s ((f >>= fun _ => g) s) (i+j) (P ∧ Q) := by
  have after (t : SvmState) (op : f s = .ok () t) :
      ∃ n, n ≤ i ∧ Frame s t n ∧ Check t (g t) j Q := by
    obtain ⟨n,le,fr⟩ := first.frame t op
    exact ⟨n,le,fr,next t n op le fr (first.iff.mp ⟨t,op⟩)⟩
  constructor
  · constructor
    · rintro ⟨u,run⟩
      obtain ⟨⟨⟩,t,op,tail⟩ := (bind_ok_iff ..).mp run
      obtain ⟨_,_,_,h⟩ := after t op
      exact ⟨first.iff.mp ⟨t,op⟩,h.iff.mp ⟨u,tail⟩⟩
    · rintro ⟨p,q⟩
      obtain ⟨t,op⟩ := first.iff.mpr p
      obtain ⟨_,_,_,h⟩ := after t op
      obtain ⟨u,tail⟩ := h.iff.mpr q
      exact ⟨u,(bind_ok_iff ..).mpr ⟨(),t,op,tail⟩⟩
  · intro u run
    obtain ⟨⟨⟩,t,op,tail⟩ := (bind_ok_iff ..).mp run
    obtain ⟨n,le,fr,h⟩ := after t op
    obtain ⟨m,lim,g⟩ := h.frame u tail
    exact ⟨n+m,by omega,compose fr g⟩

def run (q : Slots) (n : Ptr) : SolanaM Unit := do
  live q
  AdlPermitWitness.checkLeg (dataPtr q.ip)
  AdlPermitWitness.membership q.pid q.first n (dataPtr q.ip) (dataPtr q.l) (dataPtr q.r)

abbrev Service (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) (rest : List Row) :=
  ∀ t u, live q s = .ok () t → AdlPermitWitness.checkLeg (dataPtr q.ip) t = .ok () u →
    AdlPermitWitnessed.Service u q.pid (dataPtr q.ip) (dataPtr q.l) (dataPtr q.r)
      q.first rt b.ip.raw b.l.raw b.r.raw rest

abbrev Valid (s : SvmState) (q : Slots) (rt : Runtime) (slot : UInt64) (msg : Bytes)
    (b : Bundle) (rest : List Row) :=
  Active rt slot msg b ∧ Approved b.ip.raw ∧ AdlPermitExposure.aligned b.r.raw b.l.raw ∧
  Exact s q.first rest ∧
  AdlPermitExposure.witnessed rt b.ip.raw b.l.raw b.r.raw rest = true

theorem checked (clock : Clock s rt slot) (room : 528 ≤ s.stackSp.toNat)
    (im : Data s q b) (w : Width b) (ix : BytesAt s q.ix msg) (high : s.stackSp.toNat ≤ q.ix.toNat)
    (form : form msg) (acc : Ready s q.pid q.first rt rest) (small : rest.length < 2^64)
    (svc : Service s q rt b rest) :
    Check s (run q (UInt64.ofNat rest.length) s) 528 (Valid s q rt slot msg b rest) := by
  have one := AdlPermitLive.checked clock (by omega) im w ix high form
  unfold run Valid
  refine seq (j:=488) (budget one (Nat.le_refl _)) ?_
  intro t n op le fr active
  have level := fr.level
  have data := im.later fr
  have two := AdlPermitGuard.legCheck data.ip.bytes w.ip data.ip.above (by omega)
  refine seq (j:=440) (budget two (CancelPriorGate.cost ..)) ?_
  intro u m step cap f good
  have level' := f.level
  have all := compose fr f
  have pre := im.later all
  have input : AdlPermitGuard.Data u (dataPtr q.ip) (dataPtr q.l) (dataPtr q.r)
      b.ip.raw b.l.raw b.r.raw :=
    ⟨pre.ip.bytes,w.ip,pre.ip.above,pre.l.bytes,w.l,pre.l.above,pre.r.bytes,w.r,pre.r.above⟩
  have last := AdlPermitWitnessed.checked input (by omega) good (AdlPermitLive.consequence active clock).1
    (AdlPermitWitnessed.later acc all) (svc _ _ op step) small
  have eq : Exact u q.first rest ↔ Exact s q.first rest := by
    unfold Exact
    rw [all.keep _ acc.1]
  exact budget (GovernCheck.change last (by rw [eq]))
    (by unfold AdlPermitWitnessed.cost;split <;> decide)

end Program.AdlPermitAudit

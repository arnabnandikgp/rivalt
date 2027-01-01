import DefaultPendingWitnessed
import AdlPermitEligibility

/-! Shared live valuation for the two default instructions, after reading
the clock. No historical debt or historical quantity enters this test. -/
namespace Program.DefaultPendingAudit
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
open AdlPermitGuard (Approved)
open AdlPermitWitnessed (Ready Exact)
open GovernInput (Frame below compose)
open AdlPermitAudit (Check seq budget)

def run (q : Slots) (n : Ptr) : SolanaM Unit := do
  AdlPermitWitness.checkLeg (dataPtr q.ip)
  DefaultPendingWitness.membership q.pid q.first n (dataPtr q.ip) (dataPtr q.l) (dataPtr q.r)

abbrev Service (s : SvmState) (q : Slots) (rt : Runtime) (b : Bundle) (rest : List Row) :=
  ∀ u, AdlPermitWitness.checkLeg (dataPtr q.ip) s = .ok () u →
    DefaultPendingWitnessed.Service u q.pid (dataPtr q.ip) (dataPtr q.l) (dataPtr q.r)
      q.first rt b.ip.raw b.l.raw b.r.raw rest

abbrev Valid (s : SvmState) (q : Slots) (rt : Runtime)
    (b : Bundle) (rest : List Row) :=
  Approved b.ip.raw ∧ AdlPermitExposure.aligned b.r.raw b.l.raw ∧
  Exact s q.first rest ∧
  DefaultPendingWitnessed.prior rt b.ip.raw b.l.raw b.r.raw rest = true

theorem checked (room : 488 ≤ s.stackSp.toNat)
    (im : Data s q b) (w : Width b) (acc : Ready s q.pid q.first rt rest)
    (small : rest.length < 2^64) (svc : Service s q rt b rest) :
    Check s (run q (UInt64.ofNat rest.length) s) 488 (Valid s q rt b rest) := by
  unfold run Valid
  have two := AdlPermitGuard.legCheck im.ip.bytes w.ip im.ip.above (by omega)
  refine seq (j:=440) (budget two (CancelPriorGate.cost ..)) ?_
  intro u m step cap all good
  have level := all.level
  have pre := im.later all
  have input : AdlPermitGuard.Data u (dataPtr q.ip) (dataPtr q.l) (dataPtr q.r)
      b.ip.raw b.l.raw b.r.raw :=
    ⟨pre.ip.bytes,w.ip,pre.ip.above,pre.l.bytes,w.l,pre.l.above,pre.r.bytes,w.r,pre.r.above⟩
  have last := DefaultPendingWitnessed.checked input (by omega) good
    (AdlPermitWitnessed.later acc all) (svc _ step) small
  have eq : Exact u q.first rest ↔ Exact s q.first rest := by
    unfold Exact
    rw [all.keep _ acc.1]
  exact budget (GovernCheck.change last (by rw [eq]))
    (by unfold AdlPermitWitnessed.cost;split <;> decide)

end Program.DefaultPendingAudit

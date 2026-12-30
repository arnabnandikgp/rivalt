import BankObservationResult

namespace Program.BankObservationMark
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open BankWire BankTable BankAuthority BankActivationClock BankActivationResult
variable {s t u v : SvmState} {p q len mp sp ap feed clock code : Ptr}
    {xs : List SerializedAccSpec} {e : Env} {lookup : Derive} {keys : Nat → Key}
    {c : RiskWire.Clock} {m st a b f d : Raw}
open BankObservationPrice
open BankObservationTime
open BankObservationResult OwnerEvents

theorem chain {authenticate test finish : SolanaM Unit} {read : SolanaM UInt64}
    {guard next : Option Ptr} (ok : authenticate s = .ok () t)
    (call : read t = .ok 0 u) (before : test u = response u guard)
    (after : outcome (finish u) = next) :
    outcome ((do
      authenticate
      Owner.check ((← read) == 0)
      test
      finish : SolanaM Unit) s) = guard.or next := by
  have pass : Owner.check true u = .ok () u := rfl
  simp only [Bind.bind,SolanaM.bind,ok,call,beq_self_eq_true,pass,before]
  cases guard with
  | some => rfl
  | none => exact after

theorem combine (ok : Observe.feedAccount mp feed s = .ok () t)
    (call : getClock clock t = .ok 0 u)
    (test : Observe.approve mp sp ap feed clock u = response u (approval c m st a f))
    (last : outcome (ObservePublish.publish mp sp ap feed clock u) = increment a) :
    outcome (Observe.refresh mp sp ap feed clock s) = expected c m st a f := by
  rw [ObserveRefresh.parts]
  exact chain (authenticate := Observe.feedAccount mp feed) (read := getClock clock)
    (test := Observe.approve mp sp ap feed clock) (finish := ObservePublish.publish mp sp ap feed clock)
    ok call test last

theorem classification (h : ObserveRefresh.Linked s mp sp ap feed clock e lookup m st a f)
    (trusted : ObserveFeed.Trusted lookup m f) (id : field a 75 4 = field m 42 4) :
    outcome (Observe.refresh mp sp ap feed clock s) = expected e.clock m st a f := by
  have rule := ObserveFeed.decision h.feedData
  obtain ⟨t,ok⟩ := rule.iff.mpr trusted
  have frame := rule.frame _ ok
  have tr := frame.trace
  simp only [traceOf,Prod.mk.injEq] at tr
  obtain ⟨call,clk⟩ := ObserveTime.read h.place
    (by rw [tr.2.1,h.slot] : t.slot.toNat = e.clock.slot) (by rw [tr.1,h.now])
  obtain ⟨im,key⟩ := ObserveRefresh.inputs h frame clk
  have level := frame.level
  have above := h.above
  have size := h.room
  have high := h.stateHigh
  have order := h.layout.state
  have last := publish im key h.layout id (by rw [clk.sp];omega) (by omega) (by rw [clk.sp];omega)
  exact combine ok call (approve im) last

end Program.BankObservationMark

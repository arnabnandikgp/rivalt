import LaneCashLiveMask

namespace Program.LaneCashNewVisit
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan journal witnesses)
open LaneCashPrior (shard)
open Governance (Env)
open LaneCashDestination (location)
open LaneCashDestinationRule (Present)
open LaneCashPageTrace (Range)
open LaneCashLiveMask (visited)
open AccountView (dataPtr)
open CollectTable (input)
variable {s t u : SvmState} {ctx r acc p : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {raw : Raw} {k dest : Key} {plan : Plan} {cap : Ptr}

def Visit (s : SvmState) (ctx r : Ptr) (e : Env) (a : Accounts) (plan : Plan)
    (rows : List Raw) (k dest : Key) :=
  TickVisit.Inputs s ctx r (ctx+328) e a.execution a.layout (location a plan)
    (journal plan rows) (witnesses plan ++ [k]) dest

theorem key (h : Visit s ctx r e a plan rows k dest) :
    Venue.Tick.pageKey e a.layout (shard a) (location a plan) = some dest := by
  have hi := h.view.hi
  obtain ⟨u,_,_,_,op⟩ := TickAddress.returned h.room h.view.lo (by omega) h.key
  change (e.derive (TickHeader.seeds a.layout (shard a) (location a plan))).map _ = _
  rw [shard,h.bump u op];rfl

structure Hit (s t : SvmState) (ctx r : Ptr) (e : Env) (a : Accounts) (plan : Plan)
    (rows : List Raw) (k dest : Key) (raw : Raw) (acc : Ptr) : Prop where
  name : raw.account.key = dest
  lookup : RiskWire.lookup (journal plan rows) dest = some raw
  size : raw.data.length = 4393
  header : TickHeader.accepts e raw a.layout (shard a) (location a plan)
  data : GovernInput.Image (input t) acc raw
  view : CollectView.View t ctx (journal plan rows) (visited plan k dest)
  effect : CollectView.Effect s t ctx 128
  op : Tick.page ctx r (ctx+328) s = .ok (dataPtr acc) t

theorem length (hdr : TickHeader.accepts e raw a.layout (shard a) (location a plan)) :
    raw.data.length = 4393 := by
  have schema := hdr.1
  simp only [Governance.record,RiskWire.schema,Bool.and_eq_true,beq_iff_eq] at schema
  exact schema.1.1.1.2

theorem decision (h : Visit s ctx r e a plan rows k dest)
    (cap : Range s (journal plan rows) dest) :
    (∃ raw acc t, Hit s t ctx r e a plan rows k dest raw acc) ∨
    (¬Present e a plan rows dest ∧
      ∃ code t, Tick.page ctx r (ctx+328) s = .err code t ∧ traceOf t = traceOf s) := by
  cases op : Tick.page ctx r (ctx+328) s with
  | ok p t =>
    cases sel : RiskWire.lookup (journal plan rows) dest with
    | none =>
      obtain ⟨_,err,_⟩ := TickVisit.missing h sel
      rw [op] at err;contradiction
    | some raw =>
      have len := LaneCashPageSize.length h cap sel op
      obtain ⟨acc,u,im,tab,eff,run⟩ := TickVisit.found h sel len (cap raw sel)
      obtain ⟨hdr,rfl,rfl⟩ := (run p t).mp op
      exact Or.inl ⟨raw,acc,_,(RiskWire.lookup_bound sel).2,sel,len,hdr,im,tab,eff,op⟩
  | err code t =>
    have quiet := LaneCashPageTrace.page h cap
    rw [op] at quiet
    refine Or.inr ⟨?_,code,t,rfl,quiet⟩
    rintro ⟨raw,sel,hdr⟩
    obtain ⟨_,_,_,_,_,run⟩ := TickVisit.found h sel (length hdr) (cap raw sel)
    have pass := (run _ _).mpr ⟨hdr,rfl,rfl⟩
    rw [op] at pass;contradiction

end Program.LaneCashNewVisit

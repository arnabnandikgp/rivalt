import LaneCashPageRule

namespace Program.LaneCashOldPage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPrior (origin generation)
open LaneCashPayRun (Refusal)
open Governance (Env)
open TickMemberWeight (small)
open LaneCashMemberWords (qty)
open LaneCashFields (priorBound)
open LaneCashOrigin (original)
open LaneCashPriorImage (loc)
open TickPriorPage (loaded)
open TickLocate (valid)
open TickOldCell (saved)
open LaneCashIndex (Indexed)
open LaneCashPageTrace (Range)
open CollectTable (input)
open LaneCashPageRule (Envelope required)
open TickDelta (Limits)
variable {s t u : SvmState} {ctx ip r layout : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {raw : Raw} {k : Key} {z : SvmState} {acc : Ptr}

theorem bounds (idx : Indexed s t ctx ip r layout a) :
    Limits (origin a) ∧ (origin a).cash/Portfolio.unit = (s.readU64 (ip+45)).toNat := by
  obtain ⟨_,nz,_⟩ := LaneCashIndex.live idx.active
  obtain ⟨small,qty⟩ := priorBound idx.ok.1
  have yes := TickDelta.bounds nz qty small (LaneCashOrigin.funds idx.source idx.ok)
  rw [original idx.source] at yes
  exact yes

theorem sign (idx : Indexed s t ctx ip r layout a) :
    TickInspect.signLot t (ctx+240) = (origin a).q := by
  have sz := (bounds idx).1.size
  rw [TickInspect.signLot,idx.fields.qty,FundSigned.representable _ (by omega)]

structure Selected (t u : SvmState) (ctx r : Ptr) (a : Accounts)
    (e : Env) (rows : List Raw) (k : Key) (raw : Raw) (acc : Ptr) : Prop where
  lookup : RiskWire.lookup rows k = some raw
  length : raw.data.length = 4393
  prior : TickOldCell.prior e a.execution a.layout (loc a) rows raw (origin a).q (generation a)
  image : GovernInput.Image (input u) acc raw
  table : CollectView.View u ctx rows [k]
  effect : CollectView.Effect (saved t ctx r) u ctx 240
  action : loaded ctx r (ctx+240) t = .ok () (u.writeU64 (ctx+416) (AccountView.dataPtr acc))

theorem decision (idx : Indexed s t ctx ip r layout a)
    (h : TickVisit.Inputs (saved t ctx r) ctx r (ctx+240) e a.execution a.layout (loc a) rows [] k)
    (lim : Envelope e a rows) (cap : Range (saved t ctx r) rows k)
    (room : 240 ≤ t.stackSp.toNat) :
    (∃ raw acc u, Selected t u ctx r a e rows k raw acc) ∨
    (¬LaneCashPrior.valid e a rows ∧ Refusal s (Tick.before ctx r ip layout)) := by
  have tr := LaneCashPageTrace.prior h cap
  have denied (bad : ¬LaneCashPrior.valid e a rows) (code : Ptr) (u : SvmState)
      (no : loaded ctx r (ctx+240) t = .err code u) :
      ¬LaneCashPrior.valid e a rows ∧ Refusal s (Tick.before ctx r ip layout) := by
    rw [no] at tr
    exact ⟨bad,code,u,idx.step.trans no,(show traceOf u = traceOf t from tr).trans idx.frame.quiet⟩
  cases sel : RiskWire.lookup rows k with
  | none =>
    obtain ⟨_,u,no⟩ := TickOldCell.missing h sel
    refine Or.inr (denied ?_ _ _ no)
    intro valid
    obtain ⟨_,hit,_⟩ := required h idx.active lim valid
    rw [sel] at hit;contradiction
  | some raw =>
    by_cases sz : raw.data.length = 4393
    · have endAt := idx.source.apart
      have top := ip.toNat_lt
      have record : (t.readU64 (r+100)).toNat = generation a :=
        read64 idx.record 100 (by rw [idx.source.shape.execution];decide)
      obtain ⟨acc,u,im,table,eff,step⟩ :=
        TickOldCell.found h sel sz (cap raw sel) (Venue.Tick.splitTick ..).1 room (by omega)
      rw [sign idx,record] at step
      cases op : loaded ctx r (ctx+240) t with
      | ok x z =>
        cases x
        obtain ⟨prior,rfl⟩ := (step z).mp op
        exact Or.inl ⟨raw,acc,u,sel,sz,prior,im,table,eff,op⟩
      | err code z =>
        refine Or.inr (denied ?_ _ _ op)
        intro valid
        obtain ⟨p,hit,_,prior⟩ := required h idx.active lim valid
        rw [sel] at hit
        cases hit
        have yes := (step _).mpr ⟨prior,rfl⟩
        rw [op] at yes;contradiction
    · obtain ⟨code,u,no,_⟩ := LaneCashPageSize.missing h cap sel sz
      refine Or.inr (denied ?_ _ _ no)
      intro valid
      obtain ⟨p,hit,len,_⟩ := required h idx.active lim valid
      rw [sel] at hit
      cases hit
      exact sz len

end Program.LaneCashOldPage

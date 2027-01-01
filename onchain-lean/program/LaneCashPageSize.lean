import LaneCashPageTrace

namespace Program.LaneCashPageSize
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (Env)
open CollectTable (input)
open TickOldCell (saved)
open TickPriorPage (loaded)
open LaneCashPageTrace (Range)
variable {s t u : SvmState} {ctx r dst acc : Ptr} {e : Env} {rec layout raw : Raw}
    {loc : Venue.Tick.Location} {rows : List Raw} {used : List Key} {k : Key} {buf pid p : Ptr}

theorem size (im : GovernInput.Image (input s) acc raw) (lo : s.stackSp.toNat ≤ 0x400000000)
    (ok : TickSelect.header r dst buf pid acc s = .ok p t) : raw.data.length = 4393 := by
  rw [TickSelect.header,bind_ok_iff] at ok
  obtain ⟨_,v,w,tail⟩ := ok
  obtain ⟨_,rfl⟩ := (requireWritable_ok_iff ..).mp w
  rw [bind_ok_iff] at tail
  obtain ⟨⟨⟩,_,record,_⟩ := tail
  exact LaneCashSchema.size (CollectTable.image im lo) (LaneCashWidths.fits im) record

theorem length (h : TickVisit.Inputs s ctx r dst e rec layout loc rows used k)
    (cap : Range s rows k) (sel : RiskWire.lookup rows k = some raw)
    (ok : Tick.page ctx r dst s = .ok p u) : raw.data.length = 4393 := by
  have hi := h.view.hi
  obtain ⟨t,op,fr,key,_⟩ := TickAddress.returned h.room h.view.lo (by omega) h.key
  have v := CollectView.advance h.view fr
  have step := TickSelect.page op (show CollectLookup.Readable t ctx _ rows k from
    ⟨key,CollectTable.entries v.tab,v.size,v.cap,by omega⟩)
  rw [sel] at step
  obtain ⟨i,addr,_,item,_,skip,next,_⟩ := step
  obtain ⟨acc,run,im⟩ := CollectTable.read v.tab item
  rw [skip] at run
  cases run
  have stable := (CollectView.same fr ctx).above h.view.lo h.view.hi
  have prior := CollectTable.moved (t:=s) (fun j high => (stable j high).symm) im
  have moved := CollectView.marked v i
  have now := CollectTable.moved (moved.above v.lo v.hi) im
  rw [next (cap _ sel addr prior)] at ok
  have sp := v.lo
  have depth := moved.level
  exact size now (by omega) ok

theorem missing (h : TickVisit.Inputs (saved s ctx r) ctx r (ctx+240) e rec layout loc rows used k)
    (cap : Range (saved s ctx r) rows k) (sel : RiskWire.lookup rows k = some raw)
    (bad : raw.data.length ≠ 4393) :
    ∃ code t, loaded ctx r (ctx+240) s = .err code t ∧ traceOf t = traceOf s := by
  have tr := LaneCashPageTrace.prior h cap
  cases op : loaded ctx r (ctx+240) s with
  | err code t => rw [op] at tr;exact ⟨code,t,rfl,tr⟩
  | ok x t =>
    cases x
    obtain ⟨_,_,_,_,page,_⟩ := (TickPriorPage.cell ..).mp op
    exact (bad (length h cap sel page)).elim

end Program.LaneCashPageSize

import LaneCashCellTrace
import TickOldCell

namespace Program.LaneCashPageTrace
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open BankTrace (Silent)
open CollectSequence (bind refused)
open Governance (Env)
open CollectTable (input)
open TickOldCell (saved)
open TickPriorPage (loaded)
variable {s t : SvmState} {ctx r dst acc : Ptr} {e : Env} {rec layout raw : Raw}
    {loc : Venue.Tick.Location} {rows : List Raw} {used : List Key} {k : Key}

def Range (s : SvmState) (rows : List Raw) (k : Key) :=
  ∀ raw, RiskWire.lookup rows k = some raw →
    ∀ acc, GovernInput.Image (input s) acc raw → acc.toNat+4481 < 2^64

theorem header (r dst buf pid acc : Ptr) : Silent (TickSelect.header r dst buf pid acc) := by
  unfold TickSelect.header
  apply BankTrace.bind (BankTrace.writable _ _)
  intro
  apply BankTrace.bind (BankAdminCheck.header _ _ _ _ _)
  intro
  iterate 11
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  exact fun _ => rfl

theorem page (h : TickVisit.Inputs s ctx r dst e rec layout loc rows used k)
    (cap : Range s rows k) : observed (Tick.page ctx r dst s) = traceOf s := by
  have hi := h.view.hi
  obtain ⟨t,op,fr,key,_⟩ := TickAddress.returned h.room h.view.lo (by omega) h.key
  have v := CollectView.advance h.view fr
  have step := TickSelect.page op (show CollectLookup.Readable t ctx _ rows k from
    ⟨key,CollectTable.entries v.tab,v.size,v.cap,by omega⟩)
  cases sel : RiskWire.lookup rows k with
  | none =>
    rw [sel] at step
    rw [step]
    exact fr.trace
  | some raw =>
    rw [sel] at step
    obtain ⟨i,addr,_,item,_,skip,next,_⟩ := step
    obtain ⟨acc,run,im⟩ := CollectTable.read v.tab item
    rw [skip] at run
    cases run
    have stable := (CollectView.same fr ctx).above h.view.lo h.view.hi
    have prior := CollectTable.moved (t:=s) (fun j high => (stable j high).symm) im
    rw [next (cap _ sel addr prior)]
    exact (header _ _ _ _ _ _).trans fr.trace

def verify (ctx old page : Ptr) : SolanaM Unit := do
  let cell ← Tick.cellAt page old
  SolanaM.require ((← loadU64 cell 4) == (← loadU64 old 19) && (← loadU32 cell 0) > 0) 6023
  storeU64 ctx 416 page

theorem verifyTrace (ctx old page : Ptr) : Silent (verify ctx old page) := by
  unfold verify
  apply BankTrace.bind (LaneCashCellTrace.cell _ _)
  intro
  iterate 3
    apply BankTrace.bind (fun _ => rfl)
    intro
  apply BankTrace.bind (BankTrace.require _ _)
  intro
  exact fun _ => rfl

theorem prior (h : TickVisit.Inputs (saved s ctx r) ctx r (ctx+240) e rec layout loc rows used k)
    (cap : Range (saved s ctx r) rows k) :
    observed (loaded ctx r (ctx+240) s) = traceOf s := by
  have tr := page h cap
  have eq : loaded ctx r (ctx+240) s =
      (Tick.page ctx r (ctx+240) >>= verify ctx (ctx+240)) (saved s ctx r) := by
    rw [loaded,bind (show loadU64 r 100 s = .ok (s.readU64 (r+100)) s by rfl),
      bind (show storeU64 (ctx+240) 19 (s.readU64 (r+100)) s = .ok () (saved s ctx r) by rfl)]
    rfl
  rw [eq]
  cases op : Tick.page ctx r (ctx+240) (saved s ctx r) with
  | err code t => rw [refused op];rw [op] at tr;exact tr
  | ok p t => rw [bind op];rw [op] at tr;exact (verifyTrace _ _ _ _).trans tr

end Program.LaneCashPageTrace

import LaneCashNewVisit

namespace Program.LaneCashNewFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan journal witnesses)
open LaneCashPrior (shard)
open Governance (Env)
open CollectSequence (bind)
open CollectPoolLocator (Layout)
open TickDirectory (Resolved)
open LaneCashPageJournal (stop)
open LaneCashPageTrace (Range)
open LaneCashLiveMask (visited)
open AccountView (dataPtr)
open LaneCashBank (Bank)
open LaneCashEvents (revision)
open LaneCashNewVisit (Visit Hit)
open TickAfter (page)
open CollectView (View)
variable {s t u : SvmState} {ctx r acc : Ptr} {a : Accounts} {rows : List Raw} {e : Env} {raw : Raw}
    {k dest : Key} {D : Layout} {plan : Plan} {out : Venue.Tick.Change} {cap : Ptr}

def marked (t : SvmState) (ctx acc : Ptr) := t.writeU64 (ctx+424) (dataPtr acc)

structure Effect (s u : SvmState) (ctx : Ptr) : Prop where
  level : u.stackSp.toNat+128 = s.stackSp.toNat
  trace : traceOf u = traceOf s
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < ctx.toNat+32 ∨ ctx.toNat+40 ≤ j.toNat) →
    (j.toNat < ctx.toNat+424 ∨ ctx.toNat+432 ≤ j.toNat) → u.mem j = s.mem j

theorem change (h : Hit s t ctx r e a plan rows k dest raw acc)
    (hi : ctx.toNat+432 ≤ 0x400000000) :
    Effect s (marked t ctx acc) ctx ∧
    View (marked t ctx acc) ctx (journal plan rows) (visited plan k dest) := by
  have pos : (ctx+424).toNat = ctx.toNat+424 := u64_add_ofNat_toNat_noWrap (k:=424) (by omega)
  have set := BankReleaseSnapshot.pointer (s:=t) hi 424 (by decide) (by decide) (dataPtr acc)
  exact ⟨⟨h.effect.level,h.effect.trace,fun j ge bit out =>
    (MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans
      (h.effect.keep j ge bit)⟩,(BankReleaseSnapshot.carry h.view set).1⟩

theorem inputs (visit : Visit s ctx r e a plan rows k dest)
    (high : ctx.toNat+432 ≤ 0x400000000) (eff : Effect s t ctx) :
    TickRecord.Record t ctx r a.execution := by
  have pos : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  have above := visit.recHigh
  have low := visit.view.lo
  exact ⟨FundEvent.move visit.recData
    (fun j ge _ => eff.keep j (by omega) (by omega) (by omega)),visit.recSize,by omega⟩

theorem link (visit : Visit s ctx r e a plan rows k dest)
    (h : Hit s t ctx r e a plan rows k dest raw acc)
    (bank : Bank D s ctx (journal plan rows) (witnesses plan ++ [k]))
    (win : Range s (journal plan rows) dest) :
    dataPtr acc = D.ptr dest ∧
    (17179869184 ≤ (D.ptr dest).toNat ∧ (D.ptr dest).toNat+4393 < 2^64) ∧
    Resolved e a.layout (shard a) (journal plan rows) (stop D a plan raw) := by
  have eq := BankReleasePageSlot.select visit bank.atPtr h.lookup ⟨h.size,win _ h.lookup⟩ h.op
  have stable := h.effect.above visit.view.lo visit.view.hi
  have im := CollectTable.moved (t:=s) (fun j ge => (stable j ge).symm) h.data
  have cap := win raw h.lookup acc im
  have off : (dataPtr acc).toNat = acc.toNat+88 := u64_add_ofNat_toNat_noWrap (k:=88) (by omega)
  refine ⟨eq,?_,?_,?_,h.header,visit.signed,(Venue.Tick.splitTick ..).1,h.size⟩
  · rw [← eq];exact ⟨im.above,by omega⟩
  · simp only [stop,h.name];exact LaneCashNewVisit.key visit
  · simp only [stop,h.name];exact h.lookup

theorem test (visit : Visit s ctx r e a plan rows k dest)
    (h : Hit s t ctx r e a plan rows k dest raw acc) (hi : ctx.toNat+432 ≤ 0x400000000) :
    page ctx r true s = if revision a < 2^64 then .ok () (marked t ctx acc)
      else .err 6010 (marked t ctx acc) := by
  have im := inputs visit hi (change h hi).1
  rw [page,ite_eq_left rfl]
  have set : storeU64 ctx 424 (dataPtr acc) t = .ok () (marked t ctx acc) := rfl
  rw [bind h.op,bind set]
  exact LaneCashMemberFrame.exactLast im

theorem bankAfter (h : Hit s t ctx r e a plan rows k dest raw acc)
    (bank : Bank D s ctx (journal plan rows) (witnesses plan ++ [k])) :
    Bank D (marked t ctx acc) ctx (journal plan rows) (visited plan k dest) := by
  have hi := bank.low
  have lo := bank.view.lo
  obtain ⟨eff,view⟩ := change h (by omega)
  have pos : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
  have same : (marked t ctx acc).readU64 (ctx+152) = s.readU64 (ctx+152) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => eff.keep j (by omega) (by omega) (by omega))
  exact ⟨view,by rw [same];exact bank.atPtr,bank.sz,bank.apart,hi⟩

end Program.LaneCashNewFrame

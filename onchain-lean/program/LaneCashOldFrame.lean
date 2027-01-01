import LaneCashOldVisit

namespace Program.LaneCashOldFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPrior (origin generation)
open Governance (Env)
open LaneCashPriorImage (loc)
open TickOldCell (saved)
open LaneCashIndex (Indexed)
open LaneCashPageTrace (Range)
open LaneCashOldPage (Selected)
open AccountView (dataPtr)
open BankReleaseMark (Mark)
open LaneCashMarked (marked)
open LaneCashLeg (spent)
open CollectPoolLocator (Layout Located)
open LaneCashBank (Bank)
open LaneCashPriorCell (Visit)
open LaneCashOldVisit (Reached)
variable {s t u v z w : SvmState} {ctx ip r layout acc p : Ptr} {a : Accounts} {rows : List Raw}
    {e : Env} {raw : Raw} {k : Key} {D : Layout}

def Outside (ctx j : Ptr) :=
  (j.toNat < ctx.toNat+32 ∨ ctx.toNat+40 ≤ j.toNat) ∧
  (j.toNat < ctx.toNat+240 ∨ ctx.toNat+323 ≤ j.toNat) ∧
  (j.toNat < ctx.toNat+416 ∨ ctx.toNat+424 ≤ j.toNat)

structure Effect (s v : SvmState) (ctx ip : Ptr) : Prop where
  level : v.stackSp.toNat + (spent s ip+576) = s.stackSp.toNat
  trace : traceOf v = traceOf s
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → Outside ctx j → v.mem j = s.mem j

theorem effect (run : Reached s w t ctx ip r layout a)
    (h : Selected t u ctx r a e rows k raw acc) (last : GovernInput.Frame (marked u ctx acc) v 240)
    (hi : ctx.toNat+432 ≤ 0x400000000) : Effect s v ctx ip := by
  obtain ⟨made,_⟩ := BankReleaseLive.generation run.index.frame (by omega) r run.index.bytes
  have first := run.frame.level
  have mid := made.level
  have sel := h.effect.level
  have done : v.stackSp.toNat+240 = u.stackSp.toNat := last.level
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have dst : (ctx+416).toNat = ctx.toNat+416 := u64_add_ofNat_toNat_noWrap (k:=416) (by omega)
  refine ⟨by omega,last.trace.trans (h.effect.trace.trans (made.quiet.trans run.frame.trace)),?_⟩
  intro j ge away
  obtain ⟨bit,member,word⟩ := away
  exact (last.keep j (show u.stackSp.toNat ≤ j.toNat by omega)).trans
    ((MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans
    ((h.effect.keep j (by omega) bit).trans
    ((made.keep j (by omega) (by omega)).trans (run.frame.keep j ge))))

theorem pointer (h : Selected t u ctx r a e rows k raw acc)
    (visit : Visit t ctx r a e rows k) (cap : Range (saved t ctx r) rows k)
    (addr : Located D.ptr ((saved t ctx r).readU64 (ctx+152)) rows) :
    dataPtr acc = D.ptr k := by
  obtain ⟨p,z,_,_,op,_,_,_,eq⟩ := (TickPriorPage.cell ..).mp h.action
  have ptr := congrArg (fun y : SvmState => y.readU64 (ctx+416)) eq
  simp only [SvmState.readU64_writeU64_same] at ptr
  exact ptr.trans (BankReleasePageSlot.select visit addr h.lookup ⟨h.length,cap _ h.lookup⟩ op)

theorem bankAfter (bank : Bank D s ctx rows [])
    (h : Selected t u ctx r a e rows k raw acc) (last : GovernInput.Frame (marked u ctx acc) v 240)
    (move : Effect s v ctx ip) : Bank D v ctx rows [k] := by
  have lo := bank.view.lo
  have hi := bank.low
  have set := BankReleaseSnapshot.pointer (s:=u) (ctx:=ctx) (by omega) 416
    (by decide) (by decide) (dataPtr acc)
  have view : CollectView.View (marked u ctx acc) ctx rows [k] :=
    (BankReleaseSnapshot.carry h.table set).1
  have cursor : v.readU64 (ctx+152) = s.readU64 (ctx+152) := by
    have pos : (ctx+152).toNat = ctx.toNat+152 := u64_add_ofNat_toNat_noWrap (k:=152) (by omega)
    exact MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt =>
      move.keep j (by omega) (by unfold Outside;omega))
  exact ⟨CollectView.advance view last,by rw [cursor];exact bank.atPtr,bank.sz,bank.apart,hi⟩

theorem member (idx : Indexed w t ctx ip r layout a)
    (h : Selected t u ctx r a e rows k raw acc) (last : GovernInput.Frame (marked u ctx acc) v 240)
    (hi : ctx.toNat+432 ≤ 0x400000000) :
    Mark v (ctx+240) (loc a) (origin a) ∧
    (v.readU64 (ctx+240+19)).toNat = generation a ∧ v.readU64 (ctx+416) = dataPtr acc := by
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have gen : (ctx+240+19).toNat = (ctx+240).toNat+19 :=
    u64_add_ofNat_toNat_noWrap (k:=19) (by omega)
  have dst : (ctx+416).toNat = ctx.toNat+416 := u64_add_ofNat_toNat_noWrap (k:=416) (by omega)
  have first := idx.frame.level
  have top := idx.source.below
  have lo : (saved t ctx r).stackSp.toNat ≤ ctx.toNat := by change t.stackSp.toNat ≤ _;omega
  have depth : (marked u ctx acc).stackSp.toNat ≤ ctx.toNat := h.table.lo
  have same : v.readU64 (ctx+240+19) = (saved t ctx r).readU64 (ctx+240+19) := by
    apply MemBytes.readU64_of_mem_eq (by omega)
    intro j ge lt
    exact (last.keep j (by omega)).trans
      ((MemBytes.writeU64_mem_outside _ _ _ _ (by omega) (by omega)).trans
        (h.effect.keep j (by omega) (.inr (by omega))))
  have ptr : v.readU64 (ctx+416) = (marked u ctx acc).readU64 (ctx+416) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j _ _ => last.keep j (by omega))
  rw [same,saved,SvmState.readU64_writeU64_same,ptr]
  exact ⟨BankReleaseMark.copy (LaneCashMarked.after idx h hi) (by omega)
      (fun j _ _ _ => last.keep j (by omega)),
    read64 idx.record 100 (by rw [idx.source.shape.execution];decide),
    SvmState.readU64_writeU64_same ..⟩

end Program.LaneCashOldFrame

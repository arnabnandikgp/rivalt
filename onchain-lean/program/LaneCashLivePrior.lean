import LaneCashOldFrame

namespace Program.LaneCashLivePrior
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPrior (origin generation shard)
open LaneCashPayRun (Refusal)
open Governance (Env)
open LaneCashPriorImage (loc)
open TickOldCell (saved)
open LaneCashPageTrace (Range)
open LaneCashOldPage (Selected)
open BankReleaseMark (Mark)
open CollectSequence (bind refused)
open LaneCashMarked (marked)
open LaneCashPrevious (Prefix inspectPosition source)
open CollectPoolLocator (Layout Located)
open LaneCashBank (Bank)
open LaneCashPriorCell (Visit)
open LaneCashIdle (inactive)
open LaneCashOldVisit (Reached Service)
open LaneCashOldFrame (Effect)
variable {s t u v w : SvmState} {ctx ip r layout acc : Ptr} {a : Accounts} {rows : List Raw}
    {e : Env} {raw : Raw} {k : Key} {D : Layout}

structure Live (D : Layout) (s v : SvmState) (ctx ip : Ptr) (a : Accounts)
    (e : Env) (rows : List Raw) (k : Key) : Prop where
  valid : LaneCashPrior.valid e a rows
  effect : Effect s v ctx ip
  bank : Bank D v ctx rows [k]
  member : Mark v (ctx+240) (loc a) (origin a)
  savedGen : (v.readU64 (ctx+240+19)).toNat = generation a
  ptr : v.readU64 (ctx+416) = D.ptr k
  space : 17179869184 ≤ (D.ptr k).toNat ∧ (D.ptr k).toNat+4393 < 2^64
  key : Venue.Tick.pageKey e a.layout (shard a) (loc a) = some k
  signed : TickLocate.valid (loc a)

theorem finish (run : Reached s w t ctx ip r layout a)
    (bank : Bank D s ctx rows []) (sh : shard a < read a.layout.data 54 2)
    (visit : Visit t ctx r a e rows k) (cap : Range (saved t ctx r) rows k)
    (addr : Located D.ptr ((saved t ctx r).readU64 (ctx+152)) rows)
    (h : Selected t u ctx r a e rows k raw acc) (room : 480 ≤ t.stackSp.toNat) :
    (∃ v, LaneCashRisk.previous ctx ip r layout s = .ok () v ∧ Live D s v ctx ip a e rows k) ∨
    (¬LaneCashPrior.valid e a rows ∧ Refusal s (LaneCashRisk.previous ctx ip r layout)) := by
  have hi : ctx.toNat+432 ≤ 0x400000000 := by have := bank.low;omega
  have step : LaneCashRisk.previous ctx ip r layout s = LaneCashPast.remove ctx (marked u ctx acc) := by
    rw [LaneCashPast.stages,bind run.op,bind (run.index.step.trans h.action)];rfl
  rcases LaneCashPriorCell.check run.index sh h visit cap hi room with
    ⟨yes,v,op,last⟩|⟨bad,code,v,no,tr⟩
  · have moved := LaneCashOldFrame.effect run h last hi
    obtain ⟨member,gen,ptr⟩ := LaneCashOldFrame.member run.index h last hi
    have old := LaneCashOldFrame.pointer (D:=D) h visit cap addr
    have win := LaneCashMarked.window h visit.view.lo hi cap
    rw [old] at win
    exact Or.inl ⟨v,step.trans op,yes,moved,LaneCashOldFrame.bankAfter bank h last moved,
      member,gen,ptr.trans old,win,TickOldCell.key visit,run.index.range⟩
  · exact Or.inr ⟨bad,code,v,step.trans no,tr.trans (h.effect.trace.trans
      (run.index.frame.quiet.trans run.frame.trace))⟩

theorem decision (h : Prefix s ctx ip r layout a) (on : ¬inactive a)
    (bank : Bank D s ctx rows []) (svc : Service s ctx ip r layout a e rows) :
    (∃ k v, LaneCashRisk.previous ctx ip r layout s = .ok () v ∧ Live D s v ctx ip a e rows k) ∨
    (¬LaneCashPrior.valid e a rows ∧ Refusal s (LaneCashRisk.previous ctx ip r layout)) := by
  rcases inspectPosition h with ⟨ok,w,op,fr⟩|⟨bad,no⟩
  · have stop (bad : ¬LaneCashPrior.valid e a rows)
        (no : Refusal w (Tick.before ctx r ip layout)) :
        ¬LaneCashPrior.valid e a rows ∧ Refusal s (LaneCashRisk.previous ctx ip r layout) := by
      obtain ⟨code,v,err,tr⟩ := no
      exact ⟨bad,code,v,by rw [LaneCashPast.stages,bind op,refused err],tr.trans fr.trace⟩
    rcases LaneCashIndex.produced (source h fr) ok on e rows with ⟨t,idx,made⟩|⟨bad,no⟩
    · have run : Reached s w t ctx ip r layout a := ⟨op,fr,idx,made⟩
      obtain ⟨k,visit,cap,addr⟩ := LaneCashOldVisit.loaded run svc bank
      have room := LaneCashOldVisit.depth run svc.room
      rcases LaneCashOldPage.decision idx visit svc.initial cap (by omega) with
        ⟨_,_,_,sel⟩|⟨bad,no⟩
      · rcases finish run bank h.shardOk visit cap addr sel room with yes|fail
        · exact Or.inl ⟨k,yes⟩
        · exact Or.inr fail
      · exact Or.inr (stop bad no)
    · exact Or.inr (stop bad no)
  · exact Or.inr ⟨fun good => bad (LaneCashIndex.prior good on).1,no⟩

end Program.LaneCashLivePrior

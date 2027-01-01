import LaneCashMarked

namespace Program.LaneCashPriorCell
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPrior (origin generation shard)
open LaneCashPayRun (Refusal)
open Governance (Env)
open LaneCashPriorImage (loc)
open TickOldCell (saved)
open LaneCashIndex (Indexed)
open LaneCashPageTrace (Range)
open LaneCashOldPage (Selected)
open AccountView (dataPtr)
open LaneCashMarked (marked)
variable {s t u v : SvmState} {ctx ip r layout acc : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {raw : Raw} {k : Key}

def Visit (t : SvmState) (ctx r : Ptr) (a : Accounts) (e : Env) (rows : List Raw) (k : Key) :=
  TickVisit.Inputs (saved t ctx r) ctx r (ctx+240) e a.execution a.layout (loc a) rows [] k

theorem rule (idx : Indexed s t ctx ip r layout a)
    (sh : shard a < read a.layout.data 54 2) (h : Selected t u ctx r a e rows k raw acc)
    (visit : Visit t ctx r a e rows k) :
    LaneCashPrior.valid e a rows ↔
      ∃ d, Venue.Tick.remove (TickCell.entry raw (loc a).offset) (origin a) (generation a) = some d := by
  obtain ⟨off,nz,_⟩ := LaneCashIndex.live idx.active
  have nonzero : (origin a).q ≠ 0 := nz
  obtain ⟨lo,hi⟩ := idx.width off nonzero
  obtain ⟨pos,tag⟩ := idx.header
  obtain ⟨cell,found,_⟩ := h.prior
  have eq := (LaneCashPageRule.hit visit found).2.2.2
  rw [eq] at found
  have available : LaneCashPrior.available e a rows =
      (Venue.Tick.remove (TickCell.entry raw (loc a).offset) (origin a) (generation a)).isSome := by
    unfold LaneCashPrior.available
    change Venue.Tick.find e a.layout (shard a)
      (Venue.Tick.atTick (origin a) (LaneCashPrior.width a)) rows = _ at found
    simp only [found]
  obtain ⟨ok,funds⟩ := idx.ok
  change Governance.field a.execution 81 27 =
    Venue.Tick.location (Venue.Tick.atTick (origin a) (LaneCashPrior.width a)) (generation a) at tag
  simp only [LaneCashPrior.valid,LaneCashPrior.witness,off,Bool.false_eq_true,ite_false,
    beq_iff_eq,nonzero,Bool.and_eq_true,decide_eq_true_eq,ok,funds,sh,lo,hi,pos,tag,
    true_and,available,Option.isSome_iff_exists]

theorem check (idx : Indexed s t ctx ip r layout a)
    (sh : shard a < read a.layout.data 54 2) (h : Selected t u ctx r a e rows k raw acc)
    (visit : Visit t ctx r a e rows k) (cap : Range (saved t ctx r) rows k)
    (hi : ctx.toNat+432 ≤ 0x400000000) (room : 480 ≤ t.stackSp.toNat) :
    (LaneCashPrior.valid e a rows ∧ ∃ v,
      LaneCashPast.remove ctx (marked u ctx acc) = .ok () v ∧
      GovernInput.Frame (marked u ctx acc) v 240) ∨
    (¬LaneCashPrior.valid e a rows ∧ Refusal (marked u ctx acc) (LaneCashPast.remove ctx)) := by
  have level : u.stackSp.toNat+240 = t.stackSp.toNat := h.effect.level
  have space : 240 ≤ u.stackSp.toNat := by omega
  have lo : t.stackSp.toNat ≤ ctx.toNat := visit.view.lo
  have ptr : (marked u ctx acc).readU64 (ctx+416) = dataPtr acc := SvmState.readU64_writeU64_same ..
  have tag := LaneCashMarked.tag (LaneCashMarked.after idx h hi)
  have body := LaneCashMarked.body idx h hi space
  have window := LaneCashMarked.window h lo hi cap
  have ok := rule idx sh h visit
  obtain ⟨_,used,valid,gen,pos⟩ :=
    (TickOldCell.host visit h.lookup (Venue.Tick.splitTick ..).1 _ _).mp h.prior
  rcases LaneCashScratch.check body space tag ptr window used valid gen pos with
    ⟨someLeft,post⟩|⟨noneLeft,fail⟩
  · exact Or.inl ⟨ok.mpr someLeft,post⟩
  · refine Or.inr ⟨?_,fail⟩
    intro yes
    obtain ⟨_,move⟩ := ok.mp yes
    rw [noneLeft] at move;contradiction

end Program.LaneCashPriorCell

import LaneCashPriorIdle

namespace Program.LaneCashPrevious
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashProvisional (Shape)
open LaneCashPrior (shard)
open LaneCashPayRun (Refusal)
open LaneCashIdle (inactive)
open CollectSequence (bind refused)
open Governance (Env)
open ReleaseChanged (present)
open LaneCashLeg (spent)
open GovernInput (Frame)
open LaneCashPast (sound start)
open LaneCashOrigin (Source)
open LaneCashPriorIdle (noRemoval)
variable {s t u : SvmState} {ctx ip r layout c dst : Ptr} {a : Accounts} {rows : List Raw} {e : Env}

structure Prefix (s : SvmState) (ctx ip r layout : Ptr) (a : Accounts) : Prop where
  shape : Shape a
  position : BytesAt s ip a.position.data
  record : BytesAt s r a.execution.data
  layoutData : BytesAt s layout a.layout.data
  length : a.layout.data.length = 64
  shardOk : shard a < read a.layout.data 54 2
  room : 144 ≤ s.stackSp.toNat
  below : s.stackSp.toNat ≤ ctx.toNat
  apart : ctx.toNat+472 ≤ ip.toNat
  before : ip.toNat+157 ≤ layout.toNat
  after : layout.toNat+64 ≤ r.toNat

structure Checked (s t : SvmState) (ctx ip : Ptr) : Prop where
  level : t.stackSp.toNat + spent s ip = s.stackSp.toNat
  trace : traceOf t = traceOf s
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < ctx.toNat+240 ∨ ctx.toNat+323 ≤ j.toNat) → t.mem j = s.mem j
  absent : present t (ctx+240) = false

theorem source (h : Prefix s ctx ip r layout a) (fr : Frame s t (spent s ip)) :
    Source t ctx ip r layout a := by
  obtain ⟨shape,position,record,data,len,_,room,low,sep,lo,hi⟩ := h
  have used : spent s ip ≤ 48 := by unfold spent CollectPosition.used;split <;> decide
  have level := fr.level
  have image : BytesAt t layout a.layout.data := FundEvent.move data (fun j _ _ => fr.keep j (by omega))
  exact ⟨shape,FundEvent.move position (fun j _ _ => fr.keep j (by omega)),
    FundEvent.move record (fun j _ _ => fr.keep j (by omega)),read64 image 46 (by omega),
    by omega,by omega,sep,by omega⟩

theorem combine (h : Prefix s ctx ip r layout a) (fr : Frame s t (spent s ip))
    (put : TickMemberFrame.Frame t u (ctx+240) 0) (skip : present u (ctx+240) = false) :
    Checked s u ctx ip := by
  have lev := fr.level
  have endAt := put.level
  have bound := h.apart
  have cap := ip.toNat_lt
  have dst : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  exact ⟨by omega,put.quiet.trans fr.trace,
    fun j high away => (put.keep j (by omega) (by omega)).trans (fr.keep j high),skip⟩

theorem inspectPosition (h : Prefix s ctx ip r layout a) :
    (sound a ∧ ∃ t, start ip s = .ok () t ∧ Frame s t (spent s ip)) ∨
    (¬sound a ∧ Refusal s (LaneCashRisk.previous ctx ip r layout)) := by
  have sep := h.apart
  have low := h.below
  rcases LaneCashPast.check h.position h.shape (Nat.le_trans (by decide) h.room)
    (by omega) with yes|⟨bad,code,t,step,quiet⟩
  · exact Or.inl yes
  · exact Or.inr ⟨bad,code,t,by rw [LaneCashPast.stages,refused step],quiet⟩

theorem inactiveDecision (h : Prefix s ctx ip r layout a) (off : inactive a) :
    (LaneCashPrior.valid e a rows ∧ ∃ u, LaneCashRisk.previous ctx ip r layout s = .ok () u ∧
      Checked s u ctx ip) ∨
    (¬LaneCashPrior.valid e a rows ∧ Refusal s (LaneCashRisk.previous ctx ip r layout)) := by
  have iff := LaneCashPriorIdle.model (e:=e) (rows:=rows) off
  rcases inspectPosition h with ⟨ok,t,startOp,fr⟩|⟨bad,no⟩
  · rcases LaneCashPriorIdle.decision (source h fr) ok off with ⟨yes,u,step,put,skip⟩|⟨bad,c,u,no,tr⟩
    · refine Or.inl ⟨iff.mpr ⟨ok,h.shardOk,yes⟩,u,?_,combine h fr put skip⟩
      rw [LaneCashPast.stages,bind startOp,bind step,noRemoval skip]
    · refine Or.inr ⟨fun accepted => bad (iff.mp accepted).2.2,c,u,?_,tr.trans fr.trace⟩
      rw [LaneCashPast.stages,bind startOp,refused no]
  · exact Or.inr ⟨fun accepted => bad (iff.mp accepted).1,no⟩

end Program.LaneCashPrevious

import LaneCashSchema

namespace Program.LaneCashWitness
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput CollectTable CollectView
open AccountView (dataPtr keyPtr)
open Governance (Env)
variable {s t u : SvmState} {ctx q acc pid domain : Ptr} {xs : List Raw} {used : List Key}
  {k dom : Key} {x : Raw} {e : Env}
open LaneCashLookup (select inspect)
open LaneEndCashFind (buf)
open LaneEndFind (answer)

open LaneCashSchema (valid)
open LaneCashDerive (address)

structure Links (s : SvmState) (ctx : Ptr) (e : Env) (dom : Key) : Prop where
  program : Address.Stored (input s) (s.readU64 ctx) e.runtime.clearing
  domain : Address.Stored (input s) (keyPtr (s.readU64 (ctx+8))) dom

theorem quiet (pid domain acc : Ptr) : BankTrace.Silent (inspect pid domain acc) := by
  unfold inspect
  exact BankTrace.bind (BankTrace.writable _ _) fun _ =>
    BankTrace.bind (BankAdminCheck.header _ _ _ _ _) fun _ =>
    BankTrace.bind (BankTrace.key _ _ _) fun _ =>
    BankTrace.bind (fun _ => rfl) fun _ =>
    BankTrace.bind (BankTrace.require _ _) fun _ =>
    fun _ => rfl

theorem linked (v : View s ctx xs used) (links : Links s ctx e dom)
    (fr : Effect s t ctx 96) (im : Image (input t) acc x) (p : Ptr) (u : SvmState) :
    inspect (s.readU64 ctx) (s.readU64 (ctx+8)) acc t = .ok p u ↔
      valid e x dom ∧ p = dataPtr acc ∧ u = t := by
  have lo := v.lo
  have hi := v.hi
  have level := fr.level
  have len := im.bytes.fits
  have low : 0x400000000 ≤ (dataPtr acc).toNat := im.above
  exact LaneCashSchema.checked (CollectTable.image im (by omega)) (by omega)
    (CollectState.high v fr links.program) (CollectState.high v fr links.domain) p u

theorem decision (v : View s ctx xs used) (links : Links s ctx e dom)
    (room : 96 ≤ s.stackSp.toNat) (addr : address s ctx = some k) :
    ((∃ x, RiskWire.lookup xs k = some x ∧ valid e x dom) ∧
      ∃ x acc t, RiskWire.lookup xs k = some x ∧ valid e x dom ∧
        Image (input t) acc x ∧ View t ctx xs (k::used) ∧ Effect s t ctx 96 ∧
        LaneCashPool.ledger ctx s = .ok (dataPtr acc) t) ∨
    (¬(∃ x, RiskWire.lookup xs k = some x ∧ valid e x dom) ∧
      ∃ code t, LaneCashPool.ledger ctx s = .err code t ∧ traceOf t = traceOf s) := by
  cases sel : RiskWire.lookup xs k with
  | none =>
    obtain ⟨t,fr,fail⟩ := LaneCashDerive.missing v room addr sel
    exact Or.inr ⟨by simp,6013,t,fail,fr.trace⟩
  | some x =>
    obtain ⟨a,t,im,next,fr,eq⟩ := LaneCashDerive.selected v room addr sel
    by_cases ok : valid e x dom
    · have step := (linked v links fr im (dataPtr a) t).mpr ⟨ok,rfl,rfl⟩
      exact Or.inl ⟨⟨x,rfl,ok⟩,x,a,t,rfl,ok,im,next,fr,eq.trans step⟩
    · have silent := quiet (s.readU64 ctx) (s.readU64 (ctx+8)) a t
      cases run : inspect (s.readU64 ctx) (s.readU64 (ctx+8)) a t with
      | ok p u => exact False.elim (ok ((linked v links fr im p u).mp run).1)
      | err c u =>
        rw [run] at silent
        exact Or.inr ⟨by simpa using ok,c,u,eq.trans run,(show traceOf u = traceOf t from silent).trans fr.trace⟩

theorem noAddress (room : 96 ≤ s.stackSp.toNat) (no : address s ctx = none) :
    ∃ code t, LaneCashPool.ledger ctx s = .err code t ∧ traceOf t = traceOf s := by
  have fr : Frame s (LaneCashDerive.staged s ctx) 96 := LaneCashDerive.initial room _
  have silent : observed (LaneCashDerive.search s ctx) = traceOf s :=
    (BankActiveQuiet.search _ _ _ _ _ _).trans fr.trace
  rw [LaneCashDerive.call]
  unfold address at no
  unfold LaneCashDerive.search LaneEndCashFind.search at no silent
  cases step : tryFindProgramAddress (buf s) 3 ((LaneCashDerive.staged s ctx).readU64 ctx)
      (buf s+56) (buf s+88) (LaneCashDerive.staged s ctx) with
  | err c t =>
    rw [step] at silent
    exact ⟨c,t,CollectSequence.refused step _,silent⟩
  | ok rc t =>
    rw [step] at silent no
    have nz : rc ≠ 0 := by intro z;subst rc;contradiction
    have fail : Owner.check (rc == 0) t = .err Err.invalidAccountData t := by
      rw [Bool.eq_false_iff.mpr (mt beq_iff_eq.mp nz)]
      rfl
    exact ⟨Err.invalidAccountData,t,by rw [CollectSequence.bind step,CollectSequence.refused fail],silent⟩

end Program.LaneCashWitness

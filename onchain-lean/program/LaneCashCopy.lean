import LaneCashNotify

namespace Program.LaneCashCopy
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (asBytes field)
open EventBuffer FundBuffer
open LaneEndEventWord (putWord putByte)
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
variable {s t u : SvmState} {ctx p r m b key prior rev : Ptr}
    {ma pos record : Raw} {xs ys : Bytes} {cap n : Nat} {a : Accounts} {plan : Plan}

open LaneCashClaimBody (rates values amounts)
open LaneCashWire (money market)
open LaneCashPlan (out)
open LaneCashEvents (revision first changed)
open LaneEndWire (set)
open LaneEndField (same len)
open Portfolio (Row valid due settled)
open WideDivide (pack)
open WideMemory (value)
variable {x : Row} {y : LaneCashMove.Funds} {ks : List Key} {pair : Option LaneCashPlan.AccountsPaid}

open LaneCashProvisional (Shape root slot ms ps)
open LaneCashPacked (Packed)
open CollectSequence (bind refused)
variable {seq : Ptr} {e : Governance.Env} {rows : List Raw} {req : LaneCashWire.Request}

open LaneCashClaimFrame (Inputs)
open LaneCashNotify (notify cost)
open LaneCashOutcome (position)

def finish (ctx m p r rev : Ptr) : SolanaM Unit := do
  notify ctx m p r rev
  memcpy (p+81) (ctx+160) 48

structure Result (s t : SvmState) (p : Ptr) (a : Accounts) (plan : Plan) : Prop where
  bytes : BytesAt t p (position a plan).data
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < p.toNat ∨ p.toNat+157 ≤ j.toNat) → t.mem j = s.mem j
  trace : traceOf t = traceOf (OwnerTriple.logged s (first a plan))
  level : t.stackSp.toNat + cost a plan = s.stackSp.toNat

theorem size (h : Shape a) (plan : Plan) : (position a plan).data.length = 157 := by
  rw [← LaneCashProvisional.copied h]
  exact (overwrite _ _ _ (by rw [ps h];simp [values,Cross.enc,width])).1.trans (ps h)

variable (h : Inputs s ctx m p r rev a x y pair ks)
include h

theorem copy (trace : LaneCashNotify.Report s t a (out a x y pair ks)) :
    ∃ u, memcpy (p+81) (ctx+160) 48 t = .ok () u ∧
      Result s u p a (out a x y pair ks) := by
  let plan := out a x y pair ks
  have fit := Nat.le_trans h.before (Nat.le_of_lt p.toNat_lt)
  have off : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
  have lo := h.below
  have hi := h.before
  have im := FundEvent.move h.position.image (t:=t) (fun j _ _ => trace.keep j (by omega))
  have src : BytesAt s (ctx+160) (values plan) := LaneCashPacked.body h.packed h.ok fit
  have data := FundEvent.move src (t:=t) (fun j _ _ => trace.keep j (by omega))
  have sz := h.terms.shape
  have len : (values plan).length = 48 := by simp [values,Cross.enc,width]
  obtain ⟨op,w⟩ := CreateStore.copy im data 81 48 len (by decide)
    (by rw [ps sz];decide) (.inr (by rw [len];omega))
  rw [LaneCashProvisional.copied sz] at w
  refine ⟨_,op,w.data,?_,w.quiet.trans trace.trace,trace.level⟩
  intro j above no
  exact (w.frame j (by rw [size sz];unfold inSpanNat;omega)).trans (trace.keep j above)

theorem accepted (ok : revision a < 2^64) :
    ∃ t, finish ctx m p r rev s = .ok () t ∧ Result s t p a (out a x y pair ks) := by
  obtain ⟨u,op,log⟩ := LaneCashNotify.decision h ok
  obtain ⟨t,last,outcome⟩ := copy h log
  exact ⟨t,(bind_ok_iff ..).mpr ⟨(),u,op,last⟩,outcome⟩

/-- With no changed field the execution counter will be checked at migration. -/
theorem exhausted (over : ¬ revision a < 2^64) :
    (changed a (out a x y pair ks) = true ∧ finish ctx m p r rev s = .err 6010 s) ∨
    (changed a (out a x y pair ks) = false ∧ ∃ t, finish ctx m p r rev s = .ok () t ∧
      Result s t p a (out a x y pair ks)) := by
  have step := LaneCashNotify.exhausted h over
  split at step
  next yes => exact Or.inl ⟨yes,refused step _⟩
  next no =>
    have quiet : LaneCashNotify.Report s s a (out a x y pair ks) := by
      refine ⟨?_,fun _ _ => rfl,?_⟩
      · rw [first,ite_eq_right no,OwnerTriple.noneLogged]
      · rw [cost,ite_eq_right no,Nat.add_zero]
    obtain ⟨t,op,result⟩ := copy h quiet
    exact Or.inr ⟨Bool.eq_false_iff.mpr no,t,(bind_ok_iff ..).mpr ⟨(),s,step,op⟩,result⟩

end Program.LaneCashCopy

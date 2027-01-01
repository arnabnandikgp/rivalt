import LaneCashLiveFinish

namespace Program.LaneCashLiveMembers
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan destination)
open LaneCashPrior (origin generation orders)
open Governance (Env)
open LaneCashPriorImage (loc)
open LaneCashDestination (location fits Built)
open LaneCashIdle (inactive)
open CollectPoolLocator (Layout)
open LaneCashLivePrior (Live)
open LaneCashNewFrame (Effect)
open LaneCashProvision (Original)
open LaneCashWindow (Window)
open LaneCashReady (Ready)
open BankReleaseMark (Mark)
open LaneCashMemberStart (Start)
open LaneCashMemberData (destinationHere)
open TickMemberTag (tag)
variable {s t u z : SvmState} {ctx ip r m : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {k : Key} {D : Layout} {plan : Plan} {req : Request} {keyPtr width : Ptr}

theorem current (h : Start t ctx ip width a plan)
    (prior : LaneCashPrior.valid e a rows) (ok : LaneCashPlan.plan e a rows req = some plan)
    (on : ¬inactive a) (im : Built t u ctx ip width a plan) (fit : fits a plan) :
    TickMemberFrame.Frame t u (ctx+328) 96 ∧ Mark u (ctx+328) (location a plan) (destination plan) ∧
    TickLocate.valid (location a plan) ∧ (tag plan.position (orders a) == 1) = true := by
  obtain ⟨off,nz,_⟩ := LaneCashIndex.live on
  have live : plan.position.q ≠ 0 := by rw [(LaneCashEffects.invariant ok).1];exact nz
  have active := im.2
  simp only [off,Bool.false_eq_true,ite_false,ite_eq_right live,destinationHere h.words,h.width] at active
  obtain ⟨small,qty⟩ := LaneCashFields.bounds prior ok
  obtain ⟨lim,amount⟩ := BankReleaseMark.limits h.funds small live qty
  rw [destinationHere h.words] at lim amount
  exact ⟨active.1,⟨active.2.2,active.2.1,by rw [im.1];exact amount,lim⟩,
    (fit.resolve_left (by simp [off])).resolve_left live,by simp [tag,off,live]⟩

structure Old (D : Layout) (s : SvmState) (ctx : Ptr) (a : Accounts) (k : Key) : Prop where
  member : Mark s (ctx+240) (loc a) (origin a)
  gen : (s.readU64 (ctx+240+19)).toNat = generation a
  ptr : s.readU64 (ctx+416) = D.ptr k

theorem copy (data : Old D s ctx a k) (hi : ctx.toNat+432 ≤ 0x400000000)
    (same : ∀ j : Ptr, ctx.toNat+240 ≤ j.toNat →
      j.toNat < ctx.toNat+323 ∨ (ctx.toNat+416 ≤ j.toNat ∧ j.toNat < ctx.toNat+424) →
        t.mem j = s.mem j) : Old D t ctx a k := by
  have pos : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have gen : (ctx+240+19).toNat = (ctx+240).toNat+19 :=
    u64_add_ofNat_toNat_noWrap (k:=19) (by omega)
  have dst : (ctx+416).toNat = ctx.toNat+416 := u64_add_ofNat_toNat_noWrap (k:=416) (by omega)
  have held : t.readU64 (ctx+240+19) = s.readU64 (ctx+240+19) :=
    MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => same j (by omega) (by omega))
  exact ⟨BankReleaseMark.copy data.member (by omega) (fun j ge lt _ => same j (by omega) (by omega)),
    by rw [held,data.gen],
    (MemBytes.readU64_of_mem_eq (by omega) (fun j ge lt => same j (by omega) (by omega))).trans data.ptr⟩

theorem through (live : Live D z s ctx ip a e rows k)
    (orig : Original D s ctx m ip r keyPtr a) (ok : LaneCashPlan.plan e a rows req = some plan)
    (window : Window D rows) (step : Ready D s t ctx m ip a rows plan [k] req.into)
    (fr : TickMemberFrame.Frame t u (ctx+328) 96) : Old D u ctx a k := by
  obtain ⟨hi,low,mid,key,last,endAt⟩ := orig.bounds
  have lo := orig.below
  have level := step.level
  have pos : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  apply copy (s:=s) ⟨live.member,live.savedGen,live.ptr⟩ (by omega)
  intro j ge off
  exact (fr.keep j (by omega) (by omega)).trans
    (step.keep j (by omega) (by omega) (by omega) (by omega) (by omega)
      (by omega) (by omega) (by omega) (LaneCashRetained.away ok window (by omega)))

theorem looked (prev : Old D s ctx a k)
    (next : Mark s (ctx+328) (location a plan) (destination plan))
    (eff : Effect s t ctx) (lo : s.stackSp.toNat ≤ ctx.toNat) (hi : ctx.toNat+432 ≤ 0x400000000) :
    Old D t ctx a k ∧ Mark t (ctx+328) (location a plan) (destination plan) := by
  have pos : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  exact ⟨copy prev hi (fun j ge off => eff.keep j (by omega) (by omega) (by omega)),
    BankReleaseMark.copy next (by omega) (fun j ge lt _ =>
      eff.keep j (by omega) (by omega) (by omega))⟩

end Program.LaneCashLiveMembers

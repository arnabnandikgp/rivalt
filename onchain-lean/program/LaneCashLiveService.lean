import LaneCashLiveInput

namespace Program.LaneCashLiveService
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan destination journal)
open Governance (Env)
open LaneCashDestination (location licensed)
open CollectPoolLocator (Layout)
open LaneCashPageJournal (start stop)
open LaneCashNewVisit (Visit)
open LaneCashLanding (Landed)
open LaneCashOutcome (record)
open BankReleaseMark (Mark)
open LaneCashMemberFrame (throughFrame afterFrame)
open LaneCashLiveInput (Input)
variable {s t u v z : SvmState} {ctx ip r layout m : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {raw old : Raw} {k dest : Key} {x : Venue.Tick.Member} {D : Layout} {plan : Plan}
    {req : Request} {env : FirmRule.Env} {cap : Ptr} {used : List Key} {keyPtr : Ptr}

variable (h : Input D z s t ctx m ip r keyPtr layout a rows plan req e env k)
include h

theorem prepare (go : licensed a = true)
    (made : TickAfter.make ctx ip (t.readU64 (ip+45)) (t.readU64 (layout+46)) t = .ok () u)
    (fr : TickMemberFrame.Frame t u (ctx+328) 96)
    (next : Mark u (ctx+328) (location a plan) (destination plan))
    (signed : TickLocate.valid (location a plan)) :
    ∃ old dest, LaneCashLanding.Input D u ctx r (u.readU64 (layout+56)) e a rows plan k dest old := by
  obtain ⟨old,name,source⟩ := LaneCashPageJournal.prior h.ok h.live h.active h.envelope
  obtain ⟨dest,resp,win⟩ := h.call go u made
  have lo := h.ready.bank.view.lo
  have high : 0x400000000 ≤ r.toNat := by
    obtain ⟨_,start,mid,key,last,_⟩ := h.orig.bounds
    omega
  have low := h.orig.bounds.low
  have endAt := h.orig.bounds.endAt
  have bank := throughFrame h.ready.bank (LaneCashCarry.window h.window plan) (by omega) fr
  have record := afterFrame h.orig.bounds lo h.orig.shape
    (LaneCashRetained.record h.orig h.ok h.window h.ready) fr
  have len := h.size
  have cap := (read64 (LaneCashLiveInput.layoutAt h fr) 56 (by omega)).symm
  have index := LaneCashDestinationRule.indexed h.dir h.live.valid h.active h.ok
    record.image record.size cap D old
  have pos : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  have space := LaneCashLiveInput.budget h fr
  have visit : Visit u ctx r e a plan rows k dest :=
    ⟨bank.view,by omega,LaneCashLiveInput.pid h fr,record.image,high,record.size,(index old).link.id,
      next.data,by omega,signed,resp.1,resp.2⟩
  exact ⟨old,dest,bank,visit,win,h.live.bank.sz,source,name,h.active,go,index,
    h.assigned,h.envelope,h.apart⟩

theorem release (fr : TickMemberFrame.Frame t u (ctx+328) 96)
    (next : Mark u (ctx+328) (location a plan) (destination plan))
    (name : old.account.key = k)
    (land : Landed D u v ctx r (u.readU64 (layout+56)) e a rows plan k dest old raw) :
    ReleaseLive.Input v ctx layout r (u.readU64 (layout+56)) e a.domain a.layout a.execution
      (journal plan rows) (start D a old) (stop D a plan raw) := by
  have prev := LaneCashLiveMembers.through h.live h.orig h.ok h.window h.ready fr
  have below := h.ready.bank.view.lo
  have high := h.orig.bounds.low
  have depth := fr.level
  have room := LaneCashLiveInput.budget h fr
  have used := land.frame.level
  obtain ⟨x,y⟩ := LaneCashLiveMembers.looked prev next land.frame (by omega) (by omega)
  have dir := h.dir
  simp only [LaneCashWire.directory,Bool.and_eq_true,beq_iff_eq] at dir
  exact LaneCashLivePair.release land x y h.live name (by omega) h.orig.bounds dir.1.1.2
    (LaneCashLiveInput.limit h fr land.frame) h.left h.right

end Program.LaneCashLiveService

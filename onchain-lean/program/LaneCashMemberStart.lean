import LaneCashMemberData

namespace Program.LaneCashMemberStart
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open LaneCashProvision (Original)
open LaneCashBank (spent)
open CollectPoolLocator (Layout)
open Governance (Env)
open LaneCashClaimBody (values)
open LaneCashReady (Ready)
open LaneCashPrior (orders)
open TickMemberFunds (allowed)
open WideMemory (Fits)
open LaneCashFields (activeWidth)
open LaneCashMemberWords (group)
open TickMemberImage (Inputs)
open LaneCashMemberData (Readings reads)
variable {s t : SvmState} {ctx m ip r b keyPtr : Ptr} {a : Accounts} {rows : List Raw}
    {older : List Key} {req : Request} {D : Layout} {e : Env} {plan : Plan} {w q : Ptr}

theorem nextInputs (h : Readings s ip a plan) (claims : BytesAt s (ctx+160) (values plan))
    (prior : LaneCashPrior.valid e a rows) (ok : LaneCashPlan.plan e a rows req = some plan)
    (wd : w.toNat = LaneCashPrior.width a) (room : 96 ≤ s.stackSp.toNat)
    (above : s.stackSp.toNat ≤ ctx.toNat) (sep : ctx.toNat+472 ≤ ip.toNat)
    (fit : ip.toNat+157 ≤ 2^64) :
    Inputs s (ctx+328) ip (ctx+160) w (s.readU64 (ip+149)) plan.position (orders a) := by
  have d : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  refine ⟨⟨room,by omega,by omega⟩,by omega,fit,rfl,h.qty,h.pending,?_⟩
  intro off live
  have q : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k:=160) (by omega)
  have b : (ip+65).toNat = ip.toNat+65 := u64_add_ofNat_toNat_noWrap (k:=65) (by omega)
  have mid : (ctx+160+16).toNat = (ctx+160).toNat+16 :=
    u64_add_ofNat_toNat_noWrap (k:=16) (by omega)
  have last : (ctx+160+32).toNat = (ctx+160).toNat+32 :=
    u64_add_ofNat_toNat_noWrap (k:=32) (by omega)
  obtain ⟨cp,tr,fu⟩ := group claims
  exact ⟨⟨by omega,by omega,by omega,by omega⟩,
    ⟨⟨by unfold Fits;omega,by omega,h.basis⟩,⟨by unfold Fits;omega,by omega,cp⟩,
    ⟨by unfold Fits;omega,by omega,tr⟩,⟨by unfold Fits;omega,by omega,fu⟩⟩,
    activeWidth prior ok wd off live⟩

theorem budget (a : Accounts) (plan : Plan) (dir : Bool) :
    LaneCashReady.cost a plan dir ≤ 800 := by
  unfold LaneCashReady.cost LaneCashNotify.cost spent
  split
  · decide
  · split <;> split <;> decide

structure Start (s : SvmState) (ctx ip w : Ptr) (a : Accounts) (plan : Plan) : Prop where
  words : Readings s ip a plan
  inputs : Inputs s (ctx+328) ip (ctx+160) w (s.readU64 (ip+149)) plan.position (orders a)
  funds : allowed (s.readU64 (ip+45)) (s.readU64 (ip+149))
  width : w.toNat = LaneCashPrior.width a

theorem start (original : Original D s ctx m ip r keyPtr a)
    (prior : LaneCashPrior.valid e a rows) (ok : LaneCashPlan.plan e a rows req = some plan)
    (ready : Ready D s t ctx m ip a rows plan older req.into)
    (wd : w.toNat = LaneCashPrior.width a) (room : 896 ≤ s.stackSp.toNat) :
    Start t ctx ip w a plan := by
  obtain ⟨lo,start,mid,key,last,_⟩ := original.bounds
  have h := reads original.shape ready.position ok
  have level := ready.level
  have depth := budget a plan req.into
  have below := original.below
  have hi := r.toNat_lt
  exact ⟨h,nextInputs h ready.claims prior ok wd (by omega) (by omega) (by omega) (by omega),
    LaneCashMemberData.allowedHere h ok,wd⟩

end Program.LaneCashMemberStart

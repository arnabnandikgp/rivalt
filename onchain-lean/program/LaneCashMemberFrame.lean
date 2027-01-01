import LaneCashIdle

namespace Program.LaneCashMemberFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open LaneCashProvisional (Shape)
open LaneCashBank (Bank)
open LaneCashWindow (Window)
open CollectPoolLocator (Layout)
open Governance (Env)
open LaneCashEvents (first revision)
open LaneCashPrior (orders)
open LaneEndField (len)
open TickMemberTag (tag)
open TickMemberFrame (Frame)
open TickAfter (page)
open LaneCashDestination (Built)
open LaneCashIdle (inactive)
variable {s t : SvmState} {ctx m ip r keyPtr layout : Ptr} {a : Accounts} {rows : List Raw}
    {req : Request} {D : Layout} {e : Env} {plan : Plan} {w : Ptr} {j : Ptr} {depth : Nat}
    {used : List Key}

theorem throughFrame (bank : Bank D s ctx rows used) (window : Window D rows)
    (lo : 0x400000000 ≤ D.base) (fr : Frame s t (ctx+328) depth) :
    Bank D t ctx rows used := by
  have low := bank.low
  have below := bank.view.lo
  have sp := fr.level
  have point : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  exact LaneCashCarry.carry window bank ⟨by omega,
    fun j _ => fr.keep j (by omega) (.inr (by omega)),
    fun j _ _ => fr.keep j (by omega) (.inl (by omega))⟩

theorem afterFrame (bound : LaneCashAttach.Bounds D ctx m ip r keyPtr)
    (below : s.stackSp.toNat ≤ ctx.toNat) (h : Shape a)
    (record : BytesAt s r a.execution.data) (fr : Frame s t (ctx+328) depth) :
    TickRecord.Record t ctx r a.execution := by
  obtain ⟨low,start,mid,key,last,_⟩ := bound
  have point : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  exact ⟨FundEvent.move record (fun j _ _ => fr.keep j (by omega) (.inr (by omega))),
    h.execution,by omega⟩

theorem exactLast (im : TickRecord.Record s ctx r a.execution) :
    TickAfter.last r s = if revision a < 2^64 then .ok () s else .err 6010 s := by
  have len := im.size
  have rev : (s.readU64 (r+108)).toNat = read a.execution.data 108 8 := read64 im.image 108 (by omega)
  have bound := (s.readU64 (r+108)).toNat_lt
  have full : (0xffffffffffffffff:Ptr).toNat = 2^64-1 := rfl
  rw [TickAfter.revision,revision]
  simp only [← UInt64.toNat_inj,full]
  split <;> split <;> first | rfl | omega

theorem noPage (h : TickRecord.Record t ctx r a.execution)
    (ok : LaneCashPlan.plan e a rows req = some plan) (off : inactive a)
    (im : Built s t ctx ip w a plan)
    (step : Tick.after ctx r ip layout (s.readU64 (ip+45)) s =
      page ctx r (tag plan.position (orders a) == 1) t) :
    Tick.after ctx r ip layout (s.readU64 (ip+45)) s =
      if revision a < 2^64 then .ok () t else .err 6010 t := by
  rw [step,(LaneCashIdle.hold ok off im).1,show page ctx r false = TickAfter.last r by rfl,
    exactLast h]

end Program.LaneCashMemberFrame

import LaneCashLiveMembers

namespace Program.LaneCashLivePair
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan destination journal)
open LaneCashPrior (shard)
open Governance (Env)
open LaneCashDestination (location)
open CollectPoolLocator (Layout)
open TickPath (Site)
open TickDirectory (Resolved)
open LaneCashLivePrior (Live)
open LaneCashPageJournal (start stop)
open LaneCashLanding (Landed)
open BankReleaseMark (Mark)
open LaneCashLiveMembers (Old)
open LaneCashAttach (Bounds)
variable {s t z w : SvmState} {ctx ip r layout m : Ptr} {a : Accounts} {rows : List Raw} {e : Env}
    {raw old : Raw} {k dest : Key} {x : Venue.Tick.Member} {D : Layout} {plan : Plan}
    {d : Venue.Tick.Cell} {cap : Ptr} {keyPtr : Ptr}

theorem pair (land : Landed D s t ctx r cap e a rows plan k dest old raw)
    (prev : Old D t ctx a k) (next : Mark t (ctx+328) (location a plan) (destination plan))
    (name : old.account.key = k) (above : 0x400000000 ≤ (D.ptr k).toNat)
    (space : 704 ≤ t.stackSp.toNat) :
    TickHandoff.Pair t (start D a old) (stop D a plan raw) (ctx+240) (ctx+328) := by
  have lo := land.bank.view.lo
  have hi := land.bank.low
  have oldAt : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have newAt : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  have data := CollectPoolLocator.original (d:=D) land.bank.view.tab land.bank.atPtr
  have pa := land.context.old
  have pb := land.context.dest
  have one := (RiskWire.lookup_bound pa.lookup).1
  have two := (RiskWire.lookup_bound pb.lookup).1
  have lowA : 0x400000000 ≤ (start D a old).p.toNat := by
    change 0x400000000 ≤ (D.ptr old.account.key).toNat
    rw [name];exact above
  have lowB : 0x400000000 ≤ (stop D a plan raw).p.toNat := by
    change 0x400000000 ≤ (D.ptr raw.account.key).toNat
    rw [land.name];exact land.space.1
  refine ⟨land.pages,?_,?_,by omega,by omega⟩
  · exact BankReleaseMark.real prev.member (data _ one) pa.size (by omega) (by omega)
      (by change _ ≤ (start D a old).p.toNat;omega) pa.off
  · exact BankReleaseMark.real next (data _ two) pb.size (by omega) (by omega)
      (by change _ ≤ (stop D a plan raw).p.toNat;omega) pb.off

theorem release (land : Landed D s t ctx r cap e a rows plan k dest old raw)
    (prev : Old D t ctx a k) (next : Mark t (ctx+328) (location a plan) (destination plan))
    (live : Live D z w ctx ip a e rows k) (name : old.account.key = k)
    (space : 704 ≤ t.stackSp.toNat) (bounds : Bounds D ctx m ip r keyPtr)
    (domain : key a.execution 42 = a.domain.account.key)
    (limit : t.readU64 (layout+56) = cap)
    (left : ip.toNat+157 ≤ layout.toNat) (right : layout.toNat+64 ≤ r.toNat) :
    ReleaseLive.Input t ctx layout r cap e a.domain a.layout a.execution (journal plan rows)
      (start D a old) (stop D a plan raw) := by
  have both := pair land prev next name live.space.1 space
  have lo := land.bank.view.lo
  have hi := land.bank.low
  have oldAt : (ctx+240).toNat = ctx.toNat+240 := u64_add_ofNat_toNat_noWrap (k:=240) (by omega)
  have newAt : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  have pos : (layout+56).toNat = layout.toNat+56 :=
    u64_add_ofNat_toNat_noWrap (k:=56) (by have := r.toNat_lt;omega)
  obtain ⟨_,low,mid,key,_,endAt⟩ := bounds
  have high (site : Site) (resolved : Resolved e a.layout (shard a) (journal plan rows) site) :
      r.toNat+124 ≤ (D.ptr site.raw.account.key).toNat := by
    have len := (land.bank.sz _ (RiskWire.lookup_bound resolved.lookup).1).trans resolved.size
    exact Nat.le_trans endAt (D.low _ (by rw [len];decide))
  have one : r.toNat+124 ≤ (start D a old).p.toNat := high _ land.context.old
  have two : r.toNat+124 ≤ (stop D a plan raw).p.toNat := high _ land.context.dest
  have x : (start D a old).p = D.ptr k := congrArg D.ptr name
  have y : (stop D a plan raw).p = D.ptr dest := congrArg D.ptr land.name
  exact ⟨⟨land.context,
    ⟨both,LaneCashMarked.tag next,prev.ptr.trans x.symm,land.ptr.trans y.symm,
      by rw [x];exact live.space,by rw [y];exact land.space,limit,by omega,by omega⟩,
    ⟨land.recData,one,two,next.data⟩,prev.gen⟩,space,by omega,prev.member.data,domain⟩

end Program.LaneCashLivePair

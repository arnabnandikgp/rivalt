import LaneCashPageFrame

namespace Program.LaneCashPageImages
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan journal)
open Governance (Env)
open LaneCashHost (placement)
open CollectPoolLocator (Layout Sized Data)
open TickPath (Site)
open LaneCashPageJournal (start stop)
open LaneCashLanding (Landed)
open LaneCashLiveFinish (Done)
open LaneCashPageNames (data lengths lookup)
open LaneCashAttach (Bounds)
open LaneCashPageFrame (Free Apart unchanged other)
variable {s t u y : SvmState} {ctx ip r m keyPtr cap j : Ptr} {a : Accounts} {rows : List Raw}
    {e : Env} {raw old item : Raw} {k dest : Key} {x : Venue.Tick.Member} {D : Layout} {plan : Plan}
    {c d : Venue.Tick.Cell} {out : Venue.Tick.Change} {src dst : Site}

variable (land : Landed D s t ctx r cap e a rows plan k dest old raw)
    (done : Done t u ctx r cap a rows plan (start D a old) (stop D a plan raw) out)
    (bounds : Bounds D ctx m ip r keyPtr) (sep : Apart D)
include land done bounds sep

theorem untouched (sel : RiskWire.lookup (journal plan rows) item.account.key = some item)
    (left : item.account.key ≠ old.account.key) (right : item.account.key ≠ raw.account.key) :
    D.size item.account.key = item.data.length ∧ BytesAt u (D.ptr item.account.key) item.data := by
  obtain ⟨hi,low,mid,key,last,endAt⟩ := bounds
  have mem := (RiskWire.lookup_bound sel).1
  have sz := land.bank.sz item mem
  have original := CollectPoolLocator.original (d:=D) land.bank.view.tab land.bank.atPtr item mem
  have pos : (ctx+328).toNat = ctx.toNat+328 := u64_add_ofNat_toNat_noWrap (k:=328) (by omega)
  have gen : (ctx+328+19).toNat = (ctx+328).toNat+19 :=
    u64_add_ofNat_toNat_noWrap (k:=19) (by omega)
  have lo := land.bank.view.lo
  refine ⟨sz,FundEvent.move original ?_⟩
  intro j ge lt
  have greater := D.low item.account.key (by omega)
  exact unchanged land done (by omega) (other land sep sz left right ge lt)
    (by unfold Free inSpanNat;omega)

theorem selected (sel : RiskWire.lookup out.pages item.account.key = some item) :
    D.size item.account.key = item.data.length ∧ BytesAt u (D.ptr item.account.key) item.data := by
  obtain ⟨c,d,post⟩ := done.receipt
  have x := land.context.old
  have y := land.context.dest
  obtain ⟨aLen,bLen⟩ := lengths (src:=start D a old) (dst:=stop D a plan raw)
    x.size y.size x.off y.off c d
  by_cases left : item.account.key = old.account.key
  · rw [left] at sel ⊢
    have id := Option.some.inj (sel.symm.trans post.left)
    rw [id]
    exact ⟨(data land _ x).1.trans aLen.symm,post.origin⟩
  by_cases right : item.account.key = raw.account.key
  · rw [right] at sel ⊢
    have id := Option.some.inj (sel.symm.trans post.right)
    rw [id]
    exact ⟨(data land _ y).1.trans bLen.symm,post.destination⟩
  rw [post.other _ left right] at sel
  exact untouched land done bounds sep sel left right

theorem result (ok : placement e a rows plan = some out) :
    Sized D out.pages ∧ Data D u out.pages := by
  have uniq := land.bank.view.distinct
  rw [← LaneCashPageNames.migrated land ok] at uniq
  exact ⟨fun x mem => (selected land done bounds sep (lookup uniq mem)).1,
    fun x mem => (selected land done bounds sep (lookup uniq mem)).2⟩

end Program.LaneCashPageImages

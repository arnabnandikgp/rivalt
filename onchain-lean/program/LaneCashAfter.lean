import LaneCashCarry

namespace Program.LaneCashAfter
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashBank (Bank Result spent outside)
open LaneCashPlan (out pay journal witnesses)
open LaneCashWire (Accounts)
open LaneCashProvisional (root ms)
open LaneCashAttach (Before)
open LaneCashWindow (Window)
open LaneCashInvoice (Provider)
open LaneCashEvents (first)
open CollectPoolLocator (Layout)
open Portfolio (Row due)
open Governance (Env)
variable {s t u : SvmState} {ctx m ip r keyPtr seq b : Ptr} {D : Layout} {ac : Accounts} {x : Row}
    {y : LaneCashMove.Funds} {rows : List Raw} {used older : List Key}
    {pair : Option LaneCashPlan.AccountsPaid} {e : Env} {plan : LaneCashPlan.Plan}

theorem members (bank : Bank D s ctx rows (used ++ older))
    (svc : 0 < (due x).toNat → Provider s ctx ip rows (used ++ older) e ac)
    (paid : pay e ac rows (due x).toNat = some pair) (y : LaneCashMove.Funds) :
    LaneCashTable.validPair D rows (out ac x y pair used) := by
  by_cases zero : (due x).toNat = 0
  · rw [zero,LaneCashSelection.zero] at paid
    cases paid
    trivial
  have pos := Nat.pos_of_ne_zero zero
  obtain ⟨_,_,_,h⟩ := svc pos
  obtain ⟨a,b,c,ok,_,rfl⟩ := (LaneCashSelection.debt pos).mp paid
  exact LaneCashTable.pairOk (z:=⟨a,b,c⟩) bank.sz ok h.keys

structure After (D : Layout) (s u : SvmState) (ctx m ip : Ptr) (ac : Accounts)
    (rows : List Raw) (plan : LaneCashPlan.Plan) (older : List Key) : Prop where
  bank : Bank D u ctx (journal plan rows) (witnesses plan ++ older)
  margin : BytesAt u m (root ac plan).data
  position : BytesAt u ip (LaneCashOutcome.position ac plan).data
  level : u.stackSp.toNat + LaneCashNotify.cost ac plan + spent plan = s.stackSp.toNat
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < ctx.toNat+32 ∨ ctx.toNat+40 ≤ j.toNat) →
    (j.toNat < ip.toNat ∨ ip.toNat+157 ≤ j.toNat) →
    outside D plan j → u.mem j = s.mem j
  trace : traceOf u = traceOf (OwnerTriple.logged s (first ac plan))

theorem trace (events : List Bytes) (quiet : traceOf t = traceOf s) :
    traceOf (OwnerTriple.logged t events) = traceOf (OwnerTriple.logged s events) := by
  simp only [traceOf,Prod.mk.injEq] at quiet
  simp only [OwnerTriple.logged,traceOf,Prod.mk.injEq]
  grind

theorem result (h : Before D s ctx m ip r keyPtr ac x y used)
    (bank : Bank D s ctx rows (used ++ older)) (window : Window D rows)
    (loaded : LaneCashTable.validPair D rows (out ac x y pair used))
    (receipt : Result D s t ctx rows (out ac x y pair used) older seq)
    (post : LaneCashCopy.Result t u ip ac (out ac x y pair used)) :
    After D s u ctx m ip ac rows (out ac x y pair used) older := by
  obtain ⟨low,start,mid,key,last,endAt⟩ := h.bounds
  have level := receipt.depth
  have depth := post.level
  have below := h.below
  have bankT := LaneCashView.view bank (by omega) window loaded receipt
  refine ⟨LaneCashCarry.carry (LaneCashCarry.window window _) bankT ?_,?_,post.bytes,
    by rw [depth,level],?_,?_⟩
  · exact ⟨by omega,fun j _ => post.keep j (by omega) (by omega),
      fun j _ _ => post.keep j (by omega) (by omega)⟩
  · apply FundEvent.move h.margin
    intro j ge lt
    rw [ms h.shape] at lt
    exact (post.keep j (by omega) (by omega)).trans
      (receipt.below j (by omega) (by omega) (by omega))
  · intro j ge skip no avoid
    exact (post.keep j (by omega) no).trans (receipt.keep j ge skip avoid)
  · rw [post.trace]
    exact trace _ receipt.quiet

end Program.LaneCashAfter

import LaneCashDepositLimit

namespace Program.LaneCashReady
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts)
open LaneCashPlan (Plan topUp journal witnesses)
open LaneCashOutcome (position)
open LaneCashProvisional (root)
open LaneCashDeposit (credit)
open LaneCashProvision (Original)
open LaneCashReplica (image)
open LaneCashBank (Bank outside spent)
open LaneCashWindow (Window)
open CollectPoolLocator (Layout)
open LaneCashIncoming (Moved)
open LaneCashEvents (first changed)
open LaneCashClaimBody (values)
open LaneCashApplied (Applied)
variable {s t u : SvmState} {ctx m ip r l b n keyPtr : Ptr} {a : Accounts} {rows : List Raw}
    {older : List Key} {D : Layout} {plan : Plan}

def cost (a : Accounts) (plan : Plan) (dir : Bool) :=
  if dir then 0 else LaneCashNotify.cost a plan + spent plan + 112 + 192

structure Ready (D : Layout) (s t : SvmState) (ctx m ip : Ptr) (a : Accounts)
    (rows : List Raw) (plan : Plan) (older : List Key) (dir : Bool) : Prop where
  bank : Bank D t ctx (journal plan rows) (witnesses plan ++ older)
  margin : BytesAt t m (root a plan).data
  position : BytesAt t ip (LaneCashOutcome.position a plan).data
  claims : BytesAt t (ctx+160) (values plan)
  level : t.stackSp.toNat + cost a plan dir = s.stackSp.toNat
  trace : traceOf t = traceOf (OwnerTriple.logged s (first a plan))
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat →
    (j.toNat < ctx.toNat+32 ∨ ctx.toNat+40 ≤ j.toNat) →
    (j.toNat < ctx.toNat+80 ∨ ctx.toNat+128 ≤ j.toNat) →
    (j.toNat < ctx.toNat+144 ∨ ctx.toNat+152 ≤ j.toNat) →
    (j.toNat < ctx.toNat+160 ∨ ctx.toNat+240 ≤ j.toNat) →
    (j.toNat < ctx.toNat+432 ∨ ctx.toNat+472 ≤ j.toNat) →
    (j.toNat < m.toNat ∨ m.toNat+1698 ≤ j.toNat) →
    (j.toNat < ip.toNat ∨ ip.toNat+157 ≤ j.toNat) →
    outside D plan j → t.mem j = s.mem j

theorem incoming (original : Original D s ctx m ip r keyPtr a) (bank : Bank D s ctx rows older)
    (window : Window D rows) (step : Moved s t ctx m ip a n) :
    Ready D s t ctx m ip a rows (topUp a (credit a n)) older true := by
  have pos : BytesAt t ip (position a (topUp a (credit a n))).data := by
    rw [LaneCashDeposit.exactPosition original.shape];exact step.position
  obtain ⟨lo,start,mid,key,_,_⟩ := original.bounds
  refine ⟨LaneCashIncoming.carry original bank window step,step.margin,pos,
    image original.shape pos step.copy (by omega),by rw [step.level];rfl,?_,?_⟩
  · rw [show first a (topUp a (credit a n)) = [] by simp [first,changed,topUp],
      OwnerTriple.noneLogged]
    exact step.quiet
  · intro j _ _ _ _ data _ ma p _
    exact step.keep j (by omega) ma p

theorem outgoing (original : Original D s ctx m ip r keyPtr a)
    (op : LaneCash.withdraw ctx m ip l b r n s = .ok () u)
    (scan : CollectView.Effect s t ctx 192) (step : Applied D t u ctx m ip a rows plan older) :
    Ready D s u ctx m ip a rows plan older false := by
  obtain ⟨lo,start,mid,key,last,_⟩ := original.bounds
  have endPos := r.toNat_lt
  have level := scan.level
  have eq := LaneCashReplica.withdrawal (by omega) (by omega) op
  refine ⟨step.bank,step.margin,step.position,image original.shape step.position eq (by omega),
    ?_,step.trace.trans (LaneCashAfter.trace _ scan.trace),?_⟩
  · have depth := step.level
    simp only [cost,Bool.false_eq_true,ite_false];omega
  intro j ge mask accum charge data rates ma p journal
  exact (step.keep j (by omega) mask accum charge data rates ma p journal).trans (scan.keep j ge mask)

end Program.LaneCashReady

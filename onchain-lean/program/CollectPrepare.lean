import CollectPayPaid

namespace Program.CollectPrepare
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open CollectDistribution CollectCharge CollectSerialized CollectProgress CollectPair CollectMask CollectView CollectBits CollectWitness
open CollectPrefix CollectRows CollectBudgetPass CollectBefore CollectPayEnd CollectPayPaid CashAccountsRead CashEntry

/-! Factor the host comparison at the same boundary as the source.
The ordinary admission hypotheses do not include a planning decision. -/
structure Ordinary (b : Book) (q : Input) : Prop where
  context : q.context = b.c
  check : CashAccounts.check b.e.runtime b.c = true
  withdraw : q.withdraw = true
  cash : q.balances.funds.cash = word b.m 83
  backed : Custody.backed q.balances.funds = true

def prepare (b : Book) (q : Input) :=
  Cross.prepare b.e.runtime b.dir b.e.clock q b.m b.xs

variable {b : Book} {s t u : SvmState} {rows : List Row} {p : Slots} {count : Ptr}
    {q : Input} {balances : Balances} {a : Int} {payments : List Collection} {out : Cross.Stage}

theorem countRows (xs : List Row) (a b : Int) :
    (distribute a b xs).length = xs.length := by
  induction xs generalizing b with
  | nil => rfl
  | cons x xs ih => rw [distribute,List.length_cons,List.length_cons,ih]

theorem length (ok : Allowed b (positions b) q.amount rows a payments) :
    payments.length = positions b := by
  obtain ⟨_,_,_,_,_,_,_,_,eq⟩ := Portfolio.admission.mp ok.2
  rw [eq,collections,countRows,ok.1.size]

theorem collect (h : Ordinary b q) (ok : Allowed b (positions b) q.amount rows a payments) :
    ∃ balances, Cross.collect q.balances a = some balances := by
  have ha := (Portfolio.funded ok.2).1
  obtain ⟨_,hr,pos,_,_,_,_,cash,_⟩ := Portfolio.admission.mp ok.2
  have c := (CollectCeiling.whole (debt rows).toNat).1
  rw [Int.toNat_of_nonneg (nonnegative rows)] at c
  have ha' : 0 ≤ a ∧ a ≤ ((word b.m 83).toNat : Int) := by omega
  simp [Cross.collect,guard,h.backed,h.cash,ha'.1,ha'.2]

theorem equivalent (occ : Occupied s p b count) (h : Ordinary b q) :
    prepare b q = some (balances,out) ↔
      CollectCross.CrossMargin b.m ∧ ∃ rows a payments,
        Allowed b (positions b) q.amount rows a payments ∧
        Cross.collect q.balances a = some balances ∧ Approved b rows payments out := by
  have cap := occ.inputs.cap
  have max := occ.inputs.max
  have empty := occ.session
  unfold positions at empty
  rw [prepare,CollectSeries.exact]
  simp [guard,Option.bind_eq_some_iff,Prod.exists,h.context,h.check,h.withdraw,cap,max,empty,
    h.cash,CollectCross.CrossMargin,positions,
    Approved,hostRun,start]
  intro _ _
  constructor
  · rintro ⟨rs,hr,av,cs,plan,bal,hb,len,st,loop,keys,rfl,rfl⟩
    exact ⟨rs,av,cs,⟨hr,plan⟩,hb,loop,keys⟩
  · rintro ⟨rs,av,cs,⟨hr,plan⟩,hb,loop,keys⟩
    exact ⟨rs,hr,av,cs,plan,_,hb,length (b := b) (q := q) ⟨hr,plan⟩,_,loop,keys,rfl,rfl⟩

end Program.CollectPrepare

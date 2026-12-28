import CashProof
import FundSpec
import FundWrite

namespace Program.CashPlan
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts CashEntry OwnerImage OwnerEvents FundSpec

/-! Checked scalar accounting applies after any portfolio collections.
Only the updates use modular arithmetic. The guard is equivalent to the
unbounded, backed transition before the transfer is attempted. -/
def delta (n : UInt64) (withdraw : Bool) := if withdraw then 0-n else n
def expected (v n : UInt64) (withdraw : Bool) := if withdraw then v-n else v+n

def change (a : Custody.State) (n : UInt64) (withdraw : Bool) : Custody.State :=
  ⟨a.cash + delta n withdraw,a.active + delta n withdraw,a.fees,a.settlement,
    expected a.vault n withdraw⟩

def post (a : Balances) (n : UInt64) (withdraw : Bool) (wallet : UInt64) : Balances :=
  ⟨change a.funds n withdraw,wallet,a.ledgerSeq+1,a.marginSeq+1⟩

def Ready (a : Balances) (n : UInt64) (w : Bool) :=
  (Custody.plan a.funds n w).isSome = true

def Counters (a : Balances) :=
  Transfer.next a.ledgerSeq = some (a.ledgerSeq+1) ∧
  Transfer.next a.marginSeq = some (a.marginSeq+1)

theorem update {a b : Custody.State} {n : UInt64} {w : Bool}
    (h : Custody.plan a n w = some b) : change a n w = b := by
  have sub (x : UInt64) : x+(0-n) = x-n := by
    rw [← UInt64.toNat_inj,UInt64.toNat_add,UInt64.toNat_sub,UInt64.toNat_sub,UInt64.toNat_zero]
    have := n.toNat_lt
    have := x.toNat_lt
    omega
  unfold Custody.plan at h
  cases w <;> simp only [Bool.false_eq_true,ite_false,ite_true] at h <;>
    split at h <;> try contradiction
  all_goals split at h <;> cases h <;> simp only [change,expected,delta,Bool.false_eq_true,ite_false,ite_true,sub]

theorem next {v t : UInt64} (h : Transfer.next v = some t) : v+1 = t := by
  unfold Transfer.next at h
  split at h
  · exact Option.some.inj h
  · contradiction

theorem result {a b : Balances} {n slot wallet vault : UInt64} {w : Bool} {fetch : Unit → Response}
    (reply : (fetch ()).reloaded = some (wallet,vault)) :
    finish a n w fetch = some (b,slot) ↔ Ready a n w ∧
      vault = expected a.funds.vault n w ∧ Counters a ∧ (fetch ()).clock = some slot ∧
      post a n w wallet = b := by
  unfold finish Ready Counters
  simp only [reply]
  cases hp : Custody.plan a.funds n w with
  | none => simp
  | some funds =>
    obtain rfl := update hp
    cases h1 : Transfer.next a.ledgerSeq with
    | none => simp
    | some i =>
      obtain rfl := next h1
      cases h2 : Transfer.next a.marginSeq with
      | none => simp
      | some j =>
        obtain rfl := next h2
        by_cases eq : vault = expected a.funds.vault n w <;>
          simp [post,change,eq,guard,Option.bind_eq_some_iff]

theorem admit (s t : SvmState) (m l v n : Ptr) (w : Bool) :
    Cash.admit m l v n w s = .ok () t ↔
      (Custody.plan (CashProof.balances s m l v) n w).isSome = true ∧ t = s := by
  rw [← CashProof.exactGuard]
  refine ⟨?_,by rintro ⟨ok,rfl⟩;exact ok⟩
  intro run
  have eq : t = s := by
    cases w <;> simp only [Cash.admit,Bool.false_eq_true,ite_false,ite_true,bind_ok_iff,
      OwnerContext.one,require_ok_iff,loadU64,rawLoadU64,SvmStep.ok.injEq] at run <;> grind
  exact ⟨eq ▸ run,eq⟩

end Program.CashPlan

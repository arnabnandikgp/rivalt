import ReleaseCollectPaid

namespace Program.ReleaseCollectCheck
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseSlot ReleaseQuote ReleasePool CollectShardHost
variable {s t u v y : SvmState} {ctx pp row lp acc seq : Ptr} {p pool : Raw} {x : Row}
    {f : Custody.State} {e : Env} {domain : Key} {xs : List Raw} {keys : RiskWire.Keys}
    {used : List Key} {st out : Cross.Stage}

open ReleaseCollectRow ReleaseRoute
variable {l : Raw} {b : Slots}
def run (ctx pp row lp : Ptr) : SolanaM Unit := do
  Collect.applyRow ctx (pp+53) row lp
  Collect.finish ctx

def allowed (e : Env) (domain : Key) (p : Raw) (xs : List Raw) (st : Cross.Stage)
    (keys : RiskWire.Keys) (x : Row) (out : Cross.Stage) :=
  ReleaseCollectRow.host e domain p st keys x = some out ∧ Cross.accountSet xs out.used = true

variable (h : Ready s ctx pp row lp e domain p l xs keys st.used x)
    (init : st.logs = [])
    (same : RiskWire.lookup st.remaining keys.settlement = RiskWire.lookup xs keys.settlement)

include h init same in
theorem applies :
    (∃ y, Collect.applyRow ctx (pp+53) row lp s = .ok () y) ↔
      ∃ result, ReleaseCollectRow.host e domain p st keys x = some result := by
  rcases h.branch with zero | ⟨_,charged⟩
  · obtain ⟨u,result,op,ok,_⟩ := ReleaseCollectRow.free zero h.ledger h.size init e domain
    exact ⟨fun _ => ⟨result,ok⟩,fun _ => ⟨u,op⟩⟩
  · exact ReleaseCollectPaid.accepted charged same

include h init same in
theorem applied (op : Collect.applyRow ctx (pp+53) row lp s = .ok () y)
    (ok : ReleaseCollectRow.host e domain p st keys x = some out) :
    Post s y ctx pp row lp domain p l xs keys x st out := by
  rcases h.branch with zero | ⟨_,charged⟩
  · obtain ⟨u,result,step,eq,post⟩ := ReleaseCollectRow.free zero h.ledger h.size init e domain
    rw [op] at step
    rw [ok] at eq
    cases step
    cases eq
    exact post
  · exact ReleaseCollectPaid.result charged same h.ledger h.size init op ok

include h init same in
theorem receipt (op : run ctx pp row lp s = .ok () y) :
    ∃ result, allowed e domain p xs st keys x result ∧
      Post s y ctx pp row lp domain p l xs keys x st result := by
  obtain ⟨⟨⟩,u,step,last⟩ := (bind_ok_iff ..).mp op
  obtain ⟨result,ok⟩ := (applies h init same).mp ⟨u,step⟩
  have post := applied h init same step ok
  obtain ⟨mask,rfl⟩ := (post.mask y).mp last
  exact ⟨result,⟨ok,mask⟩,post⟩

include h init same in
theorem decision :
    (∃ y, run ctx pp row lp s = .ok () y) ↔ ∃ result, allowed e domain p xs st keys x result := by
  constructor
  · rintro ⟨y,op⟩
    obtain ⟨w,ok,_⟩ := receipt h init same op
    exact ⟨w,ok⟩
  · rintro ⟨w,ok,mask⟩
    obtain ⟨u,step⟩ := (applies h init same).mpr ⟨w,ok⟩
    have post := applied h init same step ok
    exact ⟨u,(bind_ok_iff ..).mpr ⟨(),u,step,(post.mask u).mpr ⟨mask,rfl⟩⟩⟩

theorem finish (s : SvmState) (ctx : Ptr) (no : Collect.finish ctx s ≠ .ok () s) :
    Collect.finish ctx s = .err 6028 s := by
  have value (p : Ptr) : loadU64 ctx p s = .ok (s.readU64 (ctx+p)) s := rfl
  rw [Collect.finish,CollectSequence.bind (value 24),CollectSequence.bind (value 32),SolanaM.require] at no ⊢
  by_cases yes : (s.readU64 (ctx+32) == CollectMask.mask (s.readU64 (ctx+24))) = true
  · unfold CollectMask.mask at yes
    rw [ite_eq_left yes] at no
    exact False.elim (no rfl)
  · unfold CollectMask.mask at yes
    rw [ite_eq_right yes]
    rfl

include h init same in
theorem unused (ok : ReleaseCollectRow.host e domain p st keys x = some out)
    (no : Cross.accountSet xs out.used = false) :
    ∃ y, run ctx pp row lp s = .err 6028 y ∧ Post s y ctx pp row lp domain p l xs keys x st out := by
  obtain ⟨y,op⟩ := (applies h init same).mpr ⟨out,ok⟩
  have post := applied h init same op ok
  rw [run,CollectSequence.bind op]
  exact ⟨y,finish y ctx (by rw [ne_eq,post.mask,no];simp),post⟩

theorem entry (b : Slots) (ctx : Ptr) : ReleaseEnd.collect b ctx =
    run ctx (AccountView.dataPtr b.pos) (ctx+160) (AccountView.dataPtr b.ledger) := rfl

end Program.ReleaseCollectCheck

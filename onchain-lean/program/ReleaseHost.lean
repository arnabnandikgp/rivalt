import ReleaseRequest

namespace Program.ReleaseHost
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseRoute ReleaseBranch ReleasePayment
variable {s t u v y post : SvmState} {ctx n left right seq rev i width : Ptr} {b : Slots}
    {mode : Mode} {out : Cross.Stage} {change : Venue.Tick.Change} {ledger : Raw}
    {ix : Bytes} {specs : List SerializedAccSpec}

open ReleaseRequest
variable {w : Book} {res : List Raw × List Bytes}

def finish (w : Book) (n : Ptr) (a : Venue.Release.Payment) : Option (List Raw × List Bytes) := do
  let z := w.plan a.left
  let c ← z.migration
  let out ← ReleaseCollectRow.host w.e w.d.account.key w.p (ReleaseReorder.migrated c w.m) w.keys w.x
  guard (Cross.accountSet w.xs out.used)
  let l ← Venue.Release.credit w.l (credit w.x).atoms.toNat
  let i ← Transfer.next (word w.record 108)
  let j ← Transfer.next (word w.m 101)
  return result w n a.left a.right c out i j l

def execute (w : Book) (n : Ptr) : Option (List Raw × List Bytes) := do
  guard (TickAfter.held w.p)
  let a ← ReleaseBalance.payment w.p w.m n w.x
  finish w n a

theorem payout {a : Venue.Release.Payment}
    (ok : ReleaseBalance.payment w.p w.m n w.x = some a) :
    a.collection = credit w.x := by
  obtain ⟨_,_,_,rfl⟩ := ReleasePayment.rule.mp ok
  rfl

theorem exactResult (w : Book) (n : Ptr) (res : List Raw × List Bytes) :
    execute w n = some res ↔ decision w n res := by
  have gate (b : Bool) (v : Unit) : (guard (b = true) : Option Unit) = some v ↔ b = true ∧ () = v := by
    cases v;cases b <;> decide
  simp only [execute,finish,Option.bind_eq_bind,Option.bind_eq_some_iff,Option.pure_def,Option.some.injEq,
    gate]
  constructor
  · rintro ⟨_,⟨held,_⟩,a,pay,c,mig,out,post,_,⟨check,_⟩,l,ok,i,inc,j,rev,rfl⟩
    have eq := payout pay
    cases a
    simp only at eq
    subst_vars
    exact ⟨_,_,c,out,i,j,l,⟨held,pay,mig,⟨post,check⟩,ok,inc,rev⟩,rfl⟩
  · rintro ⟨left,right,c,out,i,j,l,⟨held,pay,mig,⟨post,check⟩,ok,inc,rev⟩,rfl⟩
    exact ⟨(),⟨held,trivial⟩,_,pay,c,mig,out,post,(),⟨check,trivial⟩,l,ok,i,inc,j,rev,rfl⟩

end Program.ReleaseHost

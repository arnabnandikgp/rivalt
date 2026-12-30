import CollectPost
import GovernRole
import CreateInvoke

namespace Program.CollectPayment
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Portfolio WideMemory OwnerEvents CollectCeiling CollectCharge CollectDebit CollectCost CollectLedger CollectPost

/-! Keep the actual shard lookup and event as the two endpoints
of the credit. A rejected ledger or pool never reaches the event. -/
def payment (ctx r l p : Ptr) (emit : Ptr → SolanaM Unit) : SolanaM Unit := do
  let atoms ← cost ctx r
  move l atoms
  post p r
  emit atoms

def after (r l p : Ptr) (emit : Ptr → SolanaM Unit) (atoms : Ptr) : SolanaM Unit := do
  let active ← loadU64 l 44
  let fees ← loadU64 l 52
  let settlement ← loadU64 l 60
  SolanaM.require (atoms <= active && active <= 1000000000000000 &&
    fees <= 1000000000000000-active && settlement <= 1000000000000000-active-fees) 6013
  storeU64 l 44 (active-atoms)
  storeU64 l 60 (settlement+atoms)
  Wide.add (p+48) (p+48) (r+48)
  Wide.add (p+64) (p+64) (r+64)
  SolanaM.require (!(← Wide.less (p+48) (r+48)) && !(← Wide.less (p+64) (r+64))) 6010
  Owner.bump p 80
  emit atoms

theorem afterEq (r l p : Ptr) (emit : Ptr → SolanaM Unit) (atoms : Ptr) :
    (move l atoms >>= fun _ => post p r >>= fun _ => emit atoms) = after r l p emit atoms := by
  simp only [after,move,post,CollectPool.add,CollectPool.check,GovernRole.assoc]

theorem branch (b : Bool) (x y : SolanaM Unit) (f : Unit → SolanaM Unit) :
    ((if b then x else y) >>= f) = (if b then (x >>= f) else (y >>= f)) := by
  cases b <;> rfl

def inlinePay (ctx r : Ptr) (rest : Ptr → SolanaM Unit) : SolanaM Unit := do
  Wide.add (ctx+128) (ctx+128) (r+48)
  let charged ← Collect.ceiling (ctx+128) 1000000000000
  let atoms := charged - (← loadU64 ctx 144)
  storeU64 ctx 144 charged
  if ← Wide.less (ctx+128) (ctx+80) then
    Wide.set (r+64) 0 0
  else
    Wide.product (r+64) charged 1000000000000
    Wide.sub (r+64) (r+64) (ctx+80)
  rest atoms

theorem prefixEq (ctx r : Ptr) (rest : Ptr → SolanaM Unit) :
    (cost ctx r >>= rest) = inlinePay ctx r rest := by
  simp only [inlinePay,cost,advance,CollectDust.write,GovernRole.assoc,CreateInvoke.pureBind,branch]

theorem expanded (ctx r l p : Ptr) (emit : Ptr → SolanaM Unit) :
    payment ctx r l p emit = inlinePay ctx r (after r l p emit) := by
  simp only [payment,afterEq,prefixEq]

theorem split (ctx slot r l : Ptr) :
    Collect.credit ctx slot r l = (Collect.shard ctx slot >>= fun p =>
      payment ctx r l p (Collect.collectionEvent ctx slot p r)) := by
  simp only [expanded]
  unfold Collect.credit inlinePay after
  rfl

theorem forward {s t u v : SvmState} {ctx r l p atoms : Ptr}
    (price : cost ctx r s = .ok atoms t) (ledger : move l atoms t = .ok () u)
    (pool : post p r u = .ok () v) (emit : Ptr → SolanaM Unit) :
    payment ctx r l p emit s = emit atoms v := by
  simp only [payment,Bind.bind,SolanaM.bind,price,ledger,pool]

theorem reject {s t u v : SvmState} {ctx r l p atoms : Ptr}
    (price : cost ctx r s = .ok atoms t) (ledger : move l atoms t = .ok () u)
    (pool : post p r u = .err 6010 v) (emit : Ptr → SolanaM Unit) :
    payment ctx r l p emit s = .err 6010 v := by
  simp only [payment,Bind.bind,SolanaM.bind,price,ledger,pool]

end Program.CollectPayment

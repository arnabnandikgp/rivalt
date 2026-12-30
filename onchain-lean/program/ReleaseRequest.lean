import ReleaseFlowRefusal

namespace Program.ReleaseRequest
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerEvents Portfolio
open ReleaseRoute ReleaseBranch ReleasePayment
variable {s t u v y post : SvmState} {ctx n left right seq rev i width : Ptr} {b : Slots}
    {mode : Mode} {out : Cross.Stage} {change : Venue.Tick.Change} {ledger : Raw}
    {ix : Bytes} {specs : List SerializedAccSpec}

/-! Fix the host account order and its address-service and risk
responses. The financial decision and output are still unknown. -/
structure Book where
  e : Env
  o : Raw
  d : Raw
  m : Raw
  p : Raw
  layout : Raw
  record : Raw
  l : Raw
  xs : List Raw
  keys : RiskWire.Keys
  x : Row

def Book.accounts (w : Book) := w.o :: w.d :: w.m :: w.p :: w.layout :: w.record :: w.l :: w.xs
def Book.id (w : Book) := field w.p 53 4
def Book.amount (w : Book) (n left right : Ptr) :=
  ReleaseBalance.payment w.p w.m n w.x = some ⟨left,right,credit w.x⟩

def Book.plan (w : Book) (left : Ptr) : Plan :=
  let fraction := read w.p.data 149 8
  ⟨w.e,w.d,w.layout,w.record,w.xs,Venue.Tick.contribution w.x.leg (word w.p 45).toNat fraction,
    Venue.Tick.contribution (credit w.x).position left.toNat fraction,TickMemberRead.orders w.p⟩

structure Resolved (w : Book) : Prop where
  authorized : Venue.Release.authorized w.e w.o w.d w.m w.p w.layout w.record w.l = true
  cap : w.xs.length ≤ 64
  market : ∃ k, w.e.derive [Creation.seed "market",w.id] = some (w.keys.market,k)
  state : ∃ k, w.e.derive [Creation.seed "mstate",w.id] = some (w.keys.state,k)
  risk : ∃ k, w.e.derive [Creation.seed "risk_snap",field w.d 10 2,w.id] = some (w.keys.risk,k)
  settlement : ∃ k, w.e.derive [Creation.seed "settle",w.id,Creation.zeros 2] = some (w.keys.settlement,k)
  loaded : RiskWire.load w.e.runtime w.e.clock w.d.account.key w.xs w.keys
    (UInt32.ofNat (decode w.id)) (Venue.Release.leg w.p) = some w.x
  fraction : read w.p.data 149 8 < 10^12
  limit : (word w.p 45).toNat*10^12 + read w.p.data 149 8 ≤ 10^27

def accepts (w : Book) (n left right : Ptr) (c : Venue.Tick.Change) (out : Cross.Stage)
    (seq rev : Ptr) (ledger : Raw) :=
  TickAfter.held w.p = true ∧ w.amount n left right ∧
    ReleaseFlowTail.allowed (w.plan left) w.m w.p w.l w.keys w.x c out seq rev ledger

def result (w : Book) (n left right : Ptr) (c : Venue.Tick.Change) (out : Cross.Stage)
    (seq rev : Ptr) (ledger : Raw) :=
  (w.o :: w.d :: ReleasePayStore.parent w.m right rev :: ReleaseFlowResult.position w.p w.x left ::
    w.layout :: ReleaseRevision.record w.record c.location seq :: ledger :: out.remaining,
    ReleaseFlowResult.events (w.plan left) c out w.o w.m w.p seq rev n left right)

def decision (w : Book) (n : Ptr) (res : List Raw × List Bytes) :=
  ∃ left right c out i j l, accepts w n left right c out i j l ∧ result w n left right c out i j l = res

end Program.ReleaseRequest

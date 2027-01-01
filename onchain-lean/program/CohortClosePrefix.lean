import CohortCloseGate

namespace Program.CohortClosePrefix
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open CohortCloseRule
open CohortCloseWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows tail post out : List Row} {b : Bundle} {q : Slots}
open CohortCloseView (View)
open CohortCloseMarkers (Images)
open CohortCloseCreateRule (Permit Written issue)
open CohortCloseReceiverKeys (Keyed)
open CohortCloseSpace (Space)
open GovernInput (Frame)
open Governance (field)
variable {rb gb : UInt8}
open CohortClosePrepare (Prepared)
open StartInput (Input)
open BankWire (message)
open CohortCloseWire (init)
open CohortCloseSource (aliases)
open CohortCloseCreateRule (issue)
open CohortCloseTail (Tail)
open AdlPermitLive (Clock stamp)
open CohortCloseDecision (initialState afterRent)
open CohortCloseReceiverKeys (Kind)
variable {slot x : Ptr}
open CohortCloseGate (Service Stage Allowed verify)
open CohortCloseWire (run)
open CohortCloseSource (lookup frozen history capture)
open CohortClose (setup)

theorem rowsOf (lo : 23 ≤ rows.length) :
    ∃ b tail, rows = Bundle.list b tail ∧ CohortCloseRule.parse rows = some (b,tail) := by
  match rows with
  | payer::d::m::i::mint::a::v::l::x::w::pool::j::tok::st::risk::ly::ma::ip::ex::c::r::g::sys::tail =>
    exact ⟨⟨payer,d,m,i,mint,a,v,l,x,w,pool,j,tok,st,risk,ly,ma,ip,ex,c,r,g,sys⟩,tail,rfl,rfl⟩
  | []
  | [_]
  | [_,_]
  | [_,_,_]
  | [_,_,_,_]
  | [_,_,_,_,_]
  | [_,_,_,_,_,_]
  | [_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_,_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_]
  | [_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_,_] => simp at lo

def remaining (q : Slots) (slot : Ptr) : SolanaM Unit := do
  let index ← lookup q.pid q.first q.n (dataPtr q.m) q.ix
  let page ← inputAddr (dataPtr (← Input.skipAccounts q.first index)) 4393
  frozen page q.ix (dataPtr q.ex)
  history q.d q.m q.ip q.r q.g q.ix
  capture (dataPtr q.r) page (dataPtr q.ly) (dataPtr q.risk) slot
  CohortCloseTerms.commit (dataPtr q.r) (dataPtr q.g) (dataPtr q.i) (dataPtr q.pool)
  let prior ← loadU64 (dataPtr q.ip) 57
  let ctx ← stackAlloc 432
  setup ctx q.pid q.first q.n index
  let draft ← stackAlloc 96
  CohortCloseReceiver.take (dataPtr q.ip) (dataPtr q.r) (dataPtr q.risk) (dataPtr q.c) draft
  CohortCloseReceiver.edit ctx (dataPtr q.ip) (dataPtr q.ex) (dataPtr q.ly) draft
  CohortCloseFunds.settle q.m q.i q.mint q.a q.v (dataPtr q.l) q.w q.j q.tok (dataPtr q.risk) (dataPtr q.pool) page (dataPtr q.r)
  CohortCloseEmit.takeover q.r (dataPtr q.pool)
  CohortCloseReceiver.migrate ctx (dataPtr q.ly) (dataPtr q.ex)
  CohortCloseEmit.movement ctx (dataPtr q.ex)
  CohortCloseReceiver.finish (dataPtr q.ma) (dataPtr q.ip) (dataPtr q.ex) prior

theorem route (q : Slots) :
    (do init q;run q : SolanaM Unit) = (verify q >>= remaining q) := by
  simp only [CohortCloseWire.run,verify,CohortClose.resolve,CohortCloseSelected.operation,CohortCloseLive.run,
    GovernRole.assoc]
  rfl

structure Bank (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : Runtime) (slot : Ptr) (rows : List Row) : Prop where
  wire : Input s p len xs rt rows
  runtime : ∀ (b : Bundle) tail, rows = b.list tail → selected (message s p xs len) →
    distinct (b.list []) = true → Service s (slots p len xs) rt (message s p xs len) b slot

variable (bank : Bank s p len xs rt slot rows)
include bank

theorem accepted (op : CohortClose.entry p s = .ok () t) :
    ∃ b tail rb gb u, rows = Bundle.list b tail ∧
      verify (slots p len xs) s = .ok slot u ∧
      Stage s u p len xs rt slot b tail rb gb ∧ remaining (slots p len xs) slot u = .ok () t := by
  obtain ⟨sel,many,a,start,run⟩ := (CohortCloseWire.enter bank.wire.bank).mp op
  have count := bank.wire.count
  obtain ⟨b,tail,rfl,_⟩ := rowsOf (rows:=rows) (by omega)
  have fixed := CohortCloseGate.fixed bank.wire start
  have joined : (verify (slots p len xs) >>= remaining (slots p len xs)) s = .ok () t := by
    rw [← route]
    exact (bind_ok_iff ..).mpr ⟨(),a,start,run⟩
  obtain ⟨x,u,step,rest⟩ := (bind_ok_iff ..).mp joined
  obtain ⟨eq,rb,gb,r⟩ := CohortCloseGate.accepted bank.wire (bank.runtime b tail rfl sel fixed) sel step
  subst x
  exact ⟨b,tail,rb,gb,u,rfl,step,r,rest⟩

theorem possible (eq : rows = b.list tail)
    (allowed : Allowed rt slot (message s p xs len) b tail rb gb) :
    ∃ u, Stage s u p len xs rt slot b tail rb gb ∧
      verify (slots p len xs) s = .ok slot u ∧
      ∀ t, remaining (slots p len xs) slot u = .ok () t → CohortClose.entry p s = .ok () t := by
  subst rows
  have sel := allowed.initial.1
  have fixed := allowed.initial.2.1
  obtain ⟨u,op,stage⟩ := CohortCloseGate.possible bank.wire (bank.runtime b tail rfl sel fixed) allowed
  refine ⟨u,stage,op,?_⟩
  intro t rest
  have joined : (do init (slots p len xs);run (slots p len xs) : SolanaM Unit) s = .ok () t := by
    rw [route]
    exact (bind_ok_iff ..).mpr ⟨slot,u,op,rest⟩
  obtain ⟨⟨⟩,a,start,done⟩ := (bind_ok_iff ..).mp joined
  have count := CohortCloseInput.count bank.wire
  exact (CohortCloseWire.enter bank.wire.bank).mpr ⟨sel,by omega,a,start,done⟩

end Program.CohortClosePrefix

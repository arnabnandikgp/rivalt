import JournalOpenAddress

namespace Program.JournalOpenParents
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {env : Governance.Env} {msg : Bytes} {bump : UInt8} {rows rest out : List Row}
open JournalOpenRule
variable {f : Fixed}
open JournalOpenHeader (Slots slots Images)
variable {q : Slots}
open GovernInput (Frame)
open BankSetupMap (Call)
open JournalOpenSpace (Parent Layout)
open GovernCheck (Spec combine)
open GovernLookup (protocolResult domainResult marketResult)
open JournalOpenAddress
open ActivateInsurance (insResult)

def run (q : Slots) := JournalOpen.parents q.g q.c q.d q.m q.i q.pid

/-- Agreement on reached address queries only. No service answer is
required to be successful. -/
structure Responses (s : SvmState) (q : Slots) (rt : Runtime) (f : Fixed) : Prop where
  configKey : protocolResult s q.c q.pid = rt.env.derive (config f.cfg.raw)
  domainKey : ∀ t, FirmEnroll.protocol q.g q.c q.pid s = .ok () t →
    domainResult t q.d q.pid = rt.env.derive (domain f.dom.raw)
  marketKey : ∀ t u, FirmEnroll.protocol q.g q.c q.pid s = .ok () t →
    ProducerEnroll.domain q.d q.pid t = .ok () u →
    marketResult u q.m q.pid = rt.env.derive (market f.market.raw)
  insuranceKey : ∀ t u v, FirmEnroll.protocol q.g q.c q.pid s = .ok () t →
    ProducerEnroll.domain q.d q.pid t = .ok () u →
    JournalOpen.market q.d q.m q.pid u = .ok () v →
    insResult v q.m q.i q.pid = rt.env.derive (insurance f.market.raw f.insurance.raw)

structure Parents (s : SvmState) (q : Slots) (f : Fixed) : Prop where
  cfg : Parent s q.c f.cfg
  dom : Parent s q.d f.dom
  market : Parent s q.m f.market
  insurance : Parent s q.i f.insurance

theorem Parents.later {n : Nat} (h : Parents s q f) (fr : Frame s t n) : Parents t q f :=
  ⟨h.cfg.later fr,h.dom.later fr,h.market.later fr,h.insurance.later fr⟩

theorem prepared (h : Images s q rt f) (layout : Layout q f)
    (call : Call s t q.g q.y 204) : Parents t q f :=
  ⟨JournalOpenSpace.parent h.cfg layout.cfg call,JournalOpenSpace.parent h.dom layout.dom call,
   JournalOpenSpace.parent h.market layout.market call,
   JournalOpenSpace.parent h.insurance layout.insurance call⟩

theorem checked (im : Parents s q f) (head : header rt f)
    (payer : Address.Stored s (keyPtr q.g) f.gov.raw.account.key)
    (service : Responses s q rt f) (room : 336 ≤ s.stackSp.toNat) :
    Spec s (run q s) 336 (parents rt f) := by
  have cfg := configSpec (pid:=q.pid) (b:=f.gov) payer im.cfg head.2.2.1.2.1 (by omega)
  rw [service.configKey] at cfg
  unfold run JournalOpen.parents parents
  refine combine (b:=264) cfg ?_
  intro t c fc
  have level := fc.level
  have a := im.later fc
  have dom := domainSpec (pid:=q.pid) a.dom head.2.2.2.1.2.1 (by omega)
  rw [service.domainKey t c] at dom
  refine combine (b:=176) dom ?_
  intro u d fd
  have ld := fd.level
  have b := a.later fd
  have mkt := marketSpec (pid:=q.pid) (b:=f.dom) b.dom.key b.market head.2.2.2.2.1.2.1 (by omega)
  rw [service.marketKey t u c d] at mkt
  refine combine (b:=88) mkt ?_
  intro v m fm
  have lm := fm.level
  have x := b.later fm
  have ins := insuranceSpec (pid:=q.pid) (b:=f.market) x.market.key x.insurance
    head.2.2.2.2.2.1.2.1 (by omega)
  rw [service.insuranceKey t u v c d m] at ins
  exact ins

end Program.JournalOpenParents

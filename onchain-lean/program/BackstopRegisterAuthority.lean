import BackstopRegisterWalk
import JournalOpenAddress
import BudgetChangeAuthority
import BackstopExitAddress

namespace Program.BackstopRegisterAuthority
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
open BackstopRegisterWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open GovernInput (Frame keyAfter)
open JournalOpenSpace (Parent)
open GovernCheck (Spec combine asSpec)
open GovernLookup (protocolResult domainResult marketResult)

def market (q : Slots) : SolanaM Unit := do
  BudgetOpen.address q.m q.pid
  requireKeyEq (dataPtr q.m+10) (keyPtr q.d) 2001
  SolanaM.require ((← loadU8 (dataPtr q.m) 8) == 7) 6007

def budget (q : Slots) : SolanaM Unit := do
  BudgetChange.identity q.m q.b q.pid
  FirmEnrollProtocol.check q.m q.b

def check (q : Slots) :=
  BackstopRegister.authorities q.g q.c q.d q.m q.b q.pid

def run (q : Slots) :=
  BackstopRegister.parents q.g q.o q.c q.d q.m q.b q.src q.pid

structure Responses (s : SvmState) (q : Slots) (rt : Runtime) (f : Fixed) : Prop where
  configKey : protocolResult s q.c q.pid = rt.env.derive (BudgetOpenRule.config f.cfg.raw)
  domainKey : ∀ t, FirmEnroll.protocol q.g q.c q.pid s = .ok () t →
    domainResult t q.d q.pid = rt.env.derive (JournalOpenRule.domain f.dom.raw)
  marketKey : ∀ t u, FirmEnroll.protocol q.g q.c q.pid s = .ok () t →
    ProducerEnroll.domain q.d q.pid t = .ok () u →
    marketResult u q.m q.pid = rt.env.derive (BudgetOpenRule.market f.m.raw)
  budgetKey : ∀ t u v, FirmEnroll.protocol q.g q.c q.pid s = .ok () t →
    ProducerEnroll.domain q.d q.pid t = .ok () u → market q u = .ok () v →
    ActivateLaneKey.result v q.m q.b q.pid true = rt.env.derive (BudgetChangeRule.seeds f.m f.b)
  sourceKey : ∀ t, check q s = .ok () t →
    BackstopExitAddress.lookup t q.src q.o q.pid 0x6e696772616d 0 6 =
      rt.env.derive (BackstopExitRule.seeds BackstopExitRule.root f.o.raw.account.key f.src.raw)

structure Parents (s : SvmState) (q : Slots) (f : Fixed) : Prop where
  g : Address.Stored s (keyPtr q.g) f.g.raw.account.key
  o : Address.Stored s (keyPtr q.o) f.o.raw.account.key
  cfg : Parent s q.c f.cfg
  dom : Parent s q.d f.dom
  m : Parent s q.m f.m
  b : Parent s q.b f.b
  src : Parent s q.src f.src

theorem Parents.later {n : Nat} (h : Parents s q f) (fr : Frame s t n) : Parents t q f :=
  ⟨keyAfter h.g fr,keyAfter h.o fr,h.cfg.later fr,h.dom.later fr,h.m.later fr,
    h.b.later fr,h.src.later fr⟩

theorem marketSpec (im : Parents s q f) (wide : 83 ≤ f.m.raw.data.length)
    (room : 88 ≤ s.stackSp.toNat) :
    Spec s (market q s) 88 (marketResult s q.m q.pid = some f.m.raw.account.key ∧
      BudgetOpenRule.tied f.m f.dom) := by
  have same : BudgetOpen.address q.m q.pid = LaneStartMarket.marketKey q.m q.pid := by
    simp only [LaneStartMarket.marketKey,MakerAddress.verify]
    rfl
  rw [market,same]
  refine combine (b:=0) (LaneStartMarket.derived im.m.key room) ?_
  intro t _ fr
  have later := im.later fr
  apply asSpec
  intro u
  have head : AccountImage.KeyAt t (dataPtr q.m+10) (key f.m.raw 10) :=
    AccountImage.asKey later.m.bytes 10 (by omega)
  have ver : t.mem (dataPtr q.m+8) = byte f.m.raw 8 :=
    AccountImage.asByte later.m.bytes 8 (by omega)
  simp [BudgetOpenRule.tied,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    require_ok_iff,AccountImage.keyEq head later.dom.key.bytes.data,and_assoc]
  grind

theorem budgetSpec (im : Parents s q f) (wide : 76 ≤ f.b.raw.data.length)
    (room : 112 ≤ s.stackSp.toNat) :
    Spec s (budget q s) 112 (ActivateLaneKey.result s q.m q.b q.pid true =
      some f.b.raw.account.key ∧ BudgetOpenRule.tied f.b f.m) := by
  let bq : BudgetChangeHeader.Slots := ⟨q.g,q.c,q.m,q.b,q.pid,q.ix⟩
  rw [budget]
  refine combine (b:=0) (BudgetChangeAuthority.derived (q:=bq) (b:=f.b) im.b.key room) ?_
  intro t _ fr
  exact asSpec (JournalOpenAddress.fields (b:=f.m) (keyAfter im.m.key fr)
    (im.b.later fr) (by omega))

variable (im : Parents s q f) (head : header rt f) (service : Responses s q rt f)
include im head service

theorem authorized (room : 360 ≤ s.stackSp.toNat) :
    Spec s (check q s) 360 (authorities rt f) := by
  have cfg := JournalOpenAddress.configSpec (pid:=q.pid) (b:=f.g) im.g im.cfg head.1.2.2.2.1.2.1 (by omega)
  rw [service.configKey] at cfg
  have parts : check q = (do
      FirmEnroll.protocol q.g q.c q.pid
      ProducerEnroll.domain q.d q.pid
      market q
      budget q : SolanaM Unit) := by
    simp only [check,BackstopRegister.authorities,market,budget,GovernRole.assoc]
    rfl
  rw [parts]
  refine combine (b:=288) cfg ?_
  intro t c fc
  have level := fc.level
  have a := im.later fc
  have dom := JournalOpenAddress.domainSpec (pid:=q.pid) a.dom head.1.2.2.2.2.1.2.1 (by omega)
  rw [service.domainKey t c] at dom
  refine combine (b:=200) dom ?_
  intro u d fd
  have ld := fd.level
  have b := a.later fd
  have mkt := marketSpec b head.1.2.2.2.2.2.2.1 (by omega)
  rw [service.marketKey t u c d] at mkt
  refine combine (b:=112) mkt ?_
  intro v m fm
  have lm := fm.level
  have cap := budgetSpec (b.later fm) head.2.1.1.2.1 (by omega)
  rw [service.budgetKey t u v c d m] at cap
  exact cap

theorem checked (room : 472 ≤ s.stackSp.toNat) :
    Spec s (run q s) 472 (parents rt f) := by
  have parts : run q = (do
      check q
      BackstopExit.address q.src q.o q.pid 0x6e696772616d 0 6
      BackstopRegisterWalk.fields q : SolanaM Unit) := rfl
  rw [parts]
  refine combine (b:=112) (authorized im head service (by omega)) ?_
  intro t ok first
  have a := im.later first
  have level := first.level
  rw [←service.sourceKey t ok]
  refine combine (b:=0) (BackstopExitAddress.derived a.src.key (by omega)) ?_
  intro u _ second
  have x := a.later second
  exact asSpec (BackstopRegisterWalk.checked (f:=f) x.o x.dom.key x.src.bytes head.2.1.2.2.2.1)

end Program.BackstopRegisterAuthority

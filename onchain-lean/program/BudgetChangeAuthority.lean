import BudgetChangeHeader

namespace Program.BudgetChangeAuthority
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr)
variable {s t u v w : SvmState} {p len pid ix count : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg data : Bytes} {g c m b : Row} {rows rest out : List Row}
open BudgetChangeRule

open BudgetChangeHeader (Slots Images)
open BudgetOpenRead (Parent)
open GovernInput (keyAfter)
open GovernCheck (Spec combine asSpec)
open GovernLookup (protocolResult marketResult)
variable {q : Slots}

def run (q : Slots) := BudgetChange.parents q.g q.c q.m q.b q.pid

structure Responses (s : SvmState) (q : Slots) (rt : Runtime) (c m b : Row) : Prop where
  cfg : protocolResult s q.c q.pid = rt.env.derive (BudgetOpenRule.config c.raw)
  market : ∀ t, FirmEnroll.protocol q.g q.c q.pid s = .ok () t →
    marketResult t q.m q.pid = rt.env.derive (BudgetOpenRule.market m.raw)
  budget : ∀ u, BudgetOpen.parents q.g q.c q.m q.pid s = .ok () u →
    ActivateLaneKey.result u q.m q.b q.pid true = rt.env.derive (seeds m b)

theorem derived (im : Address.Stored s (keyPtr q.b) b.raw.account.key)
    (room : 112 ≤ s.stackSp.toNat) :
    Spec s (BudgetChange.identity q.m q.b q.pid s) 112
      (ActivateLaneKey.result s q.m q.b q.pid true = some b.raw.account.key) := by
  have top := ActivateLaneKey.level room
  have buf := ActivateLaneKey.written room q.m q.b true
  have trace : traceOf (ActivateLaneKey.args s q.m q.b true) = traceOf s := rfl
  exact MakerAddress.derived (n:=4) (pid:=q.pid) (off:=80) im buf
    (by change (ActivateLaneKey.buf s).toNat+80+32 ≤ _;omega) top trace

theorem parents (im : Images s q rt g c m b) (head : header rt g c m b)
    (room : 272 ≤ s.stackSp.toNat) (answers : Responses s q rt c m b) :
    Spec s (BudgetOpen.parents q.g q.c q.m q.pid s) 160
      ((rt.env.derive (BudgetOpenRule.config c.raw) = some c.raw.account.key ∧ BudgetOpenRule.tied c g) ∧
       (rt.env.derive (BudgetOpenRule.market m.raw) = some m.raw.account.key ∧ byte m.raw 8 = 7)) := by
  have cfg : Parent s q.c c := ⟨im.cfg.info.address,im.cfg.bytes,im.cfg.above⟩
  have mkt : Parent s q.m m := ⟨im.market.info.address,im.market.bytes,im.market.above⟩
  have h := BudgetOpenStart.configSpec (pid:=q.pid) (b:=g) im.gov cfg head.2.1.2.1 (by omega)
  rw [answers.cfg] at h
  change Spec s ((FirmEnroll.protocol q.g q.c q.pid >>= fun _ =>
    BudgetOpenStart.marketCheck q.m q.pid) s) 160 _
  refine combine (b:=88) h ?_
  intro t ok fr
  have check := BudgetOpenStart.marketSpec (pid:=q.pid) (mkt.later fr)
    head.2.2.1.2.1 (by have := fr.level;omega)
  rw [answers.market _ ok] at check
  exact check

theorem checked (im : Images s q rt g c m b) (head : header rt g c m b)
    (room : 272 ≤ s.stackSp.toNat) (answers : Responses s q rt c m b) :
    Spec s (run q s) 272 (authorized rt g c m b) := by
  have parts : run q = (do
      BudgetOpen.parents q.g q.c q.m q.pid
      BudgetChange.identity q.m q.b q.pid
      FirmEnrollProtocol.check q.m q.b : SolanaM Unit) := rfl
  rw [parts]
  refine combine (b:=112) (parents im head room answers) ?_
  intro t yes fr
  have recd : Parent s q.b b := ⟨im.budget.info.address,im.budget.bytes,im.budget.above⟩
  have budget := derived (b:=b) (q:=q) (recd.later fr).key (by have := fr.level;omega)
  rw [answers.budget t yes] at budget
  refine combine (b:=0) budget ?_
  intro u _ next
  have addr := keyAfter (keyAfter im.market.info.address fr) next
  exact asSpec (BudgetOpenStart.fields (b:=m) addr ((recd.later fr).later next)
    (by have := head.2.2.2.1.2.1;omega))

end Program.BudgetChangeAuthority

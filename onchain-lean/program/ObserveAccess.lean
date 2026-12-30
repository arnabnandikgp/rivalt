import ObserveMarket
import CreateMargin

namespace Program.ObserveAccess
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage GovernInput GovernCheck

/-! Both setup instructions require the same governor, domain and
market. Both refresh paths read the same risk identity and profile. -/

def authorize (g p d m st pid code : Ptr) : SolanaM Unit := do
  Govern.authority g p d pid
  Observe.market d m st pid code

structure Admin (s : SvmState) (g p d m st pid : Ptr) (e : Env) (o c dom terms info : Raw) : Prop where
  root : GovernRoot.Linked s g p d pid e o c dom
  market : ∀ t, Govern.authority g p d pid s = .ok () t →
    ObserveMarket.View t d m st pid e dom terms info

def Authorized (e : Env) (o c dom terms info : Raw) :=
  GovernContract.Root e o c dom ∧ Governance.market e dom terms ∧ Governance.state e terms info

theorem authorized {s : SvmState} {g p d m st pid : Ptr} {e : Env} {o c dom terms info : Raw}
    (h : Admin s g p d m st pid e o c dom terms info) (code : Ptr) :
    Spec s (authorize g p d m st pid code s) 336 (Authorized e o c dom terms info) :=
  combine (GovernRoot.authority h.root) (fun t ok _ => ObserveMarket.checked (h.market t ok) code)

structure Risk (s : SvmState) (d m a pid : Ptr) (e : Env) (dom terms snap : Raw) : Prop where
  account : Image s a snap
  market : Image s m terms
  domain : Address.Stored s (AccountView.keyPtr d) dom.account.key
  id : Address.Stored s pid e.runtime.clearing
  len : snap.data.length = 243
  ms : terms.data.length = 83
  room : 112 ≤ s.stackSp.toNat
  address : Derives e snap (GovernRisk.seeds dom terms) (GovernLookup.riskResult s d m a pid)

theorem snapshot {s : SvmState} {d m a pid : Ptr} {e : Env} {dom terms snap : Raw}
    (h : Risk s d m a pid e dom terms snap) :
    Spec s (Govern.risk d m a pid s) 112 (Governance.risk e dom terms snap ∧ snap.account.writable = true) := by
  have guard := GovernRisk.inspected (e := e) (d := dom) h.account h.market h.id h.domain h.len h.ms
  have addr := GovernLookup.risk (domainRaw := dom) (marketRaw := terms) h.account h.room h.address
  rw [GovernRisk.parts]
  apply GovernCheck.change (before guard addr)
  simp only [Header,Governance.risk,Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq,
    GovernContract.record_iff,GovernContract.Record,and_assoc]
  constructor
  · rintro ⟨pr,ex,sz,tag,ver,w,x,y,j,b,adr⟩
    exact ⟨pr,ex,sz,tag,ver,adr,x,y,j,b,w⟩
  · rintro ⟨pr,ex,sz,tag,ver,adr,x,y,j,b,w⟩
    exact ⟨pr,ex,sz,tag,ver,w,x,y,j,b,adr⟩

structure Reader (s : SvmState) (d m st a pid : Ptr) (e : Env) (dom terms info snap : Raw) : Prop where
  domain : CreateMargin.View s d pid e dom
  market : ∀ t, Create.domainRecord d pid s = .ok () t →
    ObserveMarket.View t d m st pid e dom terms info
  risk : ∀ t u, Create.domainRecord d pid s = .ok () t → Observe.market d m st pid 6004 t = .ok () u →
    Risk u d m a pid e dom terms snap

def Readable (e : Env) (dom terms info snap : Raw) (profile : UInt8) :=
  Governance.domain e dom ∧ (Governance.market e dom terms ∧ Governance.state e terms info) ∧
  (Governance.risk e dom terms snap ∧ snap.account.writable = true) ∧ byte snap 10 = profile

theorem readable {s : SvmState} {d m st a pid : Ptr} {e : Env} {dom terms info snap : Raw}
    (h : Reader s d m st a pid e dom terms info snap) (profile : UInt8) :
    Spec s (Observe.inputs d m st a pid profile s) 376 (Readable e dom terms info snap profile) := by
  unfold Observe.inputs Readable
  apply combine (b := 288) (CreateMargin.checked h.domain)
  intro t ok ft
  apply combine (b := 112) (ObserveMarket.checked (h.market t ok) 6004)
  intro u valid fu
  have r := h.risk t u ok valid
  apply combine (b := 0) (snapshot r)
  intro v checked frame
  apply asSpec
  intro w
  have p : v.readU8 (AccountView.dataPtr a+10) = byte snap 10 :=
    AccountImage.asByte (after r.account frame).bytes 10 (by rw [r.len];decide)
  change v.mem _ = _ at p
  simp [bind_ok_iff,require_ok_iff,loadU8,rawLoadU8,p,eq_comm (a := v)]

end Program.ObserveAccess

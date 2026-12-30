import CollectWindow

namespace Program.CollectSelected
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open Owner Collect GovernInput Governance

/-! Split after selecting the second account. The returned pointers are
those of the real lookup, including the market address computed earlier. -/
structure Found where
  pid : Ptr
  domain : Ptr
  market : Ptr
  state : Ptr
  risk : Ptr

def locate (ctx slot : Ptr) : SolanaM Found := do
  let pid ← loadU64 ctx 0
  let d ← loadU64 ctx 8
  let buf ← stackAlloc 112
  storeU64 buf 48 0x74656b72616d
  seed buf 0 (buf+48) 6
  seed buf 16 slot 4
  check ((← tryFindProgramAddress buf 2 pid (buf+64) (buf+96)) == 0)
  storeU64 buf 48 0x65746174736d
  let state ← lookup ctx buf 2
  Govern.record state pid 51 0xc2a4605fd77b7d00
  let s := AccountView.dataPtr state
  requireKeyEq (s+10) (buf+64) 6027
  storeU64 buf 48 0x616e735f6b736972
  storeU8 buf 56 112
  seed buf 0 (buf+48) 9
  seed buf 16 (AccountView.dataPtr d+10) 2
  seed buf 32 slot 4
  let risk ← lookup ctx buf 3
  return ⟨pid,AccountView.keyPtr d,buf+64,s,risk⟩

def inspect (ctx slot : Ptr) (f : Found) : SolanaM Ptr := do
  Govern.record f.risk f.pid 243 0x0daa795200b17e82
  let a := AccountView.dataPtr f.risk
  requireKeyEq (a+11) f.domain 6027
  requireKeyEq (a+43) f.market 6027
  SolanaM.require ((← loadU32 a 75) == (← loadU32 slot 0)) 6027
  CollectWindow.check ctx f.state a
  return a

theorem split (ctx slot : Ptr) :
    CollectWalk.resolve ctx slot = (locate ctx slot >>= inspect ctx slot) := by
  simp only [CollectWalk.resolve,locate,inspect,CollectWindow.check,GovernRole.assoc,CreateInvoke.pureBind]

def Accepted (e : Env) (domain market : Key) (st risk : Raw) (mid : UInt32) :=
  RiskWire.schema e.runtime risk 243 [130,126,177,0,82,121,170,13] = true ∧
  key risk 11 = domain ∧ key risk 43 = market ∧ Wire.read risk.data 75 4 = mid.toNat ∧
  CollectWindow.Current e.clock st risk

structure Input (s : SvmState) (ctx slot : Ptr) (f : Found) (e : Env) (domain market : Key)
    (st risk : Raw) (mid : UInt32) : Prop where
  id : Address.Stored s f.pid e.runtime.clearing
  dom : Address.Stored s f.domain domain
  marketKey : Address.Stored s f.market market
  state : BytesAt s f.state st.data
  length : st.data.length = 51
  image : Image s f.risk risk
  size : risk.data.length = 243
  clock : ObserveTime.Values s (ctx+40) e.clock
  index : s.readU32 slot = mid

theorem header (e : Env) (risk : Raw) :
    Header e risk 243 0x0daa795200b17e82 ↔
    RiskWire.schema e.runtime risk 243 [130,126,177,0,82,121,170,13] = true := by
  simp only [Header,RiskWire.schema,Bool.and_eq_true,beq_iff_eq,
    show (!risk.executable) = true ↔ risk.executable = false by cases risk.executable <;> decide,
    show (243:Ptr).toNat = 243 by rfl,show encode 8 (0x0daa795200b17e82:Ptr).toNat =
      [130,126,177,0,82,121,170,13] by decide,and_assoc]

theorem checked {s : SvmState} {ctx slot : Ptr} {f : Found} {e : Env} {d k : Key}
    {st risk : Raw} {mid : UInt32} (h : Input s ctx slot f e d k st risk mid) (a : Ptr) (t : SvmState) :
    inspect ctx slot f s = .ok a t ↔
      Accepted e d k st risk mid ∧ a = AccountView.dataPtr f.risk ∧ t = s := by
  have recd := fun u => GovernInput.record (e := e) (t := u) h.image h.id 243 0x0daa795200b17e82
    h.size (by rw [h.size];decide)
  have dom : readPubkey s (AccountView.dataPtr f.risk+11) = readPubkey s f.domain ↔
      key risk 11 = d := GovernInput.linked h.image h.dom 11 (by rw [h.size];decide)
  have market : readPubkey s (AccountView.dataPtr f.risk+43) = readPubkey s f.market ↔
      key risk 43 = k := GovernInput.linked h.image h.marketKey 43 (by rw [h.size];decide)
  have n : (s.readU32 (AccountView.dataPtr f.risk+75)).toNat = Wire.read risk.data 75 4 :=
    read32 h.image.bytes 75 (by rw [h.size];decide)
  have eq : s.readU32 (AccountView.dataPtr f.risk+75) = mid ↔
      Wire.read risk.data 75 4 = mid.toNat := by rw [← UInt32.toNat_inj,n]
  have current := CollectWindow.current h.state h.length h.image.bytes h.size h.clock
  simp [inspect,bind_ok_iff,OwnerContext.one,recd,header,requireKeyEq_ok_iff,dom,market,h.index,
    eq,require_ok_iff,Accepted,and_assoc,eq_comm (a := a)]
  intro _ _ _ _
  change (CollectWindow.check ctx f.state (AccountView.dataPtr f.risk) >>= fun _ =>
    pure (AccountView.dataPtr f.risk) : SolanaM Ptr) s = .ok a t ↔ _
  simp [bind_ok_iff,current,Pure.pure,SolanaM.pure]
  grind

end Program.CollectSelected

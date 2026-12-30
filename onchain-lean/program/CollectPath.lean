import CollectVisit

namespace Program.CollectPath
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage
open CollectSearch CollectLookup CollectMask OwnerEvents GovernInput
open CollectTable
open CollectView
open CollectVisit CollectSelected Governance

/-! Keep the exact seed writes and the two lookups in execution order. -/
def start (slot pid : Ptr) : SolanaM Ptr := do
  let buf ← stackAlloc 112
  storeU64 buf 48 0x74656b72616d
  Owner.seed buf 0 (buf+48) 6
  Owner.seed buf 16 slot 4
  Owner.check ((← tryFindProgramAddress buf 2 pid (buf+64) (buf+96)) == 0)
  storeU64 buf 48 0x65746174736d
  return buf

def state (acc pid buf : Ptr) : SolanaM Unit := do
  Govern.record acc pid 51 0xc2a4605fd77b7d00
  requireKeyEq (AccountView.dataPtr acc+10) (buf+64) 6027

def setup (slot d buf : Ptr) : SolanaM Unit := do
  storeU64 buf 48 0x616e735f6b736972
  storeU8 buf 56 112
  Owner.seed buf 0 (buf+48) 9
  Owner.seed buf 16 (AccountView.dataPtr d+10) 2
  Owner.seed buf 32 slot 4

def result (pid d buf st a : Ptr) : Found :=
  ⟨pid,AccountView.keyPtr d,buf+64,AccountView.dataPtr st,a⟩

def finish (ctx slot pid d buf st : Ptr) : SolanaM Found := do
  state st pid buf
  setup slot d buf
  let risk ← Collect.lookup ctx buf 3
  return result pid d buf st risk

def launch (slot pid : Ptr) (rest : Ptr → SolanaM Found) : SolanaM Found := do
  let buf ← stackAlloc 112
  storeU64 buf 48 0x74656b72616d
  Owner.seed buf 0 (buf+48) 6
  Owner.seed buf 16 slot 4
  Owner.check ((← tryFindProgramAddress buf 2 pid (buf+64) (buf+96)) == 0)
  storeU64 buf 48 0x65746174736d
  rest buf

def expanded (ctx slot pid d buf st : Ptr) : SolanaM Found := do
  Govern.record st pid 51 0xc2a4605fd77b7d00
  requireKeyEq (AccountView.dataPtr st+10) (buf+64) 6027
  storeU64 buf 48 0x616e735f6b736972
  storeU8 buf 56 112
  Owner.seed buf 0 (buf+48) 9
  Owner.seed buf 16 (AccountView.dataPtr d+10) 2
  Owner.seed buf 32 slot 4
  let risk ← Collect.lookup ctx buf 3
  return result pid d buf st risk

theorem launched (slot pid : Ptr) (rest : Ptr → SolanaM Found) :
    launch slot pid rest = (start slot pid >>= rest) := by
  simp only [launch,start,GovernRole.assoc,CreateInvoke.pureBind]

theorem ending (ctx slot pid d buf st : Ptr) :
    expanded ctx slot pid d buf st = finish ctx slot pid d buf st := by
  simp only [expanded,finish,state,setup,GovernRole.assoc]

def run (ctx slot pid d : Ptr) : SolanaM Found := do
  let buf ← start slot pid
  let st ← Collect.lookup ctx buf 2
  finish ctx slot pid d buf st

def initial (ctx : Ptr) (body : Ptr → Ptr → SolanaM Found) : SolanaM Found := do
  let pid ← loadU64 ctx 0
  let d ← loadU64 ctx 8
  body pid d

theorem first (ctx : Ptr) (s : SvmState) (body : Ptr → Ptr → SolanaM Found) :
    initial ctx body s = body (s.readU64 ctx) (s.readU64 (ctx+8)) s := by
  simp only [initial,Bind.bind,SolanaM.bind,loadU64,rawLoadU64,UInt64.add_zero]

def primary (ctx slot pid d : Ptr) :=
  launch slot pid (fun buf => Collect.lookup ctx buf 2 >>= expanded ctx slot pid d buf)

theorem primaryEq (ctx slot pid d : Ptr) : primary ctx slot pid d = run ctx slot pid d := by
  have eq (b : Ptr) : expanded ctx slot pid d b = finish ctx slot pid d b :=
    funext (ending ctx slot pid d b)
  simp only [primary,launched,run,eq]

theorem entry (ctx slot : Ptr) : locate ctx slot = initial ctx (primary ctx slot) := by
  unfold locate initial primary launch expanded result
  rfl

theorem split (ctx slot : Ptr) (s : SvmState) :
    locate ctx slot s = run ctx slot (s.readU64 ctx) (s.readU64 (ctx+8)) s := by
  rw [entry,first,primaryEq]

theorem header (e : Env) (st : Raw) :
    Header e st 51 0xc2a4605fd77b7d00 ↔
    RiskWire.schema e.runtime st 51 [0,125,123,215,95,96,164,194] = true := by
  simp only [Header,RiskWire.schema,Bool.and_eq_true,beq_iff_eq,
    show (!st.executable) = true ↔ st.executable = false by cases st.executable <;> decide,
    show (51:Ptr).toNat = 51 by rfl,show encode 8 (0xc2a4605fd77b7d00:Ptr).toNat =
      [0,125,123,215,95,96,164,194] by decide,and_assoc]

def Valid (e : Env) (st : Raw) (market : Key) : Prop :=
  RiskWire.schema e.runtime st 51 [0,125,123,215,95,96,164,194] = true ∧
  key st 10 = market

theorem checked {s : SvmState} {acc pid buf : Ptr} {e : Env} {st : Raw} {market : Key}
    (im : Image s acc st) (id : Address.Stored s pid e.runtime.clearing)
    (mk : Address.Stored s (buf+64) market) (sz : st.data.length = 51) (t : SvmState) :
    state acc pid buf s = .ok () t ↔ Valid e st market ∧ t = s := by
  have recd := fun u => GovernInput.record (e := e) (t := u) im id 51 0xc2a4605fd77b7d00
    sz (by omega)
  have link : readPubkey s (AccountView.dataPtr acc+10) = readPubkey s (buf+64) ↔
      key st 10 = market := GovernInput.linked im mk 10 (by omega)
  simp [state,Valid,bind_ok_iff,recd,header,requireKeyEq_ok_iff,link,and_assoc]

end Program.CollectPath

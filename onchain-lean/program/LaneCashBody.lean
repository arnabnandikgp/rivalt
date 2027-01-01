import LaneCashSample

namespace Program.LaneCashBody
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts terms)
open Governance (Env)
open CollectSequence (bind refused)
open CollectPoolLocator (Layout)
open LaneCashDirection (through)
open AccountView (dataPtr keyPtr)
open LaneCashSample (Message amountWord priorWord sample)
open LaneCashChain (Services)
variable {s z : SvmState} {ctx r layout b ix amount extra : Ptr} {a : Accounts} {rows : List Raw}
    {e : Env} {msg : Bytes} {D : Layout} {ma pos lane : Ptr} {older : List Key} {env : FirmRule.Env}

def run (ctx ma pos lane b r layout ix extra : Ptr) : SolanaM Unit := do
  LaneCashRisk.previous ctx (dataPtr pos) r layout
  sample (dataPtr pos) ix fun prior amount into => do
    through ctx (dataPtr ma) (dataPtr pos) (dataPtr lane) b r amount layout extra into
    LaneCashFinalState.run ctx ma pos lane b r prior amount into

def decoded (ctx ma pos lane b r layout : Ptr) (a : Accounts) (msg : Bytes) : SolanaM Unit := do
  LaneCashChain.run ctx (dataPtr ma) (dataPtr pos) (dataPtr lane) b r
    (amountWord msg) layout (terms msg).into
  LaneCashFinalState.run ctx ma pos lane b r (priorWord a) (amountWord msg) (terms msg).into

theorem actual (h : LaneCashChain.Input D z ctx (dataPtr ma) (dataPtr pos) r layout
      (keyPtr pos) a rows env) (im : Message z ix msg)
    (svc : Services D z ctx (dataPtr ma) (dataPtr pos) (dataPtr lane) b r
      (amountWord msg) layout a rows e (terms msg)) :
    run ctx ma pos lane b r layout ix 0 z = decoded ctx ma pos lane b r layout a msg z := by
  obtain ⟨pre,high⟩ := LaneCashChain.initial h
  rw [run,decoded,LaneCashChain.run,GovernRole.assoc]
  rcases LaneCashPriorState.decision pre h.bank h.window high svc.previous with
    ⟨older,s,op,prev⟩|⟨_,code,s,fail,_⟩
  · rw [bind op,bind op,LaneCashSample.loads h im prev]
  · rw [refused fail,refused fail]

def start (domain ma pos rec ix pid count : Ptr) : SolanaM (Ptr × Ptr) := do
  let extra ← LaneCashGuard.witnesses rec count
  SolanaM.require ((← loadU64 (dataPtr ma) 101) == (← loadU64 ix 17) &&
    (← loadU64 (dataPtr rec) 108) == (← loadU64 ix 25)) 6023
  let ctx ← stackAlloc 472
  storeU64 ctx 0 pid
  storeU64 ctx 8 domain
  storeU64 ctx 16 (keyPtr pos)
  Collect.start ctx (← AccountView.nextCursor rec) (count-9)
  return (ctx,extra)

theorem parts (domain ma lane pos budget layout rec ix pid count : Ptr) :
    LaneCash.run domain ma lane pos budget layout rec ix pid count =
    (start domain ma pos rec ix pid count >>= fun x =>
      run x.1 ma pos lane (dataPtr budget) (dataPtr rec) (dataPtr layout) ix x.2) := by
  simp only [LaneCash.run,start,run,sample,through,LaneCashDirection.takeStep,
    LaneCashIncoming.run,LaneCashFinalState.run,LaneCashRevisions.run,LaneCashFinalLogs.run,
    LaneCashLastFrame.adjustment,LaneCashLast.finish,LaneCashMovement.run,
    LaneCashDebit.branch,GovernRole.assoc,CreateInvoke.pureBind]

end Program.LaneCashBody

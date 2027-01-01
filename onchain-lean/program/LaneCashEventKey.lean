import LaneCashPay

namespace Program.LaneCashEventKey
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance (asBytes field)
open EventBuffer FundBuffer
open LaneEndEventWord (putWord putByte)
open LaneCashWire (Accounts)
open LaneCashPlan (Plan)
variable {s t u : SvmState} {ctx p r m b key prior rev : Ptr}
    {ma pos record : Raw} {xs ys : Bytes} {cap n : Nat} {a : Accounts} {plan : Plan}

structure KeySource (s : SvmState) (ctx : Ptr) (k : Key) : Prop where
  owner : Source s (s.readU64 (ctx+16)) (asBytes k)
  context : s.stackSp.toNat ≤ (ctx+16).toNat
  fits : (ctx+16).toNat+8 ≤ 2^64

theorem copy {k : Key} (h : KeySource s ctx k) (pre : Prefix cap s t b xs n)
    (space : 16+n+32 ≤ cap := by decide) :
    ∃ u, (do memcpy (b+16+UInt64.ofNat n) (← loadU64 ctx 16) 32) t = .ok () u ∧
      Prefix cap s u b (xs ++ asBytes k) (n+32) := by
  obtain ⟨u,ok,out⟩ := pre.copy h.owner 32 (by simp [asBytes,width]) space
  refine ⟨u,?_,out⟩
  simp only [Bind.bind,SolanaM.bind,loadU64,rawLoadU64,original pre.frame _ h.context h.fits]
  exact ok

theorem level (b ctx i : Ptr) :
    CollectLogLevel.Stable (do memcpy (b+16+i) (← loadU64 ctx 16) 32) :=
  CollectLogLevel.bind (fun s _ _ op => by cases op;rfl) (fun _ => CollectLogLevel.copy _ _ _)

theorem word (b p i j : Ptr) :
    CollectLogLevel.Stable (do storeU64 b i (← loadU64 p j)) := by
  intro s _ t step
  cases step
  rfl

end Program.LaneCashEventKey

import BankDepositSigned

namespace Program.BankWithdrawalStart
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open BankCashShape BankCashView
open CashEntry CashPlan
variable {b : Balances}
open BankCashAdmission CashEffects
open BankCashTerms
open CashRoute
variable {a : Raw} {count : Ptr}

def idle (a : Raw) := word a (154+96*Wire.read a.data 150 4) = 0

def run (x : Slots) (n count : Ptr) : SolanaM Unit := do
  let extra ← CashSigned.remaining x.m x.tok count true
  portfolio x n count
  if extra == 0 then scalar x n true else SolanaM.require false 6028

theorem active (im : OwnerProof.MarginImage t (AccountView.dataPtr x.m) a)
    (busy : ¬ idle a) (count n : Ptr) : run x n count t = .err 6042 t := by
  have no : SolanaM.require ((word a (154+96*Wire.read a.data 150 4)) == 0) 6042 t =
      .err 6042 t := by
    unfold idle at busy
    simp [SolanaM.require,busy];rfl
  by_cases nine : count = 9
  · subst count
    have zero : CashSigned.remaining x.m x.tok 9 true t = .ok 0 t := rfl
    rw [run,SetupDispatch.advance _ zero]
    simp only [portfolio,Bind.bind,SolanaM.bind,loadU32,rawLoadU32,loadU64,rawLoadU64,
      UInt64.mul_comm _ 96,im.session,no]
  · simp only [run,CashSigned.remaining,bne_iff_ne.mpr nine,ite_true,Bind.bind,SolanaM.bind,
      loadU32,rawLoadU32,loadU64,rawLoadU64,UInt64.mul_comm _ 96,im.session,no]

theorem scan (im : OwnerProof.MarginImage t (AccountView.dataPtr x.m) a)
    (free : idle a) (empty : Clear a) (many : count ≠ 9) :
    CashSigned.remaining x.m x.tok count true t = .err 2040 t ∨
    CashSigned.remaining x.m x.tok count true t = .ok 0 t := by
  have eq := im.session.trans free
  simp only [CashSigned.remaining,bne_iff_ne.mpr many,ite_true,Bind.bind,SolanaM.bind,
    loadU32,rawLoadU32,loadU64,rawLoadU64,UInt64.mul_comm _ 96,eq,beq_self_eq_true,
    show SolanaM.require true 6042 t = .ok () t by rfl]
  rcases BankCashScan.scan x.tok (count-9) t with bad|⟨q,good⟩
  · rw [bad];exact .inl rfl
  · have flat := CashFlat.decision im free
    rw [(CashFlat.clear _).mpr empty] at flat
    have pass : CashSigned.witnesses x.m x.tok count t = .ok 0 t := by
      unfold CashSigned.witnesses
      split
      · simp only [Bind.bind,SolanaM.bind,loadU32,rawLoadU32,flat]
        rfl
      · rfl
    simp only [good,pass]
    exact .inr trivial

theorem clear (im : OwnerProof.MarginImage t (AccountView.dataPtr x.m) a)
    (empty : Clear a) (many : count ≠ 9) (n : Ptr) :
    run x n count t = .err 2040 t ∨ run x n count t = .err 6000 t := by
  have free : idle a := by unfold idle;rw [Nat.mul_comm];exact empty.2.1
  rcases scan im free empty many with bad|good
  · exact .inl (by simp only [run,Bind.bind,SolanaM.bind,bad])
  · exact .inr (by simp only [run,Bind.bind,SolanaM.bind,good,CashWitness.clearCount im empty many])

end Program.BankWithdrawalStart

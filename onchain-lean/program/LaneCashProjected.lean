import LaneCashProjectedKeys

namespace Program.LaneCashProjected
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashHost (execute Receipt logs)
open CollectSequence (refused)
open OwnerTriple (logged)
open BankWithdrawalTable (tailRows)
open BankTable (records)
open BankWire (message)
open LaneCashSerial (fixedRows)
open LaneCashBankResult (Matches)
open LaneCashFixedGuard (accounts)
open LaneCashEntry (Profile)
open BankCashAliases (First)
open LaneCashWriteSet (writes)
open OwnerReceipt (visible)
open LaneCashPlan (Plan)
open LaneCashReceipt (Allowed)
open LaneCashProjectedKeys (Consistent)
open BankRetain (Preserved)
variable {s u : SvmState} {rt : LaneCashHost.Runtime} {p len : Ptr} {xs : List SerializedAccSpec}
    {keys : Nat → Key} {code : Ptr} {msg : Bytes} {accountsIn : List Raw} {plan : Plan}
    {out : Venue.Tick.Change} {post : SvmState}

def predicted (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : LaneCashHost.Runtime) (accounts : List Raw) :=
  execute rt (message s p xs len) accounts

def RequestOK (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : LaneCashHost.Runtime) (keys : Nat → Key) :=
  BankAlias.Distinct keys xs.length ∧ 9 ≤ xs.length ∧
  ∃ plan out, Allowed rt (fixedRows s p xs) (tailRows s p xs) (message s p xs len) plan out

def Output (s post : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : LaneCashHost.Runtime) (keys : Nat → Key) (host : Receipt) :=
  RequestOK s p len xs rt keys ∧ host.committed = true ∧
    Preserved s post p xs len writes ∧ records post p xs = host.rows ∧
    traceOf post = traceOf (logged s (logs host))

def Refusal (s post : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : LaneCashHost.Runtime) (keys : Nat → Key) (accounts : List Raw)
    (host : Receipt) (code : Ptr) :=
  ¬ RequestOK s p len xs rt keys ∧ host.committed = false ∧ host.rows = accounts ∧
    visible s (.err code post) = s ∧ logs host = [] ∧
    ((BankAlias.Distinct keys xs.length ∧ traceOf post = traceOf (logged s host.events)) ∨
     (¬ BankAlias.Distinct keys xs.length ∧ LaneCashAlias.Failure s p len xs keys rt code post))

def Result (s : SvmState) (p len : Ptr) (xs : List SerializedAccSpec)
    (rt : LaneCashHost.Runtime) (keys : Nat → Key) (accounts : List Raw) (host : Receipt) :
    SvmStep Unit → Prop
  | .ok _ post => Output s post p len xs rt keys host
  | .err c post => Refusal s post p len xs rt keys accounts host c

variable (h : Profile s p len xs rt keys) (first : First xs keys)
    (rows : LaneEndProjected.Matches s p xs keys accountsIn)
    (bank : ¬ BankAlias.Distinct keys xs.length → Consistent rt.venue accountsIn)

theorem predictedYes (ok : RequestOK s p len xs rt keys) :
    (predicted s p len xs rt (records s p xs)).committed = true := by
  rw [predicted,LaneCashBankResult.host rt ok.2.1]
  exact LaneCashReceipt.decision.mpr ok.2.2

include h first rows bank

theorem complete : Result s p len xs rt keys accountsIn (predicted s p len xs rt accountsIn)
    (LaneCash.entry p s) := by
  by_cases distinct : BankAlias.Distinct keys xs.length
  · have unique := (BankAlias.distinct h.canonical).mpr distinct
    rw [rows.original unique]
    have proof := LaneCashEntry.original h unique
    cases op : LaneCash.entry p s with
    | ok val post =>
      rw [op,Matches] at proof
      obtain ⟨_,lo,_,allowed,commit,frame,readback,events⟩ := proof
      refine ⟨⟨distinct,lo,allowed⟩,commit,frame,readback,?_⟩
      rw [predicted,logs,ite_eq_left commit]
      exact events
    | err c post =>
      rw [op,Matches] at proof
      obtain ⟨no,same,undo,none,events⟩ := proof
      refine ⟨?_,no,same,undo,none,Or.inl ⟨distinct,events⟩⟩
      intro yes
      have hit := predictedYes yes
      rw [predicted,no] at hit
      contradiction
  · obtain ⟨c,u,op,failure,undo⟩ := LaneCashAlias.failed h first distinct
    obtain ⟨no,same,none⟩ := LaneCashProjectedKeys.rejected (msg:=message s p xs len)
      (rt:=rt) (bank distinct) rows distinct
    rw [op] at undo ⊢
    exact ⟨fun yes => distinct yes.1,no,same,undo,none,Or.inr ⟨distinct,failure⟩⟩

theorem accepted : RequestOK s p len xs rt keys ↔
    ∃ post, LaneCash.entry p s = .ok () post ∧
      Output s post p len xs rt keys (predicted s p len xs rt accountsIn) := by
  have proof := complete h first rows bank
  constructor
  · intro yes
    cases op : LaneCash.entry p s with
    | ok val post =>
      cases val
      rw [op,Result] at proof
      exact ⟨_,rfl,proof⟩
    | err c post =>
      rw [op,Result] at proof
      exact (proof.1 yes).elim
  · rintro ⟨_,_,ok⟩
    exact ok.1

theorem refused : ¬ RequestOK s p len xs rt keys ↔
    ∃ c post, LaneCash.entry p s = .err c post ∧
      Refusal s post p len xs rt keys accountsIn (predicted s p len xs rt accountsIn) c := by
  have proof := complete h first rows bank
  constructor
  · intro no
    cases op : LaneCash.entry p s with
    | ok val post =>
      rw [op,Result] at proof
      exact (no proof.1).elim
    | err c post =>
      rw [op,Result] at proof
      exact ⟨_,_,rfl,proof⟩
  · rintro ⟨_,_,_,bad⟩
    exact bad.1

theorem decision : (predicted s p len xs rt accountsIn).committed = true ↔
    ∃ post, LaneCash.entry p s = .ok () post := by
  have proof := complete h first rows bank
  cases op : LaneCash.entry p s with
  | ok val post =>
    cases val
    rw [op,Result] at proof
    exact iff_of_true proof.2.1 ⟨post,rfl⟩
  | err c post =>
    rw [op,Result] at proof
    rw [proof.2.1]
    simp

end Program.LaneCashProjected

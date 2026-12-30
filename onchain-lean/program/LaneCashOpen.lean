import LaneCashCurrent

namespace Program.LaneCashOpen
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts terms current signed directory)
open LaneCashPlan (Plan)
open LaneCashHost (attempt prepare separate)
open OwnerTriple (logged)
open BankWithdrawalTable (tailRows)
open GovernInput (Frame)
open BankTable (records)
open LaneCashAllocate (boot)
open BankWire (message)
open LaneCashSerial (fixedRows args Input)
open LaneCashSerialInput (data shardOK image)
open LaneCashBankResult (Matches)
open LaneCashCurrent (Front necessary)
variable {s t : SvmState} {ctx extra : Ptr} {a : Accounts} {rows : List Raw} {msg : Bytes}
    {plan : Plan} {rt : LaneCashHost.Runtime} {env : FirmRule.Env} {p len : Ptr}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {i used : Nat} {h : Input s p len xs keys}
    {code : Ptr}

def run (p len : Ptr) (xs : List SerializedAccSpec) :=
  LaneCash.run (accPtr p xs 1) (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5)
    (accPtr p xs 6) (accPtr p xs 7) (accPtr p xs 8) (OwnerPair.message p xs)
    (OwnerPair.program p xs len) (UInt64.ofNat xs.length)

def check (p : Ptr) (xs : List SerializedAccSpec) :=
  LaneCashAllocate.current (accPtr p xs 3) (accPtr p xs 8) (OwnerPair.message p xs)

def beginRun (p len : Ptr) (xs : List SerializedAccSpec) :=
  boot (args p xs len) (accPtr p xs 8) (UInt64.ofNat xs.length)

def body (p : Ptr) (xs : List SerializedAccSpec) (ctx extra : Ptr) :=
  LaneCashBody.run ctx (accPtr p xs 3) (accPtr p xs 5) (accPtr p xs 4)
    (data p xs 6) (data p xs 8) (data p xs 7) (OwnerPair.message p xs) extra

theorem parts (p len : Ptr) (xs : List SerializedAccSpec) :
    run p len xs = (do
      let extra ← LaneCashGuard.witnesses (accPtr p xs 8) (UInt64.ofNat xs.length)
      check p xs
      let ctx ← beginRun p len xs
      body p xs ctx extra : SolanaM Unit) := by
  rw [run,LaneCashBody.parts,LaneCashAllocate.start]
  simp only [GovernRole.assoc,CreateInvoke.pureBind]
  rfl

theorem fields (ok : Front env a msg) :
    33 ≤ msg.length ∧ a.margin.data.length = 1698 ∧ a.execution.data.length = 124 ∧
    shardOK a := by
  simp only [Front,LaneCashCurrent.authorized,signed,LaneCashWire.root,directory,FirmWriteRule.record,
    Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq] at ok
  grind only

theorem revisionCheck (h : Input s p len xs keys) (fr : Frame s t used)
    (ok : Front env (fixedRows s p xs) (message s p xs len)) :
    check p xs t = if current (fixedRows s p xs) (terms (message s p xs len)) then
      .ok () t else .err 6023 t := by
  have many := h.enough
  obtain ⟨sz,ms,rs,_⟩ := fields ok
  exact LaneCashCurrent.check (a:=fixedRows s p xs)
    (LaneCashSerialInput.signed h.wire fr sz)
    (image h fr (i:=3) (by omega)) (image h fr (i:=8) (by omega)) ms rs

theorem rejected (lo : 9 ≤ xs.length) (quiet : traceOf t = traceOf s)
    (no : prepare rt (fixedRows s p xs) (tailRows s p xs) (message s p xs len) = none)
    (code : Ptr) : Matches s p len xs rt (records s p xs) (.err code t) := by
  rw [Matches,LaneCashBankResult.host rt lo,attempt,no]
  refine ⟨rfl,(LaneCashSerial.full lo).symm,rfl,rfl,?_⟩
  change traceOf t = traceOf (logged s [])
  rw [OwnerTriple.noneLogged]
  exact quiet

theorem noCapacity (over : 73 < xs.length) :
    prepare rt (fixedRows s p xs) (tailRows s p xs) msg = none := by
  cases op : prepare rt (fixedRows s p xs) (tailRows s p xs) msg with
  | none => rfl
  | some plan =>
    have enough := (necessary op).2.1
    simp only [separate,Bool.and_eq_true,decide_eq_true_eq,BankWithdrawalTable.length] at enough
    omega

theorem stale (no : current a (terms msg) = false) : prepare rt a rows msg = none := by
  cases op : prepare rt a rows msg with
  | none => rfl
  | some plan => exact (Bool.false_ne_true (no.symm.trans (necessary op).2.2)).elim

end Program.LaneCashOpen

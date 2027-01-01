import LaneEndAuthority

namespace Program.LaneEndFront
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open LaneEndWire
variable {s t u : SvmState} {ma lane pos : Raw}

open CashAccounts MakerDynamic GovernInput GovernCheck
variable {o b a m l q p pid len : Ptr} {owner budget reg : Raw}
    {e : FirmRule.Env} {xs : List SerializedAccSpec} {keys : Nat → Key} {id : Key}
open LaneEndAddresses
open MakerExitLookup (regKey regResult marginResult)
open MakerExitHeader (checkReg)
open MakerExitRequest (registrationSeeds marginSeeds)
open FirmWriteRule (laneSeeds)
open LaneEndAuthority (BudgetOK RegOK LaneOK PosOK Rights env)
open BankTable (record descriptor)
variable {i used : Nat}

structure Context (s : SvmState) (p len pid : Ptr) (xs : List SerializedAccSpec)
    (e : FirmRule.Env) : Prop where
  input : BankObserved.Input s p xs len
  many : 6 ≤ xs.length
  fixed : LaneEndUnique.Fixed xs
  program : Address.Stored s pid e.clearing
  room : 552 ≤ s.stackSp.toNat
  budget : (record s p xs 4).data.length = 191 → (record s p xs 1).data.length = 76 →
    budgetResult s (accPtr p xs 1) (accPtr p xs 4) pid =
      e.address (budgetSeeds (record s p xs 1) (record s p xs 4))
  registration : ∀ t, Frame s t 112 → (record s p xs 2).data.length = 215 →
    regResult t (accPtr p xs 2) pid = e.address (registrationSeeds (record s p xs 2))
  margin : ∀ t, Frame s t 200 → (record s p xs 2).data.length = 215 →
    (record s p xs 3).data.length = 1698 →
    marginResult t (accPtr p xs 0) (accPtr p xs 2) (accPtr p xs 3) pid =
      e.address (marginSeeds (record s p xs 0) (record s p xs 2) (record s p xs 3))
  lane : ∀ t, Frame s t 304 → (record s p xs 2).data.length = 215 →
    (record s p xs 4).data.length = 191 →
    FirmLaneLookup.result t (accPtr p xs 2) (accPtr p xs 4) pid =
      e.address (laneSeeds (record s p xs 2) (record s p xs 4))
  position : ∀ t, Frame s t 432 → (record s p xs 4).data.length = 191 →
    (record s p xs 5).data.length = 157 →
    positionResult t (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) pid =
      e.address (isoSeeds (record s p xs 3) (record s p xs 4) (record s p xs 5))

def first (o m l q : Ptr) : SolanaM Unit := do
  requireSigner o
  requireNonDup m 2040
  requireNonDup q 2040
  requireNonDup l 2040
  Owner.check ((← AccountView.dataLen l) == 191)

abbrev prepare (p pid : Ptr) (xs : List SerializedAccSpec) :=
  LaneEndAccess.prepare (accPtr p xs 0) (accPtr p xs 1) (accPtr p xs 2)
    (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) pid

abbrev rights (s : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (e : FirmRule.Env) :=
  Rights e (record s p xs 0) (record s p xs 1) (record s p xs 2)
    (record s p xs 3) (record s p xs 4) (record s p xs 5)

variable (ctx : Context s p len pid xs e)
include ctx

theorem slot (hi : i < 6) : BankSlot.Slot s (accPtr p xs i) (record s p xs i) (descriptor xs i).lamports :=
  (BankSlot.setup ctx.input.wire ctx.input.low (BankTable.member (Nat.lt_of_lt_of_le hi ctx.many))
    (ctx.fixed _ hi)).1

theorem image (hi : i < 6) : MakerHeader.Image s (accPtr p xs i) (record s p xs i) := by
  have im := slot ctx hi
  exact ⟨im.info,Nat.le_trans ctx.input.low im.high,im.data,by
    rw [BankTable.size];exact UInt64.toNat_lt _⟩

theorem writable (fr : Frame s t used) (hi : i < 6) :
    t.readU8 (accPtr p xs i+ABI.accIsWritableOffset) ≠ 0 ↔ (record s p xs i).account.writable = true := by
  have im := slot ctx hi
  rw [SvmState.readU8,fr.keep _ im.flag]
  exact im.writable

theorem beginStep (t : SvmState) :
    first (accPtr p xs 0) (accPtr p xs 3) (accPtr p xs 4) (accPtr p xs 5) s = .ok () t ↔
      ((record s p xs 0).signer = true ∧ (record s p xs 4).data.length = 191) ∧ t = s := by
  have who := slot ctx (i:=0) (by decide)
  have ma := slot ctx (i:=3) (by decide)
  have ln := slot ctx (i:=4) (by decide)
  have ps := slot ctx (i:=5) (by decide)
  have length := OwnerAdmission.readLength ln.info (descriptor xs 4).dataLen BankTable.size
  have eq : (descriptor xs 4).dataLen = 191 ↔ (descriptor xs 4).dataLen.toNat = 191 := by
    rw [← UInt64.toNat_inj];rfl
  simp [first,Owner.check,bind_ok_iff,OwnerContext.one,requireSigner_ok_iff,requireNonDup_ok_iff,
    ma.info.marker,ln.info.marker,ps.info.marker,AccountView.dataLen,
    require_ok_iff,BankTable.size,and_assoc]
  rw [← who.signer,← eq,SvmState.readU8]
  grind

end Program.LaneEndFront

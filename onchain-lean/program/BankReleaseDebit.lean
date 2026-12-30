import BankReleaseCursor

namespace Program.BankReleaseDebit
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankReleaseWire BankReleaseTable BankReleasePrefix BankReleaseBoot BankReleaseSite
open BankReleasePrepare BankReleaseMember BankReleaseClass BankReleaseWitness BankReleaseCarry
open BankReleasePrevious BankReleaseAt BankReleaseSnapshot BankReleaseNewVisit BankReleaseArrive
open BankReleaseFunded TickMemberRead
open scoped Classical
variable {ctx left right : Ptr} {e : Governance.Env} {addr : RiskWire.Keys} {v : Portfolio.Row}
    {a : Accounts} {z fin : SvmState} {depth : Nat} {tail : List Raw} {visits : List Key}

open BankReleaseFrame
open WideMemory (value)
variable {lp : Ptr} {vault : Ptr}

open BankReleaseRegisters
open BankWithdrawalTable (segment)
open CollectPoolLocator (Located)
variable {m : Nat} {name : Key} {raw : Raw}

open BankReleaseLocator (ledger)
open CollectView (View)
variable {priorKey page : Key} {acc oldAcc : Ptr} {oldRaw : Raw} {mid dst : SvmState}

open BankReleaseCursor
open Portfolio CollectCharge

def funds (a : Accounts) (vault : Ptr) : Custody.State :=
  ⟨word a.pos 45,word a.ledger 44,word a.ledger 52,word a.ledger 60,vault⟩

theorem market (good : BankReleaseRow.Loaded s p xs e addr v) :
    v.market = UInt32.ofNat (Wire.read (rows s p xs).pos.data 53 4) := by
  have hit := good.1
  simp [BankReleaseLookup.load,RiskWire.load,Option.bind_eq_some_iff,guard] at hit
  grind

theorem allocation (im : BytesAt fin lp a.ledger.data) (size : a.ledger.data.length = 76) :
    CollectFunding.Allocation fin lp (funds a vault) 0 := by
  refine ⟨?_,OwnerRead.wordAt im 52 (by omega),?_⟩
  · exact congrArg UInt64.toNat (OwnerRead.wordAt im 44 (by omega))
  · exact congrArg UInt64.toNat (OwnerRead.wordAt im 60 (by omega))

theorem exactDebt (valid : Portfolio.valid v = true) :
    WideDivide.pack (due v) = (due v).toNat := by
  have lo := (CollectContribution.bounds valid).1
  have hi := (CollectContribution.bounds valid).2.1
  unfold WideDivide.pack
  omega

variable (h : RuntimePages s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
include h start

theorem position :
    BytesAt fin (pp p xs) (rows s p xs).pos.data ∧ (rows s p xs).pos.data.length = 157 ∧
    BytesAt fin (ledger p xs) (rows s p xs).ledger.data ∧ (rows s p xs).ledger.data.length = 76 ∧
    (pp p xs).toNat+157 ≤ (ledger p xs).toNat := by
  have lo := start.ready.1.1
  have sh := start.ready.2.2.2.1
  have im := images h.wire h.id lo sh (h.passive sh)
  have f := bank h start
  have tab := BankReleaseRegisters.original h start
  have pos := BankRegion.ends tab (i := 3) (j := 6) (by omega) (by decide) (by omega)
  rw [sh.position.width] at pos
  have off : (ledger p xs).toNat = (accPtr p xs 6).toNat+88 :=
    BankRegion.offset tab (by omega)
  exact ⟨(after im.pos f).bytes,im.ps,(after im.ledger f).bytes,im.ls,
    Nat.le_trans pos (by omega)⟩

theorem quote (backed : Custody.backed (funds (rows s p xs) vault) = true) (pos : 0 < due v) :
    CollectQuote.Inputs fin ctx (ctx+160) (ledger p xs) (ReleaseQuote.total v) 0 (due v).toNat
      (funds (rows s p xs) vault) := by
  have reg := registers h start
  obtain ⟨_,_,im,sz,_⟩ := position h start
  obtain ⟨_,plan,_,_⟩ := ReleasePayment.rule.mp start.gate.1
  have approved := CollectCharge.approved plan
  have cash := (CollectFunding.available (f := funds (rows s p xs) vault) plan).1
  have prev : CollectDebit.Paid fin ctx 0 :=
    ⟨reg.prefixPaid,by rw [reg.charged];rfl⟩
  exact ⟨reg.cell.debt.trans (exactDebt start.pass.prep.loaded.2),
    congrArg Int.toNat reg.sums.due,prev,allocation im sz,backed,cash,
    ⟨by simp [ReleaseQuote.total,Portfolio.debt],approved⟩,by omega⟩

end Program.BankReleaseDebit

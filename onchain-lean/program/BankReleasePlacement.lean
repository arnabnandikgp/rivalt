import BankReleaseCollection

namespace Program.BankReleasePlacement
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

open BankReleaseDebit
variable {q : Ptr}

open BankReleaseCharge

open BankReleaseCollection (Service)
open ReleaseBranch (Mode)
variable {mode : Mode}

abbrev margin (p : Ptr) (xs : List SerializedAccSpec) := AccountView.dataPtr (accPtr p xs 2)

structure Layout (p : Ptr) (xs : List SerializedAccSpec) (ctx : Ptr) : Prop where
  scratch : ctx.toNat+432 ≤ (AccountView.keyPtr (accPtr p xs 2)).toNat
  cash : (margin p xs).toNat+1698 ≤ (pp p xs).toNat
  record : (pp p xs).toNat+157 ≤ (recAt p xs).toNat
  ledger : (recAt p xs).toNat+124 ≤ (BankReleaseLocator.ledger p xs).toNat
  capLo : (pp p xs).toNat+157 ≤ (riskAt p xs+56).toNat
  capHi : (riskAt p xs+56).toNat+8 ≤ (recAt p xs).toNat

variable (h : BankReleaseCollection.Service s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
include h start

theorem place : Layout p xs ctx := by
  have lo := start.ready.1.1
  have tab := BankReleaseRegisters.original h.toRuntimePages start
  have sep : (pp p xs).toNat+157 ≤ (riskAt p xs).toNat :=
    BankSetupSpace.separate tab (i := 3) (j := 4) (by decide) (by omega) (by decide)
  have hi : (riskAt p xs).toNat+64 ≤ (recAt p xs).toNat :=
    BankSetupSpace.separate tab (i := 4) (j := 5) (by decide) (by omega) (by decide)
  have limit := (recAt p xs).toNat_lt
  have pos : (riskAt p xs+56).toNat = (riskAt p xs).toNat+56 :=
    u64_add_ofNat_toNat_noWrap (k := 56) (by omega)
  have bound := (BankReleaseFrame.bounds h.toRuntimePages start).2.1
  have m := BankFundSpace.slot h.wire (i := 2) (by omega) start.ready.2.2.2.1.margin.original
  have low : 0x400000000 ≤ (accPtr p xs 2).toNat := m.low
  refine ⟨by rw [m.key];omega,?_,by omega,?_,by omega,by omega⟩
  · exact BankSetupSpace.separate tab (i := 2) (j := 3) (by decide) (by omega) (by decide)
  · exact BankSetupSpace.separate tab (i := 5) (j := 6) (by decide) (by omega) (by decide)

theorem headers :
    OwnerPay.Headers fin (accPtr p xs 2) (accPtr p xs 3) (rows s p xs).margin (rows s p xs).pos
      (UInt64.ofNat e.clock.slot) 0 := by
  have sh := start.ready.2.2.2.1
  have lo := start.ready.1.1
  have im := images h.wire h.id lo sh (h.passive sh)
  have f := bank h.toRuntimePages start
  have dep := f.level
  have below := h.wire.low
  have cap := BankReleaseCollection.room h start
  have tab := BankReleaseRegisters.original h.toRuntimePages start
  have clock : fin.slot = s.slot := congrArg (fun q => q.2.1) f.trace
  refine ⟨by omega,by omega,(BankReleaseFrame.bounds h.toRuntimePages start).2.2.1,?_,
    (after im.margin f).info.address,(after im.pos f).info.address,
    BankSetupSpace.key tab (i := 2) (j := 2) (by decide) (by omega),?_,
    BankSetupSpace.key tab (i := 3) (j := 3) (by decide) (by omega)⟩
  · rw [clock,← h.slot,UInt64.ofNat_toNat]
  · have bound := BankSetupSpace.boundary tab (i := 2) (j := 3)
      (by decide) (by omega) (by decide : 1698 ≤ 10240)
    rw [(BankTable.bound tab (i := 3) (by omega)).key]
    exact Nat.le_trans bound (Nat.le_add_right _ _)

theorem cash :
    ReleasePayStore.Input fin (margin p xs) (pp p xs) (rows s p xs).margin (rows s p xs).pos := by
  have sh := start.ready.2.2.2.1
  have im := images h.wire h.id start.ready.1.1 sh (h.passive sh)
  have f := bank h.toRuntimePages start
  exact ⟨(after im.margin f).bytes,(after im.pos f).bytes,im.ms,im.ps,(place h start).cash⟩

end Program.BankReleasePlacement

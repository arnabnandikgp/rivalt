import BankReleaseDebit

namespace Program.BankReleaseCharge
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

variable (h : RuntimePages s p xs len e keys addr)
    (start : Start s t u z fin p xs len ctx e keys addr v left right)
include h start

theorem links :
    CollectShardCheck.Links fin ctx (pp p xs+53) e (rows s p xs).domain.account.key v.market := by
  have sh := start.ready.2.2.2.1
  have lo := start.ready.1.1
  have ptr := (registers h start).ptr
  have pid := (BankLayout.instruction (BankWithdrawalSlot.input h.wire) (Nat.le_refl _)).2.2
  change Address.Stored _ _ (BankWire.program s p xs len) at pid
  rw [h.id] at pid
  have dom := BankWithdrawalSlot.image h.wire (i := 1) (by omega) sh.domain.original
    (h.passive sh 1 (by decide) (by decide))
  have stable := BankWithdrawalSlot.stable h.wire (bank h start)
  obtain ⟨data,sz,_⟩ := position h start
  have low := (BankReleaseRegisters.high h start).1
  have high := data.fits
  have off : (pp p xs+53).toNat = (pp p xs).toNat+53 :=
    u64_add_ofNat_toNat_noWrap (k := 53) (by omega)
  refine ⟨?_,?_,?_,by omega,by omega⟩
  · rw [ptr.program];exact CollectProgress.held stable pid
  · rw [ptr.domain];exact CollectProgress.held stable dom.info.address
  · have read : (fin.readU32 (pp p xs+53)).toNat =
        Wire.read (rows s p xs).pos.data 53 4 := OwnerImage.read32 data 53 (by omega)
    rw [market start.pass.prep.loaded,← read,UInt32.ofNat_toNat]

theorem owner :
    FundBuffer.Source fin (fin.readU64 (ctx+16)) (asBytes (rows s p xs).pos.account.key) ∧
    (ctx+160).toNat+80 ≤ (fin.readU64 (ctx+16)).toNat ∧
    (fin.readU64 (ctx+16)).toNat+32 ≤ (pp p xs).toNat := by
  have sh := start.ready.2.2.2.1
  have lo := start.ready.1.1
  have im := images h.wire h.id lo sh (h.passive sh)
  have f := bank h start
  have src := (after im.pos f).info.address
  have low := (BankReleaseRegisters.high h start).1
  have high := (BankReleaseFrame.bounds h start).2.1
  have body := BankFundSpace.slot h.wire (i := 3) (by omega) sh.position.original
  have data : (pp p xs).toNat = (accPtr p xs 3).toNat+88 := body.data
  have key := body.key
  have row : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
  rw [(registers h start).ptr.position]
  change FundBuffer.Source fin (AccountView.keyPtr (accPtr p xs 3)) _ ∧
    _ ≤ (AccountView.keyPtr (accPtr p xs 3)).toNat ∧
    (AccountView.keyPtr (accPtr p xs 3)).toNat+32 ≤ _
  exact ⟨⟨src.bytes,src.above⟩,by omega,by omega⟩

theorem before (room : 368 ≤ fin.stackSp.toNat)
    (backed : Custody.backed (funds (rows s p xs) vault) = true) (pos : 0 < due v) :
    ReleaseQuote.Before fin ctx (pp p xs) (ctx+160) (ledger p xs) (rows s p xs).pos v
      (funds (rows s p xs) vault) 368 := by
  obtain ⟨low,high,_⟩ := BankReleaseFrame.bounds h start
  obtain ⟨data,len,_,_,order⟩ := position h start
  obtain ⟨src,above,below⟩ := owner h start
  exact ⟨low,Nat.le_of_eq (u64_add_ofNat_toNat_noWrap (k := 160) (by omega)).symm,
    data,len,src,above,below,order,(registers h start).cell,quote h start backed pos,
    market start.pass.prep.loaded,BankReleaseRow.leg start.pass.prep.loaded,room⟩

theorem free (zero : due v = 0) (tab : View fin ctx (witnesses s p xs) visits) :
    ReleaseCollectRow.Free fin ctx (pp p xs) (ctx+160) (ledger p xs) (rows s p xs).pos
      (witnesses s p xs) visits v := by
  have reg := registers h start
  have high := (BankReleaseFrame.bounds h start).2.1
  have low := (BankReleaseRegisters.high h start).1
  have row : (ctx+160).toNat = ctx.toNat+160 := u64_add_ofNat_toNat_noWrap (k := 160) (by omega)
  obtain ⟨data,len,_,_,sep⟩ := position h start
  exact ⟨zero,reg.cell,data,len,by omega,by omega,sep,reg.charged,tab⟩

end Program.BankReleaseCharge
